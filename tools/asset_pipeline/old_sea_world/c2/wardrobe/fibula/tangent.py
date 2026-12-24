"""MikkTSpace from the game mesh, in exactly the chart used for baking."""
import sys
import hashlib
import shutil
from pathlib import Path
import bpy
import numpy as np
HERE=Path(__file__).resolve().parent
sys.path.insert(0,str(HERE))
from dress import mesh,texture,blender
from take import CLOTH
from studio import multires as mr


def matching_frame(k,data):
    # A small change in Blender's summation order is enough to round a
    # normal to a different byte. Keep the authored basis with its chart.
    link=HERE/'transfer'/(k+'.npz')
    if not link.is_file():return None
    fp=hashlib.sha256()
    for key in ('t','x','n','uv'):
        a=data[key]
        fp.update((key+str(a.shape)+a.dtype.str).encode('ascii'))
        fp.update(a.tobytes())
    with np.load(link) as data:
        if fp.hexdigest()==str(data['fingerprint']):return data['mikk']
    return None


def tangent(source,target,previous=None):
    target.mkdir(parents=True,exist_ok=False)
    for k in CLOTH+('Medallion',):
        data=dict(np.load(source/(k+'.npz')))
        if previous is not None:
            old=np.load(source.parent/previous.name/(k+'.npz'))
            if all(np.array_equal(data[n],old[n]) for n in ('t','x','n','uv')):
                shutil.copyfile(previous/(k+'.npy'),target/(k+'.npy'))
                print(k,'沿用',previous.name,flush=True)
                continue
        saved=matching_frame(k,data)
        if saved is not None:
            np.save(target/(k+'.npy'),saved)
            print(k,'沿用原衣片切线',flush=True)
            continue
        t=data['t']
        ob=mesh(bpy.context.scene.collection,k,data['x'],t)
        texture(ob,data['uv'],t)
        m=ob.data
        m.normals_split_custom_set_from_vertices(blender(data['n']*1.e3))
        m.update()
        m.calc_tangents(uvmap='Papier')
        v=mr.get(m.loops,'tangent','<f4',3)
        hand=mr.get(m.loops,'bitangent_sign','<f4')
        if np.min(hand)!=np.max(hand):raise ValueError('镜像接缝未拆开 '+k)
        dst=np.zeros((len(data['x']),3))
        np.add.at(dst,t.ravel(),v)
        tangent=dst[:,[0,2,1]]*[1.,1.,-1.]
        length=np.linalg.norm(tangent,axis=1,keepdims=True)
        if length.min()<.1:raise ValueError('切线抵消 '+k)
        np.save(target/(k+'.npy'),np.c_[tangent/length,np.full(len(dst),hand[0])].astype('f'))
        m.free_tangents()
        print(k,hand[0],flush=True)


if __name__=='__main__':
    tangent(*[Path(p) for p in sys.argv[sys.argv.index('--')+1:]])

