"""Compose an offline inspection plate with indirect set light from the field.
All camera placement and lighting here are for F-A only.
"""

import cv2
import numpy as np
import OpenEXR
from layout import anchors, floor_z, frame_camera
from studio import DATA, Inspect, lens


def read_exr(path):
    c = OpenEXR.File(str(path)).channels()
    rgb = c["ViewLayer.Combined"].pixels
    z = c.get("ViewLayer.Depth.Z")
    return rgb[..., :3].astype("f"), z.pixels if z else None


def softness(rgb, diameter):
    h, w = rgb.shape[:2]
    div = max(1, int(diameter * 0.35))
    if div > 1:
        rgb = cv2.resize(rgb, (max(1, w // div), max(1, h // div)), interpolation=cv2.INTER_AREA)
    rgb = cv2.GaussianBlur(rgb, (0, 0), diameter / div)
    if div > 1:
        return cv2.resize(rgb, (w, h), interpolation=cv2.INTER_LINEAR)
    return rgb


def film(rgb, glare=True):
    # Linear working space until the final shoulder. Retain coloured highlights.
    a = np.maximum(rgb[..., :3], 0.0)
    if glare:
        w = a.shape[1] / 960.0
        origin = cv2.resize(np.minimum(a, 5.0), None, fx=0.5, fy=0.5, interpolation=cv2.INTER_AREA)
        glow = (
            softness(origin, 3.7 * w) * 0.114
            + softness(origin, 14 * w) * 0.086
            + softness(origin, 62 * w) * 0.046
        )
        a += cv2.resize(glow, (a.shape[1], a.shape[0]), interpolation=cv2.INTER_LINEAR)
    x = a * np.array([2.41, 1.6, 1.11], "f")
    return (255.0 * np.power(1.0 - np.exp(-x), 0.527) + 0.5).astype(np.uint8)


def clay(rgb):
    c = np.maximum(rgb[..., 0], 0.0)
    return (255.0 * np.power(c / (c + 0.72), 0.46) + 0.5).astype(np.uint8)


class SetLights:
    def __init__(self, source, room=None):
        self.s = source
        self.receivers = anchors(room or source.kind)
        self.centres = np.array([p for p, r, w in self.receivers], "f")
        # Coarse sampling for indirect light only. The final ray uses every voxel.
        self.step = max(1, max(source.size) // 52)
        self.spatial = np.array(list(source.size)) // self.step
        stride = self.step
        self.points = np.stack(np.mgrid[tuple(slice(n) for n in self.spatial)], axis=-1).reshape(-1, 3)
        self.points = (self.points + 0.5) * stride * source.pitch + source.origin
        dist = np.sum((self.points[None, :, :] - self.centres[:, None, :]) ** 2, axis=2)
        reach = 2.4 * np.mean([r for p, r, w in self.receivers])
        weights = 1.0 / (reach**2 + dist) ** 3.7
        self.weights = (weights / np.sum(weights, axis=0)[None, :]).astype("f")
        self.previous = None

    def measure(self, field):
        step = self.step
        coords = tuple(slice(step // 2, step * n, step) for n in self.spatial)
        flame = field[coords][..., 0].astype("f").reshape(-1)
        heat = np.maximum(0.0, flame - 0.055) ** 1.62
        power = self.weights @ heat * (step * self.s.pitch) ** 3
        radius = np.array([r for p, r, w in self.receivers], "f")
        light = (power / (radius**3)) ** 0.65
        if self.previous is not None:
            light = light * 0.68 + self.previous * 0.32
        self.previous = light
        return light


class Stage(Inspect):
    def __init__(self, source, width, room=None):
        super().__init__(source, (width * 9 // 16, width))
        kind = room or source.kind
        self.lights = SetLights(source, kind)
        self.folder = DATA / "stages" / str(width) / kind
        self.params = lens(*frame_camera(kind), self.res)
        self.params += [
            *source.origin,
            source.pitch,
            *source.bounds,
            1.0,
            0.0,
            floor_z(kind),
            0.208,
            0.0,
        ]
        self.mirror = self.gpu.texture((self.res[0] // 3, self.res[1] // 3))
        self.scene = self.gpu.texture(self.res)
        self.person = self.gpu.texture((1, 1))
        self.shadow = self.gpu.texture((1, 1))
        self.patch = [0.0, 0.0, 0.0, 0.0]
        self.responses = self.gpu.texture((len(self.lights.receivers), *self.res))
        base, depth = read_exr(self.folder / "base.exr")
        self.z = depth
        self.dof, self.slate = self.masks(depth, kind)
        base = self.atmosphere(base * 0.098, depth)
        bg = np.dstack([base, np.minimum(depth, 1000)])
        self.gpu.upload(self.scene, bg.astype("e"))
        layers = np.zeros((len(self.lights.receivers), *self.res, 4), "e")
        for j in range(len(layers)):
            a, _ = read_exr(self.folder / f"basis_{j}.exr")
            layers[j, ..., :3] = self.focus(a)
        self.gpu.upload(self.responses, layers)

    def masks(self, depth, kind):
        h, w = depth.shape
        eye, axis, r, u = np.array(self.params[:16]).reshape(4, 4)[:, :3]
        jj, ii = np.ogrid[:h, :w]
        d = (
            axis
            + ((ii + 0.5) / w * 2.0 - 1.0)[..., None] * r
            - ((jj + 0.5) / h * 2.0 - 1.0)[..., None] * u
        )
        d /= np.linalg.norm(d, axis=-1, keepdims=True)
        z = eye[2] + depth * d[..., 2]
        slab = (np.abs(z - floor_z(kind)) < 0.017).astype("f")
        amount = np.clip((depth - np.linalg.norm(eye) * 1.17) / 4.3, 0.0, 1.0)
        return amount[..., None], slab[..., None]

    def focus(self, a):
        return a + (softness(a, self.res[1] * 0.0032) - a) * self.dof

    def atmosphere(self, a, depth):
        bg = np.clip((depth - 6.0) / 19.0, 0.0, 1.0)[..., None]
        mist = np.array([0.004, 0.011, 0.025], "f")
        return self.focus(a * (1.0 - 0.75 * bg) + bg * mist)

    def actor(self, filename):
        layers = OpenEXR.File(str(filename)).channels()
        suit = layers["ViewLayer.Combined"].pixels
        h, w = suit.shape[:2]
        if self.patch[2:4] != [w, h]:
            self.person = self.gpu.texture((h, w))
            self.shadow = self.gpu.texture((h, w))
            self.patch = [int(self.res[1] * 0.34), self.res[0] - h, w, h]
        z = layers["ViewLayer.Depth.Z"].pixels
        shadow = layers["ViewLayer.Shadow Catcher"].pixels
        j, i = np.ogrid[:h, :w]
        border = np.clip(np.minimum(np.minimum(i, w - 1 - i), j) / 54.0, 0, 1)
        dim = 1 + (np.clip(shadow, 0.0, 1.02) - 1) * border[..., None]
        self.mask = suit[..., 3:4]
        self.gpu.upload(self.person, suit.astype("e"))
        self.gpu.upload(self.shadow, np.dstack([dim, np.minimum(z, 1000)]).astype("e"))

    def stage(self, field):
        self.gpu.upload(self.tex, field)
        strength = self.lights.measure(field)
        factors = [*strength] + [0.0] * (16 - len(strength))
        volume = self.tex
        self.gpu.run(
            "room",
            self.params + factors + self.patch,
            [volume, self.scene, self.responses, self.person, self.shadow, self.result],
        )
        image = self.gpu.array(self.result).astype("f")
        self.gpu.run("mirror", self.params, [volume, self.mirror])
        echo = self.gpu.array(self.mirror)[..., :3].astype("f")
        h, w = self.res
        reflection = cv2.resize(softness(echo, w * 0.0045), (w, h))
        bounce = self.slate * image[..., 3:4] * (reflection * 0.112)
        x, y, u, v = self.patch
        if u > 0:
            bounce[y : y + v, x : x + u] *= 1 - self.mask
        image[..., :3] += bounce
        return image, strength


def relight(source, end=None):
    """Independent caches for original and reconstructed light reaching the actor."""
    import objc
    from pyramid import LowPlayer

    high = SetLights(source)
    low = LowPlayer(source.path / "block_4")
    rebuilt = SetLights(low, source.kind)
    end = end or source.frames
    if not 1 <= end <= source.frames:
        raise ValueError(end)
    light = []
    # Reconstruct from the beginning even on a partial bake. No meter is primed
    # from another branch of the comparison.
    for i in range(end):
        with objc.autorelease_pool():
            _, texture = low.advance()
            light.append(rebuilt.measure(low.lift.gpu.array(texture)))
    target = source.path / "relit"
    target.mkdir(exist_ok=True)
    np.save(target / "lighting.npy", np.asarray(light, dtype="f"))

    path = source.path / "lighting.npy"
    levels = []
    if path.exists():
        levels = list(np.load(path))
        high.previous = levels[-1]
    for i in range(len(levels) + 1, end + 1):
        levels.append(high.measure(source.read(i, False)[0]))
    np.save(path, np.asarray(levels, dtype="f"))


if __name__ == "__main__":
    import argparse

    from studio import Bake

    ap = argparse.ArgumentParser()
    ap.add_argument("source")
    ap.add_argument("--end", type=int)
    args = ap.parse_args()
    relight(Bake(args.source), args.end)
