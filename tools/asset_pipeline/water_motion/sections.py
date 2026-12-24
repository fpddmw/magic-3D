"""Offline comparison for the water study. Run with numpy, scipy, scikit-image.
Sample from closed FLIP boundaries, or read point/speed pairs from the workshop.
Reconstruction receives centroids, volumes and pitch only. Z is up in Blender.
"""
from pathlib import Path
import argparse
import numpy as np
from scipy.spatial import cKDTree
from skimage.measure import marching_cubes
from surface import root,bobj

def reduce_mesh(frame,h):
    # Integrate the interior of a closed surface along parallel columns.
    # FLIP triangles are smaller than the target cell, so rasterize on
    # a finer grid and retain only the first two integrals per cell.
    pts,faces=bobj('lift',frame)
    step=h/4
    u=pts.astype(np.float64)/step
    origin=4*np.floor(u.min(0)/4)-1.48173
    u-=origin
    shape=(np.ceil(u.max(0)/4).astype(int)+1)*4
    ends=np.zeros(shape,dtype=np.int16)
    for j in range(0,len(faces),50000):
        tri=u[faces[j:j+50000]]
        lo=np.ceil(tri[:,:,:2].min(1)).astype(int)
        span=np.floor(tri[:,:,:2].max(1)).astype(int)+1-lo
        for x in range(span[:,0].max()):
            for y in range(span[:,1].max()):
                idx=(span[:,0]>x)&(span[:,1]>y)
                pixel=lo[idx]+(x,y)
                a,b,c=tri[idx].transpose(1,0,2)
                v,w=b-a,c-a
                d=pixel-a[:,:2]
                area=v[:,0]*w[:,1]-v[:,1]*w[:,0]
                s=(d[:,0]*w[:,1]-d[:,1]*w[:,0])/np.where(area!=0,area,1.)
                t=(v[:,0]*d[:,1]-v[:,1]*d[:,0])/np.where(area!=0,area,1.)
                ok=(s>=0)&(t>=0)&(s+t<=1)&(area!=0)
                z=np.ceil((a[:,2]+v[:,2]*s+w[:,2]*t)[ok]).astype(int)
                np.add.at(ends,(*pixel[ok].T,z),np.sign(area[ok]).astype(int))
    inside=np.cumsum(ends,axis=2)
    # Discard ambiguous columns intersecting an open edge.
    sites=np.column_stack(np.where((inside!=0)&(inside[:,:,-1:]==0)))
    key=np.ravel_multi_index((sites//4).T,shape//4)
    mass=np.bincount(key)
    pos=np.stack([np.bincount(key,axis)[mass>0] for axis in sites.T],1)
    pos=(pos/mass[mass>0,None]+origin)*step
    return pos,mass[mass>0]*step**3

def recover(pos,volume,h,directional):
    # Isotropic sphere union vs a local covariance kernel. Thin regions
    # use narrower normal support. Isolated drops have no inferred axes.
    p=pos/h
    weight=volume/h**3
    if directional:
        ds,idx=cKDTree(p).query(p,k=min(42,len(p)))
        w=np.maximum(0,1-(ds/2.33)**2)**2 * np.sqrt(weight[idx])
        w/=w.sum(1,keepdims=True)
        centre=np.einsum('ij,ijk->ik',w,p[idx])
        delta=p[idx]-centre[:,None]
        cov=np.einsum('ij,ijk,ijl->ikl',w,delta,delta)
        eigen,basis=np.linalg.eigh(cov)
        spread=np.sqrt(eigen+.039)
        spread/=np.prod(spread,1,keepdims=True)**(1/3)
        strength=np.clip(eigen[:,1]*5,0,1)
        scales=1+strength[:,None]*(np.clip(spread,.42,1.66)-1)
        p=p+.42*(centre-p)*strength[:,None]
    # Evaluate compact support around each occupied cell.
    step=.22
    c=(p-p.min(0))+2.4
    grid=np.zeros(np.ceil((c.max(0)+2.4)/step).astype(int),dtype='f')
    offsets=np.mgrid[-8:9,-8:9,-8:9].reshape(3,-1).T
    offsets=offsets[(offsets**2).sum(1)<=8.5**2]
    for i in range(0,len(c),96):
        sl=slice(i,i+96)
        ix=np.rint(c[sl]/step).astype(int)[:,None]+offsets
        d=ix*step-c[sl,None]
        if directional:
            r=np.einsum('ijk,ikl->ijl',d,basis[sl])/scales[sl,None]
            q=np.maximum(0,1-(r*r).sum(2)/1.43**2)**3*weight[sl,None]
            ok=q>0
            np.add.at(grid,tuple(ix[ok].T),q[ok])
        else:
            q=.59*weight[sl,None]**(1/3)-np.linalg.norm(d,axis=2)
            ok=q>-.18
            np.maximum.at(grid,tuple(ix[ok].T),q[ok]+.18)
    v,f,*_=marching_cubes(grid,.245 if directional else .18)
    return (v*step+p.min(0)-2.4)*h,f[:,::-1]

if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('frames',help='first:stop:step')
    parser.add_argument('--pitch',type=float,default=.044)
    parser.add_argument('--workshop',type=Path)
    args=parser.parse_args()
    for frame in range(*map(int,args.frames.split(':'))):
        if args.workshop:
            raw=np.fromfile(args.workshop/f'{frame:04}.bin',np.float32).reshape(-1,6)
            pos=raw[:,[0,2,1]]*(1,-1,1)
            volume=np.full(len(raw),args.pitch**3)
            name='lab_'+args.workshop.name
        else:
            name='lab_lift'
            pos,volume=reduce_mesh(frame,args.pitch)
        for directional in [False,True]:
            path=root/(name+('_axes' if directional else '_balls'))
            path.mkdir(exist_ok=True)
            p,f=recover(pos,volume,args.pitch,directional)
            np.savez(path/f'{frame:04}.npz',p=p,f=f)
        print(frame,len(pos),volume.sum(),flush=True)
