"""Playback inspection on the evaluated stack, including the existing sewn panels.

The fast rig readout, the deformed skin, and intersection pairs are deliberately
separate. A planted bone can still carry a floating boot.
"""

from itertools import combinations
from math import tan, radians

import bpy
import numpy as np

from . import form_inspect as mesh, motion, motion_contact as contact
from .kinematics import SIDES, ROOT, Skeleton


def parts(rig):
    """Expose the same garment identifiers used in the pattern editor."""
    for key, obj in mesh.candidates(rig):
        if key in ("hair", "eye", "port", "attached"):
            key += "." + obj.name
        yield key, obj


def visible(rig):
    return {key: ob for key, ob in parts(rig) if not (ob.hide_render or ob.hide_get())}


def selected(rig, keep=None):
    obs = dict(parts(rig))
    if keep is not None:
        if set(keep) - set(obs):
            raise ValueError("缺少试穿件 · " + ", ".join(sorted(set(keep) - set(obs))))
        return {k: obs[k] for k in ("skin", *keep)}
    return {k: o for k, o in visible(rig).items() if not k.startswith(("hair.", "eye."))} | {
        "skin": rig.face
    }


def curves(rig, info, *, sk=None, forward=True):
    sk = sk or Skeleton(rig.arm)
    k = motion.evaluate(rig, info, sk, in_place=False if forward else None)
    table = contact.values(sk, k, contact.markers(sk, rig.face), contact.prop_info(rig))
    root = table[ROOT]
    hip = table["Hips"] - root
    c, s = np.cos(table["yaw"]), np.sin(table["yaw"])
    table["hip_local"] = np.column_stack(
        (hip[:, 0] * c + hip[:, 1] * s, hip[:, 1] * c - hip[:, 0] * s, hip[:, 2])
    )
    table["speed"] = (
        np.gradient(table["distance"]) * rig.state()["motion"]["fps"] if len(k) > 1 else np.zeros(1)
    )
    return table


def world_mesh(obj, graph=None):
    # The tailoring views report +Y forward, whereas native animation and
    # terrain use Blender -Y forward. Undo only the drawing convention.
    p, tri, _ = mesh.gather(obj, graph)
    p *= 1000.0 / mesh.MM
    return p, tri


def surface(rig, sk):
    """Label the true mesh at the active subdivision level; never assume base IDs survive."""
    before = rig.arm.data.pose_position
    try:
        rig.arm.data.pose_position = "REST"
        bpy.context.view_layer.update()
        xyz, _ = world_mesh(rig.face)
        xyz *= 0.001
        feet = {}
        for side in SIDES:
            ids, u = contact.foot_ids(xyz, sk, side)
            feet[side] = ids
            feet[side + ".heel"] = ids[u[ids] <= 0.32]
            feet[side + ".ball"] = ids[(u[ids] >= 0.48) & (u[ids] <= 0.79)]
            feet[side + ".toe"] = ids[u[ids] > 0.79]
        return len(xyz), feet
    finally:
        rig.arm.data.pose_position = before
        bpy.context.view_layer.update()


def gap(p, plane):
    d = (
        p[:, 2]
        - plane.get("level", 0)
        + p[:, 1] * tan(radians(plane.get("slope", 0)))
        - p[:, 0] * tan(radians(plane.get("bank", 0)))
    )
    if "tread" in plane:
        d[-p[:, 1] >= plane["tread"]] -= plane.get("rise", 0)
    return d


def contacts(geometry, allow_self, pairs):
    """Broad phase per garment pair. Keep a concrete triangle at each site."""
    bounds = {k: (p.min(0), p.max(0)) for k, (p, t) in geometry.items()}
    trees = {}

    def tree(k):
        if k not in trees:
            trees[k] = mesh.tree(*geometry[k])
        return trees[k]

    sites = []
    for a, b in pairs or combinations(geometry, 2):
        if a == b:
            raise ValueError("自交请用独立的自交选项")
        lo, hi = bounds[a]
        lo2, hi2 = bounds[b]
        if np.any(lo > hi2) or np.any(lo2 > hi):
            continue
        raw = tree(a).overlap(tree(b))
        if not raw:
            continue
        sites.extend(mesh.regions(a, b, geometry, raw, set()))
    for k in allow_self:
        if k not in geometry:
            raise ValueError("自交对象未选入 · " + k)
        sites.extend(mesh.contacts({k: geometry[k]}, set()))
    return sites


def inspect(rig, frames, *, keep=None, pairs=None, plane=None, allow_self=(), hook=None):
    """Return all requested frames, including clean frames and min/max floor distances in mm."""
    rig.guard()
    sc = rig.scene
    first = sc.frame_current
    bank = rig.state()["motion"]
    info = bank["clips"][bank["active"]]
    obj = selected(rig, keep)
    if pairs and any(k not in obj for pair in pairs for k in pair):
        raise ValueError("受检配对包含未选中的衣层")
    frames = list(dict.fromkeys(map(int, frames)))
    if not frames or min(frames) < 1 or max(frames) > motion.frames(info):
        raise ValueError("请指定片段范围内的帧")
    plane = plane or {}
    sk = Skeleton(rig.arm)
    count, feet = surface(rig, sk)
    data = []
    try:
        for t in frames:
            sc.frame_set(t)
            graph = bpy.context.evaluated_depsgraph_get()
            geometry = {k: world_mesh(o, graph) for k, o in obj.items()}
            p = geometry["skin"][0]
            if len(p) != count:
                raise ValueError("动作中皮肤点数改变，无法持续跟踪足底")
            readings = {}
            d = gap(p, plane)
            for code, ids in feet.items():
                if not len(ids):
                    continue
                v = int(ids[d[ids].argmin()])
                readings[code] = dict(mm=round(float(d[v]), 4), vertex=v, at=p[v].round(3).tolist())
            for code, (p, _) in geometry.items():
                if code == "skin":
                    continue
                diff = gap(p, plane)
                v = int(np.argmin(diff))
                readings[code] = dict(
                    mm=round(float(diff[v]), 4), vertex=v, at=p[v].round(3).tolist()
                )
            sites = contacts(geometry, allow_self, pairs)
            rec = {
                "frame": t,
                "floor": readings,
                "pairs": sum(q["pairs"] for q in sites),
                "sites": sites,
            }
            data.append(rec)
            if hook:
                hook(t, geometry, rec)
    finally:
        sc.frame_set(first)
    affected = [r["frame"] for r in data if r["pairs"]]
    worst = max(data, key=lambda r: r["pairs"])
    floor = {
        k: [min(r["floor"][k]["mm"] for r in data), max(r["floor"][k]["mm"] for r in data)]
        for k in data[0]["floor"]
    }
    return dict(
        clip=info["name"],
        level=rig.state()["display"],
        in_place=info["in_place"],
        objects={k: o.name for k, o in obj.items()},
        tested=list(pairs or combinations(obj, 2)),
        self=list(allow_self),
        plane=plane,
        first=affected[0] if affected else None,
        last=affected[-1] if affected else None,
        worst=worst["frame"] if affected else None,
        peak=worst["pairs"],
        floor=floor,
        samples=data,
    )


def ground_skin(rig, sk, raw, intervals, plane, *, loop=False):
    """Refine height from evaluated soles, keeping ankle XY and all bone lengths.

    Only the requested foot is supported, independent of the selected pivot.
    This reconciles a bone marker with a non-rigid heel. It is not a shoe solver.
    """
    from .kinematics import UP, clean, smooth, write_action

    active = [i for i in intervals if i["part"] != "rod"]
    if not active:
        raise ValueError("贴合足底需要先标出脚的支撑区间")
    scene = rig.scene
    t0 = scene.frame_current
    before = rig.arm.animation_data.action
    first, last = scene.frame_start, scene.frame_end
    amount = int(plane.get("iterations", 2))
    fade = int(plane.get("fade", 4))
    if not 1 <= amount <= 4 or not 0 <= fade <= 96:
        raise ValueError("检查修正次数或淡入帧数")
    sides = [{} for _ in raw]
    pivots = {}
    # Periodic falloff is only valid on a repeating surface. At the cut,
    # indices 0 and period are two evaluations of the same contact phase.
    period = len(raw) - 1
    wrap = loop and period > 0 and not (
        plane.get("slope") or plane.get("bank") or "tread" in plane
    )
    for q in active:
        a, b = q["start"] - 1, q["end"] - 1
        side = q["part"].split(".")[0]
        for t in range(a - fade, b + 1 + fade):
            if not wrap and not 0 <= t <= period:
                continue
            phase = t % period if wrap else t
            w = min(smooth(a - fade - 1, a, t), smooth(b + fade + 1, b, t))
            for i in (0, period) if wrap and phase == 0 else (phase,):
                if side not in sides[i] or w > sides[i][side][0]:
                    sides[i][side] = (w, i if a <= t <= b else min(max(a, t), b))
                    pivots[side, i] = q["part"]
    n, feet = surface(rig, sk)
    probes = contact.markers(sk, rig.face)
    from mathutils import Vector as V, Quaternion as Q
    from math import atan2

    errors = []
    result = raw.copy()
    limit = 0.001 * float(plane.get("hip_limit", 85))
    max_reach = 0.0
    disposable = None
    try:
        scene.frame_start, scene.frame_end = 1, len(raw)
        for rep in range(amount + 1):
            disposable = write_action(sk, result, "OS · 足底测量")
            rig.arm.animation_data.action = disposable
            rig.arm.animation_data.action_slot = disposable.slots[0]
            heights = {}
            adjustments = {}
            for idx, markers in enumerate(sides):
                if not any(q[0] > 0.99999 for q in markers.values()):
                    continue
                scene.frame_set(idx + 1)
                graph = bpy.context.evaluated_depsgraph_get()
                ob = rig.face.evaluated_get(graph)
                if len(ob.data.vertices) != n:
                    raise ValueError("变形中拓扑已改变")
                for side, (wt, j) in markers.items():
                    if j != idx:
                        continue
                    pts = (
                        np.array(
                            [ob.matrix_world @ ob.data.vertices[int(v)].co for v in feet[side]]
                        )
                        * 1000
                    )
                    levels = gap(pts, plane)
                    heights[side, idx] = float(levels.min())
                    if not plane.get("plant", False):
                        continue

                    # For a deliberately flat foot solve a second condition from the real
                    # heel and metatarsal pads. Do not flatten toe-off or stair edges.
                    def lowest(part):
                        ids = np.flatnonzero(np.isin(feet[side], feet[side + "." + part]))
                        return ids[levels[ids].argmin()]

                    a, b = lowest("heel"), lowest("ball")
                    v = V(pts[b] - pts[a])
                    v.z = 0
                    if (
                        v.length < 30
                        or "tread" in plane
                        and (-pts[a, 1] >= plane["tread"]) != (-pts[b, 1] >= plane["tread"])
                    ):
                        continue
                    angle = min(0.2, max(-0.2, atan2(float(levels[a] - levels[b]), v.length)))
                    pivot = sk.frame(result[idx])
                    center = contact.support_point(pivot, probes, pivots[side, idx]) * 1000
                    delta = Q(v.cross(UP), angle)
                    rotated = np.einsum(
                        "ij,kj->ik", pts - np.array(center), np.array(delta.to_matrix())
                    ) + np.array(center)
                    adjustments[side, idx] = (
                        delta,
                        float(gap(rotated, plane).min()),
                        float(levels[b] - levels[a]),
                    )
            rig.arm.animation_data.action = before
            bpy.data.actions.remove(disposable)
            disposable = None
            worst = max(heights, key=lambda h: abs(heights[h]))
            errors.append(dict(side=worst[0], frame=worst[1] + 1, mm=round(heights[worst], 4)))
            tilt = max([abs(x[2]) for x in adjustments.values()], default=0.0)
            errors[-1]["pad_difference_mm"] = round(tilt, 4)
            if rep == amount or max(abs(heights[worst]), tilt) < 0.005:
                break
            for idx, markers in enumerate(sides):
                if not markers:
                    continue
                f = sk.frame(result[idx])
                goals = {}
                poles = {}
                angles = {}
                for side, (w, j) in markers.items():
                    foot = side + "Foot"
                    delta, dz, _ = adjustments.get((side, j), (Q(), heights[side, j], 0))
                    q = Q().slerp(delta, w)
                    center = contact.support_point(f, probes, pivots[side, idx])
                    goals[foot] = center + q @ (f.pos[foot] - center) - UP * (w * 0.001 * dz)
                    angles[foot] = q @ f.q[foot]
                    poles[foot] = f.pos[side + "Leg"].copy()
                contact.fit_pelvis(f, goals, limit=limit)
                for foot, goal in goals.items():
                    max_reach = max(max_reach, f.solve(foot, goal, poles[foot], angles[foot]))
        return clean(result), dict(error_history=errors, unreachable_mm=round(1000 * max_reach, 5))
    finally:
        rig.arm.animation_data.action = before
        if disposable is not None and not disposable.users:
            bpy.data.actions.remove(disposable)
        scene.frame_start, scene.frame_end = first, last
        scene.frame_set(t0)
