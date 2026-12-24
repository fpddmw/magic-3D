"""Read the five shoulder panels *after* the accepted S2 and S3 layers.

Run in Blender on the workbench copy. No pose, cut, modifier or selection is
written to that file. The local shop works in x left, y UP, z forward, mm.
"""
import json
import sys
from pathlib import Path

import bpy
import numpy as np

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parents[2] / "workbench"))
from studio import form, form_inspect, history, tailoring

CLOTH = ("E1", "F1", "F2", "G1", "G2")
BODY = "51cd221a75492969e39912b6c6c81cf18bd51ef3a2ed82fcbc519b8dbafdc0f3"


def source(root):
    path = root / "edits" / "20-sweep" / "edit.blend"
    bpy.ops.wm.open_mainfile(filepath=str(path), load_ui=False, use_scripts=False)
    rig = form.FormRig(bpy.context.scene)
    rig.guard()
    if rig.scene.frame_current != 781 or rig.scene["form_revision"] != "S3":
        raise ValueError("请用 05 的 S3 主褶")
    if tailoring.source_key(rig.state()) != BODY:
        raise ValueError("原头身或体态不符")
    return rig


def extract(root, out):
    r = source(root)
    out.mkdir(parents=True, exist_ok=False)
    doc = dict(body=BODY, parent=history.checksum(root/"edits/20-sweep/edit.blend"),
               files={k:history.checksum(root/"motion/live-S3"/k)
                      for k in ("body.glb", "locks.glb", "motion.json")})
    state = r.state()
    objects = {o["study_layer"]:o for o in r.scene.objects if o.get("study_layer")}
    for k in CLOTH:
        ob = objects[k]
        paper = state["pattern"][k]
        if not paper["solve"] or len(paper["folds"]) != 2:
            raise ValueError(k + " 缺少主褶或原解")
        data = tailoring.data_for(r, paper)
        p, t, _ = form_inspect.gather(ob)
        if not np.array_equal(t, data["tri"]) or not np.array_equal(data["mapping"], np.arange(len(p))):
            raise ValueError("此批局部要求没有省缝的单片 " + k)
        if np.max(np.abs(p - np.load(root/"20-sweep"/(k+".npz"))["S3"])) > .002:
            raise ValueError("取到的不是 S3 的 05 表面")
        doc[k] = dict(label=ob.name, signature=paper['signature'])
        np.savez(out/(k+".npz"), x=p[:,[0,2,1]], t=t, flat=data["flat"], grain=data["uv"],
                 pins=data["pins"])
    x,t,_=form_inspect.gather(objects["H1"])
    np.savez(out/"H1.npz",x=x[:,[0,2,1]],t=t)
    (out/"source.json").write_text(json.dumps(doc, indent=2, ensure_ascii=False)+"\n")


if __name__ == "__main__":
    extract(*[Path(p).resolve() for p in sys.argv[sys.argv.index("--")+1:]])

