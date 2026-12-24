"""Motion bank inside a FormRig. The working Action is disposable; the editable
source and each additive correction live with the existing form revision."""

import copy
import re
from math import isfinite

import bpy
import numpy as np
from mathutils import Vector as V, Quaternion as Q

from . import deformation, form, history, motion_sources
from .kinematics import (
    Skeleton,
    LIMBS,
    ROOT,
    axis,
    clean,
    interval,
    retime,
    rot_vector,
    smooth,
    write_action,
)
from .model import stable
from .rig import TARGET

BEFORE = "os_motion_origin"
FORMAT = "old-sea/motion-1"
PREFIX = "OS · "
TAG = "os_motion_handle"


def valid(text):
    name = str(text).strip()
    if not name or len(name.encode()) > 52 or not re.fullmatch(r"[\w. \-]+", name):
        raise ValueError("动作名限 52 字节，可用字母、汉字、数字、点、空格和横线")
    return name


def init(rig, state):
    sk = Skeleton(rig.arm)
    anim = rig.arm.animation_data_create()
    if anim.nla_tracks or anim.drivers or any(p.constraints for p in rig.arm.pose.bones):
        raise ValueError("请在独立副本将骨约束、NLA 与驱动器烘焙到单一 Action")
    if "motion" not in state:
        state["motion"] = {
            "format": FORMAT,
            "binding": sk.stamp,
            "origin_track": state["track"],
            "fps": rig.scene.render.fps / rig.scene.render.fps_base,
            "clips": {},
            "active": None,
        }
    return sk, state["motion"]


def check(rig, s):
    bank = s["motion"]
    if bank["format"] != FORMAT or bank["binding"] != deformation.binding(rig.arm):
        raise ValueError("动作库与静止骨架不符")
    if abs(bank["fps"] - rig.scene.render.fps / rig.scene.render.fps_base) > 1.0e-5:
        raise ValueError("帧率已变，请恢复后用动作变速")
    if any(o.get(TAG) for o in rig.scene.objects):
        raise ValueError("请先收回 IK 控制柄或取消本次调整")
    clips = bank["clips"]
    if bank["active"] not in clips:
        raise ValueError("动作库没有当前片段")
    for record in clips.values():
        for layer in [record, *record["layers"]]:
            code = layer["data"]
            blob = rig.controller.get(form.LAYER + code[:32])
            if not blob or history.digest(blob.encode()) != code:
                raise ValueError("动作数据损坏 · " + layer["name"])
    anim = rig.arm.animation_data
    if anim.drivers or anim.nla_tracks or any(b.constraints for b in rig.arm.pose.bones):
        raise ValueError("工作动作上有外加约束，需要单独烘焙")


def timing(n, events, contacts):
    ev, fixed = [], []
    for entry in events:
        frame, _ = interval(entry["frame"], entry["frame"], n)
        label = valid(entry["name"])
        ev.append({"name": label, "frame": frame})
    if len(set(e["name"] for e in ev)) != len(ev):
        raise ValueError("同一片段内事件名须唯一")
    for entry in contacts:
        first, last = interval(entry["start"], entry["end"], n)
        key = entry["part"]
        if key not in (
            "rod",
            *[s + "." + p for s in ("Left", "Right") for p in ("heel", "ball", "toe")],
        ):
            raise ValueError("未知接触点 · " + key)
        if any(c["part"] == key and c["start"] <= last and first <= c["end"] for c in fixed):
            raise ValueError("同一接触点的支持区间不能重叠")
        fixed.append(dict(part=key, start=first, end=last))
    return sorted(ev, key=lambda e: e["frame"]), sorted(fixed, key=lambda e: e["start"])


def add(
    rig,
    bank,
    name,
    raw,
    source,
    *,
    events=(),
    contacts=(),
    loop=False,
    group="body",
    note="",
    stepped=False,
    prop=None,
):
    name = valid(name)
    if name in bank["clips"]:
        raise ValueError("已有同名动作，请先另存为新片段 · " + name)
    k = clean(raw)
    if k.shape[1] != len(rig.arm.data.bones):
        raise ValueError("动作与骨架点数不同")
    events, contacts = timing(len(k), events, contacts)
    info = {
        "name": name,
        "frames": len(k),
        "source": source,
        "layers": [],
        "speed": 1.0,
        "stride": 1.0,
        "in_place": False,
        "events": events,
        "contacts": contacts,
        "group": group,
        "loop": bool(loop),
        "note": note,
        "stepped": stepped,
    }
    if prop is not None:
        info["prop"] = prop
    form.store_layer(rig.controller, info, {"keys": k.astype("<f4")})
    bank["clips"][name] = info
    return info


def frames(info):
    n = info["frames"]
    return max(1 if n == 1 else 2, 1 + round((n - 1) / info["speed"]))


def convert_frame(old, n0, n1):
    return 1 + round((old - 1) * (n1 - 1) / max(1, n0 - 1))


def cue(info):
    """Events are kept in authoritative source frames; timing changes never accumulate."""
    n0, n1 = info["frames"], frames(info)

    def change(entries, fields):
        return [{**item, **{f: convert_frame(item[f], n0, n1) for f in fields}} for item in entries]

    return change(info["events"], ("frame",)), change(info["contacts"], ("start", "end"))


def offset(rig, info, name, base, target, *, op=None, weight=1.0):
    """Store only changed joints as local angle vectors and translations."""
    a, b = clean(base), clean(target)
    if a.shape != b.shape or len(a) != info["frames"]:
        raise ValueError("修订层须对应母片原帧")
    if not 0 <= weight <= 1:
        raise ValueError("层权重应在 0 到 1")
    indices = np.flatnonzero(np.any(np.abs(a - b) > 1.0e-7, axis=(0, 2)))
    diff = np.zeros((len(a), len(indices), 6), dtype="<f4")
    for i in range(len(a)):
        for j, h in enumerate(indices):
            diff[i, j, :3] = rot_vector(Q(a[i, h, :4]).inverted() @ Q(b[i, h, :4]))
    diff[:, :, 3:] = b[:, indices, 4:] - a[:, indices, 4:]
    layer = dict(name=str(name).strip() or "动作修订", weight=weight, op=op or {"kind": "brush"})
    form.store_layer(rig.controller, layer, {"indices": indices.astype("<i4"), "correction": diff})
    info["layers"].append(layer)
    return layer


def combine(rig, info):
    keys = form.payload(rig.controller, info)["keys"].astype(float)
    for layer in info["layers"]:
        wt = layer["weight"]
        if wt == 0:
            continue
        stored = form.payload(rig.controller, layer)
        ids = stored["indices"]
        change = stored["correction"] * wt
        keys[:, ids, 4:] += change[:, :, 3:]
        for i, j in zip(*np.nonzero(np.linalg.norm(change[:, :, :3], axis=2) > 1.0e-8)):
            q = keys[i, ids[j], :4]
            q[:] = (Q(q) @ axis(change[i, j, :3])).normalized()
    return clean(keys)


def evaluate(rig, info, sk=None, *, in_place=None):
    k = combine(rig, info)
    sk = sk or Skeleton(rig.arm)
    root = sk.i[ROOT]
    factor = info["stride"]
    still = info["in_place"] if in_place is None else in_place
    if still or factor != 1:
        basis = sk.r[ROOT]
        origin = basis @ V(k[0, root, 4:])
        for row in k:
            v = basis @ V(row[root, 4:])
            v.x, v.y = [0.0 if still else origin[j] + factor * (v[j] - origin[j]) for j in (0, 1)]
            row[root, 4:] = basis.inverted() @ v
    return retime(k, frames(info))


def activate(rig, state, sk, name, frame=1):
    sc, arm = rig.scene, rig.arm
    bank = state["motion"]
    if name not in bank["clips"]:
        raise ValueError("找不到要切换的片段 · " + name)
    info = bank["clips"][name]
    k = evaluate(rig, info, sk)
    events, contacts = cue(info)
    action = write_action(sk, k, PREFIX + name, events, stepped=info["stepped"])
    old = arm.animation_data.action
    oldframe = sc.frame_current
    preview = sc.use_preview_range
    limits = sc.frame_start, sc.frame_end
    old_s = sc[TARGET]
    try:
        if old and not bank["active"]:
            rig.controller[BEFORE] = old
        for pb in arm.pose.bones:
            pb.rotation_mode = "QUATERNION"
            pb.matrix_basis = __import__("mathutils").Matrix.Identity(4)
        arm.animation_data.action = action
        arm.animation_data.action_slot = action.slots[0]
        bank["active"] = name
        sc.use_preview_range = False
        sc.frame_start, sc.frame_end = 1, len(k)
        arm.data.pose_position = "POSE"
        sc.frame_set(max(1, min(len(k), int(frame))))
        bpy.context.view_layer.update()
        state.update(track=deformation.action_key(arm), pose=name, frame=sc.frame_current)
        sc[TARGET] = stable(state)
        rig.refresh()
    except Exception:
        sc[TARGET] = old_s
        arm.animation_data.action = old
        sc.frame_start, sc.frame_end = limits
        sc.use_preview_range = preview
        sc.frame_set(oldframe)
        if action.users == 0:
            bpy.data.actions.remove(action)
        raise
    if old and old.users == 0 and old.get("os_working_take"):
        bpy.data.actions.remove(old)
    for mark in list(sc.timeline_markers):
        if mark.name.startswith(PREFIX):
            sc.timeline_markers.remove(mark)
    for e in events:
        sc.timeline_markers.new(PREFIX + e["name"], frame=e["frame"])
    action["os_working_take"] = name
    action.name = PREFIX + name
    return action


def author(rig, objects, current, frame=1):
    """Batch publishing hook for authored clips. All data use the same revision path."""
    rig.guard()
    state = rig.state()
    sk, bank = init(rig, state)
    for spec in objects:
        data = dict(spec)
        layers = data.pop("edits", [])
        info = add(rig, bank, **data)
        for edit in layers:
            offset(rig, info, **edit)
    return activate(rig, state, sk, current, frame)


def paint(sk, raw, op):
    """Local FK brush or world-space endpoint edit. Values in mm and degrees."""
    selected = op["bone"]
    if selected not in sk.i:
        raise ValueError("目标骨未映射 · " + selected)
    a, b = interval(*op["range"], len(raw))
    center = int(op.get("peak", (a + b) // 2))
    if not a <= center <= b:
        raise ValueError("峰值应在片段内")
    change = V(op.get("mm", (0, 0, 0))) * 0.001
    rotation = V(op.get("degrees", (0, 0, 0))) * np.pi / 180.0
    if op.get("mode") == "ik" and selected not in LIMBS:
        raise ValueError("需要选择手或脚")
    result = raw.copy()
    miss = 0.0
    for i in range(a - 1, b):
        w = (
            1.0
            if op.get("flat")
            else min(smooth(a - 1, center, i + 1), smooth(b + 1, center, i + 1))
        )
        if op.get("mode") == "ik":
            f = sk.frame(result[i])
            goal = f.pos[selected] + change * w
            pole = f.pos[LIMBS[selected][1]] + V(op.get("pole_mm", (0, 0, 0))) * (0.001 * w)
            aim = axis(rotation * w) @ f.q[selected]
            if op.get("target_mm") is not None:
                goal = f.pos[selected].lerp(V(op["target_mm"]) * 0.001, w)
            miss = max(miss, f.solve(selected, goal, pole, aim))
        else:
            idx = sk.i[selected]
            result[i, idx, :4] = Q(result[i, idx, :4]) @ axis(rotation * w)
            if change.length > 1.0e-7 and selected not in (ROOT, "Hips"):
                raise ValueError("只允许根与髋做局部平移，其余骨请使用 IK")
            result[i, idx, 4:] += change * w
    return clean(result), miss * 1000


def edit(rig, op):
    """Common Blender panel and --operations entry. No duplicate scene or version store."""
    state = rig.state()
    sk, bank = init(rig, state)
    cmd = op["tool"]
    key = bank.get("active")
    if cmd == "motion_library":
        from . import motion_exchange as exchange

        return exchange.read_library(rig, op["source"], op.get("frame", 1), op.get("clips"))
    if cmd == "motion_grip":
        from . import motion_contact as contact

        obj = rig.scene.objects.get(op["object"]) if op.get("object") else contact.rod(rig)
        shift = float(op.get("mm", 0))
        if not isfinite(shift):
            raise ValueError("握点偏移无效")
        result = contact.attach(rig, obj, grip_shift=shift)
        state.setdefault("mounts", []).append(
            dict(
                object=obj.name,
                frame=rig.scene.frame_current,
                clip=key,
                shift_mm=shift,
                socket=result,
            )
        )
        if not key:
            state.pop("motion", None)
        state["show"] = form.attachment_groups(rig.scene)
        rig.scene[TARGET] = stable(state)
        rig.refresh()
        return result
    if cmd == "motion_import":
        k, source = motion_sources.sample(sk, op, rig.scene)
        source["binding"] = sk.stamp
        key = valid(op.get("name") or op.get("clip") or "原片")
        add(
            rig,
            bank,
            key,
            k,
            source,
            events=op.get("events", []),
            contacts=op.get("contacts", []),
            loop=op.get("loop", False),
            note=op.get("note", ""),
        )
    elif cmd == "motion_use":
        key = op["name"]
    else:
        if not key:
            raise ValueError("请先登记一个片段")
        info = bank["clips"][key]
        if cmd == "motion_time":
            speed = float(op.get("speed", info["speed"]))
            stride = float(op.get("stride", info["stride"]))
            if not 0.1 <= speed <= 4 or not 0.05 <= stride <= 3:
                raise ValueError("速率范围 0.1 到 4，行程倍率 0.05 到 3")
            info.update(
                speed=speed,
                stride=stride,
                in_place=bool(op.get("in_place", info["in_place"])),
                stepped=bool(op.get("stepped", info["stepped"])),
                loop=bool(op.get("loop", info["loop"])),
            )
        elif cmd == "motion_split":
            if [n for n, p in sk.parent.items() if p == ROOT] != ["Hips"] or sk.arm.data.bones[
                ROOT
            ].use_deform:
                raise ValueError("须为单髋子级且不参与蒙皮的场地根")
            base = combine(rig, info)
            target = base.copy()
            for row in target:
                f = sk.frame(row)
                point, rotation = f.pos["Hips"].copy(), f.q["Hips"].copy()
                f.set_rotation(ROOT, sk.r[ROOT])
                f.set_position(ROOT, sk.t[ROOT])
                f.set_position("Hips", point)
                f.set_rotation("Hips", rotation)
            offset(rig, info, op.get("label", "原地换重交给髋"), base, target, op=dict(tool=cmd))
        elif cmd == "motion_copy":
            key = valid(op["name"])
            if key in bank["clips"]:
                raise ValueError("片段已存在")
            bank["clips"][key] = {**copy.deepcopy(info), "name": key}
        elif cmd == "motion_mix":
            idx, wt = int(op["index"]), float(op["weight"])
            if not 0 <= idx < len(info["layers"]) or not 0 <= wt <= 1:
                raise ValueError("修订层或权重无效")
            info["layers"][idx]["weight"] = wt
        elif cmd == "motion_events":
            info["events"], info["contacts"] = timing(
                info["frames"],
                op.get("events", info["events"]),
                op.get("contacts", info["contacts"]),
            )
        elif cmd in ("motion_edit", "motion_ground", "motion_surface", "motion_stride"):
            base = combine(rig, info)
            stored = copy.deepcopy(op)
            if cmd == "motion_edit":
                result, miss = paint(sk, base, op)
                stored["unreachable_mm"] = round(miss, 5)
            else:
                from . import motion_contact

                if cmd == "motion_stride":
                    info.update(stride=1.0, in_place=False)
                if info["stride"] != 1 or info["in_place"]:
                    raise ValueError("落脚修正应在正常行程的母片上进行")
                from . import motion_fit

                solver = {
                    "motion_ground": motion_contact.correct,
                    "motion_surface": motion_fit.ground_skin,
                    "motion_stride": motion_contact.restride,
                }[cmd]
                options = {"loop": info["loop"]} if cmd != "motion_ground" else {}
                result, stats = solver(rig, sk, base, info["contacts"], op, **options)
                stored["report"] = stats
            offset(rig, info, op.get("label", cmd), base, result, op=stored)
        else:
            raise ValueError("未知动作操作 · " + cmd)
    frame = op.get(
        "frame", 1 if cmd in ("motion_import", "motion_use") else rig.scene.frame_current
    )
    return activate(rig, state, sk, key, frame)
