"""Fit the MPFB test skeleton. Directional pose probes and optional UAL motion share one skin."""

from math import cos, pi, radians, sin

import bpy
import numpy as np
from mathutils import Euler, Matrix, Quaternion, Vector

from .body_shape import POSES, SCALE, last_frame

ROOT = "Root"
SOCKET = "StaffSocket"
ARM = "OS.Measure"
Q = Quaternion
V = Vector


def alias(name):
    central = {
        "Hips": "hips",
        "Spine": "spine.001",
        "Spine1": "spine.002",
        "Spine2": "spine.003",
        "Neck": "neck",
        "Head": "head",
    }
    if name in central:
        return "DEF-" + central[name]
    side = "Left" if name.startswith("Left") else "Right"
    stem = name[len(side) :]
    fields = {
        "Shoulder": "shoulder",
        "Arm": "upper_arm",
        "ForeArm": "forearm",
        "Hand": "hand",
        "UpLeg": "thigh",
        "Leg": "shin",
        "Foot": "foot",
        "ToeBase": "toe",
    }
    if stem in fields:
        part = fields[stem]
    else:
        finger = stem[4:-1].lower()
        part = ("" if finger == "thumb" else "f_") + finger + ".0" + stem[-1]
    return "DEF-" + part + "." + side[0]


def chain(bones, name):
    return bones[name]["parent"] or ROOT


def vdir(joints, name):
    a, b = joints[name]
    return (V(b) - V(a)).normalized()


def hand_axes(joints, side="Right"):
    """Anatomical axes. Toward the fingers, from little finger to index, across the palm."""
    f = vdir(joints, side + "Hand")
    up = V(joints[side + "HandIndex1"][0]) - V(joints[side + "HandPinky1"][0])
    across = up.cross(f).normalized()
    up = f.cross(across).normalized()
    return Matrix((across, -f, up)).transposed().to_quaternion()


def grip_frame(joints, controls):
    basis = hand_axes(joints)
    knuckles = (
        sum(
            (V(joints["RightHand" + k + "1"][0]) for k in ("Index", "Middle", "Ring", "Pinky")), V()
        )
        / 4
    )
    position = knuckles + basis @ V(
        ((controls["diameter"] * 0.5 + 16 + controls["offset"]) * 0.001, 0.007, 0)
    )
    return position, basis


def armature(scene, model, xyz, study):
    joints = model.joint_map(xyz)
    if joints["RightArm"][0][0] >= 0 or joints["LeftArm"][0][0] <= 0:
        raise ValueError("上臂左右反向")
    rig = scene.objects.get(ARM)
    if not rig:
        rig = bpy.data.objects.new(ARM, bpy.data.armatures.new(ARM))
        scene.collection.objects.link(rig)
    # Preserve the armature ID across Blender's native memfile undo steps.
    for ob in bpy.context.selected_objects:
        ob.select_set(False)
    rig.data.display_type = "STICK"
    rig.show_in_front = True
    rig["os_part"] = "rig"
    bpy.context.view_layer.objects.active = rig
    rig.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    try:
        eb = rig.data.edit_bones
        base = eb.get(ROOT) or eb.new(ROOT)
        base.head, base.tail = (0, 0, 0), (0, 0, 0.09)
        for name, spec in model.meta["bones"].items():
            b = eb.get(name) or eb.new(name)
            b.head, b.tail = joints[name]
            b.roll = spec["roll"]
            if b.length < 0.0005:
                raise ValueError("骨段过短 · " + name)
        for name in model.meta["bones"]:
            eb[name].parent = eb[chain(model.meta["bones"], name)]
        p, rot = grip_frame(joints, study["controls"])
        socket = eb.get(SOCKET) or eb.new(SOCKET)
        socket.head = p
        socket.tail = p + rot @ V((0, 0, 0.045))
        socket.align_roll(rot @ V((0, 1, 0)))
        socket.parent = eb["RightHand"]
    finally:
        bpy.ops.object.mode_set(mode="OBJECT")
    rig.select_set(False)
    return rig


def bind(obj, rig, weights, names):
    """Exact source influences, renormalized once. Do not bind the root or the socket."""
    for i, key in enumerate(names):
        vg = obj.vertex_groups.new(name=key)
        col = weights[:, i]
        ones = np.flatnonzero(col == 1.0)
        if len(ones):
            vg.add(ones.tolist(), 1, "REPLACE")
        for idx in np.flatnonzero((col > 0) & (col != 1.0)):
            vg.add([int(idx)], float(col[idx]), "REPLACE")
    obj.parent = rig
    mod = obj.modifiers.new("蒙皮 · 原始分区", "ARMATURE")
    mod.object = rig
    mod.use_deform_preserve_volume = False
    obj.modifiers.move(len(obj.modifiers) - 1, 0)


def probe(joints, controls, phase):
    """Independent joint tests. No character performance or intended resting pose."""
    c = controls
    arm = radians(c["lift"] + 39 * phase)
    fore = radians(c["bend"] - 33 + phase * 30)
    wrist = radians(c["wrist_yaw"])
    drift = radians(c["step"]) * phase
    D = {}

    def aim(name, target):
        D[name] = vdir(joints, name).rotation_difference(V(target).normalized())

    aim("RightArm", (-0.34, -sin(arm), -cos(arm)))
    aim("RightForeArm", (-0.25, -cos(fore), sin(fore)))
    phr = Q((0, 0, 1), wrist) @ Q((1, 0, 0), phase * radians(c["tilt"]))
    D["RightHand"] = phr @ hand_axes(joints).inverted()
    # Absolute swings relative to the fitted palm, in degrees. These three calibration
    # diameters are starting poses, never a promise of contact after changing the hand.
    angles = {
        "Index": ((53, 100, 146), (44.6, 88.7, 134), (39, 66, 113)),
        "Middle": ((74, 123, 169), (65.5, 112.5, 159), (54, 94, 140)),
        "Ring": ((63, 110, 156), (51.6, 98, 144), (46, 76, 123)),
        "Pinky": ((36, 71, 117), (26, 55, 100), (16, 43, 78)),
        "Thumb": (
            (35.6, -3.8, 32.6, 39.3, 8, -10.7, 38.4, 7.5, -15.3),
            (38.9, -1.7, 36.3, 37, 4.7, -0.9, 39.4, 7.2, -25.3),
            (43.2, 0.4, 39.8, 34.6, 1.9, 18.6, 40.4, 3.3, -19),
        ),
    }
    for digit, diameters in angles.items():
        swing = [
            np.interp(c["diameter"], (16, 24, 36), keys) * c["curl"] for keys in zip(*diameters)
        ]
        for i in range(3):
            trim = c["curl_" + digit] * (i + 1) / 3
            if digit == "Thumb":
                a, b, d = swing[i * 3 : i * 3 + 3]
                rotation = Euler(tuple(map(radians, (a, b, d - trim))), "XYZ").to_quaternion()
            else:
                rotation = Q((0, 0, 1), radians(swing[i] + trim))
            D["RightHand" + digit + str(i + 1)] = phr @ rotation @ phr.inverted() @ D["RightHand"]
    if drift:
        D["RightUpLeg"] = Q((1, 0, 0), -drift)
        D["RightLeg"] = Q((1, 0, 0), drift * 0.28)
        D["RightFoot"] = Q((1, 0, 0), -drift * 0.32)
        D["LeftArm"] = Q((1, 0, 0), -drift * 0.6)
    return D


def interpolate(knots, t, stepped, translation):
    idx = int(np.searchsorted(knots[:, 0], t, side="right")) - 1
    i = min(len(knots) - 1, max(idx, 0))

    def read(row):
        return V(row[1:4]) if translation else Q((row[4], *row[1:4])).normalized()

    a = read(knots[i])
    if stepped or i != idx or i == len(knots) - 1:
        return a
    f = min(1, max(0, (t - float(knots[i, 0])) / (float(knots[i + 1, 0]) - float(knots[i, 0]))))
    b = read(knots[i + 1])
    return a.lerp(b, f) if translation else a.slerp(b, f)


class Motion:
    """Source frame rotations in Blender space. Transfer swing relative to both rest frames."""

    def __init__(self, model, joints, clip):
        p, motion = model.data, model.meta["ual"]
        ci, self.duration = motion["clips"][clip]
        self.samples = [
            (b, loc, step, p["knots"][i : i + n])
            for c, b, loc, step, i, n in p["tracks"]
            if c == ci
        ]
        self.ids = {name: motion["names"].index(alias(name)) for name in joints}
        self.parents = motion["parents"]
        self.bind, self.pos = self.global_pose(
            [Q((a[3], *a[:3])).normalized() for a in p["bind_q"]], [V(a) for a in p["bind_t"]]
        )
        self.trans = [V(a) for a in p["bind_t"]]
        self.ratio = float(joints["Hips"][0][2]) / self.pos[51].z
        self.align = {ROOT: Q()}
        for name, idx in self.ids.items():
            # Source Blender export: Y runs along each original bone. Take the actual
            # child position where available, so the local roll is not read as swing.
            ends = [i for i, parent in enumerate(self.parents) if parent == idx]
            if name.startswith(("Spine", "Hips", "Neck", "Head")) or name.endswith(
                ("Foot", "ToeBase", "Shoulder")
            ):
                self.align[name] = Q()
                continue
            if name.endswith("Hand"):
                side = name[:-4]
                hand = {
                    k: (self.pos[m], self.pos[m] + self.bind[m] @ V((0, 0.1, 0)))
                    for k, m in self.ids.items()
                }
                self.align[name] = hand_axes(hand, side) @ hand_axes(joints, side).inverted()
                continue
            goal = (
                (self.pos[ends[0]] - self.pos[idx]).normalized()
                if ends
                else self.bind[idx] @ V((0, 1, 0))
            )
            self.align[name] = vdir(joints, name).rotation_difference(goal)

        # A splayed base straightens when aligned to UAL. Preserve the native sole plane
        # and account for the change in the two leg projections once, never per frame.
        def rise(side):
            result = 0
            for k in ("UpLeg", "Leg"):
                name = side + k
                segment = V(joints[name][1]) - V(joints[name][0])
                result += segment.z - (self.align[name] @ segment).z
            return result

        self.leg_rise = (rise("Left") + rise("Right")) * 0.5

    def global_pose(self, rotations, offsets):
        world, pos = {}, {}
        for i in range(len(self.parents) - 1, -1, -1):
            j = self.parents[i]
            q = world[j] if j >= 0 else Q((1, 0, 0), pi / 2)
            world[i] = q @ rotations[i]
            pos[i] = (pos[j] if j >= 0 else V()) + q @ offsets[i]
        return world, pos

    def at(self, t, controls):
        q, v = [None] * len(self.parents), self.trans.copy()
        for b, loc, step, knots in self.samples:
            (v if loc else q)[b] = interpolate(knots, t, step, loc)
        world, pos = self.global_pose(q, v)
        swing = {name: world[i] @ self.bind[i].inverted() for name, i in self.ids.items()}
        delta = {ROOT: world[52] @ self.bind[52].inverted()}
        for name, rot in swing.items():
            align = self.align[name]
            if "Hand" in name and not name.endswith("Hand"):
                # Match the hand's full basis including roll, then allow the source curl
                # within it. Per-finger swing alignment can otherwise twist a phalanx.
                hand = name.split("Hand")[0] + "Hand"
                rel = swing[hand].inverted() @ rot
                rot = swing[hand] @ Q().slerp(rel, controls["flex"])
                align = self.align[hand]
            elif name.endswith(("Leg", "Foot", "ToeBase")):
                # Scale leg swing relative to the pelvis, not the root turn or torso.
                amount = controls["stride"]
                rel = swing["Hips"].inverted() @ rot
                rel = Q().slerp(rel, amount) if amount <= 1 else rel @ Q().slerp(rel, amount - 1)
                rot = swing["Hips"] @ rel
            delta[name] = rot @ align
        # The root alone owns travel. Hips retain only their shift relative to that root.
        travel = (pos[52] - self.pos[52]) * self.ratio
        shift = (pos[51] - pos[52] - delta[ROOT] @ (self.pos[51] - self.pos[52])) * self.ratio
        shift.z += self.leg_rise + controls["datum"] * 0.001
        return delta, travel, shift


def animate(rig, scene, model, xyz, study):
    clip, c = study["pose"], study["controls"]
    joints = model.joint_map(xyz)
    motion = None if clip in POSES else Motion(model, joints, clip)
    scene.render.fps, scene.render.fps_base = SCALE, 1.0
    scene.frame_start, scene.frame_end = 1, last_frame(clip)
    count = scene.frame_end
    basis = {b.name: b.matrix_local.to_quaternion() for b in rig.data.bones}
    keys = {n: [] for n in [ROOT, *joints]}
    tkeys = {"Hips": [], ROOT: []}
    for i in range(count):
        delta, travel, shift = {}, V(), V()
        if motion:
            delta, travel, shift = motion.at(motion.duration * i / max(1, count - 1), c)
        elif clip != "rest":
            delta = probe(joints, c, (1 - cos(i * 2 * pi / (count - 1))) * 0.5 if count > 1 else 0)
        delta.setdefault(ROOT, Q())
        for b in rig.data.bones:
            if b.name == SOCKET:
                continue
            parent_rot = delta[b.parent.name] if b.parent else Q()
            rotation = delta.setdefault(b.name, parent_rot)
            rest = basis[b.name]
            q = rest.inverted() @ parent_rot.inverted() @ rotation @ rest
            if i and q.dot(keys[b.name][-1]) < 0:
                q.negate()
            keys[b.name].append(q.normalized())
        tkeys[ROOT].append(basis[ROOT].inverted() @ travel)
        tkeys["Hips"].append(basis["Hips"].inverted() @ delta[ROOT].inverted() @ shift)
    anim = rig.animation_data_create()
    action = anim.action
    if not action or action.users != 1:
        action = bpy.data.actions.new("Tool." + clip)
        anim.action = action
    else:
        for f in list(action.fcurves):
            action.fcurves.remove(f)
        action.name = "Tool." + clip
    for field, block in (("rotation_quaternion", keys), ("location", tkeys)):
        for name, rows in block.items():
            bone = rig.pose.bones[name]
            bone.rotation_mode = "QUATERNION"
            # Constant channels are needed in a standalone GLB, too.
            for i, col in enumerate(zip(*rows)):
                curve = action.fcurves.new(bone.path_from_id(field), index=i, action_group=name)
                curve.keyframe_points.add(len(rows))
                coords = np.column_stack((np.arange(1, len(rows) + 1), col)).astype(np.float32)
                curve.keyframe_points.foreach_set("co", coords.ravel())
                for key in curve.keyframe_points:
                    key.interpolation = "LINEAR"
                curve.update()
    if action.slots:
        rig.animation_data.action_slot = action.slots[0]
    scene.frame_set(study["frame"])
    bpy.context.view_layer.update()


def rod_transform(rig, length_from_socket):
    # A bone-parented object uses the bone's TAIL. Keep the source rod at its own base.
    return Matrix.Translation(
        (0, -rig.data.bones[SOCKET].length - length_from_socket, 0)
    ) @ Matrix.Rotation(-pi / 2, 4, "X")
