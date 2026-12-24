"""Render-field interchange for offline comparisons, without game levers or a second world.

The inspection stream and ordinary glow stream describe different quantities.
Positions and velocities use Godot coordinates until the final volume transfer.
"""

import argparse
import json

import numpy as np
import openvdb
from layout import CHANNELS
from scipy import ndimage
from studio import DATA, ROOT


def records(file, count):
    with file.open("rb") as stream:
        for _ in range(count):
            length = stream.read(4)
            if len(length) != 4:
                raise ValueError(f"Short stream {file}")
            expected = int.from_bytes(length, "little")
            b = stream.read(expected)
            if len(b) != expected:
                raise ValueError(f"Truncated packet in {file}")
            yield np.frombuffer(b, "<f4")
        if stream.read(1):
            raise ValueError(f"Unexpected trailing packet in {file}")


def blender(v):
    return v[..., [0, 2, 1]] * [1, -1, 1]


def shape_samples(centre, weight, velocity, covariance):
    """Positive quadrature of a local distribution for optics. No particles enter the world.

    The symmetric root avoids swapping principal axes as eigenvalues cross.
    The eight corners have zero mean, unit covariance before transformation.
    Each inherits the *same* cell mean velocity as the single-centre baseline.
    """
    eigen, axes = np.linalg.eigh(covariance)
    root = (axes * np.sqrt(np.maximum(0.0, eigen))[:, None, :]) @ axes.transpose(0, 2, 1)
    corners = ((np.arange(8)[:, None] >> np.arange(3)) & 1) * 2.0 - 1.0
    positions = centre[:, None, :] + corners @ root
    return positions.reshape(-1, 3), np.repeat(weight * 0.125, 8), np.repeat(velocity, 8, axis=0)


class Relay:
    def __init__(self, number, scale=4, folder=DATA / "godot"):
        table = ROOT / "game/art_lab/atomic_studio/hydric/phase_desks.json"
        description = json.loads(table.read_text())[int(number) - 1]
        air = description["air"]
        self.kind = str(number)
        self.where = folder
        self.frames = description["end"]
        self.cell = air["pitch"]
        self.lower = np.array(air["position"])
        self.cells = np.rint(np.array(air["size"]) / self.cell).astype(int)
        self.pitch = self.cell / scale
        self.scale = scale
        self.size = tuple(self.cells[[0, 2, 1]] * scale)
        self.bounds = np.array(self.size) * self.pitch
        self.origin = blender(self.lower) - np.array([0, self.bounds[1], 0])

    def __iter__(self):
        raw = records(self.where / (self.kind + ".bin"), self.frames)
        optical = records(self.where / (self.kind + ".gas"), self.frames)
        for a, g in zip(raw, optical):
            a = a.reshape(-1, 8)
            pos, energy, speed = a[:, :3], a[:, 3], a[:, 4:7]
            ind = np.floor((pos - self.lower) / self.cell).astype(int)
            if np.any(ind < 0) or np.any(ind >= self.cells):
                raise ValueError("Out-of-domain portion")
            key = np.ravel_multi_index(ind.T, self.cells)
            _, ids = np.unique(key, return_inverse=True)
            weight = np.bincount(ids, energy)

            def centre(arr, ids=ids, energy=energy, weight=weight):
                return np.array([np.bincount(ids, energy * k) for k in arr.T]).T / weight[:, None]

            c, v = centre(pos), centre(speed)
            delta = pos - c[ids]
            covariance = np.empty((len(c), 3, 3))
            for i in range(3):
                for j in range(i + 1):
                    moment = np.bincount(ids, energy * delta[:, i] * delta[:, j]) / weight
                    covariance[:, i, j] = covariance[:, j, i] = moment
            shape = shape_samples(c, weight, v, covariance)
            grid = g[: np.prod(self.cells) * 16].reshape(*self.cells[::-1], 16)
            sel = np.nonzero(grid[..., 4] > 0)
            active = grid[sel]
            at = self.lower + (np.column_stack(sel[::-1]) + 0.5 + active[:, 8:11]) * self.cell
            glow = active[:, 4] * self.cell**3
            stats = {
                "count": len(pos),
                "cells": len(c),
                "J": float(energy.sum()),
                "W": float(glow.sum()),
                "mobile_W": float(np.sum(glow * active[:, 11])),
                "sum_speed": float(np.sum(energy * np.linalg.norm(speed, axis=1), dtype=np.float64)),
                "resolved": float(np.sum(weight * np.linalg.norm(v, axis=1))),
                "moment": float(np.sum(energy * np.sum((pos - c[ids]) ** 2, axis=1))),
                "relative": float(np.sum(energy * np.sum((speed - v[ids]) ** 2, axis=1))),
            }
            yield ((pos, energy, speed), (c, weight, v), shape, (at, glow, active[:, 12:15])), stats

    def deposit(self, stream, blur=0.32):
        """A probe kernel, with no simulation step. Split a 1/120 s exposure in three."""
        p, w, v = stream
        if not len(w):
            return np.zeros((1, 1, 1), "f"), np.zeros(3, int)
        sample = np.array([-0.25, 0.0, 0.25])[:, None, None]
        u = (blender(p + v * sample / 60) - self.origin) / self.pitch - 0.5
        u = np.clip(u, 0, np.array(self.size) - 1)
        sigma = self.scale * blur
        pad = int(np.ceil(sigma * 3)) + 2
        offset = np.maximum(0, np.floor(u.min(axis=(0, 1))).astype(int) - pad)
        limit = np.minimum(self.size, np.ceil(u.max(axis=(0, 1))).astype(int) + pad)
        img = np.zeros(limit - offset, "f")
        u -= offset
        start = np.minimum(np.floor(u).astype(int), np.array(img.shape) - 2)
        t = u - start
        for i in range(8):
            bit = np.array([i & 1, (i >> 1) & 1, i >> 2])
            index = np.moveaxis(start + bit, -1, 0)
            weight = np.prod(np.where(bit, t, 1 - t), axis=2)
            np.add.at(img, tuple(index), w[None, :] * weight / 3.0)
        ndimage.gaussian_filter(img, sigma, truncate=3.0, mode="reflect", output=img)
        if not np.isclose(img.sum(dtype="d"), w.sum(dtype="d"), rtol=0.00002):
            raise ValueError("Weight lost during transfer")
        return img * (self.scale**3), offset

    def export(self, streams, filename):
        grids = []
        tr = openvdb.createLinearTransform(voxelSize=self.pitch)
        tr.postTranslate(tuple(self.origin + self.pitch * 0.5))
        for stream, name in zip(streams, CHANNELS):
            image, start = self.deposit(stream)
            grid = openvdb.FloatGrid()
            grid.transform = tr
            grid.name = name
            grid.copyFromArray(
                np.ascontiguousarray(image / self.cell**3, "f"), ijk=tuple(map(int, start))
            )
            grids.append(grid)
        openvdb.write(str(filename), grids=grids)

    def load(self, filename):
        # Per-desk white points are fixed across time. J and W are separate panels.
        white = np.load(self.where / self.kind / "scales.npy")
        grids = {g.name: g for g in openvdb.readAll(str(filename))[0]}
        for name, exposure in zip(CHANNELS, white):
            grid = grids[name]
            a, b = grid.evalActiveVoxelBoundingBox()
            n = np.subtract(b, a) + 1
            img = np.zeros(self.size, "f")
            if np.all(n > 0):
                grid.copyToArray(img)
            yield grid.name, img * (self.cell**3 / exposure)

    def build(self):
        folder = self.where / self.kind
        folder.mkdir(exist_ok=True)
        report = []
        levels = [[], []]
        for k, (frames, stats) in enumerate(self, 1):
            self.export(frames, folder / f"{k:04d}.vdb")
            report.append(stats)
            levels[0].extend(frames[1][1])
            levels[1].extend(frames[-1][1])
            if k % 60 == 0:
                print(self.kind, "frame", k, flush=True)
        j, w = [np.percentile(l, 95) for l in levels]
        np.save(folder / "scales.npy", np.array([j, j, j, w]))
        (folder / "summary.json").write_text(json.dumps(report, allow_nan=False))


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("groups", type=int, nargs="+")
    for i in parser.parse_args().groups:
        Relay(i).build()
