"""Make independent low resolution field sets, then reconstruct from them causally."""

import argparse
import json
import time

import numpy as np
import objc
from studio import GPU, HERE, Bake


def interior(source):
    """Blender's closed faces occupy a guard cell. This is static domain metadata."""

    def guard(face):
        return int(source.settings["settings"].get("use_collision_border_" + face, False))

    lower = [guard(face) for face in ("left", "front", "bottom")]
    upper = [n - guard(face) for n, face in zip(source.size, ("right", "back", "top"))]
    return [lower, upper]


def params(size, factor, previous=0.0, position=0.0, contrast=0.0, curvature=0.0, limits=None):
    lower, upper = limits if limits is not None else ((0, 0, 0), size)
    return [
        factor,
        previous,
        position,
        contrast,
        *size[::-1],
        curvature,
        *lower[::-1],
        0,
        *upper[::-1],
        0,
    ]


class Packet:
    def __init__(self, gpu, size, factor, limits=None):
        if factor < 3:
            raise ValueError("Quadratic basis requires at least three samples per axis")
        self.gpu = gpu
        self.factor = factor
        self.limits = limits
        self.fine = size
        self.size = tuple((n + factor - 1) // factor for n in size)
        self.data = [gpu.texture(self.size) for _ in range(4)]

    def spatial(self, result):
        """Reconstruct one frame in isolation using twelve of the sixteen channels."""
        self.gpu.run(
            "spatial", params(self.fine, self.factor, limits=self.limits), self.data + [result]
        )
        return result

    def write(self, directory, k):
        host = [self.gpu.array(tex) for tex in self.data]
        np.savez_compressed(
            directory / f"{k:04d}.npz",
            mean=host[0],
            drift_xx=host[1],
            first_yy=host[2],
            mixed_zz=host[3],
        )

    def load(self, directory, k):
        with np.load(directory / f"{k:04d}.npz") as src:
            for texture, key in zip(self.data, ("mean", "drift_xx", "first_yy", "mixed_zz")):
                self.gpu.upload(texture, src[key])


def layout(source, packet):
    return {
        "size": source.size,
        "factor": packet.factor,
        "interior": interior(source),
        "resolution": packet.size,
        "components": 16,
        "pitch": source.pitch * packet.factor,
        "bounds": source.bounds.tolist(),
        "origin": list(source.origin),
        "fps": source.settings["fps"],
        "frames": source.frames,
    }


def pack(source, factors, start=1, stop=None):
    """Only this pass sees the VDBs. Store packets separately for a disconnected playback."""
    gpu = GPU(HERE / "recover.metal")
    high = [gpu.texture(source.size) for _ in range(2)]
    packets = [Packet(gpu, source.size, r) for r in factors]
    paths = [source.path / f"block_{r}" for r in factors]
    for folder, packet in zip(paths, packets):
        folder.mkdir(exist_ok=True)
        (folder / "layout.json").write_text(json.dumps(layout(source, packet), default=int, indent=2))
    start_time = time.monotonic()
    for k in range(start, (stop or source.frames) + 1):
        with objc.autorelease_pool():
            for tex, array in zip(high, source.read(k)):
                gpu.upload(tex, array)
            for folder, packet in zip(paths, packets):
                gpu.run("reduce_volume", params(source.size, packet.factor), high + packet.data)
                packet.write(folder, k)
        if k % 40 == 0:
            print("reduced", k, round(time.monotonic() - start_time, 2), flush=True)


class Recover:
    """No reference frame, camera, case, sequence time or fine motion in this interface."""

    def __init__(
        self,
        size,
        factor,
        history=0.65,
        moment=1.0,
        contrast=0.26,
        iterations=3,
        curvature=0.72,
        limits=None,
    ):
        self.size = size
        self.factor = factor
        self.history, self.moment, self.contrast = history, moment, contrast
        self.iterations = iterations
        self.curvature = curvature
        self.gpu = gpu = GPU(HERE / "recover.metal")
        self.low = Packet(gpu, size, factor, limits)
        self.results = [gpu.texture(size) for _ in range(3)]
        self.errors = [gpu.texture(self.low.size) for _ in range(4)]
        self.initial = True

    def step(self):
        last, prediction, direct = self.results
        a, speed = self.low.data[:2]
        config = params(
            self.size,
            self.factor,
            0 if self.initial else self.history,
            self.moment,
            self.contrast,
            self.curvature,
            self.low.limits,
        )
        self.gpu.run("predict", config, [a, speed, last, direct, prediction])
        for _ in range(self.iterations):
            self.gpu.run("residual", config, [*self.low.data, prediction, *self.errors])
            self.gpu.run("correct", config, [a, *self.errors, prediction, last])
            prediction, last = last, prediction
        self.results = [prediction, last, direct]
        self.initial = False
        return direct, prediction


class LowPlayer:
    def __init__(self, folder):
        self.folder = folder
        layout = json.loads((folder / "layout.json").read_text())
        self.lift = Recover(layout["size"], layout["factor"], limits=layout["interior"])
        self.k = 0
        self.times = []
        self.pitch = layout["pitch"] / layout["factor"]
        self.size = tuple(layout["size"])
        self.frames = layout["frames"]
        self.bounds = layout["bounds"]
        self.origin = layout["origin"]

    def advance(self):
        self.k += 1
        self.lift.low.load(self.folder, self.k)
        start = time.monotonic()
        frames = self.lift.step()
        self.times.append((time.monotonic() - start) * 1000)
        return frames


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("folder")
    parser.add_argument("--factors", type=int, nargs="+", default=[4, 8])
    parser.add_argument("--start", type=int, default=1)
    parser.add_argument("--stop", type=int)
    args = parser.parse_args()
    pack(Bake(args.folder), args.factors, args.start, args.stop)
