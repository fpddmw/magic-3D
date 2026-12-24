"""4.1.7 · Sculpt on the retained 33b section and the actual D7 guides.

All steps stay in millimetres. Rigid crown, mobile tresses and fine loose
locks are distinct. 'x' in the archive is the 781 fitting, 'rest' the GLB.
"""
import argparse
from flow import grove, overlocks
import plait
from braid import Dressing
import shutil
from cut import *
from swatch import carry
from guides import armature
from tuft import runs,binary
from finishing.loft import mapping,palette,collapse
from metalwork import surface,group
from fibula.fibre import normals,norm,bell
from scipy.interpolate import CubicSpline, PchipInterpolator
from scipy.sparse import vstack
from scipy.sparse.csgraph import connected_components
from scipy.sparse import coo_matrix
sys.path.insert(0,str(HERE.parent/'fibula'))
from tresses import pose

RINGS=DRESS/'fibula/rings'
WAVES=DRESS/'fibula/versions/C07'
LOOSE={'Drift','Relief','Zephyr'}
TAU=2.*np.pi


def chart(uv, n, m, closed=False):
    """Transfer along one lock only, accounting for its radial seam."""
    a,b=uv.T*np.array([(m if closed else m-1),n-1])[:,None]
    i=np.minimum(np.floor(a).astype(int),m-1 if closed else m-2)
    j=np.minimum(np.floor(b).astype(int),n-2)
    u,v=a-i,b-j
    k=(i+1)%m
    indices=np.column_stack((j*m+i,j*m+k,(j+1)*m+i,(j+1)*m+k))
    mass=np.column_stack(((1.-v)*(1.-u),(1.-v)*u,v*(1.-u),v*u))
    return mapping(indices,mass,n*m)


def tensor(n,m):
    return np.stack(np.meshgrid(np.arange(m)/m,np.linspace(0.,1.,n)),axis=-1).reshape(-1,2)


def quads(points):
    n,m=points.shape[:2]
    x,f=surface(points)
    ends=np.arange(1,m-1)
    one=np.column_stack((np.zeros_like(ends),ends+1,ends))
    f0=np.vstack((f,one,one[:,::-1]+(n-1)*m))
    # Cross-section handedness differs between the two mirrored sweeps.
    radial=x[f[:,0]]-points.mean(1)[f[:,0]//m]
    v=x[f]
    if (radial*np.cross(v[:,1]-v[:,0],v[:,2]-v[:,0])).sum()<0:
        f0=f0[:,::-1]
    return f0


class Hair:
    def __init__(self,src,sections):
        # The GLB has D7's active control weights. The high sculpt supplies
        # sections, not another animation rig.
        self.asset=armature(src/'locks.glb')
        self.attach=Dressing(src,self.asset)
        self.raw=read(RINGS/'assembly.json')['locks']
        self.high=read(sections)['sections']
        self.frames=np.load(RINGS/'mount.npy')
        self.comb=0
        self.new=[]
        self.trace={}
        self.sheets={}

    def crown(self,k):
        source=np.load(RINGS/(k+'.npz'))
        original=source['original'].astype(float)
        low=self.row
        if len(low)!=len(source['x']) or np.max(abs(low-source['x']))>.01:
            raise ValueError('发冠活动面与原截面不匹配 '+k)
        for case,(a,n,m) in zip(self.raw[k],self.high[k],strict=True):
            # Recover the original unsampled locks, including flattened
            # ridges at the outer curve of the plait.
            lo,ln,lm=case['begin'],case['rings'],case['sides']
            at=low[lo:lo+ln*lm].reshape(ln,lm,3)
            shape=original[a:a+n*m].reshape(n,m,3)
            iy=np.linspace(0,n-1,ln).round().astype(int)
            ix=np.linspace(0,m,lm,endpoint=False).round().astype(int)
            residual=at-shape[iy][:,ix]
            if np.ptp(residual.reshape(-1,3),axis=0).max()>.01:
                raise ValueError('分缝改变，不能直接恢复 '+k)
            pos=shape+residual.mean((0,1))
            trans=chart(tensor(n,m),ln,lm,True)
            guide=trans@at.reshape(-1,3)
            ref=self.shade[lo:lo+ln*lm]
            tint=trans@ref
            skin=trans@self.skin[lo:lo+ln*lm]
            joint=skin.indices[0]
            if np.any(skin.indices!=joint):
                raise ValueError('发冠含活动支承，须走挂接路径')
            fit=pose(pos.reshape(-1,3),np.full((n*m,1),joint),np.ones((n*m,1)),self.frames)
            self.lock(pos,guide,fit,skin,tint,'S5_冠辫原截面')

    def curls(self,k):
        # Identify the original components in topological order. Angular
        # coordinates alone are ambiguous on adjacent filament islands.
        hi=np.load(WAVES/f'Lock_{k}.npz')
        t=hi['t'].astype(int)
        u=self.asset.array(self.src['attributes']['TEXCOORD_0']).astype(float)
        e=np.column_stack((t.ravel(),np.roll(t,-1,axis=1).ravel()))
        count,ids=connected_components(coo_matrix((np.ones(len(e)),e.T),shape=(len(hi['uv']),)*2),directed=False)
        if count!=len(self.loops):
            raise ValueError('活动发束数量与 C07 不符 '+k)
        for i,subset,*unused in self.loops:
            ix=np.flatnonzero(ids==i)
            uv=hi['uv'][ix].astype(float)
            n,m=[len(np.unique(v)) for v in uv.T[::-1]]
            vv=u[subset]
            a,b=[len(np.unique(v)) for v in vv.T[::-1]]
            if n*m!=len(ix) or a*b!=len(subset):
                raise ValueError('发束未按截面配对')
            p=hi['rest'][ix].astype(float)
            down=chart(vv,n,m)
            good=np.arange(n*m).reshape(n,m)[:,:-1].ravel()
            lift=chart(uv[good],a,b)
            control=self.row[subset]
            adjust=control-down@p
            if np.max(norm(adjust))>6.:
                raise ValueError('发束错位 '+k)
            x=p[good]+lift@adjust
            guide=lift@control
            skin=lift@self.skin[subset]
            pigment=lift@self.shade[subset]
            fit=hi['x'][ix[good]]+lift@adjust
            self.lock(x.reshape(n,m-1,3),guide,fit,skin,pigment,'S5_长绺回装')

    def loose(self,k):
        from tresses import cross_section
        ref=np.load(WAVES/f'Along_{k}.npz')
        if np.max(abs(ref['base']+ref['delta']-self.row))>.003:
            raise ValueError('D7 挂接位置已变化 '+k)
        for case in self.raw[k]:
            lo,ln,lm=case['begin'],case['rings'],case['sides']
            sl=slice(lo,lo+ln*lm)
            n,m=ln*2-1,5
            along=np.linspace(0.,1.,n)
            around=np.arange(m)/m
            def broaden(x):
                p=x[sl].reshape(ln,lm,3)
                v,r=cross_section(p,None,along,around)
                # Keep its volume between the old angular samples and
                # taper progressively to a point over the last fifth.
                r*=1.-.35*fade(along[:,None,None],.72,.994)
                return v[:,None]+r
            trans=chart(tensor(n,m),ln,lm,True)
            skin=trans@self.skin[sl]
            refit=broaden(self.row)
            base=trans@self.row[sl]
            tint=trans@self.shade[sl]
            fit=broaden(ref['x']).reshape(-1,3)
            self.lock(refit,base,fit,skin,tint,'S5_细绺回转')

    def lock(self,p,base,fit,skin,tint,name):
        n,m=p.shape[:2]
        x=p.reshape(n*m,3)
        f=quads(p)
        shape=x-base
        layers={name:shape}
        rigid=name=='S5_冠辫原截面'
        if rigid or self.key=='Tendril':
            brush=plait.comb(p,self.key,self.comb)
            layers['S5_掖鬓']=brush.reshape(-1,3)
            p=p+brush
            fit=fit+brush.reshape(-1,3)
        if self.impression:
            fold,comb,tone=grove(p,self.key,self.comb)
            layers.update({'S5_收绺':fold.reshape(-1,3),'S5_顺发':comb.reshape(-1,3)})
            fit=fit+fold.reshape(-1,3)+comb.reshape(-1,3)
            tint=tint+tone.ravel()
        def set_crown(points,joint):
            count=len(points)
            return pose(points,np.full((count,1),joint),np.ones((count,1)),self.frames)
        if rigid:
            fit=set_crown(base+sum(layers.values()),skin.indices[0])
        group=self.comb
        self.comb+=1
        layers['S5_覆丝']=np.zeros_like(base)
        mother=dict(block=base,fit=fit,t=f,weights=skin,dye=tint,layers=layers,profile=(n,m))
        self.new.append(mother)
        if self.impression:
            current=base+sum(layers.values())
            for uv,bed,tuft,value in overlocks(current.reshape(n,m,3),group):
                q,r=tuft.shape[:2]
                lift=chart(uv,n,m,True)
                carrier=lift[np.repeat(np.arange(q),r)]
                mount=tuft.reshape(-1,3)+carrier@(fit-current)
                if rigid:
                    mount=set_crown(tuft.reshape(-1,3),skin.indices[0])
                pigment=carrier@tint+value.ravel()
                closed=bed.reshape(-1,3)
                relief={k:np.zeros_like(closed)for k in layers}
                relief['S5_覆丝']=tuft.reshape(-1,3)-closed
                self.new.append(dict(block=closed,fit=mount,t=quads(tuft),weights=carrier@skin,
                                     dye=pigment,layers=relief,profile=(q,r),mother=mother,lift=carrier))

    def draw(self,k,mesh):
        b=self.asset
        self.new=[]
        self.comb=0
        self.src=src=mesh['primitives'][0]
        attr=src['attributes']
        pos=self.row=b.array(attr['POSITION']).astype(float)*1000.
        self.skin=mapping(b.array(attr['JOINTS_0']).astype(int),b.array(attr['WEIGHTS_0']).astype(float),
                          len(b.skin['joints']))
        self.shade=b.array(attr['COLOR_0'])[:,0].astype(float)
        self.key=k
        self.loops=[]
        if (WAVES/f'Lock_{k}.npz').exists():
            self.loops=list(runs(src,pos,1,b))
            self.curls(k)
        elif k in self.high and k not in LOOSE:
            self.crown(k)
        elif k in LOOSE:self.loose(k)
        if self.new:self.publish(k,mesh)

    def publish(self,k,mesh):
        b=self.asset
        v,f=group([(item['block'],item['t'])for item in self.new])
        for item in self.new:
            grip=item['weights']
            x=item['block']+sum(item['layers'].values())
            if 'mother' in item:
                new=item['lift']@item['mother']['weights']
                fitted=self.attach.posed(x,grip)
            else:new,fitted=self.attach.apply(x,grip,*item['profile'])
            if fitted is None:continue
            j,w=palette(new)
            item['block']=item['block']+self.attach.inverse(fitted,j,w)-x
            item['weights']=new
            item['fit']=fitted
        v=np.vstack([item['block']for item in self.new])
        grip=vstack([a['weights']for a in self.new],format='csr')
        j,w=palette(grip)
        fit=np.vstack([item['fit']for item in self.new])
        steps={key:np.vstack([item['layers'][key]for item in self.new])for key in self.new[0]['layers']}
        p=v+sum(steps.values())
        n=normals(p,f)
        if np.any(norm(n)<.98):raise ValueError('空截面 '+k)
        red=np.clip(np.concatenate([a['dye']for a in self.new]),0.,1.)
        colour=np.column_stack((red,red,red))
        attr=dict(POSITION=b.put(p*.001,bounds=True),NORMAL=b.put(n),COLOR_0=b.put(colour))
        for i in range(2 if w[:,4:].max(initial=0.)>0. else 1):
            attr['JOINTS_'+str(i)]=b.put(j[:,4*i:4*i+4],5123)
            attr['WEIGHTS_'+str(i)]=b.put(w[:,4*i:4*i+4])
        mesh['primitives']=[dict(indices=b.put(f.ravel(),5125),material=self.src['material'],attributes=attr)]
        description=dict(block=v.astype('f'),tri=f.astype('i'),mounted=fit.astype('f'),dye=red.astype('f'),
                         rings=np.asarray([a['profile']for a in self.new],dtype='i'))
        description.update({key:v.astype('f')for key,v in steps.items()})
        # Shape keys in the workbench live in fitted axes. The derivative
        # of this affine map uses the same retained weights as the GLB.
        linear=self.attach.basis[:,:3,:3].reshape(-1,9)
        fitted=(mapping(j,w,len(linear))@linear).reshape(-1,3,3)
        for key,offset in steps.items():
            description['fit_'+key]=np.einsum('ijk,ik->ij',fitted,offset).astype('f')
        self.sheets[k]=(description,list(steps))
        print('Flow_'+k,len(v),len(f),len(self.new),flush=True)

    def save(self,folder,book):
        before=book['items']
        for k,(d,layers) in self.sheets.items():
            code='hair/Flow_'+k
            title='发-'+k
            file=folder/(title+'.npz')
            np.savez(file,**d)
            before[title]=dict(name=title,object=code,material=self.tones[code][0],slot=0,
                               points=len(d['block']),faces=len(d['tri']),layers=layers,
                               coordinates='glTF bind (mm), mounted = evaluated 781',
                               sha256=digest(file))
        book['hair']={'base':'33b · R14b · C07 · D7','file':'locks.glb','frame':781}
        b=self.asset
        b.g.setdefault('animations',[])
        collapse(b)
        if not b.g['animations']:del b.g['animations']
        return binary(b)


def build(edition,source,parent,sections=ROOM/'atelier/sections.json'):
    src=ROOM/'actors'/source
    packed=ROOM/'actors'/edition
    archive=ROOM/'forms'/edition
    if packed.exists() or archive.exists(): raise FileExistsError(edition)
    loom=Hair(src,sections)
    loom.impression=True
    slots=loom.tones=read(src/'zones.json')['slots']
    for ob in loom.asset.g['nodes']:
        if 'mesh' in ob:
            if not ob['name'].startswith('Flow_'):raise ValueError(ob['name'])
            loom.draw(ob['name'][5:],loom.asset.g['meshes'][ob['mesh']])
    master=ROOM/'forms'/source
    book=read(master/'catalogue.json')
    book.update(edition=edition,parent=parent,source=source)
    # Preserve immutable copies of the complete outfit in every edition.
    shutil.copytree(master,archive)
    locks=loom.save(archive,book)
    dump(archive/'catalogue.json',book)
    shutil.copytree(src,packed)
    (packed/'locks.glb').write_bytes(locks)
    recipe=read(packed/'motion.json')
    recipe['extra']['sculpt']['edition']=edition
    for prop in recipe['extra']['dynamics']['accessories']:
        if prop['file']=='locks.glb':prop['sha256']=digest(packed/'locks.glb')
    dump(packed/'motion.json',recipe)
    carry(packed,slots)
    print('frames',len(loom.asset.ibm),'sha256',digest(packed/'locks.glb'),flush=True)


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('edition')
    parser.add_argument('--source',default='S28')
    parser.add_argument('--parent',required=True)
    parser.add_argument('--sections',type=Path,default=ROOM/'atelier/sections.json')
    args=parser.parse_args()
    build(args.edition,args.source,args.parent,args.sections)
