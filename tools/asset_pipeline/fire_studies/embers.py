"""A secondary pass for glowing flecks shed by charred fuel, only on the lit set."""

import numpy as np
from scipy.ndimage import map_coordinates


class Flecks:
    def __init__(self, stage, floor, radius, rate=18):
        self.stage = stage
        self.rng = np.random.default_rng(8087)
        self.floor, self.radius, self.rate = floor, radius, rate
        self.p = np.empty((0, 3))
        self.v = np.empty((0, 3))
        self.life = self.scale = np.empty(0)

    def project(self, xyz):
        eye, axis, right, up = np.reshape(self.stage.params[:16], (4, 4))[:, :3]
        d = xyz - eye
        xy = np.stack([d @ right / (right @ right), -d @ up / (up @ up)], axis=1)
        return (1 + xy / (d @ axis)[:, None]) * 0.5 * self.stage.res[::-1], np.linalg.norm(d, axis=-1)

    def step(self, linear, field, drift):
        rng, src = self.rng, self.stage.source
        dt = 1.0 / src.settings["fps"]
        # Finite area of contact with the wood. Only the lower hot gas can shed flecks.
        for _ in range(rng.poisson(self.rate * dt)):
            xy = rng.normal(0, self.radius * 0.48, 2)
            if xy @ xy > self.radius**2:
                continue
            p = np.array([*xy, self.floor])
            if field[tuple(np.floor((p - src.origin) / src.pitch).astype(int))][0] < 0.35:
                continue
            v = rng.normal((0.0, 0.0, 1.36), (0.29, 0.28, 0.45))
            self.p = np.vstack((self.p, p))
            self.v = np.vstack((self.v, v))
            self.life = np.append(self.life, rng.uniform(0.25, 0.98))
            self.scale = np.append(self.scale, rng.uniform(0.48, 1.2))
        if not len(self.life):
            return
        coords = ((self.p - src.origin) / src.pitch - 0.5).T
        # Grid velocities have already been converted to fraction of domain per frame.
        u = np.column_stack(
            [
                map_coordinates(drift[..., i].astype("f"), coords, order=1, mode="constant")
                for i in range(3)
            ]
        )
        u *= src.bounds * 1.4 / dt
        self.v += ((u - self.v) * 5.0 + np.array([0.0, 0.0, -1.8])) * dt
        a, _ = self.project(self.p)
        self.p += self.v * dt
        b, depth = self.project(self.p)
        self.life -= dt
        h, w = self.stage.res
        for start, end, z, size, t in zip(0.42 * a + 0.58 * b, b, depth, self.scale, self.life):
            if t <= 0:
                continue
            x, y = start.astype(int)
            if not (0 <= x < w and 0 <= y < h):
                continue
            reach = int(np.linalg.norm(start - end)) + 6
            i, j = max(0, x - reach), max(0, y - reach)
            m, n = min(w, x + reach + 1), min(h, y + reach + 1)
            yy, xx = np.ogrid[j:n, i:m]
            u, v = xx + 0.5 - start[0], yy + 0.5 - start[1]
            dx, dy = end - start
            f = np.clip((u * dx + v * dy) / max(1.0e-6, dx * dx + dy * dy), 0, 1)
            r2 = (u - f * dx) ** 2 + (v - f * dy) ** 2
            glow = (np.exp(-r2 / (0.56 + size**2)) + 0.05 * np.exp(-r2 / 6.0)) * (0.58 + f * 0.42)
            strength = min(1.0, t * 4.0) * size * 1.61 * (self.stage.z[j:n, i:m] > z)
            linear[j:n, i:m, :3] += (strength * glow)[..., None] * np.array([1.0, 0.31, 0.041])
        keep = self.life > 0.0
        self.p, self.v, self.life, self.scale = (
            x[keep] for x in (self.p, self.v, self.life, self.scale)
        )
