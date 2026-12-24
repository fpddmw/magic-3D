"""Foot and implement markers, support intervals, and support-relative corrections.

The markers follow the rig. Dynamic fit checks separately evaluate the skin itself.
Nothing here estimates force from a tracked pelvis.
"""

import math
import numpy as np
import bpy
from mathutils import Vector as V, Matrix

from . import multires as mr
from .kinematics import LIMBS, ROOT, SOCKET, UP, FRONT, SIDES, smooth, clean, turn


def foot_ids(xyz, sk, side):
    """Rest-space point labels, measured along each native foot's own long axis."""
    foot = side + "Foot"
    h = sk.t[foot]
    v = sk.t[side + "ToeBase"] - h
    v.z = 0
    v.normalize()
    rel = xyz - np.array(h)
    extent = (sk.t[side + "Foot"] - sk.t[side + "ToeBase"]).length
    f = np.einsum("ij,j->i", rel, np.array(v))
    d = np.einsum("ij,j->i", rel, np.array(v.cross(UP)))
    ok = (
        (np.abs(d) < 0.55 * extent)
        & (rel[:, 2] < 0.15 * extent)
        & (f > -0.65 * extent)
        & (f < 2.25 * extent)
    )
    ok &= xyz[:, 0] * np.sign(h.x) > 0
    if ok.sum() < 10:
        raise ValueError("足底取样不足，检查骨架朝向和静止面")
    ids = np.flatnonzero(ok)
    span = np.ptp(f[ids])
    along = (f - f[ids].min()) / max(1.0e-8, span)
    return ids, along


def markers(sk, obj):
    xyz = mr.points(obj.data)
    result = {}
    for side in SIDES:
        hand = side + "Hand"
        # A repeatable palm centre, separate from the wrist and the prop socket.
        knuckles = [
            sk.t[hand + key + "1"]
            for key in ("Index", "Middle", "Ring", "Pinky")
            if hand + key + "1" in sk.t
        ]
        end = sum(knuckles, V()) / len(knuckles) if knuckles else sk.tail[hand]
        result[side + ".palm"] = (hand, sk.r[hand].inverted() @ ((end - sk.t[hand]) * 0.62))
        ids, along = foot_ids(xyz, sk, side)
        for part, a, b in (("heel", 0.02, 0.29), ("ball", 0.52, 0.77), ("toe", 0.81, 0.99)):
            ii = ids[(along[ids] >= a) & (along[ids] <= b)]
            if not len(ii):
                raise ValueError("未能从皮肤标定支点 · " + side + part)
            low = xyz[ii, 2].min()
            region = xyz[ii[xyz[ii, 2] <= low + 0.003]]
            pt = region.mean(axis=0)
            pt[2] = low
            name = side + ("ToeBase" if part == "toe" else "Foot")
            point = sk.r[name].inverted() @ (V(pt) - sk.t[name])
            result[side + "." + part] = (name, point)
    return result


def rod(rig):
    obs = [
        o
        for o in rig.scene.objects
        if o.type == "MESH" and o.get("os_part") == "rod" and not o.get("os_retired")
    ]
    if len(obs) > 1:
        raise ValueError("试杆不唯一")
    return obs[0] if obs else None


def prop_info(rig):
    """Endpoints in socket space. Use the actual mesh and the socket's posed matrix."""
    obj = rod(rig)
    if (
        obj is None
        or obj.parent != rig.arm
        or obj.parent_type != "BONE"
        or obj.parent_bone != SOCKET
    ):
        return None
    bpy.context.view_layer.update()
    rel = rig.arm.pose.bones[SOCKET].matrix.inverted() @ obj.matrix_world
    xyz = mr.points(obj.data)
    xyz = np.einsum("ij,kj->ik", xyz, np.array(rel.to_3x3())) + np.array(rel.translation)
    # The original grip need not be parallel to the socket bone. Measure
    # the long axis of the rigid trial rod once in the posed socket frame.
    axis = shaft(xyz)
    length = np.einsum("ij,j->i", xyz, axis)
    a, b = length.min(), length.max()
    if b - a < 0.1:
        raise ValueError("杖轴与挂点方向不符，请重新校准")

    def end(which):
        # The next bevel ring on small probes can start exactly 1 mm in.
        # Select the extremal plane, not a pose-dependent subset of that ring.
        cap = xyz[np.abs(length - which) < 0.00005].mean(axis=0)
        return list(map(float, cap))

    return dict(base=end(a), top=end(b), matrix=np.array(rel).tolist(), name=obj.name)


def shaft(xyz):
    p = xyz - xyz.mean(axis=0)
    w, v = np.linalg.eigh(np.einsum("ij,ik->jk", p, p))
    axis = v[:, -1]
    if w[-1] < 6 * w[-2] or abs(axis[1]) < 0.5:
        raise ValueError("试杆需要一条与挂点大致同向的长轴")
    return axis if axis[1] > 0 else -axis


def attach(rig, obj, *, grip_shift=0):
    """Match the current world pose when binding; changing grip slides along the shaft."""
    if obj is None or obj.type != "MESH" or SOCKET not in rig.arm.pose.bones:
        raise ValueError("需要试杆网格和 StaffSocket 右手挂点")
    anim = obj.animation_data
    saved = anim.action if anim else None
    if (
        anim
        and (
            anim.drivers
            or anim.nla_tracks
            or saved
            and any(f.data_path not in ("hide_render", "hide_viewport") for f in saved.fcurves)
        )
        or obj.constraints
        or any(
            o != obj and o.get("os_part") == "rod" and not o.get("os_retired")
            for o in rig.scene.objects
        )
    ):
        raise ValueError("请使用同一根无独立动画的试杆")
    sc = rig.scene
    socket = rig.arm.pose.bones[SOCKET]
    sc.frame_set(sc.frame_current)
    rel = socket.matrix.inverted() @ obj.matrix_world
    original = (
        obj.parent,
        obj.parent_type,
        obj.parent_bone,
        obj.matrix_parent_inverse.copy(),
        obj.matrix_basis.copy(),
        obj.get("os_part"),
    )
    try:
        if saved:
            rig.controller["os_motion_visibility"] = saved
            anim.action = None
        obj["os_part"] = "rod"
        obj.parent = rig.arm
        obj.parent_type = "BONE"
        obj.parent_bone = SOCKET
        obj.matrix_parent_inverse = Matrix.Identity(4)
        local = np.einsum("ij,kj->ik", mr.points(obj.data), np.array(rel.to_3x3()))
        axis = V(shaft(local))
        offset = V((0, -socket.bone.length, 0)) - axis * (float(grip_shift) * 0.001)
        obj.matrix_basis = Matrix.Translation(offset) @ rel
        bpy.context.view_layer.update()
        info = prop_info(rig)
        if not V(info["base"]).dot(axis) < 0 < V(info["top"]).dot(axis):
            raise ValueError("握点超出杆长")
    except Exception:
        (
            obj.parent,
            obj.parent_type,
            obj.parent_bone,
            obj.matrix_parent_inverse,
            obj.matrix_basis,
            part,
        ) = original
        if saved:
            anim.action = saved
            del rig.controller["os_motion_visibility"]
        if part is None:
            del obj["os_part"]
        else:
            obj["os_part"] = part
        raise
    return info


def terrain(op, pt):
    """A test plane and an optional step. X left, forward in negative Y."""
    pitch, bank = map(math.radians, [op.get("slope", 0), op.get("bank", 0)])
    if max(abs(pitch), abs(bank)) > math.radians(60):
        raise ValueError("坡面超出试验范围")
    h = op.get("level", 0) * 0.001 - pt.y * math.tan(pitch) + pt.x * math.tan(bank)
    if "tread" in op and -pt.y >= op["tread"] * 0.001:
        h += op.get("rise", 0) * 0.001
    return h, V((-math.tan(bank), math.tan(pitch), 1)).normalized()


def support_point(frame, locators, name):
    b, local = locators[name]
    return frame.point(b, local)


def targets(sk, raw, locators, contacts, op):
    """Hold only the selected support material point. Fade corrections at either end."""
    fade = int(op.get("fade", 4))
    result = [{} for _ in raw]
    if not 0 <= fade <= 96:
        raise ValueError("接触平滑须在 0 到 96 帧")
    for item in contacts:
        a, b, key = item["start"] - 1, item["end"] - 1, item["part"]
        if key not in locators:
            raise ValueError("此动作没有对应支点 · " + key)
        ref = sk.frame(raw[a])
        target = support_point(ref, locators, key)
        target.z, normal = terrain(op, target)
        for j in range(max(0, a - fade), min(len(raw), b + 1 + fade)):
            strength = min(smooth(a - fade - 1, a, j), smooth(b + fade + 1, b, j))
            current = result[j].get(key)
            if not current or strength > current[0]:
                result[j][key] = (strength, target.copy(), normal.copy())
    return result


def fit_pelvis(f, goals, reserve=0.0001, limit=0.085):
    """Lower the pelvis only as far as needed by *both* planted leg lengths."""
    dz = 0.0
    for name, goal in goals.items():
        a, b, c = LIMBS[name]
        off = goal - f.pos[a]
        reach = (f.pos[b] - f.pos[a]).length + (f.pos[c] - f.pos[b]).length - reserve
        z = (max(0.0, reach**2 - off.x**2 - off.y**2)) ** 0.5
        dz = min(dz, z + off.z)
    if dz < 0:
        f.set_position("Hips", f.pos["Hips"] + UP * max(-limit, dz))
        f.evaluate()
    return -dz


def correct(rig, sk, raw, contacts, op):
    if not contacts:
        raise ValueError("请先指定支撑点和接触区间")
    probes = markers(sk, rig.face)
    prop = prop_info(rig)
    if prop:
        probes["rod"] = (SOCKET, V(prop["base"]))
    solved = raw.copy()
    plan = targets(sk, raw, probes, contacts, op)
    change = 0.0
    residuals = []
    report = {"lifted": []}
    floors = []
    for i, changes in enumerate(plan):
        f = sk.frame(solved[i])
        goals, angles, poles = {}, {}, {}
        for side in SIDES:
            active = [key for key in changes if key.startswith(side + ".")]
            if not active:
                continue
            foot = side + "Foot"
            key = max(active, key=lambda k: changes[k][0])
            wt, p, n = changes[key]
            orient = f.q[foot].copy()
            anchor = f.local(foot, support_point(f, probes, key))
            if op.get("tilt", True):
                up = f.delta(foot) @ UP
                wanted = up.rotation_difference(n) @ orient
                orient = orient.slerp(wanted, wt)
            goals[foot] = f.pos[foot].lerp(p - orient @ anchor, wt)
            angles[foot] = orient
            poles[foot] = f.pos[side + "Leg"] + f.delta("Hips") @ FRONT * 0.08
        change = max(change, fit_pelvis(f, goals, limit=0.001 * op.get("hip_limit", 85)))
        for foot, goal in goals.items():
            residuals.append(f.solve(foot, goal, poles[foot], angles[foot]))
        f.evaluate()
        if "rod" in changes:
            wt, p, n = changes["rod"]
            wrist = "RightHand"
            grip = f.local(wrist, support_point(f, probes, "rod"))
            current = f.pos[wrist]
            desired = p - f.q[wrist] @ grip
            reach = max(0.0001, op.get("arm_limit", 90) * 0.001)
            gain = smooth(reach, reach * 0.55, (desired - current).length)
            error = 0.0
            if gain > 0:
                error = f.pin(wrist, grip, support_point(f, probes, "rod").lerp(p, wt * gain))
                residuals.append(error)
            if gain < 0.999 or error > 0.003:
                report["lifted"].append(i + 1)
        f.evaluate()
        for key, (w, p, n) in changes.items():
            if w > 0.999:
                floors.append((support_point(f, probes, key) - p).length)
    report.update(
        hip_request_mm=round(1000 * change, 4),
        unreachable_mm=round(1000 * max(residuals, default=0.0), 4),
        max_anchor_error_mm=round(1000 * max(floors, default=0.0), 4),
    )
    return clean(solved), report


def values(sk, keys, probes, prop=None):
    """Named channels in metres and radians. This is the same solver used before export."""
    table = {}

    def emit(name, x):
        table.setdefault(name, []).append(list(x))

    for k in keys:
        f = sk.frame(k)
        for n in (ROOT, "Hips", "Head", "LeftHand", "RightHand", "LeftFoot", "RightFoot", SOCKET):
            if n in f.pos:
                emit(n, f.pos[n])
        front = f.delta(ROOT) @ FRONT
        emit("yaw", [math.atan2(front.x, -front.y)])
        for name, (b, p) in probes.items():
            emit(name, f.point(b, p))
        if prop:
            for label, code in (("rod", "base"), ("finial", "top")):
                emit(label, f.point(SOCKET, V(prop[code])))
    data = {k: np.array(v) for k, v in table.items()}
    data["yaw"] = np.unwrap(data["yaw"][:, 0])
    data["distance"] = np.r_[
        0.0, np.cumsum(np.linalg.norm(np.diff(data[ROOT][:, :2], axis=0), axis=1))
    ]
    return data


def readout(data, contacts, plane=None):
    result = []
    for item in contacts:
        if item["part"] not in data:
            raise ValueError("无法测量支点 " + item["part"])
        p = data[item["part"]][item["start"] - 1 : item["end"]]
        drift = np.linalg.norm(p[:, :2] - p[:1, :2], axis=1) * 1000
        z = (p[:, 2] - np.array([terrain(plane or {}, V(v))[0] for v in p])) * 1000
        result.append(
            dict(
                **item,
                drift_mm=round(float(drift.max()), 4),
                worst=item["start"] + int(drift.argmax()),
                gap_mm=[round(float(z.min()), 4), round(float(z.max()), 4)],
            )
        )
    return result


def detect(data, fps, tolerance=16.0, speed=250.0, minimum=3):
    """Editable candidates only. Never infer force or a gameplay event from slow markers."""
    result = []
    for k, p in data.items():
        if not (k.endswith((".ball", ".toe", ".heel")) or k == "rod"):
            continue
        velocity = (
            np.linalg.norm(np.gradient(p, axis=0), axis=1) * fps * 1000
            if len(p) > 1
            else np.zeros(1)
        )
        low = np.percentile(p[:, 2], 10)
        support = (p[:, 2] <= low + tolerance * 0.001) & (velocity <= speed)
        edges = np.flatnonzero(np.diff(np.r_[False, support, False]))
        for a, b in edges.reshape(-1, 2):
            if b - a >= minimum:
                result.append(dict(part=k, start=int(a) + 1, end=int(b)))
    return result


def cycle_offsets(drift, spans, rotation):
    """One period includes the next landing at its final sample.

    A stance across that cut has one world anchor. Unroll a stride on either
    side before choosing mid-stance and interpolating through the swing.
    """
    n = len(drift) - 1
    mask = np.zeros(n + 1, dtype=bool)
    for a, b in spans:
        mask[a : b + 1] = True
    mask[0] |= mask[-1]
    if mask[:n].all():
        raise ValueError("循环迈步需给本侧支撑留出离地期，检查接触区间")
    flags = np.r_[np.tile(mask[:n], 3), mask[0]]
    edges = np.flatnonzero(np.diff(np.r_[False, flags, False]))
    delta = drift[-1]
    back = rotation.inverted()
    path = (
        [back @ (d - delta) for d in drift[:-1]]
        + list(drift)
        + [delta + rotation @ d for d in drift[1:]]
    )
    prev = None
    for start, stop in edges.reshape(-1, 2):
        shift = path[(start + stop - 1) // 2]
        if prev is not None:
            for j in range(prev + 1, start):
                path[j] = path[prev].lerp(shift, smooth(prev, start, j))
        path[start:stop] = [shift] * (stop - start)
        prev = stop - 1
    return path[n : 2 * n + 1]


def restride(rig, sk, raw, contacts, op, *, loop=False):
    """Scale the horizontal route, then re-plan each support, never the skeleton.

    Planted intervals on each side share one offset until toe-off. Swing offsets
    use smooth interpolation between neighbouring supports. Unmarked poses follow
    the route unless they are in the swing adjoining an authored support.
    """
    ratio = float(op["ratio"])
    if not 0.25 <= ratio <= 1.75 or not contacts:
        raise ValueError("请先标支撑，步距倍率支持 0.25 到 1.75")
    origin = sk.frame(raw[0]).pos[ROOT]
    drift = [(sk.frame(k).pos[ROOT] - origin) * (ratio - 1.0) for k in raw]
    for d in drift:
        d.z = 0
    if max(x.length for x in drift) < 1.0e-6:
        raise ValueError("原片没有前进行程或倍率没有变化")
    extra = max(1, int(op.get("swing", 12)))
    if loop:
        start, end = (sk.frame(k).delta(ROOT) @ FRONT for k in (raw[0], raw[-1]))
        rotation = turn(math.atan2(start.cross(end).z, start.xy.dot(end.xy)))
    prepared = {}
    for key in (*SIDES, "rod"):
        spans = []
        for c in sorted(contacts, key=lambda r: r["start"]):
            if c["part"].split(".")[0] != key:
                continue
            a, b = c["start"] - 1, c["end"] - 1
            if spans and spans[-1][1] + 1 >= a:
                spans[-1][1] = max(spans[-1][1], b)
            else:
                spans.append([a, b])
        if not spans:
            continue
        if loop:
            prepared[key] = cycle_offsets(drift, spans, rotation)
            continue
        path = drift.copy()
        for i, (a, b) in enumerate(spans):
            shift = drift[(a + b) // 2]
            for j in range(a, b + 1):
                path[j] = shift
            prev = spans[i - 1][1] if i else max(0, a - extra)
            for j in range(prev + 1, a):
                path[j] = path[prev].lerp(shift, smooth(prev, a, j))
            if i == len(spans) - 1:
                last = min(len(path) - 1, b + extra)
                for j in range(b + 1, last):
                    path[j] = shift.lerp(drift[last], smooth(b, last, j))
        prepared[key] = path
    revised = raw.copy()
    residual = 0.0
    for j, shift in enumerate(drift):
        f = sk.frame(revised[j])
        goals = {
            s + "Foot": f.pos[s + "Foot"] + path[j] for s, path in prepared.items() if s != "rod"
        }
        pole = {s + "Foot": f.pos[s + "Leg"] + shift for s in SIDES}
        hand = f.pos["RightHand"].copy()
        f.set_position(ROOT, f.pos[ROOT] + shift)
        f.evaluate()
        fit_pelvis(f, goals)
        for end, goal in goals.items():
            residual = max(residual, f.solve(end, goal, pole[end]))
        if "rod" in prepared:
            residual = max(residual, f.solve("RightHand", hand + prepared["rod"][j]))
    return clean(revised), dict(unreachable_mm=round(1000 * residual, 5), ratio=ratio)
