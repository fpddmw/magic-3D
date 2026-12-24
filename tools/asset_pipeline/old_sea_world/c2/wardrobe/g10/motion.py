"""Assemble the seven cut surfaces, fitted support and shoes. Publish from a fresh copy."""

from pathlib import Path
import json, sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
from atelier import pair, fittings, comb
from draft import files, start, tailoring, read, pieces, mr, MM, bpy, np, fitting
from finish import dress, fade, borders
from fit_motion import form, bind_piece, apply_layers, cap_clearance, motion_exchange, motion_fit


def build(r, base, src, sculpt, out):
    out.mkdir(parents=True, exist_ok=False)
    fittings(r, True)
    comb(r)
    dress(r, True)
    for i, (name, rec, d, layers) in enumerate(pair(r, base)):
        variant = ("B", "A")[i]
        design = files.load_recipe(base / ("p3" + variant) / "cut.json")
        cfg = design["variants"][variant]
        p = design["panels"][i]
        ob = fitting.make(r, name, rec, d)
        bind_piece(r, ob, i, p, cfg, d, rec)
        ops = json.loads((base / ("d5" + variant) / f"{i}.json").read_text())
        apply_layers(r, ob, d, rec, layers, ops)
        if i:
            op = dict(ops[4]["op"], name="提肘释放", height=5.0, weight=0.0, tool="fold")
            d["fold_" + str(len(rec["folds"]))] = (
                tailoring.crease(ob, rec, d, op) * (1 - d["pins"])[:, None]
            )
            rec["folds"].append(dict(op=op, weight=0.0))
            cap_clearance(ob, rec, d, layers)
        tailoring.publish(r, r.state(), name, ob, rec, d)
        print("JOIN", name, flush=True)
    for k, name in pieces.items():
        rec, d = read(src / k)
        bones = {
            "wing": ["LeftShoulder", "LeftArm", "LeftForeArm"],
            "shawl": ["LeftShoulder", "RightShoulder", "Spine", "Spine1", "Spine2"],
        }.get(k, ["Hips"])
        rec["spec"]["studio"]["binding"] = dict(bones=bones)
        layers = dict(np.load(sculpt / (k + ".npz")))
        ob = fitting.make(r, name, rec, d)
        if k == "wing":
            z = layers["S3"][:, 2]
            sh = fade(z, 1268, 1385)
            elbow = fade(z, 1256, 1044) * 0.74
            w = np.column_stack([sh, (1 - sh) * (1 - elbow), (1 - sh) * elbow])
            for grp in list(ob.vertex_groups):
                if grp.name != "OS.Pin":
                    ob.vertex_groups.remove(grp)
            ob.modifiers.clear()
            fitting.bind(ob, r, bones, w)
            d["weights"] = w
            rec["bind_error_mm"] = fitting.inverse(ob, d["xyz"])
            d["rest"] = mr.points(ob.data) * MM
        if k in ("blue", "fold", "lap"):
            borders(r, k, layers["S4"], d["tri"], True)
        last = d["rest"]
        for j, stage in enumerate(("S2", "S3", "S4")):
            fitting.inverse(ob, layers[stage])
            now = mr.points(ob.data) * MM
            d["fold_" + str(j)] = (now - last).astype("<f4")
            last = now
            rec["folds"].append(
                dict(
                    op=dict(name=stage + " · " + ["压叠", "主褶", "雕刻转移"][j], tool="tailor"),
                    weight=1.0,
                )
            )
        tailoring.publish(r, r.state(), name, ob, rec, d)
        print("BOUND", name, len(ob.data.vertices), flush=True)
    r.guard()
    r.update({**r.state(), "name": "G10 · 全身试衣 · 05"})
    files.save_copy(r, out / "edit.blend")
    (out / "papers").mkdir()
    tailoring.write(r, out / "papers")


def dressed_frame(rig):
    p = rig.arm.pose.bones["Hips"]
    xf = np.array(
        rig.arm.matrix_world
        @ p.matrix
        @ p.bone.matrix_local.inverted()
        @ rig.arm.matrix_world.inverted()
    )
    axes = np.array([[1, 0, 0, 0], [0, 0, 1, 0], [0, -1, 0, 0], [0, 0, 0, 1.0]])
    return (axes @ xf @ axes.T)[:3, :].tolist()


def contact_shell(r):
    # Sample outer radii at the same 12 sectors and nine levels as the inspection skin.
    # Retain the folds. There is no animation data in this envelope.
    pts = []
    for k in ("blue", "fold", "lap"):
        ob = tailoring.fabric(r, pieces[k])
        m = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).data
        pts.append(mr.points(m) * MM)
    x, y, z = np.concatenate(pts).T
    radius = np.hypot(x, y)
    angles = np.arctan2(x, y)
    samples = []
    for h in np.linspace(1080, 140, 9):
        for a in np.arange(12) * np.pi / 6:
            score = radius - ((z - h) / 12.0) ** 2 - (np.sin((angles - a) * 0.5) * 52) ** 2
            samples.append(round(float(score.max()), 2))
    return samples


def publish(r, out, bank, volume):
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
        piping_mm=1.86,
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
    items["fabric.背斜披"] = dict(base)
    wing = mr.points(tailoring.fabric(r, "左开袖").data)[:, [0, 2, 1]] * [1000, 1000, -1000]
    levels = tailoring.data_for(r, r.state()["pattern"]["左开袖"])["xyz"][:, 2]
    a = wing[(levels > 1030) & (levels < 1120)].mean(0)
    b = wing[levels < 851].mean(0)
    items["fabric.左开袖"] = dict(
        base, motion=dict(motion, anchor="LeftArm", start=a.tolist(), end=b.tolist(), frequency=15)
    )
    for f, t, rad in [
        ("LeftUpLeg", "LeftLeg", 99),
        ("LeftForeArm", "LeftHand", 42),
        ("LeftHand", "LeftHandMiddle1", 39),
    ]:
        barriers.append(dict(items=["fabric.左开袖"], **{"from": f, "to": t}, radius_mm=rad))
    lower = []
    for i, k in enumerate(["blue", "fold", "lap"]):
        name = "fabric." + pieces[k]
        lower.append(name)
        items[name] = dict(
            base,
            ratio=0.67,
            piping_mm=1.92 if i else 1.28,
            motion=dict(
                anchor="Hips",
                start=[0, 1080, 0],
                end=[0, 140, 0],
                envelope_mm=[205, 0, 173],
                sections=8,
                frequency=16,
                drag=0.22,
                gravity=0.22,
            ),
        )
    for s in ["Right", "Left"]:
        for a, b, rad in [("UpLeg", "Leg", 84), ("Leg", "Foot", 64), ("Foot", "ToeBase", 47)]:
            barriers.append(dict(items=lower, **{"from": s + a, "to": s + b}, radius_mm=rad))
    fit = dressed_frame(r)
    profile = contact_shell(r)
    r.edit(dict(tool="motion_grip", mm=-78.8833))
    motion_exchange.read_library(r, bank / "layers.motion.json", 1)
    parts = [
        k
        for k in motion_fit.visible(r)
        if not k.startswith(("hair.", "attached."))
        or k.startswith(("attached.G02_", "attached.G10_"))
    ]
    title = "G10 · 斜披与反襟"
    motion_exchange.package(
        r,
        out,
        parts=parts,
        title=title,
        volume=volume,
        extra={"fit_shell": profile, "fit_pose": fit, "hair": "locks.glb", "title": title},
        clothes=dict(items=items, obstacles=barriers),
    )
    # Inlaid triangles are attachments, already cut to size. They have no extra
    # facing or simplification pass and inherit the corresponding shell's driver.
    file = out / "motion.json"
    manifest = json.loads(file.read_text())
    cfg = manifest["extra"]["wardrobe"]
    for k in ["blue", "fold", "lap"]:
        name = "attached.G10_双织线_" + k
        cfg["items"][name] = dict(motion=cfg["items"]["fabric." + pieces[k]]["motion"])
        for obstacle in cfg["obstacles"]:
            if "fabric." + pieces[k] in obstacle["items"]:
                obstacle["items"].append(name)
    file.write_text(json.dumps(manifest, ensure_ascii=False, indent=1, allow_nan=False) + "\n")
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
    mode, *args = sys.argv[sys.argv.index("--") + 1 :]
    if mode == "build":
        build(start(), *map(Path, args))
    else:
        r = form.FormRig(bpy.context.scene)
        r.guard()
        publish(r, Path(args[0]), Path(args[1]), int(args[2]))
