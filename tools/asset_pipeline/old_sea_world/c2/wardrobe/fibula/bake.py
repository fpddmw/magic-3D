"""Bake the shoulder into disjoint islands in garment coordinates.

One high and one game chart per pass. High samples are 781 Blender edits,
never a ray cast through the assembly. Output is raw RGB for Godot import.
"""
import argparse
import ctypes as ct
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import numpy as np
from scipy.ndimage import distance_transform_edt
from fibre import PANELS, normals
from imprint import layout, LENGTH

HERE=Path(__file__).resolve().parent
NAMES=PANELS+('Medallion',)


def library(folder,colour):
    source=HERE/('paint.cpp' if colour else 'relief.cpp')
    key=hashlib.sha256(source.read_bytes()+(HERE/'relief.cpp').read_bytes()).hexdigest()[:16]
    path=folder/('shoulder-'+key+('.dylib' if sys.platform=='darwin' else '.so'))
    if not path.exists():
        subprocess.run(['c++','-std=c++17','-O3','-fPIC','-dynamiclib' if sys.platform=='darwin' else '-shared',
                        str(source),'-o',str(path)],check=True)
    lib=ct.CDLL(str(path))
    lib.lay_down.argtypes=[ct.c_int]*4+[ct.c_void_p]*5
    lib.lay_down.restype=ct.c_int
    lib.stamp.argtypes=[ct.c_int]*3+[ct.c_void_p]*6
    lib.stamp.restype=None
    if colour:
        lib.illuminate.argtypes=[ct.c_int]*3+[ct.c_float]+[ct.c_void_p]*6
        lib.illuminate.restype=None
    return lib


def ptr(*items):
    return [a.ctypes.data for a in items]


def land(lib,uv,t,values,shape):
    h,w=shape
    t=np.ascontiguousarray(t,'<i4')
    uv=np.ascontiguousarray(uv,'<f4')
    values=np.ascontiguousarray(values,'<f4')
    mask=np.zeros((h,w),'u1')
    output=np.zeros((h,w,values.shape[1]),'<f4')
    degenerate=lib.lay_down(w,h,values.shape[1],len(t),*ptr(t,uv,values,output,mask))
    if degenerate:raise ValueError('无面积的烘焙三角')
    return output,mask


def piece(lib,k,master,game,mapping,basis,size,colour):
    a=dict(np.load(master/(k+'.npz')))
    b=dict(np.load(game/(k+'.npz')))
    tan=np.load(basis/(k+'.npy'))
    uv=layout(k,a)*size
    start=np.maximum(0,np.floor(uv.min(0)).astype(int)-22)
    stop=np.minimum(size,np.ceil(uv.max(0)).astype(int)+22)
    w,h=stop-start
    if k=='Medallion':
        p=a['x']
        field=np.c_[a['bias'],np.zeros((len(p),2)),a['uv']]
    else:
        p=np.load(mapping/(k+'.npz'))['x']
        field=np.c_[a['paths'],a['grain']]
    hi,m=land(lib,uv-start,a['t'],np.c_[p,normals(p,a['t']),field],(h,w))
    lo,v=land(lib,b['uv']*size-start,b['t'],np.c_[b['n'],tan],(h,w))
    cover=m&v
    # The low circular inlay and the finely sampled master are different
    # inscribed polygons. Only subpixel differences on their *perimeters*
    # are permitted. Interior gaps must not be covered by dilation.
    from scipy.ndimage import binary_erosion
    if not cover.any() or np.any(binary_erosion(m|v)&(m^v)):
        raise ValueError(k+' · 岛内有未对应的像素')
    if np.any(m^v):print(k,'边界单侧覆盖',int((m^v).sum()))
    def rgb():return np.zeros((h,w,3),'u1')
    blocks={name:rgb() for name in ['Sculpt','Mask','Emphasis']}
    lib.stamp(w,h,NAMES.index(k),*ptr(hi,lo,cover,*blocks.values()))
    if colour:
        blocks['Ground']=rgb()
        blocks['Woven']=rgb()
        lib.illuminate(w,h,NAMES.index(k),float(LENGTH/size),*ptr(hi,cover,blocks['Sculpt'],
                       blocks['Mask'],blocks['Ground'],blocks['Woven']))
        if k!='Medallion':
            from strokes import apply
            apply(lib,k,a,uv-start,LENGTH/size,cover,blocks,ptr)
    return start,cover,blocks


def run(master,game,mapping,basis,dest,size,colour):
    dest.mkdir(exist_ok=False,parents=True)
    lib=library(dest,colour)
    print('烘焙',size,flush=True)
    images={}
    region=np.zeros((size,size),'u1')
    doc=dict(master=master.name,game=game.name,size=size,colour=colour,files={},islands={})
    for i,k in enumerate(NAMES):
        (x,y),mask,blocks=piece(lib,k,master,game,mapping,basis,size,colour)
        distance,near=distance_transform_edt(1-mask,return_indices=True)
        reach=distance<20.
        h,w=mask.shape
        old=region[y:y+h,x:x+w]
        if np.any(old[reach]):raise ValueError(k+' · UV 留边不足')
        old[reach]=i+1
        self_hash={}
        for name,data in blocks.items():
            if name not in images:
                img=np.zeros((size,size,3),'u1')
                if name in ('Sculpt','Woven'):img[:]=[128,128,255]
                images[name]=img
            self_hash[name]=hashlib.sha256(data.tobytes()).hexdigest()
            out=images[name][y:y+h,x:x+w]
            out[reach]=data[near[0][reach],near[1][reach]]
        doc['islands'][k]=dict(region=[int(x),int(y),w,h],count=int(mask.sum()),hash=self_hash)
        print(k,int(mask.sum()),flush=True)
        del mask,near,blocks
    if colour:
        # Store the changing reflectance of brush edges and short bright
        # fibres in the unused channel of the linear mask. 255 = unpainted.
        accent=images['Brushwork'][:,:,0].astype('f')/255.
        chalk=np.clip((images['Ground'][:,:,1].astype('f')-226)/26,0,1)
        relief=1.-np.maximum(accent,chalk*chalk)
        packed=np.concatenate((images['Mask'],np.rint(relief*255.).astype('u1')[:,:,None]),axis=2)
        packed.tofile(dest/'Mask.rgba')
        doc['weave']='Mask.rgba'
    for name,a in images.items():
        f=name+'.rgb'
        a.tofile(dest/f)
        doc['files'][name]=f
    (dest/'atlas.json').write_text(json.dumps(doc,ensure_ascii=False,indent=2)+'\n')


if __name__=='__main__':
    p=argparse.ArgumentParser()
    for field in ['master','game','mapping','basis','dest']:p.add_argument(field,type=Path)
    p.add_argument('--size',type=int,default=4096)
    p.add_argument('--colour',action='store_true')
    run(**vars(p.parse_args()))

