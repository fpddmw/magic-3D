"""Rebuild a local R14 fitting on R09, or publish an edited R14 Blender copy."""

import json
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Quaternion as Q

DIR = Path(__file__).resolve().parent
sys.path[:0] = [str(DIR.parent.parent.parent / "workbench"), str(DIR)]
from studio import form, files, form_cli
from locks import fit_head, publish


def play(rig, dest, layers_dir):
    """Retain M10 keys. Relax the free arm across 05 and taper at joins."""
    from studio import motion as m, motion_exchange as exchange, motion_fit

    rig.scene.frame_set(781)
    rig.set_view(2)
    form_cli.apply_file(rig, layers_dir.parent.parent / "motion/gaits/assemble-M10.json")
    state = rig.state()
    sk = m.Skeleton(rig.arm)
    bank = state["motion"]
    op = json.loads((layers_dir.parent / "edits/R13.json").read_text())["operations"][-1]
    # The walking bank carries its own start and stop. Keep their travelling halves.
    enter = {"A02", "A03", "A11"}
    settle = {"A05", "A06", "A12"}
    both = {"A07", "A08", "A09", "A10"}
    for key, info in bank["clips"].items():
        kind = key.split()[0]
        if kind not in enter | settle | both | {"A01"}:
            continue
        raw = m.combine(rig, info)
        edited = raw.copy()
        for i in range(len(raw)):
            leading = m.smooth(10, 0, i) if kind in enter | both else 0
            trailing = m.smooth(10, 0, len(raw) - 1 - i) if kind in settle | both else 0
            fade = 1 if kind == "A01" else max(leading, trailing)
            for e in op["bones"]:
                j = sk.i[e["bone"]]
                edited[i, j, :4] = tuple(Q(raw[i, j, :4]) @ m.axis(np.deg2rad(e["rotation"]) * fade))
        m.offset(rig, info, "R14 · 05 颈肩与垂臂", raw, edited, op={"kind": "authored", "parent": "M10"})
    m.activate(rig, state, sk, "A01 静息 05", 1)
    pieces = [p for p in motion_fit.visible(rig) if not p.startswith(("hair.", "attached."))]
    exchange.package(
        rig, dest, parts=pieces, title="女法师 · R14", volume=14, extra={"hair": "locks.glb"}
    )
    if not (dest / "layers.motion.json").exists():
        exchange.write_library(rig, dest / "layers.motion.json")


def assemble(destination):
    rig = form.FormRig(bpy.context.scene)
    rig.guard()
    scene = rig.scene
    destination.mkdir(parents=True, exist_ok=False)
    carrier = scene.objects.get("OldSea_Locks")
    if carrier is None:
        # Layer order matters. Start with the original fitted R09 (including
        # its shoulder curl correction), never with an arbitrary Studio base.
        if len(rig.state()["layers"]) != 23:
            raise ValueError("Open the R09 fitting or a saved R14 master.")
        for key in ("R11", "R12", "R13"):
            form_cli.apply_file(rig, DIR.parent / "edits" / (key + ".json"))
        rig.set_view(3)
        scene.frame_set(781)
        carrier, locks = fit_head(rig)
        rig.update({**rig.state(), "name": "女法师 · R14 · 长发"})
        carrier.hide_set(True)
        bpy.context.view_layer.objects.active = rig.face
        rig.face.select_set(True)
        rig.guard()
        files.save_copy(rig, destination / "FemaleMage-C23-Hair.blend")
    else:
        locks = [obj for obj in scene.objects if obj.parent == carrier and obj.type == "MESH"]
        if not locks:
            raise ValueError("Missing fitted hair meshes.")
    scene.frame_set(781)
    carrier.hide_set(False)
    bpy.context.view_layer.update()
    publish(carrier, locks, destination / "locks.glb")
    carrier.hide_set(True)
    game = destination / "Hair-M10"
    play(rig, game, DIR)
    (destination / "locks.glb").rename(game / "locks.glb")
    with (game / "CREDITS.txt").open("a", encoding="utf-8") as f:
        f.write("\n旧海之下 · R14 · Studio 人体修形，33b 发束重制及 M10 待机修订。沿用各原件署名。\n")


if __name__ == "__main__":
    assemble(Path(sys.argv[sys.argv.index("--") + 1]).resolve())
