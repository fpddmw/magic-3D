"""Assemble saved S1–S4 layers into an editable FormRig, then publish the original M10 takes."""

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from garment import (
    MM,
    bpy,
    files,
    fitting,
    form,
    mr,
    np,
    rows,
    smooth,
    source,
    start,
    tailoring,
)
from studio import motion_exchange, motion_fit
from supports import comb, fittings


def bind_piece(r, ob, i, p, cfg, d, rec):
    names = rec["bones"]
    w = d["weights"].copy()
    y, u = rows(p, cfg, i)
    x, h = d["flat"].T
    a, b = [np.interp(h, y, l) for l in u.T]
    f = (x - a) / (b - a)
    t = h / y[-1]
    if not i:
        for bone, amount in (
            ("LeftShoulder", smooth((t - 0.74) / 0.24)),
            ("Spine", smooth((0.29 - t) / 0.25)),
        ):
            w *= 1 - amount[:, None]
            w[:, names.index(bone)] += amount
    else:
        # The long hem hangs from the upper arm, not from the nearest thigh.
        shoulder = smooth((t - 0.72) / 0.26)
        elbow = smooth((f - 0.35) / 0.6) * np.exp(-(((t - 0.55) / 0.194) ** 2))
        lower = 0.115 + 0.79 * elbow
        w *= 0
        for bone, value in {
            "RightArm": (1 - shoulder) * (1 - lower),
            "RightShoulder": shoulder,
            "RightForeArm": (1 - shoulder) * lower,
        }.items():
            w[:, names.index(bone)] = value
    for g in list(ob.vertex_groups):
        if g.name != "OS.Pin":
            ob.vertex_groups.remove(g)
    ob.modifiers.clear()
    w /= w.sum(1)[:, None]
    fitting.bind(ob, r, names, w)
    d["weights"] = w
    rec["bind_error_mm"] = fitting.inverse(ob, d["xyz"])
    d["rest"] = mr.points(ob.data) * MM


def apply_layers(r, ob, d, rec, layers, ops):
    old = d["rest"]

    def add(xyz, op):
        nonlocal old
        fitting.inverse(ob, xyz)
        now = mr.points(ob.data) * MM
        d["fold_" + str(len(rec["folds"]))] = (now - old).astype("<f4")
        old = now
        rec["folds"].append(dict(op=op, weight=1.0))

    xyz = layers["silhouette"].copy()
    add(xyz, dict(name="S2 · 轮廓", tool="tailor"))
    for k, op in enumerate(ops):
        xyz += layers["stroke" + str(k)]
        add(xyz, dict(**op["op"], tool="fold"))
    add(layers["ridge"], dict(name="S3 · 转折与接触", tool="tailor"))
    add(layers["finish"], dict(name="S4 · 雕刻转移", tool="tailor"))


def cap_clearance(ob, rec, d, layers):
    """Skin transfer on 781. Park both signs so the editable neutral matches S4.
    Fullness is only applied in the export copy and released on arm flexion."""
    v = layers["finish"]
    y = d["flat"][:, 1]
    t = y / y.max()
    rolled = np.exp(-(((t - 0.888) / 0.091) ** 2) - ((v[:, 1] + 110) / 64) ** 2)
    rolled *= smooth((1 - t) / 0.057) * (1 - d["pins"])
    original = mr.points(ob.data) * MM
    fitting.inverse(ob, v + rolled[:, None] * np.array([-13.0, -9.0, 6.0]))
    shift = mr.points(ob.data) * MM - original
    fitting.inverse(ob, v)
    for name, delta in [("后袖山活动量", shift), ("回臂松解", -shift)]:
        d["fold_" + str(len(rec["folds"]))] = delta.astype("<f4")
        rec["folds"].append(dict(op=dict(name=name, tool="tailor"), weight=0.0))


def build(r, src, sculpt, out, variant):
    out.mkdir(parents=True, exist_ok=False)
    design = files.load_recipe(src / "cut.json")
    records = source(src, design)
    cfg = design["variants"][variant]
    fittings(r, True)
    comb(r)
    for i, (name, rec, d) in enumerate(records):
        p = design["panels"][i]
        ob = fitting.make(r, name, rec, d)
        bind_piece(r, ob, i, p, cfg, d, rec)
        layers = dict(np.load(sculpt / f"{i}.npz"))
        import json

        ops = json.loads((sculpt / f"{i}.json").read_text())
        apply_layers(r, ob, d, rec, layers, ops)
        if i:
            op = dict(ops[4]["op"], name="提肘释放", height=5.0, weight=0.0, tool="fold")
            d["fold_" + str(len(rec["folds"]))] = (
                tailoring.crease(ob, rec, d, op) * (1 - d["pins"])[:, None]
            )
            rec["folds"].append(dict(op=op, weight=0.0))
            cap_clearance(ob, rec, d, layers)
        tailoring.publish(r, r.state(), name, ob, rec, d)
        print("BOUND", name, len(ob.data.vertices), flush=True)
    r.guard()
    r.update({**r.state(), "name": "G02 · " + variant + " · 05"})
    files.save_copy(r, out / "edit.blend")
    (out / "papers").mkdir()
    tailoring.write(r, out / "papers")


def publish(r, out, bank, variant, volume):
    sleeve = r.state()["pattern"]["右开袖"]
    r.edit(dict(tool="cloth_weight", piece="右开袖", index=len(sleeve["folds"]) - 2, weight=1.0))
    sleeve = r.state()["pattern"]["右开袖"]
    d = tailoring.data_for(r, sleeve)
    y = d["flat"][:, 1]
    ref = mr.points(tailoring.fabric(r, "右开袖").data)[:, [0, 2, 1]] * [1000, 1000, -1000]
    a = ref[(y > 0.40 * y.max()) & (y < 0.50 * y.max())].mean(0)
    b = ref[y < 0.10 * y.max()].mean(0)
    print("SLEEVE axis", a, b, flush=True)
    base = dict(
        ratio=0.94,
        crease_deg=34,
        thickness_mm=1.7,
        facing_mm=5.0,
        piping_mm=1.15,
        tint=[0.578, 0.354, 0.155],
    )
    motion = dict(
        anchor="RightArm",
        start=a.tolist(),
        end=b.tolist(),
        sections=6,
        frequency=18,
        drag=0.62,
        gravity=0.36,
    )
    items = {
        "fabric.前斜披": base,
        "fabric.右开袖": dict(
            base,
            motion=motion,
            correctives=[
                dict(
                    layer=len(sleeve["folds"]) - 3, bone="RightForeArm", axis="X", start=22, end=78
                ),
                dict(layer=len(sleeve["folds"]) - 1, bone="RightArm", axis="Y", start=-33, end=-13),
            ],
        ),
    }
    barriers = [
        dict(items=["fabric.右开袖"], **{"from": f, "to": t}, radius_mm=rad)
        for f, t, rad in [
            ("RightUpLeg", "RightLeg", 100),
            ("RightForeArm", "RightHand", 43),
            ("RightHand", "RightHandMiddle1", 44),
        ]
    ]
    r.edit(dict(tool="motion_grip", mm=-78.8833))
    motion_exchange.read_library(r, bank / "layers.motion.json", 1)
    parts = [
        k
        for k in motion_fit.visible(r)
        if not k.startswith(("hair.", "attached.")) or k.startswith("attached.G02_")
    ]
    title = "G02 · " + ("A 收敛" if variant == "A" else "B 宽裕")
    motion_exchange.package(
        r,
        out,
        parts=parts,
        title=title,
        volume=volume,
        extra={"hair": "locks.glb", "title": title},
        clothes=dict(items=items, obstacles=barriers),
    )
    from studio import body_export

    carrier = r.scene.objects["OldSea_Locks"]
    copies = []
    for ob in list(r.scene.objects):
        if ob.type != "MESH" or ob.parent != carrier:
            continue
        new = ob.copy()
        new.data = ob.data.copy()
        r.scene.collection.objects.link(new)
        if new.data.shape_keys:
            new.shape_key_clear()
            key = ob.data.shape_keys.key_blocks["G02 · 披片净空"]
            new.data.vertices.foreach_set("co", [v for pt in key.data for v in pt.co])
            new.data.update()
        copies.append(new)
    carrier.hide_set(False)
    bpy.context.view_layer.update()
    body_export.write_glb(out / "locks.glb", [carrier] + copies, True, sample=False)
    for ob in copies:
        bpy.data.objects.remove(ob, do_unlink=True)
    carrier.hide_set(True)


if __name__ == "__main__":
    mode, variant, *args = sys.argv[sys.argv.index("--") + 1 :]
    if mode == "build":
        build(start(), *map(Path, args), variant)
    else:
        r = form.FormRig(bpy.context.scene)
        r.guard()
        publish(r, Path(args[0]), Path(args[1]), variant, int(args[2]))
