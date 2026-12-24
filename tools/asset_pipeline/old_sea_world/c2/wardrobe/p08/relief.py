"""Evaluated 781 high surfaces, one cloth island per projection target."""
import bpy,sys,numpy as np
from pathlib import Path
out=Path(sys.argv[sys.argv.index('--')+1])
out.mkdir(exist_ok=False,parents=True)
bpy.context.scene.frame_set(781)
deps=bpy.context.evaluated_depsgraph_get()
for o in bpy.context.scene.objects:
    if not o.name.startswith("OS · ") or o.type!='MESH': continue
    item=o.evaluated_get(deps)
    m=item.data
    t=np.array(item.matrix_world)
    v=np.empty((len(m.vertices),3),dtype='f')
    n=np.empty_like(v)
    m.vertices.foreach_get('co',v.ravel())
    m.vertices.foreach_get('normal',n.ravel())
    x=(np.einsum('ij,kj->ki',t[:3,:3],v)+t[:3,3])[:,[0,2,1]]*[1,1,-1]
    normal=np.einsum('ij,ki->kj',np.linalg.inv(t[:3,:3]),n)[:,[0,2,1]]*[1,1,-1]
    normal/=np.maximum(np.linalg.norm(normal,axis=1)[:,None],1.e-9)
    uv=np.empty((len(m.loops),2),dtype='f')
    m.uv_layers[0].data.foreach_get('uv',uv.ravel())
    uv[:,1]=1.-uv[:,1]
    ids=np.empty(len(m.loops),dtype=np.int32)
    m.loops.foreach_get('vertex_index',ids)
    coords=np.zeros((len(v),2),dtype='f')
    coords[ids]=uv
    if not np.isfinite(x).all() or not np.isfinite(normal).all():
        raise ValueError(o.name)
    print(coords.min(0),coords.max(0))
    print(o.name,len(v),x.min(0).round(3),x.max(0).round(3))
    np.savez(out/(o.name[5:]+'.npz'),paper=coords,points=x.astype('f'),normals=normal.astype('f'))
