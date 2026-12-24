"""Rebuild one dated attachment study on the preserved MPFB head, in a fresh Blender."""

import json
import sys
from pathlib import Path

import bpy

HOME = Path(__file__).resolve().parent
DESK = HOME.parents[1] / "workbench"
sys.path[:0] = [str(HOME), str(DESK)]
sys.dont_write_bytecode = True

from studio import files
from studio.rig import Rig, open_source

import shape


def layer_sequence(steps, id_):
    """Follow the parent chosen at the time, including when resuming a side study."""
    trail = []
    while id_:
        if id_ in trail:
            raise ValueError("Circular study reference")
        trail.append(id_)
        id_ = steps[id_]["parent"]
    return reversed(trail)


def blank_pair(scene):
    for side in ["L", "R"]:
        original = scene.objects["Eye." + side]
        graph = bpy.context.evaluated_depsgraph_get()
        data = bpy.data.meshes.new_from_object(original.evaluated_get(graph))
        globe = bpy.data.objects.new("Globe." + side, data)
        scene.collection.objects.link(globe)
        globe.matrix_world = original.matrix_world.copy()
        original.hide_render = True
        original.hide_set(True)


def assemble(step):
    steps = json.loads((HOME / "steps.json").read_text(encoding="utf-8"))
    scene = open_source(HOME / "FemaleHeadR06.blend")
    rig = Rig(scene, DESK / "profiles" / "mpfb.json")
    if step == "source":
        return rig
    original = {rig.face.name, *[o.name for o, _, _ in rig.follow]}
    shape.remove(scene, [o.name for o in scene.objects if o.type == "MESH" and o.name not in original])
    for c in list(scene.collection.children):
        if not c.objects and not c.children:
            bpy.data.collections.remove(c)
    blank_pair(scene)
    for key in layer_sequence(steps, step):
        options = steps[key]["options"]
        if options:
            shape.compose(scene, **options)
    rec = rig.state()
    rec["name"] = "6 · " + steps[step]["name"]
    rig.controller["recipe"] = json.dumps(rec, ensure_ascii=False)
    bpy.context.view_layer.update()
    return rig


def original_pair(rig, target):
    """The two pre-iris globes for the viewer's r05 comparison, in a fresh unsaved scene."""
    scene = rig.scene
    bpy.ops.object.select_all(action="DESELECT")
    for side in ("L", "R"):
        eye = scene.objects["Globe." + side]
        mesh = eye.data
        mesh.materials.clear()
        mesh.materials.append(rig.face.data.materials[0])
        for polygon in mesh.polygons:
            polygon.material_index = 0
        eye.name = "Original." + side
        eye.select_set(True)
    result = bpy.ops.export_scene.gltf(
        filepath=str(target),
        use_selection=True,
        export_format="GLB",
        export_animations=False,
        export_morph=False,
        export_skins=False,
        export_cameras=False,
        export_lights=False,
        export_extras=False,
        export_copyright=files.bases.notice(rig.model.profile.get("native")),
    )
    if "FINISHED" not in result:
        raise RuntimeError("Blank globe export failed")


def write(rig, target, pair=False):
    target = Path(target).expanduser().resolve()
    if target.exists() or target.is_symlink():
        raise FileExistsError("Use a fresh destination outside the source project.")
    if pair:
        if target.suffix != ".glb":
            raise ValueError("Use .glb for the separate comparison globes")
        original_pair(rig, target)
    elif target.suffix == ".blend":
        files.save_copy(rig, target)
    elif target.suffix == ".glb":
        sub = rig.face.modifiers[0]
        old = sub.levels
        try:
            sub.levels = sub.render_levels
            bpy.context.view_layer.update()
            files.export_mesh(rig, target)
        finally:
            sub.levels = old
    else:
        raise ValueError("Choose .blend or .glb")


if __name__ == "__main__":
    step, target = sys.argv[sys.argv.index("--") + 1 :]
    if step == "original-eyes":
        write(assemble("00-porcelain"), target, pair=True)
    else:
        write(assemble(step), target)
