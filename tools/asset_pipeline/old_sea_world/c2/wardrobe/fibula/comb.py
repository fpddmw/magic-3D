"""Recover the active R14 lock rings, their original 33b guides and weights.

The original archive stays outside the scene. The 05 assembly is read-only.
Axes here are unposed glTF, distinct from the mounted 05 cloth.
"""
import sys
import json
from pathlib import Path
import bpy
import numpy as np
HERE=Path(__file__).resolve().parent
sys.path.insert(0,str(HERE))
from take import source
from studio import multires as mr, form_inspect


def tubes(obj,archive):
    """In R14 each closed guide ends in its two end rings."""
    chart=json.loads(archive['guides_mm'])
    cursor=fi=0
    faces=obj.data.polygons
    cases=[]
    while fi<len(faces):
        m=faces[fi].vertices[1]-cursor
        if m<3:raise ValueError(obj.name+' · 截面环顺序')
        start=fi
        while faces[fi].vertices[0]==cursor+fi-start:fi+=1
        n=(fi-start)//m+1
        if len(faces[fi].vertices)!=m or len(faces[fi+1].vertices)!=m:
            raise ValueError(obj.name+' · 发尾')
        g=chart[len(cases)] if len(cases)<len(chart) else None
        cases.append(dict(begin=cursor,rings=n,sides=m,guide=g))
        cursor+=m*n
        fi+=2
    if cursor!=len(obj.data.vertices) or len(cases)<len(chart):raise ValueError(obj.name)
    return cases


def extract(root,out):
    rig=source(root)
    carrier=rig.scene.objects['OldSea_Locks']
    out.mkdir(exist_ok=False,parents=True)
    bones=list(carrier.data.bones.keys())
    doc=dict(bones=bones,locks={})
    transforms=np.array([np.array(carrier.matrix_world@b.matrix@b.bone.matrix_local.inverted()) for b in carrier.pose.bones])
    np.save(out/'mount.npy',transforms)
    for ob in sorted(carrier.children,key=lambda a:a.name):
        if ob.type!='MESH' or not ob.name.startswith('Flow_') or ob.name=='Flow_Cap':continue
        tag=ob.name[5:]
        src=bpy.data.objects[ob['source_lock']]
        tubes_info=tubes(ob,src)
        doc['locks'][tag]=tubes_info
        p=mr.points(ob.data)
        original=mr.points(src.data)
        if 'Value' in ob.data.color_attributes:
            tint=mr.get(ob.data.color_attributes['Value'].data,"color","<f4",4)
        else:tint=np.ones((len(p),4))
        ws=np.zeros((len(p),len(bones)))
        for v in ob.data.vertices:
            for pair in v.groups:
                ws[v.index,bones.index(ob.vertex_groups[pair.group].name)]=pair.weight
        ws/=ws.sum(1,keepdims=True)
        w=np.einsum("ni,ijk->njk",ws,transforms)
        mounted=np.einsum("nij,nj->ni",w,np.c_[p,np.ones(len(p))])[:,:3]*1000.
        target=form_inspect.gather(ob)[0]*[1.,-1.,1.]
        error=np.linalg.norm(target-mounted,axis=1).max()
        if error>.1:raise ValueError('未能复现 781 '+ob.name+' '+str(error))
        def restore(x):
            return (x[:,[0,2,1]]*[1.,1.,-1.]).astype('f')
        x=restore(p*1000.)
        np.savez(out/(tag+'.npz'),x=x,pose=restore(target),weights=ws.astype('f'),
                 original=restore(original*1000.),color=tint)
    (out/'assembly.json').write_text(json.dumps(doc,indent=2,ensure_ascii=False)+'\n')
    rig.guard()


if __name__=='__main__':
    extract(*[Path(p).resolve() for p in sys.argv[sys.argv.index('--')+1:]])

