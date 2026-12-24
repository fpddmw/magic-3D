"""Fit each coherent swept lock along its existing guide.

Keep authored roots, the independent physical tips and their original anchor
choices. On the bridge, use one common interpolation for the whole ring.
No motion sample is needed. Material distances are measured in mm.
"""
from cut import *
from finishing.loft import mapping,palette
from fibula.fibre import norm
from scipy.sparse import csr_matrix
from scipy.ndimage import gaussian_filter1d


def nearest(path,x):
    chord=np.diff(path,axis=0)
    s=norm(chord)
    u=np.clip(((x[:,None]-path[:-1])*chord).sum(2)/s**2,0.,1.)
    distance=norm(x[:,None]-path[:-1]-u[:,:,None]*chord)
    best=distance.argmin(1)
    t=u[np.arange(len(u)),best]
    along=np.r_[0.,s.cumsum()]
    return distance.min(1),along[best]+t*s[best],along


def ease(s,x,radius):
    if not radius:return x
    t=np.linspace(0.,s[-1],len(s))
    h=gaussian_filter1d(np.interp(t,s,x),radius/(t[1]-t[0]),mode='nearest')
    return np.interp(s,t,h)


class Dressing:
    def __init__(self,folder,asset):
        data=read(folder/'motion.json')['extra']['dynamics']
        art=next(a for a in data['accessories']if a['file']=='locks.glb')
        fit=read(folder/'fitting.json')
        layout=next(a for a in fit['accessories']if Path(a['path']).name==art['file'])
        base=Last(folder)
        names=[asset.g['nodes'][n]['name']for n in asset.skin['joints']]
        self.names=names
        self.basis=np.tile(np.eye(4),(len(names),1,1))
        original=asset.ibm.reshape(-1,4,4).transpose(0,2,1).astype(float)
        for h in art['roots']:
            self.basis[names.index(h['bone'])]=base.rest[base.joints.index(h['source'])]
        chart={h['bone']:matrix(h['bind'])for h in art['links']}
        for name,bind in chart.items():
            index=names.index(name)
            self.basis[index]=bind@original[index]
        self.basis[:,:3,3]*=1000.
        self.branch=np.asarray([i for i,k in enumerate(names)if k.startswith('Guide_')],int)
        self.rigid=np.asarray([names.index(k['bone'])for k in art['roots']],int)
        self.guides=[]
        self.active=[]
        for i,transfer in enumerate(layout['transfer']):
            start=0
            for piece in layout['curves']:
                joints=piece["joints"]
                if joints[0] not in transfer['guides']:continue
                lead=np.asarray(piece.get('lead',[]),float).reshape(-1,3)
                line=np.vstack([lead,*[chart[k][:3,3]for k in joints]])*1000.
                ids=np.asarray([names.index('Anchor_%d_%d'%(i,start+j))for j in range(len(line))])
                direct=[names.index(k)for k in joints]
                self.guides.append((ids,line,direct))
                self.active.extend([*ids,*direct])
                start+=len(line)

    def posed(self,x,grip):
        mats=(grip@self.basis.reshape(-1,16)).reshape(-1,4,4)
        return np.einsum('ijk,ik->ij',mats[:,:3,:3],x)+mats[:,:3,3]

    def sweep(self,x,skin,n,m):
        if not np.any(np.isin(skin.indices,self.active)):
            return skin
        # Collapse angular ambiguity. Independent branches already have a
        # longitudinal field. A bridge chooses its mother once for the lock.
        k=skin.shape[1]
        ring=np.arange(n*m).reshape(n,m)
        sample=mapping(ring,np.full((n,m),1./m),n*m)
        centre=sample@x
        row=(sample@skin).toarray()
        stations=np.r_[0.,norm(np.diff(centre,axis=0)).cumsum()]
        fixed=row[:,self.rigid].sum(1)
        movable=row[:,self.branch].sum(1)
        selected=movable<.98
        last=np.argmax(movable>.02) if movable.max()>.02 else n-1
        scored=[]
        for ix,(cols,path,direct)in enumerate(self.guides):
            distance,pos,marks=nearest(path,centre)
            inherited=(row[:,cols].sum(1)*.68+row[:,direct].sum(1)*1.75)
            # Old skin votes only break a tie. A broad lock can already be
            # over the adjacent support when only its end reaches this one.
            score=(.076*inherited+np.exp(-np.square(distance/45.)))*selected
            choice=score.mean()
            if movable.max()>.02:
                choice+=1.35*np.exp(-np.square(distance[last]/33.))
            scored.append((choice,ix,pos,marks))
        _,ix,pos,marks=max(scored,key=lambda a:a[0])
        ids=self.guides[ix][0]
        parameter=ease(stations,pos,16.)
        j=np.minimum(np.searchsorted(marks[1:],parameter),len(marks)-2)
        w=(parameter-marks[j])/(marks[j+1]-marks[j])
        take=np.arange(n)
        out=np.zeros((n,k))
        # A broad blend at the attachment, never across the tail fork.
        normed=np.divide(fixed,1.-movable,out=np.zeros(n),where=movable<.999)
        root_weight=np.clip(ease(stations,normed,17.),0.,1.)
        # Release a lock as it enters the moving span. Both control points
        # of the first moving interval already follow the groom's pin.
        root_weight*=fade(parameter,marks[min(2,len(marks)-1)]*.811,0.)
        alpha=root_weight*(1.-movable)
        root=self.rigid[np.argmax(row[:,self.rigid].sum(0))]
        out[:,root]=alpha
        out[:,self.branch]=row[:,self.branch]
        left=np.maximum(0.,1.-movable-alpha)
        out[take,ids[j]]=(1.-w)*left
        out[take,ids[j+1]]=w*left
        out=csr_matrix(out)
        return out[np.repeat(np.arange(n),m)]

    def apply(self,x,skin,n,m):
        if not np.any(np.isin(skin.indices,self.active)):return skin,self.posed(x,skin)
        fitted=self.posed(x,skin)
        return self.sweep(fitted,skin,n,m),fitted

    def inverse(self,p,j,w):
        frame=np.zeros((len(j),3,4))
        for slot in range(w.shape[1]):
            if w[:,slot].max():
                frame+=self.basis[j[:,slot],:3,:]*w[:,slot,None,None]
        return np.linalg.solve(frame[:,:,:3],(p-frame[:,:,3])[:,:,None])[:,:,0]
