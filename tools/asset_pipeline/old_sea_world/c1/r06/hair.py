"""Half-up waves of the Old Sea. Dimensions measured in the head's local millimetres."""

from math import pi

import numpy as np
from numpy import cos, sin

from shape import Lines, bands, curve, gray, head_surface, remove, smooth, surface, unit


def roots(s):
    _, tr = head_surface(s)
    center = np.array((0.0, -14.0, 2.0))
    n, m = 53, 216
    # Longitude around the skull, starting between the brows. These are the
    # lower limits of growth, not the envelope of the finished style.
    lon = np.arange(m) * 2 * pi / m
    a = np.degrees(np.arccos(np.clip(cos(lon), -1, 1)))
    lat = curve(
        [
            (0, 39.7),
            (5, 40.8),
            (13, 40.35),
            (22, 38.25),
            (31, 34.3),
            (36, 32.8),
            (40, 29.3),
            (44, 21.7),
            (48, 17.3),
            (51, 13.6),
            (56, 11.5),
            (59, 6.6),
            (64, -3.4),
            (70, -6.4),
            (75, -11.7),
            (79, -6.4),
            (84, -0.8),
            (90, 11.9),
            (94, 13.3),
            (102, 13.8),
            (109, 10.1),
            (113, 5.4),
            (117, -6.2),
            (122, -21.6),
            (134, -32.9),
            (146, -38.8),
            (159, -40.0),
            (166, -41.7),
            (180, -42.5),
        ],
        a,
    )
    lat += 0.89 * sin(lon * 3 - 0.66) + 0.48 * sin(lon * 17 + 1.2) + 0.36 * sin(lon * 48 + 0.7)
    lat = np.radians(lat)
    t = (np.arange(n)[:, None] / n) ** 1.21
    el = lat + (pi / 2 - lat) * t
    vec = np.stack([sin(lon) * cos(el), cos(lon) * cos(el), sin(el)], axis=-1)
    all_v = np.vstack([vec.reshape(-1, 3), [0, 0, 1]])
    points = np.array([list(tr.ray_cast(center, v)[0]) for v in all_v])
    x, y, z = points.T
    part = 4.0 + 0.017 * y + 1.95 * sin(y * 0.043 - 0.72) + 0.47 * cos(y * 0.18 + 0.32)
    split = smooth((y + 60) / 27) * smooth((z - 60) / 17)
    dist = np.abs(x - part)
    flow = np.arctan2(y + 13, z - 3)
    ridges = (
        0.47 * sin(14 * flow - 0.085 * dist)
        + 0.58 * cos(18 * flow - 0.055 * dist + 1.1)
        + 0.19 * sin(48 * flow - 0.036 * dist)
    )
    coat = (5.5 + 4.12 * smooth((z - 13) / 88) + 1.45 * ridges) * (
        1.0 - split * (1 - smooth((dist - 0.5) / 18)) * 0.976
    )
    tt = np.r_[np.repeat(t[:, 0], m), 1.0]
    coat = (
        coat * smooth((tt - 0.004) / 0.166)
        - 0.88 * (1 - smooth(tt / 0.065))
        - 0.64 * split * (1 - smooth(dist / 3.1))
    )
    hair = points + all_v * coat[:, None]
    hair = np.vstack([hair, center])
    faces = bands(n, m)[:, ::-1].tolist()
    top = n * m
    for k in range(m):
        u = (k + 1) % m
        faces.extend([[top - m + k, top - m + u, top], [k, top + 1, u]])
    value = (0.151 + 0.013 * ridges + 0.022 * smooth((z + 12) / 85)) * (0.87 + 0.13 * smooth(dist / 12))
    value += 0.103 * (1 - smooth(tt / 0.061)) + 0.036 * split * (1 - smooth(dist / 6.0))
    color = np.r_[value, 0.11][:, None] * [1.058, 1.0, 0.931]
    mat = gray("04 · At the roots", (0.17, 0.16, 0.15), 0.74, 1.41, True, 0.35)
    ob = surface(s, "Hair_Under", "04   ·   发际   /   Roots", hair, faces, mat, color)
    for name, ids in [("Part", np.where((split > 0.1) & (dist < 16))[0]), ("Contour", range(6 * m))]:
        ob.vertex_groups.new(name=name).add(list(map(int, ids)), 1.0, "REPLACE")
    return {"rim": [list(map(float, p.round(2))) for p in points[:m:6]], "crown": float(hair[:, 2].max())}


def design(s, part, **options):
    if part == "roots":
        return roots(s)
    if part == "crest":
        return crest(s, **options)
    if part == "browWave":
        return brow_wave(s)
    if part == "tide":
        return tide(s, **options)
    if part == "temple":
        return temple(s, **options)
    if part == "plait":
        return plait(s, **options)
    if part == "knot":
        return knot(s, **options)
    if part == "tie":
        return tie(s, **options)
    if part == "catch":
        return catch(s, **options)
    if part == "nape":
        return nape(s, **options)
    if part == "rapids":
        return rapids(s, **options)
    if part == "cascade":
        return cascade(s, **options)
    if part == "silk":
        return silk(s, **options)
    if part == "silhouette":
        return silhouette(s, **options)
    if part == "sprout":
        return sprout(s, **options)
    if part == "hairline":
        return hairline(s, **options)
    if part == "parting":
        return parting(s, **options)
    if part == "current":
        return current(s, **options)
    if part == "etch":
        return etch(s, **options)
    if part == "trace":
        return trace(s, **options)
    if part == "air":
        return air(s, **options)
    if part == "drift":
        return drift(s, **options)
    if part == "zephyr":
        return zephyr(s, **options)
    if part == "whorl":
        return whorl(s, **options)
    if part == "bend":
        return bend(s, **options)
    if part == "spill":
        return spill(s, **options)
    raise ValueError(part)


def flowing_curve(u, p, x):
    """Natural cubic for falling curls. Keep curvature continuous across knots."""
    h = np.diff(u)
    mid = np.diag(2.0 * (h[1:] + h[:-1])) + np.diag(h[1:-1], 1) + np.diag(h[1:-1], -1)
    rhs = 6.0 * np.diff(np.diff(p, axis=0) / h[:, None], axis=0)
    acc = np.zeros_like(p)
    acc[1:-1] = np.linalg.solve(mid, rhs)
    i = np.clip(np.searchsorted(u, x, side="right") - 1, 0, len(u) - 2)
    b = ((x - u[i]) / h[i])[:, None]
    a = 1.0 - b
    shape = ((a**3 - a) * acc[i] + (b**3 - b) * acc[i + 1]) * (h[i, None] ** 2 / 6)
    return a * p[i] + b * p[i + 1] + shape


def strands(nodes, resolution=6, flow=False):
    p = np.array(nodes, dtype=float)
    chord = np.linalg.norm(np.diff(p[:, :3], axis=0), axis=1)
    u = np.r_[0, np.cumsum(np.sqrt(np.maximum(0.1, chord)))]
    x = np.interp(np.linspace(0, len(u) - 1, (len(u) - 1) * resolution + 1), np.arange(len(u)), u)
    sample = flowing_curve(u, p, x) if flow else curve(np.column_stack([u, p]), x)
    length = np.r_[0, np.cumsum(np.linalg.norm(np.diff(sample[:, :3], axis=0), axis=1))]
    return sample, length / length[-1]


def frame(points, mode="head"):
    d = unit(np.gradient(points, axis=0))
    radial = points + [0, 15, 0]
    if mode == "head":
        normal = unit(radial * [1.28, 0.94, 1])
    elif mode == "back":
        normal = unit(radial * [0.78, 1, 0.0])
    elif mode == "temple":
        normal = unit(radial * [1, 0.78, 0.28])
    elif mode == "face":
        normal = unit(np.column_stack([0.004 * points[:, 0], np.ones(len(points)), points[:, 2] * 0.003]))
    else:
        normal = np.broadcast_to(np.array(mode), points.shape)
    # Transport the last broad axis around a bend before steering it back to the skull.
    W = unit(np.cross(normal, d))
    for i in range(1, len(W)):
        carry = unit(W[i - 1] - d[i] * np.dot(d[i], W[i - 1]))
        steer = W[i]
        if np.dot(carry, steer) < 0:
            steer = -steer
        steer_weight = 0.43 * min(1.0, np.linalg.norm(np.cross(normal[i], d[i])) * 2.1)
        W[i] = unit(carry * (1 - steer_weight) + steer * steer_weight)
    return d, W, unit(np.cross(d, W))


class Locks:
    """A guide is (x, y, z, half breadth, depth, roll in degrees)."""

    def __init__(self, s, label, family, seed):
        self.s = s
        self.label = label
        self.family = family
        self.mesh = Lines()
        self.protect = True
        self.tight = False
        self.flow = False
        self.drape = None
        self.origins = {}
        self.rng = np.random.default_rng(seed)
        self.records = []

    def add(self, tag, nodes, tone=0.24, mode="head", m=38, steps=6, flute=1.0, profile=None):
        if tag in self.origins:
            prefix = self.origins[tag]
            nodes = prefix + nodes[len(prefix) :]
        if self.drape is not None:
            nodes = self.drape(tag, nodes)
        sample, u = strands(nodes, steps, self.flow)
        loc = sample[:, :3]
        w, h = np.maximum(0.063, sample[:, 3:5]).T
        roll = np.radians(sample[:, 5])
        direction, wx, hy = frame(loc, mode)
        angle = np.arange(m)[None, :] * 2 * pi / m
        rng = self.rng
        phase = rng.uniform(-pi, pi, 8)
        v = u[:, None]
        phase_a = angle + 0.12 * sin(v * 2 * pi + phase[0]) + 0.041 * cos(11 * v + phase[1])
        # Large oblique folds, alternating broad and narrow edges, and shallow longitudinal marks.
        hill = cos(3 * phase_a + phase[2] + 0.7 * v) * 0.068 + sin(5 * phase_a + phase[3] - 1.2 * v) * 0.056
        corner = sin(7 * phase_a + phase[4] + 0.41 * cos(6 * v + phase[1])) * 0.047
        cut = np.maximum(0, cos(9 * phase_a + 0.54 * sin(4 * phase_a + phase[0]) + phase[5])) ** 6
        grain = cos(14 * phase_a - 0.33 * cos(4 * phase_a) + phase[6] + 0.84 * v)
        shape = 1 + flute * (hill + corner - 0.093 * cut + 0.016 * grain)
        x = cos(angle) * w[:, None] * shape
        y = (sin(angle) * shape + 0.12 * cos(angle * 2 + phase[1])) * h[:, None]
        b1 = wx * cos(roll[:, None]) + hy * sin(roll[:, None])
        b2 = hy * cos(roll[:, None]) - wx * sin(roll[:, None])
        ring = loc[:, None, :] + b1[:, None, :] * x[..., None] + b2[:, None, :] * y[..., None]
        if self.protect:
            # Each nearby pair of sections stays on its own side of the
            # half-angle plane. Preserve the broad outside of a tight bend.
            bisect = unit(direction[:-1] + direction[1:])
            space = 0.5 * np.einsum("ni,ni->n", np.diff(loc, axis=0), bisect)
            offset = ring - loc[:, None, :]
            bend = np.zeros_like(x)
            for sl, sign in ((slice(None, -1), 1), (slice(1, None), -1)):
                project = np.einsum("nmi,ni->nm", offset[sl], bisect)
                bend[sl] = np.maximum(bend[sl], sign * project / np.maximum(0.01, space[:, None]))
            if self.tight:
                # Also keep the inner arc of a braid inside the bisectors
                # of nearby guide samples when the curve doubles back.
                for step in range(1, min(37, len(loc))):
                    delta = loc[step:] - loc[:-step]
                    for sl, sign in ((slice(None, -step), 1), (slice(step, None), -1)):
                        value = sign * np.einsum("nmi,ni->nm", offset[sl], delta)
                        scale = np.maximum(0.001, 0.5 * np.sum(delta * delta, axis=1))
                        bend[sl] = np.maximum(bend[sl], 1.067 * value / scale[:, None])
            if self.flow:
                # Round off compression over a few neighbouring sections.
                smooth_bend = bend.copy()
                for gap in range(1, min(11, len(bend))):
                    falloff = np.exp(-0.5 * (gap / (steps * 0.48)) ** 2)
                    smooth_bend[gap:] = np.maximum(smooth_bend[gap:], bend[:-gap] * falloff)
                    smooth_bend[:-gap] = np.maximum(smooth_bend[:-gap], bend[gap:] * falloff)
                envelope = np.pad(smooth_bend, ((2, 2), (0, 0)), mode="edge")
                bend = np.maximum(
                    bend, sum(k * envelope[i : i + len(bend)] for i, k in enumerate((1, 4, 6, 4, 1))) / 16.0
                )
            blend = np.maximum(0, bend - 0.53)
            weight = 1 - (blend - 0.33 * np.tanh(blend / 0.33)) / np.maximum(0.001, bend)
            ring = loc[:, None, :] + offset * weight[..., None]
        grayfield = (
            tone
            * (1 + 0.039 * sin(phase[7] + v * 7))
            * (1 + flute * (0.44 * hill + 0.51 * corner - 0.079 * cut + 0.025 * grain))
        )
        grayfield *= 0.83 + 0.17 * smooth(v / 0.22)
        if profile is not None:
            grayfield *= np.interp(v, *profile)
        self.mesh.form(ring, grayfield[..., None] * [1.054, 1.0, 0.933], tag)
        self.records.append({"name": tag, "knots": nodes, "sections": len(u), "sides": int(m)})

    def finish(self):
        import json

        mat = gray("05 · Pale gypsum", (0.256, 0.243, 0.226), 0.612, 1.44, True, 0.43)
        o = self.mesh.object(self.s, "Hair_" + self.label, self.family, mat, True)
        o["guides_mm"] = json.dumps(self.records, separators=(",", ":"))
        v = np.vstack(self.mesh.parts)
        return {
            "guides": self.records,
            "bounds": np.round([v.min(0), v.max(0)], 3).tolist(),
            "points": len(v),
        }


def crest(s, rolled=False):
    q = Locks(s, "Crest", "05   ·   冠顶   /   Crest", 4145)
    q.protect = rolled
    if rolled:
        q.origins = {
            "R 01": [(5, 59, 80, 1, 1, 0), (-5, 63, 91, 11, 7, -10)],
            "R 02": [(5, 41, 88, 2, 1, -10), (-5, 44, 105, 11, 8, 16)],
            "R 03": [(3, 21, 99, 2, 1, 0), (-5, 21, 115, 12, 8, 8), (-23, 9, 121, 18, 11, 1)],
            "R 04": [(8, -4, 99, 2, 1, 0), (-6, -5, 113, 12, 10, 16), (-30, -24, 116, 23, 13, 11)],
            "L 01": [(4, 55, 80, 1, 1, 0), (13, 58, 91, 11, 7, 15)],
            "L 02": [(5, 35, 88, 1, 1, 0), (12, 37, 103, 11, 8, -13)],
            "L 03": [(3, 5, 96, 1, 1, 0), (14, 10, 111, 14, 9, 8), (34, 1, 115, 18, 12, -8)],
            "L 04": [(-5, -25, 101, 3, 2, -7), (12, -22, 115, 16, 12, -14), (34, -34, 112, 20, 12, -7)],
            "Back 01": [
                (1, -19, 97, 3, 2, 0),
                (-8, -37, 113, 15, 12, 11),
                (-8, -65, 107, 23, 16, 26),
                (-19, -92, 91, 25, 14, 11),
                (-37, -110, 67, 22, 15, -17),
                (-35, -116, 39, 19, 12, -22),
                (-14, -108, 17, 9, 7, 0),
            ],
            "Back 02": [
                (5, -24, 96, 2, 2, -6),
                (12, -42, 112, 12, 11, 5),
                (27, -63, 105, 21, 10, 26),
                (24, -91, 91, 24, 17, 40),
                (10, -111, 76, 25, 15, 35),
                (-1, -122, 54, 24, 14, 20),
                (1, -122, 26, 21, 12, -8),
                (6, -107, 7, 6, 5, -30),
            ],
        }
    q.add(
        "R 01",
        [
            (3, 58, 81, 1, 1, 0),
            (-6, 61, 91, 9, 6, -16),
            (-24, 58, 97, 15, 11, -24),
            (-43, 48, 95, 18, 12, -4),
            (-58, 32, 85, 17, 13, 24),
            (-72, 12, 71, 18, 11, 21),
            (-78, -13, 60, 20, 12, 2),
            (-68, -45, 47, 13, 9, -6),
            (-55, -72, 26, 3, 3, -32),
        ],
        0.246,
    )
    q.add(
        "R 02",
        [
            (3, 39, 89, 1, 1, -10),
            (-5, 43, 104, 9, 6, 15),
            (-19, 39, 113, 14, 10, 22),
            (-39, 26, 111, 16, 11, 14),
            (-51, 8, 100, 19, 13, -12),
            (-66, -10, 86, 20, 11, -20),
            (-74, -31, 65, 20, 13, -8),
            (-71, -55, 43, 15, 11, 27),
            (-48, -91, 20, 2, 2, 36),
        ],
        0.265,
    )
    q.add(
        "R 03",
        [
            (2, 15, 98, 1, 1, 0),
            (-6, 20, 114, 10, 7, 12),
            (-22, 10, 121, 17, 11, 7),
            (-39, -13, 110, 19, 14, -28),
            (-55, -32, 91, 18, 16, -35),
            (-69, -50, 74, 19, 14, -2),
            (-62, -69, 56, 22, 11, 31),
            (-39, -96, 30, 17, 11, 44),
            (-24, -99, 9, 3, 3, 64),
        ],
        0.234,
    )
    q.add(
        "L 01",
        [
            (3, 57, 82, 1, 1, 0),
            (14, 62, 89, 9, 7, 15),
            (32, 62, 94, 14, 11, 24),
            (50, 50, 86, 16, 13, -3),
            (64, 31, 76, 17, 11, -29),
            (76, 8, 67, 18, 12, -8),
            (74, -22, 57, 19, 11, 18),
            (67, -50, 43, 13, 10, 19),
            (57, -67, 29, 2, 2, 2),
        ],
        0.248,
    )
    q.add(
        "L 02",
        [
            (7, 39, 88, 1, 1, 0),
            (12, 41, 102, 8, 7, -21),
            (30, 35, 105, 16, 12, -12),
            (50, 20, 98, 17, 13, 17),
            (63, -1, 86, 20, 10, 36),
            (73, -21, 67, 18, 12, 29),
            (70, -49, 49, 21, 13, 1),
            (51, -86, 24, 6, 5, -11),
        ],
        0.231,
    )
    q.add(
        "L 03",
        [
            (7, 13, 96, 1, 1, 0),
            (16, 21, 108, 12, 10, 8),
            (31, 9, 114, 15, 10, -13),
            (45, -9, 108, 16, 10, 5),
            (56, -31, 93, 17, 13, 30),
            (67, -48, 76, 19, 12, 26),
            (63, -74, 58, 20, 12, 2),
            (39, -95, 30, 14, 10, -16),
            (24, -99, 14, 3, 2, -14),
        ],
        0.256,
    )
    q.add(
        "R 04",
        [
            (1, -9, 102, 1, 1, 0),
            (-13, -10, 115, 15, 9, 19),
            (-32, -29, 113, 19, 12, 5),
            (-50, -53, 98, 20, 13, -15),
            (-51, -80, 84, 21, 14, -31),
            (-47, -97, 63, 21, 13, -41),
            (-38, -108, 39, 21, 11, -25),
            (-13, -112, 11, 10, 5, -20),
        ],
        0.242,
    )
    q.add(
        "L 04",
        [
            (4, -18, 100, 2, 1, 0),
            (16, -10, 113, 16, 11, -10),
            (32, -24, 111, 22, 12, -5),
            (45, -51, 101, 23, 12, 16),
            (53, -78, 82, 21, 14, 38),
            (52, -93, 62, 25, 13, 32),
            (33, -108, 40, 19, 10, 11),
            (19, -102, 18, 4, 4, 18),
        ],
        0.238,
    )
    q.add(
        "Back 01",
        [
            (0, -31, 98, 4, 3, 5),
            (-17, -42, 110, 19, 10, 31),
            (-29, -65, 105, 24, 15, 15),
            (-32, -90, 86, 20, 12, -4),
            (-33, -109, 65, 19, 13, -23),
            (-28, -120, 41, 22, 12, -11),
            (-8, -114, 17, 11, 8, 32),
        ],
        0.219,
    )
    q.add(
        "Back 02",
        [
            (0, -26, 98, 3, 3, -10),
            (9, -39, 112, 15, 10, -16),
            (22, -61, 107, 24, 15, -6),
            (27, -86, 95, 24, 16, 22),
            (21, -110, 74, 26, 15, 38),
            (5, -122, 52, 25, 15, 15),
            (-7, -123, 24, 21, 12, -17),
            (2, -103, 5, 5, 4, -33),
        ],
        0.243,
    )
    return q.finish()


def brow_wave(s):
    q = Locks(s, "Forelock", "06   ·   额前   /   Forelocks", 209)
    q.add(
        "R under",
        [
            (3, 70, 72, 1, 1, 7),
            (-14, 74, 76, 8, 5, 6),
            (-33, 72, 71, 12, 9, -19),
            (-49, 65, 55, 17, 9, -12),
            (-61, 54, 38, 17, 11, 18),
            (-70, 37, 29, 17, 10, 19),
            (-78, 13, 29, 18, 13, 6),
            (-80, -11, 38, 14, 8, -28),
            (-72, -37, 30, 9, 4, -38),
            (-62, -57, 21, 2, 1, 0),
        ],
        0.201,
        "temple",
    )
    q.add(
        "L under",
        [
            (7, 68, 72, 1, 1, 0),
            (19, 74, 75, 8, 5, -6),
            (35, 72, 70, 13, 8, 16),
            (49, 65, 56, 16, 10, 3),
            (62, 56, 40, 16, 11, -22),
            (74, 35, 36, 18, 10, -25),
            (80, 9, 37, 17, 12, -28),
            (82, -16, 42, 15, 10, 15),
            (72, -43, 33, 9, 6, 25),
            (66, -57, 21, 2, 2, 11),
        ],
        0.207,
        "temple",
    )
    q.add(
        "R main",
        [
            (4, 69, 72, 0.9, 0.6, -6),
            (-5, 78, 82, 7, 5, -19),
            (-21, 81, 84, 10, 8, -11),
            (-41, 78, 74, 12, 9, 12),
            (-56, 72, 58, 12, 9, 32),
            (-68, 58, 49, 12, 9, 23),
            (-76, 39, 50, 11, 8, -16),
            (-79, 20, 60, 14, 9, -34),
            (-82, 1, 65, 14, 10, -23),
            (-84, -19, 58, 13, 9, -5),
            (-81, -41, 45, 12, 7, 14),
            (-69, -62, 34, 6, 6, 38),
            (-58, -76, 35, 1, 1, 52),
        ],
        0.278,
        "head",
        46,
        7,
        1.21,
    )
    q.add(
        "L main",
        [
            (7, 70, 72, 1, 1, 7),
            (15, 76, 79, 7, 6, 12),
            (33, 78, 78, 11, 8, -5),
            (50, 73, 67, 12, 9, -26),
            (64, 61, 55, 13, 10, -32),
            (73, 47, 51, 13, 8, -27),
            (78, 28, 54, 15, 10, 1),
            (82, 6, 64, 16, 11, 28),
            (82, -18, 60, 14, 10, 44),
            (81, -42, 45, 11, 8, 48),
            (68, -65, 36, 6, 3, 6),
            (52, -81, 34, 1, 1, -15),
        ],
        0.261,
        "head",
        46,
        7,
        1.19,
    )
    q.add(
        "R leap",
        [
            (2, 50, 85, 1, 1, 9),
            (-15, 61, 98, 6, 6, 18),
            (-36, 53, 101, 10, 7, 5),
            (-51, 42, 95, 11, 8, -17),
            (-63, 36, 81, 10, 7, -25),
            (-71, 28, 63, 13, 8, 15),
            (-72, 17, 47, 11, 7, 14),
            (-74, 6, 33, 6, 4, 4),
        ],
        0.234,
        "head",
        36,
        7,
    )
    q.add(
        "L leap",
        [
            (8, 52, 83, 0.6, 0.7, -10),
            (25, 58, 95, 6, 6, 29),
            (43, 49, 94, 11, 7, 39),
            (58, 26, 91, 13, 9, 25),
            (64, 8, 81, 12, 8, 12),
            (72, -4, 62, 11, 6, -8),
            (73, -12, 50, 4, 3, -45),
        ],
        0.239,
        "head",
    )
    return q.finish()


def tide(s):
    q = Locks(s, "Forelock", "06   ·   额前   /   Forelocks", 11023)
    q.add(
        "R gather",
        [
            (-9, 65, 76, 2, 2, 11),
            (-27, 74, 74, 10, 7, 24),
            (-43, 72, 63, 12, 8, 8),
            (-56, 63, 47, 13, 8, -12),
            (-68, 47, 35, 15, 10, -28),
            (-78, 23, 33, 18, 12, 0),
            (-78, -3, 41, 18, 10, 21),
            (-78, -26, 44, 17, 9, 9),
            (-74, -48, 33, 10, 6, 0),
            (-63, -64, 26, 2, 2, 0),
        ],
        0.193,
        "temple",
    )
    q.add(
        "L gather",
        [
            (15, 64, 74, 3, 3, 13),
            (31, 72, 72, 10, 6, 22),
            (47, 68, 60, 14, 8, 21),
            (55, 62, 44, 13, 9, 15),
            (64, 52, 31, 14, 9, 5),
            (73, 34, 29, 17, 10, -8),
            (79, 12, 34, 15, 10, -3),
            (80, -20, 38, 14, 9, 19),
            (72, -41, 34, 6, 5, 9),
        ],
        0.211,
        "temple",
    )
    q.add(
        "R return",
        [
            (-5, 52, 84, 1, 1, 2),
            (-17, 66, 92, 11, 9, -25),
            (-35, 61, 92, 13, 9, -9),
            (-55, 42, 88, 16, 12, 19),
            (-71, 27, 70, 16, 11, 23),
            (-78, 19, 54, 14, 9, 14),
            (-78, 7, 46, 9, 8, 22),
            (-73, -19, 40, 3, 2, 15),
        ],
        0.249,
        "head",
        40,
        6,
        1.10,
    )
    q.add(
        "L return",
        [
            (11, 53, 84, 1, 1, 2),
            (22, 62, 94, 8, 7, -18),
            (39, 55, 94, 11, 9, 8),
            (53, 37, 90, 13, 10, 28),
            (65, 26, 77, 14, 8, 41),
            (71, 26, 61, 12, 9, 31),
            (74, 12, 50, 9, 7, 21),
            (73, -9, 40, 3, 2, 9),
        ],
        0.215,
        "head",
    )
    q.add(
        "R tide",
        [
            (3, 70, 70, 1, 1, 8),
            (-6, 78, 79, 6, 4, 7),
            (-21, 81, 79, 9, 6, -8),
            (-38, 78, 72, 10, 8, -17),
            (-53, 68, 59, 11, 8, 12),
            (-67, 54, 49, 13, 9, 23),
            (-80, 33, 46, 10, 8, 39),
            (-86, 11, 52, 12, 7, 21),
            (-85, -11, 65, 14, 9, -10),
            (-78, -32, 68, 16, 12, -39),
            (-78, -49, 55, 15, 12, -52),
            (-74, -55, 36, 10, 7, -26),
            (-63, -67, 19, 2, 2, 7),
        ],
        0.282,
        "temple",
        46,
        7,
        1.12,
    )
    q.add(
        "L tide",
        [
            (6, 70, 70, 1, 1, -6),
            (14, 75, 78, 6, 4, 12),
            (31, 77, 79, 10, 7, 26),
            (50, 70, 70, 10, 7, 22),
            (65, 59, 59, 11, 8, 7),
            (74, 47, 55, 10, 7, -15),
            (81, 28, 55, 12, 9, -31),
            (80, 9, 62, 12, 9, -22),
            (83, -14, 63, 13, 10, -3),
            (87, -32, 55, 15, 11, 15),
            (80, -52, 43, 12, 8, 31),
            (63, -64, 36, 4, 3, 50),
        ],
        0.27,
        "temple",
        46,
        7,
        1.04,
    )
    q.add(
        "R eddy",
        [
            (-13, 73, 66, 0.9, 0.9, -14),
            (-29, 77, 70, 4.5, 3, -28),
            (-44, 72, 61, 7, 4, 12),
            (-63, 62, 53, 5, 3, 17),
            (-78, 46, 54, 4, 3, -33),
            (-88, 28, 59, 4, 2, -45),
            (-90, 6, 65, 5, 3, 32),
            (-82, -21, 66, 1, 1, 33),
        ],
        0.241,
        "temple",
        24,
        6,
    )
    q.add(
        "L eddy",
        [
            (7, 68, 75, 1, 1, -27),
            (17, 74, 84, 4, 3, 27),
            (38, 73, 83, 5, 4, 44),
            (58, 64, 71, 6, 4, 34),
            (70, 58, 55, 5, 3, -3),
            (76, 45, 46, 4, 2, -31),
            (82, 29, 40, 5, 3, -35),
            (81, 5, 36, 3, 2, -16),
            (76, -9, 47, 1, 1, 0),
        ],
        0.253,
        "temple",
        24,
        6,
    )
    return q.finish()


def temple(s, tucked=False):
    q = Locks(s, "Temples", "07   ·   双鬓   /   Temples", 7181)
    if tucked:
        q.origins = {
            "R break": [
                (-64, 54, 45, 1, 1, 11),
                (-77, 56, 38, 4, 3, 32),
                (-89, 41, 35, 5, 3, 42),
                (-96, 23, 34, 4, 3, 13),
                (-99, 6, 39, 4, 3, -23),
                (-99, -13, 51, 4, 3, -34),
                (-98, -34, 57, 5, 4, -22),
                (-90, -49, 51, 4, 3, 5),
                (-80, -62, 36, 1, 1, 5),
            ],
            "L above ear": [
                (57, 51, 32, 1, 1, 0),
                (67, 46, 24, 7, 5, 15),
                (75, 37, 14, 11, 8, 32),
                (80, 16, 15, 12, 8, 17),
                (82, -5, 23, 11, 9, -2),
                (83, -24, 26, 10, 8, -43),
                (85, -40, 19, 12, 8, -27),
                (82, -59, 11, 14, 10, 17),
                (70, -78, 14, 14, 11, 34),
                (51, -94, 24, 12, 9, 19),
                (33, -103, 35, 5, 4, -16),
            ],
        }
    q.add(
        "R temple",
        [
            (-55, 51, 29, 1, 1, 4),
            (-65, 43, 19, 8, 4, -5),
            (-71, 27, 8, 10, 6, -26),
            (-74, 14, 5, 9, 5, -12),
            (-75, 0, 10, 10, 5, 16),
            (-77, -15, 19, 8, 6, 22),
            (-75, -31, 26, 9, 5, 34),
            (-68, -53, 15, 3, 2, 28),
        ],
        0.179,
        "temple",
        32,
    )
    q.add(
        "L temple",
        [
            (60, 48, 32, 1, 1, 0),
            (65, 45, 20, 9, 4, -5),
            (70, 27, 9, 10, 6, -21),
            (74, 14, 8, 10, 5, 0),
            (75, -3, 13, 11, 5, 13),
            (76, -24, 24, 8, 5, 20),
            (69, -47, 20, 9, 6, -22),
            (62, -58, 7, 1, 1, 0),
        ],
        0.174,
        "temple",
        32,
    )
    q.add(
        "R above ear",
        [
            (-61, 48, 29, 1, 1, 0),
            (-70, 43, 20, 8, 5, -14),
            (-79, 25, 11, 10, 8, -17),
            (-83, 5, 14, 11, 8, 14),
            (-82, -13, 23, 11, 8, 29),
            (-83, -31, 23, 11, 9, -2),
            (-84, -50, 14, 13, 10, -20),
            (-81, -72, 14, 14, 12, -29),
            (-73, -91, 23, 12, 10, 10),
            (-52, -113, 26, 8, 7, 16),
            (-35, -109, 24, 2, 2, -31),
        ],
        0.238,
        "temple",
        44,
        7,
        1.24,
    )
    q.add(
        "L above ear",
        [
            (57, 51, 32, 1, 1, 0),
            (67, 46, 24, 7, 5, 15),
            (75, 37, 14, 11, 8, 32),
            (80, 16, 15, 12, 8, 17),
            (82, -5, 23, 11, 9, -2),
            (83, -26, 26, 10, 8, -43),
            (83, -47, 22, 13, 10, -27),
            (75, -73, 14, 14, 11, 17),
            (59, -99, 16, 13, 11, 34),
            (38, -115, 22, 9, 6, 19),
            (27, -107, 26, 2, 1, 0),
        ],
        0.237,
        "temple",
        42,
        7,
        1.15,
    )
    q.add(
        "R crossing",
        [
            (-48, 65, 51, 1, 1, -22),
            (-60, 64, 42, 6, 4, 14),
            (-72, 56, 33, 9, 7, 36),
            (-83, 38, 26, 12, 9, 33),
            (-90, 18, 27, 11, 9, 0),
            (-90, -4, 35, 12, 9, -30),
            (-93, -28, 47, 14, 10, -6),
            (-90, -52, 48, 15, 11, 27),
            (-81, -73, 38, 14, 12, 29),
            (-58, -95, 23, 9, 7, 34),
            (-48, -96, 11, 1, 1, 1),
        ],
        0.265,
        "temple",
        42,
        7,
        1.15,
    )
    q.add(
        "L crossing",
        [
            (46, 66, 58, 1, 1, -10),
            (62, 64, 47, 6, 5, -33),
            (74, 54, 33, 10, 7, -15),
            (85, 35, 30, 12, 9, 19),
            (91, 15, 36, 12, 9, 23),
            (92, -5, 47, 15, 10, 3),
            (88, -27, 48, 13, 11, -17),
            (79, -47, 41, 10, 6, -28),
            (71, -66, 28, 7, 4, -32),
            (59, -73, 23, 2, 2, -5),
        ],
        0.244,
        "temple",
        42,
        7,
        1.22,
    )
    q.add(
        "R break",
        [
            (-68, 49, 36, 1, 1, 0),
            (-82, 48, 31, 4, 3, 26),
            (-93, 33, 29, 4, 3, 33),
            (-93, 16, 33, 4, 3, 26),
            (-95, 1, 42, 6, 4, -14),
            (-91, -24, 43, 4, 3, 24),
            (-84, -33, 35, 1, 1, -14),
        ],
        0.304,
        "temple",
        26,
        7,
    )
    q.add(
        "L break",
        [
            (73, 32, 11, 0.6, 0.7, -11),
            (84, 36, 18, 4, 3, 15),
            (92, 22, 26, 6, 4, -37),
            (97, 3, 32, 6, 4, -33),
            (92, -17, 42, 4, 3, 4),
            (87, -35, 46, 2, 1.5, 17),
            (79, -40, 39, 0.7, 0.6, 0),
        ],
        0.278,
        "temple",
        26,
        7,
    )
    if tucked:
        q.add(
            "R wisp",
            [
                (-61, 53, 38, 1, 1, 0),
                (-69, 47, 21, 5, 4, -7),
                (-74, 35, 6, 6, 4, -5),
                (-76, 20, 2, 5, 3, 8),
                (-77, 6, 6, 4, 2, -32),
                (-79, -10, 17, 4, 3, 6),
                (-78, -19, 16, 1, 1, 0),
            ],
            0.22,
            "temple",
            24,
        )
        q.add(
            "L wisp",
            [
                (61, 50, 30, 1, 1, 0),
                (68, 43, 20, 5, 4, 11),
                (71, 38, 8, 5, 4, 4),
                (74, 22, 2, 6, 4, 3),
                (77, 6, 6, 6, 3, -17),
                (79, -8, 18, 4, 3, -23),
                (80, -19, 20, 1, 1, 0),
            ],
            0.216,
            "temple",
            24,
        )
    return q.finish()


def plait(s, rounder=False, inset=False):
    q = Locks(s, "Braid", "08   ·   后编   /   Plait", 184)
    q.tight = inset
    # The cross-section is a flattened figure eight. Opposite strands switch
    # which one is on the outside at successive crossings.
    for r, tag in enumerate(["Weft", "Crest", "Loop"]):
        nodes = []
        for t in np.linspace(0, 1, 55 if rounder else 35):
            fade = smooth(t / 0.165) * smooth((1 - t) / 0.18)
            theta = 0.061 + (pi - 0.102) * t
            step = (t - 0.431) * 2 * pi * 1.23 + 0.18 * sin(t * 3 * pi)
            if rounder:
                step = (t - 0.445) * 2 * pi * 1.84 + 0.16 * sin(3 * pi * t) + 0.11 * sin(5 * pi * t)
            phase = step + 2 * pi * r / 3 + pi / 6
            sweep = sin(phase)
            h = (15.2 + 1.4 * cos(3 * pi * t) + 1 * sin(t * pi * 6 + r)) * fade
            x = (78 + 10 * fade) * cos(theta)
            y = -14 - (121 + 3 * sin(t * 5 * pi)) * sin(theta)
            z = curve(
                [
                    (0, 42),
                    (0.15, 25),
                    (0.29, 15),
                    (0.37, 12),
                    (0.48, 4),
                    (0.57, 1),
                    (0.72, 13),
                    (0.86, 23),
                    (1, 40),
                ],
                t,
            )
            dirn = unit(np.array([1.25 * cos(theta), -sin(theta), 0]))
            if rounder:
                x -= 3.2 * fade * cos(theta)
                y += 4.7 * sin(theta)
                h *= 1.07 + 0.07 * cos(3 * t * pi + 0.87)
            if inset:
                ease = smooth(t / 0.216) * smooth((1 - t) / 0.244)
                x -= (4.0 + 7 * (1 - ease)) * cos(theta) ** 3
                fade *= 0.78 + 0.22 * ease
                h *= 0.91 + 0.12 * ease
            x, y, z = np.array([x, y, z + sweep * h]) + dirn * (
                (9.9 if inset else 10.4 if rounder else 12.4) * sin(2 * phase) * fade
            )
            z += 2.5 * sin(5 * pi * t + r)
            swell = 1 + 0.109 * cos(2 * phase + 0.61) + 0.096 * sin(3 * pi * t + r)
            r0 = (0.84 + 10.9 * fade) * swell
            r1 = (0.65 + 10.75 * fade) * swell
            if rounder:
                girth = 1 + 0.088 * cos(2 * phase + 0.29) + 0.09 * sin(4 * pi * t + r)
                r0 = (0.84 + 14.85 * fade) * girth
                r1 = (0.65 + 13.55 * fade) * girth
            roll = 73 * sin(phase + 0.24) + t * 77
            if inset:
                r0 *= 0.96 + 0.045 * ease
                r1 *= 0.94
                roll *= 0.79
            nodes.append([float(a) for a in (x, y, z, r0, r1, roll)])
        q.add(tag, nodes, [0.27, 0.236, 0.26][r], "back", 38, 4, 1.12)
    return q.finish()


def knot(s):
    q = Locks(s, "Knot", "09   ·   松结   /   Knot", 7802)
    q.tight = True
    q.add(
        "Right tuck",
        [
            (-81, -6, 37, 1, 1, 1),
            (-96, -19, 38, 5, 3, 20),
            (-99, -43, 39, 9, 6, 25),
            (-94, -64, 47, 11, 8, -10),
            (-92, -83, 50, 13, 9, -35),
            (-91, -97, 38, 12, 10, -66),
            (-85, -102, 21, 12, 11, -96),
            (-77, -110, 12, 12, 9, -134),
            (-66, -115, 8, 11, 8, -171),
            (-55, -116, 14, 8, 6, -190),
            (-45, -110, 27, 2, 2, -202),
        ],
        0.253,
        "temple",
        42,
        7,
        1.19,
    )
    q.add(
        "Right nape",
        [
            (-64, -36, 9, 1, 1, 16),
            (-77, -48, 2, 7, 4, -12),
            (-83, -66, 1, 9, 7, -14),
            (-89, -84, 6, 10, 8, 4),
            (-89, -99, 17, 11, 8, 38),
            (-79, -116, 28, 10, 7, 37),
            (-64, -125, 29, 10, 7, 12),
            (-49, -127, 21, 9, 7, -16),
            (-34, -121, 12, 3, 2, -28),
        ],
        0.214,
        "back",
        38,
        7,
        1.22,
    )
    q.add(
        "Left tuck",
        [
            (69, -17, 27, 2, 2, 35),
            (81, -37, 32, 7, 6, 20),
            (90, -55, 39, 10, 7, -5),
            (90, -73, 38, 11, 9, -39),
            (84, -91, 27, 12, 9, -41),
            (71, -109, 15, 13, 10, -46),
            (55, -123, 10, 12, 9, -27),
            (41, -126, 17, 9, 6, 12),
            (35, -117, 19, 3, 2, 37),
        ],
        0.244,
        "back",
        42,
        7,
        1.28,
    )
    q.add(
        "Left nape",
        [
            (64, -48, 8, 1, 1, -21),
            (73, -56, -3, 7, 6, -5),
            (83, -70, -7, 9, 7, 16),
            (89, -87, -2, 10, 7, 49),
            (84, -100, 8, 10, 8, 77),
            (72, -109, 12, 9, 6, 103),
            (58, -111, 19, 7, 5, 139),
            (39, -107, 31, 3, 2, 173),
        ],
        0.211,
        "back",
        32,
        6,
    )
    q.add(
        "Left fold",
        [
            (56, -85, 48, 2, 2, 36),
            (66, -102, 42, 8, 5, 18),
            (68, -115, 29, 10, 8, -34),
            (57, -126, 17, 11, 8, -71),
            (40, -137, 16, 10, 7, -81),
            (29, -141, 24, 8, 5, -103),
            (21, -126, 31, 1, 1, -122),
        ],
        0.265,
        "back",
        36,
        7,
        1.32,
    )
    q.add(
        "Cinch",
        [
            (43, -106, 2, 2, 2, -33),
            (37, -132, 11, 6, 5, -25),
            (28, -145, 17, 11, 7, -28),
            (15, -153, 12, 10, 7, 22),
            (3, -156, 4, 11, 8, 46),
            (-13, -153, 3, 10, 8, 63),
            (-24, -146, 9, 9, 7, 106),
            (-38, -136, 18, 8, 6, 118),
            (-53, -115, 23, 2, 2, 159),
        ],
        0.26,
        [0.0, -1.0, 0.1],
        42,
        7,
        1.15,
    )
    q.add(
        "Cinch over",
        [
            (15, -120, 39, 1, 1, -15),
            (22, -139, 25, 7, 6, 2),
            (29, -148, 12, 10, 7, 29),
            (27, -152, 0, 9, 7, 51),
            (17, -153, -7, 9, 6, 72),
            (3, -144, -7, 9, 7, 102),
            (-13, -135, 1, 7, 4, 121),
            (-23, -115, 6, 2, 2, 143),
        ],
        0.278,
        [0.0, -1.0, 0.0],
        38,
        7,
        1.16,
    )
    q.add(
        "Under loop",
        [
            (8, -118, 19, 1, 1, 2),
            (0, -130, 3, 6, 5, -17),
            (-6, -142, -15, 10, 7, -39),
            (-21, -143, -25, 12, 9, -59),
            (-40, -135, -24, 11, 10, -82),
            (-56, -128, -12, 10, 8, -117),
            (-60, -117, 4, 10, 8, -145),
            (-45, -98, 18, 1, 1, -170),
        ],
        0.229,
        "back",
        40,
        7,
        1.21,
    )
    return q.finish()


def tie(s):
    q = Locks(s, "Knot", "09   ·   松结   /   Knot", 2385)
    q.tight = True
    q.add(
        "Right crossing",
        [
            (-73, 31, 12, 1, 1, 8),
            (-88, 17, 16, 3, 2, 0),
            (-97, 1, 20, 5, 4, 7),
            (-104, -20, 23, 8, 5, 21),
            (-106, -38, 32, 8, 6, 19),
            (-102, -56, 44, 10, 8, 4),
            (-98, -77, 49, 13, 9, -25),
            (-95, -91, 41, 13, 10, -48),
            (-91, -98, 25, 11, 10, -65),
            (-81, -97, 11, 11, 8, -96),
            (-68, -96, 7, 8, 5, -99),
            (-62, -93, 13, 1, 1, -88),
        ],
        0.26,
        "temple",
        42,
        8,
        1.17,
    )
    q.add(
        "Right curl",
        [
            (-70, -51, 13, 1, 1, 0),
            (-80, -65, 3, 6, 4, -11),
            (-88, -80, -1, 9, 7, -1),
            (-88, -96, 3, 10, 8, 21),
            (-86, -108, 16, 11, 10, 44),
            (-78, -115, 31, 11, 8, 52),
            (-65, -118, 39, 8, 7, 28),
            (-46, -113, 39, 4, 3, 15),
            (-39, -102, 28, 1, 1, 6),
        ],
        0.222,
        "back",
        42,
        7,
        1.08,
    )
    q.add(
        "Left crossing",
        [
            (74, -5, 45, 1, 1, 0),
            (91, -23, 51, 6, 5, 3),
            (98, -42, 54, 11, 9, 12),
            (96, -64, 46, 12, 10, -13),
            (95, -82, 31, 14, 10, -26),
            (88, -96, 20, 11, 9, -52),
            (76, -101, 13, 10, 9, -76),
            (59, -106, 14, 8, 7, -91),
            (47, -105, 24, 2, 2, -113),
        ],
        0.245,
        "temple",
        42,
        7,
        1.22,
    )
    q.add(
        "Left curl",
        [
            (66, -39, 2, 1, 1, 2),
            (78, -55, -4, 5, 4, 9),
            (83, -73, -8, 9, 7, 22),
            (87, -91, -6, 11, 9, 49),
            (86, -106, 5, 13, 9, 73),
            (75, -112, 20, 14, 10, 65),
            (62, -121, 27, 12, 9, 41),
            (47, -123, 29, 9, 6, 14),
            (21, -110, 16, 2, 2, -32),
        ],
        0.233,
        "back",
        40,
        7,
        1.17,
    )
    q.add(
        "Bias",
        [
            (46, -116, 13, 2, 2, 5),
            (40, -137, 4, 7, 5, -15),
            (26, -148, -3, 10, 7, -28),
            (10, -155, -1, 12, 9, -6),
            (-4, -156, 9, 12, 9, 25),
            (-14, -148, 21, 10, 7, 66),
            (-26, -135, 24, 9, 6, 92),
            (-39, -111, 17, 2, 2, 121),
        ],
        0.265,
        [0.0, -1.0, 0.0],
        42,
        7,
        1.22,
    )
    q.add(
        "Roll",
        [
            (47, -117, -1, 2, 2, 0),
            (37, -137, 11, 7, 5, 13),
            (21, -150, 18, 9, 7, 24),
            (6, -158, 17, 12, 9, 53),
            (-8, -157, 10, 11, 9, 79),
            (-14, -154, -1, 11, 9, 117),
            (-18, -140, -12, 10, 7, 151),
            (-25, -116, -13, 3, 3, 177),
        ],
        0.269,
        [0.0, -1.0, 0.0],
        40,
        8,
        1.11,
    )
    q.add(
        "Loose end",
        [
            (1, -116, 8, 1, 1, 11),
            (0, -134, -11, 5, 4, -10),
            (-12, -142, -22, 9, 8, -38),
            (-32, -141, -27, 11, 9, -51),
            (-51, -132, -20, 12, 9, -63),
            (-61, -122, -6, 10, 8, -111),
            (-60, -111, 10, 10, 7, -141),
            (-48, -102, 15, 1, 1, -159),
        ],
        0.221,
        "back",
        38,
        7,
        1.17,
    )
    return q.finish()


def catch(s, descend=False):
    q = Locks(s, "Sweeps", "10   ·   入辫   /   Sweeps", 6658)
    q.tight = True
    if descend:
        q.origins = {
            "Right lift": [
                (-44, 6, 85, 1, 1, 5),
                (-62, -17, 90, 7, 6, -3),
                (-68, -42, 83, 12, 9, 19),
                (-70, -67, 73, 15, 10, 18),
                (-72, -82, 61, 15, 10, 1),
                (-74, -96, 46, 12, 10, -28),
                (-71, -102, 30, 9, 7, -44),
                (-52, -96, 16, 4, 3, -8),
            ],
            "Left drop": [
                (3, -21, 105, 1, 1, 1),
                (19, -38, 112, 6, 4, -23),
                (39, -58, 104, 11, 8, -35),
                (50, -81, 90, 14, 11, -37),
                (54, -96, 72, 15, 11, -3),
                (54, -111, 56, 16, 11, 18),
                (44, -123, 41, 15, 10, 44),
                (29, -133, 30, 13, 9, 48),
                (16, -138, 26, 11, 6, 27),
                (7, -132, 11, 7, 5, 18),
                (9, -119, 0, 2, 2, -6),
            ],
            "Back curl": [
                (-5, -31, 99, 2, 2, 0),
                (-18, -57, 110, 7, 5, 17),
                (-27, -83, 99, 13, 10, 32),
                (-30, -109, 82, 16, 11, 28),
                (-28, -124, 65, 16, 12, 17),
                (-17, -132, 49, 18, 12, 11),
                (-5, -138, 38, 16, 11, -12),
                (-2, -141, 24, 14, 9, -21),
                (-5, -137, 10, 7, 6, -34),
                (-19, -117, 0, 3, 2, -29),
            ],
            "Back low": [
                (-59, -92, 21, 2, 2, 0),
                (-65, -108, 18, 7, 6, -27),
                (-60, -122, 16, 10, 8, -47),
                (-41, -137, 8, 12, 10, -36),
                (-25, -145, 6, 13, 10, -7),
                (-11, -148, 14, 10, 8, 37),
                (0, -140, 20, 10, 6, 71),
                (22, -125, 20, 1, 1, 93),
            ],
        }
    q.add(
        "Right low",
        [
            (-80, 13, 26, 1, 1, 0),
            (-90, -3, 21, 5, 4, -28),
            (-94, -22, 22, 7, 6, -13),
            (-98, -40, 25, 10, 8, 6),
            (-99, -57, 31, 11, 9, 29),
            (-95, -76, 27, 13, 9, 17),
            (-83, -95, 15, 11, 9, 33),
            (-67, -111, 21, 9, 6, 22),
            (-49, -114, 26, 2, 1, 13),
        ],
        0.221,
        "temple",
        40,
        7,
        1.16,
    )
    q.add(
        "Right lift",
        [
            (-61, 3, 86, 1, 1, 3),
            (-74, -23, 78, 8, 6, 9),
            (-74, -47, 73, 14, 10, 25),
            (-71, -66, 74, 16, 11, 41),
            (-76, -83, 64, 17, 11, 18),
            (-77, -96, 49, 15, 11, -17),
            (-70, -100, 29, 12, 8, -27),
            (-52, -94, 12, 6, 4, 17),
        ],
        0.25,
        "head",
        42,
        7,
        1.24,
    )
    q.add(
        "Left low",
        [
            (71, 22, 30, 2, 2, -16),
            (84, 2, 24, 5, 4, 12),
            (91, -21, 24, 9, 6, 18),
            (95, -40, 29, 10, 8, 12),
            (97, -57, 30, 11, 8, -17),
            (93, -74, 19, 13, 9, -32),
            (79, -92, 9, 13, 9, -37),
            (61, -109, 11, 11, 8, -22),
            (51, -109, 24, 6, 5, -14),
        ],
        0.226,
        "temple",
        38,
        7,
        1.19,
    )
    q.add(
        "Left lift",
        [
            (62, -5, 66, 2, 1, 5),
            (77, -22, 69, 7, 6, 21),
            (83, -48, 70, 13, 9, 43),
            (79, -66, 65, 16, 11, 17),
            (71, -81, 51, 17, 11, -16),
            (67, -93, 32, 14, 10, -32),
            (57, -104, 21, 12, 8, -44),
            (39, -102, 16, 2, 2, 0),
        ],
        0.247,
        "head",
        42,
        7,
        1.22,
    )
    q.add(
        "Left drop",
        [
            (7, -70, 84, 1, 1, 0),
            (22, -98, 85, 9, 6, 37),
            (34, -109, 72, 14, 9, 46),
            (46, -118, 55, 16, 10, 16),
            (56, -119, 39, 17, 11, -8),
            (52, -124, 24, 12, 9, -27),
            (40, -127, 16, 10, 8, -47),
            (17, -116, 9, 2, 1, -31),
        ],
        0.235,
        "head",
        40,
        7,
        1.25,
    )
    q.add(
        "Back curl",
        [
            (-42, -65, 85, 1, 1, -52),
            (-50, -92, 79, 8, 6, -28),
            (-51, -112, 64, 15, 12, -12),
            (-43, -125, 51, 18, 13, 24),
            (-27, -133, 43, 19, 14, 32),
            (-12, -137, 27, 14, 10, 14),
            (-12, -129, 12, 7, 5, -21),
            (-32, -111, -1, 1, 1, 2),
        ],
        0.254,
        "head",
        46,
        7,
        1.12,
    )
    q.add(
        "Back low",
        [
            (-60, -84, 21, 1, 1, 0),
            (-66, -110, 22, 8, 6, -23),
            (-56, -129, 19, 10, 9, -51),
            (-42, -138, 11, 13, 11, -26),
            (-28, -145, 5, 13, 10, -8),
            (-14, -145, 6, 10, 7, 22),
            (3, -144, 14, 8, 5, 67),
            (19, -134, 23, 2, 2, 97),
        ],
        0.233,
        "back",
        40,
        8,
        1.22,
    )
    q.add(
        "Right under",
        [
            (-81, -39, 9, 1, 1, 0),
            (-91, -51, 6, 5, 3, 21),
            (-93, -68, 7, 7, 4, -8),
            (-91, -83, 15, 6, 5, -29),
            (-95, -88, 32, 8, 6, -44),
            (-92, -99, 40, 10, 7, -23),
            (-77, -112, 37, 9, 7, 13),
            (-65, -114, 22, 7, 5, 43),
            (-51, -109, 9, 1, 1, -6),
        ],
        0.253,
        "back",
        34,
        7,
        1.12,
    )
    return q.finish()


def nape_clearance(tag, nodes):
    knots = []
    for x, y, z, a, b, r in nodes:
        reach = smooth((-z - 103) / 76) * smooth((z + 272) / 71)
        drift = smooth((-z - 27) / 65)
        y -= (23 if tag == "Right nape" else 16) * reach + drift * 4
        if tag == "Left nape":
            x -= drift * 6
            y -= drift * 5
            a *= 1 - 0.23 * drift
            b *= 1 - 0.18 * drift
        knots.append(tuple(float(u) for u in (x, y, z, a, b, r)))
    return knots


def nape(s, flowing=False, relaxed=False):
    q = Locks(s, "Nape", "11   ·   垂发内层   /   Nape", 72391)
    q.tight = True
    if flowing:
        q.flow = True
        q.drape = nape_clearance
    if relaxed:
        q.origins = {
            "Right nape": [
                (-65, -49, 23, 3, 3, 22),
                (-73, -62, 1, 12, 11, 8),
                (-72, -71, -24, 17, 13, -8),
                (-66, -71, -52, 18, 15, -21),
                (-61, -68, -81, 17, 14, -23),
                (-63, -72, -107, 18, 15, -8),
                (-67, -81, -129, 19, 14, 17),
                (-67, -87, -152, 18, 14, 42),
                (-62, -89, -174, 16, 13, 65),
                (-55, -96, -197, 12, 10, 92),
                (-48, -101, -217, 8, 6, 110),
                (-48, -101, -236, 4, 2, 131),
                (-54, -97, -247, 0.25, 0.15, 141),
            ]
        }
    q.add(
        "Shelter",
        [
            (0, -102, 16, 4, 3, -21),
            (6, -119, -16, 22, 16, -31),
            (3, -115, -43, 27, 20, -3),
            (-8, -107, -71, 26, 20, 21),
            (-7, -108, -94, 24, 21, 43),
            (2, -115, -125, 25, 20, 48),
            (8, -117, -155, 25, 21, 24),
            (2, -121, -179, 25, 18, -13),
            (-9, -128, -207, 20, 16, -38),
            (-12, -121, -231, 16, 12, -61),
            (-6, -110, -254, 12, 9, -83),
            (-8, -110, -269, 5, 3, -108),
            (-18, -119, -281, 0.25, 0.14, -130),
        ],
        0.158,
        [0.0, -1.0, 0.0],
        48,
        7,
        1.15,
    )
    q.add(
        "Right shadow",
        [
            (-27, -94, 11, 1, 1, 1),
            (-34, -109, -15, 16, 15, 6),
            (-46, -98, -43, 21, 19, -12),
            (-43, -89, -70, 22, 20, -24),
            (-28, -96, -99, 23, 18, -14),
            (-26, -109, -126, 25, 20, 21),
            (-41, -110, -152, 25, 20, 46),
            (-43, -109, -174, 23, 18, 70),
            (-33, -112, -195, 22, 15, 111),
            (-24, -112, -219, 18, 11, 152),
            (-27, -105, -241, 12, 9, 190),
            (-40, -108, -261, 6, 4, 208),
            (-42, -115, -276, 0.27, 0.14, 213),
        ],
        0.176,
        "back",
        44,
        7,
        1.16,
    )
    q.add(
        "Left shadow",
        [
            (22, -104, 26, 3, 3, 13),
            (25, -113, -5, 16, 13, -6),
            (36, -108, -32, 23, 20, -29),
            (42, -93, -58, 22, 18, -52),
            (36, -89, -84, 23, 21, -45),
            (24, -101, -111, 21, 19, -27),
            (29, -112, -137, 22, 18, -7),
            (41, -112, -159, 25, 21, 24),
            (42, -107, -184, 21, 16, 55),
            (30, -109, -210, 17, 16, 89),
            (21, -107, -232, 14, 11, 130),
            (25, -105, -252, 9, 7, 159),
            (36, -108, -266, 4, 3, 181),
            (44, -117, -270, 0.18, 0.13, 211),
        ],
        0.168,
        "back",
        46,
        7,
        1.14,
    )
    q.add(
        "Right nape",
        [
            (-65, -49, 23, 3, 3, 22),
            (-73, -62, 1, 13, 11, 18),
            (-71, -71, -24, 17, 15, -26),
            (-59, -71, -55, 20, 18, -55),
            (-55, -67, -81, 20, 15, -31),
            (-65, -73, -103, 19, 16, -17),
            (-65, -87, -129, 19, 15, 7),
            (-55, -93, -149, 17, 15, 38),
            (-53, -90, -175, 16, 13, 62),
            (-58, -89, -195, 13, 10, 90),
            (-56, -92, -211, 8, 6, 115),
            (-45, -102, -223, 3, 2, 134),
            (-38, -113, -235, 0.22, 0.15, 160),
        ],
        0.188,
        "back",
        44,
        7,
        1.21,
    )
    q.add(
        "Left nape",
        [
            (67, -45, 25, 2, 2, -11),
            (71, -67, 0, 12, 11, 16),
            (68, -76, -26, 18, 15, 24),
            (56, -75, -51, 19, 14, 46),
            (54, -69, -73, 18, 16, 51),
            (61, -72, -95, 16, 14, 27),
            (62, -88, -116, 16, 13, -6),
            (51, -96, -136, 19, 16, -31),
            (47, -103, -159, 17, 15, -51),
            (56, -109, -185, 14, 12, -72),
            (55, -109, -207, 10, 9, -103),
            (48, -105, -227, 7, 5, -138),
            (48, -101, -242, 3, 2, -161),
            (55, -103, -252, 0.25, 0.16, -188),
        ],
        0.193,
        "back",
        42,
        7,
        1.16,
    )
    return q.finish()


def rapids(s, lifted=False, taper=False):
    q = Locks(s, "Rapids", "12   ·   长波   /   Outer waves", 1443)
    q.flow = q.tight = True
    if lifted:
        q.origins = {
            "First wave": [
                (31, -122, 12, 3, 3, 14),
                (26, -137, -12, 13, 9, -6),
                (26, -144, -35, 20, 13, -31),
                (11, -145, -57, 21, 14, -38),
                (-4, -145, -79, 19, 13, -9),
                (0, -145, -103, 18, 15, 20),
                (13, -151, -126, 17, 14, 47),
                (31, -154, -148, 18, 12, 88),
                (38, -153, -169, 19, 12, 125),
                (34, -150, -188, 17, 11, 152),
                (20, -145, -206, 16, 10, 176),
                (11, -142, -225, 14, 9, 197),
                (14, -141, -244, 10, 7, 224),
                (27, -140, -257, 7, 5, 262),
                (33, -131, -265, 3, 2, 283),
                (32, -124, -274, 0.18, 0.12, 317),
            ],
            "Second wave": [
                (-7, -114, 5, 3, 2, 10),
                (-19, -123, -20, 12, 9, 29),
                (-28, -129, -42, 13, 11, 50),
                (-30, -133, -66, 15, 12, 74),
                (-21, -141, -87, 17, 11, 105),
                (-17, -149, -112, 17, 12, 146),
                (-25, -156, -135, 18, 12, 183),
                (-27, -157, -152, 17, 11, 210),
                (-17, -157, -171, 16, 11, 236),
                (-7, -155, -187, 14, 10, 254),
                (-8, -151, -206, 12, 9, 290),
                (-22, -146, -224, 9, 7, 319),
                (-31, -141, -240, 6, 4, 331),
                (-31, -138, -254, 0.24, 0.14, 360),
            ],
            "Left bank": [
                (42, -102, 17, 3, 1, 41),
                (46, -124, -8, 12, 8, 24),
                (49, -130, -37, 13, 10, -8),
                (59, -122, -64, 15, 11, -39),
                (63, -110, -85, 14, 12, -27),
                (58, -111, -109, 14, 11, 6),
                (45, -131, -130, 16, 12, 28),
                (46, -139, -150, 17, 12, 62),
                (56, -141, -165, 14, 9, 84),
                (63, -135, -181, 13, 9, 103),
                (61, -126, -198, 10, 7, 127),
                (54, -118, -209, 8, 5, 161),
                (50, -109, -219, 5, 4, 195),
                (47, -103, -231, 0.15, 0.09, 233),
            ],
            "Right bank": [
                (-46, -95, 16, 4, 3, -8),
                (-57, -104, -13, 10, 9, 11),
                (-48, -122, -43, 16, 11, 11),
                (-49, -129, -73, 17, 13, -3),
                (-59, -125, -94, 16, 12, -21),
                (-61, -128, -117, 18, 12, -47),
                (-51, -141, -139, 17, 13, -66),
                (-46, -148, -158, 16, 12, -101),
                (-51, -145, -179, 15, 12, -158),
                (-58, -139, -199, 14, 10, -198),
                (-55, -137, -217, 12, 8, -219),
                (-45, -134, -234, 9, 7, -242),
                (-45, -127, -251, 5, 3, -265),
                (-52, -122, -259, 0.14, 0.09, -281),
            ],
        }
    if taper:
        q.origins["Second wave"][7:] = [
            (-28, -158, -154, 16, 12, 201),
            (-20, -162, -173, 15, 11, 229),
            (-9, -163, -193, 15, 10, 254),
            (-11, -160, -213, 13, 10, 281),
            (-24, -157, -229, 11, 8, 319),
            (-28, -149, -243, 8, 6, 334),
            (-24, -141, -257, 5, 4, 359),
            (-13, -138, -269, 2, 1, 381),
            (-8, -139, -279, 0.15, 0.08, 396),
        ]
        q.origins["Left bank"][-2:] = [
            (49, -111, -220, 6, 5, 176),
            (52, -105, -235, 4, 2, 197),
            (60, -102, -245, 0.13, 0.09, 213),
        ]
        q.origins["Right bank"][-3:] = [
            (-47, -136, -230, 9, 7, -234),
            (-44, -134, -243, 7, 4, -243),
            (-47, -129, -255, 4, 3, -266),
            (-57, -121, -267, 0.14, 0.09, -275),
        ]
    q.add(
        "First wave",
        [
            (30, -116, 15, 4, 2, 11),
            (26, -140, -11, 15, 10, -9),
            (27, -149, -35, 21, 14, -32),
            (12, -147, -58, 22, 16, -41),
            (-5, -143, -79, 20, 16, -4),
            (-2, -142, -105, 19, 16, 33),
            (14, -147, -125, 19, 14, 68),
            (33, -152, -149, 21, 15, 101),
            (41, -151, -174, 20, 13, 143),
            (34, -145, -194, 18, 12, 194),
            (18, -138, -212, 14, 11, 228),
            (11, -137, -231, 13, 8, 253),
            (18, -142, -250, 10, 7, 288),
            (31, -142, -262, 7, 4, 314),
            (39, -133, -271, 4, 2, 328),
            (39, -121, -278, 0.24, 0.16, 342),
        ],
        0.271,
        [0.0, -1.0, 0.0],
        54,
        7,
        1.43,
    )
    q.add(
        "Second wave",
        [
            (-17, -116, 6, 4, 3, 0),
            (-22, -127, -23, 13, 9, 41),
            (-33, -132, -51, 17, 13, 72),
            (-31, -129, -78, 16, 13, 106),
            (-17, -137, -109, 19, 13, 138),
            (-18, -147, -134, 21, 12, 161),
            (-29, -150, -154, 20, 13, 181),
            (-31, -143, -178, 16, 12, 212),
            (-20, -143, -198, 17, 10, 245),
            (-19, -143, -221, 15, 11, 283),
            (-32, -141, -240, 12, 9, 310),
            (-38, -131, -255, 9, 6, 357),
            (-33, -122, -271, 5, 3, 405),
            (-22, -119, -277, 0.2, 0.13, 432),
        ],
        0.228,
        [0.0, -1.0, 0.0],
        48,
        7,
        1.42,
    )
    q.add(
        "Left bank",
        [
            (42, -102, 17, 3, 1, 41),
            (46, -124, -8, 12, 8, 24),
            (49, -130, -37, 13, 10, -8),
            (58, -120, -66, 14, 10, -39),
            (61, -109, -88, 16, 12, -23),
            (55, -114, -108, 15, 12, 9),
            (44, -130, -129, 17, 14, 38),
            (46, -143, -149, 17, 12, 67),
            (60, -145, -164, 16, 10, 94),
            (66, -138, -184, 14, 10, 128),
            (62, -129, -199, 11, 7, 161),
            (50, -123, -216, 10, 7, 183),
            (50, -118, -233, 8, 5, 214),
            (60, -110, -249, 4, 3, 264),
            (60, -106, -260, 0.12, 0.08, 297),
        ],
        0.242,
        "back",
        46,
        7,
        1.31,
    )
    q.add(
        "Right bank",
        [
            (-46, -95, 16, 4, 3, -8),
            (-57, -104, -13, 10, 9, 11),
            (-51, -121, -40, 16, 11, 17),
            (-48, -128, -62, 17, 13, 6),
            (-55, -122, -86, 18, 12, -33),
            (-64, -116, -109, 17, 11, -62),
            (-62, -124, -132, 18, 12, -96),
            (-49, -133, -149, 16, 12, -132),
            (-44, -130, -172, 15, 12, -177),
            (-50, -125, -195, 16, 10, -201),
            (-59, -128, -212, 13, 9, -238),
            (-59, -132, -230, 10, 7, -255),
            (-50, -134, -252, 7, 4, -278),
            (-50, -126, -265, 3, 2, -318),
            (-57, -119, -274, 0.2, 0.09, -351),
        ],
        0.244,
        "back",
        48,
        7,
        1.25,
    )
    return q.finish()


def cascade(s, gathered=False, wrap=False):
    q = Locks(s, "Cascade", "13   ·   肩前   /   Shoulder", 826)
    q.flow = q.tight = True
    if gathered:
        q.origins = {
            "Shoulder bed": [
                (-52, -66, 12, 2, 2, -9),
                (-70, -84, -16, 13, 10, 10),
                (-71, -86, -36, 16, 13, 27),
                (-64, -85, -60, 17, 15, 38),
                (-69, -81, -86, 19, 16, 21),
                (-81, -85, -107, 19, 17, 13),
                (-91, -83, -132, 21, 19, -8),
                (-95, -69, -151, 23, 19, -19),
                (-97, -45, -166, 23, 18, -2),
                (-98, -19, -176, 24, 18, 19),
                (-95, 0, -190, 24, 18, 42),
                (-87, 12, -213, 23, 17, 67),
                (-88, 15, -235, 19, 13, 93),
                (-98, 11, -252, 15, 10, 131),
                (-111, 6, -262, 9, 6, 153),
                (-123, 6, -261, 3, 2, 176),
                (-133, 9, -253, 0.15, 0.1, 188),
            ],
            "Undertow": [
                (-59, -77, 14, 3, 2, 17),
                (-73, -96, -14, 11, 9, 23),
                (-80, -108, -36, 14, 12, 47),
                (-77, -106, -64, 18, 14, 73),
                (-82, -99, -90, 19, 15, 93),
                (-98, -96, -109, 18, 14, 127),
                (-108, -84, -133, 16, 15, 158),
                (-107, -65, -154, 16, 15, 188),
                (-112, -41, -165, 18, 15, 219),
                (-125, -20, -172, 20, 15, 244),
                (-134, 1, -187, 19, 13, 267),
                (-132, 19, -204, 16, 11, 299),
                (-121, 31, -220, 14, 11, 323),
                (-119, 40, -237, 10, 7, 367),
                (-128, 44, -249, 6, 4, 399),
                (-139, 40, -253, 2, 1, 420),
                (-146, 34, -249, 0.14, 0.1, 442),
            ],
            "Running wave": [
                (-62, -51, -3, 2, 2, 2),
                (-73, -57, -24, 9, 8, 1),
                (-80, -56, -45, 13, 10, 14),
                (-80, -45, -67, 15, 11, 2),
                (-77, -39, -91, 14, 11, -27),
                (-83, -39, -113, 16, 12, -46),
                (-99, -34, -134, 18, 14, -42),
                (-105, -17, -150, 18, 14, -9),
                (-102, 2, -163, 18, 13, 26),
                (-88, 17, -170, 17, 13, 55),
                (-73, 29, -183, 17, 13, 80),
                (-70, 40, -202, 16, 12, 108),
                (-79, 50, -218, 19, 14, 139),
                (-94, 54, -233, 18, 13, 162),
                (-101, 51, -250, 15, 12, 196),
                (-97, 43, -266, 12, 9, 230),
                (-89, 42, -276, 7, 4, 269),
                (-77, 46, -281, 3, 2, 283),
                (-68, 53, -278, 0.17, 0.08, 311),
            ],
        }
        if wrap:
            q.origins["Carried fold"] = [
                (-54, -76, 6, 2, 2, -22),
                (-78, -84, -15, 10, 7, -13),
                (-82, -84, -42, 14, 10, 19),
                (-79, -75, -68, 13, 10, 28),
                (-86, -68, -90, 13, 10, 34),
                (-95, -68, -110, 11, 10, 17),
                (-99, -57, -132, 13, 10, 1),
                (-94, -44, -155, 16, 12, -33),
                (-90, -30, -168, 14, 11, -49),
                (-90, -13, -184, 12, 10, -75),
                (-94, 0, -196, 10, 7, -89),
                (-99, 7, -205, 8, 6, -118),
                (-102, 3, -219, 5, 3, -145),
                (-95, 2, -226, 1, 1, -153),
            ]
            q.origins["Shoulder bed"][-6:] = [
                (-90, 6, -207, 21, 16, 64),
                (-91, 11, -226, 20, 14, 79),
                (-99, 11, -244, 16, 12, 107),
                (-110, 6, -254, 11, 9, 131),
                (-124, -4, -254, 5, 3, 171),
                (-133, -11, -245, 0.17, 0.09, 196),
            ]
        q.add(
            "Carried fold",
            [
                (-54, -76, 6, 2, 2, -22),
                (-78, -84, -15, 10, 7, -13),
                (-82, -84, -42, 14, 10, 19),
                (-79, -75, -68, 13, 10, 28),
                (-86, -68, -90, 13, 10, 34),
                (-95, -68, -110, 11, 10, 17),
                (-99, -57, -132, 13, 10, 1),
                (-94, -44, -155, 17, 12, -33),
                (-88, -27, -164, 17, 12, -57),
                (-85, -5, -177, 16, 12, -78),
                (-92, 14, -201, 13, 10, -84),
                (-108, 21, -216, 12, 9, -109),
                (-124, 24, -219, 7, 5, -137),
                (-131, 14, -214, 1, 1, -159),
            ],
            0.213,
            [-0.89, 0.41, 0.0],
            40,
            7,
            1.21,
        )
    if wrap:
        q.add(
            "Over shoulder",
            [
                (-97, -24, -143, 2, 2, -11),
                (-91, -3, -151, 6, 4, -38),
                (-79, 9, -161, 10, 7, -34),
                (-66, 25, -173, 10, 7, -14),
                (-63, 43, -190, 11, 8, 27),
                (-73, 57, -203, 11, 8, 43),
                (-93, 62, -207, 12, 9, 59),
                (-111, 59, -214, 12, 8, 37),
                (-126, 52, -227, 10, 7, 1),
                (-134, 42, -242, 8, 5, -36),
                (-135, 32, -256, 6, 4, -51),
                (-130, 22, -268, 3, 2, -78),
                (-119, 18, -272, 0.15, 0.08, -136),
            ],
            0.277,
            [-0.21, 1.0, 0.13],
            40,
            7,
            1.34,
        )
    q.add(
        "Shoulder bed",
        [
            (-50, -69, -5, 2, 2, -27),
            (-68, -75, -33, 14, 12, -14),
            (-74, -69, -58, 19, 16, 24),
            (-72, -61, -81, 19, 15, 41),
            (-76, -53, -110, 20, 19, 21),
            (-85, -42, -133, 23, 19, -11),
            (-89, -24, -152, 24, 19, -28),
            (-89, -4, -175, 25, 21, -14),
            (-92, 13, -200, 24, 21, 26),
            (-95, 19, -222, 21, 17, 67),
            (-85, 18, -242, 18, 14, 101),
            (-80, 22, -260, 12, 10, 139),
            (-88, 27, -272, 7, 5, 164),
            (-102, 25, -276, 0.19, 0.12, 193),
        ],
        0.179,
        [-0.67, 0.78, 0.0],
        46,
        7,
        1.25,
    )
    q.add(
        "Undertow",
        [
            (-63, -77, 9, 3, 2, 25),
            (-76, -94, -16, 13, 9, 12),
            (-78, -99, -42, 16, 14, 37),
            (-82, -88, -66, 17, 15, 68),
            (-94, -74, -86, 20, 15, 104),
            (-104, -72, -109, 21, 14, 128),
            (-102, -63, -130, 19, 16, 154),
            (-99, -43, -150, 20, 16, 175),
            (-106, -17, -164, 21, 15, 219),
            (-123, 3, -179, 19, 15, 247),
            (-128, 21, -196, 17, 12, 286),
            (-124, 36, -215, 14, 11, 330),
            (-121, 44, -232, 12, 10, 357),
            (-128, 45, -247, 8, 6, 388),
            (-140, 43, -255, 4, 2, 425),
            (-151, 42, -254, 0.18, 0.11, 460),
        ],
        0.226,
        [-1.0, 0.37, 0.0],
        48,
        7,
        1.33,
    )
    q.add(
        "Running wave",
        [
            (-59, -49, -9, 3, 2, 7),
            (-74, -53, -29, 11, 8, 13),
            (-82, -52, -52, 14, 11, 8),
            (-81, -40, -78, 15, 13, -14),
            (-79, -29, -102, 14, 11, -38),
            (-88, -21, -124, 16, 13, -42),
            (-102, -10, -142, 18, 14, -29),
            (-105, 8, -157, 19, 15, 1),
            (-94, 23, -170, 17, 14, 37),
            (-77, 31, -179, 17, 13, 76),
            (-69, 39, -196, 17, 12, 95),
            (-75, 49, -217, 19, 12, 136),
            (-91, 55, -232, 19, 14, 174),
            (-102, 55, -251, 15, 11, 200),
            (-100, 50, -265, 10, 8, 238),
            (-91, 46, -277, 5, 3, 278),
            (-79, 46, -281, 0.18, 0.12, 300),
        ],
        0.268,
        [-0.28, 1.0, 0.0],
        50,
        7,
        1.32,
    )
    return q.finish()


def silk(s, offset=False, curl=False, low=False, returning=False, carry=False):
    if returning:
        remove(s, ["Hair_Silk"])
    q = Locks(s, "Silk", "14   ·   额侧   /   Swept hair", 7689)
    q.flow = q.tight = True
    if offset:
        q.origins = {
            "Open": [
                (4, 65, 74, 0.28, 0.29, -14),
                (-6, 74, 83, 3.5, 3, -22),
                (-20, 79, 88, 6, 5, -19),
                (-40, 77, 86, 9, 8, 12),
                (-55, 67, 77, 11, 9, 29),
                (-68, 53, 66, 11, 8, 13),
                (-79, 39, 61, 10, 7, -16),
                (-87, 23, 63, 9, 6, -26),
                (-89, 3, 68, 8, 5, -36),
                (-85, -19, 73, 6, 4, -23),
                (-72, -36, 73, 2, 1, 9),
            ],
            "Right line": [
                (2, 71, 72, 0.3, 0.3, 0),
                (-9, 79, 74, 3, 2, -22),
                (-25, 84, 72, 4, 3, 1),
                (-39, 84, 65, 4, 3, 38),
                (-50, 79, 54, 4, 3, 63),
                (-59, 74, 43, 4, 3, 44),
                (-72, 66, 37, 4, 3, 11),
                (-84, 55, 37, 5, 3, -16),
                (-95, 39, 40, 6, 4, -37),
                (-103, 18, 45, 6, 4, -36),
                (-103, 0, 50, 5, 3, 2),
                (-101, -19, 50, 3, 2, 10),
                (-100, -30, 43, 2, 1, 18),
                (-99, -43, 36, 0.4, 0.3, 26),
            ],
            "Left line": [
                (8, 68, 69, 0.38, 0.25, 2),
                (19, 78, 73, 3, 2, -14),
                (35, 84, 73, 5, 3, -2),
                (47, 81, 69, 5, 3, 14),
                (60, 76, 57, 5, 3, -12),
                (71, 69, 44, 5, 3, -37),
                (82, 59, 40, 5, 3, -24),
                (89, 48, 41, 5, 4, 6),
                (94, 32, 44, 5, 4, 33),
                (97, 18, 45, 4, 3, 51),
                (96, 5, 43, 3, 2, 40),
                (91, -8, 40, 0.5, 0.3, 36),
            ],
            "Eave": [
                (49, 70, 58, 0.5, 0.4, 1),
                (60, 72, 43, 3, 2, -28),
                (74, 67, 29, 4, 3, -37),
                (88, 54, 23, 5, 4, -24),
                (99, 37, 25, 7, 5, 0),
                (103, 17, 34, 7, 5, 33),
                (105, -1, 47, 7, 5, 47),
                (105, -20, 52, 7, 5, 41),
                (104, -37, 47, 6, 4, 15),
                (102, -54, 39, 5, 3, -17),
                (99, -67, 30, 3, 2, -38),
                (92, -75, 22, 0.4, 0.25, -46),
            ],
            "Overtake": [
                (-61, 56, 36, 0.5, 0.5, -24),
                (-72, 61, 29, 2, 2, -52),
                (-85, 54, 26, 4, 3, -34),
                (-93, 42, 29, 5, 3, -9),
                (-99, 25, 36, 5, 4, 28),
                (-103, 5, 48, 6, 4, 34),
                (-104, -12, 58, 5, 4, 4),
                (-104, -32, 61, 5, 3, -19),
                (-106, -52, 57, 5, 3, -40),
                (-104, -71, 48, 4, 2, -24),
                (-101, -83, 36, 3, 2, 9),
                (-89, -94, 25, 0.3, 0.2, 21),
            ],
        }
    if curl:
        q.origins["Right line"] = [
            (2, 71, 72, 0.3, 0.3, 0),
            (-9, 79, 74, 3, 2, -22),
            (-25, 84, 72, 4, 3, 1),
            (-39, 84, 65, 4, 3, 38),
            (-50, 79, 54, 4, 3, 57),
            (-59, 74, 41, 4, 3, 42),
            (-72, 66, 31, 4, 3, 16),
            (-87, 56, 29, 4, 3, -8),
            (-98, 41, 33, 5, 3, -21),
            (-106, 23, 43, 6, 4, -31),
            (-108, 5, 54, 6, 4, -9),
            (-108, -13, 58, 5, 4, 9),
            (-109, -32, 55, 5, 4, 41),
            (-112, -48, 48, 5, 3, 46),
            (-110, -66, 42, 4, 3, 45),
            (-105, -79, 36, 3, 2, 21),
            (-97, -88, 29, 2, 1, -13),
            (-89, -95, 16, 0.3, 0.2, -22),
        ]
        q.origins["Overtake"] = [
            (-61, 56, 36, 0.5, 0.5, -24),
            (-72, 57, 25, 2, 2, -52),
            (-85, 52, 22, 4, 3, -34),
            (-96, 37, 22, 5, 3, 9),
            (-96, 21, 29, 5, 4, 28),
            (-101, 3, 39, 6, 5, 34),
            (-104, -12, 47, 7, 5, 4),
            (-104, -30, 51, 7, 5, -19),
            (-103, -45, 51, 6, 4, -40),
            (-96, -56, 46, 4, 2, -24),
            (-94, -66, 39, 3, 2, 9),
            (-87, -77, 28, 0.3, 0.2, 21),
        ]
        q.origins["First light"] = [
            (5, 70, 71, 0.3, 0.2, -21),
            (-3, 79, 77, 3, 1.6, -16),
            (-17, 86, 82, 5, 4, -24),
            (-34, 87, 81, 7, 5, -11),
            (-48, 81, 75, 8, 5, 14),
            (-62, 71, 63, 7, 5, 36),
            (-75, 56, 52, 8, 6, 42),
            (-88, 38, 50, 8, 6, 24),
            (-95, 21, 58, 8, 6, -9),
            (-99, 6, 69, 8, 6, -18),
            (-98, -14, 74, 7, 5, -31),
            (-98, -31, 70, 7, 5, -24),
            (-103, -49, 59, 6, 4, -11),
            (-105, -61, 50, 4, 3, 18),
            (-99, -74, 33, 1, 0.6, 31),
        ]
    if low:
        q.origins["First light"][7:] = [
            (-87, 38, 49, 7, 6, 19),
            (-94, 20, 54, 7, 5, -7),
            (-96, 2, 62, 7, 5, -19),
            (-96, -13, 66, 7, 5, -9),
            (-98, -31, 65, 7, 5, 19),
            (-99, -45, 56, 5, 4, 36),
            (-95, -60, 45, 4, 3, 33),
            (-91, -74, 36, 0.6, 0.4, 27),
        ]
        q.origins["Right line"][6:] = [
            (-71, 65, 30, 3, 2.5, 9),
            (-84, 56, 25, 4, 3, 3),
            (-95, 42, 24, 4, 3, -13),
            (-101, 26, 27, 4, 3, -32),
            (-104, 10, 35, 4, 3, -21),
            (-108, -6, 45, 4, 3, -5),
            (-111, -20, 51, 4, 3, 8),
            (-112, -37, 52, 4, 3, 19),
            (-110, -53, 45, 4, 3, 12),
            (-108, -70, 35, 3, 2, -1),
            (-99, -83, 23, 2, 1, -12),
            (-86, -89, 16, 0.35, 0.25, -19),
        ]
    if returning:
        q.origins["Right line"][7:] = [
            (-85, 57, 24, 4.1, 2.8, 2),
            (-95, 43, 24, 5.1, 3.3, -12),
            (-102, 26, 28, 5.6, 3.9, -18),
            (-106, 10, 35, 5.9, 4.1, -12),
            (-108, -6, 42, 5.8, 4.2, 5),
            (-107, -20, 44, 5.4, 3.9, 9),
            (-103, -36, 40, 4.7, 3.5, 11),
            (-98, -48, 34, 3.8, 2.4, 29),
            (-93, -60, 28, 2.8, 1.9, 37),
            (-90, -72, 23, 1.7, 0.9, 21),
            (-84, -84, 21, 0.21, 0.16, -6),
        ]
        q.origins["Overtake"][4:] = [
            (-102, 19, 27, 5.2, 4.0, 31),
            (-107, 4, 35, 7, 5, 33),
            (-108, -12, 43, 8.3, 5.6, 6),
            (-106, -30, 46, 8.2, 5.2, -22),
            (-101, -46, 42, 7, 5, -44),
            (-96, -58, 35, 5.3, 2.7, -31),
            (-93, -69, 27, 3.3, 2.2, 7),
            (-86, -78, 22, 0.25, 0.16, 25),
        ]
        q.origins["Eave"][4:] = [
            (97, 38, 27, 6.1, 4.2, 6),
            (101, 19, 35, 6.4, 4.2, 32),
            (104, -1, 46, 6.3, 4.1, 49),
            (104, -22, 54, 6.4, 4.2, 37),
            (101, -40, 54, 6.7, 4.6, 9),
            (98, -56, 45, 6, 3.2, -12),
            (94, -69, 31, 3, 2, -28),
            (89, -76, 20, 0.4, 0.25, -43),
        ]
    if carry:
        q.origins["Right line"][7:] = [
            (-84, 56, 25, 4.1, 3.1, 3),
            (-96, 42, 25, 4.2, 3.1, -12),
            (-102, 26, 28, 4.9, 3.6, -22),
            (-106, 10, 35, 5.1, 3.9, -10),
            (-109, -6, 44, 5.6, 4.3, 6),
            (-110, -20, 49, 5.8, 4.1, 18),
            (-110, -34, 48, 5.6, 4.4, 23),
            (-110, -51, 41, 4.7, 3.9, 7),
            (-108, -67, 34, 3.7, 2.9, -17),
            (-100, -82, 27, 2.1, 1.2, -12),
            (-85, -89, 19, 0.31, 0.2, 3),
        ]
        q.origins["Overtake"][4:] = [
            (-96, 21, 29, 5, 4, 28),
            (-101, 3, 39, 6, 5, 34),
            (-104, -12, 47, 7, 5, 4),
            (-104, -30, 51, 7, 5, -19),
            (-103, -45, 51, 6, 4, -40),
            (-96, -56, 46, 4, 2, -24),
            (-94, -66, 39, 3, 2, 9),
            (-87, -77, 28, 0.3, 0.2, 21),
        ]
    q.add(
        "Open",
        [
            (4, 65, 74, 0.28, 0.29, -14),
            (-6, 74, 83, 3.5, 3, -22),
            (-20, 79, 88, 6, 5, -19),
            (-40, 77, 86, 9, 8, 12),
            (-55, 67, 77, 11, 9, 29),
            (-68, 53, 66, 10, 8, 13),
            (-78, 39, 61, 8, 6, -22),
            (-83, 23, 63, 7, 5, -38),
            (-80, 8, 68, 3, 2, -29),
            (-68, -12, 69, 0.4, 0.3, 8),
        ],
        0.226,
        "head",
        36,
        7,
        1.27,
    )
    q.add(
        "First light",
        [
            (5, 70, 71, 0.3, 0.2, -21),
            (-3, 79, 77, 3, 1.6, -16),
            (-17, 86, 82, 5, 4, -24),
            (-34, 87, 81, 7, 5, -11),
            (-48, 81, 75, 8, 5, 14),
            (-62, 71, 63, 7, 5, 36),
            (-75, 56, 52, 8, 6, 42),
            (-86, 39, 50, 7, 5, 11),
            (-90, 24, 56, 5, 4, -19),
            (-90, 11, 68, 5, 4, -39),
            (-88, -4, 72, 4, 2, -47),
            (-82, -21, 67, 1, 0.7, -51),
        ],
        0.295,
        "temple",
        34,
        8,
        1.32,
    )
    q.add(
        "Close",
        [
            (4, 69, 72, 0.24, 0.2, 0),
            (12, 78, 80, 3, 2, 7),
            (26, 82, 85, 5, 4, 19),
            (39, 80, 85, 6, 4, 15),
            (54, 72, 78, 7, 5, -13),
            (67, 62, 65, 9, 7, -29),
            (77, 50, 58, 8, 6, -33),
            (84, 34, 58, 7, 6, -5),
            (89, 14, 67, 6, 5, 38),
            (89, -9, 72, 7, 5, 51),
            (91, -27, 65, 6, 5, 43),
            (94, -42, 53, 5, 4, 12),
            (87, -56, 37, 2, 2, -13),
        ],
        0.271,
        "temple",
        36,
        7,
        1.21,
    )
    q.add(
        "Right line",
        [
            (2, 71, 72, 0.3, 0.3, 0),
            (-9, 79, 74, 3, 2, -22),
            (-25, 84, 72, 4, 3, 1),
            (-39, 84, 65, 4, 3, 38),
            (-50, 79, 54, 4, 3, 63),
            (-59, 76, 43, 3, 2, 44),
            (-72, 68, 38, 3, 2, 11),
            (-84, 57, 38, 3, 2, -16),
            (-94, 39, 41, 4, 2.5, -37),
            (-97, 18, 47, 4, 3, -36),
            (-98, -1, 48, 3, 2, 2),
            (-95, -14, 42, 0.4, 0.3, 10),
        ],
        0.259,
        "temple",
        24,
        8,
        1.15,
    )
    q.add(
        "Left line",
        [
            (8, 68, 69, 0.38, 0.25, 2),
            (19, 78, 73, 3, 2, -14),
            (35, 84, 73, 5, 3, -2),
            (47, 81, 69, 5, 3, 14),
            (60, 76, 57, 5, 3, -12),
            (71, 69, 45, 5, 3, -37),
            (83, 60, 39, 5, 3, -24),
            (92, 46, 41, 6, 4, 6),
            (94, 30, 47, 6, 4, 33),
            (93, 10, 52, 5, 3, 51),
            (92, -7, 52, 2, 1, 40),
            (86, -16, 48, 0.5, 0.3, 36),
        ],
        0.282,
        "temple",
        30,
        7,
        1.18,
    )
    q.add(
        "Overtake",
        [
            (-61, 56, 36, 0.5, 0.5, -24),
            (-72, 64, 33, 2, 2, -52),
            (-85, 59, 31, 4, 3, -34),
            (-96, 46, 34, 5, 3, -9),
            (-103, 29, 44, 6, 4, 28),
            (-102, 11, 53, 6, 4, 34),
            (-103, -6, 57, 5, 4, 4),
            (-104, -23, 52, 4, 3, -19),
            (-103, -38, 37, 2, 1.5, -15),
            (-94, -40, 30, 0.3, 0.2, 2),
        ],
        0.27,
        "temple",
        26,
        7,
        1.24,
    )
    q.add(
        "Eave",
        [
            (43, 70, 63, 0.5, 0.4, 1),
            (56, 75, 51, 3, 2, -27),
            (68, 73, 36, 4, 3, -43),
            (81, 63, 28, 5, 3, -34),
            (91, 48, 26, 5, 4, 0),
            (99, 30, 32, 6, 4, 22),
            (102, 10, 41, 6, 4, 39),
            (99, -6, 51, 5, 3, 14),
            (95, -17, 54, 0.7, 0.4, -11),
        ],
        0.249,
        "temple",
        28,
        7,
        1.32,
    )
    return q.finish()


def silhouette(s, hug=False):
    q = Locks(s, "Turn", "15   ·   顶部发旋   /   Crown turn", 3512)
    q.flow = q.tight = True
    if hug:
        q.origins = {
            "Leeward": [
                (8, 64, 79, 0.27, 0.2, -11),
                (18, 72, 90, 5, 3, -27),
                (33, 72, 96, 7, 5, -6),
                (46, 63, 95, 8, 6, 12),
                (59, 50, 88, 11, 8, 26),
                (69, 33, 80, 12, 11, 18),
                (76, 16, 74, 13, 11, 7),
                (84, -4, 71, 13, 10, 7),
                (93, -24, 63, 11, 8, 29),
                (93, -43, 51, 8, 6, 51),
                (89, -62, 33, 4, 2, 47),
                (81, -68, 23, 0.5, 0.4, 43),
            ],
            "Windward": [
                (4, 51, 89, 0.35, 0.15, -11),
                (-5, 60, 104, 5, 4, -31),
                (-19, 57, 114, 9, 7, -9),
                (-37, 46, 116, 10, 8, 17),
                (-52, 30, 110, 11, 8, 38),
                (-64, 12, 101, 11, 8, 34),
                (-73, -5, 93, 12, 9, 14),
                (-82, -22, 81, 13, 10, -4),
                (-88, -41, 71, 13, 10, -33),
                (-88, -57, 65, 12, 9, -39),
                (-92, -74, 54, 10, 7, -18),
                (-92, -84, 38, 5, 4, 11),
                (-79, -89, 25, 1, 0.5, 18),
            ],
            "After the part": [
                (5, 65, 77, 0.2, 0.13, 0),
                (-5, 73, 90, 3, 2, 4),
                (-20, 76, 98, 6, 5, 21),
                (-39, 72, 98, 8, 6, 40),
                (-57, 59, 91, 10, 8, 18),
                (-70, 44, 82, 13, 10, -17),
                (-80, 27, 75, 14, 10, -24),
                (-88, 7, 74, 13, 10, -32),
                (-91, -16, 73, 11, 8, -18),
                (-95, -36, 66, 10, 7, 10),
                (-98, -55, 56, 7, 4, 26),
                (-91, -69, 35, 1, 0.7, 34),
            ],
            "Hook": [
                (2, -3, 105, 1, 1, 5),
                (-4, -14, 123, 7, 4, 23),
                (-14, -28, 126, 9, 6, 7),
                (-28, -44, 121, 14, 9, -14),
                (-39, -65, 112, 15, 10, -31),
                (-42, -89, 98, 14, 11, -41),
                (-37, -109, 82, 16, 10, -26),
                (-26, -126, 62, 15, 10, 8),
                (-15, -137, 44, 11, 7, 29),
                (-6, -139, 25, 7, 4, 37),
                (-3, -127, 11, 1, 1, 27),
            ],
            "Return": [
                (-12, -21, 109, 2, 1, 9),
                (1, -32, 123, 8, 6, -8),
                (20, -44, 122, 13, 8, -25),
                (25, -61, 115, 16, 11, -14),
                (17, -83, 103, 16, 11, 19),
                (10, -105, 90, 14, 10, 31),
                (7, -125, 70, 13, 9, 36),
                (15, -132, 47, 13, 10, 14),
                (21, -131, 27, 10, 7, -21),
                (21, -127, 15, 5, 3, -33),
                (17, -112, 7, 1, 1, -26),
            ],
        }

        # Rest the outer edge of each lifted crown section against the skull-side row.
        def nest(tag, nodes):
            if tag in q.origins:
                return nodes
            points = []
            for x, y, z, a, b, rot in nodes:
                w = smooth((abs(x) - 42) / 32)
                points.append(
                    (
                        float(x * (1 - 0.06 * w)),
                        y,
                        float(z - 4 * w),
                        float(a * (1 + 0.20 * w)),
                        float(b * (1 + 0.18 * w)),
                        rot,
                    )
                )
            return points

        q.drape = nest
    q.add(
        "After the part",
        [
            (5, 65, 77, 0.2, 0.13, 0),
            (-5, 73, 90, 3, 2, 4),
            (-20, 76, 98, 6, 4, 21),
            (-39, 72, 98, 8, 6, 40),
            (-57, 60, 91, 10, 8, 18),
            (-71, 44, 82, 12, 9, -17),
            (-83, 28, 76, 12, 8, -41),
            (-92, 6, 77, 10, 8, -49),
            (-93, -18, 77, 9, 7, -32),
            (-91, -39, 66, 7, 5, 10),
            (-87, -53, 52, 4, 2, 38),
            (-80, -66, 38, 1, 0.7, 51),
        ],
        0.25,
        "head",
        38,
        7,
        1.24,
    )
    q.add(
        "Windward",
        [
            (4, 51, 89, 0.35, 0.15, -11),
            (-5, 57, 105, 5, 3, -31),
            (-19, 55, 113, 9, 6, -9),
            (-37, 46, 116, 10, 7, 17),
            (-54, 29, 110, 11, 7, 38),
            (-64, 11, 103, 10, 8, 34),
            (-74, -4, 95, 12, 9, 14),
            (-87, -18, 84, 11, 8, -4),
            (-95, -36, 73, 11, 7, -33),
            (-98, -55, 67, 10, 7, -46),
            (-99, -72, 55, 7, 5, -31),
            (-98, -82, 41, 4, 2, 11),
            (-89, -86, 28, 1, 0.5, 18),
        ],
        0.27,
        "head",
        40,
        7,
        1.29,
    )
    q.add(
        "Long diagonal",
        [
            (4, 28, 103, 0.4, 0.2, 1),
            (-5, 33, 122, 4, 3, 25),
            (-21, 30, 128, 8, 5, 19),
            (-40, 17, 123, 10, 8, -18),
            (-48, 0, 119, 11, 7, -39),
            (-49, -22, 115, 12, 8, -54),
            (-60, -42, 108, 12, 8, -18),
            (-71, -60, 97, 12, 9, 14),
            (-80, -78, 82, 11, 9, 38),
            (-86, -87, 65, 12, 9, 37),
            (-85, -91, 48, 8, 6, -5),
            (-77, -94, 28, 1, 1, -28),
        ],
        0.249,
        "head",
        42,
        7,
        1.26,
    )
    q.add(
        "Leeward",
        [
            (8, 64, 79, 0.27, 0.2, -11),
            (18, 72, 90, 5, 3, -27),
            (33, 72, 96, 7, 5, -6),
            (46, 65, 98, 8, 5, 34),
            (60, 50, 92, 11, 8, 32),
            (70, 32, 86, 11, 8, 9),
            (83, 13, 81, 9, 8, -12),
            (91, -5, 75, 9, 7, -2),
            (95, -23, 60, 9, 6, 33),
            (96, -43, 47, 7, 4, 51),
            (88, -53, 32, 3, 2, 47),
        ],
        0.251,
        "head",
        38,
        7,
        1.36,
    )
    q.add(
        "Off centre",
        [
            (5, 46, 93, 0.3, 0.2, 0),
            (13, 56, 104, 5, 3, -16),
            (26, 58, 108, 7, 5, -36),
            (45, 47, 107, 10, 7, -17),
            (57, 27, 103, 11, 7, 6),
            (63, 6, 100, 11, 8, 26),
            (73, -12, 93, 9, 8, 36),
            (83, -25, 85, 11, 9, 18),
            (91, -43, 71, 12, 8, 7),
            (94, -62, 55, 9, 7, -28),
            (88, -75, 42, 6, 3, -41),
            (79, -86, 31, 0.7, 0.3, -22),
        ],
        0.266,
        "head",
        38,
        7,
        1.31,
    )
    q.add(
        "Left turn",
        [
            (3, 18, 109, 0.25, 0.18, -9),
            (13, 25, 122, 5, 4, -34),
            (28, 23, 125, 8, 5, -29),
            (42, 14, 121, 11, 8, 3),
            (51, -4, 114, 12, 8, 25),
            (60, -28, 108, 10, 7, 44),
            (67, -49, 99, 10, 8, 28),
            (70, -69, 89, 12, 9, -9),
            (75, -82, 76, 12, 8, -28),
            (81, -88, 56, 10, 7, -22),
            (82, -90, 33, 7, 6, 18),
            (73, -92, 17, 1, 1, 37),
        ],
        0.249,
        "head",
        40,
        7,
        1.31,
    )
    q.add(
        "Hook",
        [
            (1, -13, 107, 1, 1, 8),
            (-4, -18, 124, 6, 3, 22),
            (-16, -30, 128, 8, 5, 8),
            (-34, -47, 120, 11, 7, -8),
            (-40, -68, 112, 13, 9, -32),
            (-34, -88, 101, 14, 9, -49),
            (-17, -108, 86, 15, 10, -26),
            (-3, -124, 67, 14, 9, 8),
            (4, -136, 48, 11, 7, 29),
            (2, -141, 29, 8, 5, 53),
            (-8, -135, 15, 0.8, 0.4, 71),
        ],
        0.242,
        "head",
        42,
        7,
        1.24,
    )
    q.add(
        "Return",
        [
            (-8, -27, 112, 2, 1, 9),
            (2, -38, 126, 8, 5, -8),
            (23, -52, 120, 10, 7, -38),
            (29, -72, 112, 13, 8, -14),
            (26, -91, 100, 14, 9, 19),
            (18, -108, 84, 12, 8, 31),
            (14, -124, 62, 12, 8, 36),
            (20, -131, 40, 12, 8, 14),
            (29, -128, 25, 7, 5, -21),
            (36, -114, 15, 0.6, 0.25, -33),
        ],
        0.259,
        "head",
        42,
        7,
        1.28,
    )
    return q.finish()


def sprout(s):
    """Short, tapered groups leaving the true skin just ahead of the cap."""
    q = Locks(s, "Rim", "16   ·   发缘   /   Hairline", 17267)
    q.flow = q.tight = True
    _, tr = head_surface(s)
    center = np.array([0.0, -14.0, 2.0])
    edge = np.array([list(p.co) for p in s.objects["Hair_Under"].data.vertices[:216]]) * [1000, -1000, 1000]
    ray = unit(edge - center)
    rim = np.degrees(np.arcsin(ray[:, 2]))
    rng = np.random.default_rng(9331)
    U = rng.uniform
    for hand, side in ((-1, "R"), (1, "L")):
        for i in range(76):
            g = (i + U(0.08, 0.92)) / 76.0
            lon = hand * (0.32 + g * 74.3) + 2.9 * (1 - smooth(g / 0.47))
            edge_el = np.interp(lon, np.arange(216) * 360 / 216, rim, period=360.0)
            medial = 1.0 - smooth(g / 0.35)
            temple = smooth((g - 0.36) / 0.44)
            fold = 1.51 + 0.84 * cos(12 * pi * g + 0.3 * hand) + 0.48 * cos(24 * pi * g + hand)
            lat = edge_el - fold - U(0.2, 2.6) + 0.85 * temple
            advance = U(9.0, 16.0) + 5.0 * temple
            rise = U(8.0, 12.0) + medial * 2.3 - temple * 5.3
            width = U(0.86, 1.54) * (1 - 0.26 * medial)
            depth = U(0.68, 1.06)
            tone = U(0.178, 0.252)
            for j in range(2):
                tag = f"{side} {i:02d}" + ("a" if not j else "b")
                a = lon + hand * j * U(0.24, 0.76)
                b = lat + j * U(-1.6, 1.3)
                size = 1.0 if j == 0 else U(0.25, 0.54)
                width0 = width * size
                height0 = depth * size
                sweep = advance * U(0.87, 1.17)
                bend = U(-1.5, 1.0) * temple
                kick = U(1.8, 4.7) + medial * U(1.0, 3.4)
                roll = U(-43, 30)
                knots = []
                for u in [0.0, 0.11, 0.26, 0.44, 0.7, 1.0]:
                    t = np.radians(a + hand * (sweep * u - bend * sin(pi * u)))
                    p = np.radians(b + rise * (u + 0.112 * sin(pi * u)) + 0.38 * j * sin(pi * u))
                    radial = np.array([sin(t) * cos(p), cos(t) * cos(p), sin(p)])
                    root = np.array(tr.ray_cast(center, radial)[0])
                    offset = (
                        -0.31 + 0.53 * smooth(u / 0.28) + kick * smooth(u / 0.79) + 1.6 * medial * sin(u * pi)
                    )
                    xyz = root + radial * offset
                    intensity = np.interp(
                        u, [0, 0.11, 0.26, 0.44, 0.7, 1.0], [0.14, 0.49, 0.78, 1.0, 0.81, 0.08]
                    )
                    knots.append(
                        tuple(
                            map(
                                float,
                                (
                                    *xyz,
                                    width0 * intensity,
                                    height0 * intensity,
                                    roll * (1 - u) + u * 14 * hand,
                                ),
                            )
                        )
                    )
                q.add(
                    tag,
                    knots,
                    tone * (1 + 0.12 * j),
                    "head",
                    10 if not j else 7,
                    3,
                    0.22,
                    ([0, 0.33, 0.79, 1.0], [1.42, 1.12, 0.96, 0.88]),
                )
    return q.finish()


def hairline(s, light=False):
    """Small sweeps between the hair mass and the forehead, then over each sideburn."""
    q = Locks(s, "Rim", "16   ·   发缘   /   Hairline", 3414)
    q.flow = q.tight = True
    if light:
        q.origins["R inner temple"] = [
            (-45, 64, 49, 0.2, 0.2, 0),
            (-51, 68, 41, 1.5, 0.8, -2),
            (-55, 68, 33, 1.8, 1.0, 6),
            (-60, 65, 28, 1.9, 1.2, 4),
            (-65, 57, 21, 2.1, 1.3, -13),
            (-71, 38, 11, 2.5, 1.3, 3),
        ]
        q.origins["R inside"] = [
            (6, 70, 71, 0.2, 0.1, -13),
            (-4, 75, 74, 3.2, 2.1, -22),
            (-17, 80, 71.9, 4.8, 3.8, -16),
            (-31, 78, 64, 5.5, 4.7, 13),
            (-44, 76, 50, 5.2, 3.6, 8),
            (-54, 70, 35, 5.1, 3.5, -12),
        ]
        q.origins["R left edge"] = [
            (-16, 74, 69, 0.1, 0.1, 0),
            (-25, 78, 65, 1.6, 0.6, 14),
            (-35, 78, 59, 2.4, 1.4, 7),
            (-43, 76, 46, 2.5, 1.8, -8),
            (-52, 73, 35, 2.0, 1.3, -24),
        ]
        q.origins["L right edge"] = [
            (11, 72, 70, 0.2, 0.1, 0),
            (18, 76, 69, 1.8, 0.86, -9),
            (29, 78, 64, 2.3, 1.6, 17),
            (41, 75, 53, 2, 1.1, 28),
            (51, 74, 43, 1.1, 0.8, 31),
        ]
        q.origins["L inner temple"] = [
            (45, 64, 50, 0.4, 0.2, 0),
            (48, 72, 39, 1.5, 1.0, 14),
            (51, 73, 30, 1.7, 0.9, -5),
            (56, 70, 23, 1.8, 1.0, -7),
        ]
    q.add(
        "R inside",
        [
            (6, 71, 71, 0.3, 0.2, -13),
            (-4, 75, 74, 3.2, 2.1, -22),
            (-17, 79, 72, 4.6, 3.2, -16),
            (-31, 78, 64, 5.5, 4.1, 13),
            (-43, 76, 50, 5.4, 3.6, 8),
            (-52, 70, 33, 5.4, 3.5, -12),
            (-66, 52, 21, 5.2, 3.6, -37),
            (-76, 30, 13, 4, 3, -14),
            (-78, 10, 16, 0.5, 0.25, 10),
        ],
        0.213,
        "head",
        32,
        8,
        1.34,
    )
    q.add(
        "L inside",
        [
            (2, 71, 71, 0.3, 0.2, 13),
            (9, 74, 73, 2.7, 1.8, 22),
            (21, 77, 71, 4.8, 3.1, 13),
            (34, 78, 64, 5.7, 3.5, -4),
            (44, 77, 51, 5.4, 3.8, -22),
            (50, 74, 37, 5.9, 3.4, -3),
            (58, 65, 24, 5.7, 3.7, 18),
            (70, 44, 13, 6, 3.3, 31),
            (73, 18, 10, 1, 0.8, 22),
        ],
        0.228,
        "head",
        32,
        8,
        1.36,
    )
    q.add(
        "R left edge",
        [
            (-21, 73, 67, 0.2, 0.16, 0),
            (-26, 76, 65, 1.6, 0.6, 14),
            (-35, 77, 59, 2.4, 1.4, 7),
            (-43, 77, 46, 2.7, 1.8, -8),
            (-50, 73, 35, 2.4, 1.5, -24),
            (-57, 63, 29, 1, 0.6, -42),
            (-64, 52, 26, 0.1, 0.1, -47),
        ],
        0.263,
        "face",
        18,
        8,
        0.75,
    )
    q.add(
        "L right edge",
        [
            (11, 72, 70, 0.2, 0.1, 0),
            (18, 77, 68, 1.8, 0.86, -9),
            (29, 78, 64, 2.3, 1.6, 17),
            (40, 79, 53, 2, 1.1, 28),
            (50, 79, 43, 1.1, 0.9, 31),
            (60, 69, 35, 0.12, 0.1, 14),
        ],
        0.261,
        "face",
        18,
        8,
        0.72,
    )
    q.add(
        "L inner temple",
        [
            (44, 67, 50, 0.4, 0.2, 0),
            (47, 72, 39, 2.1, 1.1, 14),
            (49, 75, 29, 1.9, 1.2, -5),
            (54, 70, 22, 2.5, 1.3, -7),
            (63, 58, 18, 2.7, 1.7, 17),
            (68, 46, 15, 1.8, 0.92, 19),
            (73, 26, 12, 0.2, 0.1, 8),
        ],
        0.211,
        "head",
        20,
        8,
        0.94,
    )
    q.add(
        "R inner temple",
        [
            (-42, 68, 52, 0.3, 0.2, 0),
            (-47, 72, 40, 2, 1, 11),
            (-49, 74, 28, 2.8, 1.4, 18),
            (-54, 71, 23, 3.3, 2.6, 4),
            (-63, 58, 16, 3.1, 1.7, -9),
            (-71, 38, 11, 3.1, 1.4, -3),
            (-79, 16, 9, 0.4, 0.1, 5),
        ],
        0.226,
        "head",
        22,
        8,
        1.0,
    )
    for hand, side in ((-1, "R"), (1, "L")):

        def draw(tag, nodes, tone, count=20, *, hand=hand, side=side):
            q.add(
                side + " " + tag,
                [(x * hand, y, z, w, h, r * hand) for x, y, z, w, h, r in nodes],
                tone,
                "temple",
                count,
                7,
                0.73,
            )

        b = 2.7 * hand
        if light:
            draw(
                "border",
                [
                    (76, 26, 9, 1, 0.7, 7),
                    (77, 18, 4, 5.1, 2.5, 6),
                    (76, 10, 0, 5.8, 2.4, 16),
                    (74, 6, -4, 4.1, 2.1, 11),
                    (73, 4, -8, 2.6, 1.5, -6),
                    (72, 4.5, -11, 1.3, 0.96, -13),
                    (71.6, 5.5, -14 + b, 0.14, 0.12, -11),
                ],
                0.207,
                21,
            )
            draw(
                "soft",
                [
                    (74, 13, 5, 2.6, 1.5, 4),
                    (75, 5, 1, 4.1, 2.1, -11),
                    (74, 1, -4, 2.7, 1.6, -7),
                    (73, 1, -7, 1.7, 0.84, 9),
                    (72, 4, -11, 0.79, 0.58, 14),
                    (72, 7, -16, 0.11, 0.1, 7),
                ],
                0.225,
                18,
            )
            draw(
                "split",
                [
                    (74, 20, 4, 2.4, 1.4, 8),
                    (76, 12, -1, 2.3, 1.5, -7),
                    (75, 7, -6, 1.7, 1.0, -32),
                    (73.7, 7, -11, 1.15, 0.5, -32),
                    (73, 11, -17, 0.43, 0.27, 0),
                    (73, 13 - b * 0.6, -20 + b, 0.09, 0.07, 20),
                ],
                0.231,
                15,
            )
            draw(
                "veil",
                [
                    (73, 21, 6, 1, 0.9, 31),
                    (75, 15, -1, 2.2, 1.25, -10),
                    (74, 10, -6, 2.3, 1.1, -6),
                    (73, 9, -12, 1.6, 0.64, -21),
                    (72, 10, -16, 0.49, 0.35, -17),
                    (72.6, 12 - b, -22 + b, 0.1, 0.065, 0),
                ],
                0.205,
                16,
            )
            for tag, points in [
                (
                    "low",
                    [
                        (72, 31, 9, 1.1, 0.6, 0),
                        (75, 20, 3, 2.2, 1.7, -8),
                        (74.2, 14, -3, 1.7, 1.0, 12),
                        (73, 14, -10, 0.99, 0.53, 21),
                        (72.2, 18 + b, -17, 0.36, 0.27, -4),
                        (73, 18 + 2 * b, -23 - b, 0.08, 0.07, 0),
                    ],
                ),
                (
                    "curve",
                    [
                        (73, 22, 3, 1, 0.65, 13),
                        (75, 16, -3, 0.77, 0.55, -7),
                        (74, 14, -9, 0.55, 0.34, -20),
                        (73.5, 15, -14, 0.39, 0.29, -10),
                        (74, 17 + b, -19, 0.21, 0.17, 0),
                        (74, 16 + b, -25 - b, 0.08, 0.07, 8),
                    ],
                ),
                (
                    "flick",
                    [
                        (68, 44, 16, 0.3, 0.2, 10),
                        (71, 42, 7, 0.55, 0.3, 0),
                        (72, 40, 2, 0.47, 0.33, 17),
                        (71.6, 36, -2, 0.4, 0.28, 8),
                        (72.2, 27, -8, 0.24, 0.2, -14),
                        (71.5, 24 + b, -15, 0.075, 0.07, -20),
                    ],
                ),
            ]:
                q.origins[side + " " + tag] = [
                    (x * hand, y, z, w, h, r * hand) for x, y, z, w, h, r in points
                ]
        draw(
            "sideburn",
            [
                (63, 48, 23, 1, 0.7, 2),
                (69, 44, 14, 5, 2, 12),
                (72, 35, 7, 6, 2.4, 16),
                (74, 23, -0.5, 5.6, 2.8, -17),
                (73, 16, -5, 3, 1.8, -16),
                (72, 12 + b, -13, 0.35, 0.16, 18),
            ],
            0.193,
            22,
        )
        draw(
            "turn",
            [
                (60, 58, 21, 0.2, 0.1, 0),
                (66, 50, 16, 2, 0.86, 11),
                (70, 43, 9, 2.1, 0.89, 9),
                (72, 35, 1, 2.6, 1.4, -5),
                (72.7, 24, -5, 2, 1, -11),
                (72.4, 18, -8, 0.96, 0.62, 9),
                (71, 14, -14 + b, 0.17, 0.12, 23),
            ],
            0.237,
        )
        draw(
            "low",
            [
                (72, 31, 9, 1.1, 0.6, 0),
                (75, 20, 3, 2.2, 1.7, -8),
                (74.2, 14, -3, 1.9, 1.1, 12),
                (73, 13, -11, 1.45, 0.72, 21),
                (72, 15 + b, -18, 0.69, 0.49, -4),
                (72, 17 + b, -21 + b, 0.09, 0.08, 0),
            ],
            0.227,
            16,
        )
        draw(
            "curve",
            [
                (73, 22, 3, 1, 0.65, 13),
                (75, 16, -3, 1.2, 0.84, -7),
                (73, 12, -11, 0.86, 0.51, -20),
                (72, 14, -14, 0.59, 0.46, -10),
                (73, 21 + b, -19, 0.28, 0.23, 0),
                (72, 23 + b, -24 - b, 0.08, 0.07, 8),
            ],
            0.243,
            13,
        )
        draw(
            "flick",
            [
                (68, 44, 16, 0.3, 0.2, 10),
                (71, 42, 7, 0.84, 0.5, 0),
                (72, 40, 2, 0.69, 0.43, 17),
                (71.6, 36, -2, 0.55, 0.35, 8),
                (72.2, 27, -9, 0.31, 0.23, -14),
                (71.5, 24 + b, -15, 0.075, 0.07, -20),
            ],
            0.215,
            11,
        )
    return q.finish()


def parting(s, inset=False, settle=False):
    """A broken part slightly to the wearer's left. Some roots cross at the crown."""
    q = Locks(s, "Part", "17   ·   分缝   /   Parting", 730)
    q.flow = q.tight = True
    if inset:

        def lower(name, nodes):
            if "fringe" in name:
                return nodes
            drop = 2.8 if "first" in name else (5.2 if "Crown" in name else 4.1)
            out = []
            for i, (x, y, z, w, h, a) in enumerate(nodes):
                ease = min(1, i * 0.7)
                factor = drop * ease
                out.append(
                    (
                        x,
                        y - max(0, y * 0.008 * factor),
                        z - factor,
                        w * 1.22 + 0.74 * ease,
                        h + 0.88 * ease,
                        a,
                    )
                )
            return out

        q.drape = lower
    q.add(
        "R fringe",
        [
            (4.5, 70.0, 71.2, 0.28, 0.21, 2),
            (0, 76, 73.6, 2.4, 1.5, -12),
            (-10, 80, 74.1, 3.2, 2.3, 0),
            (-21, 82, 71.3, 4.3, 2.7, 15),
            (-34, 81, 63.2, 4.1, 2.8, 9),
            (-44, 78, 51, 2.6, 1.8, -8),
            (-54, 73, 36, 1.45, 0.98, -19),
            (-64, 56, 32, 0.12, 0.11, -8),
        ],
        0.242,
        "head",
        22,
        7,
        1.15,
    )
    q.add(
        "L fringe",
        [
            (3, 70, 72, 0.43, 0.18, 9),
            (8, 76.1, 75, 2, 1.5, -6),
            (16, 81.6, 78, 2.7, 2.4, -9),
            (29, 83.6, 77, 3, 2.6, -23),
            (39, 83, 71, 3.6, 2.4, -18),
            (51, 76, 61, 2.5, 1.3, 13),
            (64, 59, 48, 0.67, 0.55, 43),
            (74, 43, 43, 0.1, 0.1, 55),
        ],
        0.281,
        "head",
        23,
        7,
        1.1,
    )
    q.add(
        "R first",
        [
            (6, 65, 74, 0.5, 0.37, -6),
            (3, 72, 79, 3.1, 2.2, -12),
            (-3, 76, 86, 4.6, 3.2, 19),
            (-17, 78, 91, 5.5, 3.7, 24),
            (-35, 76, 89, 4.6, 3.6, 7),
            (-46, 74, 80, 4.8, 3.3, -12),
            (-58, 65, 64, 3.5, 2, -33),
            (-71, 46, 55, 0.43, 0.24, -13),
        ],
        0.273,
        "head",
        26,
        8,
        1.2,
    )
    q.add(
        "L first",
        [
            (4, 65, 75, 0.3, 0.2, -3),
            (7, 70, 80, 3.1, 2.5, 12),
            (12, 73, 86, 4, 3.1, -7),
            (22, 76, 92, 4.8, 2.9, -19),
            (33, 75, 93, 4.4, 2.8, -8),
            (47, 69, 85, 5.6, 4, 12),
            (56, 60, 75, 2.9, 2.4, 24),
            (63, 50, 62, 0.5, 0.25, 31),
        ],
        0.253,
        "head",
        26,
        7,
        1.33,
    )
    q.add(
        "L second",
        [
            (5, 55, 82, 0.36, 0.17, 0),
            (5, 61, 92, 3.1, 2.1, 11),
            (12, 63, 101, 5.1, 3.4, 17),
            (21, 62, 105, 5.8, 4.2, -9),
            (35, 54, 106, 5.4, 3.5, -16),
            (47, 41, 102, 5.1, 3.4, -23),
            (59, 31, 91, 4.2, 2.2, -12),
            (67, 19, 75, 0.52, 0.23, 4),
        ],
        0.265,
        "head",
        27,
        8,
        1.2,
    )
    q.add(
        "R second",
        [
            (5, 46, 86, 0.41, 0.3, -3),
            (4, 52, 99, 3.7, 2.9, 9),
            (-3, 55, 107, 4.2, 3.4, -12),
            (-17, 56, 114, 6.1, 3.7, -22),
            (-31, 53, 113, 5.8, 3.3, 8),
            (-46, 45, 104, 4.7, 3.3, 16),
            (-59, 33, 91, 4.4, 2.9, 5),
            (-67, 15, 74, 0.42, 0.32, -7),
        ],
        0.248,
        "head",
        28,
        7,
        1.35,
    )
    q.add(
        "L third",
        [
            (4, 35, 94, 0.3, 0.21, 0),
            (4, 41, 108, 4, 2.6, 11),
            (10, 44, 115, 5.3, 3.3, -8),
            (21, 46, 118, 6.1, 4.2, -19),
            (32, 45, 118, 5.8, 4.3, -17),
            (46, 34, 113, 5, 3.6, 4),
            (56, 19, 104, 4, 2.9, 8),
            (64, 1, 88, 1, 0.72, 9),
        ],
        0.261,
        "head",
        26,
        7,
        1.41,
    )
    q.add(
        "R third",
        [
            (4, 29, 95, 0.43, 0.26, 0),
            (2, 34, 112, 4.8, 3.2, 17),
            (-10, 32, 124, 6.2, 4.2, 9),
            (-26, 25, 128, 6, 3.8, -4),
            (-40, 13, 125, 6.1, 4.2, -11),
            (-51, 3, 115, 5, 3.5, -27),
            (-63, -6, 101, 3.1, 1.8, -17),
            (-73, -23, 85, 0.43, 0.27, 12),
        ],
        0.27,
        "head",
        30,
        8,
        1.3,
    )
    q.add(
        "L crown",
        [
            (3.0, 16, 99, 0.4, 0.3, -2),
            (5, 18, 114, 4.8, 3, 15),
            (11, 20, 124, 6.7, 4.7, 14),
            (22, 19, 129, 6.7, 4.5, 9),
            (33, 15, 128, 6.6, 4.3, -11),
            (42, 5, 124, 5.1, 3.4, -21),
            (47, -13, 118, 3.9, 3.2, -19),
            (50, -30, 105, 0.61, 0.39, 3),
        ],
        0.274,
        "head",
        27,
        8,
        1.39,
    )
    q.add(
        "Crown",
        [
            (7, -2, 101, 0.44, 0.18, 4),
            (3, 1, 116, 4.9, 3.9, 2),
            (-4, 0, 127, 5.3, 4.1, -12),
            (-16, -6, 134, 6.1, 3.8, -21),
            (-29, -14, 132, 7.1, 4.7, -11),
            (-42, -29, 126, 6.3, 4.1, 6),
            (-52, -49, 114, 5.7, 3.4, 13),
            (-63, -60, 99, 4.1, 2.8, 12),
            (-73, -68, 82, 0.66, 0.39, 9),
        ],
        0.244,
        "head",
        30,
        7,
        1.43,
    )
    q.add(
        "Crown return",
        [
            (0, -9, 104, 1, 0.6, 0),
            (4, -14, 120, 4.3, 3.2, 4),
            (15, -17, 130, 6.7, 4.3, 13),
            (28, -23, 130.5, 8, 5.1, -6),
            (39, -36, 125, 8.3, 5.5, -19),
            (41, -53, 118, 7.7, 4.1, -27),
            (37, -69, 110, 5.6, 3.9, -9),
            (36, -82, 94, 3.3, 2, 24),
            (41, -96, 77, 0.5, 0.4, 31),
        ],
        0.258,
        "head",
        29,
        7,
        1.21,
    )
    if inset:
        q.drape = None
        q.add(
            "Downstroke",
            [
                (3, 2, 99, 2, 1, 6),
                (4, -5, 114, 6, 3, 28),
                (6, -18, 126, 8, 4.2, 11),
                (5, -37, 127, 9, 5.2, -8),
                (0, -55, 124, 8.3, 5.7, -18),
                (-6, -74, 114, 6.9, 4.3, -23),
                (-8, -94, 99, 4.6, 3.4, -2),
                (-7, -111, 78, 0.5, 0.4, 11),
            ],
            0.234,
            "head",
            26,
            7,
            1.26,
        )
        q.add(
            "Counter",
            [
                (6, 1, 112, 1.2, 1.1, -3),
                (9, -8, 121, 4.0, 2.9, 7),
                (9, -21, 128, 4.1, 2.8, 18),
                (4, -36, 131, 5.3, 3.7, 19),
                (-2, -50, 129, 5, 3, -7),
                (-12, -64, 117, 4.3, 2.9, -28),
                (-15, -77, 104, 0.95, 0.56, -23),
            ],
            0.269,
            "head",
            24,
            7,
            1.26,
        )
        if settle:
            q.add(
                "Under fringe",
                [
                    (4, 71.0, 71.7, 0.31, 0.2, -13),
                    (-4, 75, 73, 1.7, 1.0, 12),
                    (-12, 78, 72, 2.7, 2.0, 2),
                    (-19, 79, 70, 2.4, 1.8, 21),
                    (-28, 79, 65, 2.4, 1.6, 14),
                    (-37, 79, 56, 1.6, 1.0, -23),
                    (-44, 76, 48, 0.13, 0.1, -7),
                ],
                0.225,
                "face",
                19,
                7,
                1.1,
            )
        _, tree = head_surface(s)
        rng = np.random.default_rng(3038)
        for hand, side, count in ((-1, "R", 17), (1, "L", 16)):
            for i in range(count):
                a = i / (count - 1)
                y = 69.0 - a * 74 + rng.uniform(-1.72, 1.0) + hand * 0.37
                part = 4.3 + sin(0.129 * y + 1.5) + 1.2 * cos(0.071 * y)
                x = part + hand * rng.uniform(0.14, 1.39)
                z = tree.ray_cast((x, y, 190.0), (0.0, 0.0, -1.0))[0][2]
                bend = sin(10 * a + hand * 0.8)
                move = 0.09 + 0.72 * (1.0 - a) ** 1.43
                rise = (13.2 + a * 15.2 + rng.uniform(-2.3, 3.5)) * (0.6 + 0.4 * smooth(a / 0.18))
                width = rng.uniform(2.8, 5.1)
                if settle:
                    rise *= 0.64 + 0.08 * a
                    move *= 0.74
                    width *= 1.04
                    x += hand * 0.14
                knots = []
                shift = rng.uniform(-2.7, 3.2)
                for u in (0.0, 0.15, 0.33, 0.49, 0.66, 0.81, 1.0):
                    dx = x + hand * (
                        0.33 * u + 18 * u ** (1.71 if settle else 2.26) + 0.6 * u * sin(6 * u + a * 11)
                    )
                    h = rise * sin(u * pi * 0.67)
                    dy = y + h * move + u * (shift + bend * 6.5) - 4 * u**2
                    dz = z - 0.83 + h - 6 * u**4
                    f = np.interp(u, [0, 0.2, 0.45, 0.72, 1.0], [0.04, 0.49, 1.0, 0.91, 0.22])
                    knots.append(
                        [
                            float(t)
                            for t in (
                                dx,
                                dy,
                                dz,
                                width * f,
                                (width * 0.5 + 0.36) * f,
                                hand * (8 + 23 * sin(0.5 * u + 17 * a)),
                            )
                        ]
                    )
                q.add(f"{side} root {i:02d}", knots, rng.uniform(0.19, 0.256), "head", 16, 5, 1.1)
    return q.finish()


def current(s, lift=False, ebb=False, raised=False, sway=False):
    """Narrow curls cross the fall out of phase with the foundation."""
    q = Locks(s, "Current", "18   ·   斜卷   /   Cross currents", 2111)
    q.flow = q.tight = True
    if lift:
        q.origins["Rear left"] = [
            (77, -71, 11, 1, 0.7, 19),
            (84, -74, -13, 4.9, 3.5, 32),
            (86, -76, -38, 6.1, 4.9, 18),
            (78, -72, -62, 7.1, 4.8, 4),
            (72, -73, -83, 7.5, 4.4, -12),
            (73, -82, -104, 7, 4.7, -22),
            (77, -96, -124, 7.5, 4.0, -41),
            (78, -113, -144, 6.2, 4.0, -62),
            (74, -119, -162, 5.2, 3.5, -86),
            (73, -123, -176, 5.0, 4.2, -106),
            (73, -125, -190, 4.8, 3.4, -131),
            (67, -120, -204, 3.3, 2.2, -157),
            (54, -113, -217, 2.2, 1.4, -172),
            (47, -110, -230, 1.1, 0.9, -180),
            (47, -110, -242, 0.1, 0.07, -202),
        ]
        q.origins["Behind the tie"] = [
            (19, -138, 14, 0.8, 0.58, 3),
            (30, -145, -14, 5, 4, -6),
            (36, -155, -36, 6, 4, -11),
            (30, -160, -57, 7, 4.1, 11),
            (22, -157, -78, 7.5, 4.6, 29),
            (20, -164, -96, 7, 4.9, 48),
            (26, -174, -112, 7.2, 4.7, 71),
            (39, -178, -130, 7.1, 4.7, 94),
            (46, -170, -146, 6.9, 4.7, 117),
            (43, -170, -166, 6.2, 4.0, 144),
            (32, -167, -186, 5.3, 3.7, 169),
            (21, -161, -202, 4.2, 2.9, 186),
            (17, -155, -220, 2.6, 1.9, 202),
            (19, -150, -235, 1.5, 0.82, 210),
            (24, -141, -244, 0.13, 0.11, 228),
        ]
        q.origins["Cross the fall"] = [
            (-11, -142, 9, 1, 0.9, 1),
            (-21, -156, -17, 4.3, 3.2, -17),
            (-21, -157, -39, 6.2, 3.9, -27),
            (-13, -161, -62, 6.1, 4.2, -6),
            (-14, -164, -87, 7.7, 5.4, 31),
            (-26, -166, -107, 7.4, 4.3, 52),
            (-33, -173, -128, 7.2, 4.6, 74),
            (-29, -177, -144, 7.2, 4.8, 98),
            (-14, -183, -163, 6.9, 4.7, 125),
            (-6, -184, -182, 6.4, 4.3, 138),
            (-10, -182, -198, 5.4, 3.4, 155),
            (-21, -176, -213, 4.0, 2.4, 166),
            (-32, -168, -225, 2.1, 1.3, 184),
            (-38, -157, -238, 0.13, 0.11, 198),
        ]
        q.origins["Behind ear"] = [
            (-76, -44, 21, 1, 1, 14),
            (-84, -51, 1, 5, 3, 15),
            (-91, -61, -22, 6.1, 4, -3),
            (-96, -68, -44, 6, 4.1, -17),
            (-95, -65, -60, 6, 4, -29),
            (-97, -53, -75, 6.8, 4, -44),
            (-104, -41, -91, 7.3, 4.8, -53),
            (-113, -38, -110, 7.6, 4.9, -41),
            (-119, -43, -128, 7.8, 4.7, -19),
            (-127, -47, -145, 7.6, 5, 13),
            (-139, -35, -163, 6.8, 4.2, 37),
            (-149, -11, -177, 5.8, 3.9, 61),
            (-154, 8, -192, 5.2, 3.7, 89),
            (-147, 27, -210, 4.6, 2.9, 113),
            (-135, 38, -219, 3.1, 2.1, 138),
        ]
        q.origins["Outward"] = [
            (-79, -58, -3, 0.3, 0.21, -2),
            (-82, -55, -24, 3.4, 2.1, 15),
            (-83, -46, -48, 4.7, 2.8, 38),
            (-80, -31, -67, 5.1, 3.3, 34),
            (-72, -23, -88, 5.7, 3.7, 8),
            (-74, -17, -109, 6.3, 4.2, -26),
            (-90, -11, -126, 7.2, 4.9, -49),
            (-108, -1, -142, 7.4, 4.8, -46),
            (-115, 19, -158, 7.3, 4.7, -26),
            (-108, 34, -172, 6.6, 4.2, -8),
            (-94, 39, -181, 5.1, 3.3, 23),
            (-81, 47, -190, 3.7, 2.6, 43),
            (-75, 50, -203, 2.2, 1.7, 79),
            (-83, 51, -218, 1.0, 0.67, 104),
        ]
    if ebb:
        q.origins["Rear left"] = [
            (76, -71, 11, 1, 0.7, 19),
            (83, -73, -13, 4.6, 3.4, 32),
            (84, -73, -38, 5.7, 4.7, 18),
            (76, -72, -62, 6.1, 4.6, 4),
            (69, -77, -83, 6.8, 4.3, -12),
            (70, -86, -104, 6.7, 4.5, -22),
            (72, -99, -124, 6.8, 4.0, -41),
            (74, -113, -144, 5.4, 4.0, -62),
            (73, -119, -162, 4.8, 3.3, -86),
            (72, -124, -176, 4.2, 3.7, -106),
            (71, -126, -190, 3.8, 2.7, -131),
            (66, -119, -204, 2.9, 1.9, -157),
            (56, -114, -217, 1.9, 1.3, -172),
            (49, -110, -230, 0.75, 0.45, -180),
            (47, -110, -242, 0.09, 0.07, -202),
        ]
        q.origins["Behind the tie"] = [
            (19, -138, 14, 0.8, 0.58, 3),
            (26, -142, -14, 4.8, 3.3, -8),
            (32, -152, -36, 5.4, 3.5, -17),
            (25, -155, -57, 6.1, 4.2, 4),
            (17, -157, -78, 7.7, 5.0, 31),
            (16, -161, -96, 7.8, 5.0, 56),
            (23, -171, -112, 7.7, 5.3, 87),
            (36, -177, -130, 7.1, 4.8, 107),
            (43, -169, -146, 6.7, 4.3, 128),
            (42, -166, -166, 5.2, 3.8, 151),
            (34, -165, -183, 4.3, 3.0, 177),
            (22, -163, -200, 3.7, 2.5, 199),
            (15, -155, -219, 2.1, 1.6, 208),
            (16, -150, -236, 1.1, 0.6, 213),
            (22, -142, -247, 0.13, 0.08, 222),
        ]
        q.origins["Cross the fall"] = [
            (5, -143, 6, 1, 0.9, -8),
            (-2, -151, -20, 3.3, 2.7, -13),
            (-10, -154, -43, 5.3, 3.9, -20),
            (-22, -153, -59, 8.3, 5.6, -9),
            (-28, -158, -78, 10.3, 6.4, 17),
            (-28, -162, -99, 10.6, 7.1, 32),
            (-18, -167, -119, 9.5, 6.3, 58),
            (-6, -164, -138, 8.3, 5.3, 73),
            (-2, -172, -155, 7.8, 4.7, 92),
            (-8, -181, -172, 6.3, 4.1, 112),
            (-20, -181, -187, 4.9, 3.7, 124),
            (-31, -175, -202, 3.6, 2.3, 143),
            (-38, -167, -219, 1.9, 1.3, 164),
            (-35, -159, -238, 0.13, 0.11, 178),
        ]
    if raised:
        q.origins["Cross the fall"] = [
            (8, -142, 5, 1, 0.9, 3),
            (-3, -153, -18, 3.3, 2.7, -16),
            (-12, -158, -40, 5.5, 3.9, -20),
            (-22, -161, -56, 7.8, 5.1, -12),
            (-28, -165, -75, 8.7, 6.2, 12),
            (-27, -170, -96, 8.5, 6.4, 23),
            (-19, -175, -116, 7.9, 5.3, 37),
            (-7, -176, -136, 7.2, 4.7, 51),
            (-5, -180, -155, 6.3, 4.2, 75),
            (-11, -184, -174, 5.1, 3.8, 93),
            (-23, -180, -188, 4.1, 3.1, 112),
            (-33, -174, -202, 2.9, 2.1, 127),
            (-38, -167, -219, 1.3, 0.7, 157),
            (-35, -159, -238, 0.13, 0.11, 178),
        ]
    if sway:
        q.origins["Cross the fall"] = [
            (1, -139, 7, 1.1, 0.9, -10),
            (-6, -150, -17, 3.7, 2.8, -21),
            (-9, -156, -38, 6.1, 4.2, -33),
            (-15, -158, -56, 8.7, 5.4, -21),
            (-18, -159, -74, 10.0, 6.7, 2),
            (-15, -163, -95, 10.3, 6.3, 6),
            (-7, -167, -114, 9.1, 5.9, 18),
            (-1, -169, -131, 8.1, 5.3, 26),
            (-2, -174, -147, 7.2, 4.9, 42),
            (-10, -180, -163, 6.7, 4.0, 63),
            (-22, -179, -180, 6.0, 3.7, 89),
            (-31, -174, -197, 4.2, 2.7, 120),
            (-31, -165, -217, 1.9, 1.3, 157),
            (-24, -156, -231, 0.16, 0.11, 178),
        ]
        q.origins["Behind the tie"][8:] = [
            (41, -172, -146, 6.7, 4.4, 122),
            (40, -172, -167, 5.4, 4.0, 136),
            (31, -167, -185, 4.2, 3.2, 166),
            (21, -162, -201, 2.7, 2.0, 194),
            (15, -155, -216, 1.5, 1.0, 212),
            (19, -147, -227, 0.63, 0.41, 224),
            (30, -142, -237, 0.08, 0.07, 234),
        ]
    q.add(
        "Behind ear",
        [
            (-76, -44, 21, 1, 1, 14),
            (-84, -51, 1, 5, 3, 15),
            (-91, -61, -22, 7, 4, -3),
            (-92, -68, -44, 7.2, 5, -17),
            (-91, -65, -60, 6, 4, -29),
            (-93, -53, -75, 6.8, 4, -44),
            (-101, -41, -91, 7.8, 5.6, -53),
            (-111, -38, -110, 8.8, 6.1, -41),
            (-116, -43, -128, 8.7, 5.1, -19),
            (-121, -47, -145, 8, 5, 13),
            (-133, -35, -163, 7.7, 4.8, 37),
            (-146, -11, -177, 6.8, 4.5, 61),
            (-154, 8, -192, 6.1, 4, 89),
            (-147, 27, -210, 5.1, 3.1, 113),
            (-135, 38, -219, 3.1, 2.1, 138),
            (-119, 44, -224, 1.3, 0.7, 161),
            (-108, 44, -230, 0.17, 0.13, 188),
        ],
        0.271,
        [-1.0, 0.21, 0.08],
        30,
        8,
        1.44,
    )
    q.add(
        "Outward",
        [
            (-79, -58, -3, 0.3, 0.21, -2),
            (-82, -55, -24, 3.4, 2.1, 15),
            (-83, -47, -48, 5.7, 3.2, 38),
            (-80, -35, -67, 6.1, 3.9, 34),
            (-71, -28, -88, 6.3, 4.1, 8),
            (-74, -22, -109, 7.7, 5, -26),
            (-90, -17, -126, 7.9, 5.6, -49),
            (-108, -6, -142, 8.2, 5.2, -46),
            (-115, 15, -158, 8.1, 4.2, -26),
            (-108, 32, -172, 7.9, 4.6, -8),
            (-94, 39, -181, 6.2, 4.3, 23),
            (-81, 47, -190, 4.7, 3.3, 43),
            (-75, 50, -203, 3.4, 2.2, 79),
            (-83, 51, -218, 1.31, 1.1, 104),
            (-101, 49, -225, 0.15, 0.11, 142),
        ],
        0.248,
        [-0.28, 1.0, 0.18],
        30,
        8,
        1.42,
    )
    q.add(
        "Inward",
        [
            (-103, 9, -157, 0.4, 0.3, 20),
            (-95, 32, -169, 3.4, 2.2, -5),
            (-78, 47, -181, 5.1, 3.8, -26),
            (-65, 58, -198, 6.7, 4.5, -33),
            (-67, 68, -216, 7.3, 4.2, -11),
            (-83, 74, -230, 7.2, 4.6, 15),
            (-104, 68, -239, 6.9, 4.0, 32),
            (-116, 57, -250, 5.3, 3.5, 57),
            (-119, 44, -262, 4.1, 2.9, 91),
            (-111, 33, -275, 2.8, 1.7, 113),
            (-97, 31, -279, 1.4, 1, 147),
            (-86, 34, -278, 0.1, 0.09, 175),
        ],
        0.284,
        [-0.28, 1.0, 0.18],
        26,
        8,
        1.3,
    )
    q.add(
        "Rear left",
        [
            (49, -78, -12, 1, 0.5, 19),
            (61, -80, -36, 6, 4, 32),
            (65, -79, -59, 7.9, 5.0, 18),
            (68, -83, -86, 9.3, 6.1, 4),
            (70, -91, -109, 8.4, 5.8, -13),
            (66, -110, -127, 9, 5.9, -18),
            (62, -125, -146, 8.8, 6.2, -39),
            (58, -135, -170, 7.2, 4.2, -57),
            (60, -136, -188, 6.2, 4.5, -74),
            (65, -131, -207, 5.6, 3.8, -94),
            (63, -119, -226, 4.8, 3.3, -111),
            (54, -109, -241, 3.8, 2.6, -136),
            (44, -107, -252, 2.2, 1.3, -160),
            (40, -112, -262, 0.8, 0.6, -189),
            (43, -116, -269, 0.1, 0.1, -214),
        ],
        0.252,
        [1.0, -0.21, 0.06],
        29,
        8,
        1.3,
    )
    q.add(
        "Behind the tie",
        [
            (31, -118, -3, 2, 1.6, 11),
            (45, -134, -23, 5.8, 3.7, -6),
            (46, -139, -42, 7.3, 5.4, -9),
            (35, -141, -61, 7.7, 5.4, 11),
            (22, -145, -78, 8.0, 5.3, 29),
            (17, -154, -97, 7.0, 4.8, 51),
            (21, -165, -112, 8.1, 5.7, 76),
            (37, -168, -130, 8.5, 5.2, 98),
            (46, -159, -145, 8.0, 4.4, 117),
            (45, -154, -165, 6.3, 4.0, 144),
            (35, -157, -182, 6.1, 3.3, 168),
            (22, -162, -196, 5.3, 3.0, 185),
            (15, -152, -217, 3.2, 2.1, 197),
            (17, -146, -234, 1.6, 1.1, 208),
            (23, -141, -244, 0.19, 0.13, 228),
        ],
        0.257,
        [0.23, -1.0, 0.12],
        31,
        8,
        1.33,
    )
    q.add(
        "Cross the fall",
        [
            (-18, -141, -9, 0.6, 0.48, -12),
            (-24, -150, -27, 4.7, 3.2, -19),
            (-20, -156, -45, 7.1, 4.2, -27),
            (-11, -162, -65, 7.7, 4.8, -3),
            (-13, -165, -87, 8.7, 5.4, 32),
            (-26, -166, -107, 7.7, 4.9, 53),
            (-33, -170, -128, 7.9, 5.2, 74),
            (-29, -173, -144, 8.2, 5.3, 98),
            (-14, -171, -163, 7.1, 4.2, 125),
            (-6, -164, -182, 7.1, 4.7, 138),
            (-10, -157, -198, 6.2, 4.1, 155),
            (-18, -151, -210, 4.1, 2.2, 167),
            (-35, -139, -219, 2.1, 1.3, 181),
            (-42, -132, -233, 0.21, 0.13, 182),
        ],
        0.205 if ebb else 0.267,
        [-0.12, -1.0, 0.02],
        32,
        8,
        1.41 if ebb else 1.47,
    )
    return q.finish()


def etch(s, width=1.0, lift=1.0, count=1.0):
    """Follow the real sculpt, sweeping finer relief obliquely over broad locks."""
    import json

    from mathutils.bvhtree import BVHTree

    q = Locks(s, "Relief", "19   ·   发纹   /   Fine locks", 4190)
    q.flow = q.tight = True
    rng = np.random.default_rng(3581)
    U = rng.uniform
    # Work from the actual, shaped sections, including their natural compression
    # on the inside of a fold. Keep accents only on exposed arcs of the hair.
    source = []
    vertices = []
    triangles = []
    vbase = 0
    for label in (
        "Crest",
        "Forelock",
        "Temples",
        "Braid",
        "Knot",
        "Sweeps",
        "Nape",
        "Rapids",
        "Cascade",
        "Silk",
        "Turn",
        "Rim",
        "Part",
        "Current",
    ):
        o = s.objects["Hair_" + label]
        mesh = o.data
        p = np.empty(len(mesh.vertices) * 3, "f")
        mesh.vertices.foreach_get("co", p)
        xyz = p.reshape(-1, 3) * [1000.0, -1000.0, 1000.0]
        tris = np.empty(len(mesh.loop_triangles) * 3, "i")
        mesh.loop_triangles.foreach_get("vertices", tris)
        triangles.append(tris.reshape(-1, 3) + vbase)
        vertices.append(xyz)
        vbase += len(xyz)
        start = 0
        for guide in json.loads(o["guides_mm"]):
            n, m = guide["sections"], guide["sides"]
            end = start + n * m
            if m >= 22 and n >= 29 and max(v[3] for v in guide["knots"]) >= 4.0:
                source.append((label, guide["name"], xyz[start:end].reshape(n, m, 3)))
            start = end
    exterior = BVHTree.FromPolygons(np.vstack(vertices), np.vstack(triangles), all_triangles=True)
    for label, name, rings in source:
        n, m = rings.shape[:2]
        center = rings.mean(1)
        # The first harmonics recover each ring's broad and narrow axes,
        # without assuming the roll at the two ends is the same.
        circle = np.arange(m) * 2 * pi / m
        wide = 2.0 * np.einsum("nmi,m->ni", rings, cos(circle)) / m
        thin = 2.0 * np.einsum("nmi,m->ni", rings, sin(circle)) / m
        span = np.linalg.norm(wide, axis=1)
        deep = np.linalg.norm(thin, axis=1)
        area = np.sqrt(deep * span)

        def facing(track, *, center=center, label=label):
            here = center[track]
            radial = here.copy()
            radial[1] += 15.0
            radial[2] = max(radial[2], -9.0)
            if label in ("Current", "Cascade") and radial[2] < 0:
                radial[1] += 43.0
            return unit(radial)

        length = np.cumsum(np.r_[0, np.linalg.norm(np.diff(center, axis=0), axis=1)])
        strong = np.percentile(area, 70)
        stock = (1.8 + 0.084 * strong + min(1.75, length[-1] * 0.0039)) * count
        groups = round(stock * U(0.81, 1.11))
        for a in range(groups):
            extent = U(0.39, 0.89) if n < 100 else U(0.26, 0.66)
            start = U(0.035, max(0.05, 0.965 - extent))
            if a == 0:
                start = max(0.035, start * 0.42)
            first = int(start * n)
            last = min(n - 2, int((start + extent) * n))
            if last - first < 14:
                continue
            mid = (first + last) // 2
            axis = facing(mid)
            phi = np.arctan2(thin[mid] @ axis, wide[mid] @ axis)
            phi += ((a + 0.5) / groups - 0.5) * 2.46 + U(-0.22, 0.22)
            drift = U(-0.64, 0.64)
            phase = U(0.0, 2 * pi)
            arc = U(0.1, 0.38)
            spread = U(0.75, 1.52) * min(1.58, strong / 7.6) ** 0.54
            hue = U(0.227, 0.324)
            adjacent = 1 if U(0.0, 1.0) < 0.39 else 0
            companion = U(0.15, 0.29) * (1 if U(0.0, 1.0) > 0.5 else -1.0)
            for b in range(1 + adjacent):
                left = first + b * int(U(-0.13, 0.09) * (last - first))
                right = last + b * int(U(-0.12, 0.1) * (last - first))
                left = max(1, left)
                right = min(n - 2, right)
                section = np.unique(
                    np.linspace(left, right, max(9, int((right - left) / 3.2) + 1)).round().astype(int)
                )
                u = (section - section[0]) / (section[-1] - section[0])
                gesture = (
                    phi
                    + arc * sin(4.85 * u + phase)
                    + drift * (u - 0.5)
                    + b * companion * (0.74 + 0.49 * sin(u * 6 + phase))
                )
                location = gesture * (m / (2 * pi))
                floor = np.floor(location)
                slot = floor.astype(int) % m
                ring0 = rings[section, slot]
                ring1 = rings[section, (slot + 1) % m]
                path = ring0 + (ring1 - ring0) * (location - floor)[:, None]
                side = unit(path - center[section])
                peak = sin(u * pi) ** 0.78
                taper = (0.07 + 0.93 * peak) * np.minimum(1.0, area[section] / 4.7)
                rise = spread * (0.47 if b else 1.0)
                offset = (
                    lift * rise * (U(0.03, 0.59) * peak - 0.86 * (1 - smooth(np.minimum(u, 1 - u) / 0.24)))
                )
                path = path + side * offset[:, None]
                # Relax the angular changes between sections, preserving
                # the narrow inner edges where a curved strand tucks in.
                for _ in range(2):
                    path[1:-1] = 0.16 * path[:-2] + 0.68 * path[1:-1] + 0.16 * path[2:]
                exposed = 0
                for p, r, w in zip(path[1:-1], side[1:-1], taper[1:-1]):
                    hit = exterior.ray_cast(p + r * 300.0, -r, 307.0)
                    if hit[0] and hit[3] > 300.0 - (0.85 + rise * w):
                        exposed += 1
                if exposed < 2:
                    continue
                knots = []
                base = rise * width * U(0.91, 1.18)
                slant = U(-42, 42)
                for v, r, p in zip(u, taper, path):
                    half = (
                        base * r * (0.951 + 0.186 * sin(7.0 * v + phase) + 0.061 * cos(12.0 * v + 2 * phase))
                    )
                    knots.append(
                        [float(c) for c in (*p, half, half * 0.64, slant + 34 * sin(v * pi * 1.52 + phase))]
                    )
                tag = f"{label} {name} {a}" + ("b" if b else "a")
                q.add(tag, knots, hue * (1.0 - 0.19 * b), axis.tolist(), 8 if b else 11, 3, 0.44)
    return q.finish()


def feather(q, tag, spine, tone=0.264, axis="head", companions=2, fan=1.3, seed=854, sides=11, steps=6):
    """A loose principal strand with a few small, divergent threads."""
    p = np.array(spine, dtype=float)
    _, w, h = frame(p[:, :3], axis)
    t = np.r_[0, np.cumsum(np.linalg.norm(np.diff(p[:, :3], axis=0), axis=1))]
    u = t / t[-1]
    rng = np.random.default_rng(seed)
    U = rng.uniform
    for i in range(companions + 1):
        if i == 0:
            path = p[:, :3]
            radius = p[:, 3]
            value = tone
        else:
            sign = 1.0 if i % 2 else -1.0
            phi = U(0.0, pi * 2)
            cross = fan * (0.2 + 0.8 * smooth(u / 0.24)) * U(0.7, 1.32)
            dw = sign * cross * (0.67 + 0.72 * sin(u * 9 + phi) + 0.29 * cos(u * 5.2 + 0.7 * phi))
            dh = cross * (0.14 + 0.66 * cos(u * 6.94 + phi))
            path = p[:, :3] + w * dw[:, None] + h * dh[:, None]
            radius = np.minimum(0.49, p[:, 3] * U(0.18, 0.47))
            value = tone * U(0.83, 1.17)
        knots = []
        roll = U(-19.0, 19.0)
        for xyz, r, v in zip(path, radius, u):
            knots.append([float(c) for c in (*xyz, r, 0.66 * r, roll + sin(v * 5.0 + 0.4) * 24.0)])
        q.add(
            tag + " " + str(i),
            knots,
            value,
            axis,
            sides if i == 0 else 7,
            steps if i == 0 else max(4, steps - 2),
            0.51 if not i else 0.14,
        )


def trace(s):
    q = Locks(s, "Strays", "20   ·   鬓边散发   /   At the temples", 1093)
    q.flow = q.tight = True
    feather(
        q,
        "R loose edge",
        [
            (-8, 78, 74, 0.18),
            (-18, 80, 69, 1.3),
            (-32, 80, 60, 1.8),
            (-41, 79, 49, 1.4),
            (-47, 78, 34, 1.38),
            (-54, 77, 25, 1.12),
            (-62, 73, 19, 0.97),
            (-68, 64, 13, 0.77),
            (-71, 52, 3, 0.42),
            (-70, 45, -8, 0.17),
            (-72, 41, -13, 0.08),
        ],
        0.237,
        "face",
        2,
        1.84,
        41,
        13,
        8,
    )
    feather(
        q,
        "R wisp",
        [
            (-47, 74, 48, 0.4),
            (-51, 76, 36, 1.1),
            (-56, 75, 21, 1.3),
            (-63, 68, 11, 0.85),
            (-70, 58, 6, 0.83),
            (-74, 48, -3, 0.72),
            (-74, 42, -15, 0.38),
            (-72, 39, -23, 0.18),
            (-71, 34, -27, 0.08),
        ],
        0.243,
        "temple",
        1,
        1.46,
        312,
        11,
        7,
    )
    feather(
        q,
        "R turn",
        [
            (-30, 81, 69, 0.4),
            (-40, 85, 63, 1.44),
            (-51, 85, 49, 1.62),
            (-64, 82, 35, 1.51),
            (-75, 75, 27, 1.1),
            (-85, 60, 23, 0.84),
            (-91, 45, 24, 0.66),
            (-95, 33, 28, 0.51),
            (-99, 22, 33, 0.09),
        ],
        0.301,
        "head",
        2,
        2.44,
        711,
        13,
        8,
    )
    feather(
        q,
        "L loose edge",
        [
            (8, 76, 74, 0.16),
            (19, 80, 70, 1.42),
            (30, 81, 62, 1.8),
            (40, 82, 50, 1.77),
            (46, 81, 37, 1.57),
            (52, 79, 28, 1.18),
            (60, 76, 20, 0.88),
            (64, 68, 13, 0.64),
            (65, 60, 6, 0.34),
            (64, 57, 1, 0.15),
            (65, 53, -5, 0.072),
        ],
        0.252,
        "face",
        2,
        1.84,
        92,
        14,
        8,
    )
    feather(
        q,
        "L swept back",
        [
            (24, 79, 70, 0.21),
            (39, 83, 63, 1.24),
            (48, 82, 51, 1.38),
            (57, 79, 36, 1.6),
            (67, 76, 27, 1.49),
            (79, 67, 20, 1.23),
            (91, 50, 20, 0.92),
            (96, 33, 26, 0.74),
            (100, 21, 32, 0.5),
            (101, 11, 39, 0.11),
        ],
        0.281,
        "head",
        2,
        2.74,
        81,
        13,
        8,
    )
    feather(
        q,
        "L wisp",
        [
            (57, 66, 27, 0.28),
            (61, 70, 20, 0.73),
            (67, 67, 10, 0.77),
            (70, 60, 5, 0.69),
            (71, 51, -2, 0.59),
            (69, 46, -13, 0.39),
            (69, 43, -18, 0.15),
            (70, 39, -24, 0.068),
        ],
        0.235,
        "head",
        1,
        1.3,
        1395,
        10,
        7,
    )
    feather(
        q,
        "L loop",
        [
            (68, 52, 18, 0.5),
            (75, 57, 12, 1.19),
            (80, 57, 2, 1.46),
            (85, 52, -7, 1.13),
            (87, 42, -17, 1.1),
            (87, 30, -32, 0.85),
            (81, 23, -47, 0.68),
            (79, 23, -57, 0.39),
            (80, 22, -68, 0.17),
            (85, 20, -76, 0.063),
        ],
        0.26,
        "temple",
        2,
        2.13,
        314,
        12,
        7,
    )
    feather(
        q,
        "Split R",
        [
            (4, 71, 72, 0.13),
            (-2, 76, 72, 0.91),
            (-9, 78, 71, 0.96),
            (-15, 80, 69, 0.72),
            (-24, 81, 66, 0.51),
            (-30, 81, 62, 0.2),
            (-36, 80, 57, 0.07),
        ],
        0.221,
        "face",
        3,
        1.04,
        42,
    )
    feather(
        q,
        "Split L",
        [
            (4, 71, 72, 0.12),
            (8, 76, 72, 0.73),
            (15, 79, 70, 0.86),
            (21, 81, 67, 0.68),
            (28, 82, 63, 0.52),
            (34, 81, 58, 0.24),
            (38, 80, 53, 0.08),
        ],
        0.229,
        "face",
        2,
        0.92,
        78,
    )
    return q.finish()


def air(s, hug=False, seat=False):
    """Small lifted arcs leave and rejoin the large sweeps at unequal intervals."""
    if seat:
        remove(s, ["Hair_Arcs"])
    q = Locks(s, "Arcs", "21   ·   额顶与侧拱   /   Loose arcs", 9482)
    q.flow = q.tight = True
    if hug:

        def resolve_arcs(tag, nodes):
            group, rank = tag.rsplit(" ", 1)
            pts = np.array(nodes)
            x, y, z, r, d, _ = pts.T
            u = np.linspace(0.0, 1.0, len(pts))
            c = sin(pi * u)

            def move(dx, dy, dz, amount, peak=0.5):
                a = amount * c * np.exp(-0.5 * ((u - peak) / 0.22) ** 2)
                x[:] += dx * a
                y[:] += dy * a
                z[:] += dz * a

            scale = 0.63
            if group == "R high":
                move(-4, 7, 7, 1.0, 0.36)
                scale = 0.83
            if group == "R skylight":
                move(-9, -3, 6, 1.0, 0.51)
            if group == "L skylight":
                move(-4, -11, 2, 1.0, 0.34)
                scale = 0.85
            if group == "L return":
                move(-9, 1, -5, 1.0, 0.55)
            if group == "R temple":
                move(4, 2, 3, 1.0, 0.6)
                scale = 0.67
            if group == "R upper":
                move(-3, -3, -4, 1.0, 0.65)
                scale = 0.76
            if group == "R skirt":
                move(3, -4, -6, 1.0, 0.57)
                move(6, -1, 2, 1.0, 0.82)
                scale = 0.57
            if group == "R bend":
                move(11, 6, -2, 1.0, 0.54)
                move(5, 0, -4, 1.0, 0.78)
                scale = 0.55
            if group == "L lift":
                move(-8, 0, -3, 1.0, 0.73)
                scale = 0.88
            if group == "L temple":
                move(-6, -5, -4, 1.0, 0.53)
                move(-4, -2, 4, 1.0, 0.87)
                scale = 0.51
            if group == "L edge":
                move(-10, -1, -3, 1.0, 0.55)
                move(-6, -1, -6, 1.0, 0.74)
                scale = 0.61
            if group == "L curl":
                move(-12, 1, 3, 1.0, 0.51)
                move(-6, 0, 0, 1.0, 0.28)
                scale = 0.48
            if group == "L braid":
                move(1, -4, 1, 1.0, 0.44)
            if group == "R braid":
                move(6, 2, 6, 1.0, 0.54)
            if int(rank):
                # A fine line may cross back over the parent, then leave it at a different height.
                phase = 1.6 * int(rank) + y[0] * 0.09
                x[:] += 1.67 * c * sin(phase + 9 * u)
                y[:] += 2.33 * c * cos(0.6 * phase + 6.3 * u)
                z[:] += 3.13 * c * cos(phase + 5 * u)
            r[:] *= scale
            d[:] *= scale
            if seat:
                anchor = {
                    "R temple": (0.42, 4.36, 0.21),
                    "R upper": (-0.23, -2.69, 3.46),
                    "L lift": (4.32, 2.05, -3.61),
                    "L curl": (-4.55, -0.22, 1.84),
                }
                if group in anchor:
                    pts[0, :3] += anchor[group]
                    pts[1, :3] += np.asarray(anchor[group]) * 0.27
            return pts.tolist()

        q.drape = resolve_arcs
    feather(
        q,
        "R high",
        [
            (-4, 61, 94, 0.3),
            (-6, 48, 109, 1.32),
            (-15, 32, 125, 1.65),
            (-28, 18, 133, 1.21),
            (-41, 6, 131, 0.84),
            (-55, -8, 118, 0.53),
            (-60, -21, 100, 0.32),
            (-63, -28, 87, 0.1),
        ],
        0.311,
        "head",
        2,
        3.0,
        868,
    )
    feather(
        q,
        "R skylight",
        [
            (-25, 26, 116, 0.3),
            (-32, 16, 129, 0.85),
            (-39, 1, 133, 0.86),
            (-45, -19, 126, 0.71),
            (-56, -38, 118, 0.62),
            (-60, -52, 100, 0.36),
            (-59, -59, 84, 0.15),
        ],
        0.287,
        "head",
        2,
        2.72,
        467,
    )
    feather(
        q,
        "L skylight",
        [
            (2, 47, 98, 0.22),
            (9, 48, 110, 1.3),
            (21, 39, 122, 1.35),
            (37, 24, 130, 1.49),
            (53, 8, 124, 1.03),
            (68, -10, 108, 0.8),
            (76, -26, 97, 0.51),
            (79, -46, 76, 0.1),
        ],
        0.319,
        "head",
        2,
        2.33,
        629,
    )
    feather(
        q,
        "L return",
        [
            (10, 14, 119, 0.24),
            (14, 8, 130, 0.7),
            (20, -3, 136, 0.87),
            (31, -21, 134, 0.61),
            (42, -39, 123, 0.37),
            (51, -51, 107, 0.1),
        ],
        0.282,
        "head",
        1,
        2.52,
        722,
    )
    feather(
        q,
        "R temple",
        [
            (-14, 74, 79, 0.43),
            (-31, 84, 83, 1.16),
            (-52, 80, 77, 1.64),
            (-70, 71, 62, 1.36),
            (-84, 56, 57, 1.18),
            (-94, 37, 60, 1.32),
            (-98, 18, 65, 1.0),
            (-95, -1, 69, 0.86),
            (-85, -25, 66, 0.24),
        ],
        0.294,
        "head",
        3,
        3.24,
        268,
        12,
        7,
    )
    feather(
        q,
        "R upper",
        [
            (-9, 70, 83, 0.44),
            (-14, 70, 100, 0.9),
            (-25, 63, 110, 1.26),
            (-47, 53, 113, 1.2),
            (-66, 44, 104, 0.81),
            (-73, 21, 87, 0.27),
        ],
        0.276,
        "head",
        2,
        2.64,
        714,
        12,
        7,
    )
    feather(
        q,
        "R skirt",
        [
            (-38, 79, 62, 0.4),
            (-52, 83, 48, 1.23),
            (-73, 74, 34, 1.83),
            (-88, 61, 33, 1.62),
            (-98, 47, 36, 1.19),
            (-109, 29, 48, 0.96),
            (-111, 11, 53, 0.77),
            (-107, -6, 46, 0.59),
            (-100, -18, 33, 0.36),
            (-96, -33, 21, 0.09),
        ],
        0.324,
        "temple",
        2,
        3.37,
        142,
        12,
        7,
    )
    feather(
        q,
        "R bend",
        [
            (-98, 5, 28, 0.18),
            (-101, 3, 43, 0.53),
            (-102, -5, 58, 0.78),
            (-108, -17, 67, 1.21),
            (-116, -32, 61, 1.27),
            (-122, -44, 45, 0.99),
            (-121, -53, 28, 0.64),
            (-111, -58, 18, 0.38),
            (-94, -60, 17, 0.14),
        ],
        0.271,
        "temple",
        2,
        3.37,
        33,
        12,
        7,
    )
    feather(
        q,
        "L lift",
        [
            (5, 67, 87, 0.21),
            (17, 76, 91, 1.92),
            (34, 74, 93, 1.84),
            (55, 64, 86, 1.39),
            (73, 53, 79, 1.17),
            (85, 38, 80, 1.14),
            (90, 24, 84, 0.83),
            (86, 3, 86, 0.18),
        ],
        0.318,
        "head",
        3,
        2.81,
        107,
        12,
        7,
    )
    feather(
        q,
        "L temple",
        [
            (56, 71, 57, 0.21),
            (69, 74, 43, 0.98),
            (83, 62, 40, 1.46),
            (92, 47, 47, 1.25),
            (102, 30, 63, 1.16),
            (106, 16, 72, 1.15),
            (104, 1, 75, 0.87),
            (95, -16, 66, 0.52),
            (88, -25, 54, 0.17),
        ],
        0.313,
        "head",
        2,
        2.87,
        712,
        12,
        7,
    )
    feather(
        q,
        "L edge",
        [
            (53, 69, 44, 0.31),
            (72, 71, 31, 1.35),
            (89, 58, 27, 1.78),
            (103, 37, 31, 1.3),
            (113, 20, 44, 0.91),
            (115, 6, 50, 0.81),
            (112, -10, 48, 0.61),
            (101, -24, 39, 0.24),
        ],
        0.281,
        "temple",
        2,
        2.81,
        831,
        12,
        7,
    )
    feather(
        q,
        "L curl",
        [
            (89, 8, 23, 0.22),
            (101, 9, 19, 0.89),
            (109, 0, 17, 0.85),
            (116, -16, 23, 0.89),
            (115, -34, 37, 0.72),
            (112, -46, 45, 0.68),
            (104, -59, 47, 0.48),
            (97, -62, 44, 0.13),
        ],
        0.293,
        "temple",
        2,
        3.29,
        719,
        11,
        7,
    )
    feather(
        q,
        "L braid",
        [
            (88, -27, 60, 0.26),
            (101, -38, 68, 1.3),
            (106, -61, 66, 1.42),
            (104, -81, 53, 1.16),
            (97, -96, 32, 0.87),
            (83, -109, 17, 0.55),
            (72, -107, 13, 0.12),
        ],
        0.263,
        "temple",
        2,
        2.78,
        718,
        11,
        7,
    )
    feather(
        q,
        "R braid",
        [
            (-95, -16, 31, 0.21),
            (-110, -29, 29, 1.04),
            (-117, -49, 23, 1.03),
            (-112, -70, 16, 1.32),
            (-101, -90, 14, 1.09),
            (-87, -104, 22, 0.81),
            (-73, -105, 32, 0.42),
            (-64, -97, 37, 0.10),
        ],
        0.284,
        "temple",
        3,
        2.63,
        933,
        11,
        7,
    )
    return q.finish()


def drift(s, graze=False, fold=False):
    q = Locks(s, "Drift", "22   ·   耳后散卷   /   Loose lengths", 3262)
    q.flow = q.tight = True
    if graze:
        # The low outer arcs emerge from, and brush back into, the broad volumes.
        anchors = {
            "R near": [
                (-74, -59, 8),
                (-79, -56, -8),
                (-85, -45, -19),
                (-86, -38, -39),
                (-84, -33, -53),
                (-80, -27, -78),
                (-82, -23, -95),
                (-92, -20, -111),
            ],
            "R loose": [
                (-93, -38, 17),
                (-97, -43, -2),
                (-100, -46, -24),
                (-106, -44, -41),
                (-112, -38, -53),
                (-114, -29, -69),
                (-108, -28, -82),
                (-101, -37, -89),
                (-96, -46, -98),
                (-97, -57, -106),
            ],
            "R behind": [
                (-92, -57, 2),
                (-95, -66, -19),
                (-100, -73, -35),
                (-101, -81, -48),
                (-99, -89, -63),
                (-108, -91, -78),
                (-123, -77, -97),
                (-131, -62, -115),
                (-135, -50, -126),
                (-131, -39, -139),
                (-129, -34, -148),
            ],
            "R shoulder": [
                (-91, -54, -67),
                (-100, -39, -79),
                (-110, -33, -95),
                (-121, -31, -113),
                (-130, -34, -136),
                (-140, -30, -150),
                (-146, -16, -166),
                (-144, 4, -180),
                (-137, 18, -189),
                (-126, 25, -191),
            ],
            "R fly": [
                (-100, -36, -90),
                (-112, -33, -108),
                (-127, -27, -122),
                (-141, -19, -138),
                (-147, -10, -152),
                (-149, -3, -164),
                (-146, 5, -171),
            ],
            "R end": [
                (-122, 11, -174),
                (-140, 15, -184),
                (-152, 23, -199),
                (-151, 37, -217),
                (-141, 52, -232),
                (-124, 62, -239),
                (-114, 66, -249),
                (-112, 65, -258),
                (-115, 63, -267),
            ],
            "L near": [
                (72, -65, 10),
                (73, -61, -3),
                (78, -57, -19),
                (79, -55, -35),
                (76, -57, -50),
                (71, -63, -65),
                (69, -69, -83),
                (74, -76, -94),
                (79, -78, -108),
                (82, -79, -124),
                (77, -84, -136),
            ],
            "L taper": [
                (91, -46, 29),
                (89, -49, 11),
                (90, -49, -12),
                (92, -46, -34),
                (96, -39, -50),
                (96, -35, -69),
                (90, -37, -82),
                (84, -44, -97),
                (82, -53, -106),
                (85, -61, -116),
                (90, -68, -120),
            ],
            "L away": [
                (86, -71, 11),
                (96, -75, -5),
                (103, -81, -17),
                (104, -89, -29),
                (95, -99, -44),
                (85, -101, -53),
                (79, -98, -63),
                (75, -92, -73),
                (73, -83, -84),
            ],
            "L wave": [
                (78, -74, -51),
                (81, -72, -66),
                (84, -78, -83),
                (86, -85, -99),
                (83, -97, -112),
                (79, -104, -130),
                (72, -114, -154),
                (67, -116, -169),
                (70, -114, -179),
            ],
            "L flick": [
                (74, -102, -126),
                (78, -111, -147),
                (75, -114, -161),
                (69, -125, -178),
                (63, -134, -195),
                (59, -137, -212),
                (61, -136, -227),
                (70, -134, -238),
                (76, -131, -248),
            ],
        }
        if fold:
            anchors["R end"][:4] = [(-130, -12, -170), (-141, -1, -184), (-152, 18, -202), (-151, 36, -218)]
            anchors["R fly"][0] = (-101.81, -38.96, -90.72)
        base = {}

        def tuck(tag, nodes):
            key, role = tag.rsplit(" ", 1)
            p = np.array(nodes)
            if key in anchors:
                guide = np.array(anchors[key])
                if role == "0":
                    base[key] = p[:, :3].copy()
                delta = p[:, :3] - base[key]
                p[: len(guide), :3] = guide + delta[: len(guide)]
                if role != "0":
                    phase = int(role) * 1.44
                    u = np.linspace(0, 1, len(p))
                    p[:, 0] += 1.72 * sin(9 * u + phase) * sin(pi * u)
                    p[:, 2] += 2.97 * cos(6.7 * u + phase) * sin(pi * u)
            p[:, 3:5] *= 0.56 if key in ("R loose", "L away", "L taper", "R fly", "L drop") else 0.76
            return p.tolist()

        q.drape = tuck
    feather(
        q,
        "R near",
        [
            (-74, -59, 8, 0.3),
            (-79, -49, -11, 1.7),
            (-86, -37, -25, 2.64),
            (-94, -27, -42, 2.43),
            (-95, -21, -58, 2.16),
            (-88, -21, -77, 1.95),
            (-82, -24, -95, 1.54),
            (-84, -20, -111, 1.34),
            (-93, -15, -123, 0.84),
            (-104, -12, -133, 0.36),
            (-108, -7, -141, 0.08),
        ],
        0.257,
        "temple",
        3,
        3.21,
        67,
        15,
        8,
    )
    feather(
        q,
        "R loose",
        [
            (-93, -38, 17, 0.41),
            (-102, -32, 0, 1.33),
            (-113, -26, -12, 1.57),
            (-121, -21, -31, 1.46),
            (-117, -20, -46, 1.25),
            (-106, -24, -59, 0.92),
            (-94, -32, -68, 0.84),
            (-89, -41, -82, 0.49),
            (-91, -50, -96, 0.19),
            (-98, -57, -100, 0.09),
        ],
        0.277,
        "temple",
        2,
        3.66,
        344,
        11,
        8,
    )
    feather(
        q,
        "R behind",
        [
            (-92, -57, 2, 0.51),
            (-96, -66, -13, 2.28),
            (-100, -75, -28, 2.41),
            (-104, -83, -43, 1.83),
            (-111, -88, -67, 1.67),
            (-119, -84, -83, 1.43),
            (-126, -74, -91, 1.02),
            (-134, -64, -104, 0.79),
            (-136, -56, -116, 0.52),
            (-131, -48, -132, 0.18),
            (-125, -44, -136, 0.065),
        ],
        0.267,
        "temple",
        2,
        3.11,
        378,
        12,
        8,
    )
    feather(
        q,
        "R shoulder",
        [
            (-91, -54, -67, 0.24),
            (-106, -43, -80, 2.1),
            (-116, -38, -92, 1.91),
            (-128, -36, -111, 2.06),
            (-138, -37, -126, 1.72),
            (-146, -32, -144, 1.6),
            (-151, -17, -164, 0.96),
            (-148, 4, -178, 0.66),
            (-138, 18, -183, 0.3),
            (-117, 25, -186, 0.08),
        ],
        0.312,
        "temple",
        2,
        3.68,
        35,
        13,
        8,
    )
    feather(
        q,
        "R fly",
        [
            (-100, -36, -90, 0.26),
            (-119, -32, -102, 0.56),
            (-135, -24, -113, 0.68),
            (-150, -18, -127, 0.63),
            (-154, -11, -143, 0.41),
            (-150, -4, -156, 0.27),
            (-140, 0, -162, 0.08),
        ],
        0.304,
        "temple",
        1,
        4.75,
        81,
        8,
        8,
    )
    feather(
        q,
        "R end",
        [
            (-105, 39, -183, 0.4),
            (-128, 38, -187, 1.41),
            (-147, 33, -200, 1.74),
            (-153, 29, -218, 1.45),
            (-150, 31, -231, 1.06),
            (-142, 41, -247, 0.88),
            (-137, 51, -257, 0.58),
            (-138, 59, -264, 0.35),
            (-146, 61, -269, 0.089),
        ],
        0.316,
        "temple",
        3,
        2.83,
        4167,
        13,
        8,
    )
    feather(
        q,
        "L near",
        [
            (72, -65, 10, 0.31),
            (78, -54, -6, 1.68),
            (85, -46, -20, 2.86),
            (86, -43, -34, 2.52),
            (78, -46, -49, 1.84),
            (72, -54, -63, 1.81),
            (70, -60, -77, 1.6),
            (75, -67, -88, 1.31),
            (81, -75, -104, 0.93),
            (82, -77, -119, 0.5),
            (78, -78, -132, 0.12),
        ],
        0.259,
        "temple",
        3,
        3.2,
        290,
        14,
        8,
    )
    feather(
        q,
        "L taper",
        [
            (91, -34, 18, 0.21),
            (92, -33, 1, 1.41),
            (97, -26, -18, 1.87),
            (103, -20, -38, 1.83),
            (107, -16, -57, 1.51),
            (102, -16, -69, 1.21),
            (94, -22, -81, 0.83),
            (91, -31, -94, 0.62),
            (94, -41, -105, 0.33),
            (101, -50, -111, 0.14),
            (103, -56, -117, 0.065),
        ],
        0.279,
        "temple",
        3,
        3.42,
        45,
        12,
        8,
    )
    feather(
        q,
        "L away",
        [
            (86, -71, 11, 0.22),
            (97, -76, -3, 1.63),
            (108, -80, -16, 1.84),
            (115, -84, -31, 1.34),
            (111, -86, -46, 1.2),
            (97, -88, -58, 0.99),
            (83, -87, -64, 0.76),
            (77, -87, -71, 0.47),
            (71, -80, -78, 0.12),
        ],
        0.293,
        "temple",
        2,
        3.48,
        745,
        11,
        8,
    )
    feather(
        q,
        "L wave",
        [
            (78, -74, -51, 0.43),
            (82, -71, -66, 2.14),
            (88, -72, -83, 2.27),
            (95, -79, -97, 2.21),
            (94, -95, -114, 1.7),
            (85, -106, -132, 1.44),
            (72, -115, -149, 0.84),
            (67, -117, -166, 0.43),
            (69, -116, -172, 0.11),
        ],
        0.327,
        "temple",
        2,
        4.18,
        721,
        12,
        8,
    )
    feather(
        q,
        "L flick",
        [
            (73, -95, -129, 0.43),
            (82, -104, -148, 1.63),
            (80, -114, -163, 1.57),
            (73, -129, -178, 1.1),
            (64, -137, -195, 0.88),
            (61, -139, -212, 0.71),
            (65, -138, -226, 0.55),
            (76, -136, -240, 0.31),
            (85, -130, -246, 0.065),
        ],
        0.302,
        "temple",
        2,
        3.1,
        666,
        11,
        8,
    )
    feather(
        q,
        "L drop",
        [
            (53, -123, -174, 0.32),
            (62, -115, -189, 1.18),
            (69, -111, -203, 1.13),
            (69, -111, -218, 1.02),
            (63, -119, -234, 0.72),
            (51, -128, -251, 0.51),
            (46, -131, -265, 0.36),
            (49, -132, -274, 0.10),
        ],
        0.285,
        "back",
        2,
        3.96,
        738,
        10,
        7,
    )
    return q.finish()


def zephyr(s, depth=1.0, strength=1.0):
    """A broken light edge. Both ends share the depth of a sculpted lock."""
    import json

    q = Locks(s, "Zephyr", "23   ·   散丝   /   Reflected edges", 9877)
    q.flow = q.tight = True
    rng = np.random.default_rng(51728)
    U = rng.uniform
    # Specific parent locks, interval, lift, approach angle, number of strokes.
    sketch = [
        ("Turn", "Windward", 0.08, 0.64, 9.0, -0.27, 3),
        ("Turn", "After the part", 0.06, 0.7, 7.0, 0.44, 3),
        ("Turn", "Long diagonal", 0.17, 0.86, 6.3, -0.44, 2),
        ("Turn", "Leeward", 0.08, 0.86, 6.0, -0.08, 3),
        ("Turn", "Left turn", 0.02, 0.84, 9.3, -0.15, 2),
        ("Turn", "Return", 0.19, 0.91, 7.0, 0.33, 3),
        ("Silk", "First light", 0.21, 0.83, 8.7, -0.06, 4),
        ("Silk", "Close", 0.13, 0.74, 8.1, 0.47, 3),
        ("Forelock", "R tide", 0.11, 0.61, 5.1, 0.06, 2),
        ("Forelock", "L return", 0.14, 0.89, 6.1, -0.1, 2),
        ("Temples", "R crossing", 0.24, 0.86, 17.0, 0.18, 4),
        ("Temples", "R above ear", 0.01, 0.75, 10.0, -0.09, 3),
        ("Temples", "L above ear", 0.1, 0.91, 14.0, 0.23, 3),
        ("Knot", "Right crossing", 0.16, 0.73, 13.0, -0.61, 3),
        ("Knot", "Left crossing", 0.15, 0.94, 14.0, -0.26, 2),
        ("Knot", "Left curl", 0.04, 0.9, 12.0, 0.1, 2),
        ("Knot", "Roll", 0.04, 0.88, 7.1, -0.15, 2),
        ("Sweeps", "Left drop", 0.06, 0.74, 7.5, -0.43, 3),
        ("Sweeps", "Back curl", 0.02, 0.84, 8.0, 0.18, 2),
        ("Rapids", "First wave", 0.15, 0.7, 6.4, -0.27, 2),
        ("Rapids", "Right bank", 0.07, 0.65, 8.0, 0.67, 2),
        ("Rapids", "Left bank", 0.32, 0.89, 11.0, -0.45, 3),
        ("Rapids", "Second wave", 0.49, 0.95, 7.0, 0.04, 2),
        ("Cascade", "Over shoulder", 0.03, 0.52, 8.7, 0.03, 3),
        ("Cascade", "Over shoulder", 0.46, 0.94, 13.3, 0.25, 3),
        ("Cascade", "Running wave", 0.15, 0.58, 11.0, -0.32, 3),
        ("Cascade", "Undertow", 0.42, 0.9, 11.0, 0.03, 3),
        ("Current", "Behind ear", 0.07, 0.47, 18.0, -0.6, 2),
        ("Current", "Rear left", 0.12, 0.76, 14.0, 0.44, 3),
        ("Current", "Cross the fall", 0.05, 0.56, 9.0, -0.12, 2),
    ]
    source = {}
    for label in dict.fromkeys(x[0] for x in sketch):
        ob = s.objects["Hair_" + label]
        vertices = np.empty(len(ob.data.vertices) * 3, "f")
        ob.data.vertices.foreach_get("co", vertices)
        xyz = vertices.reshape(-1, 3) * [1000.0, -1000.0, 1000.0]
        start = 0
        for g in json.loads(ob["guides_mm"]):
            n, m = g["sections"], g["sides"]
            end = start + n * m
            source[(label, g["name"])] = xyz[start:end].reshape(n, m, 3)
            start = end
    for index, (label, parent, a, b, lift, angle, count) in enumerate(sketch):
        rings = source[(label, parent)]
        n, m = rings.shape[:2]
        arc = np.arange(m) * 2 * pi / m
        centre = rings.mean(1)
        wide = 2.0 * np.einsum("nmi,m->ni", rings, cos(arc)) / m
        thin = 2.0 * np.einsum("nmi,m->ni", rings, sin(arc)) / m
        mid = round((a + b) * 0.5 * n)
        axis = centre[mid].copy()
        axis[1] += 16.0
        if axis[2] < 0:
            axis[2] = 0.0
            if label == "Cascade":
                axis[1] += 55.0
        axis = unit(axis)
        az = np.arctan2(thin[mid] @ axis, wide[mid] @ axis) + angle
        drift = U(-0.61, 0.72)
        phi = U(-pi, pi)
        for i in range(count):
            lo = max(1, round(n * (a + U(-0.055, 0.07))))
            hi = min(n - 2, round(n * (b + U(-0.085, 0.06))))
            rr = np.unique(np.linspace(lo, hi, 14).round().astype(int))
            u = (rr - lo) / (hi - lo)
            reach = (sin(pi * u) ** 1.32) * (1.0 + 0.22 * cos(4.1 * u + phi + 0.78 * i))
            hz = U(3.67, 7.0)
            fraction = az + drift * (u - 0.5) + 0.35 * sin(4.1 * u + phi) + 0.2 * sin(hz * u + 0.86 * i + phi)
            fraction += U(-0.24, 0.24) + U(-0.23, 0.23) * sin(7 * u)
            g = fraction * m / (2 * pi)
            sample = np.floor(g)
            base = sample.astype(int) % m
            p = rings[rr, base]
            p = p + (rings[rr, (base + 1) % m] - p) * (g - sample)[:, None]
            d = unit(p - centre[rr])
            # Start and finish inside the parent. Drift across the grain in the middle.
            mask = smooth(np.minimum(u, 1 - u) / 0.23)
            path = centre[rr] + (p - centre[rr]) * (0.44 + 0.56 * mask[:, None])
            path += d * (depth * lift * U(0.52, 1.12) * reach)[:, None]
            for _ in range(3):
                path[1:-1] = 0.247 * path[:-2] + 0.506 * path[1:-1] + 0.247 * path[2:]
            r = U(0.24, 0.45) * strength * (1.0 if i == 0 else U(0.57, 0.87))
            tone = U(0.206, 0.354)
            knots = []
            for v, point in zip(u, path):
                radius = r * (0.16 + 0.84 * sin(v * pi) ** 0.71) * (0.94 + 0.17 * cos(v * 8.7 + phi))
                knots.append([float(c) for c in (*point, radius, 0.76 * radius, 17.0 * sin(6 * v + phi))])
            q.add(f"{index:02d} {parent} {i}", knots, tone, axis.tolist(), 7, 4, 0.16)
    return q.finish()


def whorl(s, buried=False):
    """Follow the falling part into the back sweep, around the crown."""
    q = Locks(s, "Whorl", "24   ·   发旋   /   Whorl", 42383)
    q.tight = q.flow = True
    if buried:
        q.origins = {
            "Offshoot": [
                (5, -32, 121, 1, 0.8, 0),
                (5, -47, 128, 3.6, 2.1, -8),
                (9, -61, 125, 5.6, 3.7, 12),
                (9, -74, 120, 6.2, 4.4, 15),
                (4, -86, 113.6, 8.9, 4.7, 34),
                (-5, -94, 107.8, 9.6, 3.4, 35),
                (-15, -103, 100, 7.8, 2.7, 11),
                (-25, -112, 90, 5, 2, -12),
                (-26, -118, 72, 1, 0.48, -31),
            ],
            "In the lee": [
                (2, -25, 116, 1, 0.6, 0),
                (-11, -41, 126, 6.3, 3.4, -2),
                (-19, -56, 124, 8, 4.9, 10),
                (-22, -73, 116, 8, 4.1, -9),
                (-20, -86, 111.2, 6.5, 4.2, -28),
                (-23, -101, 102, 5.7, 4.1, -24),
                (-32, -111, 89, 2.8, 2.4, 2),
                (-30, -116, 77, 0.3, 0.25, 10),
            ],
        }
    q.add(
        "Turn away",
        [
            (-6, -34, 122, 2, 1, 0),
            (1, -51, 126, 6.4, 4, -4),
            (-2, -68, 123, 8.8, 5, -16),
            (-10, -83, 115.5, 10, 5.9, -19),
            (-16, -97, 104, 10, 5.3, -16),
            (-25, -112, 93, 9.1, 4.8, 7),
            (-30, -122, 80, 7, 4.4, 23),
            (-24, -121, 66, 4, 2, 18),
            (-20, -113, 51, 1, 0.6, 11),
        ],
        0.246,
        "head",
        52,
        7,
        1.16,
    )
    q.add(
        "Offshoot",
        [
            (1, -46, 122, 1, 1, 0),
            (8, -58, 124, 6.1, 3.7, 4),
            (9, -71, 119, 7.5, 5, 17),
            (3, -85, 115, 9, 5.6, 24),
            (-6, -96, 108, 8, 4, 11),
            (-13, -108, 99, 7, 4, 4),
            (-12, -117, 85, 5, 4, -24),
            (-8, -110, 73, 1, 0.7, -9),
        ],
        0.277,
        "head",
        43,
        7,
        1.05,
    )
    q.add(
        "In the lee",
        [
            (-3, -50, 118, 1, 0.7, 0),
            (-12, -62, 121, 5.2, 3.6, 6),
            (-20, -75, 115.2, 7, 4.8, 2),
            (-21, -88, 110, 7.2, 4.3, -25),
            (-23, -101, 102, 6.7, 4.5, -23),
            (-32, -111, 89, 3, 2.4, 2),
            (-30, -116, 77, 0.3, 0.25, 10),
        ],
        0.205,
        "head",
        37,
        7,
        0.95,
    )
    q.add(
        "Lip",
        [
            (7, -52, 122, 0.6, 0.5, 0),
            (4, -64, 124, 2.35, 1.58, 12),
            (-4, -77, 124, 2.96, 1.6, 14),
            (-11, -89, 115, 2.32, 1.69, 18),
            (-11, -102, 103, 1.9, 1.34, 28),
            (-19, -113, 91, 0.84, 0.7, 23),
            (-24, -113, 80, 0.22, 0.16, 11),
        ],
        0.297,
        "head",
        23,
        7,
        0.94,
    )
    if buried:
        q.add(
            "From the part",
            [
                (0, -29, 121, 0.6, 0.5, 0),
                (-7, -41, 130, 2.3, 1.95, -9),
                (-15, -56, 127.1, 4.6, 2.04, -12),
                (-17, -73, 119.3, 4.7, 2.24, -1),
                (-13, -83, 116, 3.8, 1.48, 18),
                (-15, -97, 104, 1.8, 1.02, 26),
                (-23, -106, 90, 0.24, 0.23, 20),
            ],
            0.266,
            "head",
            29,
            7,
            0.85,
        )
        q.add(
            "Dividing line",
            [
                (8, -44, 122, 0.54, 0.4, -1),
                (13, -61, 125.4, 2.81, 2.0, -25),
                (10, -80, 119.5, 3.44, 2.35, -42),
                (6, -90, 113.0, 2.78, 1.64, -13),
                (-4, -99, 107.76, 1.75, 0.96, -12),
                (-17, -107, 96.2, 0.91, 0.5, 13),
                (-23, -108, 81, 0.19, 0.16, 22),
            ],
            0.29,
            "head",
            27,
            7,
            0.87,
        )
    return q.finish()


def bend(s, lateral=1.0, sweep=1.0, rise=1.0):
    """One continuous brush through all the interleaved hair surfaces above the part."""
    import json

    def arc_brush(points):
        xyz = points.copy()
        # Small successive increments let the profile follow the crown.
        for _ in range(7):
            x, y, z = xyz.T.copy()
            y += 15.0
            t = np.arctan2(y, z)
            a = 122.0 * t
            r = np.sqrt(y * y + z * z)
            d = x - 4.0
            weight = smooth((71 - np.abs(d)) / 46) * smooth((r - 112) / 11.7)
            weight *= smooth((a + 17) / 41) * smooth((112.0 - a) / 27.0) * smooth((z - 64) / 24)
            # Broad drift across the scalp, then a shorter change near the brow.
            dx = (
                -3.55 * sin(0.076 * a - 0.3)
                - 1.63 * sin(0.168 * a + 0.44)
                + 0.69 * cos(0.105 * d + 0.047 * a)
            )
            hand = np.tanh(0.072 * d)
            da = (
                3.95 * sin(0.081 * a + hand * 1.26)
                + 2.68 * hand * cos(0.06 * a + 0.04 * d - 0.13)
                - 0.056 * d
            )
            dr = 1.04 * cos(0.137 * a - 0.78 * hand + 0.45) + 0.76 * hand * sin(0.077 * a)
            xyz[:, 0] += lateral * weight * dx / 7.0
            a += sweep * weight * da / 7.0
            r += rise * weight * dr / 7.0
            xyz[:, 1] = r * sin(a / 122.0) - 15.0
            xyz[:, 2] = r * cos(a / 122.0)
        return xyz

    result = {}
    for ob in s.objects:
        if not ob.name.startswith("Hair_") or ob.name == "Hair_Under":
            continue
        me = ob.data
        raw = np.empty(len(me.vertices) * 3, dtype="f")
        me.vertices.foreach_get("co", raw)
        p = raw.reshape(-1, 3) * [1000.0, -1000.0, 1000.0]
        near = (p[:, 2] > 64) & (p[:, 1] > -38) & (np.abs(p[:, 0] - 4.0) < 71.0)
        if not near.any():
            continue
        old = p[near]
        moved = arc_brush(old)
        gap = np.linalg.norm(moved - old, axis=1)
        if gap.max() < 0.001:
            continue
        p[near] = moved
        me.vertices.foreach_set("co", (p * [0.001, -0.001, 0.001]).astype("f").ravel())
        me.update()
        # Retain the edited control points. The operation acts on every ring,
        # so replay uses the previous mesh and the brush, in that order.
        if ob.get("guides_mm"):
            guides = json.loads(ob["guides_mm"])
            for guide in guides:
                knots = np.array(guide["knots"], float)
                if knots[:, 2].max() < 64:
                    continue
                knots[:, :3] = arc_brush(knots[:, :3])
                guide["knots"] = knots.tolist()
            ob["guides_mm"] = json.dumps(guides, separators=(",", ":"))
        result[ob.name] = {"changed": int((gap > 0.001).sum()), "peak_mm": float(gap.max())}
    return result


def spill(s, set_in=False):
    q = Locks(s, "Spill", "25   ·   侧分小股   /   Short roots", 473)
    q.flow = q.tight = True

    def lock(name, tone, sections):
        # Polars traced in sections of the crown. Parameter two is the arc at 122 mm.
        if set_in:
            if name == "L swept":
                sections = [
                    (6, 49, 116, 0.33, 0.21, 12),
                    (8, 45.5, 124.7, 2.4, 1.65, 26),
                    (13, 42.8, 130.2, 4.2, 2.59, 9),
                    (21, 40, 132.5, 4.97, 2.52, 4),
                    (31, 36.7, 132.4, 4.3, 2.1, -23),
                    (39, 27, 126, 2.7, 1.42, -12),
                    (44, 16, 110, 0.41, 0.25, 3),
                ]
            if name == "R over":
                sections = [
                    (1, 14, 119, 0.29, 0.19, 11),
                    (-3, 16, 126.0, 2.47, 1.22, -7),
                    (-10, 16.5, 129.1, 3.68, 1.98, -16),
                    (-16, 15, 132.77, 3.38, 1.61, -19),
                    (-22, 11.5, 133.75, 2.52, 1.2, -7),
                    (-31, 11.3, 129, 1.56, 1.05, -5),
                    (-37, 16, 122, 0.21, 0.18, 0),
                ]
            if name in ("L highlight", "R inner", "R rim"):
                sections = [
                    (x, a, r - 0.54 * sin(i * pi / (len(sections) - 1)), w * 0.64, h * 0.67, b)
                    for i, (x, a, r, w, h, b) in enumerate(sections)
                ]
            if name == "L at the bend":
                sections = [
                    (8, 64, 114, 0.38, 0.25, 19),
                    (10, 61.7, 122.2, 2.4, 1.3, 22),
                    (14, 56.8, 128, 3.7, 1.85, 27),
                    (22, 53, 132.32, 3.76, 1.91, 18),
                    (31, 50.5, 133.4, 3.07, 1.92, -11),
                    (43, 48, 124, 1.37, 1, -16),
                    (48, 37, 108, 0.3, 0.27, -18),
                ]
        knots = []
        for x, a, r, w, h, tilt in sections:
            t = a / 122.0
            knots.append([x, r * sin(t) - 15.0, r * cos(t), w, h, tilt])
        q.add(name, knots, tone, "head", 21, 7, 0.96)

    lock(
        "Back in",
        0.211,
        [
            (6, 26, 111, 0.28, 0.16, -4),
            (7, 21, 119, 3.2, 2.6, -20),
            (4, 12, 123.6, 4.3, 2.1, 4),
            (-5, 4, 127, 4.8, 2.6, 29),
            (-16, 1, 131.3, 4.3, 2, -3),
            (-24, -4, 125, 2.5, 1.2, -31),
            (-28, -21, 117, 0.43, 0.31, -21),
        ],
    )
    lock(
        "L short crest",
        0.256,
        [
            (6, 19, 114, 0.5, 0.3, 12),
            (10, 18, 124.8, 2.9, 2, 32),
            (17, 15, 129.2, 4.7, 2.8, 24),
            (24, 11, 129, 5, 2.9, 7),
            (32, 3, 129, 4.3, 2.3, -11),
            (40, -7, 121, 1.7, 1.2, -19),
            (44, -19, 111, 0.3, 0.19, -34),
        ],
    )
    lock(
        "R over",
        0.269,
        [
            (1, 14, 119, 0.41, 0.25, -9),
            (-1, 21, 126, 2.8, 1.25, -12),
            (-6, 27, 130.7, 3.7, 1.95, 11),
            (-14, 30, 134.8, 3, 1.62, 34),
            (-21, 29, 135.6, 2.32, 1, 21),
            (-30, 25, 129, 0.75, 0.65, 14),
            (-37, 16, 122, 0.21, 0.18, 0),
        ],
    )
    lock(
        "L swept",
        0.245,
        [
            (5, 46, 116, 0.5, 0.4, 12),
            (8, 44, 124.5, 2.7, 1.8, 21),
            (13, 41.5, 131.2, 5.6, 2.7, 11),
            (21, 40, 132.5, 5, 2.5, 2),
            (30, 36, 133, 3.5, 2.1, -18),
            (39, 27, 126, 2.7, 1.42, -12),
            (44, 16, 110, 0.41, 0.25, 3),
        ],
    )
    lock(
        "R joining arc",
        0.25,
        [
            (6, 49, 116, 0.5, 0.3, -20),
            (3, 53, 126, 2.2, 1.65, 7),
            (-3, 56, 131.5, 3.8, 2.25, 11),
            (-12, 56.5, 135.3, 4.6, 2.37, 18),
            (-22, 54, 137.3, 4, 2.0, 33),
            (-29, 51, 133, 3.1, 1.43, 21),
            (-39, 41, 115, 0.25, 0.2, -4),
        ],
    )
    lock(
        "L at the bend",
        0.263,
        [
            (8, 64, 114, 0.38, 0.25, 19),
            (10, 61, 122.2, 2.5, 1.6, 30),
            (14, 57, 128.9, 3.7, 2.1, 28),
            (22, 53.7, 132.9, 3.87, 1.94, 11),
            (31, 50.5, 134, 3.43, 2.34, -11),
            (43, 48, 124, 1.37, 1, -16),
            (48, 37, 108, 0.3, 0.27, -18),
        ],
    )
    lock(
        "L highlight",
        0.277,
        [
            (7, 66, 115, 0.16, 0.13, -14),
            (12, 65.6, 123, 1.75, 1.09, 7),
            (18, 63.5, 128, 2.17, 1.23, 26),
            (26, 59, 131.36, 1.74, 1.24, 21),
            (34, 55, 128, 0.81, 0.64, -15),
            (42, 45, 113, 0.24, 0.15, -23),
        ],
    )
    lock(
        "R inner",
        0.235,
        [
            (6, 80, 112, 0.3, 0.15, 20),
            (1, 82.1, 122, 2.4, 1.59, 16),
            (-5, 82.3, 128.5, 4.3, 2.32, 27),
            (-17, 82, 132.36, 3.38, 1.66, 15),
            (-29, 83, 129, 2.97, 1, -12),
            (-39, 82, 118, 0.2, 0.2, -24),
        ],
    )
    lock(
        "R rim",
        0.258,
        [
            (3, 92, 110, 0.1, 0.1, -1),
            (2, 93, 120, 2.0, 1.39, 2),
            (-3, 94, 126, 2.7, 1.7, -16),
            (-12, 96, 133, 2.48, 1.44, -7),
            (-19, 95.6, 136, 2.31, 1.41, -3),
            (-30, 92, 130, 0.87, 0.67, 11),
            (-36, 90, 118, 0.13, 0.1, 21),
        ],
    )
    return q.finish()
