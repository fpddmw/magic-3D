"""Full-body layers share the Old Sea tab, cameras, undo stack and project panel."""

import json
from pathlib import Path

import bpy
import numpy as np
from bpy import props as P

from . import files, form_cli, history, views
from . import multires as mr
from .rig import TARGET, TEMP
from .transfer import ROOT

ZONES = (("FORM", "分层", ""), ("BONE", "变形", ""), ("PORT", "接合", ""), ("PATTERN", "制衣", ""), ("MOTION", "动作", ""))
VERSIONS = ("save", "scan", "decision", "history", "fill", "restore", "from_file")


def properties(cls, rig, regions):
    from . import tailoring

    from . import motion_panel

    tailoring.properties(cls)
    motion_panel.properties(cls)
    a = cls.__annotations__
    regions[:] = [("all", "整身", "")]
    a.update(
        form_zone=P.EnumProperty(name="工作", items=ZONES),
        form_ops=P.StringProperty(name="操作文件", subtype="FILE_PATH"),
        group=P.StringProperty(name="顶点组或分区", default=""),
        form_level=P.EnumProperty(
            name="改动位置", items=[("LOW", "控制网", ""), ("TOP", "最高层", "")]
        ),
        form_center=P.FloatVectorProperty(name="中心 mm", default=(0.0, 0.0, 1340.0)),
        form_span=P.FloatVectorProperty(name="半径 mm", min=0.01, default=(95.0, 110.0, 80.0)),
        form_mode=P.EnumProperty(
            name="选区",
            items=[
                ("VOLUME", "空间", "按静止坐标的椭球选区"),
                ("PICK", "拾点", "从选定层沿表面扩展"),
                ("GROUP", "分区", "按顶点组或已存区域"),
            ],
        ),
        from_bone=P.StringProperty(name="来源骨"),
        to_bone=P.StringProperty(name="目标骨"),
        share=P.FloatProperty(name="转移比例", default=0.15, min=0.001, max=1),
        rot=P.FloatVectorProperty(name="局部旋转向量 °", size=3),
        length=P.IntProperty(name="前后缓入帧", min=0, max=120, default=5),
        joint_start=P.FloatVectorProperty(name="骨头端增量 mm"),
        joint_end=P.FloatVectorProperty(name="骨尾端增量 mm"),
        joint_roll=P.FloatProperty(name="滚转增量 °", min=-180, max=180),
        use_angle=P.BoolProperty(name="随关节角度修形"),
        bend_axis=P.EnumProperty(name="局部欧拉轴", items=[(k, k, "") for k in "XYZ"]),
        bend_degrees=P.FloatVectorProperty(
            name="起止角 °", min=-180, max=180, size=2, default=(26, 42)
        ),
        port_path=P.StringProperty(name="接入端", subtype="FILE_PATH"),
        port_obj=P.StringProperty(name="头部网格名", default="OS.Body"),
        port_extra=P.StringProperty(name="随带附件", description="逗号分隔的网格名称"),
        port_omit=P.StringProperty(name="撤下附件", description="逗号分隔，不删除原对象"),
        lower_mm=P.FloatProperty(name="身环高度 mm", default=1405.0),
        upper_mm=P.FloatProperty(name="头环高度 mm", default=1421.0),
        gap_mm=P.FloatProperty(name="两环间距 mm", default=24.0, min=1, max=120),
        blend_mm=P.FloatProperty(name="过渡范围 mm", default=32.0, min=0, max=100),
        passes=P.IntProperty(name="过渡次数", default=10, min=0, max=48),
        port_scale=P.FloatProperty(name="接入比例", default=1, min=0.2, max=4.0),
        port_offset=P.FloatVectorProperty(name="平移 mm"),
        port_slot=P.IntProperty(name="材质槽", min=0),
        inspect_range=P.StringProperty(name="检查帧", description="留空取当前帧，或填 1,10:20:2"),
        inspect_status=P.StringProperty(name="检查结果"),
        paper_op=P.StringProperty(name="片组"),
    )


def sync(rig):
    sc = rig.scene
    ui = sc.os_edit
    state = rig.state()
    if state["pattern"] and not ui.paper_op:
        ui.form_zone = "PATTERN"
        ui.paper_op = next(iter(state["pattern"]))
        rec = state["pattern"][ui.paper_op]
        ui.cloth_panel = next(iter(rec["curves"]["panels"]))
        ui.cloth_below = ", ".join(rec["support"])
    from . import motion_panel

    motion_panel.sync(rig)
    ui.mark_index = max(1, len(state["layers"]))
    if state["layers"]:
        ui.amount_layer = state["layers"][-1]["weight"]
    if state["source"].get("bundle"):
        ui.port_slot = 1
        ui.port_omit = ", ".join(
            o.name for o in sc.objects if o.get("os_part") == "eye" and not o.hide_render
        )
    rig.refresh()


def pick(rig, ui, local):
    s = rig.state()
    if s["display"] not in (0, s["grid"]):
        raise ValueError("先显示控制网或最高雕刻层再拾点")
    with mr.evaluated(rig.face, s["display"]) as mesh:
        i = int(np.linalg.norm(mr.points(mesh) - np.array(local), axis=1).argmin())
    with mr.rest_copy(rig.face, copy=False) as tmp:
        ui.pivot = ui.form_center = mr.real(tmp, s["display"])[i].tolist()
    ui.point = i
    ui.form_level = "TOP" if s["display"] else "LOW"
    ui.form_mode = "PICK"


def mask(ui):
    if ui.form_mode == "VOLUME":
        return {
            "center": list(ui.form_center),
            "radius": list(ui.form_span),
            "soft": ui.soft,
            "side": ui.side if ui.mirror else "single",
        }
    if ui.form_mode == "PICK":
        if ui.point < 0:
            raise ValueError("请先拾取当前层的点")
        return {"surface": ui.point, "radius": ui.radius, "soft": ui.soft, "side": ui.side}
    if not ui.group.strip():
        raise ValueError("请先指定一个分区或顶点组")
    return {"region": ui.group.strip(), "side": ui.side}


def reopen(ui, sc, cmd, arg):
    """Native grids can differ across a join. Opening a new working copy keeps unsaved work."""
    import subprocess

    path = (
        Path(arg or ui.version_file)
        if cmd == "from_file"
        else (Path(sc["os_project"]) / "versions" / history.valid_id(arg or ui.picked))
    )
    folder, _ = history.checked(path)
    if bpy.app.background:
        raise ValueError("从 studio.command 打开 " + str(folder))
    subprocess.Popen(
        [
            bpy.app.binary_path,
            "--factory-startup",
            "--disable-autoexec",
            "--python-exit-code",
            "1",
            "--python",
            str(ROOT / "workbench.py"),
            "--",
            "open",
            str(folder),
        ]
    )


def edit(operator, context, rig, cmd, arg):
    from . import panel

    sc = rig.scene
    ui = sc.os_edit
    label = ui.label.strip()
    if cmd.startswith("anim_"):
        from . import motion_panel

        return motion_panel.edit(operator, context, rig, cmd, arg)
    if cmd in ("restore", "from_file"):
        return reopen(ui, sc, cmd, arg)
    if cmd in VERSIONS:
        return panel.version_action(operator, context, rig, cmd, arg)
    if cmd == "form_level":
        rig.set_view(int(arg) if arg.isdigit() else arg)
        if rig.state().get("motion"):
            ui.an_status = ""
        ui.point = -1
        return
    if cmd == "form_load":
        form_cli.apply_file(rig, Path(bpy.path.abspath(ui.form_ops)))
    elif cmd == "form_brush":
        spec = panel.action_layer(ui, ui.tool)
        spec.update(
            mask=mask(ui),
            name=label or "局部 · " + ui.tool,
            level=0 if ui.form_level == "LOW" else "top",
        )
        if ui.use_angle and ui.form_level == "LOW":
            spec["trigger"] = {
                "bone": ui.from_bone,
                "axis": ui.bend_axis,
                "range": list(ui.bend_degrees),
            }
        if ui.form_mode == "PICK" and rig.state()["display"] != (
            0 if ui.form_level == "LOW" else mr.level(rig.face)
        ):
            raise ValueError("拾点需与改形层一致")
        rig.edit(spec)
    elif cmd == "form_mask":
        if ui.form_mode == "PICK":
            raise ValueError("保存跨层分区请使用空间范围或已有顶点组")
        rig.edit({"tool": "mask", "name": label, "mask": mask(ui), "lock": True, "fixed": True})
        ui.group = label
    elif cmd == "form_protect":
        name = arg or ui.group.strip()
        rig.edit({"tool": "unlock" if name in rig.state()["locks"] else "lock", "name": name})
    elif cmd == "form_weight":
        rig.edit(
            {
                "tool": "weight",
                "index": ui.mark_index - 1,
                "weight": float(arg) if arg else ui.amount_layer,
            }
        )
    elif cmd == "form_choose":
        i = int(arg)
        ui.mark_index = i + 1
        ui.amount_layer = rig.state()["layers"][i]["weight"]
        return
    elif cmd in ("form_sculpt", "resume"):
        target = (
            sc.objects[TEMP]
            if cmd == "resume"
            else rig.sculpt(0 if ui.form_level == "LOW" else "top")
        )
        panel.focus(context, target)
        bpy.ops.object.mode_set(mode="SCULPT")
        return
    elif cmd in ("finish", "cancel"):
        rig.finish(cmd == "cancel", label or "手雕")
    elif cmd == "form_joint":
        rig.edit(
            {
                "tool": "joint",
                "name": label or "骨轴 · " + ui.from_bone,
                "bone": ui.from_bone,
                "head": list(ui.joint_start),
                "tail": list(ui.joint_end),
                "roll": ui.joint_roll,
            }
        )
    elif cmd == "form_attached":
        rig.edit(
            {
                "tool": "parts",
                "role": arg,
                "visible": not any(
                    o.get("os_part") == arg and not o.hide_render for o in sc.objects
                ),
            }
        )
    elif cmd == "form_pose":
        f, n = sc.frame_current, ui.length
        lo = max(sc.frame_start, f - n)
        hi = min(sc.frame_end, f + n)
        op = {
            "tool": "pose",
            "bone": ui.from_bone,
            "rotation": list(ui.rot),
            "name": label or "试姿 · " + ui.from_bone,
            "frames": [lo, hi],
        }
        if lo != hi:
            op["envelope"] = [[k, float(k == f)] for k in sorted({lo, f, hi})]
        rig.edit(op)
    elif cmd == "form_skin":
        if ui.form_mode == "PICK" and ui.form_level == "TOP":
            raise ValueError("蒙皮编辑请拾控制网")
        op = {"tool": "weights", "amount": ui.share, "mask": mask(ui), "name": label or "分配骨权"}
        if arg == "smooth":
            op["smooth"] = ui.steps
        else:
            op.update({"from": ui.from_bone, "to": ui.to_bone})
        rig.edit(op)
    elif cmd == "form_join":

        def names(value):
            return [k.strip() for k in value.split(",") if k.strip()]

        rig.edit(
            {
                "tool": "graft",
                "source": bpy.path.abspath(ui.port_path),
                "object": ui.port_obj,
                "carry": names(ui.port_extra),
                "omit": names(ui.port_omit),
                "anchor": ui.from_bone or None,
                "body": {"height_mm": ui.lower_mm},
                "head": {"height_mm": ui.upper_mm},
                "gap_mm": ui.gap_mm,
                "scale": ui.port_scale,
                "offset_mm": list(ui.port_offset),
                "blend_mm": ui.blend_mm,
                "passes": ui.passes,
                "slot": ui.port_slot,
            }
        )
    elif cmd in ("form_scan", "form_desk"):
        from . import form_inspect

        frames = (
            form_cli.parse_frames(ui.inspect_range, sc)
            if ui.inspect_range.strip()
            else [sc.frame_current]
        )
        rig.samples = frames
        if cmd == "form_desk":
            from . import inspection

            folder = files.fresh(files.unique(Path(sc["os_project"]) / "inspections"))
            inspection.write(
                rig,
                folder,
                views_to_render=[sc["os_view"]],
                lights=[sc["os_light"]],
                sections=[f"{ui.cut_axis}={ui.cut_mm}"],
            )
            if not bpy.app.background:
                bpy.ops.wm.url_open(url=(folder / "desk.html").as_uri())
            operator.report({"INFO"}, str(folder))
            return
        result = form_inspect.scan(rig, frames)
        counts = [(len(t["crossings"]), t["frame"]) for t in result["frames"]]
        peak, index = max(counts)
        if peak:
            sc.frame_set(index)
        ui.inspect_status = (
            f"{len(frames)} 帧 · 第 {index} 帧 {peak} 类交面"
            if peak
            else f"{len(frames)} 帧 · 所查对象未检出交面"
        )
        return
    elif cmd.startswith("fabric_"):
        from . import tailoring

        return tailoring.command(rig, ui, cmd, arg)
    else:
        raise ValueError("未登记的分层操作 · " + cmd)
    ui.inspect_status = ""
    if cmd not in ("form_choose", "form_weight"):
        ui.label = ""
    if cmd == "form_weight":
        ui.amount_layer = rig.state()["layers"][ui.mark_index - 1]["weight"]
    else:
        sync(rig)


def select(layout, ui, info):
    from .panel import button, section

    box = section(layout, "fieldset", "范围与保护", False)
    if not box:
        return
    box.row(align=True).prop(ui, "form_mode", expand=True)
    if ui.form_mode == "VOLUME":
        box.prop(ui, "form_center")
        box.prop(ui, "form_span")
        box.prop(ui, "soft")
        box.prop(ui, "mirror")
    elif ui.form_mode == "PICK":
        row = box.row(align=True)
        row.operator("old_sea.pick", text="拾点", icon="EYEDROPPER")
        row.prop(ui, "point")
        row = box.row(align=True)
        row.prop(ui, "radius")
        row.prop(ui, "soft")
    else:
        row = box.row(align=True)
        row.prop(ui, "group", text="", placeholder="分区或骨组名")
        button(row, "保护", "form_protect", icon="LOCKED")
    if ui.form_mode != "VOLUME" or ui.mirror:
        box.row(align=True).prop(ui, "side", expand=True)
    if ui.form_mode != "PICK":
        button(box, "用图层名记录并保护选区", "form_mask", icon="LOCKED")
    for key in info["locks"]:
        button(box, key + "  ·  解除保护", "form_protect", key, True, "LOCKED")


def draw(layout, context):
    from .panel import button, section, version_panel

    sc = context.scene
    ui = sc.os_edit
    info = json.loads(sc[TARGET])
    if sc.objects.get(TEMP):
        title = "布面定帧" if sc.objects[TEMP].get("os_fabric_edit") else "静止副本"
        layout.label(text=title + " · 禁用动态拓扑", icon="SCULPTMODE_HLT")
        layout.prop(ui, "label")
        button(layout, "继续手雕", "resume")
        row = layout.row(align=True)
        button(row, "收成一层", "finish")
        button(row, "放弃副本", "cancel")
        return
    layout.row(align=True).prop(ui, "tab", expand=True)
    if ui.tab == "VERSIONS":
        button(layout, "另存新版本" if sc["os_revision"] else "保存起点", "save", icon="ADD")
        version_panel(layout, sc)
        return
    for names in (
        ("front", "three", "other", "side", "left", "back"),
        ("rear", "neck", "palm", "inner", "sole", "plan"),
        ("shoulder", "spine", "pelvis", "knee", "hollow", "hem"),
    ):
        row = layout.row(align=True)
        for k in names:
            button(row, {"plan": "俯足"}.get(k, views.BODY[k][0]), "view", k, sc["os_view"] == k)
    n = info["grid"]
    g = info["geometry"]
    layout.label(text=f"低网  {g['points']:,}    /    最高层  {g.get('upper', g)['points']:,}")
    row = layout.row(align=True)
    for k in range(n + 1):
        button(row, "控制网" if k == 0 else "M" + str(k), "form_level", k, info["display"] == k)
    if n:
        button(row, "同级细分", "form_level", "plain", info["display"] == "plain")
    if ui.tab == "COMPARE":
        row = layout.row(align=True)
        button(row, "白泥", "style", "clay", sc["os_style"] == "clay")
        button(row, "分色", "style", "full", sc["os_style"] == "full")
        button(row, "正交", "projection", "ORTHO", sc.camera.data.type == "ORTHO")
        button(row, "透视", "projection", "PERSP", sc.camera.data.type == "PERSP")
        row = layout.row(align=True)
        for k, v in views.LIGHTS.items():
            button(row, v, "lamp", k, sc["os_light"] == k)
        row = layout.row(align=True)
        for k, title in (
            ("hair", "发组"),
            ("eye", "眼部"),
            ("attached", "附件"),
            ("port", "随带件"),
            ("rod", "试杆"),
        ):
            group = [o for o in sc.objects if o.get("os_part") == k and not o.get("os_retired")]
            if group:
                button(row, title, "form_attached", k, any(not o.hide_render for o in group))
        row = layout.row(align=True)
        row.prop(ui, "aux_view", text="")
        button(row, "钉旁视口", "aux")
        row.prop(ui, "pin_aux", text="")
        layout.prop(sc, "frame_current", text="动作帧")
        layout.prop(ui, "inspect_range", placeholder="留空取当前帧")
        row = layout.row(align=True)
        row.prop(ui, "cut_axis", text="")
        row.prop(ui, "cut_mm")
        button(layout, "查交面 · 跳至问题帧", "form_scan", icon="VIEWZOOM")
        if ui.inspect_status:
            layout.label(text=ui.inspect_status)
        button(layout, "打开转看与接触页", "form_desk", icon="URL")
        return
    layout.row(align=True).prop(ui, "form_zone", expand=True)
    zones = ui.form_zone
    if zones == "MOTION":
        from . import motion_panel

        return motion_panel.draw(layout, context, info)
    if zones in ("FORM", "BONE"):
        layout.prop(ui, "label")
        if zones == "FORM":
            row = layout.row(align=True)
            row.prop(ui, "form_level", expand=True)
            button(row, "手雕", "form_sculpt", icon="SCULPTMODE_HLT")
            select(layout, ui, info)
            layout.prop(ui, "tool")
            for field in {
                "move": ["shift"],
                "inflate": ["amount"],
                "plane": ["pivot", "axis", "strength"],
                "relax": ["strength", "steps"],
                "rotate": ["pivot", "axis", "degrees"],
                "scale": ["pivot", "factor"],
            }[ui.tool]:
                layout.prop(ui, field)
            arm = mr.armature(sc.objects[sc["os_form"]])
            if arm and ui.form_level == "LOW":
                layout.prop(ui, "use_angle")
                if ui.use_angle:
                    layout.prop_search(ui, "from_bone", arm.pose, "bones", text="驱动骨")
                    layout.row(align=True).prop(ui, "bend_axis", expand=True)
                    layout.prop(ui, "bend_degrees")
            button(layout, "新增局部形体层", "form_brush", icon="ADD")
        else:
            arm = mr.armature(sc.objects[sc["os_form"]])
            if not arm:
                layout.label(text="本工程没有骨架", icon="INFO")
            else:
                layout.prop(sc, "frame_current", text="当前帧")
                layout.prop_search(ui, "from_bone", arm.pose, "bones", text="骨骼")
                edit_bone = section(layout, "rest_bone", "静止骨轴")
                if edit_bone:
                    edit_bone.prop(ui, "joint_start")
                    edit_bone.prop(ui, "joint_end")
                    edit_bone.prop(ui, "joint_roll")
                    button(edit_bone, "新增校轴层", "form_joint")
                layout.prop(ui, "rot")
                layout.prop(ui, "length")
                button(layout, "加入局部动作层", "form_pose", icon="ACTION")
                select(layout, ui, info)
                layout.prop_search(ui, "to_bone", arm.pose, "bones")
                layout.prop(ui, "share")
                row = layout.row(align=True)
                button(row, "转移权重", "form_skin")
                button(row, "局部平滑", "form_skin", "smooth")
        if info["layers"]:
            box = layout.box()
            for i, layer in enumerate(info["layers"]):
                button(
                    box,
                    f"{i + 1}   {layer['name']}   {layer['weight']:.2f}",
                    "form_choose",
                    i,
                    ui.mark_index == i + 1,
                )
            row = box.row(align=True)
            row.prop(ui, "amount_layer", text="权重")
            button(row, "应用", "form_weight")
            button(row, "关", "form_weight", "0")
            button(row, "开", "form_weight", "1")
    elif zones == "PORT":
        if info["joins"]:
            j = info["joins"][-1]
            layout.label(text=f"已接合  {len(j['body_ring'])} + {len(j['head_ring'])}  点")
            layout.label(text=f"过渡带  {j['transition']['band_mm']:.1f} mm")
            layout.label(text="换接请从原始版本另开")
        else:
            layout.label(text="保留本侧身段，接入上段")
            layout.prop(ui, "port_path", text="")
            for k in ["port_obj", "port_extra", "port_omit", "port_slot"]:
                layout.prop(ui, k)
            arm = mr.armature(sc.objects[sc["os_form"]])
            if arm:
                layout.prop_search(ui, "from_bone", arm.pose, "bones", text="挂骨")
            for a, b in (
                ("lower_mm", "upper_mm"),
                ("gap_mm", "blend_mm"),
                ("passes", "port_scale"),
            ):
                row = layout.row(align=True)
                row.prop(ui, a)
                row.prop(ui, b)
            layout.prop(ui, "port_offset")
            button(layout, "接环并保留原雕刻", "form_join", icon="AUTOMERGE_ON")
    else:
        from . import tailoring

        tailoring.draw(layout, ui, info)
    box = section(layout, "batch_layers", "从文件读入操作")
    if box:
        box.prop(ui, "form_ops", text="")
        button(box, "执行 JSON · 不运行脚本", "form_load")


def overlay(ctx, rig, main, fs, width, y):
    from .viewport import label

    if ctx.scene.os_edit.form_zone == "MOTION":
        from . import motion_panel

        motion_panel.overlay(ctx, rig, fs, width)
    if main:
        s = json.loads(rig.controller["summary"])
        level = str(s["display"]) if s["display"] != "plain" else "普通细分"
        label(
            18,
            y - 3.6 * fs,
            f"整身分层   /   {level}   /   第 {ctx.scene.frame_current} 帧",
            fs,
            (0.60, 0.86, 0.87, 1.0),
        )
