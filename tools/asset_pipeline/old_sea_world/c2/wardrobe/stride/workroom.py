"""Publish the 781 cutting, fitting and major-fold states into the existing FormRig.

The physical cloth in Godot is published separately. These .blend documents are
for cutting, inspecting pins, changing the strength of the stored sculpt layers
and recovering the full-size original paper.
"""
import argparse
import json
import sys
from pathlib import Path

import bpy
import numpy as np

HERE=Path(__file__).resolve().parent
sys.path[:0]=[str(HERE),str(HERE.parent/"form"),str(HERE.parents[2]/"workbench")]
import assemble
from fall import ORDER
from studio import files, fitting, form, multires, tailoring
from studio.surface import MM

RIG = dict(G1=["LeftShoulder","LeftArm","LeftForeArm"],
           G2=["RightShoulder","RightArm","RightForeArm"],
           F1=["Spine","Spine1","Spine2","LeftShoulder","Hips"],
           E1=["LeftShoulder","Spine","Spine1","Spine2"],
           F2=["RightShoulder","Spine2","LeftShoulder"])


def compile_last(stages,out,stage):
    out.mkdir(parents=True,exist_ok=False)
    doc=assemble.read_net(HERE.parent/"form/nets/L12.json")
    keymap={q["id"]:q for q in doc["pieces"]}
    doc["pieces"]=[q for q in doc["pieces"] if q["id"] not in ORDER]
    r=assemble.study(doc)
    r.scene["form_revision"]=stage
    r.scene["form_note"]="05 / 781 · 切纸和造型用工作台。动态试穿用独立 Godot 入口。"
    for k in ORDER:
        path=next(folder for folder in reversed(stages) if (folder/(k+".npz")).is_file())
        rec=json.loads((path/("fit-"+k+".json")).read_text())
        d=dict(np.load(path/(k+".npz")))
        source=r.state()
        rec["body"]=tailoring.source_key(source)
        if "motion" in source:rec["cut_action"]=source["track"]
        rec["spec"]["studio"]["binding"]=dict(bones=RIG.get(k,["Spine"] if k[0]=="D" else ["Hips"]))
        rec["mounted_on"]=list(rec["support"])
        rec["support"]={key:source["pattern"][key]["signature"] for key in rec["mounted_on"]
                        if key in source["pattern"]}
        if stage=="S0":
            rec["solve"]=None
            # S0 holds the two independent seam edges. The flat data are preserved.
            d["wrap"]=d["placed"].copy()
            fitting.weld(d,False)
        else:
            rec["solve"]=dict(steps=rec["steps"],options=rec["physics"],
                              movement=rec["solve"],colliders=rec["mounted_on"])
        layers=rec.pop("shape_layers",[])
        if layers:
            d["xyz"]=d["S1"].copy()
        ob=fitting.make(r,k,rec,d)
        if layers:
            last=d["rest"].copy()
            for j,item in enumerate(layers):
                fitting.inverse(ob,d[item["mesh"]])
                now=multires.points(ob.data)*MM
                d["fold_"+str(j)]=(now-last).astype("<f4")
                last=now
                rec["folds"].append(dict(op=item["operation"],weight=1.))
        rec["work_state"]=stage
        ob["study_layer"]=k
        ob.name=keymap[k]["name"]
        ob["pose_frame"]=781
        assemble.group(r.scene,keymap[k]["group"],ob)
        tailoring.publish(r,r.state(),k,ob,rec,d)
        print(stage,k,len(d["xyz"]),flush=True)
    r.update({**r.state(),"name":"女法师 · 05 / "+stage+" · 运动白模"})
    form.display(r.scene,"clay")
    r.guard()
    files.save_copy(r,out/"edit.blend")
    (out/"papers").mkdir()
    tailoring.write(r,out/"papers")


if __name__=="__main__":
    p=argparse.ArgumentParser()
    p.add_argument("stage",choices=["S0","S1","S2","S3"])
    p.add_argument("out",type=Path)
    p.add_argument("stages",nargs="+",type=Path)
    compile_last(**vars(p.parse_args(sys.argv[sys.argv.index("--")+1:])))
