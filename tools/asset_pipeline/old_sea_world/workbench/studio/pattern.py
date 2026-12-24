"""Millimetre panels with named edges, kinematic bindings and optional Blender cloth fitting."""

import json
import math
from pathlib import Path

import bpy
import numpy as np

from . import body_motion as motion
from . import native
from .body_shape import CLOTH, last_frame
from .history import digest
from .model import stable
from .surface import MM, unit

PIECES = {
    "cape": ("肩披", (0.29, 0.46, 0.49)),
    "sleeve": ("开口袖", (0.72, 0.39, 0.18)),
    "skirt": ("活动下摆", (0.21, 0.33, 0.43)),
}
PIN = "OS.Pin"
FORMAT = "old-sea-paper/1"


def fingerprint(value):
    return digest(stable(value).encode())


def subject(study):
    return fingerprint(
        [
            study["origin"],
            study["layers"],
            study["locks"],
            {k: v for k, v in study["controls"].items() if k not in CLOTH},
            study["pose"],
        ]
    )


def panel(name, across, down, width, length, position, pin, bones, sewing=None):
    """Rows descend with the grain. Both opposed seam lists have the same physical origin."""
    n = across + 1
    xy, xyz, pins, weights, faces = [], [], [], [], []
    for j in range(down + 1):
        for i in range(n):
            u, v = i / across, j / down
            xy.append([(u - 0.5) * width(v), v * length])
            xyz.append(position(u, v))
            pins.append(pin(u, v))
            weights.append(bones(u, v))
            a = j * n + i
            if i and j:
                faces.append([a - n - 1, a - 1, a, a - n])
    left = list(range(0, len(xy), n))
    right = [x + across for x in left]
    return {
        "piece": name,
        "unit": "mm",
        "grain": [0, 1],
        "rows": down + 1,
        "cols": n,
        "flat": np.round(xy, 4).tolist(),
        "rest": np.round(xyz, 4).tolist(),
        "faces": faces,
        "edges": {
            "top": list(range(n)),
            "left": left,
            "bottom": list(range(down * n, (down + 1) * n)),
            "right": right,
        },
        "seams": []
        if sewing is None
        else [[a, b] for i, (a, b) in enumerate(zip(left, right)) if sewing(i / down)],
        "pin": [round(float(x), 5) for x in pins],
        "groups": weights,
    }


def draft(model, xyz, study):
    """Fit the three *tool* samples to the current subject. Positions are X, anterior, Z."""
    c = study["controls"]
    ease, drop = c["ease"], c["hem"]
    joints = model.joint_map(xyz)

    def pivot(name):
        return joints[name][0] * MM

    upper, waist = pivot("Spine2"), pivot("Spine")
    shoulder = pivot("LeftArm")
    skin = xyz[: model.surface.n]

    def width_at(z):
        t = skin[(abs(skin[:, 2] - z) < 50) & (model.surface.group("torso") > 0.32)]
        return t if len(t) > 6 else skin[abs(skin[:, 2] - z) < 36]

    waistline = width_at(waist[2])
    top_z = shoulder[2] + 53
    bottom_z = waist[2] - drop * 0.74
    rear = min(width_at(z)[:, 1].min() for z in (upper[2], waist[2], waist[2] - 155))
    back_width = 2 * shoulder[0] + 0.8 * ease

    def cape(u, v):
        z = top_z + (bottom_z - top_z) * v
        y = rear - ease * 0.75 - 112 * v**1.6 + 11 * math.cos(4 * math.pi * u) * v
        y += max(0, 1 - v * 6) ** 2 * (shoulder[1] - y - 56)
        return [(u - 0.5) * back_width * (1 + 0.26 * v), y, z]

    def brooch(u, v):
        if v == 0:
            return max(0.05, 1 - abs(u - 0.8) * 7)
        if abs((top_z - waist[2]) / (top_z - bottom_z) - v) < 0.042:
            return c["belt"] * max(0, 1 - abs(u - 0.2) * 8)
        return 0

    def back_weights(u, v):
        t = float(np.clip((v - 0.28) * 2, 0, 1))
        return {"Spine2": 1 - t, "Spine": t}

    out = {
        "cape": panel(
            "cape",
            16,
            22,
            lambda v: back_width * (1 + 0.26 * v),
            top_z - bottom_z,
            cape,
            brooch,
            back_weights,
        )
    }

    # A split sleeve follows the right forearm but leaves the wrist accessible.
    a, b = pivot("RightForeArm"), pivot("RightHand")
    setback = 54
    length = max(52, float(np.linalg.norm(b - a)) - c["opening"] - setback)
    along = unit(b - a)
    side = unit(np.cross(along, [0, 0, 1]))
    down = unit(np.cross(along, side))
    radius = 49 + ease * 0.76

    def sleeve(u, v):
        ang = 2 * math.pi * (0.018 + 0.964 * u)
        fall = 0.5 + 0.5 * math.cos(ang)
        p = (
            a
            + along * (setback + v * length)
            + side * math.sin(ang) * radius
            + down * (math.cos(ang) * radius + fall * (64 + 82 * v))
        )
        return p

    out["sleeve"] = panel(
        "sleeve",
        20,
        10,
        lambda v: 2 * math.pi * radius + 100 + 120 * v,
        length,
        sleeve,
        lambda u, v: max(float(v == 0), max(0, 1 - abs(u - 0.5) * 6) * 0.9),
        lambda u, v: {"RightForeArm": 1.0},
        lambda v: v < c["sew"],
    )
    rx = float(np.max(abs(waistline[:, 0]))) + ease * 0.5
    ry = float(np.ptp(waistline[:, 1])) / 2 + ease * 0.7
    cy = (waistline[:, 1].min() + waistline[:, 1].max()) / 2

    def skirt(u, v):
        a = math.pi * 2 * (0.01 + u * 0.98)
        return [
            (rx + 135 * v**0.63) * math.sin(a),
            cy + (ry + 91 * v**0.62) * math.cos(a),
            waist[2] - v * drop,
        ]

    out["skirt"] = panel(
        "skirt",
        32,
        14,
        lambda v: math.pi * (rx + ry + 222 * v**0.63),
        drop,
        skirt,
        lambda u, v: float(v == 0),
        lambda u, v: {"Hips": 1.0},
        lambda v: v <= 0.64,
    )
    return {
        "format": FORMAT,
        "subject": subject(study),
        "cut": {k: c[k] for k in CLOTH},
        "pieces": out,
    }


def checked(sheet, study):
    if sheet.get("format") != FORMAT or sheet.get("subject") != subject(study):
        raise ValueError("纸样的源人体、动作或单位不符。换形后请重排裁片")
    if sheet["cut"] != {k: study["controls"][k] for k in CLOTH}:
        raise ValueError("纸样尺寸与当前松量、开口或固定点不符")
    if set(sheet["pieces"]) != set(PIECES):
        raise ValueError("纸样缺少部件")
    for key, p in sheet["pieces"].items():
        n, m = p["cols"], p["rows"]
        if (
            type(n) is not int
            or type(m) is not int
            or not (3 <= n <= 128 and 2 <= m <= 128)
            or key != p["piece"]
            or p["unit"] != "mm"
        ):
            raise ValueError("纸样点数、标识或量纲错误")
        count = n * m
        for field, shape in [("flat", (count, 2)), ("rest", (count, 3)), ("pin", (count,))]:
            a = np.asarray(p[field], float)
            if a.shape != shape or not np.isfinite(a).all() or np.max(abs(a)) > 5000:
                raise ValueError("裁片数据无效 · " + key + " " + field)
        cut = np.array(p["flat"]).reshape(m, n, 2)
        if (np.diff(cut[:, :, 0], axis=1) <= 0.1).any() or (
            np.diff(cut[:, :, 1], axis=0) <= 0.1
        ).any():
            raise ValueError("纸样有倒置或塌缩的经纬线 · " + key)
        if not (0 <= min(p["pin"]) and max(p["pin"]) <= 1) or p["grain"] != [0, 1]:
            raise ValueError("别针或布纹方向有误")
        expected = [[i - n - 1, i - 1, i, i - n] for i in range(n + 1, count) if i % n]
        edge = {
            "top": list(range(n)),
            "left": list(range(0, count, n)),
            "right": list(range(n - 1, count, n)),
            "bottom": list(range(count - n, count)),
        }
        if p["faces"] != expected or p["edges"] != edge:
            raise ValueError("裁片绕序或边的方向错误 · " + key)
        allowed = list(zip(edge["left"], edge["right"]))
        if [list(pair) for pair in allowed if list(pair) in p["seams"]] != p["seams"]:
            raise ValueError("缝边交叉、反向或错接 · " + key)
        if len(p["groups"]) != count or any(
            not set(g) <= {"Spine", "Spine2", "Hips", "RightForeArm"}
            or not g
            or not all(math.isfinite(x) for x in g.values())
            or min(g.values()) < 0
            or abs(sum(g.values()) - 1) > 1e-5
            for g in p["groups"]
        ):
            raise ValueError("裁片的骨架分区有误")
    return sheet


def inputs(sheet, frame, piece, steps, colliders, supporting):
    return fingerprint(
        [sheet, frame, piece, steps, colliders, supporting, "cloth/4", bpy.app.version[:2]]
    )


def supports(study, piece):
    """Freeze already fitted inner panels under the cape. Visibility is a viewing choice."""
    if piece != "cape":
        return {}
    layers = study["pattern"].get("drape", {})
    return {k: layers[k]["shape"] for k in ("sleeve", "skirt") if k in layers}


def resolve(model, xyz, study):
    cfg = study["pattern"]
    if set(cfg) - {"paper", "drape"}:
        raise ValueError("未知纸样参数")
    sheet = checked(cfg.get("paper") or draft(model, xyz, study), study)
    for key, layer in cfg.get("drape", {}).items():
        phase = layer.get("frame")
        previous = supports(study, key)
        if previous != layer.get("support", {}):
            raise ValueError("肩披用到的内层已改变。请先撤肩披，再更换内层并重新落布")
        if (
            key not in PIECES
            or type(phase) != int
            or not 1 <= phase <= last_frame(study["pose"])
            or layer.get("colliders") not in (["skin", *previous], ["skin", "rod", *previous])
            or type(layer.get("steps")) != int
            or not 4 <= layer["steps"] <= 120
            or layer.get("input")
            != inputs(sheet, phase, key, layer["steps"], layer["colliders"], previous)
        ):
            raise ValueError("落布缓存与源体、裁片或相位不符 · " + key + "。先撤去落布")
        arr = np.asarray(layer["rest_mm"], float)
        if (
            arr.shape != (len(sheet["pieces"][key]["rest"]), 3)
            or not np.isfinite(arr).all()
            or np.max(abs(arr)) > 5000
            or fingerprint(layer["rest_mm"]) != layer["shape"]
        ):
            raise ValueError("落布形体与原裁片不符")
    return sheet


def skin(model, paper):
    names = list(model.meta["bones"])
    w = np.zeros((len(paper["groups"]), len(names)))
    for i, g in enumerate(paper["groups"]):
        for name, value in g.items():
            w[i, names.index(name)] = value
    return w


def stitch(panel, layer, weights):
    """Identify two ends of each requested stitch only on the fitted copy.

    Face corners retain the two distinct flat UVs. Never merge by spatial
    proximity. Original cut points, seam springs and 3-D solve are recoverable.
    """
    xyz = np.asarray(layer["rest_mm"] if layer else panel["rest"], float)
    faces = np.asarray(panel["faces"], int)
    pins = np.array(panel["pin"], float)
    if not layer or not panel["seams"]:
        return xyz, faces.tolist(), pins, weights
    if panel["cols"] < 3:
        raise ValueError("闭缝需要至少三列原点")
    links = np.arange(len(xyz))
    a, b = np.array(panel["seams"], int).T
    links[b] = a
    keep, mapping = np.unique(links, return_inverse=True)
    xyz[a] = (xyz[a] + xyz[b]) / 2
    pins[a] = np.maximum(pins[a], pins[b])
    weights[a] = (weights[a] + weights[b]) / 2
    return xyz[keep], mapping[faces].tolist(), pins[keep], weights[keep]


def assemble(scene, rig, model, study, sheet):
    for key, (label, tint) in PIECES.items():
        p = sheet["pieces"][key]
        layer = study["pattern"].get("drape", {}).get(key)
        mm, faces, pins, weights = stitch(p, layer, skin(model, p))
        obj = scene.objects.get("Piece." + key)
        bind_new = True
        if not obj:
            mat = native.material("Paper." + label, tint)
            obj = native.mesh(scene, "Piece." + key, mm, faces, [mat])
        else:
            # Keep the object and mesh IDs alive for Blender's undo stack.
            from .rig import write

            old = json.loads(obj["os_paper"])
            bind_new = obj["os_draped"] != bool(layer) or any(
                old[field] != p[field] for field in ("seams", "faces", "groups")
            )
            if bind_new:
                obj.vertex_groups.clear()
                obj.modifiers.clear()
                data = obj.data
                data.clear_geometry()
                data.from_pydata((mm / MM).tolist(), [], faces)
                data.polygons.foreach_set("use_smooth", np.ones(len(p["faces"]), bool))
            else:
                write(obj.data.vertices, mm)
            obj.data.update()
        obj["os_part"] = key
        obj["os_paper"] = stable(p)
        obj["os_draped"] = bool(layer)
        uv = obj.data.uv_layers.get("Paper · 1m") or obj.data.uv_layers.new(name="Paper · 1m")
        xy = np.asarray(p["flat"]) * [0.001, -0.001]
        loops = np.asarray(p["faces"]).ravel()
        uv.data.foreach_set("uv", np.asarray(xy[loops], np.float32).ravel())
        if bind_new and p["seams"] and not layer:
            import bmesh

            bm = bmesh.new()
            bm.from_mesh(obj.data)
            bm.verts.ensure_lookup_table()
            for x, y in p["seams"]:
                bm.edges.new((bm.verts[x], bm.verts[y]))
            bm.to_mesh(obj.data)
            bm.free()
        if bind_new:
            motion.bind(obj, rig, weights, model.meta["bones"])
        group = obj.vertex_groups.get(PIN) or obj.vertex_groups.new(name=PIN)
        group.remove(list(range(len(pins))))
        for i, w in enumerate(pins):
            if w:
                group.add([i], w, "REPLACE")


def evaluated(obj):
    ev = obj.evaluated_get(bpy.context.evaluated_depsgraph_get())
    points = np.empty(len(ev.data.vertices) * 3, np.float32)
    ev.data.vertices.foreach_get("co", points)
    return points.reshape(-1, 3).astype(float)


def settle(rig, piece, steps=32):
    from .body_inspect import evaluate_all

    rig.guard()
    with evaluate_all(rig.scene):
        return solve(rig, piece, steps)


def cloth_fit(sc, base, p, colliders, steps, options=None):
    """Settle any paper on static copies of the chosen posed colliders, return metres."""
    cfg = options or {}
    temporary = []
    frame, subframe, end = sc.frame_current, sc.frame_subframe, sc.frame_end

    # Static mesh copies avoid advancing animation, transforming other cloth, or relying on disk caches.
    def copy_pose(obj, label):
        ev = obj.evaluated_get(bpy.context.evaluated_depsgraph_get())
        data = bpy.data.meshes.new_from_object(ev)
        obj2 = bpy.data.objects.new(label, data)
        sc.collection.objects.link(obj2)
        obj2.matrix_world = ev.matrix_world.copy()
        temporary.append(obj2)
        return obj2

    try:
        for item in colliders:
            collider = copy_pose(item, "Contact")
            collider.modifiers.new("表面", "COLLISION")
            collider.collision.thickness_outer = cfg.get("skin_mm", 3.0) * 0.001
        sample = copy_pose(base, "Drape")
        # new_from_object retains deform indices. Build only the desired pin group from scratch.
        sample.vertex_groups.clear()
        # Pin consistently at a shared seam origin. Two opposed fixed points cannot
        # converge even under an arbitrarily large closing force.
        for a, b in p["seams"]:
            if p["pin"][a] == p["pin"][b] == 1:
                v = sample.data.vertices
                centre = (v[a].co + v[b].co) * 0.5
                v[a].co = v[b].co = centre
        sample.data.update()
        pins = sample.vertex_groups.new(name=PIN)
        for i, value in enumerate(p["pin"]):
            pins.add([i], value, "REPLACE")
        # The 2-D pattern sets the spring rest lengths, independently of its initial
        # 3-D wrap. The zero-influence key exists only on the temporary fitting copy.
        sample.shape_key_add(name="Wrap", from_mix=False)
        flat = sample.shape_key_add(name="Paper", from_mix=False)
        planar = np.column_stack(
            (np.asarray(p["flat"]) * [0.001, -0.001], np.zeros(len(p["flat"])))
        )
        flat.data.foreach_set("co", np.ascontiguousarray(planar, np.float32).ravel())
        if "mounting" in p:
            # Only weighted pins follow the animated base. Free cloth has its original length.
            anchors=sample.shape_key_add(name="Mount",from_mix=False)
            xyz=evaluated(base)+p["mounting"]/MM
            anchors.data.foreach_set("co",np.ascontiguousarray(xyz,np.float32).ravel())
            anchors.value=0.
            anchors.keyframe_insert("value",frame=1)
            anchors.value=1.
            anchors.keyframe_insert("value",frame=max(3,steps//2))
        cloth = sample.modifiers.new("落布", "CLOTH")
        settings = cloth.settings
        settings.rest_shape_key = flat
        settings.quality = cfg.get("quality", 10)
        settings.vertex_group_mass = PIN
        settings.pin_stiffness = 1
        settings.use_sewing_springs = bool(p["seams"])
        settings.sewing_force_max = cfg.get("tension", 8)
        settings.mass = cfg.get("mass", 0.12)
        settings.bending_stiffness = cfg.get("bend", 0.9)
        settings.air_damping = cfg.get("air", 3)
        for name in ("tension_stiffness","compression_stiffness","shear_stiffness","bending_damping"):
            if name in cfg:
                setattr(settings, name, cfg[name])
        if "friction" in cfg:
            cloth.collision_settings.self_friction = cfg["friction"]
            for obj in temporary[:-1]:
                obj.collision.cloth_friction = cfg["friction"]
        cloth.collision_settings.use_collision = True
        cloth.collision_settings.collision_quality = 3
        cloth.collision_settings.distance_min = cfg.get("gap_mm", 4.0) * 0.001
        cloth.collision_settings.use_self_collision = True
        cloth.collision_settings.self_distance_min = cfg.get("self_mm", 4.0) * 0.001
        sc.frame_end = max(end, steps)
        cloth.point_cache.frame_start = 1
        cloth.point_cache.frame_end = steps
        for i in range(1, steps + 1):
            sc.frame_set(i)
            fitted = evaluated(sample)
    finally:
        for obj in temporary:
            data = obj.data
            bpy.data.objects.remove(obj, do_unlink=True)
            if data.users == 0:
                bpy.data.meshes.remove(data)
        sc.frame_end = end
        sc.frame_set(frame, subframe=subframe)
    return fitted


def solve(rig, piece, steps):
    """Freeze the chosen pose, drape on the real posed skin and rod, invert LBS into a copy."""
    if piece not in PIECES or not 4 <= steps <= 120:
        raise ValueError("选择裁片与 4–120 帧的落布过程")
    sc, arm, study = rig.scene, rig.arm, rig.state()
    sheet = resolve(rig.model, rig.model.coordinates(study), study)
    if piece in study["pattern"].get("drape", {}):
        raise ValueError("本片已有落布层，请先撤层再重算")
    base = sc.objects["Piece." + piece]
    before = evaluated(base)
    p = sheet["pieces"][piece]
    frame = sc.frame_current
    colliders = [rig.face]
    if "rod" in study["show"]:
        colliders.append(sc.objects["Probe.Rod"])
    supporting = supports(study, piece)
    colliders.extend(sc.objects["Piece." + key] for key in supporting)
    fitted = cloth_fit(sc, base, p, colliders, steps)
    weight = skin(rig.model, p)
    transforms = np.array(
        [
            arm.pose.bones[n].matrix @ arm.data.bones[n].matrix_local.inverted()
            for n in rig.model.meta["bones"]
        ]
    )
    mat = np.einsum("ij,jkl->ikl", weight, transforms)
    diff = np.linalg.norm(fitted - before, axis=1)
    if not np.isfinite(diff).all() or diff.max() > 0.9 or diff.max() < 1e-5:
        raise ValueError("落布发散或未移动，保留原片")
    local = np.einsum(
        "ijk,ik->ij", np.linalg.inv(mat), np.column_stack((fitted, np.ones(len(mat))))
    )
    cfg = study["pattern"]
    rest = np.round(local[:, :3] * MM, 4).tolist()
    fitted_to = [o["os_part"] for o in colliders]
    cfg.setdefault("drape", {})[piece] = {
        "input": inputs(sheet, frame, piece, steps, fitted_to, supporting),
        "support": supporting,
        "stitches": len(p["seams"]),
        "seam_before_join_mm": [
            round(float(np.linalg.norm(fitted[a] - fitted[b]) * 1000), 4) for a, b in p["seams"]
        ],
        "steps": steps,
        "frame": frame,
        "colliders": fitted_to,
        "shape": fingerprint(rest),
        "movement_mm": round(float(diff.max() * 1000), 3),
        "rest_mm": rest,
    }
    return study


def write(rig, folder):
    """Editable sheet and a scale drawing of grain, pin strength and matching seam ends."""
    from .rig import dump

    rig.guard()
    study = rig.state()
    paper = resolve(rig.model, rig.model.coordinates(study), study)
    folder = Path(folder)
    if (folder / "paper.svg").exists() or (folder / "paper.json").exists():
        raise FileExistsError("已有纸样，请另选新目录")
    outline = []
    offset = 46
    extent = 0
    for key, (title, _) in PIECES.items():
        p = paper["pieces"][key]
        xy = np.asarray(p["flat"])
        pts = xy - xy.min(0)
        width, height = pts.max(0)
        n, m = p["cols"], p["rows"]
        extent = max(extent, height)
        offset += 32

        def path(ids, grid_points=pts):
            return " ".join(f"{x:g},{y:g}" for x, y in grid_points[list(ids)])

        outline.append(
            f'<g transform="translate({offset:g},177)"><text y="-58" font-size="30">{title}</text>'
            f'<text y="-20" font-size="20" fill="#536969">{width:.1f} × {height:.1f}   /   {len(p["seams"])} 对缝点</text>'
        )
        grid = np.arange(m * n).reshape(m, n)
        for line in [*grid, *grid.T]:
            outline.append(
                f'<polyline points="{path(line)}" fill="none" stroke="#bfd1cb" stroke-width="1.25"/>'
            )
        for ids in p["edges"].values():
            outline.append(
                f'<polyline points="{path(ids)}" fill="none" stroke="#213e43" stroke-width="2.5"/>'
            )
        for i, w in enumerate(p["pin"]):
            if w > 0:
                x, y = pts[i]
                outline.append(
                    f'<circle cx="{x:g}" cy="{y:g}" r="{3 + 4 * w:g}" fill="#bd672e" opacity="{0.38 + 0.62 * w:g}"><title>#{i} · {w:.3f}</title></circle>'
                )
        for pair, (a, b) in enumerate(p["seams"]):
            for j, k in enumerate((a, b)):
                x, y = pts[k]
                dx = -1 if j == 0 else 1
                outline.append(
                    f'<path d="M{x:g} {y:g}h{dx * 12}" stroke="#067c82" stroke-width="3"/>'
                )
                if not pair or pair == len(p["seams"]) - 1:
                    outline.append(
                        f'<text x="{x + dx * 20:g}" y="{y + 5:g}" text-anchor="middle" font-size="14">{pair + 1}</text>'
                    )
        h = max(32, height * 0.33)
        outline.append(
            f'<path d="M{width / 2:g},{height * 0.31:g}v{h:g}l-8,-13m8,13l8,-13" fill="none" stroke="#335853" stroke-width="3"/></g>'
        )
        offset += max(width, 285) + 64
    w, h = math.ceil(offset + 14), math.ceil(extent + 280)
    svg = (
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w} {h}" width="{w}mm" height="{h}mm">'
        "<style>@media screen {svg {width:100%;height:auto}}</style>"
        '<rect width="100%" height="100%" fill="#f6f4ed"/><g fill="#173539" font-family="PingFang SC, sans-serif">'
        '<text x="76" y="57" font-size="34">旧海之下　/　全身工具试件</text>'
        '<text x="720" y="55" font-size="23">橙点固定　　青线配对　　箭头顺布纹　　毫米　　不含缝份</text>'
        + "".join(outline)
        + f'<g transform="translate(78,{h - 50})"><path d="M0,-9v18 M0,0h100 M100,-9v18" stroke="#193a40" stroke-width="3"/>'
        f'<text x="128" y="7" font-size="22">100 mm　　{paper["subject"][:12]}</text></g></g></svg>'
    )
    dump(folder / "paper.json", paper)
    with (folder / "paper.svg").open("x", encoding="utf8") as out:
        out.write(svg)
