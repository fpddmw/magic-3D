"""Body fields inside the existing Blender sidebar. Expensive rebuilds are explicit and undoable."""

import json
from pathlib import Path

import bpy
from bpy import props as P
from mathutils import Vector

from . import body_inspect as inspect
from . import body_shape as shape
from . import files, pattern, views
from .model import stable
from .rig import TARGET, TEMP, dump

ZONES = {"BODY": "比例", "PROP": "持物", "CLOTH": "裁片", "EDIT": "手雕"}
BANDS = {
    "体量与躯干": "shoulder torso chest depth waist hips neck",
    "腿与足": "thigh shin girth calf ankle foot",
    "臂与手": "arm forearm elbow wrist palm digit",
    "握点与直杆": "diameter length grip offset",
    "臂与腕": "lift bend wrist_yaw curl",
    "逐指补偿": "curl_Thumb curl_Index curl_Middle curl_Ring curl_Pinky",
}
VERSIONS = ("save", "fill", "decision", "restore", "from_file", "history", "scan")


def properties(cls, rig, regions):
    a = cls.__annotations__

    def choice(title, items, default):
        return P.EnumProperty(
            name=title, items=[(k, v, "") for k, v in items.items()], default=default
        )

    regions[:] = [(k, v, "") for k, v in {"all": "整身", **shape.REGIONS}.items()]
    table = {k: v[0] for k, v in views.BODY.items()}
    a.update(
        zone=choice("编辑", ZONES, "BODY"),
        clip=choice("姿势与轨道", shape.describe(), "grasp"),
        sample=choice("只读参照", shape.REFS, "none"),
        piece=choice("裁片", {k: v[0] for k, v in pattern.PIECES.items()}, "cape"),
        ticks=P.IntProperty(name="落布帧数", min=4, max=120, default=32),
        paper_path=P.StringProperty(name="外部纸样", subtype="FILE_PATH"),
        tag=P.StringProperty(name="标点名", default="测点"),
        mark_index=P.IntProperty(name="层号", min=1, default=1),
        amount_layer=P.FloatProperty(name="层权重", min=-2, max=2, default=1),
        aux_view=choice("旁视口", table, "palm"),
        weakness=choice("最弱", {"none": "未指定", **table}, "none"),
        extra=P.EnumProperty(
            name="另需",
            options={"ENUM_FLAG"},
            items=[(k, v, "") for k, v in table.items() if k not in ("front", "side", "back")],
            default={"palm", "sole"},
        ),
        cut_mm=P.FloatProperty(name="位置 mm", min=-2200, max=2700, default=1040),
        cut_axis=choice("剖面", {"X": "X", "Y": "Y", "Z": "Z"}, "Z"),
        markers=P.BoolProperty(name="接触标记", default=True),
    )
    for k, v in table.items():
        a["seen_" + k] = P.StringProperty(name=v)
    for k, v in rig.model.spec.items():
        a["adj_" + k] = P.FloatProperty(
            name=v["label"],
            min=v["limits"][0],
            max=v["limits"][1],
            default=v["default"],
            precision=3,
            description=v.get("source", v["label"]),
        )


def sync(rig):
    sc = rig.scene
    ui = sc.os_edit
    d = rig.state()
    for k, v in d["controls"].items():
        setattr(ui, "adj_" + k, v)
    ui.clip = d["pose"]
    ui.sample = d["reference"]
    data = {k: d[k] for k in ("name", "locks", "controls", "reference", "pose", "show", "marks")}
    data["layers"] = [[v["name"], v["weight"]] for v in d["layers"]]
    data["drape"] = {k: [v["frame"], v["steps"]] for k, v in d["pattern"].get("drape", {}).items()}
    data["paper"] = bool(d["pattern"].get("paper"))
    data["mm"] = inspect.dimensions(rig)["mm"]
    ref = d["reference"]
    if ref != "none":
        data["bounds"] = inspect.dimensions(rig)["reference"]["bounds_mm"]
    rig.controller["summary"] = stable(data)


def pending(ui, info):
    diff = {
        k: getattr(ui, "adj_" + k)
        for k, v in info["controls"].items()
        if abs(getattr(ui, "adj_" + k) - v) > 0.00012
    }
    return diff, ui.clip != info["pose"] or ui.sample != info["reference"]


def clear_result(sc):
    if "os_readout" in sc:
        del sc["os_readout"]


def check(rig, all_frames):
    report = inspect.scan(rig, all_frames)
    rows = report["frames"]
    by_frame = {
        str(r["frame"]): {k: r[k] for k in ("low", "crossings", "occlusion", "fingers", "feet")}
        for r in rows
    }
    rig.scene["os_readout"] = stable(
        {
            "view": report["view"],
            "rows": by_frame,
            "warnings": [
                r["frame"] for r in rows if r["crossings"] or min(r["low"].values()) < -0.2
            ],
        }
    )


def edit(op, context, rig, cmd, arg):
    from . import inspection, panel

    sc, ui = rig.scene, rig.scene.os_edit
    if cmd == "resume":
        panel.focus(context, sc.objects[TEMP])
        bpy.ops.object.mode_set(mode="SCULPT")
        return
    if cmd in ("finish", "cancel"):
        rig.finish(cmd == "cancel", mask=panel.mask(ui) if cmd == "finish" else "all")
        clear_result(sc)
        sync(rig)
        return
    if sc.objects.get(TEMP) or context.mode != "OBJECT":
        raise ValueError("先完成手雕并返回物体模式")
    info = json.loads(rig.controller["summary"])
    diff, changed = pending(ui, info)
    clip, sample = ui.clip, ui.sample
    if cmd == "discard":
        sync(rig)
        return
    if (changed or diff) and cmd not in ("apply", "recut", "release"):
        raise ValueError("控制值待应用。请先应用或撤回输入")
    if cmd in VERSIONS:
        panel.version_action(op, context, rig, cmd, arg)
        if cmd in ("from_file", "restore"):
            clear_result(sc)
        sync(rig)
        return
    if cmd in ("check", "timeline"):
        check(rig, cmd == "timeline")
        return
    if cmd == "jump":
        sc.frame_set(int(arg))
        return
    rig.guard()
    state = rig.state()
    state["name"] = ui.title.strip() or state["name"]
    if cmd in ("package", "draft", "inspect", "pair", "turntable", "layer"):
        export = Path(sc["os_project"]) / "exports"
        if cmd in ("inspect", "pair", "turntable"):
            version = sc.get("os_revision")
            archive = Path(sc["os_project"]) / "versions" / version if version else None
            dest, key = inspection.destination(rig, archive, Path(sc["os_project"]) / "inspections")
            compare = json.loads(rig.controller["comparison"]) if cmd == "pair" else None
            steps = [i * 15 for i in range(24)] if cmd == "turntable" else []
            out = files.fresh(dest)
            inspection.write(
                rig,
                out,
                compare,
                ["front" if steps else sc["os_view"]],
                angles=steps,
                sections=[f"{ui.cut_axis}={ui.cut_mm}"] if ui.section_on else [],
                source_key=key,
            )
            path = out / "desk.html"
        elif cmd == "package":
            from .body_export import package

            out = files.fresh(files.unique(export))
            package(rig, out)
            path = out
        elif cmd == "draft":
            out = files.fresh(files.unique(export))
            pattern.write(rig, out)
            ui.paper_path = str(out / "paper.json")
            path = out / "paper.svg"
        else:
            out = files.fresh(files.unique(export))
            path = out / "layer.json"
            dump(path, {"origin": rig.model.stamp, "layer": state["layers"][ui.mark_index - 1]})
        if not bpy.app.background and cmd != "layer":
            bpy.ops.wm.url_open(url=path.as_uri())
        op.report({"INFO"}, str(path))
        return
    if cmd == "anchor":
        rig.controller["comparison"] = stable(state)
        op.report({"INFO"}, "已记住 A，包括动作帧和分层")
        return
    if cmd == "swap":
        original = json.loads(rig.controller["comparison"])
        rig.update(original)
        rig.controller["comparison"] = stable(state)
        ui.title = original["name"]
        clear_result(sc)
        sync(rig)
        return
    if cmd == "apply":
        state["controls"].update(diff)
        if state["pose"] != ui.clip:
            state["pose"], state["frame"] = ui.clip, 1
        state["reference"] = ui.sample
    elif cmd == "visible":
        state["show"] = sorted(set(state["show"]) ^ {arg})
    elif cmd == "protect":
        key = arg or ui.region
        if key == "all":
            raise ValueError("请选择一个局部区域")
        state["locks"] = sorted(set(state["locks"]) ^ {key})
    elif cmd == "centre":
        from .body import centres

        sc["os_centres"] = centres(rig)
        panel.select_view(context, sc["os_view"])
        return
    elif cmd == "ground":
        state = inspect.floor_grip(rig)
    elif cmd == "mark":
        if ui.point < 0 or not ui.tag.strip():
            raise ValueError("先拾取一个原点号并命名")
        state["marks"][ui.tag.strip()] = ui.point
    elif cmd == "delmark":
        state["marks"].pop(arg)
    elif cmd == "recut":
        state["pattern"] = {}
    elif cmd == "release":
        state["pattern"].get("drape", {}).pop(ui.piece, None)
    elif cmd == "fit":
        if ui.piece not in state["show"]:
            raise ValueError("先显示要落布的裁片")
        if ui.piece != "cape" and "cape" in state["pattern"].get("drape", {}):
            raise ValueError("请先撤肩披。内层落好后再覆肩披")
        state = pattern.settle(rig, ui.piece, ui.ticks)
    elif cmd == "import_paper":
        if state["pattern"].get("drape"):
            raise ValueError("先撤落布层，再读纸样")
        state["pattern"] = {"paper": files.load_recipe(Path(bpy.path.abspath(ui.paper_path)))}
    elif cmd == "brush":
        state = rig.model.brush(state, panel.action_layer(ui, ui.tool))
    elif cmd == "sculpt":
        obj = rig.sculpt(arg == "crop")
        obj.data.use_mirror_x = ui.mirror
        try:
            bpy.ops.object.mode_set(mode="SCULPT")
        except RuntimeError:
            rig.finish(True)
            raise
        return
    elif cmd == "remove":
        state["layers"].pop(ui.mark_index - 1)
    elif cmd == "weight":
        state["layers"][ui.mark_index - 1]["weight"] = ui.amount_layer
    else:
        raise ValueError("该操作不适用于整身工程")
    rig.update(state)
    clear_result(sc)
    sync(rig)
    if cmd in ("release", "recut"):
        for k, v in diff.items():
            setattr(ui, "adj_" + k, v)
        ui.clip, ui.sample = clip, sample


def drawer(layout, ui, sc, info):
    from .panel import button, section, selection

    def band(name, closed=False):
        group = section(layout, "body_" + name, name, closed)
        if group:
            for k in BANDS[name].split():
                group.prop(ui, "adj_" + k, slider=True)

    if ui.zone == "BODY":
        row = layout.row(align=True)
        locked = "head" in info["locks"]
        button(
            row,
            "保护当前头形" if locked else "当前头形可改",
            "protect",
            "head",
            locked,
            "LOCKED" if locked else "UNLOCKED",
        )
        row.prop(ui, "sample", text="")
        if "bounds" in info:
            layout.label(text="参照 · " + " × ".join(f"{v:.1f}" for v in info["bounds"]) + " mm")
            row = layout.row(align=True)
            button(row, "并排", "view", "pair")
            button(row, "参照局部", "view", "detail")
        band("体量与躯干")
        band("腿与足", True)
        band("臂与手", True)
    elif ui.zone == "PROP":
        if info["pose"] not in ("grasp", "probe"):
            layout.label(text="握姿须选右臂或抬臂试件", icon="INFO")
        band("臂与腕")
        band("握点与直杆")
        button(layout, "按当前帧校准点地", "ground", icon="SNAP_FACE")
        band("逐指补偿", True)
    elif ui.zone == "CLOTH":
        layout.prop(ui, "piece", text="")
        key = ui.piece
        box = layout.box()
        for k in (
            "ease",
            *{"skirt": ("hem",), "sleeve": ("opening", "sew"), "cape": ("belt",)}[key],
        ):
            box.prop(ui, "adj_" + k, slider=True)
        if key in info["drape"]:
            f, n = info["drape"][key]
            layout.label(text=f"取自第 {f} 帧 · 落布 {n} 帧")
            button(layout, "撤去本片落布", "release")
        else:
            layout.prop(ui, "ticks")
            button(layout, "在当前帧落布", "fit", icon="MOD_CLOTH")
        layout.label(text="先落内层，再覆肩披。改内层前先撤肩披")
        if info["paper"] or info["drape"]:
            button(layout, "释放纸样与全部落布", "recut")
        button(layout, "展开纸样 · SVG 与 JSON", "draft")
        box = section(layout, "custom_cut", "从外部纸样恢复")
        if box:
            box.prop(ui, "paper_path", text="")
            button(box, "读入裁片与别针", "import_paper")
    else:
        box = selection(layout, ui, info["locks"])
        box.prop(ui, "mirror")
        row = layout.row(align=True)
        button(row, "整身副本", "sculpt")
        button(row, "头颈副本", "sculpt", "crop")
        box = section(layout, "tip", "沿原点号编辑", False)
        if box:
            box.prop(ui, "tool", text="")
            fields = {
                "move": ["shift"],
                "inflate": ["amount"],
                "relax": ["strength", "steps"],
                "plane": ["pivot", "axis", "strength"],
                "rotate": ["pivot", "axis", "degrees"],
                "scale": ["pivot", "factor"],
            }
            for k in fields[ui.tool]:
                box.prop(ui, k)
            button(box, "添加局部图层", "brush", icon="ADD")
        box = section(layout, "marks", "自定标点")
        if box:
            row = box.row(align=True)
            row.prop(ui, "tag", text="")
            button(row, "记住点号", "mark")
            for k, i in info["marks"].items():
                row = box.row()
                row.label(text=f"{k} · {i}")
                button(row, "", "delmark", k, icon="X")
        if info["layers"]:
            box = layout.box()
            for i, (name, amount) in enumerate(info["layers"]):
                box.label(text=f"{i + 1}  {name}   {amount:.2f}")
            row = box.row(align=True)
            row.prop(ui, "mark_index")
            row.prop(ui, "amount_layer")
            row = box.row(align=True)
            button(row, "改权重", "weight")
            button(row, "导出", "layer")
            button(row, "移去", "remove")


def contacts(layout, ui, sc):
    from .panel import button

    row = layout.row(align=True)
    button(row, "检查这一帧", "check")
    button(row, "扫描全段", "timeline")
    if not sc.get("os_readout"):
        return
    result = json.loads(sc["os_readout"])
    warnings = result["warnings"]
    if warnings:
        row = layout.row(align=True)
        f = sc.frame_current
        button(row, "上一处", "jump", next((i for i in reversed(warnings) if i < f), warnings[-1]))
        button(row, "下一处", "jump", next((i for i in warnings if i > f), warnings[0]))
        row.label(text=f"{len(warnings)} 帧")
    if len(result["rows"]) > 1:
        height, frame, side = min(
            (foot["low"][2], int(key), side)
            for key, row in result["rows"].items()
            for side, foot in row["feet"].items()
        )
        label = "左" if side == "Left" else "右"
        button(layout, f"足底最低帧 · {frame} · {label} {height:.1f} mm", "jump", frame)
    record = result["rows"].get(str(sc.frame_current))
    if not record:
        layout.label(text="当前帧未查")
        return
    box = layout.box()
    low = record["low"]
    feet = record["feet"]
    box.label(text="地面距离 · 毫米")
    box.label(
        text=f"左 {feet['Left']['low'][2]:.1f}   右 {feet['Right']['low'][2]:.1f}   杆 {low['rod']:.1f}"
    )
    if not record["crossings"]:
        box.label(text="层间、裁片与右手未见交面", icon="CHECKMARK")
    for hit in record["crossings"]:
        text = " × ".join(inspect.LABELS[n] for n in hit["parts"])
        box.label(text=text + ("  ·  含隐藏层" if not hit["visible"] else ""), icon="ERROR")
    if result["view"] == sc["os_view"]:
        for key, names in record["occlusion"].items():
            box.label(text=key + "前方有" + "、".join(inspect.LABELS[n] for n in names))
    else:
        box.label(text="换了相机，遮挡需重查")
    row = box.row(align=True)
    row.prop(ui, "markers")
    row.prop(ui, "guide_on", text="骨点")
    hand = box.column(align=True)
    gaps = [record["fingers"][k]["gap"] for k in ("Thumb", "Index", "Middle", "Ring", "Pinky")]
    hand.label(text="拇至小指 · 距杆 mm")
    hand.label(text="   ".join(f"{v:.1f}" for v in gaps))


def draw(layout, context):
    from .panel import button, section, version_panel

    sc = context.scene
    ui = sc.os_edit
    ctrl = sc.objects[TARGET]
    info = json.loads(ctrl["summary"])
    if sc.objects.get(TEMP):
        layout.label(text="静止副本 · 保留点序", icon="SCULPTMODE_HLT")
        button(layout, "继续手雕", "resume")
        row = layout.row(align=True)
        button(row, "收成一层", "finish")
        button(row, "取消副本", "cancel")
        return
    layout.row(align=True).prop(ui, "tab", expand=True)
    for names in (
        ("front", "three", "other", "side", "left", "back"),
        ("rear", "neck", "palm", "inner", "sole", "plan"),
    ):
        row = layout.row(align=True)
        for k in names:
            button(row, {"plan": "俯足"}.get(k, views.BODY[k][0]), "view", k, sc["os_view"] == k)
    mm = info["mm"]
    row = layout.row(align=True)
    row.label(
        text=f"高 {mm['height']:.0f}   肩 {mm['shoulders']:.0f}   腿 {mm['thigh'] + mm['shin']:.0f}  mm"
    )
    row = layout.row(align=True)
    if ui.tab == "VERSIONS":
        button(row, "另存新版本" if sc["os_revision"] else "保存起点", "save", icon="ADD")
        button(row, "导出 GLB", "package")
        version_panel(layout, sc)
        return
    row.prop(ui, "clip", text="")
    row.prop(sc, "frame_current", text="帧")
    row = layout.row(align=True)
    for name, label in shape.PARTS.items():
        button(row, label, "visible", name, name in info["show"])
    if ui.tab == "FORM":
        layout.row(align=True).prop(ui, "zone", expand=True)
        changes, other = pending(ui, info)
        row = layout.row(align=True)
        row.alert = bool(changes or other)
        button(row, "应用更改" if changes or other else "已同步", "apply", icon="CHECKMARK")
        button(row, "撤回输入", "discard", icon="LOOP_BACK")
        drawer(layout, ui, sc, info)
        box = section(layout, "test_clip", "动作幅度", info["pose"] in ("grasp", "rest"))
        if box:
            if info["pose"] == "probe":
                box.prop(ui, "adj_step", slider=True)
                box.prop(ui, "adj_tilt", slider=True)
            elif info["pose"] not in shape.POSES:
                for k in ("stride", "flex", "datum"):
                    box.prop(ui, "adj_" + k, slider=True)
            else:
                box.label(text="请先选抬臂或 UAL 片段")
    else:
        row = layout.row(align=True)
        for k, v in (("clay", "白模"), ("full", "分色")):
            button(row, v, "style", k, k == sc["os_style"])
        for k, v in (("ORTHO", "正交"), ("PERSP", "透视")):
            button(row, v, "projection", k, k == sc.camera.data.type)
        row = layout.row(align=True)
        for k, v in views.LIGHTS.items():
            button(row, "固定" if k == "reference" else v, "lamp", k, sc["os_light"] == k)
        contacts(layout, ui, sc)
        row = layout.row(align=True)
        button(row, "记住 A", "anchor")
        if "comparison" in ctrl:
            button(row, "交换", "swap")
            button(row, "出 A/B", "pair")
        row = layout.row(align=True)
        button(row, "出检视页", "inspect")
        button(row, "24 面转台", "turntable")
        box = section(layout, "views", "旁视口与取景", False)
        if box:
            row = box.row(align=True)
            row.prop(ui, "aux_view", text="")
            button(row, "钉旁视口", "aux")
            row = box.row(align=True)
            row.prop(ui, "pin_aux")
            row.prop(ui, "aux_ortho")
            button(box, "以当前姿势重新取景", "centre")
        box = section(layout, "cut", "毫米剖面")
        if box:
            box.prop(ui, "section_on")
            box.prop(ui, "cut_axis", expand=True)
            box.prop(ui, "cut_mm")
            box.label(text="出检视页时保存截线")


def overlay(ctx, rig, main, fs, width, y):
    """Screen-only annotations. No scene objects, drivers or deformation."""
    import gpu
    from bpy_extras.view3d_utils import location_3d_to_region_2d

    from .surface import MM
    from .viewport import label, primitive

    sc = rig.scene
    ui = sc.os_edit
    if ctx.mode != "OBJECT" or sc.objects.get(TEMP):
        return
    if main:
        info = json.loads(rig.controller["summary"])
        pose = shape.POSES.get(info["pose"], info["pose"])
        label(18, y - 1.8 * fs, "头身来源    /    MPFB  hm08 通用底网", fs, (0.91, 0.77, 0.53, 1))
        label(
            18,
            y - 3.6 * fs,
            f"{pose}    /    {sc.frame_current:02d} · {sc.frame_end:02d}    /    30 fps",
            fs,
            (0.67, 0.84, 0.84, 1),
        )

    def screen(p):
        return location_3d_to_region_2d(ctx.region, ctx.region_data, p)

    def dots(points, tint, radius):
        pts = [q for p in points if (q := screen(p)) is not None and 0 < q.x < width]
        gpu.state.point_size_set(radius * fs / 13)
        primitive(pts, tint, "POINTS")
        gpu.state.point_size_set(1)

    if main and "guide" in info["show"]:
        lines = []
        for i in range(-4, 5):
            d = 0.15 * i
            for a, b in (((-0.6, d, 0), (0.6, d, 0)), ((d, -0.6, 0), (d, 0.6, 0))):
                q, r = screen(Vector(a)), screen(Vector(b))
                if q is not None and r is not None and 0 < q.x < width and 0 < r.x < width:
                    lines.extend((q, r))
        primitive(lines, (0.58, 0.78, 0.76, 0.14))
    if ui.guide_on:
        lines = []
        for bone in rig.arm.pose.bones:
            if "Hand" in bone.name and not bone.name.endswith("Hand"):
                continue
            a, b = screen(bone.head), screen(bone.tail)
            if a is not None and b is not None:
                lines.extend((a, b))
        primitive(lines, (0.98, 0.76, 0.42, 0.76))
        dots(
            [b.head for b in rig.arm.pose.bones if "Hand" not in b.name],
            (0.96, 0.75, 0.39, 0.95),
            5,
        )
        marks = json.loads(rig.controller["summary"])["marks"]
        if marks:
            pts = rig.evaluate()
            for k, i in marks.items():
                v = Vector(pts[i] / MM)
                dots([v], (0.62, 1, 0.94, 1), 7)
                if (q := screen(v)) is not None:
                    label(q.x + 7, q.y + 5, k, fs)
    if ui.markers and sc.get("os_readout"):
        result = json.loads(sc["os_readout"])["rows"].get(str(sc.frame_current))
        if result:
            dots(
                [Vector(v["point"] / MM) for v in result["fingers"].values() if abs(v["gap"]) < 2],
                (0.96, 0.73, 0.32, 0.91),
                6,
            )
            dots([Vector(v["low"] / MM) for v in result["feet"].values()], (0.3, 0.88, 0.9, 1), 7)
            for v in result["crossings"]:
                p = Vector(v["at"] / MM)
                dots([p], (0.99, 0.23, 0.15, 1), 10)
                if main and (q := screen(p)) is not None:
                    label(
                        q.x + 8,
                        q.y + 4,
                        " × ".join(inspect.LABELS[k] for k in v["parts"]),
                        fs,
                        (1, 0.5, 0.38, 1),
                    )
