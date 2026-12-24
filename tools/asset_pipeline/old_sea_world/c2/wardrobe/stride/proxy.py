"""F3 temporary motion surfaces. Read a guarded 781 document and copy the garment only."""
import argparse
import json
import sys
from pathlib import Path

import bpy
import numpy as np

HERE=Path(__file__).resolve().parent
sys.path[:0]=[str(HERE),str(HERE.parents[2]/"workbench")]
from studio import form,form_inspect,history,native,tailoring,wardrobe
from studio import multires as mr
from studio.surface import MM
from fall import ORDER


def motion_copy(ready,out):
    bpy.ops.wm.open_mainfile(filepath=str(ready/"edit.blend"),load_ui=False,use_scripts=False)
    rig=form.FormRig(bpy.context.scene)
    rig.guard()
    assert rig.scene.frame_current==781
    state=rig.state()
    if set(state["pattern"])!=set(ORDER):
        raise ValueError("不完整的运动样")
    out.mkdir(parents=True,exist_ok=False)
    index=dict(stage=rig.scene["form_revision"],body=tailoring.source_key(state),
               checksum=history.checksum(ready/"edit.blend"),pieces={})
    for ob in list(rig.scene.objects):
        k=ob.get("study_layer","")
        if not k:continue
        paper=state["pattern"].get(k)
        if paper and not paper.get("solve"):
            raise ValueError("纸样尚未落布")
        pins=[]
        cuts={}
        if paper:
            data=tailoring.data_for(rig,paper)
            xyz,tri,_=form_inspect.gather(ob)
            pins=xyz[data["pins"]>.99]
            uv=data["uv"].copy()
            if k=="B1":
                for name,offset in (("aft",.5),("fore",-.5)):
                    start,end=paper["curves"]["panels"][name]["range"]
                    uv[start:end,0]=(uv[start:end,0]+offset)*np.pi
                uv=np.c_[np.sin(uv[:,0]),np.cos(uv[:,0]),uv[:,1]]
            cuts["cut_points"]=xyz[data["mapping"]][:,[0,2,1]]*.001
            cuts["grain"]=uv
            ob=native.mesh(rig.scene,"运动副本-"+k,xyz,tri,[],smooth=1)
            ob.modifiers[-1].boundary_smooth="PRESERVE_CORNERS"
        else:
            # The existing fitted undershirt, boot lasts and shoulder clasp.
            ob=ob.copy()
            rig.scene.collection.objects.link(ob)
            for mod in tuple(ob.modifiers):
                if mod.type=="SOLIDIFY":ob.modifiers.remove(mod)
                elif mod.type=="SUBSURF":mod.levels=1
        bpy.context.view_layer.update()
        ev=ob.evaluated_get(bpy.context.evaluated_depsgraph_get())
        geo=ev.data
        geo.calc_loop_triangles()
        pos=mr.points(geo)
        normals=mr.get(geo.vertices,"normal","<f4",3)
        tri=mr.get(geo.loop_triangles,"vertices","<i4",3)
        rim=wardrobe.boundary(tri)
        keep=np.zeros(len(pos),"u1")
        keep[np.array(rim,int).ravel()]=1
        ratio={"A1":.55,"A2":.55,"A3":.55,"H1":.7}.get(k,.39)
        q=wardrobe.reduce_patch(np.ascontiguousarray(pos,dtype="<f4"),
                                np.ascontiguousarray(normals,dtype="<f4"),tri,keep,ratio)
        if wardrobe.boundary(q)!=rim:
            raise ValueError("减面改变衣缘 "+k)
        ids,remap=np.unique(q.ravel(),return_inverse=True)
        xyz=(pos[ids]*MM)[:,[0,2,1]]*.001
        nr=(normals[ids]*np.sign(MM))[:,[0,2,1]]
        pp=np.array(pins,dtype=float).reshape(-1,3)[:,[0,2,1]]*.001
        np.savez_compressed(out/(k+".npz"),x=xyz,n=nr,t=remap.reshape(-1,3),
                            pins=pp,source=ids,**cuts)
        index["pieces"][k]=dict(vertices=len(ids),faces=len(q),before=len(tri),boundary=len(rim),
                                pattern=paper["signature"] if paper else "L12")
        print(k,len(ids),len(tri),len(q),flush=True)
        mr.discard(ob)
    (out/"edition.json").write_text(json.dumps(index,indent=2,ensure_ascii=False))


if __name__=="__main__":
    args=argparse.ArgumentParser()
    args.add_argument("ready",type=Path)
    args.add_argument("out",type=Path)
    motion_copy(**vars(args.parse_args(sys.argv[sys.argv.index("--")+1:])))
