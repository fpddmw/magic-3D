"""Session-local Blender UI. Nothing is installed into Blender's preferences or the source file."""

import json
from pathlib import Path

import bpy
import numpy as np
from bpy import props as P
from bpy_extras import view3d_utils
from bpy_extras.io_utils import ImportHelper
from mathutils import Vector

from . import history as h
from . import inspection, measure, revisions, viewport, views
from .files import (
    export_mesh,
    external_layer,
    fresh,
    import_layer,
    load_recipe,
    unique,
    write_study,
)
from .rig import PREFIX, TARGET, TEMP, TOKEN, Rig, dump
from .transfer import ROOT

_cache = None
_targets = []
_regions = []
_versions = []
_spec = {}
_region_labels = {
    "all": "全头",
    "neck": "颈部",
    "seam": "闭口缝",
    "brow_line": "眉弓附着线",
    "subnasal": "鼻底",
    "zygoma": "颧弓",
    "ear": "耳廓",
    "skull": "颅顶",
    "forehead": "额头",
    "temple": "太阳穴",
    "brow": "眉弓",
    "lid": "眼睑",
    "orbit": "眼眶",
    "upper": "上睑",
    "lower": "下睑",
    "under_eye": "眼下",
    "nose": "鼻部",
    "ala": "鼻翼环线",
    "wing": "鼻翼",
    "nose_tip": "鼻尖",
    "bridge": "鼻梁",
    "lip": "唇缘",
    "mouth": "口周",
    "upper_lip": "上唇",
    "lower_lip": "下唇",
    "philtrum": "人中",
    "corners": "口角",
    "eminence": "颧峰",
    "cheek": "颧颊",
    "jaw": "下颌角",
    "chin": "下巴",
    "chin_tip": "颏尖",
    "features": "眼鼻口耳颏尖及颈",
}
_tools = [
    ("move", "移动", "毫米"),
    ("inflate", "鼓起", "沿表面法线"),
    ("relax", "平滑", "抑制体积收缩"),
    ("plane", "压平", "朝局部平面靠近"),
    ("scale", "缩放", "围绕支点"),
    ("rotate", "旋转", "角度制"),
]
_sides = [
    ("both", "双侧", "同时作用"),
    ("left", "左侧", "角色左侧，正面看在右"),
    ("right", "右侧", "角色右侧，正面看在左"),
]
_live_color = "OS Mask"


def session(context):
    global _cache
    if _cache is None or _cache.scene != context.scene:
        if "os_form" in context.scene:
            from .form import FormRig

            rig = FormRig(context.scene)
        elif context.scene.get("os_base") == "body":
            from .body import BodyRig

            rig = BodyRig(context.scene)
        else:
            rig = Rig(context.scene, context.scene["os_profile"])
            rig.reconnect()
        _cache = rig
    return _cache


def forget(_):
    global _cache
    _cache = None
    if not bpy.app.timers.is_registered(refresh_guides):
        bpy.app.timers.register(refresh_guides, first_interval=0.05)


def refresh_guides():
    """Recreate the view overlays outside the draw callback and the undo stack."""
    ctx = bpy.context
    if ctx.scene and "os_profile" in ctx.scene and ctx.scene.objects.get(TARGET):
        rig = session(ctx)
        viewport.prepare_plate(rig)
        for area in spaces(ctx):
            area.tag_redraw()


def saved_working_copy(path):
    from .home import remember

    scene = bpy.context.scene
    if scene and scene.get("os_dir"):
        folder = Path(scene["os_dir"])
        if Path(path).resolve() == folder.resolve() / "edit.blend":
            remember(scene, folder, working=True)


def start_undo_history():
    """Drop the factory scene from this isolated Blender process before editing begins."""
    if bpy.app.background:
        return
    prefs = bpy.context.preferences.edit
    prior = prefs.undo_steps
    try:
        # Blender retains the current state plus a minimum of two predecessors.
        prefs.undo_steps = 2
        for _ in range(prefs.undo_steps + 1):
            bpy.ops.ed.undo_push(message="工作台 · 打开工程")
    finally:
        prefs.undo_steps = prior


def spaces(context):
    return [a for a in context.screen.areas if a.type == "VIEW_3D"]


def select_view(context, name, *, orient_only=False):
    sc = context.scene
    ui = sc.os_edit
    if not orient_only and ui.pin_main and ui.pin_aux:
        raise ValueError("主、旁视口均钉住。请先解除其中一个")
    if not orient_only:
        views.view(sc, name)
    cam = sc.camera
    _, _, _, _mid, span, _ = views.table(sc)[name]
    for area in spaces(context):
        space = area.spaces.active
        side = not space.show_region_ui and len(spaces(context)) > 1
        if (side and ui.pin_aux) or (not side and ui.pin_main and not orient_only):
            continue
        rv = space.region_3d
        space.lens = cam.data.lens
        rv.view_rotation = cam.rotation_euler.to_quaternion()
        panel_width = next((r.width for r in area.regions if r.type == "UI"), 0)
        shift = (
            max(panel_width, 235) * span / (2 * max(area.height, 1))
            if space.show_region_ui
            else 0.0
        )
        rv.view_location = views.centre(sc, name) + rv.view_rotation @ Vector((shift, 0, 0))
        rv.view_perspective = cam.data.type
        # Blender's free perspective uses a 72 mm horizontal gate.
        rv.view_distance = (
            1.07
            * span
            * space.lens
            / 72.0
            * (
                max(1.0, area.height / max(1.0, area.width))
                if side
                else max(1.0, area.width / max(1.0, area.height))
            )
        )
        area.tag_redraw()


def focus(context, ob):
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    context.view_layer.objects.active = ob


def mask(settings):
    if settings.local:
        if settings.point < 0:
            raise ValueError("请先在表面拾取一个点")
        return {
            "surface": settings.point,
            "radius": settings.radius,
            "soft": settings.soft,
            "intersect": [settings.region],
            "side": settings.side,
        }
    return {"region": settings.region, "side": settings.side}


def clear_mask(context, rig):
    me = rig.face.data
    attr = me.color_attributes.get(_live_color)
    if attr:
        me.color_attributes.remove(attr)
        for area in spaces(context):
            area.spaces.active.shading.color_type = "MATERIAL"


def show_mask(context, rig):
    me = rig.face.data
    if me.color_attributes.get(_live_color):
        clear_mask(context, rig)
        return
    s = rig.model.surface
    w = s.mask(mask(context.scene.os_edit)) * (1.0 - s.mask(rig.state()["locks"]))
    rgba = np.zeros((len(w), 4), np.float32)
    rgba[:, :3] = (0.16, 0.24, 0.28) + w[:, None] * np.array([0.76, 0.25, -0.14])
    rgba[:, 3] = 1.0
    attr = me.color_attributes.new(name=_live_color, type="FLOAT_COLOR", domain="POINT")
    attr.data.foreach_set("color", rgba.ravel())
    me.color_attributes.active_color = attr
    me.update()
    for area in spaces(context):
        area.spaces.active.shading.color_type = "VERTEX"


def action_layer(ui, kind):
    op = {
        "tool": kind,
        "mask": mask(ui),
        "name": ui.label.strip() or ui.region + " · " + kind,
    }
    if kind == "target":
        op.update(source=ui.source, peak=ui.peak, direction=-1 if ui.reverse else 1)
    if kind in ("move", "scale", "rotate", "plane"):
        op["symmetric"] = ui.mirror
    if kind == "move":
        op["vector"] = list(ui.shift)
    if kind == "inflate":
        op["mm"] = ui.amount
    if kind == "relax":
        op.update(strength=ui.strength, steps=ui.steps)
    if kind in ("scale", "rotate", "plane"):
        op["pivot"] = list(ui.pivot)
    if kind == "scale":
        op["factor"] = list(ui.factor)
    if kind in ("plane", "rotate"):
        op["axis"] = list(ui.axis)
        if kind == "plane":
            op["strength"] = ui.strength
        else:
            op["degrees"] = ui.degrees
    return op


class OSSettings(bpy.types.PropertyGroup):
    tab: P.EnumProperty(
        items=[("FORM", "造型", ""), ("COMPARE", "对照", ""), ("VERSIONS", "版本", "")]
    )
    pin_main: P.BoolProperty(name="钉主视口", description="切换机位时保留主视口")
    pin_aux: P.BoolProperty(name="钉旁视口", default=True, description="切换机位时保留旁视口")
    aux_ortho: P.BoolProperty(name="正交", default=True)
    aux_view: P.EnumProperty(
        name="旁视口", items=[(k, v[0], "") for k, v in views.VIEWS.items()], default="side"
    )
    name_mark: P.EnumProperty(
        name="标点", items=[(k, v, "") for k, v in measure.POINTS.items()], default="root"
    )
    cut_axis: P.EnumProperty(
        name="剖面", items=[("X", "矢状 X", ""), ("Y", "冠状 Y", ""), ("Z", "水平 Z", "")]
    )
    cut_mm: P.FloatProperty(name="位置 mm", min=-260, max=180, precision=1)
    guide_on: P.BoolProperty(name="结构标点")
    section_on: P.BoolProperty(name="控制网剖面")
    show_image: P.BoolProperty(name="原图", default=True)
    region: P.EnumProperty(name="区域", items=lambda a, c: _regions)
    side: P.EnumProperty(name="侧别", items=_sides)
    point: P.IntProperty(name="顶点", default=-1, min=-1)
    local: P.BoolProperty(name="沿表面选区", default=False)
    radius: P.FloatProperty(name="半径 mm", min=0.1, max=250, default=24)
    soft: P.FloatProperty(name="羽化", min=0.01, max=1.0, default=0.87)
    tool: P.EnumProperty(name="工具", items=_tools)
    shift: P.FloatVectorProperty(name="位移 mm", size=3, default=(1.0, 0.0, 0.0))
    pivot: P.FloatVectorProperty(name="支点 mm", size=3)
    axis: P.FloatVectorProperty(name="轴向", default=(0.0, 1.0, 0.0))
    factor: P.FloatVectorProperty(name="缩放", default=(1.05, 1.0, 1.0), min=0.01, max=4)
    amount: P.FloatProperty(name="距离 mm", default=1.0, min=-40, max=40)
    degrees: P.FloatProperty(name="角度 °", default=3.0, min=-180, max=180)
    strength: P.FloatProperty(name="强度", min=0.01, max=0.7, default=0.35)
    steps: P.IntProperty(name="次数", min=1, max=24, default=2)
    mirror: P.BoolProperty(name="对称方向", default=True)
    source: P.StringProperty(name="形变源", default="NoseCurve")
    label: P.StringProperty(name="图层名", default="")
    peak: P.FloatProperty(name="峰值 mm", min=0.01, max=30, default=1.5)
    reverse: P.BoolProperty(name="负端", default=False)
    title: P.StringProperty(name="方案")
    version_file: P.StringProperty(name="版本路径", description="粘贴检视页复制的版本文件路径")
    status: P.StringProperty(name="位置")
    picked: P.EnumProperty(name="选择版本", items=lambda a, c: _versions)
    weakness: P.EnumProperty(
        name="最弱",
        items=[("none", "未指定", "")] + [(k, v[0], "") for k, v in views.VIEWS.items()],
    )
    extra: P.EnumProperty(
        name="另需",
        options={"ENUM_FLAG"},
        items=[
            (k, v[0], "与正面、侧面一同检查")
            for k, v in views.VIEWS.items()
            if k not in h.BASE_VIEWS
        ],
        default={"three"},
    )
    conditional: P.BoolProperty(
        name="仅在当前组合启用", description="用非零控制的方向和权重建立修正层"
    )


for field, title in h.NOTES.items():
    OSSettings.__annotations__["note_" + field] = P.StringProperty(name=title)
    if field != "reason":
        OSSettings.__annotations__["next_" + field] = P.StringProperty(name=title)
for key, values in views.VIEWS.items():
    OSSettings.__annotations__["seen_" + key] = P.StringProperty(name=values[0])


def scan_versions(sc):
    """Enum strings must live as long as their Blender widgets. No filesystem work during draw."""
    items = []
    for folder in h.folders(sc["os_project"]):
        try:
            rec = h.read(folder)
            src = rec["source"]
            text = src["name"] + "  ·  " + h.STATUS[rec["state"]] + "  /  " + folder.name
            items.append((folder.name, text, src["at"]))
        except (ValueError, OSError, TypeError, KeyError):
            continue
    _versions[:] = items
    if sc["os_revision"] in {item[0] for item in items}:
        sc.os_edit.picked = sc["os_revision"]


def set_current(sc, folder):
    ui = sc.os_edit
    sc["os_revision"] = folder.name if folder else ""
    sc["os_review"] = "{}"
    scan_versions(sc)
    ui.status = str(folder) if folder else ""
    if not folder:
        ui.extra = {"palm", "sole"} if sc.get("os_base") == "body" else {"three"}
        return
    rec = h.read(folder)
    src = rec["source"]
    info = {
        "state": rec["state"],
        "parent": src["parent"]["id"] if src["parent"] else None,
        "required": src["required"],
        "notes": rec["notes"],
        "key": rec["key"],
        "issues": h.audit(folder, rec),
        "count": len(rec["events"]),
    }
    sc["os_review"] = json.dumps(info, ensure_ascii=False)
    ui.extra = set(src["required"]) - set(h.required(views.table(sc)))
    for field in h.NOTES:
        setattr(ui, "note_" + field, rec["notes"][field])
    for k in views.table(sc):
        setattr(ui, "seen_" + k, rec["notes"]["seen"].get(k, ""))
    ui.weakness = rec["notes"]["weak"] or "none"
    from .home import remember

    remember(sc, Path(sc["os_dir"]))


def edited_notes(ui, info):
    fields = {k: getattr(ui, "note_" + k).strip() for k in h.NOTES}
    fields["weak"] = ui.weakness if ui.weakness != "none" else ""
    changes = {k: v for k, v in fields.items() if info["notes"][k] != v}
    seen = {k: getattr(ui, "seen_" + k).strip() for k in info["required"]}
    seen = {k: v for k, v in seen.items() if v != info["notes"]["seen"].get(k, "")}
    if seen:
        changes["seen"] = seen
    return changes


def version_action(op, context, rig, cmd, arg):
    from .review import publish_history

    sc, ui = rig.scene, rig.scene.os_edit
    project = Path(sc["os_project"])
    folder = project / "versions" / sc["os_revision"] if sc["os_revision"] else None
    info = json.loads(sc["os_review"])
    if cmd == "scan":
        scan_versions(sc)
        return
    if cmd == "history":
        page = publish_history(project, sc["os_revision"])
        if not bpy.app.background:
            bpy.ops.wm.url_open(url=page.as_uri() + "#" + sc["os_revision"])
        op.report({"INFO"}, str(page))
        return
    changes = edited_notes(ui, info) if folder else {}
    if changes and cmd != "decision":
        raise ValueError("此版有未存的说明，请先点「存记录」")
    intent = {k: getattr(ui, "next_" + k).strip() for k in ("aim", "reference", "protect")}
    if cmd in ("restore", "from_file") and any(intent.values()):
        raise ValueError("下版计划尚未另存，请先存为新版本或清空下版计划")
    if cmd == "save":
        revisions.guard(rig)
        data = rig.state()
        data["name"] = ui.title.strip() or data["name"]
        rig.update(data)
        extra = [k for k in views.table(sc) if k in ui.extra]
        for key in intent:
            setattr(ui, "next_" + key, "")
        try:
            folder = revisions.save(
                rig,
                project,
                folder,
                required=extra,
                notes=intent,
                origin=json.loads(sc["os_origin"]),
            )
        except Exception:
            for key, value in intent.items():
                setattr(ui, "next_" + key, value)
            raise
        set_current(sc, folder)
        publish_history(project, folder.name)
        op.report({"INFO"}, "已另存 · " + str(folder))
        return
    recording = cmd == "decision" and arg == "draft"
    if folder:
        folder, rec = h.checked(folder)
        if rec["key"] != info["key"]:
            raise ValueError("当前版本的来源已变，请重新打开工程")
        if not recording:
            revisions.compare(rig, folder, rec, camera=False)
    elif cmd == "from_file":
        revisions.guard(rig)
        if rig.state() != load_recipe(Path(sc["os_dir"]) / "study.json"):
            raise ValueError("当前造型未存，请先存为起点")
    else:
        raise ValueError("请先存为起点")
    if not recording and ui.title.strip() and ui.title.strip() != rig.state()["name"]:
        raise ValueError("名称已修改，请先另存或撤回改名")
    if cmd in ("restore", "from_file"):
        path = (
            Path(arg or ui.version_file.strip())
            if cmd == "from_file"
            else project / "versions" / h.valid_id(arg or ui.picked)
        )
        target, record = h.checked(path)
        switching = project != target.parent.parent
        previous = rig.state()
        context_data = {k: sc.get(k) for k in ("os_marks", "os_plate", "os_reference")}
        pose = revisions.setup(sc)
        try:
            revisions.restore(rig, target, record)
        except Exception:
            rig.update(previous)
            revisions.apply_setup(sc, pose)
            for k, v in context_data.items():
                if v is None:
                    if k in sc:
                        del sc[k]
                else:
                    sc[k] = v
            raise
        viewport.prepare_plate(rig)
        ui.title = rig.state()["name"]
        ui.version_file = ""
        sc["os_project"] = str(target.parent.parent)
        if switching:
            if "comparison" in rig.controller:
                del rig.controller["comparison"]
            sc["os_dir"] = str(fresh(unique(target.parent.parent / "working")))
        set_current(sc, target)
        select_view(context, sc["os_view"], orient_only=True)
        for area in spaces(context):
            area.spaces.active.shading.studio_light = "basic.sl" if sc["os_soft"] else "paint.sl"
        if switching:
            write_study(rig, Path(sc["os_dir"]), current=True)
            start_undo_history()
        op.report({"INFO"}, "已恢复 · " + target.name)
        return
    if len(rec["events"]) != info["count"]:
        raise ValueError("记录已由另一入口更新，请恢复此版后再操作")
    errors = []
    if cmd == "fill":
        revisions.illustrate(rig, folder, [sc["os_view"]] if arg == "active" else ())
    elif cmd == "decision":
        errors = h.note(folder, changes, arg)
    else:
        raise ValueError("未知版本操作")
    set_current(sc, folder)
    publish_history(project, folder.name)
    if errors:
        raise ValueError("已保留记录 · " + " / ".join(errors))
    op.report({"INFO"}, h.STATUS[h.read(folder)["state"]] + " · " + folder.name)


class OS_OT_source(bpy.types.Operator):
    bl_idname = "old_sea.source"
    bl_label = "查找形变源"
    bl_property = "target"
    target: P.EnumProperty(items=lambda self, context: _targets)

    def invoke(self, context, event):
        context.window_manager.invoke_search_popup(self)
        return {"RUNNING_MODAL"}

    def execute(self, context):
        context.scene.os_edit.source = self.target
        return {"FINISHED"}


class OS_OT_pick(bpy.types.Operator):
    bl_idname = "old_sea.pick"
    bl_label = "拾取顶点和支点"
    bl_description = "在网格上单击，从最近的控制点沿表面扩张选区。右键或 Esc 取消"
    assign: P.BoolProperty(default=False)

    def invoke(self, context, event):
        context.window.cursor_modal_set("EYEDROPPER")
        context.area.header_text_set("单击网格选择表面点    ·    Esc 取消")
        context.window_manager.modal_handler_add(self)
        return {"RUNNING_MODAL"}

    def modal(self, context, event):
        if event.type not in ("RIGHTMOUSE", "ESC", "LEFTMOUSE") or event.value != "PRESS":
            return {"RUNNING_MODAL"}
        context.window.cursor_modal_restore()
        context.area.header_text_set(None)
        if event.type != "LEFTMOUSE":
            return {"CANCELLED"}
        region = next(r for r in context.area.regions if r.type == "WINDOW")
        xy = event.mouse_x - region.x, event.mouse_y - region.y
        rv = context.space_data.region_3d
        origin = view3d_utils.region_2d_to_origin_3d(region, rv, xy)
        vector = view3d_utils.region_2d_to_vector_3d(region, rv, xy)
        rig = session(context)
        inv = rig.face.matrix_world.inverted()
        hit, loc, _, _ = rig.face.ray_cast(inv @ origin, inv.to_3x3() @ vector)
        if not hit:
            self.report({"WARNING"}, "未点到控制网表面")
            return {"CANCELLED"}
        ui = context.scene.os_edit
        from .surface import MM

        if getattr(rig, "is_form", False):
            from . import form_panel

            try:
                form_panel.pick(rig, ui, loc)
            except ValueError as exc:
                self.report({"WARNING"}, str(exc))
                return {"CANCELLED"}
            return {"FINISHED"}
        ui.point = int(np.linalg.norm(rig.evaluate() - np.array(loc) * MM, axis=1).argmin())
        if getattr(rig, "is_body", False):
            ui.pivot = rig.model.coordinates(rig.state())[ui.point].tolist()
        else:
            ui.pivot = rig.model.surface.rest[ui.point].tolist()
        if self.assign:
            measure.remark(rig, ui.name_mark, ui.point)
            ui.guide_on = True
            context.area.tag_redraw()
            return {"FINISHED"}
        ui.local = True
        clear_mask(context, rig)
        show_mask(context, rig)
        return {"FINISHED"}


class OS_OT_load(bpy.types.Operator, ImportHelper):
    bl_idname = "old_sea.load"
    bl_label = "载入方案或外部形变"
    bl_options = {"UNDO"}  # noqa: RUF012 - Blender operator declaration
    filename_ext = ""
    filter_glob: P.StringProperty(
        default="*.json;*.target;*.target.gz;*.blend;*.png;*.jpg;*.jpeg", options={"HIDDEN"}
    )

    def execute(self, context):
        try:
            rig = session(context)
            clear_mask(context, rig)
            ui = context.scene.os_edit
            path = Path(self.filepath)
            if path.suffix == ".blend" or (
                path.name in (h.RECORD, "study.json") and (path.parent / h.RECORD).is_file()
            ):
                version_action(self, context, rig, "from_file", str(path))
                return {"FINISHED"}
            if path.suffix.lower() in (".json", ".png", ".jpg", ".jpeg"):
                data = load_recipe(path) if path.suffix.lower() == ".json" else {"image": path.name}
                if "image" in data:
                    measure.install_card(rig.scene, path)
                    viewport.prepare_plate(rig)
                    ui.show_image = True
                    ui.tab = "COMPARE"
                    return {"FINISHED"}
                if "tool" in data or "layer" in data:
                    op = import_layer(rig.model, data)
                    data = rig.state()
                    data["layers"].append(op)
            else:
                data = rig.state()
                data["layers"].append(external_layer(rig.model, path, ui.peak, mask(ui)))
            rig.update(data)
            ui.title = rig.state()["name"]
            return {"FINISHED"}
        except (
            ValueError,
            TypeError,
            RuntimeError,
            LookupError,
            OSError,
            AttributeError,
        ) as err:
            self.report({"ERROR"}, str(err))
            return {"CANCELLED"}


class OS_OT_edit(bpy.types.Operator):
    bl_idname = "old_sea.edit"
    bl_label = "旧海造型"
    bl_options = {"UNDO"}  # noqa: RUF012 - Blender operator declaration
    cmd: P.StringProperty()
    arg: P.StringProperty()

    @classmethod
    def description(cls, context, properties):
        if context.scene.get("os_base") == "body":
            help_text = {
                "protect": "保护当前区域免受新笔触。头形随身高平移，保留已有图层",
                "turntable": "取当前帧，在固定参考光下每 15° 转一次。共 24 张",
                "fit": "从当前帧的身体与可见直杆落布，保存可撤回的单片副本",
                "ground": "只按当前握点与杆轴校一次握高。不会逐帧吸地",
                "apply": "把待应用的身形和动作输入一起写入，可以撤销",
                "timeline": "逐帧查裁片、身体、手与杆，隐藏层也会检查",
                "package": "导出可见衣层、带动作的身体、独立直杆及装配记录",
            }
            if properties.cmd in help_text:
                return help_text[properties.cmd]
        return {
            "anchor": "把当前全部控制和图层存为对照 A",
            "swap": "在两个完整方案间交换，再按一次返回",
            "reset": "控制与图层权重归零，保留图层",
            "light": "切换 F12 的柔光或参考光。实体视图保留检视灯",
            "save": "第一次建立起点，之后从当前版本另存。未出图也能保存",
            "restore": "恢复所选版本的网格、可见层、机位、灯位和说明。请先保存未存修改",
            "fill": "只渲染空缺或损坏的机位。保留原图和正在使用的视角",
            "decision": "记录观察和处理决定。送评后由用户判断",
            "history": "刷新本地只读对照页，再用默认浏览器打开",
            "layer": "单独保存此层，之后可在同一基准的其他方案中载入",
            "remove": "移去这一个图层",
            "mask": "金色为可编辑范围。调整范围后再次开关刷新",
            "sculpt": "在当前造型的副本上动笔，保持原有点序，禁用动态拓扑",
            "protect": "锁定整个命名区域。再次点击解除。已存在的改动也会受此影响",
            "finish": "将新增位移记录为可独立调节的形变层",
            "turntable": "从正面起每 10° 转动一次，保持参考光固定。双版共渲染 72 张，完成后打开对照页",
        }.get(properties.cmd, cls.bl_label)

    def execute(self, context):
        try:
            self.edit(context)
            for area in spaces(context):
                area.tag_redraw()
            return {"FINISHED"}
        except (
            ValueError,
            TypeError,
            RuntimeError,
            LookupError,
            OSError,
            AttributeError,
        ) as err:
            self.report({"ERROR"}, str(err))
            return {"CANCELLED"}

    def edit(self, context):
        rig = session(context)
        sc = context.scene
        ui = sc.os_edit
        cmd, arg = self.cmd, self.arg
        if cmd == "view":
            return select_view(context, arg)
        if cmd == "aux":
            viewport.pin(context, ui.aux_view)
            ui.pin_aux = True
            return
        if cmd == "projection":
            views.projection(sc, arg)
            return select_view(context, sc["os_view"], orient_only=True)
        if cmd == "lamp":
            views.illumination(sc, arg)
            self.report({"INFO"}, "已设置渲染灯，实体视口保留编辑光")
            return
        if cmd == "unmark":
            measure.remark(rig, ui.name_mark, None)
            return
        if cmd == "no_card":
            for key in ("os_reference", "os_plate"):
                if key in sc:
                    del sc[key]
            viewport.prepare_plate(rig)
            return
        if cmd == "style":
            return views.set_layers(sc, arg)
        if cmd == "light":
            views.light(sc, not sc.get("os_soft", False))
            for area in spaces(context):
                area.spaces.active.shading.studio_light = (
                    "basic.sl" if sc["os_soft"] else "paint.sl"
                )
            return
        if getattr(rig, "is_form", False):
            from . import form_panel

            return form_panel.edit(self, context, rig, cmd, arg)
        if cmd == "mask":
            return show_mask(context, rig)
        clear_mask(context, rig)
        if getattr(rig, "is_body", False):
            from . import body_panel

            return body_panel.edit(self, context, rig, cmd, arg)
        if cmd == "resume":
            focus(context, sc.objects[TEMP])
            bpy.ops.object.mode_set(mode="SCULPT")
            return
        if cmd in ("finish", "cancel"):
            name = ui.label.strip() or "手雕"
            when = None
            if cmd == "finish" and ui.conditional:
                when = {
                    k: (1 if v > 0 else -1)
                    for k, v in rig.state()["controls"].items()
                    if abs(v) > 0.0001
                }
                if not when or len(when) > 4:
                    raise ValueError("修正层仅支持 1 至 4 个非零控制，也可取消条件保存普通手雕")
            rig.finish_sculpt(name if cmd == "finish" else None, mask(ui), when)
            ui.conditional = False
            ui.label = ""
            return
        if sc.objects.get(TEMP) or context.mode != "OBJECT":
            raise ValueError("请先收回手雕或返回物体模式")
        if cmd in (
            "save",
            "fill",
            "decision",
            "restore",
            "from_file",
            "history",
            "scan",
        ):
            return version_action(self, context, rig, cmd, arg)
        if cmd == "sculpt":
            obj = rig.new_sculpt()
            obj.data.use_mirror_x = ui.mirror
            try:
                bpy.ops.object.mode_set(mode="SCULPT")
            except RuntimeError:
                rig.finish_sculpt()
                raise
            return
        data = rig.state()
        data["name"] = ui.title.strip() or data["name"]
        if cmd == "anchor":
            rig.controller["comparison"] = json.dumps(data, ensure_ascii=False)
            self.report({"INFO"}, "已记住当前方案")
            return
        if cmd == "swap":
            original = json.loads(rig.controller.get("comparison", '{"name":"原始基准"}'))
            rig.update(original)
            rig.controller["comparison"] = json.dumps(data, ensure_ascii=False)
            ui.title = original["name"]
            return
        if cmd == "sample":
            data = load_recipe(ROOT / "recipes" / (arg + ".json"))
            ui.title = data["name"]
        elif cmd == "reset":
            data["controls"] = {}
            for layer in data["layers"]:
                layer["weight"] = 0.0
        elif cmd == "protect":
            region = ui.region
            if region in data["locks"]:
                data["locks"].remove(region)
            else:
                data["locks"].append(region)
        elif cmd in ("brush", "target"):
            data["layers"].append(action_layer(ui, "target" if cmd == "target" else ui.tool))
        elif cmd == "remove":
            data["layers"].pop(int(arg))
        elif cmd in ("glb", "desk", "layer", "plates", "turntable"):
            rig.update(data)
            root = Path(sc["os_dir"]) / "exports"
            version = (
                Path(sc["os_project"]) / "versions" / sc["os_revision"]
                if sc["os_revision"]
                else None
            )
            if cmd in ("desk", "plates", "turntable"):
                dest, source_key = inspection.destination(rig, version, root)
            else:
                dest = unique(root)
            folder = fresh(dest)
            if cmd == "layer":
                fragment = {
                    "origin": rig.model.stamp,
                    "layer": data["layers"][int(arg)],
                }
                dump(folder / "layer.json", fragment)
            else:
                dump(folder / "study.json", rig.state())
                if cmd == "glb":
                    export_mesh(rig, folder / "clay.glb")
                else:
                    before = (
                        json.loads(rig.controller["comparison"])
                        if "comparison" in rig.controller
                        else inspection.previous(version, rig)
                    )
                    turn = cmd == "turntable"
                    inspection.write(
                        rig,
                        folder,
                        before,
                        (["front"] if turn else [sc["os_view"]] if cmd == "plates" else []),
                        ["reference"] if turn else ["reference", "rake", "top"],
                        angles=range(0, 360, 10) if turn else (),
                        sections=[f"{ui.cut_axis}={ui.cut_mm}"],
                        size=448 if turn else 768,
                        samples=6 if turn else 16,
                        source_key=source_key,
                    )
                    if not bpy.app.background:
                        url = (folder / "desk.html").as_uri()
                        bpy.ops.wm.url_open(
                            url=url + ("#lights" if turn or cmd == "plates" else "#pair")
                        )
            ui.status = str(folder)
            self.report({"INFO"}, "已保存到 " + str(folder))
            return
        else:
            raise ValueError("Unknown operation " + cmd)
        rig.update(data)
        if cmd in ("brush", "target"):
            ui.label = ""


def button(layout, label, cmd, arg="", active=False, icon="NONE"):
    op = layout.operator("old_sea.edit", text=label, depress=active, icon=icon)
    op.cmd, op.arg = cmd, str(arg)
    return op


def section(layout, key, title, closed=True):
    header, body = layout.panel("old_sea_" + key, default_closed=closed)
    header.label(text=title)
    return body


def selection(layout, ui, locks):
    box = layout.box()
    row = box.row(align=True)
    row.prop(ui, "region", text="")
    locked = ui.region in locks
    button(row, "", "protect", active=locked, icon="LOCKED" if locked else "UNLOCKED")
    box.row(align=True).prop(ui, "side", expand=True)
    row = box.row(align=True)
    row.operator("old_sea.pick", text="拾点", icon="EYEDROPPER")
    row.prop(ui, "local", text="局部")
    button(row, "选区", "mask")
    if ui.local:
        box.prop(ui, "point")
        box.prop(ui, "radius")
        box.prop(ui, "soft", slider=True)
    box.prop(ui, "label")
    return box


def layers(layout, ctrl, summary):
    for i, name in enumerate(summary["layers"]):
        row = layout.row(align=True)
        row.prop(ctrl, f'["{PREFIX}edit_{i:03d}"]', slider=True, text=name)
        button(row, "", "layer", i, icon="EXPORT")
        button(row, "", "remove", i, icon="X")


def version_panel(body, sc):
    ui = sc.os_edit
    row = body.row(align=True)
    row.prop(ui, "version_file", text="", placeholder="粘贴版本路径")
    button(row, "打开", "from_file", icon="FILE_FOLDER")
    body.prop(ui, "title")
    plan = section(body, "intent", "下版计划 · 随另存写入")
    if plan:
        for key in ("aim", "reference", "protect"):
            plan.prop(ui, "next_" + key)
    body.label(
        text="必看  ·  正面、侧面、背面"
        if sc.get("os_base") == "body"
        else "下次另存必看  ·  正面、侧面"
    )
    body.grid_flow(columns=4, align=True).prop(ui, "extra", expand=True)
    if not sc["os_revision"]:
        body.label(text="当前未登记。先存为起点")
        return
    info = json.loads(sc["os_review"])
    state = info["state"]
    box = body.box()
    box.label(text=h.STATUS[state] + "  /  " + sc["os_revision"])
    row = box.row(align=True)
    row.prop(ui, "picked", text="")
    button(row, "", "scan", icon="FILE_REFRESH")
    row = box.row(align=True)
    button(row, "另开所选" if "os_form" in sc else "恢复所选", "restore")
    button(row, "打开对照", "history")
    if state in ("base", "draft"):
        row = box.row(align=True)
        button(row, "补齐必看图", "fill")
        button(row, "补当前角度", "fill", "active")
    if state != "base":
        fields = body.column(align=True)
        fields.enabled = state == "draft"
        for field in ("aim", "reference", "protect"):
            fields.prop(ui, "note_" + field)
        fields.label(text="本版观察  ·  对照父版")
        for key in info["required"]:
            fields.prop(ui, "seen_" + key)
        fields.prop(ui, "weakness")
        fields.prop(ui, "note_reason")
    if info["issues"]:
        body.label(text=info["issues"][0], icon="ERROR")
        if len(info["issues"]) > 1:
            body.label(text=f"共 {len(info['issues'])} 项，打开对照看详情")
    if state in ("draft", "keep"):
        row = body.row(align=True)
        if state == "draft":
            button(row, "存记录", "decision", "draft")
            button(row, "退修", "decision", "rework")
            button(row, "保留", "decision", "keep")
        button(row, "送评", "decision", "submit")


def compare_panel(layout, sc, ui, rig):
    box = layout.box()
    row = box.row(align=True)
    for kind, title in [("PERSP", "透视"), ("ORTHO", "正交")]:
        button(row, title, "projection", kind, sc.camera.data.type == kind)
    row = box.row(align=True)
    row.prop(ui, "pin_main")
    row.prop(ui, "pin_aux")
    row = box.row(align=True)
    row.prop(ui, "aux_view", text="")
    row.prop(ui, "aux_ortho")
    button(row, "放到旁窗", "aux")
    row = layout.row(align=True)
    row.prop(ui, "guide_on")
    row.prop(ui, "section_on")
    if ui.section_on:
        layout.row(align=True).prop(ui, "cut_axis", expand=True)
        layout.prop(ui, "cut_mm")
    if rig:
        try:
            data = viewport.summary(rig, ui)
        except ValueError as exc:
            layout.label(text=str(exc), icon="ERROR")
            return
        row = layout.row(align=True)
        row.prop(ui, "name_mark", text="")
        row.operator("old_sea.pick", text="重拾", icon="EYEDROPPER").assign = True
        button(row, "还原", "unmark")
        k = ui.name_mark
        layout.label(
            text=f"#{data['ids'][k]} · " + "  ".join(f"{x:.2f}" for x in data["points"][k]) + " mm"
        )
        card = measure.reference(sc)
        targets = card["targets"] if card else {}
        box = layout.box()
        box.label(text="控制网实测  /  设计依据见对照页")
        for k, val in data["values"].items():
            label, unit, _ = measure.MEASURES[k]
            row = box.row(align=True)
            row.label(text=label)
            row.label(text="待复核" if val is None else f"{val:.2f} {unit}")
            if k in targets:
                row.label(text=f"→ {targets[k]['value']:.1f}")
        for op in rig.state()["layers"]:
            if op["tool"] == "rotate":
                layout.label(text=f"输入 · {op['name']}  {op['degrees']:.2f}° × {op['weight']:.2f}")
        row = layout.row(align=True)
        row.operator("old_sea.load", text="载入原图或参照卡", icon="FILE_IMAGE")
        if card:
            row.prop(ui, "show_image")
            button(row, "移开", "no_card")
    box = layout.box()
    box.label(text="渲染灯位 · 实体视口保留检视光")
    row = box.row(align=True)
    for key, name in views.LIGHTS.items():
        button(row, name, "lamp", key, sc.get("os_light", "follow") == key and not sc["os_soft"])
    button(layout, "打开同步对照与剖面", "desk", icon="WINDOW")
    button(layout, "附当前机位三种灯光", "plates", icon="RENDER_STILL")
    button(layout, "固定参考光转台 · 36 帧", "turntable", icon="RENDER_ANIMATION")


class OS_PT_tools(bpy.types.Panel):
    bl_idname = "OS_PT_tools"
    bl_label = "旧海  /  造型工作台"
    bl_space_type = "VIEW_3D"
    bl_region_type = "UI"
    bl_category = "旧海"

    @classmethod
    def poll(cls, context):
        obj = context.scene.objects.get(TARGET)
        return bool(obj and obj.get(TOKEN) and "summary" in obj)

    def draw(self, context):
        layout = self.layout
        sc = context.scene
        if "os_form" in sc:
            from . import form_panel

            return form_panel.draw(layout, context)
        if sc.get("os_base") == "body":
            from . import body_panel

            return body_panel.draw(layout, context)
        ctrl = sc.objects[TARGET]
        info = json.loads(ctrl["summary"])
        ui = sc.os_edit
        layout.row(align=True).prop(ui, "tab", expand=True)
        meta = json.loads(sc["os_review"])
        if meta.get("parent"):
            layout.label(text="父版  /  " + meta["parent"])
        for names in (
            ("front", "three", "side", "other", "left", "back"),
            ("up", "down", "eyes", "lips", "ear", "portrait"),
        ):
            row = layout.row(align=True)
            for name in names:
                button(row, views.VIEWS[name][0], "view", name, sc.get("os_view") == name)
        row = layout.row(align=True)
        for style, title in [("clay", "素模"), ("eyes", "眉眼"), ("full", "带发")]:
            if style == "full" and sc.get("os_base"):
                continue
            button(
                row,
                title,
                "style",
                style,
                sc.get("os_style") == style
                or (bool(sc.get("os_base")) and sc.get("os_style") == "full" and style == "eyes"),
            )
        button(row, "柔光" if sc.get("os_soft") else "参考光", "light")
        if sc.objects.get(TEMP):
            box = layout.box()
            box.label(text="手雕副本  ·  保持点序", icon="SCULPTMODE_HLT")
            box.label(text="关闭动态拓扑与重网格")
            if context.mode == "OBJECT":
                button(box, "继续雕刻", "resume")
            box.prop(ui, "label")
            box.prop(ui, "region")
            box.prop(ui, "conditional")
            row = box.row(align=True)
            button(row, "收为图层", "finish")
            button(row, "放弃副本", "cancel")
            return
        if context.mode != "OBJECT":
            layout.label(text="返回物体模式继续编辑")
            return
        row = layout.row(align=True)
        button(row, "记住 A", "anchor")
        button(row, "A ⇄ B", "swap")
        button(row, "回零", "reset")
        row = layout.row(align=True)
        button(
            row,
            "另存新版本" if sc["os_revision"] else "存为起点",
            "save",
            icon="FILE_TICK",
        )
        row.operator("old_sea.load", text="载入", icon="FILE_FOLDER")
        if ui.tab == "VERSIONS":
            version_panel(layout, sc)
            return
        if ui.tab == "COMPARE":
            compare_panel(layout, sc, ui, _cache)
            return
        if info["locks"]:
            layout.label(
                text="已锁定  " + ", ".join(_region_labels.get(k, k) for k in info["locks"]),
                icon="LOCKED",
            )
        if info["layers"]:
            layers(layout, ctrl, info)
        area = section(layout, "main", "常用控制", False)
        if area:
            for key in list(_spec)[:6]:
                area.prop(
                    ctrl,
                    '["' + PREFIX + key + '"]',
                    slider=True,
                    text=_spec[key]["label"],
                )
        names = {
            "眼眶": "眼眶与眉弓",
            "轮廓": "额头与轮廓",
            "鼻部": "鼻梁与鼻尖",
            "口周": "口周与下唇",
        }
        extra = list(_spec.items())[6:]
        for name in dict.fromkeys(row["section"] for _, row in extra):
            display = names.get(name, name)
            parts = [(k, row) for k, row in extra if row["section"] == name]
            if parts:
                box = section(layout, parts[0][0], display)
                if box:
                    for k, part in parts:
                        box.prop(
                            ctrl,
                            '["' + PREFIX + k + '"]',
                            slider=True,
                            text=part["label"],
                        )
        body = section(layout, "work", "局部造型与保护")
        if body:
            box = selection(body, ui, info["locks"])
            box.prop(ui, "mirror")
            box.prop(ui, "tool", text="")
            fields = {
                "move": ["shift"],
                "inflate": ["amount"],
                "relax": ["strength", "steps"],
                "plane": ["pivot", "axis", "strength"],
                "rotate": ["pivot", "axis", "degrees"],
                "scale": ["pivot", "factor"],
            }
            for prop in fields[ui.tool]:
                box.prop(ui, prop)
            button(box, "添加局部图层", "brush", icon="ADD")
        body = section(layout, "library", "形变库")
        if body:
            if sc.get("os_base") == "gnm":
                body.label(text="限已对应的睑线、上下唇缘")
            body.prop(ui, "region")
            body.operator("old_sea.source", text=ui.source, icon="VIEWZOOM")
            body.prop(ui, "peak")
            body.prop(ui, "reverse")
            button(body, "按选区加入", "target", icon="ADD")
        body = section(layout, "files", "方案与导出")
        if body:
            body.prop(ui, "title", text="")
            if not sc.get("os_base") and (ROOT / "recipes/mix.json").is_file():
                row = body.row(align=True)
                for k, t in [("contour", "锁定"), ("mix", "组合"), ("ear", "左耳")]:
                    button(row, t, "sample", k)
            row = body.row(align=True)
            button(row, "静态 GLB", "glb")
            button(row, "交互页", "desk")
            row = body.row()
            op = row.operator("wm.path_open", text="打开保存位置", icon="FILE_FOLDER")
            op.filepath = ui.status or sc["os_dir"]
        layout.separator()
        button(layout, "创建手雕副本", "sculpt", icon="SCULPTMODE_HLT")


def head_fields(rig):
    lib = rig.model.library
    _targets[:] = [(n, n, " ".join(a) + " / " + " ".join(b)) for n, (a, b) in lib.channels.items()]
    _targets.extend(
        ("raw:" + n, n + "  ·  " + family, "MPFB 2")
        for n, family in zip(lib.names, lib.meta["families"])
    )
    if rig.scene.get("os_base") == "gnm":
        _targets[:] = [item for item in _targets if item[0] in rig.model.transfer.available]
    _regions[:] = [
        (n, _region_labels.get(n, n), n) for n in ["all", *rig.model.surface.definitions]
    ]


def install(rig, folder, resumed=None, origin=None, project=None):
    global _spec, _cache
    _cache = rig
    _spec = rig.model.spec
    body = getattr(rig, "is_body", False)
    if body:
        from . import body_panel

        body_panel.properties(OSSettings, rig, _regions)
        if getattr(rig, "is_form", False):
            from . import form_panel

            form_panel.properties(OSSettings, rig, _regions)
    else:
        head_fields(rig)
    for cls in (
        OSSettings,
        OS_OT_source,
        OS_OT_pick,
        OS_OT_load,
        OS_OT_edit,
        OS_PT_tools,
    ):
        bpy.utils.register_class(cls)
    bpy.types.Scene.os_edit = P.PointerProperty(type=OSSettings)
    bpy.app.handlers.undo_post.append(forget)
    bpy.app.handlers.redo_post.append(forget)
    bpy.app.handlers.save_post.append(saved_working_copy)
    sc = rig.scene
    sc["os_dir"] = str(folder)
    sc.os_edit.version_file = ""
    sc["os_project"] = str(resumed.parent.parent if resumed else project or folder)
    sc["os_origin"] = json.dumps(origin, ensure_ascii=False)
    sc.os_edit.title = rig.state()["name"]
    if rig.scene.get("os_base") == "gnm":
        sc.os_edit.source = "EyeOpen"
    if getattr(rig, "is_form", False):
        form_panel.sync(rig)
        if rig.state().get("motion"):
            sc.os_edit.an_page = "TIME"
    elif body:
        body_panel.sync(rig)
    set_current(sc, resumed)
    context = bpy.context
    context.preferences.use_preferences_save = False
    context.preferences.view.show_splash = False
    pending = sc.objects.get(TEMP)
    if pending:
        rig.face.hide_set(True)
        pending.hide_set(False)
    if context.mode == "OBJECT":
        focus(context, pending or rig.controller)
    clear_mask(context, rig)
    primary = max(spaces(context), key=lambda a: a.width)
    for area in context.screen.areas:
        if area.type == "PROPERTIES":
            area.type = "VIEW_3D"
            break
    for area in spaces(context):
        space = area.spaces.active
        space.show_region_ui = area == primary
        space.show_gizmo = False
        if area != primary:
            space.show_region_header = False
            space.lens = 94.0
            space.region_3d.view_rotation = Vector((1, 0, 0)).to_track_quat("-Z", "Y")
            space.region_3d.view_location = (0, 0, -0.032)
            space.region_3d.view_perspective = "PERSP"
            space.region_3d.view_distance = (
                0.302 * space.lens / 72.0 * max(1.0, area.height / max(1.0, area.width))
            )
        space.show_region_toolbar = False
        space.overlay.show_overlays = False
        space.clip_start = 0.001
        space.clip_end = 100.0
        s = space.shading
        s.type = "SOLID"
        s.light = "STUDIO"
        s.studio_light = "basic.sl" if sc.get("os_soft") else "paint.sl"
        s.color_type = "MATERIAL"
        s.background_type = "VIEWPORT"
        s.background_color = (0.037, 0.048, 0.057)
        s.show_object_outline = False
        s.show_cavity = True
        s.cavity_type = "BOTH"
        s.curvature_ridge_factor = 0.43
        s.curvature_valley_factor = 0.55
        s.cavity_ridge_factor = 0.38
        s.cavity_valley_factor = 1.1
        s.show_specular_highlight = True
    if body:
        sc.os_edit.aux_view = "palm" if rig.state()["pose"] in ("grasp", "probe") else "side"
    select_view(context, sc.get("os_view", "portrait"), orient_only=True)
    if not bpy.app.background:
        context.preferences.view.smooth_view = 0
        viewport.install(rig)
        if viewport.secondary(context) and sc.os_edit.pin_aux:
            viewport.pin(context, sc.os_edit.aux_view)
        if getattr(rig, "is_form", False) and rig.state().get("motion"):
            from . import motion_panel

            motion_panel.centre(rig)
        attempts = 0

        def sidebar():
            nonlocal attempts
            attempts += 1
            window = bpy.context.window_manager.windows[0]
            for area in window.screen.areas:
                if area.type != "VIEW_3D" or not area.spaces.active.show_region_ui:
                    continue
                for region in area.regions:
                    if region.type != "UI":
                        continue
                    if region.active_panel_category == "旧海":
                        return None
                    try:
                        with bpy.context.temp_override(window=window, area=area, region=region):
                            region.active_panel_category = "旧海"
                            region.tag_redraw()
                    except (AttributeError, TypeError, RuntimeError, ValueError):
                        pass
            return 0.42 if attempts < 16 else None

        bpy.app.timers.register(sidebar, first_interval=0.7)
