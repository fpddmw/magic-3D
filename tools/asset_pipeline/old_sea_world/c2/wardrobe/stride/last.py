"""Read-only 05 last for the L12 cutting room. Run with Blender in background."""
import json
import sys
from pathlib import Path

import bpy
import numpy as np

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE.parent / "form"), str(HERE.parents[2] / "workbench")]
import assemble
from studio import form_inspect as fi
from studio.surface import MM


def take(directory):
    directory.mkdir(parents=True, exist_ok=False)
    rig = assemble.study(assemble.read_net(HERE.parent / "form/nets/L12.json"))
    assert rig.scene.frame_current == 781
    maps = {}
    for obj in rig.scene.objects:
        if obj.type != "MESH" or obj.hide_render:
            continue
        tag = obj.get("study_layer", obj.get("os_part", ""))
        if not tag or tag in ("guide", "eye"):
            continue
        pts, faces, _ = fi.gather(obj)
        if tag == "hair":
            tag = obj.name
        maps[tag] = pts
        maps[tag + "_t"] = faces
        if tag == "skin":
            mesh = obj.evaluated_get(bpy.context.evaluated_depsgraph_get()).data
            group = [v.name for v in obj.vertex_groups]
            maps["zones"] = np.array([
                group[max(v.groups, key=lambda a: a.weight).group] if v.groups else " "
                for v in mesh.vertices
            ])
    a = np.array([[1,0,0,0], [0,0,1,0], [0,-1,0,0], [0,0,0,1.]])
    tf = {}
    for bone in rig.arm.pose.bones:
        tf[bone.name] = [(a @ np.array(rig.arm.matrix_world @ b) @ a.T).tolist()
                         for b in (bone.bone.matrix_local, bone.matrix)]
    np.savez_compressed(directory / "master.npz", **maps)
    (directory / "bones.json").write_text(json.dumps(tf, ensure_ascii=False))


if __name__ == "__main__":
    take(Path(sys.argv[sys.argv.index("--") + 1]).resolve())
