"""A fitted game mesh and a paper-space atlas for the local sample.

All five garments have their own islands. Rolled hems and the cut centre of
the brooch remain actual geometry. UV arrays use the glTF convention.
"""
import argparse
from pathlib import Path
import numpy as np
from fibre import PANELS, archive, normals, body, boundary, unit
import clasp
import tresses

LENGTH=1460.
ORIGIN={'G1':(12.,12.),'G2':(566.,12.),'F1':(1123.,12.),
        'E1':(12.,879.),'F2':(353.,879.),'Medallion':(735.,901.)}
PIN=289.


def layout(k,d):
    if k=='Medallion':
        return (np.array(ORIGIN[k])+d['uv']*[PIN,-PIN]+[0.,PIN])/LENGTH
    return (d['flat']-d['flat'].min(0)+ORIGIN[k])/LENGTH


def return_lip(k,src,target,ids,rr,n,x):
    # Restrict the original high profile, including the turn underneath.
    h=dict(np.load(src/('Hem_'+k+'.npz')))
    count=len(h['idx'])//15
    slots=np.arange(len(h['idx'])).reshape(15,count)[[0,3,5,8,11,14]]
    a=slots.ravel()
    b=ids[h['idx'][a]]
    if np.any(b<0):raise ValueError('里口失去原衣缘')
    i=np.arange(len(b),dtype='i').reshape(-1,count)[:-1,:-1].ravel()
    tri=np.vstack([np.c_[i+1,i,i+count],np.c_[i+1,i+count,i+count+1]])
    norm=h['n'][a].copy()
    norm[:count]=n[b[:count]]
    p=h['x'][a]+x[b]-rr[h['idx'][a]]
    p[:count]=x[b[:count]]
    archive(target,'Hem_'+k,**body(p,tri,uv=h['uv'][a],idx=b,n=norm,span=h['span']))


def mesh(source,mapping,target,rings):
    for k in PANELS:
        cut=dict(np.load(mapping/(k+'.npz')))
        src=dict(np.load(source/(k+'.npz')))
        ids,t=cut['source'],cut['t']
        lookup=np.full(len(src['x']),-1,'i')
        lookup[ids]=np.arange(len(ids))
        x=cut['x'][ids]
        # Use area-weighted game normals. The unlit rim needs the same
        # boundary direction as the shoulder surface, including at the UV cut.
        n=normals(x,t)
        uv=layout(k,src)[ids]
        d={name:src[name][ids] for name in ('flat','grain','paths','base','d01','d02','d03','d04')}
        d['d04']+=x-src['x'][ids]
        archive(target,k,**body(x,t,n=n,uv=uv,source=ids,**d))
        return_lip(k,source,target,lookup,src['x'],n,x)
    seat=clasp.seat(False)
    archive(target,'H1',n=normals(seat['x'],seat['t']),**seat)
    pin=clasp.insert(False)
    pin['uv']=layout('Medallion',pin)
    archive(target,'Medallion',n=normals(pin['x'],pin['t']),**pin)
    tresses.bundles(rings,target,False,True,cloth=source)


if __name__=='__main__':
    p=argparse.ArgumentParser()
    for name in ('source','mapping','target','rings'):p.add_argument(name,type=Path)
    mesh(**vars(p.parse_args()))

