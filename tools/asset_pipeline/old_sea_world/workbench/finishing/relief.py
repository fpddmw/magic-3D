"""Metric, editable relief and edge work. Coordinates are local millimetres.
The UV path owns the attachment, the current surface owns its length and frame.
"""

import math

import numpy as np


def unit(a):
    return a / np.maximum(1.0e-10, np.linalg.norm(a, axis=-1, keepdims=True))


def spline(knots, steps=12):
    """Interpolating cubic with a radius/pressure channel if supplied."""
    a = np.array(knots, float)
    if len(a) < 2:
        raise ValueError("至少需要两个控制点")
    b = np.vstack((2 * a[0] - a[1], a, 2 * a[-1] - a[-2]))
    t = np.linspace(0, 1, steps, endpoint=False)[None, :, None]
    p, q, r, s = (b[i : i + len(a) - 1, None, :] for i in range(4))
    vals = q + t * 0.5 * ((r - p) + t * ((2 * p - 5 * q + 4 * r - s) + t * (-p + 3 * q - 3 * r + s)))
    return np.vstack((vals.reshape(-1, a.shape[1]), a[-1]))


def stroke_field(uv, size, marks):
    """Cubic brush paths with independently signed heights, taper and repetition."""
    d = np.zeros(len(uv), float)
    for mark in marks:
        if not mark.get("enabled", True):
            continue
        count = int(mark.get("repeat", 1))
        if count < 1 or mark["width"] <= 0:
            raise ValueError("检查笔宽与重复数")
        metric = np.asarray(size) / [count, 1]
        p = np.array(uv, float)
        if count > 1:
            p[:, 0] = (p[:, 0] * count + mark.get("phase", 0.0)) % 1.0
        p *= metric
        knots = spline(mark["path"], 8)
        knots[:, :2] *= metric
        r = float(mark["width"])
        lo = knots[:, :2].min(0) - r * 2.8
        hi = knots[:, :2].max(0) + r * 2.8
        sub = np.where(((p > lo) & (p < hi)).all(1))[0]
        pts = p[sub]
        best = np.zeros(len(sub))
        for a, b in zip(knots, knots[1:]):
            delta = b[:2] - a[:2]
            x, y = (pts - a[:2]).T
            t = np.clip((x * delta[0] + y * delta[1]) / max(delta @ delta, 1e-10), 0.0, 1.0)
            dist = (x - delta[0] * t) ** 2 + (y - delta[1] * t) ** 2
            force = np.ones_like(t) if len(a) == 2 else np.clip(a[2] + (b[2] - a[2]) * t, 0.0, 2.0)
            amp = force * np.exp(-dist / (r * r * (0.22 + 0.78 * force)))
            best = np.maximum(best, amp)
        d[sub] += mark["height"] * best
    return d


def grid(part):
    """Open tensor patch from sections, individual control rows or a spun profile."""
    if "spin" in part:
        profile = np.array(part["spin"], float)
        t = np.arange(part["sides"]) * math.tau / part["sides"]
        radius = profile[:, 0, None]
        pos = np.stack((radius * np.cos(t), profile[:, 1, None] + t * 0.0, radius * np.sin(t)), 2)
        return pos, True
    if "grid" in part:
        return np.array(part["grid"], float), False
    x, y, z = np.array(part["profile"], float).T
    rows = []
    for height, x0, y0, x_scale, depth, slope in part["rows"]:
        rows.append(np.stack((x0 + x * x_scale, y0 + y * depth, z + height + slope * x), axis=1))
    return np.array(rows), False


def faces_uv(pos, wrap, vertical=None):
    rows, cols = pos.shape[:2]
    w = cols if wrap else cols - 1
    x, y = (a.ravel() for a in np.meshgrid(np.arange(w), np.arange(rows - 1)))
    left = x + cols * y
    right = (x + 1) % cols + cols * y
    faces = np.stack((left, right, right + cols, left + cols), axis=1)
    s = np.stack((x, x + 1, x + 1, x), axis=1) / w
    t = np.stack((y, y, y + 1, y + 1), axis=1)
    if vertical is None:
        vertical = np.linspace(0.0, 1.0, rows)
    return faces, np.stack((s, np.asarray(vertical)[t]), axis=2).reshape(-1, 2)


class Surface:
    def __init__(self, bucket):
        from mathutils.bvhtree import BVHTree

        self.p = bucket["p"] * 1000
        self.n = bucket["n"]
        self.uv = bucket["st"]
        self.tri = bucket["hi"].astype(int)
        self.tree = BVHTree.FromPolygons(
            np.column_stack((self.uv, np.zeros(len(self.uv)))).tolist(),
            self.tri.tolist(),
            all_triangles=True,
        )

    def at(self, st, *, overshoot=0.0002):
        # Project only into the requested domain, never onto a nearby garment.
        hits = [self.tree.find_nearest((float(s), float(t), 0.0)) for s, t in st]
        for k, x in enumerate(hits):
            if x[0] is None or x[3] > overshoot:
                raise ValueError(f"曲线第 {k + 1} 点 {st[k]} 跨出表面或跨过开口，缩短路径或减少偏距")
        i = self.tri[[x[2] for x in hits]]
        mat = np.swapaxes(self.uv[i[:, 1:]] - self.uv[i[:, :1]], 1, 2).astype(float)
        param = np.linalg.solve(mat, (st - self.uv[i[:, 0]])[:, :, None])[:, :, 0]
        bary = np.column_stack((1.0 - param.sum(1), param))

        def sample(field):
            return (field[i] * bary[:, :, None]).sum(1)

        return sample(self.p), unit(sample(self.n)), i, bary, mat

    def follow(self, operation, step):
        st = spline(operation["path"], 80)[:, :2]
        p, _, _, _, _ = self.at(st)
        length = np.r_[0.0, np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))]
        total = length[-1]
        start, end = operation.get("trim", [0.0, 0.0])
        if total <= start + end or step <= 0:
            raise ValueError("净长度或针距无效")
        x = np.linspace(start, total - end, 1 + max(6, int(math.ceil((total - start - end) / step))))
        along = np.column_stack([np.interp(x, length, c) for c in st.T])
        pitch = operation.get("period", 0.0)
        wave = np.zeros_like(x)
        cycles = 0
        if pitch > 0.0:
            cycles = max(1, int(round((x[-1] - x[0]) / pitch)))
            wave = np.sin((x - x[0]) / (x[-1] - x[0]) * cycles * math.tau + operation.get("phase", 0.0))
        offset = operation.get("inset", 0.0) + operation.get("wave", 0.0) * wave
        # Integrate the cross-edge direction on the surface, in mm, not ΔUV.
        steps = max(1, math.ceil(abs(offset).max() / min(step, 0.45)))
        p, n, _, _, _ = self.at(along)
        tangent = unit(np.gradient(p, axis=0))
        for _ in range(steps):
            p, n, i, _, mat = self.at(along)
            direction = unit(np.cross(n, tangent))
            tangent = unit(np.cross(direction, n))
            edges = self.p[i[:, 1:]] - self.p[i[:, :1]]
            gram = edges @ edges.transpose(0, 2, 1)
            coeff = np.linalg.solve(gram, edges @ direction[:, :, None])
            along += (mat @ coeff)[:, :, 0] * offset[:, None] / steps
        p, n, i, weights, _ = self.at(along)
        a = unit(np.gradient(p, axis=0))
        side = unit(np.cross(a, n))
        n = unit(np.cross(side, a))
        r, d = operation["radii"]
        radius = r * (1.0 + wave * operation.get("swell", 0.0))
        centre = p + n * float(operation.get("lift", 0.2 * d))
        theta = np.arange(operation.get("sides", 8)) * math.tau / operation.get("sides", 8)
        roll = (
            n[:, None, :] * (d * np.cos(theta))[None, :, None]
            + side[:, None, :] * np.sin(theta)[None, :, None] * radius[:, None, None]
        )
        pos = centre[:, None, :] + roll
        length = np.linalg.norm(np.diff(centre, axis=0), axis=1).sum()
        # Keep the exact samples for reattachment and evaluation.
        return (
            pos,
            dict(
                span_mm=float(x[-1] - x[0]),
                curve_mm=float(length),
                cycles=cycles,
                pitch_mm=float((x[-1] - x[0]) / cycles) if cycles else None,
            ),
            {"uv": along.astype("f"), "indices": i.astype("u4"), "weights": weights.astype("f")},
        )

    def facing(self, op):
        """An independently removable facing. Recover the surface before turning the edge."""
        (s0, t0), (s1, t1) = op["window"]
        nx, ny = op["samples"]
        depth = float(op["lift"])
        if not (0.0 <= s0 < s1 <= 1.0 and 0.0 <= t0 < t1 <= 1.0 and 6 <= nx <= 2048 and 6 <= ny <= 1024):
            raise ValueError("贴边取样域或密度不适用")
        s = np.linspace(s0, s1, nx)
        t = np.linspace(t0, t1, ny)
        if depth < 0.0:
            t = t[::-1]
        st = np.stack(np.meshgrid(s, t), axis=-1).reshape(-1, 2)
        p, n, i, weights, _ = self.at(st)
        shape = p.reshape(ny, nx, 3)

        # Achieve the turn in millimetres measured on the original shape.
        def distances(axis):
            arc = np.linalg.norm(np.diff(shape, axis=axis), axis=2)
            run = np.cumsum(arc, axis=axis)
            total = run.take([-1], axis=axis)
            dist = np.minimum(run, total - run)
            return np.insert(dist, 0, 0.0, axis=axis), float(np.median(total))

        a, breadth = distances(0)
        b, length = distances(1)
        factor = np.sqrt(np.clip(np.minimum(a, b) / max(0.01, abs(depth) * 1.6), 0, 1))
        shift = (depth * factor).ravel()[:, None]
        coords = (p + n * shift).reshape(ny, nx, 3)
        return (
            coords,
            dict(curve_mm=length, width_mm=breadth),
            {"uv": st.astype("f"), "indices": i.astype("u4"), "weights": weights.astype("f")},
        )
