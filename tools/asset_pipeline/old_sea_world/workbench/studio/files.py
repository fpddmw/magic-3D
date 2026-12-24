"""Shared I/O for the interactive desk and the batch entry. All destinations are new files."""

import json
from datetime import datetime
from pathlib import Path

import bpy
import numpy as np

from . import bases
from .model import normalize, offset_layer
from .rig import TEMP, WORK, dump


def unique(root=WORK):
    return Path(root) / datetime.now().strftime("%Y%m%d-%H%M%S-%f")


def fresh(path=None):
    folder = path or unique(WORK / "studies")
    folder.mkdir(parents=True, exist_ok=False)
    return folder


def load_recipe(path):
    data = json.loads(Path(path).read_text(encoding="utf-8"))
    if not isinstance(data, dict):
        raise TypeError("Expected a JSON object, one study per file")
    return data


def import_layer(model, fragment):
    """A saved sculpt belongs to its base. Plain tool operations are portable."""
    if "layer" in fragment:
        if set(fragment) != {"layer", "origin"} or fragment["origin"] != model.stamp:
            raise ValueError("Layer belongs to another baseline or rule set")
        return fragment["layer"]
    if "tool" not in fragment:
        raise ValueError("Use a single layer file here, not a full study")
    return fragment


def external_layer(model, path, peak=2.0, mask="all", side="both"):
    """Project once. Keep the layer portable even if the external file is later moved."""
    field = model.transfer.project(model.library.external(path))
    sel = model.surface.selection({"mask": mask, "side": side})
    return offset_layer(model.surface, normalize(field * sel[:, None], peak), Path(path).name)


def save_copy(rig, path, *, current=False):
    if path.exists() or path.suffix != ".blend":
        raise ValueError("Choose a new .blend file")
    if not current and rig.scene.objects.get(TEMP):
        raise ValueError("Finish the local sculpt first")
    rig.controller["recipe"] = json.dumps(rig.state(), ensure_ascii=False, allow_nan=False)
    if code := rig.model.profile.get("native"):
        rig.scene["os_asset_notice"] = bases.notice(code)
    if "FINISHED" not in bpy.ops.wm.save_as_mainfile(
        filepath=str(path), compress=True, copy=not current
    ):
        raise RuntimeError("Blender failed to save " + str(path))


def write_study(rig, folder, *, current=False):
    from . import measure

    if not current and rig.scene.objects.get(TEMP):
        raise ValueError("Finish the local sculpt first")
    if not rig.scene.objects.get(TEMP):
        dump(folder / "study.json", rig.state())
    measure.write_card(rig.scene, folder)
    save_copy(rig, folder / "edit.blend", current=current)


def export_mesh(rig, path):
    """Export evaluated visible surfaces only. No controller, source keys, cameras or lights."""
    if path.exists() or path.suffix != ".glb":
        raise ValueError("Choose a new .glb file")
    if bpy.context.mode != "OBJECT" or rig.scene.objects.get(TEMP):
        raise ValueError("Finish local edits and switch to Object mode first")
    ctx = bpy.context
    active = ctx.view_layer.objects.active
    selected = list(ctx.selected_objects)
    objs = [o for o in rig.scene.objects if o.type == "MESH" and not o.hide_render and o.visible_get()]
    if rig.face not in objs:
        raise ValueError("Show the face first")
    staged = []
    try:
        bpy.ops.object.select_all(action="DESELECT")
        dg = ctx.evaluated_depsgraph_get()
        for obj in objs:
            ev = obj.evaluated_get(dg)
            mesh = bpy.data.meshes.new_from_object(ev, depsgraph=dg)
            clone = bpy.data.objects.new("Clay." + obj.name, mesh)
            staged.append(clone)
            rig.scene.collection.objects.link(clone)
            clone.matrix_world = obj.matrix_world.copy()
            clone.select_set(True)
        ctx.view_layer.objects.active = staged[0]
        ctx.view_layer.update()
        result = bpy.ops.export_scene.gltf(
            filepath=str(path),
            use_selection=True,
            export_format="GLB",
            export_animations=False,
            export_morph=False,
            export_skins=False,
            export_cameras=False,
            export_lights=False,
            export_extras=False,
            export_copyright=bases.notice(rig.model.profile.get("native")),
        )
        if "FINISHED" not in result or not path.exists():
            raise RuntimeError("Blender glTF export failed")
    finally:
        for obj in staged:
            mesh = obj.data
            bpy.data.objects.remove(obj, do_unlink=True)
            if not mesh.users:
                bpy.data.meshes.remove(mesh)
        for o in selected:
            o.select_set(True)
        ctx.view_layer.objects.active = active


def surface_info(rig, point, count):
    """Give the caller stable surface IDs for an edge-distance brush."""
    s = rig.model.surface
    xyz = rig.evaluate()
    order = np.argsort(np.linalg.norm(xyz - np.asarray(point), axis=1))[:count]
    masks = {name: s.mask(name) for name in [*s.groups, *s.definitions]}
    return [
        {
            "id": int(i),
            "position": xyz[i].round(4).tolist(),
            "rest": s.rest[i].round(4).tolist(),
            "normal": s.normals[i].round(4).tolist(),
            "regions": {n: float(w[i].round(3)) for n, w in masks.items() if w[i] > 0.001},
        }
        for i in order
    ]
