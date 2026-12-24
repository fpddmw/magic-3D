"""Motion tools in the existing all-body sidebar and its synchronized viewport."""

import json
from math import degrees
from pathlib import Path

import bpy
from bpy import props as P
import numpy as np

from . import motion, motion_sources, motion_contact as contact, motion_controls as controls
from . import motion_fit as fit, motion_exchange as exchange
from .kinematics import ROOT, Skeleton
from .rig import TARGET

PAGES = [
    ("SOURCE", "来源", ""),
    ("BIND", "手脚", ""),
    ("TIME", "节奏", ""),
    ("CONTACT", "接触", ""),
    ("CLOTH", "试穿", ""),
    ("PACK", "交接", ""),
]
ENDPOINTS = [
    ("LeftFoot", "左脚", ""),
    ("RightFoot", "右脚", ""),
    ("LeftHand", "左手", ""),
    ("RightHand", "右手", ""),
]
POINTS = [
    (s + "." + k, side + name, "")
    for s, side in [("Left", "左"), ("Right", "右")]
    for k, name in (("heel", "跟"), ("ball", "前掌"), ("toe", "趾"))
] + [("rod", "杖尾", "")]
TITLES = {k: v for k, v, _ in POINTS}
_cache = {}


def properties(cls):
    cls.__annotations__.update(
        an_page=P.EnumProperty(items=PAGES, name="动画工序"),
        an_kind=P.EnumProperty(
            items=[
                ("accad", "ACCAD", ""),
                ("ual", "UAL", ""),
                ("action", "本地 Action", ""),
                ("bvh", "外部 BVH", ""),
                ("bank", "同架动作库", ""),
            ],
            name="动作来源",
        ),
        an_accad=P.EnumProperty(
            items=[(s, s, "") for s in motion_sources.clips("accad")],
            name="动捕",
            default="B02_WalkToStandT2",
        ),
        an_ual=P.EnumProperty(
            items=[(s, s, "") for s in motion_sources.clips("ual")], name="UAL", default="Walk_Loop"
        ),
        an_action=P.StringProperty(name="Action"),
        an_file=P.StringProperty(name="文件", subtype="FILE_PATH"),
        an_credit=P.StringProperty(name="作者"),
        an_license=P.StringProperty(name="许可"),
        an_unit=P.FloatProperty(name="原单位折米", default=0.01, min=0.000001, max=10, precision=5),
        an_name=P.StringProperty(name="新片名"),
        an_in=P.IntProperty(name="原片起", min=0),
        an_out=P.IntProperty(name="止", min=0),
        an_loop=P.BoolProperty(name="循环"),
        an_speed=P.FloatProperty(name="速度", min=0.1, max=4, default=1),
        an_stride=P.FloatProperty(name="行程倍率", min=0.05, max=3, default=1),
        an_still=P.BoolProperty(name="原地"),
        an_step=P.BoolProperty(name="分姿"),
        an_event=P.StringProperty(name="事件名"),
        an_part=P.EnumProperty(items=POINTS, name="支撑"),
        an_start=P.IntProperty(name="起", min=1, default=1),
        an_end=P.IntProperty(name="止", min=1, default=1),
        an_fk=P.StringProperty(name="骨", default="RightForeArm"),
        an_endbone=P.EnumProperty(items=ENDPOINTS, name="末端", default="RightHand"),
        an_rot=P.FloatVectorProperty(name="轴角 °", precision=2),
        an_offset=P.FloatVectorProperty(name="偏移 mm"),
        an_pole=P.FloatVectorProperty(name="肘膝 mm"),
        an_hold=P.BoolProperty(name="整段等量"),
        an_grip=P.FloatProperty(name="握点升高 mm"),
        an_rod=P.StringProperty(name="试杆网格"),
        an_layer=P.IntProperty(name="修订层", min=1, default=1),
        an_weight=P.FloatProperty(name="权重", min=0, max=1, default=1),
        an_pitch=P.FloatProperty(name="前坡 °", min=-60, max=60),
        an_bank=P.FloatProperty(name="侧坡 °", min=-60, max=60),
        an_rise=P.FloatProperty(name="台阶 mm"),
        an_tread=P.FloatProperty(name="前距 mm"),
        an_level=P.FloatProperty(name="地面 mm"),
        an_fade=P.IntProperty(name="缓入帧", default=4, min=0, max=96),
        an_tilt=P.BoolProperty(name="跟随坡面"),
        an_flat=P.BoolProperty(name="跟掌调平", description="只用于踏稳的脚，脚掌滚动时请关闭"),
        an_index=P.IntProperty(name="记录", default=1, min=1),
        an_pair=P.StringProperty(name="只查配对", description="对象名 / 对象名，留空查可见衣层"),
        an_self=P.BoolProperty(name="含衣层自交"),
        an_skin_self=P.BoolProperty(
            name="含人体自交", description="查真实皮肤表面，不检查相邻共点三角形"
        ),
        an_clothes=P.StringProperty(name="衣层方案", subtype="FILE_PATH", description="可选的衣边、减面与随动 JSON"),
        an_volume=P.IntProperty(
            name="保持体积通道",
            min=0,
            max=24,
            default=0,
            description="仅用于开启保持体积的主体。0 保留普通线性蒙皮。修改动作后重新导出",
        ),
        an_folder=P.StringProperty(name="新交接目录", subtype="DIR_PATH"),
        an_status=P.StringProperty(name="最近一次检查"),
        an_overlay=P.BoolProperty(name="显示轨迹", default=True),
        an_skeleton=P.BoolProperty(name="对照骨架", default=True),
        an_other=P.StringProperty(
            name="对照片", description="留空显示未经修订的原片，或输入同库片名"
        ),
        an_sync=P.StringProperty(name="按事件", description="两片共用的事件名，留空按时长比例"),
    )


def sync(rig, *, reset=True):
    sc = rig.scene
    ui = sc.os_edit
    bank = rig.state().get("motion")
    if not bank:
        if rig.arm and rig.arm.animation_data and rig.arm.animation_data.action:
            ui.an_action = rig.arm.animation_data.action.name
        return
    info = bank["clips"][bank["active"]]
    ui.form_zone = "MOTION"
    ui.an_speed, ui.an_stride, ui.an_still = info["speed"], info["stride"], info["in_place"]
    ui.an_step, ui.an_loop = info["stepped"], info["loop"]
    if reset:
        ui.an_start, ui.an_end = 1, motion.frames(info)
        ui.an_layer = max(1, len(info["layers"]))
        if info["layers"]:
            ui.an_weight = info["layers"][-1]["weight"]
        ui.an_status = ""
        ui.an_index = 1
    _cache.clear()


def spec(ui):
    data = dict(
        slope=ui.an_pitch,
        bank=ui.an_bank,
        level=ui.an_level,
        tilt=ui.an_tilt,
        plant=ui.an_flat,
        fade=ui.an_fade,
    )
    if ui.an_rise:
        data.update(tread=ui.an_tread, rise=ui.an_rise)
    return data


def ui_range(ui, info):
    n, b = motion.frames(info), info["frames"]
    a, e = motion.interval(ui.an_start, ui.an_end, n)
    return [motion.convert_frame(i, n, b) for i in [a, e]]


def record(rig):
    bank = rig.state().get("motion")
    return bank["clips"][bank["active"]] if bank else None


def examine(rig, info):
    sc = rig.scene
    ui = sc.os_edit
    rig.guard()
    sk = Skeleton(rig.arm)
    table = fit.curves(rig, info, sk=sk)
    _, supports = motion.cue(info)
    measures = contact.readout(table, supports, spec(ui))
    if ui.an_other.strip():
        other = rig.state()["motion"]["clips"].get(ui.an_other.strip())
        if not other:
            raise ValueError("请填写同柜中的对照片名")
        keys = motion.evaluate(rig, other, sk, in_place=info["in_place"])
    else:
        other = {**info, "layers": []}
        keys = motion.evaluate(rig, other, sk)
    frame_map = np.rint(np.linspace(0, len(keys) - 1, motion.frames(info))).astype(int)
    event = ui.an_sync.strip()
    if event:

        def pos(x):
            for item in motion.cue(x)[0]:
                if item["name"] == event:
                    return item["frame"]
            raise ValueError("两个动作须有同名事件 · " + event)

        frame_map = np.arange(motion.frames(info)) + pos(other) - pos(info)
    _cache.clear()
    _cache.update(
        track=rig.state()["track"],
        take=info["name"],
        table=table,
        measures=measures,
        keys=keys,
        sk=sk,
        map=frame_map,
        other=ui.an_other or "原片",
    )
    ui.an_status = "已量前进行程与支撑，青色原片，米色现版"


def valid(rig):
    if not _cache:
        return False
    state = json.loads(rig.scene[TARGET])
    if _cache.get("track") != state["track"]:
        return False
    report = _cache.get("fit")
    if report is None:
        return True
    return (
        report["level"] == state["display"]
        and report["clip"] == state.get("motion", {}).get("active")
        and report["objects"] == {k: o.name for k, o in fit.selected(rig).items()}
    )


def centre(rig):
    if not bpy.context.screen or not rig.arm or "Hips" not in rig.arm.pose.bones:
        return
    base = rig.arm.pose.bones["Hips"].matrix.translation.copy()
    base.z = (rig.arm.pose.bones["Head"].matrix.translation.z + 0.16) * 0.5
    for area in bpy.context.screen.areas:
        if area.type == "VIEW_3D":
            area.spaces.active.region_3d.view_location = base


def edit(operator, context, rig, command, arg):
    from . import form_cli

    cmd = command[5:]
    sc = rig.scene
    ui = sc.os_edit
    f = sc.frame_current
    info = record(rig)
    label = ui.label.strip()
    if cmd == "jump":
        sc.frame_set(max(sc.frame_start, min(sc.frame_end, int(arg))))
        return
    if cmd == "centre":
        return centre(rig)
    if cmd == "play":
        bpy.ops.screen.animation_play()
        return
    if cmd == "start" or cmd == "end":
        setattr(ui, "an_" + cmd, f)
        return
    if cmd == "import":
        if ui.an_kind == "bank":
            rig.edit(dict(tool="motion_library", source=bpy.path.abspath(ui.an_file)))
        else:
            op = {
                "tool": "motion_import",
                "kind": ui.an_kind,
                "name": ui.an_name,
                "loop": ui.an_loop,
            }
            if ui.an_kind == "bvh":
                op.update(
                    source=bpy.path.abspath(ui.an_file),
                    author=ui.an_credit,
                    license=ui.an_license,
                    unit=ui.an_unit,
                )
            else:
                op["clip"] = getattr(ui, "an_" + ui.an_kind)
            if ui.an_in:
                op["first"] = ui.an_in
            if ui.an_out:
                op["last"] = ui.an_out
            rig.edit(op)
    elif cmd == "grip":
        rig.edit(dict(tool="motion_grip", object=ui.an_rod, mm=ui.an_grip))
        ui.an_grip = 0
        ui.an_status = "握点已更新，请复测接触"
        _cache.clear()
        return
    elif cmd == "cancel":
        return controls.cancel(rig)
    elif cmd == "handle":
        return controls.begin(rig, ui.an_endbone)
    elif cmd == "apply":
        controls.finish(rig, ui.an_start, ui.an_end, label)
    elif cmd == "collect" or cmd == "discard":
        controls.collect(rig, label, cmd == "discard")
    elif cmd == "use":
        rig.edit(dict(tool="motion_use", name=arg))
    elif cmd == "copy":
        rig.edit(dict(tool="motion_copy", name=ui.an_name))
    elif cmd == "split":
        rig.edit(dict(tool="motion_split", label=label or "静立换重"))
    elif cmd == "stride":
        rig.edit(dict(tool="motion_stride", ratio=ui.an_stride, label=label or "步距与支撑"))
    elif cmd == "time" or cmd == "reset":
        change = cmd == "time"
        target = dict(info, speed=ui.an_speed if change else 1.0)
        rig.edit(
            dict(
                tool="motion_time",
                speed=target["speed"],
                stride=ui.an_stride if change else 1.0,
                in_place=ui.an_still and change,
                stepped=ui.an_step,
                loop=ui.an_loop,
                frame=motion.convert_frame(f, motion.frames(info), motion.frames(target)),
            )
        )
    elif cmd == "mix":
        rig.edit(dict(tool="motion_mix", index=ui.an_layer - 1, weight=ui.an_weight))
    elif cmd in ("fk", "ik"):
        local = cmd == "fk"
        rig.edit(
            dict(
                tool="motion_edit",
                mode=cmd,
                bone=ui.an_fk if local else ui.an_endbone,
                mm=list(ui.an_offset),
                degrees=list(ui.an_rot),
                pole_mm=list(ui.an_pole),
                range=ui_range(ui, info),
                peak=motion.convert_frame(f, motion.frames(info), info["frames"]),
                flat=ui.an_hold,
                label=label or cmd.upper(),
            )
        )
    elif cmd == "layer":
        ui.an_layer = int(arg) + 1
        ui.an_weight = info["layers"][int(arg)]["weight"]
        return
    elif cmd == "measure":
        return examine(rig, info)
    elif cmd in ("event", "remove", "support", "clear", "suggest"):
        events = info["events"][:]
        intervals = info["contacts"][:]
        if cmd == "event":
            events.append(
                dict(
                    frame=motion.convert_frame(f, motion.frames(info), info["frames"]),
                    name=ui.an_event,
                )
            )
        elif cmd == "remove":
            events.pop(int(arg))
        elif cmd == "clear":
            intervals.pop(int(arg))
        elif cmd == "suggest":
            controls.current(rig)
            intervals = contact.detect(fit.curves(rig, info), rig.state()["motion"]["fps"])
        else:
            a, b = ui_range(ui, info)
            intervals.append(dict(part=ui.an_part, start=a, end=b))
        rig.edit(dict(tool="motion_events", events=events, contacts=intervals))
    elif cmd in ("ground", "surface"):
        rig.edit(
            dict(
                tool="motion_" + cmd,
                label=label or ("支点" if cmd == "ground" else "实面"),
                **spec(ui),
            )
        )
    elif cmd == "toggle":
        if arg.startswith("fabric."):
            rig.edit(
                dict(tool="visible", piece=arg[7:], visible=dict(fit.parts(rig))[arg].hide_render)
            )
        else:
            obj = dict(fit.parts(rig))[arg]
            obj.hide_render = not obj.hide_render
            obj.hide_set(obj.hide_render)
        _cache.clear()
        ui.an_status = ""
        return
    elif cmd == "fit":
        pair = [s.strip() for s in ui.an_pair.split("/")] if ui.an_pair.strip() else None
        if pair and len(pair) != 2:
            raise ValueError("请填写两件的编号，中间用 / 分开")
        frames = form_cli.parse_frames(ui.inspect_range or str(f), sc)
        selfs = [k for k in fit.visible(rig) if k.startswith("fabric.")] if ui.an_self else []
        if ui.an_skin_self:
            selfs.append("skin")
        report = fit.inspect(
            rig, frames, pairs=[pair] if pair else None, plane=spec(ui), allow_self=selfs
        )
        _cache.clear()
        _cache.update(track=rig.state()["track"], fit=report)
        ui.an_status = f"已查 {len(frames)} 帧 · 最多 {report['peak']} 对交面"
        if report["worst"]:
            sc.frame_set(report["worst"])
        return
    elif cmd == "publish":
        if not ui.an_folder.strip():
            raise ValueError("先填一个新目录")
        path = Path(bpy.path.abspath(ui.an_folder))
        export(rig, path, volume=ui.an_volume, outfit=bpy.path.abspath(ui.an_clothes) if ui.an_clothes.strip() else None)
        ui.an_status = "已交接至 " + path.name
        return
    else:
        raise ValueError("未识别的动画操作 · " + cmd)
    sync(rig, reset=cmd not in ("mix", "support", "clear", "event", "remove", "suggest"))
    if cmd in ("use", "import", "time", "stride", "reset"):
        centre(rig)
    if cmd in ("ik", "apply", "surface", "ground", "stride"):
        data = record(rig)["layers"][-1]["op"]
        report = data.get("report", data)
        ui.an_status = f"最大未达 {report.get('unreachable_mm', 0):.2f} mm"
        if report.get("lifted"):
            ui.an_status += f" · 杖脱开 {len(report['lifted'])} 帧"


def export(rig, path, volume=0, outfit=None):
    clothes = json.loads(Path(outfit).read_text(encoding="utf8")) if outfit else None
    exchange.package(rig, path, volume=volume, clothes=clothes)
    exchange.write_library(rig, path / "layers.motion.json")
    if valid(rig) and _cache.get("fit"):
        (path / "fit.json").write_text(json.dumps(_cache["fit"], ensure_ascii=False, indent=1))


def draw(layout, context, state):
    from .panel import button, section
    from . import form

    sc = context.scene
    ui = sc.os_edit
    rig = form.FormRig(sc)
    if not rig.arm:
        layout.label(text="需先挂载人形骨架", icon="ARMATURE_DATA")
        return
    bank = state.get("motion")
    box = layout.box()

    def btn(where, title, cmd, arg="", active=False, icon="NONE"):
        return button(where, title, "anim_" + cmd, arg, active, icon)

    if controls.handles(rig):
        box.label(text="G 移动 · R 旋转 · 球柄引导膝肘")
        row = box.row(align=True)
        row.prop(ui, "an_start")
        row.prop(ui, "an_end")
        row = box.row(align=True)
        btn(row, "收回到 FK", "apply", icon="CHECKMARK")
        btn(row, "放弃", "cancel")
        return
    page = ui.an_page if bank else "SOURCE"
    if bank:
        info = bank["clips"][bank["active"]]
        frame = sc.frame_current
        row = box.row(align=True)
        btn(row, "", "jump", frame - 1, icon="TRIA_LEFT")
        row.prop(sc, "frame_current", text="")
        btn(row, "", "jump", frame + 1, icon="TRIA_RIGHT")
        btn(row, "", "play", icon="PAUSE" if context.screen.is_animation_playing else "PLAY")
        btn(row, "居中", "centre")
        box.label(
            text=f"{info['name']}    {frame} / {motion.frames(info)}    {bank['fps']:g} fps",
            icon="ACTION",
        )
        grid = box.grid_flow(columns=2, align=True)
        for name in bank["clips"]:
            btn(grid, name, "use", name, info["name"] == name)
        if ui.an_status:
            box.label(text=ui.an_status)
        row = layout.row(align=True)
        for k, v, _ in PAGES[:3]:
            row.prop_enum(ui, "an_page", k, text=v)
        row = layout.row(align=True)
        for k, v, _ in PAGES[3:]:
            row.prop_enum(ui, "an_page", k, text=v)
    if page == "SOURCE":
        layout.prop(ui, "an_kind")
        if ui.an_kind == "action":
            layout.prop_search(ui, "an_action", bpy.data, "actions")
        elif ui.an_kind in ("accad", "ual"):
            layout.prop(ui, "an_" + ui.an_kind, text="")
        else:
            layout.prop(ui, "an_file", text="")
            if ui.an_kind == "bvh":
                for k in ("an_credit", "an_license", "an_unit"):
                    layout.prop(ui, k)
        if ui.an_kind != "bank":
            row = layout.row(align=True)
            row.prop(ui, "an_in")
            row.prop(ui, "an_out")
            layout.label(text="0 表示从首帧或到尾帧")
            layout.prop(ui, "an_name")
            layout.prop(ui, "an_loop")
        row = layout.row(align=True)
        btn(row, "登记片段", "import", icon="IMPORT")
        if bank:
            btn(row, "复制现片", "copy", icon="DUPLICATE")
        if bank:
            src = info["source"]
            box = layout.box()
            box.label(text=str(src.get("author", ""))[:42])
            box.label(text=str(src.get("license", ""))[:42])
            box.label(
                text=f"{src.get('kind', '')}   {src.get('first', '')} – {src.get('last', '')}   {src.get('fps', '')} fps"
            )
            box.label(text=str(src.get("sha256", ""))[:22])
            box.label(text="静止骨架 " + bank["binding"][:14])
        return
    if page in ("BIND", "TIME", "CONTACT"):
        row = layout.row(align=True)
        row.prop(ui, "an_start")
        btn(row, "取", "start")
        row.prop(ui, "an_end")
        btn(row, "取", "end")
        layout.prop(ui, "label", text="层名")
    if page == "BIND":
        layout.prop(ui, "an_endbone")
        btn(layout, "对齐 IK 控制柄", "handle", icon="EMPTY_AXIS")
        layout.prop_search(ui, "an_fk", rig.arm.data, "bones")
        for name in ("an_rot", "an_offset", "an_pole", "an_hold"):
            layout.prop(ui, name)
        row = layout.row(align=True)
        btn(row, "局部 FK", "fk")
        btn(row, "世界 IK", "ik")
        box = layout.box()
        box.prop_search(ui, "an_rod", sc, "objects")
        box.prop(ui, "an_grip")
        btn(box, "保持当帧 · 挂杆或换握高", "grip")
        body = section(layout, "an_native", "已在原生曲线中编辑")
        if body:
            body.label(text="只收骨四元数和位移 · 回到物体模式")
            btn(body, "原生曲线收成一层", "collect")
            btn(body, "放弃未收的曲线编辑", "discard")
    elif page == "TIME":
        row = layout.row(align=True)
        row.prop(ui, "an_speed")
        row.prop(ui, "an_stride")
        row = layout.row(align=True)
        for k in ("an_still", "an_step", "an_loop"):
            row.prop(ui, k)
        row = layout.row(align=True)
        btn(row, "应用", "time")
        btn(row, "回母片时长", "reset")
        btn(layout, "静立 · 原根的换重交给髋", "split")
        btn(layout, "按倍率重排步距和支撑 · 收成一层", "stride")
        row = layout.row(align=True)
        row.prop(ui, "an_event", text="")
        btn(row, "标本帧", "event", icon="ADD")
        for i, e in enumerate(motion.cue(info)[0]):
            row = layout.row(align=True)
            btn(row, f"{e['frame']}    {e['name']}", "jump", e["frame"])
            btn(row, "", "remove", i, icon="X")
    elif page == "CONTACT":
        row = layout.row(align=True)
        row.prop(ui, "an_part", text="")
        btn(row, "标区间", "support", icon="ADD")
        if not info["contacts"]:
            btn(layout, "按慢速近地给出候选", "suggest")
        for i, p in enumerate(motion.cue(info)[1]):
            row = layout.row(align=True)
            btn(row, TITLES[p["part"]] + "   " + str(p["start"]), "jump", p["start"])
            btn(row, "至  " + str(p["end"]), "jump", p["end"])
            btn(row, "", "clear", i, icon="X")
            if valid(rig) and "measures" in _cache:
                r = _cache["measures"][i]
                a, b = r["gap_mm"]
                layout.label(text=f"漂 {r['drift_mm']:.2f} · 高 {a:.1f} 至 {b:.1f} mm")
        for a, b in (
            ("an_pitch", "an_bank"),
            ("an_tread", "an_rise"),
            ("an_level", "an_fade"),
            ("an_tilt", "an_flat"),
        ):
            row = layout.row(align=True)
            row.prop(ui, a)
            row.prop(ui, b)
        row = layout.row(align=True)
        btn(row, "修支点", "ground")
        btn(row, "实面贴地", "surface")
    elif page == "CLOTH":
        for key, ob in fit.parts(rig):
            if key == "skin" or key.startswith(("eye.", "hair.")):
                continue
            btn(
                layout,
                key,
                "toggle",
                key,
                not ob.hide_render,
                "HIDE_ON" if ob.hide_render else "HIDE_OFF",
            )
        layout.prop(ui, "inspect_range", placeholder="留空取本帧，或填 1,4:30:2")
        layout.prop(ui, "an_pair", placeholder="例如 skin / rod")
        layout.prop(ui, "an_skin_self")
        layout.prop(ui, "an_self")
        btn(layout, "查实面并定位", "fit", icon="VIEWZOOM")
        if valid(rig) and _cache.get("fit"):
            r = _cache["fit"]
            if r["first"]:
                row = layout.row(align=True)
                for k, v in (("first", "初交"), ("worst", "最多"), ("last", "末交")):
                    btn(row, v + " " + str(r[k]), "jump", r[k])
            sample = next((s for s in r["samples"] if s["frame"] == frame), None)
            if sample:
                for site in sample["sites"][:5]:
                    layout.label(text=" × ".join(site["parts"]) + f"    {site['pairs']} 对")
                for k in ("Left", "Right", "rod"):
                    if k in sample["floor"]:
                        layout.label(text=f"{k}   {sample['floor'][k]['mm']:.2f} mm")
    elif page == "PACK":
        layout.label(text="全库前进轨 · 可见蒙皮 · 当前细分级")
        layout.label(text="版本页保存完整工程和父子关系")
        layout.prop(ui, "an_clothes")
        layout.prop(ui, "an_volume")
        layout.prop(ui, "an_folder", text="")
        btn(layout, "交出 GLB、事件和编辑层", "publish", icon="EXPORT")
    if page in ("BIND", "TIME", "CONTACT"):
        box = layout.box()
        box.prop(ui, "an_other", placeholder="留空对照原片")
        box.prop(ui, "an_sync", placeholder="留空按时长")
        btn(box, "测前进轨迹 · 对照", "measure")
        row = box.row(align=True)
        row.prop(ui, "an_overlay")
        row.prop(ui, "an_skeleton")
        if info["layers"]:
            box = layout.box()
            for i, item in enumerate(info["layers"]):
                btn(
                    box,
                    f"{i + 1}   {item['name']}    {item['weight']:.2f}",
                    "layer",
                    i,
                    ui.an_layer == i + 1,
                )
            row = box.row(align=True)
            row.prop(ui, "an_weight", slider=True)
            btn(row, "应用", "mix")


def overlay(ctx, rig, fs, width):
    from bpy_extras.view3d_utils import location_3d_to_region_2d
    from .viewport import primitive, label
    from mathutils import Vector

    ui = rig.scene.os_edit
    if not valid(rig):
        return

    def xy(p):
        return location_3d_to_region_2d(ctx.region, ctx.region_data, Vector(p))

    def lines(segments, tint):
        pts = []
        for a, b in segments:
            u, v = xy(a), xy(b)
            if u is not None and v is not None:
                pts.extend((u, v))
        primitive(pts, tint)

    f = rig.scene.frame_current - 1
    if _cache.get("fit") and ui.an_page == "CLOTH":
        for rec in _cache["fit"]["samples"]:
            if rec["frame"] != f + 1:
                continue
            for site in rec["sites"][:50]:
                p = xy(np.array(site["at"]) * 0.001)
                if p is not None:
                    primitive(
                        [(p.x - 6, p.y), (p.x + 6, p.y), (p.x, p.y - 6), (p.x, p.y + 6)],
                        (1, 0.22, 0.1, 1),
                    )
        return
    if "table" not in _cache:
        return
    tab = _cache["table"]
    if not 0 <= f < len(tab[ROOT]):
        return
    cyan = (0.15, 0.93, 0.86, 0.85)
    amber = (1, 0.8, 0.4, 0.94)
    if ui.an_skeleton:
        sk = _cache["sk"]
        g = int(_cache["map"][f])
        if 0 <= g < len(_cache["keys"]):
            pose = sk.frame(_cache["keys"][g])
            lines([(pose.pos[p], pose.pos[n]) for n, p in sk.parent.items() if p], cyan)
            lines([(b.head, b.tail) for b in rig.arm.pose.bones], amber)
    if not ui.an_overlay:
        return
    for k, col in (
        (ROOT, amber),
        ("Left.ball", cyan),
        ("Right.ball", (0.82, 0.51, 1, 0.9)),
        ("rod", (0.9, 0.42, 0.23, 0.9)),
    ):
        if k == "rod" and (not contact.rod(rig) or contact.rod(rig).hide_get()):
            continue
        if k in tab:
            lines(zip(tab[k][:-1], tab[k][1:]), col)
    hi = tab["Hips"][f]
    lines([(hi, (hi[0], hi[1], 0.0))], cyan)
    if width < 300:
        return
    step = (width - 50) / max(1, len(tab[ROOT]) - 1)
    for k, col in (("speed", amber), ("yaw", cyan)):
        v = tab[k]
        v = (v - v.min()) / max(1.0e-6, np.ptp(v))
        primitive(
            [(20 + i * step, 60 + v[i] * 38.0) for i in range(len(v))], col, "LINE_STRIP"
        ) if len(v) > 1 else None
    primitive([(20 + f * step, 54), (20 + f * step, 105)], (0.98, 0.98, 1.0, 1))
    label(
        20,
        35,
        f"行程 {tab['distance'][f]:.2f} m   速 {tab['speed'][f]:.2f} m/s   向 {degrees(tab['yaw'][f]):.1f}°",
        fs,
        amber,
    )
    a, b, h = tab["hip_local"][f] * 1000
    label(20, 112, f"髋相对根   {a:.0f}   {b:.0f}   {h:.0f} mm   ·   {_cache['other']}", fs, cyan)
