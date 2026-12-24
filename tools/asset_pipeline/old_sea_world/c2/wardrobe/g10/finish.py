"""The fitted lining, wound sash, and separate last, upper, bindings and welt."""

from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
from draft import col, cores, g, np, bpy, MM, mr, native, fitting, tau
from garment import mesh_at
from studio import body
from studio.surface import unit
from pleats import fade

honey = [0.53, 0.287, 0.083]
blue = [0.046, 0.081, 0.12]
calf = [0.269, 0.16, 0.091]
heel = [0.092, 0.051, 0.032]
linen = [0.633, 0.526, 0.388]


def item(r, name, xyz, faces, mats, bind, slots=None, uv=None):
    obj = native.mesh(r.scene, "G10_" + name, xyz, faces, mats, tags=slots)
    body.part(obj, "attached")
    if uv is not None:
        layer = obj.data.uv_layers.new(name="OS.Fit")
        layer.uv.foreach_set("vector", np.ascontiguousarray(uv, "<f4").ravel())
    if bind is not None:
        if isinstance(bind, str):
            bind = ([bind], np.ones((len(xyz), 1)))
        names, w = bind
        fitting.bind(obj, r, names, w)
        fitting.inverse(obj, xyz)
    return obj


def tube(r, name, p, mats, bind, bands=None, caps=False):
    ny, nx = p.shape[:2]
    y, x = np.indices((ny - 1, nx))
    a = y * nx + x
    b = y * nx + (x + 1) % nx
    faces = col(a, b, b + nx, a + nx).reshape(-1, 4).tolist()
    s = x / nx
    t = y / (ny - 1)
    uv = (
        np.stack(
            [
                col(s, t),
                col(s + 1 / nx, t),
                col(s + 1 / nx, t + 1 / (ny - 1)),
                col(s, t + 1 / (ny - 1)),
            ],
            axis=-2,
        )
        .reshape(-1, 2)
        .tolist()
    )
    tags = np.zeros_like(x)
    for start, end, k in bands or []:
        tags[(y >= start) & (y < end)] = k
    tags = tags.ravel().tolist()
    if caps == "sole":
        # Bridge the sole across its width so no triangle spans the toe hinge.
        for j in range(nx // 2):
            ix = list(dict.fromkeys([j, (-j) % nx, (-j - 1) % nx, j + 1]))
            faces.append(ix)
            tags.append(1)
            uv.extend(
                [[0.5 - 0.49 * np.sin(q * tau / nx), 0.5 + 0.49 * np.cos(q * tau / nx)] for q in ix]
            )
    elif caps:
        for k in [0, ny - 1]:
            q = np.arange(nx) if k else np.arange(nx - 1, -1, -1)
            faces.append((q + k * nx).tolist())
            tags.append(0)
            uv.extend(
                col(0.5 + 0.49 * np.sin(q * tau / nx), 0.5 + 0.49 * np.cos(q * tau / nx)).tolist()
            )
    return item(r, name, p.reshape(-1, 3), faces, mats, bind, tags, uv)


def color(name, v, rough=0.75):
    return bpy.data.materials.get(name) or native.material(name, v, rough)


def sleeve_base(r, bind):
    # Copy only the master suit's fitted upper region. Transfer its exact pose weights
    # before shaping wrist folds and the little standing neck. Retain the source.
    r.set_view(1)
    bpy.context.view_layer.update()
    mesh = mesh_at(r.face)
    v = mr.points(mesh) * MM
    ns = mr.get(mesh.vertices, "normal", "<f4", 3) * np.sign(MM)
    ids = [p for p in mesh.polygons if p.material_index != 0]
    faces = np.array([p.vertices[:] for p in ids])
    z = v[:, 2]
    keep = (z > 1021) | ((v[:, 0] > 175) & (z > 839)) | ((v[:, 0] < -164) & (z > 996))
    mask = keep[faces].all(1)
    used, remap = np.unique(faces[mask], return_inverse=True)
    xyz = v[used]
    n = ns[used]
    x, y, z = xyz.T
    bands = np.array([p.material_index for p in ids])[mask] == 2
    tags = bands.astype(int)
    names = [q.name for q in r.face.vertex_groups]
    wg = np.zeros((len(used), len(names)))
    for j, i in enumerate(used):
        for group in mesh.vertices[i].groups:
            wg[j, group.group] = group.weight
    ok = wg.max(0) > 0.0001
    w = wg[:, ok]
    w /= np.maximum(1.0e-9, w.sum(1)[:, None])
    xyzw = ([q for q, t in zip(names, ok) if t], w)
    amt = np.full_like(z, 4.3)
    for s, head, wrist in [
        (1, [235, -70, 1062], [245, 41, 857]),
        (-1, [-187, -116, 1090], [-235, 108, 1134]),
    ]:
        direction = unit(np.array(head) - wrist)
        dist = np.sum((xyz - wrist) * direction, axis=1)
        u = (
            fade(x * s, 150 if s > 0 else 128, 207 if s > 0 else 175)
            * fade(dist, -8, 20)
            * fade(dist, 319, 202)
        )
        amt += u * (
            1.6
            + g(dist, 33 + s * 9 * n[:, 1], 6) * 4
            + g(dist, 68 - s * 20 * n[:, 0], 9) * 5
            + g(dist, 141 + 21 * n[:, 1], 14) * 4.8
            + g(dist, 194 - 22 * n[:, 0], 12) * 6.8
        )
    amt += fade(z, 1130, 1004) * g(x, 31, 90) * (2 + 2.4 * np.cos((z + x * 0.41) * 0.155))
    xyz = xyz + n * amt[:, None]
    shirt = item(
        r,
        "短衫与贴袖",
        xyz,
        remap.reshape(-1, 4),
        [color("细麻", linen), color("窄织口", [0.47, 0.313, 0.15])],
        xyzw if bind else None,
        tags,
    )
    if mesh.uv_layers.active:
        uv = mr.get(mesh.uv_layers.active.data, "uv", "<f4", 2)
        loops = np.array([p.loop_indices[:] for p in ids])[mask].ravel()
        shirt.data.uv_layers.new(name="OS.Fit").uv.foreach_set(
            "vector", np.ascontiguousarray(uv[loops], "<f4").ravel()
        )
    sub = shirt.modifiers.new("衬衣折面", "SUBSURF")
    sub.levels = 1
    sub.render_levels = 1
    solid = shirt.modifiers.new("衬衣厚度", "SOLIDIFY")
    solid.thickness = 0.0014
    r.set_view(2)
    return shirt


def cummerbund(r, bind):
    ma = [
        color("靛青绉绸", blue),
        color("织金", honey, 0.43),
        color("靛蓝反光", [0.095, 0.148, 0.188]),
    ]
    n = 160
    a = np.arange(n) * tau / n
    v = np.array(
        [
            0,
            0.019,
            0.032,
            0.053,
            0.062,
            0.076,
            *np.linspace(0.09, 0.90, 36),
            0.918,
            0.934,
            0.949,
            0.966,
            0.976,
            0.985,
            1.0,
        ]
    )[:, None]
    z = (
        1010
        + 108 * v
        + 11 * np.sin(a + 0.25)
        + 5 * np.cos(2 * a - 0.2)
        + (v - 0.5) * 10 * np.sin(a)
    )
    x, y, rx, ry = cores(z)
    b = 5 * g(v, 0.1, 0.056) + 6 * g(v, 0.91, 0.046)
    b = (
        b
        + 7 * g(v, 0.26 + 0.109 * np.sin(a - 0.08), 0.082)
        + 5 * g(v, 0.44 - 0.141 * np.sin(a - 0.44), 0.049)
    )
    b += 7 * g(v, 0.66 - 0.118 * np.sin(2 * a + 0.27), 0.105) + 3.2 * g(
        v, 0.71 + 0.114 * np.cos(a + 0.73), 0.027
    )
    d = 20 + 6 * (1 - v) + b
    pos = col(x + (rx + d) * np.sin(a), y + (ry + d) * np.cos(a), z)
    bones = ["Hips", "Spine", "Spine1"]
    w = fade(z, 1004, 1087)
    k = fade(z, 1071, 1144)
    weights = col(1 - w, w * (1 - k), w * k).reshape(-1, 3)
    tube(
        r,
        "绕腰绉带",
        pos,
        ma,
        (bones, weights) if bind else None,
        [(1, 2, 2), (3, 4, 1), (len(v) - 4, len(v) - 3, 2)],
    )
    # A second strip passes obliquely through the upper fold, tucking at the back.
    q = np.linspace(0, 1, 16)[:, None]
    ht = 1061 + 29 * np.sin(a - 0.26) + (q - 0.5) * 33 + 8 * np.sin(2 * a)
    x, y, rx, ry = cores(ht)
    d = 34 + 6 * (1 - q) + 5 * g(q, 0.77, 0.13) + 5 * g(q, 0.17, 0.17) - 2 * np.cos(a - 3.1)
    pos = col(x + (rx + d) * np.sin(a), y + (ry + d) * np.cos(a), ht)
    w = fade(ht, 1004, 1087)
    k = fade(ht, 1071, 1144)
    tube(
        r,
        "腰上压襻",
        pos,
        ma,
        (bones, col(1 - w, w * (1 - k), w * k).reshape(-1, 3)) if bind else None,
        [(1, 2, 2), (13, 14, 1)],
    )


def boots(r, bind):
    # Last sections in mm, local to the ankle. The medial toe recedes more slowly.
    rows = np.array(
        [
            (-6, -56, 200, 48),
            (-4, -59, 203, 50),
            (0, -60, 204, 51),
            (7, -60, 205, 51),
            (9, -59, 204, 50),
            (11, -60, 205, 51),
            (13, -60, 205, 51),
            (15, -57, 203, 49),
            (16, -56, 202, 48),
            (19, -56, 202, 48),
            (25, -56, 200, 48),
            (32, -56, 194, 47),
            (39, -55, 177, 46),
            (49, -54, 154, 44),
            (55, -53, 140, 43),
            (64, -52, 118, 41),
            (74, -49, 101, 40),
            (85, -47, 83, 40),
            (98, -47, 66, 39),
            (107, -49, 58, 41),
            (112, -51, 58, 44),
            (118, -47, 54, 40),
            (125, -46, 50, 38),
            (135, -48, 50, 40),
            (141, -46, 47, 38),
            (152, -45, 46, 38),
            (160, -45, 48, 39),
            (166, -48, 50, 42),
            (169, -49, 51, 43),
            (176, -47, 51, 41),
            (194, -48, 53, 43),
            (204, -51, 55, 46),
            (206, -58, 62, 52),
            (210, -61, 64, 54),
            (215, -62, 65, 55),
            (218, -62, 65, 55),
            (220, -61, 64, 54),
            (222, -60, 62, 53),
            (223, -55, 58, 48),
            (221, -52, 56, 46),
            (209, -47, 51, 42),
        ],
        float,
    )
    mats = [
        color("鞣革", calf),
        color("层底", heel),
        color("镶条", honey, 0.46),
        color("牛皮反口", [0.43, 0.263, 0.141]),
        color("系带", [0.106, 0.061, 0.036]),
    ]
    a = np.arange(64) * tau / 64

    def sp(x, p):
        return np.sign(x) * abs(x) ** p

    for s, side, foot, x0, y0 in [
        (1, "Left", "左", 98.3, -102.5),
        (-1, "Right", "右", -96.3, -15.0),
    ]:

        def skin(p):
            if not bind:
                return None
            x, y, z = p.reshape(-1, 3).T
            shin = fade(z, 74, 147)
            toe = fade(y - y0, 91, 140) * (1 - shin)
            return [side + x for x in ("Foot", "ToeBase", "Leg")], col(1 - shin - toe, toe, shin)

        def axis(y, z):
            return x0 + s * (
                np.interp(y, [-60, 0, 54, 111, 149, 172, 200], [4, 6, 14, 20, 20, 16, 9])
                + (2 if s < 0 else -2) * fade(y, 10, 115)
                + fade(z, 71, 216) * (3 if s > 0 else -10)
            )

        h, back, front, radius = rows.T[:, :, None]
        cs = sp(np.cos(a), 0.83)
        y = (front + back) * 0.5 + cs * (front - back) * 0.5
        z = (
            h
            + 5 * fade(y, 151, 197) * fade(h, 45, 8)
            + fade(h, 90, 135) * np.sin(a * 2 - 0.46) * 3.4
        )
        z += 5 * fade(h, 185, 222) * np.cos(a - 0.34)
        x = axis(y, z) + radius * sp(np.sin(a), 0.62) * (
            1 - 0.19 * fade(y, 78, -29) * fade(h, 88, 36)
        )
        p = col(x, y0 + y, z)
        tube(
            r,
            foot + "靴鞋楦",
            p,
            mats,
            skin(p),
            [
                (0, 5, 1),
                (5, 6, 3),
                (6, 8, 1),
                (18, 19, 1),
                (26, 28, 1),
                (28, 29, 3),
                (31, 37, 3),
                (34, 35, 2),
                (37, 40, 1),
            ],
            "sole",
        )
        # A continuous doubled lace passes over the instep and under the rolled edge.
        for offset in [1, -1]:
            path = []
            for i in range(7):
                for t in np.linspace(0, 1, 9, endpoint=False):
                    u = (i + t) / 7
                    z0 = 66 + 134 * u
                    dx = offset * (-1) ** i * (1 - 2 * t) * 24
                    f = np.interp(z0, rows[:31, 0], rows[:31, 2])
                    y = f + 3 - 0.012 * dx * dx + 1.4 * offset
                    path.append([axis(y, z0) + dx, y0 + y, z0])
            v = np.array(path)
            direction = unit(np.gradient(v, axis=0))
            normal = unit(np.cross(direction, [0, 1, 0.42]))
            tangent = unit(np.cross(direction, normal))
            angle = np.arange(7) * tau / 7
            cord = v[:, None] + 2 * (
                normal[:, None] * np.cos(angle)[None, :, None]
                + tangent[:, None] * np.sin(angle)[None, :, None]
            )
            tube(r, foot + "靴交叉绳" + str(offset), cord, [mats[4]], skin(cord), caps=True)


def rest_hair(r):
    # Keep the R14b rest shape. Add shawl clearance to the existing fitting key.
    for ob in r.scene.objects:
        if ob.type != "MESH" or not ob.name.startswith("Flow_") or ob.name == "Flow_Cap":
            continue
        p = mr.points(ob.data) * MM
        x, y, z = p.T
        gap = fade(-y, 19, 92) * fade(z, 1450, 1321) * fade(z, 982, 1193)
        if gap.max() < 0.01:
            continue
        if not ob.data.shape_keys:
            ob.shape_key_add(name="R14b", from_mix=False)
        name = "G02 · 披片净空"
        key = ob.data.shape_keys.key_blocks.get(name) or ob.shape_key_add(name=name, from_mix=False)
        v = np.array([q.co[:] for q in key.data])
        v[:, 1] += gap * 0.041
        key.data.foreach_set("co", np.ascontiguousarray(v, "<f4").ravel())
        key.value = 1
        ob.data.update()


def cuffs(r, bind):
    a = np.arange(48) * tau / 48
    mats = [
        color("象牙织边", [0.78, 0.68, 0.50]),
        color("织金", honey, 0.43),
        color("靛蓝反光", [0.095, 0.148, 0.188]),
    ]
    for side, arm, wrist in [
        ("Left", [235, -70, 1062], [245, 41, 857]),
        ("Right", [-187, -116, 1090], [-235, 108, 1134]),
    ]:
        direction = unit(np.array(arm) - wrist)
        across = unit(np.cross([0, 0, 1.0], direction))
        other = unit(np.cross(across, direction))
        t = np.array(
            [-7, -6, -5, -3, 1, 2, 4, 5, 7, 12, 16, 18, 21, 25, 27, 28, 30, 32, 36, 43, 47, 50]
        )[:, None]
        rad = 34 + fade(t, -7, 49) * 6 + 3 * g(t, -4, 4) + 3.5 * g(t, 25, 3) + 2 * g(t, 7, 2)
        p = np.array(wrist) + direction * (t + 3 * np.cos(a + 0.31))[:, :, None]
        p += (rad * np.cos(a))[:, :, None] * across + (rad * np.sin(a))[:, :, None] * other
        tube(
            r,
            side + "织口",
            p,
            mats,
            side + "ForeArm" if bind else None,
            [(2, 4, 1), (5, 6, 2), (6, 7, 1), (7, 12, 2), (12, 14, 1), (14, 16, 2)],
        )


def dress(r, bind):
    rest_hair(r)
    sleeve_base(r, bind)
    cummerbund(r, bind)
    cuffs(r, bind)
    boots(r, bind)
    bpy.context.view_layer.update()


def borders(r, k, p, tri, bind):
    """Cut narrow gilt inlays at constant surface distances. Each segment lies on its
    cloth triangle, including near curved corners. Use the same hem driver at playback."""
    from studio import wardrobe
    from mathutils.kdtree import KDTree

    edge = np.array(wardrobe.boundary(tri))
    samples = (
        p[edge[:, 0], None] * (1 - np.arange(10)[None, :, None] * 0.1)
        + p[edge[:, 1], None] * (np.arange(10)[None, :, None] * 0.1)
    ).reshape(-1, 3)
    tree = KDTree(len(samples))
    for i, q in enumerate(samples):
        tree.insert(q, i)
    tree.balance()
    dist = np.array([tree.find(q)[2] for q in p])
    a, b, c = p[tri].transpose(1, 0, 2)
    # The fitting space has the opposite handedness to Blender.
    n = -np.cross(b - a, c - a)
    normal = np.zeros_like(p)
    for q in tri.T:
        np.add.at(normal, q, n)
    pos = p + unit(normal) * 1.79
    pts = []
    faces = []
    uv = []

    def clip(poly, plane, sign):
        out = []
        for i, b in enumerate(poly):
            a = poly[i - 1]
            x, y = sign * (a[3] - plane), sign * (b[3] - plane)
            if (x >= 0) != (y >= 0):
                out.append(a + (b - a) * x / (x - y))
            if y >= 0:
                out.append(b)
        return out

    vd = np.column_stack((pos, dist))
    for lo, hi in [(10.0, 12.5), (18.0, 23.2)] if k != "blue" else [(10.0, 13.0)]:
        for face in tri[(dist[tri].min(1) < hi) & (dist[tri].max(1) > lo)]:
            poly = clip(clip(vd[face], lo, 1), hi, -1)
            if len(poly) < 3:
                continue
            q = np.asarray(poly)
            if q[:, 2].mean() > 1027 or (k == "blue" and q[:, 2].mean() > 238):
                continue
            i = len(pts)
            pts.extend(q[:, :3])
            faces.append(list(range(i, i + len(poly))))
            uv.extend(col((q[:, 0] + q[:, 1] * 0.14 + 400) / 800, (q[:, 3] - lo) / (hi - lo)))
    # Adjacent cuts share endpoints. Keep loop UVs distinct.
    uniq, keep, rev = np.unique(np.round(pts, 4), axis=0, return_index=True, return_inverse=True)
    rev = rev.ravel()
    fixed = []
    tex = []
    uv = np.array(uv)
    for face in faces:
        ids = list(dict.fromkeys(rev[face]))
        if len(ids) < 3:
            continue
        fixed.append(ids)
        tex.extend(uv[[face[list(rev[face]).index(i)] for i in ids]])
    name = "双织线_" + k
    obj = item(
        r,
        name,
        np.asarray(pts)[keep],
        fixed,
        [color("暗绣金", [0.57, 0.354, 0.141], 0.49)],
        "Hips" if bind else None,
        uv=tex,
    )
    return obj


def finish_pose(r, out):
    from draft import drape

    out.mkdir(parents=True, exist_ok=False)
    dress(r, False)
    drape.save(out, "last")
    from draft import pieces

    for k in ["blue", "fold", "lap"]:
        ob = next(o for o in r.scene.objects if o.get("os_fabric") == pieces[k])
        pos = mr.points(ob.data) * MM
        tri = mr.get(ob.data.loops, "vertex_index", "<i4").reshape(-1, 3)
        borders(r, k, pos, tri, False)
    drape.save(out, "full")


if __name__ == "__main__":
    from pathlib import Path
    from studio import form
    import sys

    finish_pose(form.FormRig(bpy.context.scene), Path(sys.argv[-1]))
