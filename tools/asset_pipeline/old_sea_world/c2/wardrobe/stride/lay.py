"""Cut the 05 sample with F1 and mount it on the last. No cloth solve in this step."""
import argparse
import json
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.geometry import barycentric_transform

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE.parents[2] / "workbench")]
from studio import cutting, drape, fitting


def grid(q, guide, xy):
    n,m = q.shape[:2]
    r = np.arange(n*m).reshape(n,m)[:-1,:-1].ravel()
    tri = np.vstack([r[:,None]+[0,1,m], r[:,None]+[1,m+1,m]])
    _,u = np.mgrid[0.:1.:complex(0,n),0.:1.:complex(0,m)]
    v = np.linspace(0,1,n)[:,None]+0*u
    flat = np.column_stack([q.reshape(-1,2),np.zeros(n*m)])
    xyz = guide.reshape(-1,3)
    coords = np.column_stack([u.ravel(),v.ravel()])
    tree = BVHTree.FromPolygons(flat,tri,all_triangles=True)
    basis = list(map(Vector,np.eye(3)))
    pos = np.empty((len(xy),3))
    uv = np.empty((len(xy),2))
    for i,(x,y) in enumerate(xy):
        point,_,j,_ = tree.find_nearest((x,y,0))
        ids = tri[j]
        bary = np.array(barycentric_transform(point,*map(Vector,flat[ids]),*basis))
        pos[i] = bary @ xyz[ids]
        uv[i] = bary @ coords[ids]
    return pos,uv


def mount(k,d,stay,deep):
    # Constrain only sewn edges and a few short loops. All basting pins used
    # during placement are removed before making the Blender Cloth modifier.
    u,v=d["uv"].T
    pins=d["pin"]
    wrap=d["wrap"]
    items=[]
    def tack(tag, at, radius):
        target = np.array(at)
        i = int(np.linalg.norm(wrap-target,axis=1).argmin())
        ids = np.flatnonzero(np.linalg.norm(d["flat"]-d["flat"][i],axis=1)<radius)
        pins[ids]=1
        items.append(dict(label=tag,points=ids.tolist(),centre=wrap[i].round(3).tolist()))
    if k=="E1":
        tack("腋内",-np.array([103,23,-1248]),20)
        tack("腰封掖入",[-105,21,1064],26)
        tack("腰前小袢",[-46,100,1049],14)
    if stay and k=="E1":
        tack("左肋内襻",[139,68,1145],15)
    if stay and k.startswith("C"):
        pins[wrap[:,2]>(1019 if deep else 1037)]=1
    if stay and k.startswith("D"):
        pins[(u<.009)|(u>.991)]=1
    if k=="F1":
        tack("右腰单侧",[-49,-109,1046],15)
    if k=="G2":
        tack("右臂里袢",[-215,12,1165] if stay else [-220,29,1169],16)
    if k=="G1":
        tack("左臂里袢",[243,37,994] if stay else [249,44,1000],16)
    # Distribute ease along the cap with two soft shoulder tucks, then let go.
    if k.startswith("G"):
        side=1 if k=="G1" else -1
        a = (np.sin(4.7*np.pi*u-.6)+.28*np.sin(9.3*np.pi*u+1.6))*np.sin(np.pi*u)
        amount = (5+6*np.sin(v*2.6))*a*np.exp(-((v-.2)/.32)**2)
        wrap[:,0]+=side*amount*np.sin(v*5)
        wrap[:,2]+=amount*np.cos(v*5)
    basted=pins.copy()
    # Keep the balance line while relaxing to the paper metric only.
    if not k.startswith("D"):
        basted[np.abs(v-.55)<.018]=1
    d["baste"]=basted
    d["pin"]=basted
    placed=fitting.relax(d,65 if k[0]!="G" else 145)
    d["pin"]=pins
    return items


def cut(root,out,keys,deep):
    out.mkdir(parents=True,exist_ok=False)
    records=[]
    for k in keys or sorted(json.loads((root/"index.json").read_text())["pieces"]):
        rec=json.loads((root/(k+".json")).read_text())
        g=np.load(root/(k+".npz"))
        d,c=cutting.cut(rec["spec"])
        d["uv"]=np.zeros_like(d["flat"])
        for name,panel in c["panels"].items():
            t=slice(*panel["range"])
            d["wrap"][t],d["uv"][t]=grid(g[name+"_xy"],g[name+"_last"],d["flat"][t])
        rec.update(curves=c,frame=781,level=2,visible=True,support={},folds=[],
                   source="L12",stage="S0",tacks=mount(k,d,"waist" in rec,deep),deep=deep)
        d["fitted"]=d["placed"].copy()
        fitting.weld(d,True)
        rec["lengths"]=drape.lengths(c,d)
        print(k,len(d["xyz"]),rec["lengths"]["ratio"]["placed"],rec["tacks"],flush=True)
        np.savez_compressed(out/(k+".npz"),**d)
        (out/("fit-"+k+".json")).write_text(json.dumps(rec,ensure_ascii=False,indent=2)+"\n")
        records.append((k,rec,d))
    drape.flat_export(out,records)
    (out/"paper.svg").write_text(cutting.diagram(records))


if __name__=="__main__":
    args=argparse.ArgumentParser()
    args.add_argument("root",type=Path)
    args.add_argument("out",type=Path)
    args.add_argument("--deep",action="store_true")
    args.add_argument("keys",nargs="*")
    cut(**vars(args.parse_args(sys.argv[sys.argv.index("--")+1:])))
