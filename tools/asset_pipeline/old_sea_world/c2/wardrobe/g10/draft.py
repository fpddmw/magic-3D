"""G03–05. Draft to the 781 cross sections. All flat and posed distances are millimetres."""

import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "g02"))
from garment import bpy, cutting, fitting, tailoring, mr, np, start, MM, dump, drape, files, smooth
from studio import native
from types import SimpleNamespace

tau = np.pi * 2
pieces = {
    "blue": "灰蓝内裙",
    "fold": "左内襟",
    "lap": "右反襟",
    "shawl": "背斜披",
    "wing": "左开袖",
}
linen = [0.77, 0.664, 0.51]
silver = [0.667, 0.568, 0.431]
indigo = [0.091, 0.141, 0.196]


def g(t, c, w):
    return np.exp(-(((t - c) / w) ** 2))


def interp(v, rows):
    r = np.asarray(rows)
    return [np.interp(v, r[:, 0], q) for q in r.T[1:]]


def col(*v):
    return np.stack(v, axis=-1)


def cores(z):
    return interp(
        z,
        [
            (80, 1, -46, 245, 192),
            (260, 5, -28, 230, 186),
            (490, 16, -16, 211, 168),
            (660, 24, -15, 193, 158),
            (805, 37, -21, 185, 144),
            (890, 43, -37, 177, 138),
            (945, 44, -35, 165, 129),
            (1000, 42, -12, 143, 106),
            (1040, 37, 0, 126, 93),
            (1080, 30, 0, 117, 85),
            (1110, 29, -3, 120, 86),
        ],
    )


def fan(name):
    # Left underlap and right overlap meet high on her left, split again at back.
    inner = name == "blue"
    if inner:
        al, ar, n = -np.pi, np.pi, 32
        height = [
            (0, 158),
            (0.08, 144),
            (0.33, 133),
            (0.48, 141),
            (0.59, 138),
            (0.76, 145),
            (0.92, 148),
            (1, 158),
        ]
    elif name == "fold":
        al, ar, n = -0.19, 3.65, 20
        height = [
            (0, 597),
            (0.09, 498),
            (0.19, 352),
            (0.26, 302),
            (0.31, 273),
            (0.4, 332),
            (0.5, 438),
            (0.61, 487),
            (0.71, 544),
            (0.81, 496),
            (0.91, 461),
            (1, 437),
        ]
    else:
        al, ar, n = -3.55, 0.88, 24
        height = [
            (0, 361),
            (0.105, 401),
            (0.23, 328),
            (0.32, 269),
            (0.39, 336),
            (0.49, 418),
            (0.60, 475),
            (0.68, 525),
            (0.79, 619),
            (0.87, 724),
            (0.94, 863),
            (1, 991),
        ]
    mid = (ar + al) / 2
    step = 15.0 if inner else 12.2
    slope = 0.167 if inner else 0.132
    ztop = 1083 if inner else 1080.0
    r0 = (175 if inner else (187 if name == "fold" else 204)) / slope
    u = np.linspace(0, 1, n + 1)
    ph = (al + u * (ar - al) - mid) * slope

    def arc(z):
        return col((r0 + ztop - z) * np.sin(ph), -(r0 + ztop - z) * np.cos(ph))

    poly = np.vstack([arc(np.interp(u, *np.array(height).T)), arc(ztop)[::-1]])

    def place(p):
        x, y = p.T
        a = np.arctan2(x, -y) / slope + mid
        z = ztop + r0 - np.hypot(x, y)
        t = (a - al) / (ar - al)
        if name == "fold":
            a += 0.36 * (1 - smooth(t / 0.39)) * smooth((ztop - z) / 464)
        if name == "lap":
            a -= 0.26 * smooth((ztop - z) / 400) * smooth(t / 0.76)
        fall = smooth((ztop - z) / 568)
        cx, cy, rx, ry = cores(z)
        # Eased, unequally spaced pleats pressed at the waist, opened towards the floor.
        if inner:
            ang = a + 0.026 * np.sin(5 * a) + 0.014 * np.cos(7 * a) + 0.025 * fall * np.sin(3 * a)
            pk = 21 * ang
            d = 3.8 + fall * 6
            rise = 5 + d * (0.6 + np.sin(pk) - 0.22 * np.cos(2 * pk)) + 3 * np.cos(9 * ang)
        else:
            phase = a + (0.0024 if name == "lap" else -0.0021) * (992 - z)
            rise = (37 if name == "fold" else 54) + smooth((ztop - z) / 340) * (
                3 + 7 * np.cos(10 * phase) + 3 * np.sin(6 * phase)
            )
            rise *= 0.43 + 0.57 * smooth((ztop - z) / 130)
        return col(cx + (rx + rise) * np.sin(a), cy + (ry + rise) * np.cos(a), z)

    return poly, list(range(n + 1, 2 * n + 1)), [(n, 2 * n + 1)] if inner else [], place, step


def trapeze(name):
    if name == "shawl":
        # u: her right across the back to the shoulder. v: waist up.
        rows = [
            (0, -29, 32, -87, 1045, -40, 1022),
            (91, -96, 106, -133, 1110, 44, 1034),
            (187, -142, 177, -139, 1193, 137, 1088),
            (280, -182, 195, -128, 1280, 197, 1169),
            (348, -156, 144, -90, 1350, 197, 1230),
            (438, -74, 80, 44, 1387, 189, 1329),
            (511, -37, 35, 114, 1389, 172, 1364),
        ]
    else:
        rows = [
            (0, -18, 17, -111, 721, -83, 733),
            (91, -72, 59, -161, 812, -28, 838),
            (193, -112, 114, -190, 909, 24, 931),
            (312, -130, 130, -184, 1017, 23, 1047),
            (425, -124, 108, -157, 1129, 3, 1138),
            (525, -111, 93, -148, 1223, 4, 1231),
            (603, -90, 81, -130, 1300, 20, 1305),
            (680, -64, 65, -114, 1361, -2, 1360),
        ]
    h, l, r, *_ = np.array(rows).T
    poly = np.vstack([col(r, h), col(l[::-1], h[::-1])])
    n = len(rows)

    def place(p):
        x, z = p.T
        lo, hi, yl, zl, yr, zr = interp(z, rows)
        u = (x - lo) / (hi - lo)
        t = z / h[-1]
        v = yl * (1 - u) + u * yr
        a = zl * (1 - u) + u * zr
        if name == "shawl":
            y = np.interp(
                a,
                [1000, 1050, 1110, 1170, 1230, 1300, 1340, 1370, 1390],
                [-110, -97, -101, -125, -146, -148, -142, -128, -103],
            )
            side = smooth((abs(v - 26) - 70) / 122)
            y += side * (55 - 23 * smooth((a - 1200) / 122))
            y += smooth((1100 - a) / 78) * (41 + 42 * (1 - u))
            y -= np.sin(np.pi * t) * (13 + 8 * np.cos(7 * np.pi * u))
            y += smooth((t - 0.887) / 0.113) * 19
            return col(v, y, a)
        m = np.interp(t, [0, 0.22, 0.5, 0.69, 0.87, 1], [276, 293, 291, 279, 250, 183])
        m += 10 * np.cos(4 * np.pi * u + 0.4 * t) * np.sin(np.pi * t) - 46 * (
            (u - 0.5) * 2
        ) ** 2 * smooth((t - 0.43) / 0.42)
        m += np.interp(t, [0, 0.45, 1], [16, 9, 0])
        m += smooth((t - 0.903) / 0.097) * (34 * ((u - 0.5) * 2) ** 2 - 3)
        a += 22 * smooth((t - 0.88) / 0.12) * np.sin(np.pi * u)
        return col(m, v, a)

    return poly, [n - 1, 2 * n - 1] if name == "shawl" else [n - 1], [], place, 8.5


def paper(k):
    poly, pins, seams, place, step = fan(k) if k in ("lap", "fold", "blue") else trapeze(k)
    n = len(poly)
    panel = dict(
        vertices=poly.tolist(),
        edges=[dict(endpoints=[i, (i + 1) % n]) for i in range(n)],
        translation=[0, 0, 0],
        rotation=[0, 0, 0],
    )

    def edge(i):
        return dict(panel=k, edge=i)

    pin = [edge(i) for i in pins]
    if k == "wing":
        pin.extend([dict(edge(3), interval=[0, 0.062]), dict(edge(2), interval=[0.93, 1])])
    if k == "shawl":
        pin.append(dict(edge(9), interval=[0.76, 1]))
    tint = {"blue": indigo, "fold": silver}.get(k, linen)
    spec = dict(
        properties=dict(
            curvature_coords="relative",
            units_in_meter=1000,
            normalize_panel_translation=False,
            normalized_edge_loops=True,
        ),
        pattern=dict(panels={k: panel}, stitches=[[edge(a), edge(b)] for a, b in seams]),
        studio=dict(
            step_mm=step,
            pins=pin,
            binding={},
            tint=tint,
            flip=[k] if k in ("shawl", "wing") else [],
        ),
    )
    return spec, place


def outward(p):
    x, y, z = p.T
    cx, cy, rx, ry = cores(z)
    a, b = x - cx, y - cy
    dist = np.maximum(np.hypot(a, b), 1)
    return col(a / dist, b / dist, np.zeros_like(z)), dist


def cover(p, prior, gap):
    # Envelope of the actual fitted surface in height and circumference.
    from mathutils.kdtree import KDTree

    normal, dist = outward(p)
    coords = normal * 186
    coords[:, 2] = p[:, 2]
    low = dist.copy()
    for pts in prior:
        other, radii = outward(pts)
        other *= 186
        other[:, 2] = pts[:, 2]
        tree = KDTree(len(pts))
        for j, v in enumerate(other):
            tree.insert(v, j)
        tree.balance()
        for j, x in enumerate(coords):
            near = tree.find_range(x, 29)
            if near:
                low[j] = max(low[j], max(radii[i] + gap - 0.026 * ll**2 for _, i, ll in near))
    return p + (low - dist)[:, None] * normal


def solve(r, k, dest, prior):
    dest.mkdir(parents=True, exist_ok=False)
    spec, place = paper(k)
    data, c = cutting.cut(spec)
    print("CUT", k, len(data["flat"]), len(data["seams"]), flush=True)
    data["wrap"] = place(data["flat"])
    # Wind the normals outward before the physical drape.
    x = data["wrap"][data["faces"]]
    cross = np.cross(x[:, 1] - x[:, 0], x[:, 2] - x[:, 0])
    orient = (
        -cross[:, 0]
        if k == "wing"
        else cross[:, 1]
        if k == "shawl"
        else -np.sum(cross[:, :2] * (x[:, 0, :2] - [29, -10]), axis=1)
    )
    if np.median(orient) < 0:
        data["faces"] = data["faces"][:, ::-1].copy()
        spec["studio"]["flip"] = [] if spec["studio"]["flip"] else [k]
    opts = dict(
        fitting.preset("linen"),
        bend=0.86 if k == "blue" else 0.6,
        air=4,
        quality=9,
        self_mm=2.8,
        skin_mm=2.2,
        gap_mm=5.0,
        tension=5.0,
    )
    original = data["wrap"].copy()
    from garment import support_tree, clearance

    tree = support_tree(r)
    under = [read(v)[1]["xyz"] for v in prior]
    for _ in range(3):
        v = fitting.relax(data, 42)
        if k in ("wing", "shawl"):
            v = clearance(tree, v, 8.0)
        data["wrap"] = cover(v, under, 10.0) if under else v
    if under:
        for _ in range(2):
            v = drape.fair(data["wrap"], data["faces"], (1 - data["pin"]) * 0.35, 2)
            data["wrap"] = cover(v, under, 9.0)
    data["placed"] = data["wrap"].copy()
    steps = dict(blue=26, fold=34, lap=38, wing=32, shawl=27)[k]
    support = []
    for key in prior:
        rec, d = read(key)
        support.append(fitting.make(SimpleNamespace(scene=r.scene, arm=None), key.name, rec, d))
    if k in ("blue", "fold", "lap"):
        # Dress before lowering the hands. The unchanged hands provide outside
        # pressure in the fitting pass. Use the exact posed pelvis and legs here.
        m = r.face.evaluated_get(bpy.context.evaluated_depsgraph_get()).data
        m.calc_loop_triangles()
        ids = mr.get(m.loop_triangles, "vertices", "<i4", 3)
        names = [q.name for q in r.face.vertex_groups]
        body = np.array(
            [
                bool(v.groups)
                and names[max(v.groups, key=lambda a: a.weight).group]
                in (
                    "Hips",
                    "Spine",
                    "Spine1",
                    "RightUpLeg",
                    "LeftUpLeg",
                    "LeftLeg",
                    "RightLeg",
                    "LeftFoot",
                    "RightFoot",
                )
                for v in m.vertices
            ]
        )
        ids = ids[body[ids].all(1)]
        keep, ix = np.unique(ids.ravel(), return_inverse=True)
        collider = native.mesh(
            r.scene, "Waist & leg fitting", mr.points(m)[keep] * MM, ix.reshape(-1, 3), []
        )
    else:
        collider = r.face
    cols = (
        [collider]
        + support
        + [o for o in r.scene.objects if o.get("os_part") == "rod" and not o.hide_render]
    )
    data["fitted"], movement = fitting.sew(r.scene, data, steps, cols, opts)
    data["wrap"] = original
    fitting.weld(data, True)
    stats = drape.lengths(c, data)
    print("RAW", k, movement, stats["ratio"]["fitted"], flush=True)
    rec = dict(
        spec=spec,
        curves=c,
        body=tailoring.source_key(r.state()),
        frame=781,
        level=2,
        visible=True,
        support={},
        folds=[],
        lengths=stats,
        solve=dict(
            method="Cloth",
            steps=steps,
            options=opts,
            movement=movement,
            colliders=[
                "hip & legs" if k in ("blue", "fold", "lap") else "skin",
                "rod",
                *[d.name for d in prior],
            ],
        ),
    )
    np.savez_compressed(dest / "raw.npz", **data)
    dump(dest / "panel.json", rec)
    drape.flat_export(dest, [(pieces[k], rec, data)])
    (dest / "paper.svg").write_text(cutting.diagram([(pieces[k], rec, data)]))


def read(folder):
    return files.load_recipe(folder / "panel.json"), dict(
        np.load(folder / "raw.npz", allow_pickle=False)
    )


if __name__ == "__main__":
    dest, k, *prior = sys.argv[sys.argv.index("--") + 1 :]
    if dest == "--saved":
        import shutil

        root = Path(k)
        root.mkdir(parents=True, exist_ok=False)
        for key, name in pieces.items():
            folder = root / key
            shutil.copytree(HERE / "solve" / key, folder)
            rec, data = read(folder)
            drape.flat_export(folder, [(name, rec, data)])
            (folder / "paper.svg").write_text(cutting.diagram([(name, rec, data)]))
        sys.exit(0)
    rig = start()
    rig.set_view(1)
    bpy.context.view_layer.update()
    solve(rig, k, Path(dest), [Path(x) for x in prior])
