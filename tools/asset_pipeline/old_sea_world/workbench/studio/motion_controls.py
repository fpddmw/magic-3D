"""Temporary viewport manipulators, separate from exported deform bones."""

import json
import math

import bpy

from . import motion
from .kinematics import LIMBS, rot_vector


def handles(rig):
    return {ob[motion.TAG]: ob for ob in rig.scene.objects if ob.get(motion.TAG)}


def current(rig):
    bank = rig.state().get("motion")
    if not bank:
        raise ValueError("请先选择片段")
    info = bank["clips"][bank["active"]]
    if info["speed"] != 1 or info["stride"] != 1 or info["in_place"]:
        raise ValueError("请先恢复原速、原行程和前进模式，再按母片编辑")
    return info


def begin(rig, bone):
    rig.guard()
    info = current(rig)
    if bone not in LIMBS:
        raise ValueError("只可为手脚设置末端手柄")
    sc = rig.scene
    mid = LIMBS[bone][1]
    panel_state = {}
    for area in bpy.context.screen.areas if bpy.context.screen else []:
        if area.type != "VIEW_3D":
            continue
        space = area.spaces.active
        props = {
            "show_gizmo": True,
            "show_object_viewport_armature": False,
            "show_object_viewport_light": False,
            "show_object_viewport_camera": False,
            "show_object_viewport_empty": True,
        }
        overlay = {
            "show_overlays": True,
            "show_extras": True,
            "show_cursor": False,
            "show_relationship_lines": False,
            "show_text": False,
            "show_floor": False,
            "show_axis_x": False,
            "show_axis_y": False,
        }
        saved = []
        for settings, changes in ((space, props), (space.overlay, overlay)):
            saved.append({k: getattr(settings, k) for k in changes if hasattr(settings, k)})
            for k in saved[-1]:
                setattr(settings, k, changes[k])
        panel_state[str(area.as_pointer())] = saved
    for ob in list(bpy.context.selected_objects):
        ob.select_set(False)
    try:
        for label, part, style in [("pole", mid, "SPHERE"), ("end", bone, "ARROWS")]:
            obj = bpy.data.objects.new("IK · " + part, None)
            sc.collection.objects.link(obj)
            obj[motion.TAG] = label
            obj["joint"] = bone
            obj["start"] = sc.frame_current
            obj["take"] = info["name"]
            obj["layout"] = json.dumps(panel_state)
            obj.empty_display_type = style
            obj.empty_display_size = 0.12 if label == "end" else 0.047
            obj.color = (0.18, 0.86, 0.7, 1)
            obj.show_in_front = True
            obj.hide_render = True
            obj.rotation_mode = "QUATERNION"
            obj.lock_scale = (True, True, True)
            obj.lock_rotation = (label == "pole",) * 3
            obj.matrix_world = rig.arm.pose.bones[part].matrix.copy()
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        bpy.context.view_layer.update()
    except Exception:
        cancel(rig)
        raise


def cancel(rig):
    layout = {}
    for ob in handles(rig).values():
        layout = json.loads(ob.get("layout", "{}"))
        bpy.data.objects.remove(ob, do_unlink=True)
    for area in bpy.context.screen.areas if bpy.context.screen else []:
        key = str(area.as_pointer())
        if area.type == "VIEW_3D" and key in layout:
            space = area.spaces.active
            for settings, values in zip((space, space.overlay), layout[key]):
                for k, v in values.items():
                    setattr(settings, k, v)
    bpy.context.view_layer.objects.active = rig.controller


def finish(rig, start, end, name):
    info = current(rig)
    objs = handles(rig)
    if set(objs) != {"pole", "end"}:
        raise ValueError("手柄缺失，请取消后重新对齐")
    tip, pole = objs["end"], objs["pole"]
    bone = tip["joint"]
    frame = rig.scene.frame_current
    if frame != tip["start"] or not 1 <= start <= frame <= end <= info["frames"]:
        raise ValueError(f"请回到第 {tip['start']} 帧，并确保位于笔画区间内")
    bpy.context.view_layer.update()
    a = rig.arm.pose.bones[bone].matrix
    b = rig.arm.pose.bones[LIMBS[bone][1]].matrix
    offset = tip.matrix_world.translation - a.translation
    aim = rot_vector(tip.matrix_world.to_quaternion() @ a.to_quaternion().inverted())
    move = pole.matrix_world.translation - b.translation
    op = dict(
        tool="motion_edit",
        mode="ik",
        range=[start, end],
        peak=frame,
        bone=bone,
        label=name or bone + " 定位",
        mm=list(offset * 1000),
        pole_mm=list(move * 1000),
        degrees=list(aim * (180 / math.pi)),
    )
    cancel(rig)
    rig.edit(op)
    return op


def collect(rig, label, discard=False):
    """Read native Blender Graph Editor changes, or recover from the untouched bank."""
    if bpy.context.mode != "OBJECT" or handles(rig):
        raise ValueError("请先退出姿势模式并收回控制柄")
    info = current(rig)
    sc = rig.scene
    frame = sc.frame_current
    state = rig.state()
    sk, bank = motion.init(rig, state)
    action = rig.arm.animation_data.action
    if not action or action.get("os_working_take") != info["name"]:
        raise ValueError("请切回工作台生成的 Action")
    if sk.stamp != bank["binding"]:
        raise ValueError("静止骨架已变")
    if not discard:
        new = sk.read(action, range(1, info["frames"] + 1))
        active = bank["clips"][info["name"]]
        base = motion.combine(rig, info)
        motion.offset(
            rig, active, label or "曲线编辑", base, new, op=dict(tool="native", frame=frame)
        )
    motion.activate(rig, state, sk, info["name"], frame)
    rig.guard()
