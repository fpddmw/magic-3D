"""Skinned exchange from the studio. A local rod and one hand attachment, with no game dependency."""

from pathlib import Path
from tempfile import TemporaryDirectory

import bpy
import numpy as np
from mathutils import Matrix, Vector

from . import body, body_inspect, history
from .body_motion import ROOT, SOCKET
from .body_shape import SCALE
from .rig import dump

TO_Y = Matrix(((1, 0, 0, 0), (0, 0, 1, 0), (0, -1, 0, 0), (0, 0, 0, 1)))


def rows(mat):
    return [[round(float(v), 8) for v in r] for r in mat]


def write_glb(path, objects, animated, *, sample=True, morph=False):
    layer = bpy.context.view_layer
    for obj in list(bpy.context.selected_objects):
        obj.select_set(False)
    layer.objects.active = objects[0]
    for ob in objects:
        ob.select_set(True)
    result = bpy.ops.export_scene.gltf(
        filepath=str(path),
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_cameras=False,
        export_lights=False,
        export_extras=False,
        export_skins=animated,
        export_all_influences=True,
        export_influence_nb=8,
        export_leaf_bone=False,
        export_def_bones=False,
        export_morph=morph,
        export_animations=animated and sample,
        export_animation_mode="ACTIVE_ACTIONS",
        export_force_sampling=True,
        export_anim_slide_to_zero=True,
        export_frame_range=True,
        export_optimize_animation_size=False,
        export_rest_position_armature=True,
        export_materials="EXPORT",
    )
    if "FINISHED" not in result or not path.is_file():
        raise RuntimeError("GLB 导出未完成")


def skin_probes(rig, state):
    """Expose a point near each articulating region, extra-influence points and author marks."""
    weights = rig.model.skin
    owner = weights.argmax(1)
    ids = set(state["marks"].values()) | set(np.flatnonzero((weights > 0).sum(1) > 4))
    # Select a blended vertex where possible. Rigid points alone would miss weight loss.
    for index in range(weights.shape[1]):
        active = np.flatnonzero(owner == index)
        if len(active):
            ids.add(active[weights[active, index].argmin()])
    return sorted(map(int, ids))


def package(rig, folder):
    """Package only visible skin layers. The reference, floor and test guides never enter either file."""
    rig.guard()
    folder = Path(folder)
    sc, arm = rig.scene, rig.arm
    ctx = bpy.context
    state = rig.state()
    clothing = [k for k in state["show"] if k not in ("rod", "guide")]
    objects = [arm] + [o for o in sc.objects if o.get("os_part") in ["skin", "eye", *clothing]]
    names = ["body.glb", "rod.glb", "assembly.json"]
    if any((folder / name).exists() for name in names):
        raise FileExistsError("请另选新目录，不覆盖装配件")
    if any(not o.visible_get() for o in objects):
        raise ValueError("从分层面板显示要导出的对象")
    current = ctx.view_layer.objects.active
    selected = list(ctx.selected_objects)
    frame = sc.frame_current
    controls = state["controls"]
    source = sc.objects[body.ROD]
    grip = controls["grip"] * 0.001
    samples = []
    ids = skin_probes(rig, state)
    probes = [{"id": i, "rest": list(TO_Y @ rig.face.data.vertices[i].co)} for i in ids]
    rest = {
        b.name: {
            "parent": b.parent.name if b.parent else None,
            "world": rows(TO_Y @ b.matrix_local),
        }
        for b in arm.data.bones
    }
    with TemporaryDirectory(prefix=".exchange-", dir=folder) as tmp:
        dest = Path(tmp)
        copy = None
        try:
            with body_inspect.evaluate_all(sc):
                for i in range(1, sc.frame_end + 1):
                    sc.frame_set(i)
                    points = body_inspect.world_points(rig.face)[ids]
                    samples.append(
                        {
                            "frame": i,
                            "seconds": (i - 1) / SCALE,
                            "skin": (points[:, [0, 2, 1]] * [1, 1, -1]).tolist(),
                            "joints": {
                                k: list(TO_Y @ arm.pose.bones[k].head)
                                for k in body_inspect.MILESTONES
                            },
                            "rod": [
                                list(TO_Y @ source.matrix_world @ Vector((0, 0, z)))
                                for z in (0, controls["length"] * 0.001)
                            ],
                        }
                    )
            sc.frame_set(1)
            write_glb(dest / "body.glb", objects, True)
            copy = bpy.data.objects.new("Rod", source.data)
            sc.collection.objects.link(copy)
            ctx.view_layer.update()
            write_glb(dest / "rod.glb", [copy], False)
        finally:
            if copy is not None:
                bpy.data.objects.remove(copy, do_unlink=True)
            for obj in list(ctx.selected_objects):
                obj.select_set(False)
            for obj in selected:
                obj.select_set(True)
            ctx.view_layer.objects.active = current
            sc.frame_set(frame)
            ctx.view_layer.update()
        rig.guard()
        dump(
            dest / "assembly.json",
            {
                "format": "old-sea-rig/1",
                "license": body.NOTICE,
                "origin": rig.model.stamp,
                "unit": "m",
                "axes": "X left, Y up, Z anterior",
                "root": ROOT,
                "pose": state["pose"],
                "fps": SCALE,
                "clothing": clothing,
                "rod_visible": "rod" in state["show"],
                "socket": SOCKET,
                "attachment": {
                    "space": "socket head",
                    "axis": "+Y",
                    "translation": [0, -grip, 0],
                    "length": controls["length"] * 0.001,
                    "diameter": controls["diameter"] * 0.001,
                },
                "rest": rest,
                "skin": probes,
                "frames": samples,
                "files": {n: history.checksum(dest / n) for n in names[:2]},
            },
        )
        for name in names:
            (dest / name).rename(folder / name)
