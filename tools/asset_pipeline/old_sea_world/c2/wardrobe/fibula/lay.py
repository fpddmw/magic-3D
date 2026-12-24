"""Seat lower locks on the two local dress surfaces. No camera projection.

Coordinates are those of the wearer's 05, including the tilt of the neck.
An upper envelope through the dressing in body space gives the required
clearance of a whole hair section. The resulting displacement is brought
back to each strand's rest frame for the existing animation.
"""
import numpy as np
from scipy.ndimage import maximum_filter, maximum_filter1d, gaussian_filter1d
from fibre import unit,norm,fade,archive,normals

FOLLOW=('Relief','Drift','Zephyr')


def envelopes(path):
    sides={}
    for sign,group in [(1,['E1']),(-1,['F1','F2'])]:
        x=np.vstack([np.load(path/(key+'.npz'))['x'] for key in group])
        x=x[(x[:,1]>953.)&(sign*x[:,2]>8.)]
        ij=np.rint(x[:,:2]+[320.,-950.]).astype(int)
        field=np.zeros((641,660))
        np.maximum.at(field,tuple(ij.T),sign*x[:,2])
        sides[sign]=maximum_filter(field,size=9)
    return sides


def offset(rings,sides):
    centre=rings.mean(1)
    if np.min(centre[:,1])>1400.:return np.zeros_like(centre)
    front=centre[-1,2]>0.
    sign=1 if front else -1
    x,y,z=centre.T
    samples=np.rint(rings[:,:,:2]+[320.,-950.]).astype(int)
    a,b=samples.transpose(2,0,1)
    outside=sides[sign][a.clip(0,640),b.clip(0,659)]
    depth=np.amax(outside-sign*rings[:,:,2],axis=1)
    # Leave a small allowance under the spiral when it moves against
    # the fit. Do not drag the roots across the nape as a result.
    free=np.clip(depth+5.5,0.,46.)
    distance=np.linalg.norm(np.diff(centre,axis=0),axis=1).sum()
    span=(len(y)-1)/max(1.,distance)
    if front:
        common=fade(y,1390.,1290.)*(14.+5.*fade(x,-96.,-47.))
        pressure=fade(y,1384.,1333.)*fade(z,13.,59.)
    else:
        common=fade(y,1450.,1320.)*(16.+6.*fade(x,41.,89.))
        pressure=fade(y,1431.,1380.)*fade(-z,85.,128.)
    d=np.maximum(common,pressure*free)
    foot=maximum_filter1d(d,2*int(span*21.)+1,mode='nearest')
    eased=gaussian_filter1d(foot,max(span*12.,.48),mode='nearest')
    carried=np.maximum(d*.95,eased)
    return np.stack([np.zeros_like(y),np.zeros_like(y),sign*carried],axis=1)


def rest_offset(delta,groups,weights,matrices):
    local=np.einsum('ij,ijkm->ikm',weights,matrices[groups,:3,:3])
    shift=delta[:,[0,2,1]]*[1.,-1.,1.]
    raw=np.linalg.solve(local,shift[:,:,None])[:,:,0]
    return raw[:,[0,2,1]]*[1.,1.,-1.]


def repay(part,matrices,sides):
    from tresses import pose
    p=pose(part['rest'],part['joints'],part['w'],matrices)
    n=int(np.sum(part['uv'][:,1]==0.))
    shift=offset(p.reshape(-1,n,3),sides)
    delta=rest_offset(shift.repeat(n,axis=0),part['joints'],part['w'],matrices)
    part['rest']=part['rest']+delta
    raw=normals(part['rest'],part['t']).reshape(-1,n,3)
    raw[:,0]=raw[:,-1]=unit(raw[:,0]+raw[:,-1])
    part['n']=raw.reshape(-1,3)
    return part


def follow(doc,source,path,matrices,sides):
    from tresses import comb_weights
    for key in FOLLOW:
        d=np.load(source/(key+'.npz'))
        p=d['pose']
        change=np.zeros_like(p)
        for q in doc['locks'][key]:
            i,m,n=q['begin'],q['sides'],q['rings']
            sl=slice(i,i+n*m)
            change[sl]=offset(p[sl].reshape(n,m,3),sides).repeat(m,axis=0)
        g,w=comb_weights(d['weights'])
        dx=rest_offset(change,g,w,matrices)
        archive(path,'Along_'+key,delta=dx,base=d['x'],x=p+change)

