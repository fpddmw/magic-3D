"""Export just the interchangeable receiving geometry of the photometric studio.

    blender -b --factory-startup --python tools/asset_pipeline/fire_studies/fittings.py

No domain, inflows, simulation frames, camera or lighting travel with a fitting.
All lengths are metres. Local origins are the opening centres of both vessels.
"""

import sys
from pathlib import Path

import bpy
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from gallery import ROOT, gallery, hearth, nozzle

DEST = ROOT / "game/art_lab/atomic_studio/hydric/solids"


def metalwork():
    result = {}
    for key, color, metal, rough in (
        ("pillar", (0.107, 0.097, 0.093), 0.035, 0.66),
        ("slate", (0.057, 0.074, 0.09), 0.05, 0.79),
        ("bronze", (0.22, 0.094, 0.044), 0.73, 0.33),
        ("gilt", (0.55, 0.333, 0.122), 0.78, 0.288),
        ("iron", (0.078, 0.064, 0.052), 0.64, 0.442),
    ):
        mat = bpy.data.materials.new(key)
        mat.diffuse_color = (*color, 1)
        mat.metallic = metal
        mat.roughness = rough
        result[key] = mat
    return result


def join(objects, name, origin):
    # Evaluate once at the intended level of edge wear before joining.
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        for modifier in obj.modifiers:
            if modifier.type == "BEVEL":
                modifier.segments = 1
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.convert(target="MESH")
    bpy.ops.object.join()
    obj = bpy.context.object
    obj.data.name = obj.name = name
    offset = Vector(origin)
    for vertex in obj.data.vertices:
        vertex.co -= offset
    return obj


def finish(name):
    bpy.ops.export_scene.gltf(
        filepath=str(DEST / (name + ".glb")),
        export_format="GLB",
        export_yup=True,
        export_animations=False,
        export_cameras=False,
        export_lights=False,
        export_texcoords=False,
    )


def backdrop():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    gallery(metalwork())
    # Keep each arch and shaft separately addressable, with one shared
    # mesh per family. Distant repeats need no silhouette subdivisions.
    pieces = {"shaft": [], "arch": [], "steps": []}
    for obj in list(bpy.context.scene.objects):
        label = obj.name.partition(".")[0]
        pt = sum((Vector(c) for c in obj.bound_box), Vector()) / 8
        if label == "Steps":
            pieces["steps"].append(obj)
        elif label in ("Soffit", "Archivolt") and 0.8 < pt.x < 5.8:
            pieces["arch"].append(obj)
        elif label in ("Piers", "Engaged shaft", "Bronze fillet") and abs(pt.x - 0.8) < 0.85 and pt.y < 11:
            pieces["shaft"].append(obj)
        else:
            bpy.data.objects.remove(obj, do_unlink=True)
    join(pieces["steps"], "Steps", (0, 0, 0))
    for family, origin, places in (
        ("shaft", (0.8, 9.8, 0), [(0.8 + 5 * i, d, 0) for d in (9.8, 16.1) for i in range(-3, 4)]),
        ("arch", (3.3, 9.8, 6.18), [(3.3 + 5 * i, 9.8, 6.18) for i in range(-3, 3)]),
    ):
        master = join(pieces[family], family, origin)
        for i, site in enumerate(places):
            if i:
                part = master.copy()
                bpy.context.collection.objects.link(part)
            else:
                part = master
            part.location = site
    finish("loggia")


def build():
    backdrop()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    hearth(metalwork(), empty=True)
    join(list(bpy.context.scene.objects), "Chased basket", (0, 0, 0))
    finish("chased_basket")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    nozzle(metalwork())
    join(list(bpy.context.scene.objects), "Flared outlet", (-2.91, 0, 1.12))
    finish("flared_outlet")


if __name__ == "__main__":
    build()

