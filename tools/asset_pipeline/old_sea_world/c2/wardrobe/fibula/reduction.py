"""F3 reduction on the actual 781 edit. Keep original point numbers and borders.

The sculpt and the game surface refer to the same cut sheet. A dangerous
flattening across the paper is repaired by retaining its neighbourhood in 3D.
Do not infer correspondence by proximity to *another* garment.
"""
import argparse
import json
from pathlib import Path
import sys

import bpy
from mathutils import Vector, geometry
import numpy as np

HERE=Path(__file__).resolve().parent
sys.path[:0]=[str(HERE),str(HERE.parents[2]/'workbench')]
from studio import form,form_inspect,wardrobe,history,tailoring
from take import BODY,CLOTH


def reduce(x,t,n,flat,ratio,paths):
    pos=np.ascontiguousarray(x*.001,'<f4')
    normal=np.ascontiguousarray(n,'<f4')
    keep=np.zeros(len(x),'u1')
    rim=wardrobe.boundary(t)
    keep[np.asarray(rim).reshape(-1)]=1
    # Preserve a net of interior samples as in F3, including open planes.
    grid=np.floor(flat/11.5).astype('i')
    keep[np.unique(grid,axis=0,return_index=True)[1]]=1
    def signed(q):
        a,b,c=flat[q].transpose(1,0,2)
        return (b[:,0]-a[:,0])*(c[:,1]-a[:,1])-(b[:,1]-a[:,1])*(c[:,0]-a[:,0])
    sign=np.sign(np.median(signed(t)))
    if np.min(signed(t)*sign)<=0:raise ValueError('纸样已翻面')
    proposal=wardrobe.reduce_patch(pos,normal,t,keep,ratio)
    # Protect the same physical border on both ends of the transfer.
    # Add the protected region after reduction to avoid taking vertices
    # out of the long uninterrupted folds to meet a global target.
    pin=np.linalg.norm(x-[150.4,1343.52,32.75],axis=1)
    inside=np.flatnonzero((pin<57.)|(paths[:,0]<2.32))
    tape=np.flatnonzero((paths[:,2]<29.)|(pin<93.))
    net=np.unique(np.floor(flat[tape]/2.92),axis=0,return_index=True)[1]
    ids=np.unique(np.r_[proposal.ravel(),inside,tape[net]])
    local=np.full(len(x),-1,int)
    local[ids]=np.arange(len(ids))
    links=dict(rim)
    ring=[rim[0][0]]
    for i in range(len(links)-1):ring.append(links[ring[-1]])
    boundary=local[ring]
    if boundary.min()<0 or len(set(ring))!=len(rim):raise ValueError('断开的裁片')
    # The shoulder is a single dart-free pattern. Delaunay in the cut
    # plane avoids bridges across a pleat. Resolve original point IDs
    # explicitly because the tessellator can reorder them.
    coords=[Vector((float(u),float(v))) for u,v in flat[ids]]
    _,_,faces,original,_,_=geometry.delaunay_2d_cdt(
        coords,[],[boundary.tolist()],1,1.e-6,True)
    if len(original)!=len(ids) or any(len(v)!=1 for v in original):
        raise ValueError('三角化增加了无来源的点')
    q=np.asarray(original,int).ravel()[np.asarray(faces,int)]
    if sign<0:q=q[:,::-1]
    if wardrobe.boundary(ids[q])!=rim or np.min(signed(ids[q])*sign)<=0:
        raise ValueError('纸样、朝向或开边不一致')
    return ids,q


def run(edit,parent,out,ratio,reuse):
    bpy.ops.wm.open_mainfile(filepath=str(edit),load_ui=False,use_scripts=False)
    rig=form.FormRig(bpy.context.scene)
    rig.guard()
    if tailoring.source_key(rig.state())!=BODY or rig.scene.frame_current!=781:
        raise ValueError('需要 R14b 的 05 肩部工程')
    out.mkdir(parents=True,exist_ok=False)
    doc=dict(edit=history.checksum(edit),source=parent.name,pieces={},inherit=bool(reuse))
    for k in CLOTH:
        ob=next(o for o in rig.scene.objects if o.get('cloth','')==k and not o.get('hem'))
        x,t,_=form_inspect.gather(ob)
        x=x[:,[0,2,1]]
        d=dict(np.load(parent/(k+'.npz')))
        if not np.array_equal(t,d['t']):raise ValueError(k+' · 改过拓扑，请重建纸样对应')
        n=np.array([tuple(v.normal) for v in ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).data.vertices])
        n=n[:,[0,2,1]]*[1.,1.,-1.]
        if reuse is None:
            ids,q=reduce(x,t,n,d['flat'],ratio,d['paths'])
        else:
            prev=np.load(reuse/(k+'.npz'))
            ids,q=prev['source'],prev['t']
            if not np.array_equal(prev['flat'],d['flat'][ids]):
                raise ValueError(k+' · 仅同纸样与截面可复用减面')
        # Save the actual edited position, even in the second impression.
        np.savez(out/(k+'.npz'),x=x.astype('f'),source=ids.astype('i'),t=q.astype('i'))
        doc['pieces'][k]=dict(original=len(t),game=len(q),vertices=len(ids),
            furthest_edit_mm=float(np.linalg.norm(d['x']-x,axis=1).max()))
        print(k,len(t),'→',len(q),flush=True)
    (out/'pieces.json').write_text(json.dumps(doc,ensure_ascii=False,indent=2)+'\n')
    rig.guard()


if __name__=='__main__':
    p=argparse.ArgumentParser()
    for field in ['edit','parent','out']:p.add_argument(field,type=Path)
    p.add_argument('--ratio',type=float,default=.073)
    p.add_argument('--reuse',type=Path)
    run(**vars(p.parse_args(sys.argv[sys.argv.index('--')+1:])))

