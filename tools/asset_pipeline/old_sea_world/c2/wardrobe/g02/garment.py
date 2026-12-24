"""G01–02. Two fitted paper studies on a copy of the R14b studio master. All distances in mm."""

import sys
from pathlib import Path
from types import SimpleNamespace

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parents[2] / "workbench"))
from studio import cutting, drape, files, fitting, form, tailoring
from studio import multires as mr
from studio.rig import dump
from studio.surface import MM


def rows(p, cfg, i):
    original = np.array(p["rows"], float)
    y = original[:, 0] * cfg["fall"][i]
    u = original[:, 1:3].copy()
    u[1:-1] *= cfg["fan"][i]
    return y, u


def pattern(p, cfg, i):
    y, u = rows(p, cfg, i)
    a, b = u.T
    n = len(y)
    loop = np.vstack([np.c_[b, y], np.c_[a[::-1], y[::-1]]])
    key = p["label"]
    piece = dict(
        vertices=loop.tolist(),
        edges=[dict(endpoints=[j, (j + 1) % (n * 2)]) for j in range(2 * n)],
        translation=[0, 0, 0],
        rotation=[0, 0, 0],
    )

    def pin(j, lo=0.0, hi=1.0):
        return dict(panel=key, edge=j, interval=[lo, hi])

    pins = [pin(n - 1)]
    if i == 0:
        pins.extend([pin(2 * n - 1), pin(2 * n - 4, 0.78), pin(2 * n - 3, 0, 0.24)])
    else:
        pins.extend([pin(2, 0.973), pin(3, 0, 0.045)])
    strength = (
        [0.85, 1.0, 0.98, 0.86, 0.84, 0.86] if i == 0 else [0.2, 0.9, 0.98, 0.91, 0.85, 0.83, 0.6]
    )
    pleats = dict(rows=np.c_[y, u, strength].tolist(), angles=p["pleating"])
    return dict(
        properties=dict(
            curvature_coords="relative",
            units_in_meter=1000,
            normalize_panel_translation=False,
            normalized_edge_loops=True,
        ),
        pattern=dict(panels={key: piece}, stitches=[]),
        studio=dict(
            step_mm=p["step"],
            pins=pins,
            pleats={key: pleats},
            binding=dict(bones=p["bones"], smooth=9),
            tint=[0.78, 0.702, 0.58] if not i else [0.73, 0.64, 0.52],
        ),
    )


def lerp(a, b, t):
    return a + (b - a) * t


def smooth(x):
    x = np.clip(x, 0, 1)
    return x * x * (3 - 2 * x)


def guide(p, cfg, i, d):
    """Physical basting stations only for lay-in. The free result comes directly from Cloth."""
    y, u = rows(p, cfg, i)
    x, along = d["flat"].T
    key = p["label"]
    a, b = [np.interp(along, y, t) for t in u.T]
    f = (x - a) / (b - a)
    l, r, h, k = [np.interp(along, y, t) for t in np.array(p["rows"]).T[3:]]
    # Use the actual pressed cross-grain and relief from the cutting table.
    press, depth, _ = d["wrap"].T
    power = 0.82 if cfg["fan"][i] > 1 else 0.78
    wave = press - (a + b) / 2
    off = power * (wave - (x - (a + b) / 2) * 0.70) / (b - a)
    q = np.clip(f + off * np.sin(f * np.pi), 0, 1)
    v = lerp(l, h, q)
    z = lerp(r, k, q)
    gain = 0.91 if cfg["fan"][i] > 1 else 0.76
    if key == "stole":
        # Front sternum and waist stations measured from the R14b 781 sections.
        mid = np.interp(
            z,
            [1010, 1080, 1125, 1160, 1200, 1235, 1260, 1290, 1320, 1345, 1360],
            [87, 79, 83, 87, 101, 111, 107, 87, 60, 38, 24],
        )
        side = smooth((np.abs(v - 30) - 54) / 100.0)
        front = mid - side * np.interp(z, [1030, 1120, 1240, 1310, 1350], [85, 81, 57, 41, 28])
        # Seat the shoulder and side eyelets on their actual supports.
        rise = smooth((y[-1] - along) / 94)
        lift = smooth((along - 3) / 85) * rise
        side_pin = smooth((f - 0.02) / 0.29)
        z += rise * smooth(along / 108) * (1 - f) ** 2 * 29
        v += rise * smooth(along / 110) * (1 - f) ** 3 * 8
        front -= rise * smooth(along / 108) * (1 - f) ** 2 * 40
        target = np.interp(f, [0, 0.42, 1], [43, 55, 75])
        basting = lerp(
            target, front + 11 + lift * (12 + depth * gain * side_pin), smooth(along / 96)
        )
        basting -= smooth((f - 0.67) / 0.33) * smooth(along / 120) * rise * 36
        return np.c_[v, basting, z]
    # In profile, let the long outside corner fall behind the projecting forearm.
    x = np.interp(along, y, [-217, -221, -230, -239, -218, -185, -120])
    x += np.interp(along, y, [0, 0, 27, 15, 14, 18, 0]) * (1 - 2 * f)
    x += smooth((f - 0.56) / 0.44) * np.interp(along, y, [4, 10, 19, 24, 58, 51, 0])
    v += np.interp(along, y, [0, 7, 11, 6, 44, 28, 0]) * smooth((f - 0.4) / 0.55)
    v -= np.interp(along, y, [25, 43, 32, 23, 28, 8, 0]) * smooth((0.39 - f) / 0.39)
    x -= smooth((y[-1] - along) / 96) * (5 + gain * depth)
    x += smooth((along - y[-2]) / (y[-1] - y[-2])) * 10
    x = lerp(
        x,
        -253.0 + (1 - f) * 8,
        smooth((f - 0.85) / 0.15) * smooth(1 - np.abs(along / y[3] - 1) * 5),
    )
    z += smooth((along - y[-2]) / (y[-1] - y[-2])) * 20 * np.sin(np.pi * f)
    return np.c_[x, v, z]


def mesh_at(obj):
    return obj.evaluated_get(bpy.context.evaluated_depsgraph_get()).data


def support_tree(rig):
    mesh = mesh_at(rig.face)
    mesh.calc_loop_triangles()
    tri = mr.get(mesh.loop_triangles, "vertices", "<i4", 3)
    xyz = mr.points(mesh) * 1000.0
    return BVHTree.FromPolygons(
        xyz, tri[(xyz[:, 2][tri].max(1) > 690) & (xyz[:, 2][tri].min(1) < 1480)], all_triangles=True
    )


def clearance(tree, v, gap):
    """Unsnag the unsewn layout. Never modify the body."""
    surf = v * np.sign(MM)
    for j, x in enumerate(surf):
        near, n, _, dist = tree.find_nearest(x)
        if dist > 75:
            continue
        cosine = (Vector(x) - near).dot(n)
        if cosine < gap:
            surf[j] = near + gap * n
    return surf * np.sign(MM)


def fit(rig, p, cfg, i, tree, dst):
    name = p["name"]
    spec = pattern(p, cfg, i)
    d, curves = cutting.cut(spec)
    d["wrap"] = guide(p, cfg, i, d)
    d["wrap"] = clearance(tree, d["wrap"], 8)
    raw = d["wrap"].copy()
    for _ in range(9):
        d["wrap"] = clearance(tree, fitting.relax(d, 138), 7.0)
    d["placed"] = d["wrap"].copy()
    opts = dict(
        fitting.preset(p["cloth"]),
        bend=0.62 if not i else 0.51,
        quality=8,
        self_mm=2.65,
        air=3,
        gap_mm=4.5,
        skin_mm=2.3,
    )
    steps = 36 if not i else 40
    print("solve", name, len(d["flat"]), flush=True)
    colliders = [rig.face] + [
        o for o in rig.scene.objects if o.get("os_part") == "rod" and not o.hide_render
    ]
    d["fitted"], measure = fitting.sew(rig.scene, d, steps, colliders, opts)
    d["wrap"] = raw
    fitting.weld(d, True)
    stats = drape.lengths(curves, d)
    print(name, measure, stats["ratio"], flush=True)
    rec = dict(
        spec=spec,
        curves=curves,
        body=tailoring.source_key(rig.state()),
        frame=781,
        level=2,
        visible=True,
        support={},
        folds=[],
        lengths=stats,
        solve=dict(
            steps=steps, options=opts, movement=measure, colliders=["skin", "rod"], method="Cloth"
        ),
        drafting=dict(rails=p["rows"], amount=cfg),
    )
    np.savez_compressed(dst / f"{i}.npz", **d)
    dump(dst / f"{i}.json", rec)
    return (name, rec, d)


def start():
    r = form.FormRig(bpy.context.scene)
    if r.state()["pattern"] or "OldSea_Locks" not in r.scene.objects:
        raise ValueError("请从 R14b 只读母版进入")
    r.scene.frame_set(781)
    r.set_view(2)
    bpy.context.view_layer.update()
    r.guard()
    return r


def source(path, design):
    return [
        (
            p["name"],
            files.load_recipe(path / f"{i}.json"),
            dict(np.load(path / f"{i}.npz", allow_pickle=False)),
        )
        for i, p in enumerate(design["panels"])
    ]


def cut(r, design, variant, dst, replay=False):
    dst.mkdir(parents=True, exist_ok=False)
    dump(dst / "cut.json", design)
    if replay:
        # Keep the originally solved vertex arrays, including the unclamped extremes.
        import shutil

        saved = HERE / "solve" / variant
        records = source(saved, design)
        for i, (_, rec, _) in enumerate(records):
            p = design["panels"][i]
            if (
                rec["spec"] != pattern(p, design["variants"][variant], i)
                or rec["drafting"]["rails"] != p["rows"]
                or rec["body"] != tailoring.source_key(r.state())
            ):
                raise ValueError("原解与纸样或母版不同，需另裁。")
            for ext in (".npz", ".json"):
                shutil.copyfile(saved / (str(i) + ext), dst / (str(i) + ext))
    else:
        r.set_view(1)
        bpy.context.view_layer.update()
        tree = support_tree(r)
        records = [
            fit(r, p, design["variants"][variant], i, tree, dst)
            for i, p in enumerate(design["panels"])
        ]
    drape.flat_export(dst, records)
    (dst / "paper.svg").write_text(cutting.diagram(records))
    r.set_view(2)
    for name, rec, d in records:
        rec = dict(rec, spec={**rec["spec"], "studio": {**rec["spec"]["studio"], "binding": {}}})
        obj = fitting.make(SimpleNamespace(scene=r.scene, arm=None), name, rec, d)
        obj.name = "S1." + name
    drape.save(dst, "S1")


if __name__ == "__main__":
    variant, root, *opts = sys.argv[sys.argv.index("--") + 1 :]
    cut(
        start(), files.load_recipe(HERE / "cut.json"), variant, Path(root), replay="--saved" in opts
    )
