"""Geometry in millimetres, X toward screen right, Y forward, Z up. No bpy dependency."""

import hashlib
import heapq
from functools import cached_property

import numpy as np

MM = np.array([1000.0, -1000.0, 1000.0])


def hash_array(a):
    return hashlib.sha256(np.ascontiguousarray(a).tobytes()).hexdigest()


def unit(a):
    return a / np.maximum(1.0e-12, np.linalg.norm(a, axis=-1, keepdims=True))


def fade(a):
    t = np.clip(a, 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def triple(v):
    a = np.broadcast_to(np.asarray(v, dtype=float), (3,))
    if not np.isfinite(a).all():
        raise ValueError("Expected a finite value or xyz vector")
    return a


def bounded(val, a, b, label):
    if isinstance(val, bool) or not a <= float(val) <= b:
        raise ValueError(f"{label} must be in [{a}, {b}]")
    return float(val)


def reject_extra(obj, keys):
    if not isinstance(obj, dict):
        raise TypeError("Expected a JSON object")
    extra = set(obj) - set(keys.split())
    if extra:
        raise ValueError("Unknown field(s): " + ", ".join(sorted(extra)))


class Surface:
    """Bind selections to the untouched mesh. Smooth vectors over edges, never a spatial KNN."""

    def __init__(self, points, faces, groups, definitions):
        self.rest = points.astype(float)
        self.faces = faces.astype("<i4")
        self.groups, self.definitions = groups, definitions
        self.n = len(points)
        self.topology = hash_array(self.faces)
        self.identity = hash_array((self.rest / MM).astype("<f4"))
        links = np.column_stack([self.faces.ravel(), np.roll(self.faces, -1, axis=1).ravel()])
        links = np.unique(np.concatenate((links, links[:, ::-1])), axis=0)
        self.dst, self.src = links.T
        self.degree = np.maximum(np.bincount(self.dst, minlength=self.n), 1)
        self._cache = {}
        self._stack = set()

    @cached_property
    def adj(self):
        graph = [[] for _ in self.rest]
        dist = np.linalg.norm(self.rest[self.dst] - self.rest[self.src], axis=1)
        for i, j, l in zip(self.dst, self.src, dist):
            graph[i].append((int(j), float(l)))
        return graph

    @cached_property
    def normals(self):
        # Converting from Blender to x/anterior/z reverses handedness.
        a = self.rest[self.faces]
        vec = np.cross(a[:, 3] - a[:, 1], a[:, 2] - a[:, 0])
        result = np.zeros_like(self.rest)
        for i in range(4):
            np.add.at(result, self.faces[:, i], vec)
        return unit(result)

    def mean(self, f):
        if f.ndim == 2:
            return np.column_stack([self.mean(col) for col in f.T])
        return np.bincount(self.dst, f[self.src], minlength=self.n) / self.degree

    def blur(self, field, steps, strength=0.55):
        for _ in range(steps):
            field = field + strength * (self.mean(field) - field)
        return field

    def distance(self, ids, radius):
        dist = np.full(self.n, np.inf)
        queue = []
        for idx in ids:
            if not 0 <= idx < self.n:
                raise ValueError("Surface point out of range")
            dist[idx] = 0
            queue.append((0.0, int(idx)))
        heapq.heapify(queue)
        while queue:
            d, i = heapq.heappop(queue)
            if d > dist[i]:
                continue
            for j, span in self.adj[i]:
                new = d + span
                if new < dist[j] and new < radius:
                    dist[j] = new
                    heapq.heappush(queue, (new, j))
        return dist

    def group(self, name):
        if name not in self.groups:
            raise ValueError("Missing vertex group: " + name)
        return self.groups[name]

    def mask(self, spec):
        """String alias, union (list), ellipsoid/box, edge-distance, named group or intersection."""
        if spec is None or spec == "all":
            return np.ones(self.n)
        if isinstance(spec, str):
            if spec in self.groups:
                return self.group(spec)
            if spec in self._cache:
                return self._cache[spec]
            if spec not in self.definitions or spec in self._stack:
                raise ValueError("Missing or recursive region: " + spec)
            self._stack.add(spec)
            try:
                self._cache[spec] = self.mask(self.definitions[spec])
                return self._cache[spec]
            finally:
                self._stack.discard(spec)
        if isinstance(spec, list):
            return np.maximum.reduce([self.mask(s) for s in spec]) if spec else np.zeros(self.n)
        reject_extra(spec, "region group center radius surface side soft exclude intersect expand box")
        if sum(k in spec for k in ("region", "group", "center", "surface")) > 1:
            raise ValueError("Use intersect for combining regions")
        soft = bounded(spec.get("soft", 1), 0.001, 1, "soft")
        side = spec.get("side", "both")
        xyz = self.rest
        if side not in ("both", "left", "right", "single"):
            raise ValueError("Expected both, left, right, single")
        if "surface" in spec:
            # Do not leak across thin lips or from an ear into the skull.
            rad = bounded(spec["radius"], 0.01, 500, "radius")
            ids = np.atleast_1d(spec["surface"])
            if not np.issubdtype(ids.dtype, np.integer):
                raise ValueError("Surface selection needs integer vertex ids")
            w = fade((1 - self.distance(ids, rad) / rad) / soft)
        elif "center" in spec:
            c = triple(spec["center"]).copy()
            r = triple(spec["radius"])
            if (r <= 0).any():
                raise ValueError("Region radii must be positive")
            diff = xyz - c
            if side != "single" and c[0] != 0:
                diff[:, 0] = np.abs(xyz[:, 0]) - abs(c[0])
            norm = (
                np.max(np.abs(diff / r), axis=1) if spec.get("box") else np.linalg.norm(diff / r, axis=1)
            )
            w = fade((1 - norm) / soft)
        else:
            w = self.mask(spec.get("group", spec.get("region")))
        if "expand" in spec:
            rad = bounded(spec["expand"], 0.01, 300, "expand")
            w = np.maximum(w, fade((1 - self.distance(np.flatnonzero(w >= 0.5), rad) / rad) / soft))
        for part in spec.get("intersect", []):
            w = w * self.mask(part)
        if "exclude" in spec:
            w = w * (1 - self.mask(spec["exclude"]))
        if side in ("left", "right"):
            w = w * fade(xyz[:, 0] * (1.0 if side == "left" else -1.0) / 3.0)
        return w

    def selection(self, op):
        w = self.mask(op.get("mask"))
        side = op.get("side", "both")
        if side != "both":
            w = w * self.mask({"side": side})
        return w * (1 - self.mask(op.get("protect", [])))

    def brush(self, op, current):
        """All tools return a delta. They never mutate the caller's baseline."""
        kind = op["tool"]
        p = current
        w = self.selection(op)[:, None]
        pivot = triple(op.get("pivot", 0))
        symmetric = op.get("symmetric", True)
        signs = np.ones_like(p)
        if symmetric:
            signs[:, 0] = np.clip(self.rest[:, 0] / 3.0, -1.0, 1.0)
        if kind == "move":
            d = triple(op["vector"]) * signs
        elif kind == "inflate":
            d = self.normals * bounded(op["mm"], -40, 40, "mm")
        elif kind == "relax":
            # Taubin's alternating Laplacian steps limit volume shrinkage.
            s = bounded(op.get("strength", 0.42), 0.01, 0.7, "strength")
            start = p
            for _ in range(int(bounded(op.get("steps", 2), 1, 24, "steps"))):
                p = p + w * s * (self.mean(p) - p)
                p = p - w * (s * 0.96) * (self.mean(p) - p)
            return p - start
        elif kind in ("scale", "rotate", "plane"):
            local = p - pivot * signs
            if kind == "scale":
                d = local * (triple(op["factor"]) - 1.0)
            else:
                axis = triple(op["axis"])
                if np.linalg.norm(axis) < 1.0e-9:
                    raise ValueError("Axis may not be zero")
                u = unit(axis) * signs
                projection = (local * u).sum(1, keepdims=True) * u
                if kind == "plane":
                    d = -projection * bounded(op.get("strength", 1), 0.0, 1.0, "strength")
                else:
                    a = np.deg2rad(bounded(op["degrees"], -180, 180, "degrees"))
                    d = (local - projection) * (np.cos(a) - 1) + np.cross(u, local) * np.sin(a) * signs[
                        :, :1
                    ]
        else:
            raise ValueError("Unknown sculpt tool: " + str(kind))
        return d * w
