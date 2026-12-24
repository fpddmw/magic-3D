"""Publish one saved fitting through the existing workbench and R14 motion library."""

from pathlib import Path
import sys
import json
import shutil
import bpy

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent.parent / "workbench"))
from studio import form, motion_exchange, motion_fit

import numpy as np


def dressed_frame(rig):
    p = rig.arm.pose.bones["Hips"]
    xf = np.array(
        rig.arm.matrix_world
        @ p.matrix
        @ p.bone.matrix_local.inverted()
        @ rig.arm.matrix_world.inverted()
    )
    axes = np.array([[1, 0, 0, 0], [0, 0, 1, 0], [0, -1, 0, 0], [0, 0, 0, 1.0]])
    return (axes @ xf @ axes.T)[:3, :].tolist()


def costume(rig, game):
    items = {}
    contacts = []
    lower = []
    for name in rig.state()["pattern"]:
        key = "fabric." + name
        cfg = dict(ratio=0.6 if game else 1.0, crease_deg=47)
        if name in ["蓝裙", "前襟", "后襟", "侧襟", "裙边"]:
            lower.append(key)
            cfg.update(
                motion=dict(
                    anchor="Hips",
                    start=[0, 1093, 0],
                    end=[0, 142, 0],
                    envelope_mm=[196, 0, 170],
                    sections=8,
                    frequency=14,
                    drag=0.22,
                    gravity=0.23,
                )
            )
        if game:
            if name in ("左垂袖", "右垂袖", "前襟", "侧襟"):
                cfg.update(
                    ratio=0.43,
                    thickness_mm=1.5,
                    facing_mm=4.0,
                    tint=[0.69, 0.502, 0.297],
                )
            elif name in ("前披", "背披"):
                cfg.update(
                    ratio=0.54,
                    thickness_mm=1.45,
                    facing_mm=3.5,
                    tint=[0.79, 0.658, 0.46],
                )
            elif name == "蓝裙":
                cfg.update(ratio=0.5, thickness_mm=1.1)
            elif name.endswith("短靴"):
                # Leave the tightly turned outsole intact. Collapsing this seam
                # creates coincident triangles on the two sides of the last.
                cfg["ratio"] = 1.0
            elif name == "左肩扣":
                cfg["ratio"] = 0.86
            if name in ("左垂袖", "右垂袖"):
                s = 1 if name == "左垂袖" else -1
                cfg["motion"] = dict(
                    anchor=("Left" if s == 1 else "Right") + "Arm",
                    start=[s * 205, 1225, 10],
                    end=[s * 296, 719, 112],
                    sections=5,
                    frequency=14,
                    gravity=0.38,
                    drag=0.48,
                )
        items[key] = cfg
    for side in ["Right", "Left"]:
        for a, b, r in [
            ("UpLeg", "Leg", 84),
            ("Leg", "Foot", 64),
            ("Foot", "ToeBase", 47),
        ]:
            contacts.append(
                {"from": side + a, "to": side + b, "radius_mm": r, "items": lower}
            )
    return dict(items=items, obstacles=contacts)


def publish(dest, bank, full=False):
    rig = form.FormRig(bpy.context.scene)
    rig.scene.frame_set(781)
    rig.set_view(2)
    rig.guard()
    bpy.context.view_layer.update()
    frame = dressed_frame(rig)
    rig.edit(dict(tool="motion_grip", mm=-78.8833))
    motion_exchange.read_library(rig, bank / "layers.motion.json", 1)
    parts = [
        p for p in motion_fit.visible(rig) if not p.startswith(("hair.", "attached."))
    ]
    clips = (
        None
        if full
        else [
            n
            for n in rig.state()["motion"]["clips"]
            if n[:3] in ("A01", "A04", "A09", "A11", "B01", "B02", "B07")
        ]
    )
    clothing = costume(rig, full)
    label = "D10" if dest.name.startswith(".wear-") else dest.name
    motion_exchange.package(
        rig,
        dest,
        parts=parts,
        clips=clips,
        title="旧海 · 女法师 / " + label,
        volume=14 if full else 0,
        extra={"fit_pose": frame, "hair": "locks.glb", "title": "旧海 · " + label},
        clothes=clothing,
    )
    carrier = rig.scene.objects["OldSea_Locks"]
    locks = [
        ob for ob in rig.scene.objects if ob.type == "MESH" and ob.parent == carrier
    ]
    if any(ob.data.shape_keys for ob in locks):
        from studio import body_export

        # This process exits after publishing. Bake only on disposable hair copies.
        copies = []
        for ob in locks:
            new = ob.copy()
            new.data = ob.data.copy()
            rig.scene.collection.objects.link(new)
            if new.data.shape_keys:
                new.shape_key_clear()
                src = ob.data.shape_keys.key_blocks["衣外余量"]
                new.data.vertices.foreach_set(
                    "co", [v for pt in src.data for v in pt.co]
                )
                new.data.update()
            copies.append(new)
        carrier.hide_set(False)
        bpy.context.view_layer.update()
        body_export.write_glb(
            dest / "locks.glb", [carrier] + copies, True, sample=False
        )
        for ob in copies:
            bpy.data.objects.remove(ob, do_unlink=True)
        carrier.hide_set(True)
    else:
        shutil.copyfile(bank / "locks.glb", dest / "locks.glb")
    (dest / "garments.json").write_text(
        json.dumps(clothing, ensure_ascii=False, indent=2)
    )
    if full:
        with (dest / "CREDITS.txt").open("a", encoding="utf8") as note:
            note.write(
                "\n旧海之下 · 女法师 C2.5。R14b 头身与发束、M10 动作、衣装纸样及修形。保留原贡献的署名与许可。\n"
            )
        motion_exchange.write_library(rig, dest / "layers.motion.json")


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1 :]
    publish(Path(args[0]), Path(args[1]), "--full" in args)
