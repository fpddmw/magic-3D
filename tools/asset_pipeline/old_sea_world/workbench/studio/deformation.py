"""Skin and action edits on an existing rig. Rotations stay local to the original channels."""

from collections import defaultdict

import bpy
import numpy as np
from mathutils import Quaternion

from . import history
from . import multires as mr
from .model import stable
from .surface import bounded, hash_array, triple


def binding(arm):
    if not arm:
        return None
    return history.digest(
        stable(
            [
                [
                    b.name,
                    b.parent.name if b.parent else None,
                    b.use_deform,
                    np.round(np.array(b.matrix_local), 6).tolist(),
                    round(b.length, 6),
                ]
                for b in arm.data.bones
            ]
        ).encode()
    )


def action_of(arm):
    if arm and arm.animation_data:
        return arm.animation_data.action


def action_key(arm):
    action = action_of(arm)
    if not action:
        return None
    rows = []
    for f in action.fcurves:
        samples = [
            mr.get(f.keyframe_points, k, "<f4", 2) for k in ("co", "handle_left", "handle_right")
        ]
        rows.append(
            (
                f.data_path,
                f.array_index,
                f.mute,
                f.extrapolation,
                hash_array(np.hstack(samples)),
                hash_array(mr.get(f.keyframe_points, "interpolation", "<i4")),
            )
        )
    return history.digest(stable(rows).encode())


def paint(rig, op):
    """Capture one normalised weight change. A subsequent change may depend on this one."""
    obj = rig.face
    arm = rig.arm
    if not arm:
        raise ValueError("需要先绑定骨架")
    s = rig.state()
    names = [n for n in s["groups"] if n in arm.data.bones and arm.data.bones[n].use_deform]
    if not names:
        raise ValueError("没有匹配的变形骨组")
    raw = mr.groups(obj.data, s["groups"])
    w = np.column_stack([raw[n] for n in names])
    surface = mr.WorkingSurface(obj.data, s["groups"], s["masks"])
    a = (
        surface.selection(op)
        * rig.selection(surface, s)
        * bounded(op.get("amount", 1), 0, 1, "amount")
    )
    if "from" in op:
        src, dst = op["from"], op["to"]
        if src not in names or dst not in names or src == dst:
            raise ValueError("选择两根不同的变形骨")
        d = np.zeros_like(w)
        d[:, names.index(dst)] = w[:, names.index(src)] * a
        d[:, names.index(src)] = -d[:, names.index(dst)]
    elif op.get("smooth"):
        count = int(bounded(op["smooth"], 1, 16, "smooth"))
        new = w.copy()
        for _ in range(count):
            new += (surface.mean(new) - new) * a[:, None]
        d = new - w
    elif "values" in op:
        if op.get("topology") != surface.topology:
            raise ValueError("权重文件点序不符")
        new = w.copy()
        for point, table in op["values"].items():
            point = int(point)
            if not 0 <= point < len(w) or not table:
                raise ValueError("权重点超出控制网")
            new[point] = 0
            for name, value in table.items():
                new[point, names.index(name)] = bounded(value, 0, 1, name)
            if abs(new[point].sum() - 1) > 1e-5:
                raise ValueError("每个替换点的变形骨权重之和须为 1")
        d = (new - w) * a[:, None]
    else:
        raise ValueError("请指定 from/to、smooth 或 values")
    rows, cols = np.nonzero(np.abs(d) > 1e-8)
    if len(rows) == 0:
        raise ValueError("没有受影响的蒙皮点，检查源骨与保护范围")
    rig.push(
        op,
        "weights",
        {"row": rows, "col": cols, "delta": d[rows, cols], "names": np.array(names)},
        points=len(np.unique(rows)),
        topology=surface.topology,
    )


def weights(tmp, layers):
    if not layers:
        return
    names = list(tmp.vertex_groups.keys())
    raw = mr.groups(tmp.data, names)
    cols = layers[0][1]["names"].tolist()
    w = np.column_stack([raw[n] for n in cols])
    used = set()
    for layer, table in layers:
        if layer["topology"] != mr.topology(tmp.data) or cols != table["names"].tolist():
            raise ValueError("蒙皮来源或组序不一致")
        k, j = table["row"], table["col"]
        w[k, j] += table["delta"] * layer["weight"]
        used.update(k.tolist())
    for i in sorted(used):
        row = w[i]
        if row.min() < -1.0e-6 or row.max() > 1.00001 or abs(row.sum() - 1) > 0.001:
            raise ValueError(f"点 {i} 的权重超出范围。先撤依赖层或降低强度")
        row = np.maximum(row, 0.0)
        row /= row.sum()
        for name, value in zip(cols, row):
            if abs(raw[name][i] - value) < 1.0e-8:
                continue
            group = tmp.vertex_groups[name]
            if group.lock_weight:
                raise ValueError("锁定的骨组 · " + name)
            if value > 1.0e-8:
                group.add([i], float(value), "REPLACE")
            elif raw[name][i]:
                group.remove([i])


def frames_of(op, scene):
    bounds = op.get("frames", [scene.frame_current, scene.frame_current])
    a, b = bounds
    if any(type(n) != int for n in bounds) or not scene.frame_start <= a <= b <= scene.frame_end:
        raise ValueError("操作帧超出动作范围")
    return np.arange(a, b + 1, dtype="<i4")


def envelope(sequence, t):
    if sequence is None:
        return np.ones(len(t))
    a = np.asarray(sequence, dtype=float)
    if (
        a.ndim != 2
        or a.shape[1] != 2
        or len(a) < 2
        or not np.isfinite(a).all()
        or (np.diff(a[:, 0]) <= 0).any()
    ):
        raise ValueError("包络应为严格递增的 [帧,强度] 列表")
    if a[0, 0] != t[0] or a[-1, 0] != t[-1]:
        raise ValueError("包络须覆盖整个动作片段，含首尾帧")
    i = np.searchsorted(a[1:, 0], t, side="left")
    u = (t - a[i, 0]) / (a[i + 1, 0] - a[i, 0])
    return a[i, 1] + (a[i + 1, 1] - a[i, 1]) * (u * u * (3.0 - 2.0 * u))


def pose(rig, op):
    """Capture rotation-vector and translation increments for one or several animated bones."""
    arm, sc = rig.arm, rig.scene
    if not action_of(arm):
        raise ValueError("需要已绑定、已有动作的工程")
    ts = frames_of(op, sc)
    rows = []
    names = []
    for edit in op.get("bones", [op]):
        name = edit["bone"]
        pb = arm.pose.bones.get(name)
        if not pb or pb.rotation_mode != "QUATERNION" or pb.constraints:
            raise ValueError("需要无约束的四元数姿态骨 · " + name)
        if name in names:
            raise ValueError("同一层中一根骨只写一次")
        names.append(name)
        if "samples" in edit:
            values = np.asarray(edit["samples"], dtype=float)
            if values.shape != (len(ts), 6) or not np.isfinite(values).all():
                raise ValueError("每帧提供三轴旋转向量（度）和三轴平移（毫米）")
        else:
            vec = np.r_[triple(edit.get("rotation", 0.0)), triple(edit.get("translation", 0.0))]
            values = vec[None, :] * envelope(edit.get("envelope", op.get("envelope")), ts)[:, None]
        if np.linalg.norm(values[:, :3], axis=1).max() >= 180.0:
            raise ValueError("单层转角须小于 180°")
        rows.append(values)
    if not rows or not np.any(rows):
        raise ValueError("没有动作变化")
    rig.push(
        op,
        "pose",
        {"frames": ts, "values": np.array(rows), "bones": np.array(names)},
        bones=names,
        range=[int(ts[0]), int(ts[-1])],
    )


def rebuild(rig, layers, state):
    from .form import ACTION

    arm = rig.arm
    anim = arm.animation_data
    base = rig.controller[ACTION]
    if len(base.slots) > 1 or anim.nla_tracks or anim.drivers:
        raise ValueError("动作编辑只接受一条直接驱动的动作，不支持 NLA 或驱动器")
    action = base.copy()
    changes = defaultdict(list)
    for edit, table in layers:
        for name, vals in zip(table["bones"], table["values"]):
            changes[str(name)].append((table["frames"], vals * edit["weight"]))
    try:
        channels = {(f.data_path, f.array_index): f for f in action.fcurves}
        for name, items in changes.items():
            pb = arm.pose.bones[name]
            for count, channel in ((4, "rotation_quaternion"), (3, "location")):
                rotation = count == 4
                parts = [(t, v[:, :3] if rotation else v[:, 3:]) for t, v in items]
                if not any(np.any(v) for _, v in parts):
                    continue
                path = pb.path_from_id(channel)
                curves = [channels.get((path, j)) for j in range(count)]
                if any(not f or f.mute or f.modifiers for f in curves):
                    raise ValueError(f"需要完整、未静音的 {name} · {channel} 原生曲线")
                raw = [mr.get(f.keyframe_points, "co", "<f4", 2) for f in curves]
                times = raw[0][:, 0]
                if not all(np.array_equal(c[:, 0], times) for c in raw):
                    raise ValueError("同骨各通道的关键帧不对应")
                values = np.stack([c[:, 1] for c in raw], axis=1).astype(float)
                for ts, vectors in parts:
                    at = np.searchsorted(times, ts)
                    if (at >= len(times)).any() or not np.array_equal(times[at], ts):
                        raise ValueError(f"{name} · 所选片段不是逐帧键，先在副本烘焙")
                    if rotation:
                        for i, v in zip(at, vectors):
                            a = np.linalg.norm(v)
                            if a > 1e-10:
                                values[i] = list(
                                    (
                                        Quaternion(values[i]) @ Quaternion(v / a, np.deg2rad(a))
                                    ).normalized()
                                )
                    else:
                        values[at] += vectors / 1000.0
                if rotation:
                    signs = np.cumprod(np.where((values[1:] * values[:-1]).sum(1) < 0, -1, 1))
                    values[1:] *= signs[:, None]
                for j, (curve, c) in enumerate(zip(curves, raw)):
                    c[:, 1] = values[:, j]
                    curve.keyframe_points.foreach_set("co", c.ravel())
                    curve.update()
    except Exception:
        bpy.data.actions.remove(action)
        raise
    old = anim.action
    anim.action = action
    if action.slots:
        anim.action_slot = action.slots[0]
    rig.scene.frame_set(rig.scene.frame_current)
    if old and old.users == 0:
        bpy.data.actions.remove(old)
    state["track"] = action_key(arm)


REFERENCE = "os_bind_armature"


def joints(rig, op):
    """Rest edits affect one instance. Bone names, parent relationships and local curves stay intact."""
    arm = rig.arm
    if not arm or arm.data.library or any(pb.constraints for pb in arm.pose.bones):
        raise ValueError("校轴需要本地、无约束骨架")
    names = []
    deltas = []
    for row in op.get("bones", [op]):
        name = row["bone"]
        b = arm.data.bones.get(name)
        if not b or name in names:
            raise ValueError("骨名不存在或重复 · " + name)
        xyz = np.r_[
            triple(row.get("head", 0)),
            triple(row.get("tail", 0)),
            bounded(row.get("roll", 0), -180, 180, "roll"),
        ]
        if np.max(np.abs(xyz[:6])) > 300 or (b.use_connect and xyz[:3].any()):
            raise ValueError("校轴增量须小于 300 mm。相连骨头端请改父骨尾端")
        names.append(name)
        deltas.append(xyz)
    if not np.any(deltas):
        raise ValueError("没有轴线变化")
    rig.push(op, "joint", {"bones": np.array(names), "deltas": np.asarray(deltas)}, bones=names)


def rest_edit(rig, entries, state):
    from .surface import MM

    arm = rig.arm
    if REFERENCE not in rig.controller:
        if binding(arm) != state["identity"]["rig"]:
            raise ValueError("骨架基准缺失")
        rig.controller[REFERENCE] = arm.data.copy()
    ref = rig.controller[REFERENCE]
    tmp = bpy.data.objects.new("OS · 校轴副本", ref.copy())
    rig.scene.collection.objects.link(tmp)
    try:
        if binding(tmp) != state["identity"]["rig"]:
            raise ValueError("骨架基准已变")
        totals = defaultdict(lambda: np.zeros(7))
        for edit, values in entries:
            for name, delta in zip(values["bones"], values["deltas"]):
                totals[str(name)] += delta * edit["weight"]
        if totals:
            with mr.active(tmp):
                bpy.ops.object.mode_set(mode="EDIT")
                try:
                    for name, delta in totals.items():
                        bone = tmp.data.edit_bones[name]
                        bone.head[:] = np.array(bone.head) + delta[:3] / MM
                        bone.tail[:] = np.array(bone.tail) + delta[3:6] / MM
                        bone.roll += np.deg2rad(delta[6])
                    if any(b.length < 1.0e-5 for b in tmp.data.edit_bones):
                        raise ValueError("校轴产生了零长度骨骼")
                finally:
                    bpy.ops.object.mode_set(mode="OBJECT")
        if list(tmp.data.bones.keys()) != list(arm.data.bones.keys()):
            raise ValueError("骨架结构不符")
        original = arm.data
        try:
            arm.data = tmp.data
            rig.scene.frame_set(rig.scene.frame_current)
            state["bind"] = binding(arm)
        except Exception:
            arm.data = original
            raise
        if not original.users:
            bpy.data.armatures.remove(original)
    finally:
        data = tmp.data
        bpy.data.objects.remove(tmp, do_unlink=True)
        if not data.users:
            bpy.data.armatures.remove(data)
