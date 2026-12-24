"""Under the Old Sea. Study 6. Head-space authored in mm, X to her left, Y forward."""

from math import pi

import bpy
import numpy as np
from mathutils.bvhtree import BVHTree
from numpy import cos, sin


def unit(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-9)


def gray(label, base, rough, ior=1.4, paint=False, weight=0.5):
    mat = bpy.data.materials.get(label)
    if mat:
        return mat
    mat = bpy.data.materials.new(label)
    mat.diffuse_color = (*base, 1)
    mat.roughness = rough
    mat.use_nodes = True
    tree = mat.node_tree
    bs = tree.nodes.get("Principled BSDF")
    for name, val in [
        ("Base Color", (*base, 1)),
        ("Roughness", rough),
        ("IOR", ior),
        ("Specular IOR Level", weight),
    ]:
        bs.inputs[name].default_value = val
    if paint:
        col = tree.nodes.new("ShaderNodeVertexColor")
        col.layer_name = "Value"
        col.location = (-365, 310)
        tree.links.new(col.outputs[0], bs.inputs["Base Color"])
    return mat


def remove(s, names):
    for key in list(names):
        ob = s.objects.get(key)
        if ob is None:
            continue
        m = ob.data
        bpy.data.objects.remove(ob, do_unlink=True)
        if m.users == 0 and isinstance(m, bpy.types.Mesh):
            bpy.data.meshes.remove(m)


def block(s, family):
    c = s.collection.children.get(family)
    if c is None:
        c = bpy.data.collections.new(family)
        s.collection.children.link(c)
    return c


def surface(s, label, family, xyz, faces, mat, paint=None):
    xyz = np.array(xyz, dtype=float).reshape((-1, 3))
    assert np.isfinite(xyz).all() and not s.objects.get(label), label
    verts = xyz * np.array([0.001, -0.001, 0.001])
    me = bpy.data.meshes.new(label)
    me.from_pydata(verts.tolist(), [], faces)
    me.update()
    assert not me.validate(verbose=True), label
    me.materials.append(mat)
    me.polygons.foreach_set("use_smooth", np.ones(len(me.polygons), np.bool_))
    if paint is not None:
        rgba = np.ones((len(xyz), 4), "f")
        rgb = np.array(paint, dtype="f").reshape(-1, 3)
        assert len(rgb) == len(xyz) and np.all(np.isfinite(rgb))
        rgba[:, :3] = np.clip(rgb, 0, 1)
        a = me.color_attributes.new(name="Value", type="FLOAT_COLOR", domain="POINT")
        a.data.foreach_set("color", rgba.ravel())
        me.color_attributes.active_color = a
    ob = bpy.data.objects.new(label, me)
    block(s, family).objects.link(ob)
    return ob


def bands(n, m):
    idx = np.arange(n * m).reshape(n, m)
    return np.stack(
        [idx[:-1], idx[1:], np.roll(idx[1:], -1, axis=1), np.roll(idx[:-1], -1, axis=1)], axis=2
    ).reshape(-1, 4)


def globe(s, distance, radius, pupil, rough, iris, white, dark, limb, lift=0.0, spread=4.73, **params):
    remove(s, ["Globe.L", "Globe.R"])
    mat = gray("01 · Glass study " + str(rough), (0.38, 0.38, 0.37), rough, 1.376, True)

    def make_side(side, sign):
        origin = np.array([31.71722032 * sign, 61.05916761, 0.35055587])
        R = 15.27671702
        target = np.array([0, distance + origin[1], origin[2]])
        d = unit(target - origin)
        right = unit(np.cross(d, [0, 0, 1]))
        up = unit(np.cross(right, d))
        m = 128
        rho = np.array(
            [
                0.18,
                0.72,
                pupil - 0.16,
                pupil - 0.03,
                pupil + 0.04,
                pupil + 0.22,
                pupil + 0.64,
                3.45,
                4.1,
                4.9,
                radius - 0.64,
                radius - 0.44,
                radius - 0.24,
                radius - 0.04,
                radius + 0.12,
                radius + 0.36,
                6.9,
                7.5,
            ]
        )
        coarse = rho.copy()
        if lift:
            rho = np.array(sorted(set(rho.tolist() + np.linspace(0.095, 6, 44).tolist())))
        assert np.min(np.diff(rho)) > 0
        a = np.r_[np.arcsin(rho / R), np.linspace(0.54, pi - 0.066, 36)][:, None]
        b = np.arange(m)[None, :] * 2 * pi / m
        vertices = origin + R * (
            cos(a)[..., None] * d + sin(a)[..., None] * (cos(b)[..., None] * right + sin(b)[..., None] * up)
        )
        dr = R * sin(a)
        bulge = lift * np.maximum(0, 1 - (dr / spread) ** 2) ** 2 * (a < pi / 2)
        vertices = vertices + bulge[..., None] * d
        n = len(a)
        xyz = np.vstack([vertices.reshape(-1, 3), origin + (R + lift) * d, origin - R * d])
        faces = bands(n, m).tolist()
        for i in range(m):
            faces.extend(([n * m, i, (i + 1) % m], [n * m + 1, (n - 1) * m + (i + 1) % m, (n - 1) * m + i]))
        values = np.r_[
            dark,
            dark,
            dark,
            dark,
            iris * 0.64,
            iris * 0.87,
            iris,
            iris,
            iris,
            iris,
            iris * 0.75,
            limb,
            limb,
            limb * 1.3,
            white * 0.81,
            white * 0.94,
            white,
            white,
        ]
        values = np.interp(rho, coarse, values)
        values = np.r_[np.repeat(np.r_[values, np.full(n - len(values), white)], m), dark, white]
        if params.get("grain", False):
            # Breaks radiate from the collarette, with no angularly fixed specular.
            random = np.random.default_rng(139 + sign)
            r = dr + np.zeros_like(b)
            k = np.arange(m)

            def groove(twist=0):
                a0 = random.normal(size=m)
                return np.interp(k[None, :] + twist, k, a0, period=m)

            rays = groove(0.28 * sin(b * 9 + r * 0.85)) + 0.42 * groove(0.64 * cos(b * 8 + r * 1.63))
            inner = groove(r * 0.37)
            rim = sin(7 * b + sign) * 0.045 + cos(19 * b) * 0.041 + groove() * 0.036
            coll = 0.52 + 0.24 * cos(b * 8 + sign) + 0.126 * sin(15 * b) + 0.13 * groove()
            edge = r - pupil + 0.027 * inner
            rise = np.clip((edge - 0.005) * 5.2, 0, 1)
            shell = r - radius - rim
            sparkle = np.exp(-(((edge - coll) / 0.20) ** 2))
            bed = 1 + 0.14 * rays + 0.084 * inner + 0.24 * sparkle + 0.055 * cos(11 * b + 1.1 * r)
            bed = (
                iris
                * np.clip(bed, 0.42, 1.87)
                * np.interp(edge, [0, 0.30, 1.1, 1.9, 2.8, 3.4], [0.4, 0.72, 1.18, 1.32, 1.03, 0.68])
            )
            val = dark + (bed - dark) * rise
            val += np.clip((shell + 1.0) / 0.67, 0, 1) * (limb + 0.003 * inner - val)
            sclera = white * np.interp(
                r, [5.0, 6.2, 7.1, 8.6, 10, 12, 14, 16], [0.67, 0.81, 0.96, 1, 0.93, 0.75, 0.57, 0.48]
            )
            val += np.interp(shell, [-0.23, 0.01, 0.26, 0.52, 0.77, 1.27], [0, 0.13, 0.55, 0.84, 0.95, 1]) * (
                sclera - val
            )
            values = np.r_[np.where(a < pi / 2, val, white * 0.62).ravel(), dark, white * 0.62]
        color = values[:, None] * np.array([1.02, 1, 0.965])
        ob = surface(s, "Globe." + side, "01   ·   眼球   /   Gaze", xyz, faces, mat, color)
        ob["center_mm"] = list(origin)
        ob["axis"] = list(d)
        ob["target_mm"] = list(target)
        return {
            "center": origin.tolist(),
            "axis": d.tolist(),
            "pole": (origin + d * (R + lift)).tolist(),
            "R": R,
            "points": len(xyz),
            "iris_diameter": 2 * radius,
        }

    return {"R": make_side("R", -1), "L": make_side("L", 1)}


def compose(s, op, **params):
    if op == "globe":
        return globe(s, **params)
    if op == "brow":
        return brow(s, **params)
    if op == "lashes":
        return lashes(s, **params)
    if op == "hair":
        from hair import design

        return design(s, **params)
    raise ValueError(op)


def head_surface(s):
    ob = s.objects["Face"]
    sub = ob.modifiers[0]
    level = sub.levels
    try:
        sub.levels = 2
        bpy.context.view_layer.update()
        en = ob.evaluated_get(bpy.context.evaluated_depsgraph_get())
        me = en.data
        buf = np.empty(len(me.vertices) * 3, dtype="f")
        me.vertices.foreach_get("co", buf)
        mat = np.array(en.matrix_world)
        p = (np.einsum("ni,ji->nj", buf.reshape(-1, 3).astype(float), mat[:3, :3]) + mat[:3, 3]) * [
            1000,
            -1000,
            1000,
        ]
        tri = np.empty(len(me.loop_triangles) * 3, dtype="i")
        me.loop_triangles.foreach_get("vertices", tri)
        return p, BVHTree.FromPolygons(p, tri.reshape(-1, 3)[:, ::-1], all_triangles=True)
    finally:
        sub.levels = level
        bpy.context.view_layer.update()


def smooth(x):
    x = np.clip(x, 0, 1)
    return x * x * (3 - 2 * x)


def curve(keys, x):
    # Cubic, tangent measured in knot coordinates.
    keys = np.array(keys, dtype=float)
    a = keys[:, 0]
    b = keys[:, 1:] if keys.shape[1] > 2 else keys[:, 1]
    m = np.gradient(b, a, axis=0)
    k = np.clip(np.searchsorted(a, x, side="right") - 1, 0, len(a) - 2)
    gap = a[k + 1] - a[k]
    t = np.clip((x - a[k]) / gap, 0, 1)
    if b.ndim == 2:
        t = t[..., None]
        gap = gap[..., None]
    return b[k] + smooth(t) * (b[k + 1] - b[k]) + t * (1 - t) * gap * ((1 - t) * m[k] - t * m[k + 1])


class Lines:
    def __init__(self):
        self.parts = []
        self.faces = []
        self.colors = []
        self.index = 0
        self.names = []

    def form(self, points, colors, tag):
        n, m = points.shape[:2]
        self.faces.extend((bands(n, m) + self.index).tolist())
        self.faces.extend(
            [
                list(range(self.index, self.index + m)),
                list(range(self.index + (n - 1) * m, self.index + n * m))[::-1],
            ]
        )
        self.names.append((tag, self.index, n * m))
        self.index += m * n
        self.parts.append(points.reshape(-1, 3))
        self.colors.append(colors.reshape(-1, 3))

    def thread(self, path, normal, width, depth, values, count=6, tag=""):
        tangent = unit(np.gradient(path, axis=0))
        w = unit(np.cross(normal, tangent))
        h = unit(np.cross(tangent, w))
        a = np.arange(count)[None, :, None] * (2 * pi / count)
        xyz = (
            path[:, None, :]
            + cos(a) * w[:, None, :] * np.maximum(width, 0.007)[:, None, None]
            + sin(a) * h[:, None, :] * np.maximum(depth, 0.007)[:, None, None]
        )
        rgb = np.broadcast_to(values[:, None, :], xyz.shape)
        self.form(xyz, rgb, tag)

    def object(self, s, label, collection, mat, groups=False):
        ob = surface(
            s, label, collection, np.concatenate(self.parts), self.faces, mat, np.concatenate(self.colors)
        )
        if groups:
            for tag, i, n in self.names:
                if not tag:
                    continue
                vg = ob.vertex_groups.get(tag) or ob.vertex_groups.new(name=tag)
                vg.add(list(range(i, i + n)), 1.0, "REPLACE")
        return ob


def mist(i, density, U, t, sign, field, width, shade, length):
    u = i / density
    base = u < 0.51
    free = u > 0.89
    x0 = 9.9 + 41.8 * ((i * 0.61803399 + 0.003 + U(-0.003, 0.003)) % 1)
    medial = 1 - smooth((x0 - 10) / 10.3)
    tail = smooth((x0 - 33) / 18)
    inside = smooth((x0 - 9.3) / 7.0) ** 1.24
    # Slightly irregular shared direction through the body, sparse upwards at the start.
    root = U(-0.87, 0.92)
    root = root * 0.81 if base else root
    if medial > 0.75:
        root = U(-0.88, -0.27)
    amp = 0.92 + 0.12 * sin(x0 * 1.81)
    advance = U(6.1, 10.3) * (1 - 0.8 * medial) * (1 - 0.33 * tail) * length
    if medial > 0.50:
        advance = U(0.74, 2.7) + (1 - medial) * 6.0
    skew = medial * U(0.8, 2.67) + U(-0.52, 0.59)
    x = x0 + np.minimum(advance, 56.2 - x0 + U(-0.88, 0.88)) * t - t * (1 - t) * skew
    high = U(-0.27, 0.4) + 0.16 * root
    high = high * (1 - medial) + medial * U(0.87, 1.46)
    high = high * (1 - tail) + tail * U(-0.77, 0.21)
    if free:
        high += U(-0.47, 0.57)
    under = root * (1 - t) + high * t
    lift = t * (1 - t) * (1.52 + U(-1.1, 1.47) + medial * 2.13)
    bmid, hz = field(x)
    z = bmid + hz * width * (under * amp + 0.018) + lift + U(-0.14, 0.12) - 0.14 * cos(0.33 * x + sign)
    offset = (
        (-0.056 + 0.08 * t + U(0.065, 0.158) * sin(t * pi * 0.87))
        if base
        else (-0.048 + 0.18 * t + U(0.15, 0.45) * sin(t * pi * 0.82))
    )
    a = (0.16 + 0.84 * smooth(t / 0.34)) * (0.03 + 0.97 * smooth((1 - t) / 0.74) ** 0.83)
    if free:
        a *= 0.72
    thick = U(0.19, 0.33) if base else U(0.066, 0.134)
    radius = thick * a * (0.22 + 0.78 * inside) * (1 - 0.19 * tail)
    depth = radius * (0.21 if base else 0.49)
    brightness = shade * U(0.94, 1.63) * (1 + 0.6 * medial + 0.37 * tail)
    color = brightness * (1 + 0.54 * (2 * t - 1) ** 2 + 0.33 * root**2)
    return x, z, offset, radius, depth, color, medial, tail


def brow(s, density, width, shade, arch, fade, length, **params):
    _, tr = head_surface(s)
    remove(s, ["Arch.L", "Arch.R"])
    mat = gray("02 · Soft graphite", (0.157, 0.135, 0.12), 0.65, 1.40, True, 0.32)

    def make_side(side, sign):
        rng = np.random.default_rng(418 + sign)
        q = Lines()
        U = rng.uniform
        accent = np.random.default_rng(7123 + sign).uniform
        t = np.linspace(0, 1, 10)
        tint = np.array([1.05, 0.975, 0.915])

        # Height and weight under the brow. Medial hair fans upward. Tail lies down.
        def field(x):
            z = curve(
                [
                    (8, 13.4),
                    (13, 14.1),
                    (18, 15.5),
                    (25, 16.8),
                    (34, 18.25),
                    (40, 18.6),
                    (46, 17.83),
                    (51, 15.65),
                    (55, 12.53),
                    (58, 10.0),
                ],
                x,
            )
            hz = curve(
                [
                    (8, 0.3),
                    (11, 2.1),
                    (17, 3.15),
                    (23, 3.35),
                    (29, 3.11),
                    (36, 2.57),
                    (42, 2.12),
                    (48, 1.56),
                    (53, 1.02),
                    (58, 0.09),
                ],
                x,
            )
            return z + arch + 0.19 * sign * cos((x - 26) * 0.11), hz

        for i in range(density):
            s0 = U(0, 1)
            x0 = 10.15 + 40.6 * s0**1.17
            head = 1 - smooth((x0 - 10) / 11)
            tail = smooth((x0 - 32) / 18)
            root = U(-1.06, 1.06) - 0.14 * head
            if head > 0.66:
                root = U(-1.08, -0.01)
            x1 = x0 + (U(5.1, 9.2) * (1 - head) + U(0.46, 2.92) * head) * length * (1 - tail * 0.22)
            x1 = min(x1, 56.6 + U(-1.3, 1.1))
            if head > 0.84:
                x1 += U(-1.5, 0.9)
            v1 = U(0.60, 1.31) * head + (1 - head) * (0.31 + U(-0.54, 0.48) + root * 0.13)
            v1 -= tail * 0.75
            x = x0 + (x1 - x0) * t - t * (1 - t) * (0.83 + 2.53 * head + U(-0.86, 0.72))
            bmid, hz = field(x)
            z = (
                bmid
                + hz * width * ((1 - t) * root + t * v1)
                + t * (1 - t) * (1.86 + head * 2.04 + U(-2.03, 2.34))
                + U(-0.28, 0.28)
            )
            if fade:
                x, z, offset, radius, thin, color, head, tail = mist(
                    i, density, U, t, sign, field, width, shade, length
                )
            if params.get("full"):
                load = 0.98 * np.exp(-(((x - 25) / 16.4) ** 2))
                across = smooth((x - 38.0) / 18.0)
                delta = accent(-0.52, 0.72)
                z += 0.49 * load + load * (z - bmid) * 0.39 + delta * (0.66 + 0.64 * across)
                z += 0.33 * sin(x * 0.31 + 0.78 * sign) * across
                x -= across**2 * t * accent(-1.38, 2.45)
                z += across * t * accent(-0.26, 1.1)
                factor = (0.93 + 0.39 * load) * (1 - 0.19 * across)
                radius *= factor
                thin *= factor
                color *= 0.98 + 0.37 * across
            cast = [tr.ray_cast((sign * a, 170, c), (0, -1, 0)) for a, c in zip(x, z)]
            surface0 = np.array([list(item[0]) for item in cast])
            normal = unit(np.array([list(item[1]) for item in cast]))
            if not fade:
                offset = U(0.3, 0.9) * (sin(t * pi * 0.81) ** 0.9) - 0.09 + 0.19 * t**3
            path = surface0 + normal * offset[:, None]
            if not fade:
                radius = (
                    U(0.083, 0.19)
                    * (1 - head * 0.19 - tail * 0.066)
                    * (0.024 + (1 - t**1.38) ** 0.84)
                    * (0.63 + 0.37 * smooth(t / 0.23))
                )
            brightness = shade * U(0.73, 1.5) * (1 + 0.22 * head + 0.06 * tail)
            if not fade:
                color = brightness * (1 + 0.37 * t**2 + 0.15 * root**2)
            q.thread(
                path,
                normal,
                radius,
                thin if fade else radius * 0.62,
                color[:, None] * tint,
                6,
                "Inner" if head > 0.5 else "Outer" if tail > 0.53 else "Crest",
            )
        q.object(s, "Arch." + side, "02   ·   眉   /   Brows", mat, True)
        v = np.vstack(q.parts)
        return {"fibres": len(q.parts), "bounds": np.round([v.min(0), v.max(0)], 3).tolist()}

    return {"R": make_side("R", -1), "L": make_side("L", 1)}


def lashes(s, upper, count, length, rise, fine, shade, **opts):
    _, tr = head_surface(s)
    kind = "Upper" if upper else "Lower"
    remove(s, [kind + ".L", kind + ".R"])
    mat = gray("03 · Lash shadow", (0.094, 0.08, 0.076), 0.54, 1.42, True, 0.38)

    def make_side(side, sign):
        q = Lines()
        rng = np.random.default_rng((773 if upper else 511) + sign)
        U = rng.uniform
        t = np.linspace(0, 1, 10)

        def root(x, h):
            def trace(z):
                hit = tr.ray_cast((sign * x, 140, z), (0, -1, 0))[0]
                return hit[1] if hit and hit[1] > 58 else 0

            guess = np.interp(
                x,
                [21.0, 22.5, 25, 28, 31, 34, 37, 40, 42, 44, 45.4],
                [-2.04, -1.8, -1.4, -1, -0.9, -0.8, -0.9, -1, -1.1, -1.46, -1.54],
            )
            assert not trace(guess), (x, guess)
            a, b = guess, 7 if upper else -8
            for i in range(13):
                m = (a + b) / 2
                if trace(m):
                    b = m
                else:
                    a = m
            z = b + (h if upper else -h)
            return np.array([x, trace(z), z])

        def one(u, group, cluster, short):
            x = 21.12 + u * 24.13
            p = root(x, U(0.14, 0.6) if upper else U(0.35, 0.72))
            taper = curve(
                [
                    (0, 0.13),
                    (0.12, 0.48),
                    (0.26, 0.76),
                    (0.4, 0.87),
                    (0.60, 1.0),
                    (0.76, 0.99),
                    (0.92, 0.84),
                    (1.0, 0.49),
                ],
                u,
            )
            bunch = U(0.44, 0.71) if short else U(0.88, 1.09)
            span = (taper**0.81) * cluster[0] * bunch * length
            drift = (1.1 if upper else 0.75) * curve(
                [(0, -0.72), (0.23, -0.56), (0.41, 0.03), (0.68, 1.57), (0.93, 3.54), (1, 3.45)], u
            )
            reach = curve([(0, 3.2), (0.4, 5.38), (0.63, 4.86), (0.91, 3.46), (1.0, 2.52)], u)
            arc = cluster[1] * U(0.9, 1.12) * rise
            dx = (drift * span + (group - u) * 24 * 0.76 + cluster[2] + U(-0.35, 0.35)) * t
            dy = reach * (1 - (1 - t) ** 1.27) * span - 0.21 * (1 - t) ** 4
            dz = (
                span
                * arc
                * (
                    curve([(0, 1.6), (0.26, 2.26), (0.57, 3.53), (0.81, 3.24), (1.0, 2.72)], u) * (t**2.14)
                    - 0.78 * sin(t * pi) ** 1.03
                )
            )
            if opts.get("wing"):
                outer = smooth((u - 0.43) / 0.46)
                amp = 1 - 0.20 * (1 - outer)
                dz *= amp
                dz += (
                    outer
                    * (0.86 * t**2.78 - 0.26 * sin(pi * t))
                    * (0.45 + 0.6 * cluster[1])
                    * (0.61 if short else 1.0)
                )
                dy *= 1 - 0.11 * outer
                dx += t * (0.74 + 1.62 * outer) * smooth((u - 0.18) / 0.74) * (1 - 0.55 * short)
                dx += (group - u) * t * 11.6 + 0.56 * sin(28.3 * group + sign) * t * (0.6 + 0.46 * outer)
            if not upper:
                dx *= 0.88
                dy *= 0.58
                dz = span * arc * (-2.85 * t + 0.43 * sin(t * pi))
            if opts.get("veil"):
                dx = dx * 0.87 + 0.33 * t * sin(u * 72)
                dy = dy * 0.44 - 0.08 * (1 - t) ** 4
                mod = 0.85 + 0.22 * sin(32 * group + sign) + 0.16 * cos(69 * u)
                dz = span * arc * (-2.48 * t - 0.17 * sin(t * pi)) * mod
            path = (p + np.stack((dx, dy, dz), axis=1)) * [sign, 1.0, 1.0]
            if opts.get("sweep"):
                path[:, 0] += sign * (0.4 + u * 0.57) * t * span
                for j, pt in enumerate(path):
                    h = tr.ray_cast((pt[0], 140, pt[2]), (0, -1, 0))[0]
                    if h and h.y > 60:
                        outward = 0.16 + 0.83 * span
                        pt[1] = h.y - 0.092 + outward * (1.12 * t[j] + 0.067 * sin(pi * t[j]))
            c0 = U(0.073, 0.126) * (0.85 + 0.19 * taper) * fine
            if opts.get("wing"):
                c0 *= 0.92 + 0.29 * outer
            r = (
                c0
                * (0.75 if short else 1)
                * (0.08 + (0.85 + 0.1 * sin(t * pi)) * smooth((1 - t) / 0.86) ** 0.86)
            )
            value = shade * U(0.77, 1.34) * (1 + 0.48 * t**2)
            if opts.get("veil"):
                value *= 1 + 0.91 * (1 - smooth(t / 0.56))
            q.thread(
                path,
                [0, 0, 1],
                r,
                r * 0.89,
                value[:, None] * [1.079, 0.986, 0.922],
                6,
                "Inside" if u < 0.26 else "Fan" if u < 0.77 else "Wing",
            )

        for i in range(count):
            mid = (i + U(0.32, 0.67)) / count
            cluster = (U(0.83, 1.14), U(0.73, 1.18), U(-0.38, 0.27))
            n = int(rng.integers(3, 6) if upper else rng.integers(2, 4))
            for a in range(n):
                u = mid + ((a + U(0.06, 0.94)) / n - 0.5) * 1.15 / count
                one(np.clip(u, 0, 1), mid, cluster, False)
            if upper:
                for a in range(2):
                    u = (i + U(0.05, 0.97)) / count
                    one(u, u, (1.0, 1.0, U(-0.42, 0.4)), True)
        q.object(s, kind + "." + side, "03   ·   睫   /   Lashes", mat, True)
        v = np.vstack(q.parts)
        return {"fibres": len(q.parts), "bounds": np.round([v.min(0), v.max(0)], 3).tolist()}

    return {"R": make_side("R", -1), "L": make_side("L", 1)}
