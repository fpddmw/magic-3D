"""Retarget Quaternius UAL1 to the C3 humanoids and bake ground/grip constraints."""

import argparse
import json
import hashlib
import subprocess
import sys
from pathlib import Path

if "--curve-worker" in sys.argv:
    sys.dont_write_bytecode = True
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    sys.path.append(
        str(Path(__file__).resolve().parents[2] / ".local/char3d/venv/lib/python3.11/site-packages")
    )

import numpy as np
from scipy.interpolate import PchipInterpolator
from scipy.spatial import ConvexHull
from scipy.spatial.transform import Rotation, Slerp

from rig_and_bake_characters import ASSETS, BLENDER, ROOT, accessor, glb_read

SOURCE = ROOT / ".local/motion_lib/ual1/glTF/AnimationLibrary_Godot_Standard.gltf"
OUTPUT = ROOT / "game/assets/animations"
YAW = np.diag([-1.0, 1.0, -1.0])
REFLECT = np.diag([-1.0, 1.0, 1.0])
BEATS = ("windup_start", "omen_peak", "commit_release", "recovery_start", "recovery_end")
ROLE_CLIPS = {
    "mage": {
        "idle": "Idle_Loop", "move": "Walk_Loop", "cast": "Idle_Loop", "dodge": "Roll",
        "channel_loop": "Idle_Loop", "channel_release": "Idle_Loop", "channel_interrupted": "Hit_Chest",
        "cast_t1_quick": "Idle_Loop", "cast_t3_ritual": "Idle_Loop",
    },
    "stone_knight": {
        "idle": "Idle_Loop",
        "move": "Walk_Formal_Loop",
        "heavy_cleave": "Idle_Loop",
        "stagger": "Hit_Chest",
        "poise_break": "Hit_Chest",
    },
}
LOOPS = {"idle", "move", "channel_loop"}
# Each row keys the pelvis/step and the equipped arm together in the same Blender Action timebase.
# Body: x, drop, z, pelvic yaw/lean, chest yaw/pitch, stepping foot z/lift.
# Arm: clavicle, elevation, spread, roll, elbow, pronation, wrist.
REST_BODY = (0,)*9
MAGE_READY = (2,3,17,-8,59,-34,4)
SWORD_READY = (1,-9,21,-13,28,-17,-34)
HOLD = ((.015,-.047,.03,-8,3,-9,2,-.065,0), (5,15,23,-14,78,-36,7))
EXTENDED_KEYS = {
    "channel_loop": [(0,*HOLD), (24,(.005,-.058,.018,-5,4,-6,4,-.078,.015),(6,20,24,-12,73,-34,10)),
                     (48,(-.01,-.041,.008,-3,1,-5,-1,-.085,0),(5,22,22,-11,70,-38,6)),
                     (72,(.005,-.052,.025,-6,3,-8,2,-.071,.008),(4,17,21,-14,75,-35,4)), (96,*HOLD)],
    "channel_release": [(0,*HOLD),(6,(.015,-.055,.043,-11,4,-14,4,-.08,0),(5,13,26,-18,94,-28,6)),
                        (16,(-.024,-.035,-.05,12,-6,15,-8,-.09,0),(7,60,19,-3,27,-34,-45)),
                        (25,(-.014,-.025,-.03,6,-3,8,-5,-.05,.02),(4,41,20,-6,35,-30,-21)),
                        (42,REST_BODY,MAGE_READY)],
    "channel_interrupted": [(0,*HOLD),(7,(-.025,-.025,.065,-10,10,-15,12,.035,.025),(0,-9,36,-19,80,-33,18)),
                            (20,(.035,-.105,.13,-6,7,-8,8,.21,0),(-2,-15,39,-17,69,-36,15)),
                            (35,(.015,-.054,.07,-2,3,-4,4,.12,.035),(1,-4,28,-12,65,-34,6)),(52,REST_BODY,MAGE_READY)],
    "cast_t1_quick": [(0,REST_BODY,MAGE_READY),(8,(.01,-.018,.018,-6,2,-7,2,-.03,0),(2,7,23,-12,77,-26,7)),
                      (17,(-.012,-.024,-.026,7,-4,10,-5,-.045,0),(5,45,21,-3,34,-33,-31)),
                      (28,REST_BODY,MAGE_READY)],
    "cast_t3_ritual": [(0,REST_BODY,MAGE_READY),(34,(.02,-.08,.055,-12,7,-14,6,-.1,.015),(5,17,32,-19,92,-32,10)),
                       (92,(.035,-.082,.062,-15,4,-18,1,-.13,0),(9,64,34,-16,73,-43,12)),
                       (132,(.025,-.052,.035,-10,-5,-11,-9,-.13,0),(12,102,32,-10,47,-38,9)),
                       (148,(-.03,-.065,-.065,12,-8,16,-9,-.14,0),(7,68,24,-4,26,-34,-44)),
                       (161,(-.013,-.03,-.035,6,-4,7,-3,-.07,.025),(5,42,21,-5,39,-34,-18)),
                       (174,REST_BODY,MAGE_READY)],
    "poise_break": [(0,REST_BODY,SWORD_READY),(11,(-.07,-.10,.10,-12,13,-15,17,.12,.08),(0,-14,35,-20,56,-32,-5)),
                    (32,(.04,-.36,.16,-14,-13,-9,-15,.46,0),(5,30,38,-14,60,-34,10)),
                    (48,(.055,-.43,.18,-13,-21,-10,-17,.46,0),(8,47,38,-18,60,-43,8)),
                    (92,(.047,-.429,.17,-12,-18,-10,-13,.46,0),(7,45,36,-19,64,-41,8)),
                    (112,(.028,-.29,.10,-6,-9,-6,-7,.30,.04),(5,21,31,-15,52,-29,-2)),
                    (142,REST_BODY,SWORD_READY)],
}
BEAT_FRAMES = {"cast": (1, 32, 48, 55, 72), "heavy_cleave": (1, 54, 68, 80, 130)}
ACTION_FRAMES = {"cast": 73, "heavy_cleave": 131, "dodge": 39, "stagger": 46}
ACTION_FRAMES.update({clip: rows[-1][0] for clip, rows in EXTENDED_KEYS.items()})
BEAT_FRAMES.update(cast_t1_quick=(1,8,14,18,27), cast_t3_ritual=(1,132,144,156,173),
                   channel_release=(1,6,12,20,41))
SOURCE_BONES = {
    "Hips": "hips",
    "Spine": "spine.001",
    "Chest": "spine.002",
    "UpperChest": "spine.003",
    "Neck": "neck",
    "Head": "head",
}
LIMBS = {
    "Shoulder": "shoulder",
    "UpperArm": "upper_arm",
    "LowerArm": "forearm",
    "Hand": "hand",
    "UpperLeg": "thigh",
    "LowerLeg": "shin",
    "Foot": "foot",
    "Toes": "toe",
}
for side in ("Left", "Right"):
    for target, source in LIMBS.items():
        SOURCE_BONES[side + target] = source + "." + side[0]


def unit(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1.0e-10)


def align(old, new):
    a, b = unit(old), unit(new)
    cross = np.cross(a, b)
    if np.linalg.norm(cross) < 1.0e-7:
        if np.dot(a, b) > 0:
            return np.eye(3)
        cross = np.cross(a, np.eye(3)[np.argmin(abs(a))])
    return Rotation.from_rotvec(unit(cross) * np.arccos(np.clip(a @ b, -1, 1))).as_matrix()


def mix(a, b, w):
    if w <= 0:
        return a
    if w >= 1:
        return b
    return Rotation.from_rotvec(Rotation.from_matrix(b @ a.T).as_rotvec() * w).as_matrix() @ a


def smooth(x):
    x = np.clip(x, 0, 1)
    return x * x * (3 - 2 * x)


def tr(values):
    if "matrix" in values:
        return np.array(values["matrix"]).reshape(4, 4).T
    out = np.eye(4)
    out[:3, :3] = Rotation.from_quat(values.get("rotation", (0, 0, 0, 1))).as_matrix()
    out[:3, 3] = values.get("translation", (0, 0, 0))
    return out


class Gltf:
    def __init__(self, path):
        if path.suffix == ".glb":
            self.doc, self.raw = glb_read(path)
        else:
            self.doc = json.loads(path.read_text())
            self.raw = bytes(8) + (path.parent / self.doc["buffers"][0]["uri"]).read_bytes()
        self.nodes = self.doc["nodes"]
        self.index = {node.get("name"): i for i, node in enumerate(self.nodes)}
        self.parent = {child: i for i, n in enumerate(self.nodes) for child in n.get("children", ())}
        self.rest = np.array([tr(node) for node in self.nodes])
        self.global_rest = self.globals(self.rest)
        self.clips = {}
        for anim in self.doc.get("animations", []):
            channels = []
            length = 0
            for channel in anim["channels"]:
                sampler = anim["samplers"][channel["sampler"]]
                target = channel["target"]
                kind = target["path"]
                if kind not in ("rotation", "translation"):
                    continue
                times = self.data(sampler["input"]).ravel().astype(float)
                values = self.data(sampler["output"]).astype(float)
                motion = (
                    Slerp(times, Rotation.from_quat(values))
                    if kind == "rotation" and len(times) > 1
                    else None
                )
                channels.append((target["node"], kind, times, values, motion))
                length = max(length, times[-1])
            self.clips[anim["name"]] = (length, channels)

    def data(self, index):
        return accessor(self.doc, self.raw, index)

    def globals(self, local):
        output = {}

        def resolve(i):
            if i not in output:
                output[i] = resolve(self.parent[i]) @ local[i] if i in self.parent else local[i]
            return output[i]

        return np.array([resolve(i) for i in range(len(local))])

    def pose(self, name, t):
        length, channels = self.clips[name]
        local = self.rest.copy()
        for index, kind, times, values, quats in channels:
            at = np.clip(t * length, times[0], times[-1])
            if kind == "rotation":
                local[index, :3, :3] = (
                    quats(at).as_matrix() if quats else Rotation.from_quat(values[0]).as_matrix()
                )
            else:
                local[index, :3, 3] = [np.interp(at, times, col) for col in values.T]
        return self.globals(local)


def capsule_contract(knight):
    # Radii in metres, including the larger shoulder shell on the 2.20 m mesh.
    if knight:
        return (
            [
                ("Head", "Head", 0.166, 1, 0.20),
                ("Chest", "Neck", 0.278, 1, 0),
                ("Hips", "Chest", 0.235, 0.7, 0),
            ]
            + [
                (side + a, side + b, radius, section, 0)
                for side in ("Left", "Right")
                for a, b, radius, section in (
                    ("Shoulder", "UpperArm", 0.226, 1),
                    ("UpperArm", "LowerArm", 0.205, 0.60),
                )
            ]
            + [("RightLowerArm", "RightHand", 0.116, 0.88, 0)]
        )
    return (
        [("Head", "Head", 0.123, 1, 0.16), ("Chest", "Neck", 0.172, 1, 0), ("Hips", "Chest", 0.195, 0.7, 0)]
        + [
            (side + a, side + b, radius, section, 0)
            for side in ("Left", "Right")
            for a, b, radius, section in (
                ("Shoulder", "UpperArm", 0.139, 1),
                ("UpperArm", "LowerArm", 0.112, 0.72),
            )
        ]
        + [("RightLowerArm", "RightHand", 0.070, 0.89, 0)]
    )


# Frames for FK segment swing; local +Y points from wrist towards fingers.
HAND_BASIS = np.diag([1.0, -1.0, -1.0])


def rx(angle):
    return Rotation.from_euler("x", angle, degrees=True).as_matrix()


def ry(angle):
    return Rotation.from_euler("y", angle, degrees=True).as_matrix()


def rz(angle):
    return Rotation.from_euler("z", angle, degrees=True).as_matrix()


class Actor:
    action_keys = EXTENDED_KEYS

    def __init__(self, name, source):
        self.name, self.source = name, source
        self.channels = {}
        self.samples = {}
        self.knight = name == "stone_knight"
        self.asset = Gltf(ASSETS / (name + ".glb"))
        self.id = self.asset.index
        self.joints = self.asset.doc["skins"][0]["joints"]
        self.bones = list(self.joints)
        self.bones.sort(key=self.depth)
        self.secondary = {i for i in self.bones if self.asset.nodes[i]["name"].startswith(("Mantle", "RearHem"))}
        self.rest = self.asset.global_rest
        self.ref = source.pose("A_TPose", 0.5)
        self.grip = self.asset.rest[self.id["SwordSocket" if self.knight else "StaffSocket"]]
        prop_name = "stone_greatsword" if self.knight else "mage_staff"
        prop = Gltf(ASSETS / (prop_name + ".glb"))
        prop_xyz = prop.data(prop.doc["meshes"][0]["primitives"][0]["attributes"]["POSITION"])
        self.ends = prop_xyz[:, 1].min(), prop_xyz[:, 1].max()
        self.prop_hull = prop_xyz[ConvexHull(prop_xyz).vertices]
        self.capsules = capsule_contract(self.knight)
        attr = self.asset.doc["meshes"][0]["primitives"][0]["attributes"]
        vertices = self.asset.data(attr["POSITION"])
        self.skin_joints = self.asset.data(attr["JOINTS_0"])
        self.weights = self.asset.data(attr["WEIGHTS_0"])
        if "JOINTS_1" in attr:
            self.skin_joints = np.hstack((self.skin_joints,self.asset.data(attr["JOINTS_1"])))
            self.weights = np.hstack((self.weights,self.asset.data(attr["WEIGHTS_1"])))
        binds = (
            self.asset.data(self.asset.doc["skins"][0]["inverseBindMatrices"])
            .reshape(-1, 4, 4)
            .transpose(0, 2, 1)
        )
        self.bound = np.einsum(
            "nijk,nk->nij", binds[self.skin_joints], np.column_stack((vertices, np.ones(len(vertices))))
        )
        self.feet = vertices[:, 1] < (0.195 if self.knight else 0.152)
        self.neutral = self.model_pose("idle", 0, 120)

    def depth(self, i):
        if i not in self.asset.parent:
            return 0
        return 1 + self.depth(self.asset.parent[i])

    def sample(self, name, t, mirror):
        actual = self.source.pose(name, t)
        result = self.rest.copy()
        conv = REFLECT @ YAW if mirror else YAW
        for bone, key in SOURCE_BONES.items():
            i = self.id[bone]
            if mirror and key.endswith((".R", ".L")):
                key = key[:-1] + ("L" if key[-1] == "R" else "R")
            j = self.source.index["DEF-" + key]
            target_base = self.rest[i, :3, :3]
            if bone.endswith(("UpperArm", "LowerArm", "Hand", "UpperLeg", "LowerLeg", "Foot", "Toes")):
                target_base = align(target_base[:, 1], conv @ self.ref[j, :3, 1]) @ target_base
            delta = conv @ actual[j, :3, :3] @ self.ref[j, :3, :3].T @ conv.T
            result[i, :3, :3] = delta @ target_base
        return result

    def fit_robe(self, pose, upper_travel, lower_travel):
        """Fit the source leg motion to the calibrated coat without changing its phase."""
        original = pose.copy()
        for bone in self.bones:
            name = self.asset.nodes[bone]["name"]
            if not name.endswith(("UpperLeg", "LowerLeg", "Foot", "Toes")):
                continue
            parent = self.asset.parent[bone]
            local = original[parent, :3, :3].T @ original[bone, :3, :3]
            weight = upper_travel if name.endswith("UpperLeg") else lower_travel
            pose[bone, :3, :3] = pose[parent, :3, :3] @ mix(self.asset.rest[bone, :3, :3], local, weight)

    def model_pose(self, clip, frame, total):
        """Direct FK in the actor's anatomical frame; wrists have rotational tracks only."""
        u = frame / total
        wave = np.sin(2 * np.pi * u)
        source = self.sample(ROLE_CLIPS[self.name][clip], u, False)
        m = self.rest.copy()
        pelvis = self.id["Hips"]
        idle = self.sample("Idle_Loop", u if clip == "idle" else 0, False)

        def delta(name, pose, amount):
            i = self.id[name]
            return mix(np.eye(3), pose[i, :3, :3] @ self.rest[i, :3, :3].T, amount)

        def place(name, mat):
            m[self.id[name], :3, :3] = mat @ self.rest[self.id[name], :3, :3]

        def pose_xyz(name):
            i = self.id[name]
            p = self.asset.parent[i]
            m[i, :3, 3] = m[p, :3, 3] + m[p, :3, :3] @ self.asset.rest[i, :3, 3]

        def curve(keys):
            times, values = zip(*keys)
            group = clip + ("/arm" if len(values[0]) == 7 else "/body")
            if group in self.samples:
                return self.samples[group][round(frame * 2)]
            self.channels[group] = {"times": list(times), "values": np.asarray(values).tolist()}
            return PchipInterpolator(times, values, axis=0)(frame)

        # Pelvis shift (m), local winding (degrees), lead foot advance and lift.
        shift = np.zeros(3)
        yaw = lean = side = chest_yaw = chest_pitch = 0
        foot = np.zeros((2, 2))  # left/right, z and lift
        if clip in self.action_keys:
            wx, drop, z, yaw, lean, chest_yaw, chest_pitch, step_z, step_y = curve(
                [(t, body) for t, body, arm in self.action_keys[clip]])
            foot[int(clip in ("channel_interrupted", "poise_break"))] = [step_z, step_y]
            shift = np.array([wx, drop, z])
        elif clip == "cast":
            wx, drop, z, yaw, lean, chest_yaw, chest_pitch, foot[0, 0], foot[0, 1] = curve(
                [
                    (0, [0, 0, 0, 0, 0, 0, 0, 0, 0]),
                    (16, [0.01, -0.016, 0.018, -4, 3, -5, 2, -0.018, 0.018]),
                    (32, [0.024, -0.040, 0.048, -10, 5, -11, 4, -0.071, 0]),
                    (45, [0.025, -0.045, 0.054, -13, 6, -15, 5, -0.074, 0]),
                    (48, [0.019, -0.040, 0.035, -8, 3, -10, 3, -0.074, 0]),
                    (55, [-0.020, -0.028, -0.044, 9, -6, 14, -8, -0.074, 0]),
                    (61, [-0.014, -0.026, -0.035, 7, -4, 9, -5, -0.074, 0]),
                    (67, [-0.005, -0.017, -0.015, 2, -1, 3, -2, -0.042, 0.021]),
                    (total, [0, 0, 0, 0, 0, 0, 0, 0, 0]),
                ]
            )
            shift = np.array([wx, drop, z])
        elif clip == "heavy_cleave":
            wx, drop, z, yaw, lean, chest_yaw, chest_pitch, foot[0, 0], foot[0, 1] = curve(
                [
                    (0, [0, 0, 0, 0, 0, 0, 0, 0, 0]),
                    (22, [0.024, -0.021, 0.015, -6, 1, -7, 2, 0, 0]),
                    (39, [0.051, -0.062, 0.055, -16, 3, -14, 4, -0.07, 0.065]),
                    (54, [0.061, -0.095, 0.084, -23, 4, -21, 5, -0.23, 0.025]),
                    (61, [0.025, -0.094, -0.006, -5, -2, -8, 2, -0.27, 0]),
                    (68, [-0.051, -0.118, -0.13, 23, -11, 19, -9, -0.27, 0]),
                    (74, [-0.056, -0.125, -0.142, 26, -13, 23, -13, -0.27, 0]),
                    (80, [-0.052, -0.115, -0.136, 25, -11, 20, -11, -0.27, 0]),
                    (98, [-0.030, -0.057, -0.085, 13, -6, 10, -5, -0.27, 0]),
                    (113, [-0.008, -0.023, -0.037, 4, -2, 3, -2, -0.14, 0.06]),
                    (total, [0, 0, 0, 0, 0, 0, 0, 0, 0]),
                ]
            )
            shift = np.array([wx, drop, z])
        elif clip == "stagger":
            wx, drop, z, yaw, lean, chest_yaw, chest_pitch, foot[1, 0], foot[1, 1] = curve(
                [
                    (0, [0, 0, 0, 0, 0, 0, 0, 0, 0]),
                    (7, [-0.034, -0.024, 0.038, -3, 8, -6, 13, 0.015, 0.018]),
                    (14, [-0.010, -0.055, 0.108, -8, 12, -9, 15, 0.19, 0.080]),
                    (22, [0.035, -0.090, 0.155, -9, 7, -8, 7, 0.30, 0]),
                    (29, [0.038, -0.063, 0.139, -7, 4, -4, 3, 0.30, 0]),
                    (38, [0.012, -0.030, 0.066, -3, 1, -1, 1, 0.17, 0.049]),
                    (total, [0, 0, 0, 0, 0, 0, 0, 0, 0]),
                ]
            )
            shift = np.array([wx, drop, z])
        elif clip == "move":
            shift[0] = (0.026 if self.knight else 0.012) * wave
        if clip == "dodge":
            # Carry the UAL full forward revolution. Blend at the ends only,
            # where both the source and target are on the upright branch.
            entry = min(smooth(frame / 7), smooth((total - frame) / 6))
            for i in self.bones:
                m[i, :3, :3] = mix(self.neutral[i, :3, :3], source[i, :3, :3], entry)
            # The long equipped robe needs a more open tuck than the unencumbered UAL roll.
            self.fit_robe(m, .82 - .32 * entry, .66 - .48 * entry)
            torso = m[self.id["UpperChest"], :3, :3] @ self.rest[self.id["UpperChest"], :3, :3].T
        else:
            basal = source if clip in ("move", "stagger", "channel_interrupted", "poise_break") else idle
            amount = 0.54 if clip == "move" else 0.14
            body = ry(yaw) @ rx(lean)
            for name, factor in [
                ("Hips", 0),
                ("Spine", 0.25),
                ("Chest", 0.60),
                ("UpperChest", 1),
                ("Neck", 0.60),
                ("Head", 0.30),
            ]:
                orient = body @ ry(chest_yaw * factor) @ rx(chest_pitch * factor) @ delta(name, basal, amount)
                place(name, orient)
            torso = m[self.id["UpperChest"], :3, :3] @ self.rest[self.id["UpperChest"], :3, :3].T
            if clip == "move":
                gait = source.copy()
                if not self.knight:
                    self.fit_robe(gait, 0.65, 0.34)
                for side_name in ("Left", "Right"):
                    for part in ("UpperLeg", "LowerLeg", "Foot", "Toes"):
                        i = self.id[side_name + part]
                        m[i, :3, :3] = gait[i, :3, :3]
            # Free arm follows the chest and counters the weapon, with the elbow
            # bent close to the ribs even at full sword anticipation.
            lsw = -wave * 14 if clip == "move" else -chest_yaw * 0.48
            draw = max(-chest_yaw, 0.0)
            follow = max(chest_yaw, 0.0)
            upper = torso @ rz((-10 if self.knight else -9) - 0.32 * follow) @ rx(6 + lsw + 0.47 * draw)
            fore = upper @ ry(-0.52 * draw) @ rx(17 + 2.1 * draw + 0.85 * follow)
            self.set_arm(m, "Left", upper, fore, fore @ HAND_BASIS)
        # Seven rig-space controls: clavicle lift, upper arm elevation/abduction,
        # humeral roll, elbow flexion, forearm pronation and wrist flexion.
        rest = (
            np.array([2, 3, 17, -8, 59, -34, 4])
            if not self.knight
            else np.array([1, -9, 21, -13, 28, -17, -34])
        )
        controls = rest.copy()
        if clip in self.action_keys:
            controls = curve([(t, arm) for t, body, arm in self.action_keys[clip]])
        elif clip == "idle":
            controls = controls + wave * np.array([0.55, 0.65, 0.16, 0, -0.4, 0.3, 0.35])
        elif clip == "move":
            controls = controls + np.array(
                [
                    0.65 * wave,
                    (-8 if self.knight else -5) * wave,
                    0.8 * wave,
                    0,
                    2 * wave,
                    1.2 * wave,
                    -0.8 * wave,
                ]
            )
        elif clip == "cast":
            controls = curve(
                [
                    (0, rest),
                    (17, [0.7, -7, 18, -9, 75, -12, 12]),
                    (32, [2, 4, 22, -16, 90, -30, 7]),
                    (46, [4, 13, 26, -18, 99, -25, 8]),
                    (48, [5, 26, 25, -10, 76, -29, -8]),
                    (55, [7, 62, 18, -2, 22, -32, -47]),
                    (60, [5, 58, 17, -3, 26, -31, -47]),
                    (66, [2, 32, 16, -6, 46, -10, -15]),
                    (total, rest),
                ]
            )
        elif clip == "heavy_cleave":
            controls = curve(
                [
                    (0, rest),
                    (22, [2, -16, 25, -11, 50, -17, -21]),
                    (39, [9, 6, 40, -8, 86, -58, -25]),
                    (54, [5, 33, 28, 7, 96, -72, -9]),
                    (60, [7, 43, 26, -3, 82, -61, -21]),
                    (68, [2, 33, 18, -22, 38, -48, -54]),
                    (74, [3, 33, 23, -32, 25, -39, -61]),
                    (80, [3, 32, 27, -31, 22, -31, -62]),
                    (100, [0, 13, 24, -23, 25, -22, -50]),
                    (total, rest),
                ]
            )
        elif clip == "stagger":
            controls = curve(
                [
                    (0, rest),
                    (8, [-3, -19, 24, -15, 30, -16, -30]),
                    (17, [-2, -21, 33, -23, 34, -34, -25]),
                    (25, [1, -17, 34, -25, 40, -32, -21]),
                    (36, [1, -10, 24, -18, 34, -20, -27]),
                    (total, rest),
                ]
            )
        elif clip == "dodge":
            controls = curve(
                [
                    (0, rest),
                    (4, [-1, 16, 22, -11, 72, -38, 3]),
                    (8, [-3, 30, 25, -14, 80, -64, -1]),
                    (12, [-4, 39, 21, -16, 85, -84, -2]),
                    (16, [-3, 39, 17, -14, 83, -91, -4]),
                    (20, [-2, 38, 18, -16, 80, -88, -2]),
                    (24, [-2, 38, 20, -18, 78, -80, 1]),
                    (29, [-1, 28, 21, -13, 73, -65, 1]),
                    (34, [-2, 12, 17, -6, 67, -42, 1]),
                    (total, rest),
                ]
            )
        lift, elev, spread, roll, flex, pronate, tip = controls
        clavicle = torso @ rz(lift)
        place("RightShoulder", clavicle)
        upper = clavicle @ rz(spread) @ rx(elev) @ ry(roll)
        fore = upper @ rx(flex)
        hand = fore @ ry(pronate) @ rx(tip) @ HAND_BASIS
        self.set_arm(m, "Right", upper, fore, hand)
        if clip != "dodge":
            place("LeftShoulder", torso @ rz(-lift * 0.23))
        m[pelvis, :3, 3] = self.rest[pelvis, :3, 3] + shift
        if clip not in ("move", "dodge"):
            m[pelvis, 1, 3] -= 0.023 if self.knight else 0.012
        for i in self.bones:
            name = self.asset.nodes[i]["name"]
            if name not in ("Root", "Hips"):
                pose_xyz(name)
        if clip not in ("move", "dodge"):
            for k, side_name in enumerate(("Left", "Right")):
                self.plant_leg(m, side_name, foot[k])
            if not self.knight:
                self.fit_robe(m, 0.34, 0.21)
                if clip == "cast":
                    lead = self.sample("Walk_Loop", 0.86, False)
                    self.fit_robe(lead, 0.65, 0.34)
                    step = 0.72 * smooth(frame / 32) * smooth((total - frame) / 15)
                    for leg in ("Left", "Right"):
                        for joint in ("UpperLeg", "LowerLeg", "Foot", "Toes"):
                            idx = self.id[leg + joint]
                            m[idx, :3, :3] = mix(m[idx, :3, :3], lead[idx, :3, :3], step)
                for side_name in ("Left", "Right"):
                    for suffix in ("LowerLeg", "Foot", "Toes"):
                        pose_xyz(side_name + suffix)
        for i in self.bones:
            if i in self.secondary:
                m[i] = m[self.asset.parent[i]] @ self.asset.rest[i]
        return m

    def set_arm(self, m, side, upper, fore, hand):
        for part, child, rot in (("UpperArm", "LowerArm", upper), ("LowerArm", "Hand", fore)):
            i, j = self.id[side + part], self.id[side + child]
            old = self.rest[j, :3, 3] - self.rest[i, :3, 3]
            m[i, :3, :3] = rot @ align(old, [0, -1, 0]) @ self.rest[i, :3, :3]
        m[self.id[side + "Hand"], :3, :3] = hand

    def plant_leg(self, m, side, foot):
        """Support-foot targets stay fixed through weight transfer and impact."""
        thigh, knee, ankle, toes = [self.id[side + s] for s in ("UpperLeg", "LowerLeg", "Foot", "Toes")]
        h = m[thigh, :3, 3]
        end = self.rest[ankle, :3, 3] + np.array([0, foot[1], foot[0]])
        a = self.rest[knee, :3, 3] - self.rest[thigh, :3, 3]
        b = self.rest[ankle, :3, 3] - self.rest[knee, :3, 3]
        d = unit(end - h)
        distance = min(np.linalg.norm(end - h), np.linalg.norm(a) + np.linalg.norm(b) - 0.0001)
        along = (a @ a - b @ b + distance**2) / (2 * distance)
        pole = np.array([0.12 if side == "Right" else -0.12, 0, -1.0])
        bend = h + d * along + unit(pole - d * (pole @ d)) * np.sqrt(max(0, a @ a - along**2))
        m[thigh, :3, :3] = align(a, bend - h) @ self.rest[thigh, :3, :3]
        m[knee, :3, :3] = align(b, end - bend) @ self.rest[knee, :3, :3]
        for i in (knee, ankle, toes):
            parent = self.asset.parent[i]
            m[i, :3, 3] = m[parent, :3, 3] + m[parent, :3, :3] @ self.asset.rest[i, :3, 3]

    def grounded_min(self, m, roll):
        selected = slice(None) if roll else self.feet
        matrices = m[np.array(self.joints)[self.skin_joints[selected]], 1, :]
        return np.einsum("nik,nik,ni->n", matrices, self.bound[selected], self.weights[selected]).min()

    def bake(self, clip):
        length = self.source.clips[ROLE_CLIPS[self.name][clip]][0]
        total = ACTION_FRAMES.get(clip, round(length * 60))
        rotations = {
            self.asset.nodes[i]["name"]: [] for i in self.bones if i not in self.secondary and self.asset.nodes[i]["name"] != "Root"
        }
        hips = []
        steps = total * (2 if clip == "dodge" else 1)
        for tick in range(steps + 1):
            frame = tick * total / steps
            m = self.model_pose(clip, frame, total)
            caster = clip == "dodge"
            rise = 0.012 - self.grounded_min(m, caster)
            if caster:
                # The carved crown projects beyond the staff axis. Transfer a
                # few millimetres through the pelvis at the lowest part of the roll.
                grip = m[self.id["RightHand"]] @ self.grip
                floor_lift = 0.006 - (self.prop_hull @ grip[1, :3] + grip[1, 3]).min()
                rise = 0.5 * (rise + floor_lift + np.hypot(rise - floor_lift, 0.002))
            for i in self.bones:
                if i != self.id["Root"]:
                    m[i, 1, 3] += rise
            for name, values in rotations.items():
                i = self.id[name]
                parent = self.asset.parent[i]
                values.append(Rotation.from_matrix(m[parent, :3, :3].T @ m[i, :3, :3]).as_quat())
            i = self.id["Hips"]
            p = m[self.asset.parent[i]]
            hips.append(p[:3, :3].T @ (m[i, :3, 3] - p[:3, 3]))
        if clip in LOOPS:
            hips[-1] = hips[0]
            for values in rotations.values():
                values[-1] = values[0]
        return total, hips, rotations


def resource(actor, *, clips=None, destination=None):
    clips = tuple(ROLE_CLIPS[actor.name] if clips is None else clips)
    lines = [f'[gd_resource type="AnimationLibrary" load_steps={1 + len(clips)} format=3]', ""]
    for clip in clips:
        total, hips, rot = actor.bake(clip)
        print(actor.name, clip, total, flush=True)
        lines.extend(
            (
                f'[sub_resource type="Animation" id="{clip}"]',
                f'resource_name = "{clip}"',
                f"length = {total / 60:.10f}",
                "step = 0.016666666667",
                f"loop_mode = {int(clip in LOOPS)}",
            )
        )
        if clip in BEAT_FRAMES:
            markers = ", ".join(
                '{"color": Color(1, 1, 1, 1), "name": &"%s", "time": %.10f}' % (beat, f / 60)
                for beat, f in zip(BEATS, BEAT_FRAMES[clip])
            )
            lines.append(f"markers = [{markers}]")
        for i, (name, kind, track) in enumerate(
            [("Hips", "position_3d", hips)] + [(key, "rotation_3d", values) for key, values in rot.items()]
        ):
            key_data = ", ".join(
                ", ".join(
                    (f"{frame * total / (60 * (len(track) - 1)):.10f}", "1", *[f"{v:.8g}" for v in values])
                )
                for frame, values in enumerate(track)
            )
            lines.extend(
                (
                    f'tracks/{i}/type = "{kind}"',
                    f"tracks/{i}/imported = true",
                    f"tracks/{i}/enabled = true",
                    f'tracks/{i}/path = NodePath("Skeleton3D:{name}")',
                    f"tracks/{i}/interp = 1",
                    f"tracks/{i}/loop_wrap = true",
                    f"tracks/{i}/keys = PackedFloat32Array({key_data})",
                )
            )
        lines.append("")
    maps = ",\n".join(f'&"{clip}": SubResource("{clip}")' for clip in clips)
    lines.extend(
        (
            "[resource]",
            f"_data = {{\n{maps}\n}}",
            'metadata/source = "cc0_retargeted_ual1"',
            f'metadata/target_rig = "{actor.name}"',
            "",
        )
    )
    path = destination or OUTPUT / (actor.name + "_motions.tres")
    path.write_text("\n".join(lines))


def curve_worker(folder):
    """Author real editable Blender Actions and sample their Bezier handles at 120 Hz."""
    import bpy

    spec = json.loads((folder / "keys.json").read_text())
    result = {}
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = 60
    names = {
        "arm": (
            "clavicle_lift",
            "shoulder_elevation",
            "shoulder_spread",
            "humeral_roll",
            "elbow_flexion",
            "pronation",
            "wrist_flexion",
        ),
        "body": (
            "weight_x",
            "pelvis_drop",
            "weight_z",
            "pelvic_yaw",
            "spine_lean",
            "thoracic_yaw",
            "thoracic_lean",
            "stepping_foot_z",
            "sole_lift",
        ),
    }
    for path, keys in spec.items():
        group = path.split("/")[-1]
        controls = bpy.data.objects.new(path, None)
        bpy.context.collection.objects.link(controls)
        action = bpy.data.actions.new(path)
        controls.animation_data_create().action = action
        times = np.array(keys["times"])
        values = np.array(keys["values"])
        slopes = PchipInterpolator(times, values, axis=0).derivative()(times)
        curves = []
        for index, name in enumerate(names[group]):
            controls[name] = float(values[0, index])
            fc = action.fcurves.new(data_path='["' + name + '"]')
            fc.keyframe_points.add(len(times))
            for k, point in enumerate(fc.keyframe_points):
                x, y = times[k], values[k, index]
                point.co = x, y
                left = (x - times[max(0, k - 1)]) / 3
                right = (times[min(k + 1, len(times) - 1)] - x) / 3
                point.interpolation = "BEZIER"
                point.handle_left_type = point.handle_right_type = "FREE"
                point.handle_left = x - left, y - left * slopes[k, index]
                point.handle_right = x + right, y + right * slopes[k, index]
            fc.update()
            curves.append(fc)
        result[path] = [[float(fc.evaluate(t * 0.5)) for fc in curves] for t in range(2 * int(times[-1]) + 1)]
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(folder / "equipped_controls.blend"))
    (folder / "samples.json").write_text(json.dumps(result))


def check_source():
    pinned = {
        "AnimationLibrary_Godot_Standard.gltf": "0ff075c7ad6855c5c2c37a171592ee8f0d6ab2f58259e2be77a9b63dd8027765",
        "AnimationLibrary_Godot_Standard.bin": "6e65377d81558333c4093dbb144a48fd19019343d82b1a3a7992a98ec0e0543c",
        "../LICENSE": "a2010f343487d3f7618affe54f789f5487602331c0a8d03f49e9a7c547cf0499",
    }
    for name, expected in pinned.items():
        if hashlib.sha256((SOURCE.parent / name).read_bytes()).hexdigest() != expected:
            raise ValueError("Unexpected pinned UAL1 source or CC0 license: " + name)


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument(
        "--role", choices=ROLE_CLIPS, action="append", help="Rebuild the selected humanoid library"
    )
    cli.add_argument("--work", type=Path, default=ROOT / ".local/motion_lib/equipped")
    args = cli.parse_args()
    check_source()
    source = Gltf(SOURCE)
    OUTPUT.mkdir(exist_ok=True)
    contract_path = OUTPUT / "motion_clearance_contract.json"
    contract = json.loads(contract_path.read_text()) if contract_path.exists() else {}
    for name in args.role or ROLE_CLIPS:
        actor = Actor(name, source)
        for key in ROLE_CLIPS[name]:
            if key in ACTION_FRAMES:
                actor.model_pose(key, 0, ACTION_FRAMES[key])
        folder = args.work.resolve() / name
        folder.mkdir(parents=True, exist_ok=True)
        (folder / "keys.json").write_text(json.dumps(actor.channels))
        subprocess.run(
            [
                BLENDER,
                "--background",
                "--factory-startup",
                "--python-exit-code",
                "1",
                "--python",
                Path(__file__).resolve(),
                "--",
                "--curve-worker",
                folder,
            ],
            check=True,
        )
        actor.samples = {
            key: np.array(value) for key, value in json.loads((folder / "samples.json").read_text()).items()
        }
        contract[name] = {"capsules": actor.capsules, "weapon_axis_ends_m": list(map(float, actor.ends))}
        resource(actor)
    contract_path.write_text(json.dumps(contract, indent=2) + "\n")


if __name__ == "__main__":
    np.seterr(over="ignore", invalid="ignore", divide="ignore")
    if "--curve-worker" in sys.argv:
        curve_worker(Path(sys.argv[-1]))
    else:
        main()
