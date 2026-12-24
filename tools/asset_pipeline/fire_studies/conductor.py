"""Pose the repository's 1.8 m figure for the scale study. No gameplay events."""

import argparse
import sys
from math import cos, radians, sin
from pathlib import Path

import bpy
import numpy as np
from mathutils import Quaternion, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from gallery import OUT, ROOT, anchors, light, start

# Waist yaw, head deviation, lean; each arm has upper/lower elevation and azimuth.
# Zero azimuth points out to the side, +90 is ahead of the chest.
POSES = [
    (1, 9, 10, 1, -68, 4, -44, 31, -71, 5, -50, 20),
    (12, 17, 7, 3, -35, 30, 23, 78, -67, 2, -34, 37),
    (21, 18, 9, 3, -14, 48, 15, 87, -62, -3, -36, 30),
    (37, 14, 12, 6, 3, 14, 7, 29, -58, -7, -42, 17),
    (56, 19, 17, 3, -15, 18, 12, 41, -56, 1, -39, 32),
    (79, 14, 5, -3, -11, 32, 28, 60, -41, 24, 6, 96),
    (100, -3, -12, -1, -34, 47, 37, 93, -31, 46, 19, 90),
    (122, -21, -17, 4, -56, 24, -6, 77, -13, 30, 6, 56),
    (143, -28, -12, 3, -47, -4, -28, 34, 11, 8, 20, 22),
    (159, -17, -10, -3, -25, -9, -13, 17, 18, 12, 51, 46),
    (177, -10, -16, -5, -16, 0, -9, 19, 32, 6, 80, 42),
    (188, 6, -4, -3, -7, 9, 32, 34, 48, 45, 77, 118),
    (204, 18, 11, -3, 19, 9, 44, 23, 26, 79, 52, 128),
    (219, 23, 19, 1, 14, 0, 23, 16, -16, 70, 46, 112),
    (245, 25, 9, 6, -9, 16, 6, 34, -41, 50, 17, 98),
    (275, 14, 9, 5, -29, 12, -21, 33, -61, 22, -21, 57),
    (312, 12, 3, 3, -64, 7, -38, 30, -68, 1, -44, 27),
    (358, 9, 1, 2, -68, 3, -45, 31, -70, 1, -48, 19),
]
X, Y, Z = (1, 0, 0), (0, 1, 0), (0, 0, 1)


def rotation(axis, degrees):
    return Quaternion(axis, radians(degrees))


def make_actor():
    bpy.ops.import_scene.gltf(filepath=str(ROOT / "game/assets/models/characters/free_hand/mage.glb"))
    rig = next(o for o in bpy.context.scene.objects if o.type == "ARMATURE")
    rig.location = (0.052, -1.942, 0.003)
    for o in bpy.context.scene.objects:
        if o.type == "MESH" and o.name != "mage_skin":
            o.hide_render = True
    bones = rig.pose.bones

    def set_rot(name, q, frame):
        b = bones[name]
        b.rotation_mode = "QUATERNION"
        m = b.bone.matrix_local.to_quaternion()
        a = m.inverted() @ q @ m
        if a.dot(b.rotation_quaternion) < 0:
            a.negate()
        b.rotation_quaternion = a
        b.keyframe_insert(data_path="rotation_quaternion", frame=frame)

    def bend(side, sign, pose, frame):
        a, u, b, v = map(radians, pose)

        def vector(p, h):
            return Vector((sign * cos(p) * cos(h), cos(p) * sin(h), sin(p)))

        def rotate(name, r, goal):
            bone = side + name
            data = bones[bone].bone
            delta = r @ (data.tail_local - data.head_local).normalized()
            change = delta.rotation_difference(goal)
            set_rot(bone, r.inverted() @ change @ r, frame)
            return change @ r

        upper = rotate("UpperArm", Quaternion(), vector(a, u))
        fore = rotate("LowerArm", upper, vector(b, v))
        rotate("Hand", fore, vector(b - 0.16, v + 0.05))

    # Widen the stance once. Keep the soles planted during the weight transfer.
    rig.location.z -= 0.017
    for pos, sign in [("Left", -1.0), ("Right", 1.0)]:
        set_rot(pos + "UpperLeg", rotation(Y, -sign * 10.0) @ rotation(X, 6.0 - sign * 5.0), 1)
        set_rot(pos + "LowerLeg", rotation(X, -10.0), 1)
        set_rot(
            pos + "Foot",
            rotation(X, 4.0 + sign * 5.0) @ rotation(Y, sign * 10.0) @ rotation(Z, -sign * 9),
            1,
        )
    for k, turn, head, lean, *arms in POSES:
        set_rot("Spine", rotation(Z, turn * 0.52) @ rotation(X, -lean), k)
        set_rot("Chest", rotation(Z, turn * 0.32) @ rotation(Y, -0.17 * turn), k)
        set_rot("UpperChest", rotation(Z, turn * 0.16), k)
        set_rot("Neck", rotation(Z, head * 0.57), k)
        set_rot("Head", rotation(Z, head * 0.43) @ rotation(X, -0.72 * lean), k)
        bend("Left", -1, arms[:4], k)
        bend("Right", 1, arms[4:], k)
    for k in range(1, 365, 5):
        for side, sgn in [("L", 1), ("R", -1)]:
            for j in range(4):
                u = k - j * 4 - sgn * 2
                scale = (0.35 + 0.65 * sin(k * 0.009) ** 2) * (0.55 if j == 0 else 1.0)
                for part in ["RearHem", "Mantle"]:
                    q = rotation(X, scale * (3.0 + 2.53 * cos(u * 0.11 + sgn))) @ rotation(
                        Y, scale * (4.1 * sin(u * 0.058) + 0.72 * sgn)
                    )
                    set_rot(part + side + str(j), q, k)
    return rig


def render_actor(folder, width, count, samples, weights=None, chosen=None, begin=1):
    scene = start("vigil", width, samples)
    scene.frame_end = count
    scene.frame_start = begin
    scene.render.film_transparent = True
    scene.render.use_border = True
    scene.render.use_crop_to_border = True
    scene.render.border_min_x = 0.34
    scene.render.border_max_x = 0.66
    scene.render.border_min_y = 0.0
    scene.render.border_max_y = 0.52
    scene.cycles.max_bounces = 2
    scene.cycles.use_adaptive_sampling = False
    scene.cycles.use_denoising = False
    scene.world.node_tree.nodes["Background"].inputs[0].default_value = (0.066, 0.103, 0.186, 1.0)
    load = make_actor()
    bpy.ops.mesh.primitive_plane_add(size=30, location=(0, 0, -0.004))
    catcher = bpy.context.object
    catcher.is_shadow_catcher = True
    scene.view_layers[0].cycles.use_pass_shadow_catcher = True
    # The bottom of the set receives the figure's moving shadow in a separate pass.

    light("Silver edge", (0.28, 0.57, 1.0), 253.0, (-3.5, 0.86, 4.6), 1.6, (0.0, -2.0, 1.55))
    light("Roof", (0.65, 0.74, 1.0), 68.0, (-0.16, -3.1, 5.5), 3.6, (0.0, -2.0, 0.84))
    backlights = []
    for index, (pos, r, power) in enumerate(anchors("vigil")):
        lamp = light(f"Incident {index}", (1.0, 0.336, 0.062), 0.0, pos, r)
        backlights.append((lamp.data, power))
    folder.mkdir(exist_ok=True, parents=True)
    if weights is not None:
        for i, (lamp, power) in enumerate(backlights):
            for k in range(count):
                lamp.energy = float(power * 0.44 * weights[k, i])
                lamp.keyframe_insert(data_path="energy", frame=k + 1)
    else:
        for lamp, power in backlights:
            lamp.energy = power * 0.13
    scene.frame_set(1)
    scene.render.filepath = str(folder / "caster_")
    bpy.ops.wm.save_as_mainfile(filepath=str(folder / "gesture.blend"), compress=True)
    if chosen:
        for k in chosen:
            scene.frame_set(k)
            hand = load.pose.bones["LeftHand"]
            print("Hand reach", k, load.matrix_world @ hand.head, load.matrix_world @ hand.tail)
            scene.render.filepath = str(folder / f"caster_{k:04d}.exr")
            bpy.ops.render.render(write_still=True)
    else:
        bpy.ops.render.render(animation=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--source")
    parser.add_argument("--start", type=int, default=1)
    parser.add_argument("--frames", type=int, nargs="+")
    parser.add_argument("--samples", type=int, default=48)
    parser.add_argument("--width", type=int, default=1920)
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1 :])
    if args.source:
        folder = OUT / args.source / "figure"
        power = np.load(folder.parent / "lighting.npy")
    else:
        if not args.frames:
            parser.error("Set --source to use the measured light")
        folder = OUT / "pose_study2"
        power = None
    render_actor(
        folder,
        args.width,
        len(power) if power is not None else 358,
        args.samples,
        power,
        args.frames,
        args.start,
    )
