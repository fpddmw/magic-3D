"""Shoulder hair, in unposed glTF millimetres. Retain the 33b part, crown and braid.

Fit the archived section to its matching R14 ring before detailing it. Width,
parting and small ridges consequently rotate *with* the lock. New loose
locks are separate surfaces with their own roots on these same guides.
"""
from pathlib import Path
import argparse
import json
import numpy as np
from scipy.interpolate import CubicSpline, PchipInterpolator
from fibre import archive, unit, norm, fade, bell, normals

LOCAL=('Cascade','Current','Rapids','Nape')
RANGES={'Cascade':(4,19),'Rapids':(6,18),'Current':(2,12),'Nape':(3,14)}
TAU=2.*np.pi


def cross_section(points,ref,along,around):
    """Refit the high cross section, including the strand lobes in 33b."""
    n,m=points.shape[:2]
    centre=points.mean(1)
    if ref is None:
        sections=points-centre[:,None]
    else:
        h,w=ref.shape[:2]
        at=np.linspace(0,h-1,n).round().astype(int)
        radial=np.linspace(0,w,m,endpoint=False).round().astype(int)
        template=ref[at]
        a=template[:,radial]
        avg=a.mean(1)
        # In each plane use the two principal directions. The third
        # component is not identifiable on a nearly flat ring.
        seed=a-avg[:,None]
        l,b,r=np.linalg.svd(seed,full_matrices=False)
        flip=np.transpose(r[:,:2],(0,2,1))/np.maximum(1.e-7,b[:,:2])[:,None]
        projection=flip@np.transpose(l[:,:,:2],(0,2,1))@(points-centre[:,None])
        sections=(template-avg[:,None])@projection
        # The shoulder fitting also pushed some parts of a ring by hand.
        # Restore that non-affine residual without discarding the high flutes.
        residual=points-centre[:,None]-sections[:,radial]
        delta=CubicSpline(np.r_[radial,w],np.concatenate([residual,residual[:,:1]],1),
                          axis=1,bc_type='periodic')(np.arange(w))
        sections+=delta
        if np.max(norm(sections[:,radial]-(points-centre[:,None])))>.002:
            raise ValueError('原手修点必须保留')
    angular=np.linspace(0.,1.,sections.shape[1]+1)
    shape=CubicSpline(angular,np.concatenate([sections,sections[:,:1]],1),axis=1,bc_type='periodic')(around)
    stem=np.linspace(0.,1.,n)
    return CubicSpline(stem,centre)(along),CubicSpline(stem,shape)(along)


def comb_weights(p):
    p=np.maximum(p,0.)
    flat=p.reshape(-1,p.shape[-1])
    ids=np.argsort(-flat,axis=1,kind='stable')[:,:4]
    w=np.take_along_axis(flat,ids,axis=1)
    w/=np.maximum(w.sum(1,keepdims=True),1.e-7)
    return ids.astype('i'),w


def taper(s,lift,offset):
    t=fade(s,.014,.29)
    fly=s**4
    return t*(1.-fly)*lift+fly*offset


def pose(p,groups,weights,matrices):
    """The 05 position for sculpt review, using only S3 carrier bones."""
    tf=np.einsum('ij,ijkm->ikm',weights,matrices[groups])
    v=np.einsum('ijk,ik->ij',tf,np.c_[p[:,0],-p[:,2],p[:,1],np.full(len(p),1000.)])
    return v[:,[0,2,1]]*[1.,1.,-1.]


def make(grid,slots,shade,grain,ends=True):
    n,m=grid.shape[:2]
    # One shared section normal across the circumference UV cut.
    p=grid.reshape(-1,3)
    tile=np.arange(len(p)).reshape(n,m)
    a=tile[:-1,:-1].ravel()
    f=np.vstack([np.c_[a,a+m,a+m+1],np.c_[a,a+m+1,a+1]])
    c=grid.mean(1)
    facing=np.sum((p[f[:,0]]-c[f[:,0]//m])*np.cross(p[f[:,1]]-p[f[:,0]],p[f[:,2]]-p[f[:,0]]))
    if facing<0:f=f[:,::-1]
    face=normals(p,f)
    left,right=tile[:,0],tile[:,-1]
    face[left]=face[right]=unit(face[left]+face[right])
    uv=np.stack(np.meshgrid(np.linspace(0,1,m),np.linspace(0,1,n)),axis=-1)
    if ends:
        caps=[]
        for row,order in [(0,1),(-1,-1)]:
            ring=tile[row,:-1]
            if order*np.sign(facing)==-1:ring=ring[::-1]
            caps.extend(np.c_[np.full(len(ring)-2,ring[0]),ring[1:-1],ring[2:]])
        f=np.vstack([f,caps])
    if slots.ndim==2:
        slots=np.repeat(slots[:,None,:],m,axis=1)
    i,w=comb_weights(slots)
    return dict(rest=p,t=f.astype('i'),uv=uv.reshape(-1,2),n=face,joints=i,w=w,
                shade=np.clip(np.broadcast_to(shade,(n,m)).ravel(),0.,1.),
                strand=np.broadcast_to(grain,(n,m)).ravel())


def lock(key,code,q,source,ref,high):
    n,m,offset=q['rings'],q['sides'],q['begin']
    sl=slice(offset,offset+n*m)
    base=source['x'][sl].reshape(n,m,3)
    seed=source['weights'][sl].reshape(n,m,-1)
    c=source['color'][sl,0].reshape(n,m)
    along=np.linspace(0.,1.,(n-1)*(4 if high else 2)+1)
    sides=RANGES[key][1] if ref is not None else m+1
    around=np.linspace(0.,1.,(sides*(4 if high else 1))+1)
    centre,ring=cross_section(base,ref,along,around)
    t=along[:,None]
    a=around[None,:]
    phi=.81*code+RANGES[key][0]*.39
    angle=TAU*(a+.038*np.sin(phi+7.2*t)+.022*np.sin(13.6*t-phi*.71)-.104*t)
    bank=.054*np.sin(3.*angle+phi)+.040*np.sin(5.*angle-phi*.26+3.1*t)
    wave=8.*angle+1.1*np.cos(4.*angle+.81*phi)+np.sin(10.*t+phi)
    chisel=.025*np.sin(wave)+.011*np.cos(wave*2.+phi)
    width=1.+(bank+chisel)*fade(t,.01,.23)*fade(t,1.,.84)
    if key=='Cascade' and code==4:
        # The bright curl opens into the three fingers in tendril.FRONT
        # just past the shoulder. Retain the 33b guide at its roots.
        width*=1.-.425*fade(t,.583,.766)-.155*fade(t,.789,.941)
    points=centre[:,None]+ring*width[:,:,None]
    # The same angular and longitudinal knots carry the skin through the fit.
    g=np.arange(m+1,dtype=float)/m if ref is None else np.r_[np.linspace(
        0.,ref.shape[1],m,endpoint=False).round()/ref.shape[1],1.]
    def fit(v):
        row=np.linspace(0.,1.,n)
        v=np.concatenate([v,v[:,:1]],axis=1)
        return PchipInterpolator(row,PchipInterpolator(g,v,axis=1)(around))(along)
    shade=(fit(c)*1.93+.075+.093*np.sin(3.*angle+.73*phi)+.048*np.sin(wave)
           -.09*fade(centre[:,1,None],1405.,1501.))
    if key=='Cascade' and code==4:
        shade-=fade(t,.53,.78)*(.096+.038*np.cos(2.*angle))
    info=make(points,fit(seed),shade,(phi+.021*code)%.991)
    return info


def combine(parts,matrices,path,key):
    data={k:[] for k in parts[0]}
    ptr=0
    for part in parts:
        for field,value in part.items():
            data[field].append(value+ptr if field=='t' else value)
        ptr+=len(part['rest'])
    data={k:np.concatenate(g,axis=0) for k,g in data.items()}
    data['x']=pose(data['rest'],data['joints'],data['w'],matrices)
    archive(path,'Lock_'+key,**data)


def bundles(source,path,high,loose,cloth=None):
    doc=json.loads((source/'assembly.json').read_text())
    matrices=np.load(source/'mount.npy')
    import lay
    sides=lay.envelopes(cloth or path)
    lay.follow(doc,source,path,matrices,sides)
    out=dict(bones=doc['bones'],locks=[],following=lay.FOLLOW)
    for key in LOCAL:
        db=dict(np.load(source/(key+'.npz')))
        parts=[]
        cursor=0
        for j,q in enumerate(doc['locks'][key]):
            g=q.get('guide')
            ref=None
            if g:
                n,m=g['sections'],g['sides']
                ref=db['original'][cursor:cursor+n*m].reshape(n,m,3)
                cursor+=n*m
            parts.append(lay.repay(lock(key,j,q,db,ref,high),matrices,sides))
        combine(parts,matrices,path,key)
        out['locks'].append(key)
    if loose:
        from tendril import spray
        spray(doc,source,path,matrices,high,out,cloth)
    (path/'locks.json').write_text(json.dumps(out,indent=2,ensure_ascii=False)+'\n')


if __name__=='__main__':
    p=argparse.ArgumentParser()
    p.add_argument('source',type=Path)
    p.add_argument('path',type=Path)
    p.add_argument('--game',action='store_true')
    p.add_argument('--loose',action='store_true')
    a=p.parse_args()
    bundles(a.source,a.path,not a.game,a.loose)

