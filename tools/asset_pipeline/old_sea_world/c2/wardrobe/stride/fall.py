"""F2. Single and layered fittings on the real 05 last, preserving raw results."""
import argparse
import json
import sys
from pathlib import Path

import bpy
import numpy as np

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE), str(HERE.parent / "form"), str(HERE.parents[2] / "workbench")]
import assemble
from studio import drape, fitting, multires, native
from studio.surface import MM

ORDER = "B1 C1 C2 C3 C4 C5 C6 D1 D2 D3 E1 F2 F1 G1 G2".split()
LAYERS = dict(B1="",C1="B1",C2="B1 C1",C3="B1 C1 C2",C4="B1 C1 C2 C3",
              C5="B1 C2 C3 C4",C6="B1 C1 C2 C3",D1="B1 C1 C2 C3 C4 C5 C6",D2="D1",D3="D1 D2",
              E1="C5 D1 D2 D3",F2="",F1="B1 C1 C2 C4 C5 C6 D1 D2 D3 F2",
              G1="B1 C1 C3 C6 D1 D2 D3 E1 F1 F2",G2="C2 C4 C5 E1 F1 F2")
NORMAL = dict(B=(.010,.28), C=(.007,.25), D=(.008,1.4), E=(.006,.20),
              F=(.006,.195),G=(.006,.21))


def uniform_scene(sc):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc=bpy.context.scene
    sc.render.fps=30
    sc.render.fps_base=1.
    sc.gravity=(0,0,-9.81)
    return sc


def crop(sc,key,xyz,f,lo,hi):
    ok=((xyz>=lo)&(xyz<=hi)).all(axis=1)
    keep=f[ok[f].any(axis=1)]
    if not len(keep): return []
    ids,remap=np.unique(keep.ravel(),return_inverse=True)
    return [native.mesh(sc,key,xyz[ids],remap.reshape(keep.shape),[])]


def last_surfaces(last):
    # Preserve naked body, tunic, each boot, arms, hands and actual rod separately.
    # The smooth undershirt's control mesh is sufficient for these contact copies.
    data=np.load(last/"master.npz")
    p=data["skin"]
    fs=data["skin_t"]
    body={"body":(p,fs),"staff":(data["rod"],data["rod_t"])}
    panels=assemble.read_net(HERE.parent/"form/nets/L12.json")["pieces"]
    under=next(a for a in panels if a["id"]=="A1")
    body["A1"]=(np.array(under["rows"]),np.array(under["quads"]))
    for k in ("A2","A3"):
        body[k]=(data[k],data[k+"_t"])
    zones=data["zones"]
    left=np.char.startswith(zones,"LeftHand")|np.isin(zones,["LeftPalmArc","LeftForeRoll","LeftForeArm"])
    return body,p[left]


def finish_side_seams(sc,d,curves,colliders,cfg,steps):
    # The identical fore/aft gores lie flat face-to-face. Reflection places
    # the corresponding side edges together without changing any lengths.
    # Join them after sewing, so neighbours along the new seam no longer
    # collide with duplicate seam particles or retain the sewing springs.
    bridge=d["mapping"]
    pattern=d["flat"].copy()
    pattern[slice(*curves["panels"]["aft"]["range"]),0]*=-1
    flat=fitting.average(pattern,bridge)
    if np.max(np.abs(flat[bridge]-pattern))>.02:
        raise ValueError("Two different cuts cannot be laid face-to-face")
    temp=dict(flat=flat,wrap=d["xyz"].copy(),pin=d["pins"],faces=d["tri"],
              seams=np.empty((0,2),np.int32))
    d["joined"]=d["fitted"]
    result,mv=fitting.sew(sc,temp,steps,colliders,cfg.copy())
    d["fitted"]=result[bridge]
    fitting.weld(d,True)
    return mv


def fall(sc,k,base,files,paper,out,mode,fabric,steps,version,setup,hand):
    d=dict(np.load(paper/(k+".npz")))
    rec=json.loads((paper/("fit-"+k+".json")).read_text())
    assert rec["stage"]=="S0"
    cfg=dict(fitting.preset(fabric if fabric!="sample" else "linen"),quality=8,air=4,
             self_mm=2.45,gap_mm=2.2,skin_mm=.8,tension=7.,bending_damping=.65)
    if fabric=="sample":
        cfg.update(mass=NORMAL[k[0]][0],bend=NORMAL[k[0]][1],
                   tension_stiffness=172.,compression_stiffness=122.,
                   shear_stiffness=17.,friction=2.7)
    hi=d["placed"].max(axis=0)+[110,115,85]
    lo=d["placed"].min(axis=0)-[110,115,185]
    colliders=[]
    supports=dict(base)
    prior=LAYERS[k].split() if mode=="stack" else []
    for name in prior:
        before=np.load(files[name]/(name+".npz"))
        supports[name]=(before["xyz"],before["tri"])
    for name,(pts,faces) in supports.items():
        colliders.extend(crop(sc,name,pts,faces,lo,hi))
    bpy.context.view_layer.update()
    print("Fall",k,"on",[o.name for o in colliders],steps,flush=True)
    if setup!="free":
        from balance import mount
        rec["balance"]=mount(d,k,colliders,version=version,stay="waist" in rec,
                             hand=hand if rec.get("deep") else None)
        if "waist" in rec and k[0] in "CD":
            cfg.update(gap_mm=1.05,skin_mm=.30,self_mm=1.46,quality=10)
        if k=="B1":
            cfg.update(tension=27.,quality=11)
        print("Mounted",k,rec["balance"]["rounds"][-1],flush=True)
    keep=d["wrap"]
    d["wrap"]=d["placed"]
    joining=k=="B1" and setup=="release"
    d["fitted"],delta=fitting.sew(sc,d,6 if joining else steps,colliders,cfg.copy())
    d["wrap"]=keep
    fitting.weld(d,True)
    if joining:
        rec["release"]=finish_side_seams(sc,d,rec["curves"],colliders,cfg,steps)
        print("Released",rec["release"],flush=True)
    lengths=drape.lengths(rec["curves"],d)
    rec.update(stage="S1",mode=mode,version=version,parent=paper.name,
               support=[o.name for o in colliders],material=fabric,physics=cfg,
               steps=steps,solve=delta,lengths=lengths)
    print(k,delta,lengths["ratio"]["fitted"],flush=True)
    np.savez_compressed(out/(k+".npz"),**d)
    (out/("fit-"+k+".json")).write_text(json.dumps(rec,ensure_ascii=False,indent=2)+"\n")
    for o in colliders:
        multires.discard(o)


def run(last,paper,out,keys,mode,fabric,steps,prior,setup):
    sc=uniform_scene(bpy.context.scene)
    out.mkdir(parents=True,exist_ok=False)
    base,hand=last_surfaces(last)
    files={}
    for path in prior:
        for k in ORDER:
            if (path/(k+".npz")).is_file():files[k]=path
    for k in keys or ORDER:
        fall(sc,k,base,files,paper,out,mode,fabric,steps,out.name,setup,hand)
        files[k]=out


if __name__=="__main__":
    p=argparse.ArgumentParser()
    for arg in ("last","paper","out"):
        p.add_argument(arg,type=Path)
    p.add_argument("keys",nargs="*")
    p.add_argument("--mode",choices=["single","stack"],default="stack")
    p.add_argument("--fabric",choices=["sample","voile","linen","felt"],default="sample")
    p.add_argument("--setup",choices=["free","spring","release"],default="release")
    p.add_argument("--steps",type=int,default=40)
    p.add_argument("--prior",action="append",type=Path,default=[])
    run(**vars(p.parse_args(sys.argv[sys.argv.index("--")+1:])))
