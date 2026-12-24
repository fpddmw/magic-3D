"""H1 original chased disc and ear drops on the retained 781 landmarks."""
from cut import *
from metalwork import wire, surface, group
from scipy.interpolate import CubicSpline, PchipInterpolator
from fibula.fibre import norm, CENTRE, AXIS
sys.path.insert(0,str(HERE.parent/'fibula'))
from clasp import MOULD

TAU=2.*np.pi


def sun(press):
    for file,title,col in [('H1','碟座与背销','seat'),('Medallion','日轮','bronze')]:
        src=np.load(DRESS/'fibula/versions/C07'/(file+'.npz'))
        x=src['x'].astype(float)
        t=src['t'].astype(int)
        form=x.copy()
        layers={}
        if file=='Medallion':
            # Recover the turned blank behind the original C07 chase.
            height=(x-CENTRE)@AXIS
            r=norm(x-CENTRE-height[:,None]*AXIS)
            blank=PchipInterpolator(*np.array(MOULD).T)(r)
            lift=(height-blank)[:,None]*AXIS
            form-=lift
            layers['S5_长短日芒与錾口']=lift
        press.part('H1',title,form,t,press.direct('LeftShoulder',len(x)),col,
                   steps=layers,fields=dict(section=src['uv'],work=src['bias']))


def spun(axis, knots, sides, ridges=0.):
    # Profile in a vertical section of the pendant. Layers are formed
    # around the plumb axis; the centre vertices are unique at both ends.
    y,r=np.array(knots).T
    t=np.arange(sides)*TAU/sides
    v=np.linspace(y[0],y[-1],56)[1:-1,None]
    # The coat of the pearl is nearly rotational. The tiny facets end
    # before the two rolled lips of the cap.
    size=PchipInterpolator(y,r)(v)*(1.+ridges*np.cos(t*8.)*np.sin(np.pi*(v-y[0])/(y[-1]-y[0]))**2)
    cross=np.column_stack((np.cos(t),np.zeros_like(t),np.sin(t)))
    pos=axis-[0.,1.,0.]*v[...,None]+cross[None]*size[...,None]
    p,f=surface(pos,True)
    # d angle x d down gives the outside.
    row=np.arange(sides)
    a=np.column_stack((np.full(sides,len(p)),np.roll(row,-1),row))
    b=np.column_stack((np.full(sides,len(p)+1),row+len(p)-sides,np.roll(row,-1)+len(p)-sides))
    return np.vstack((p,axis-[0.,y[0],0.],axis-[0.,y[-1],0.])),np.vstack((f,a,b))


def hanger(head,side):
    s,k=(1.,'L') if side=='Left' else (-1.,'R')
    # Ear lobe sampled on the actual bare head, with a small return hook.
    pivot=head[:3,3]*1000.+head[:3,:3]@np.array([s*74.25,46.3,7.])
    out=unit(np.array([.87*s,0.,.49]))
    return k,pivot,out,pivot+2.98*out


def supports(head):
    """Tapered stand-ins for the hook, cap and drop in the 781 fitting.
    The shape is attached to the same rigid carrier as the visible piece."""
    for side in ['Left','Right']:
        k,pivot,out,end=hanger(head,side)
        start=end-out*.31
        for a,b,first,last in [(1.2,7.11,1.12,1.78),(7.11,11.1,1.73,1.86),(11.1,14.94,1.86,3.12)]:
            yield dict(frames=['Head','Head'],friction=.086,radius=[first*.001,last*.001],
                       points=(np.vstack((start-[0.,a,0.],end-[0.,b,0.]))*.001).tolist())
            start=end


def drop(press,side):
    k,pivot,out,end=hanger(press.last.bones['Head'],side)
    across=np.cross([0.,1.,0.],out)
    down=np.array([0.,-1.,0.])
    root=np.array([[-3.2,-.68],[-.81,-.12],[0.,0.],[1.04,.12],[1.71,.85],
                   [2.15,2.32],[2.01,4.04],[1.94,5.29],[2.28,6.13],
                   [3.01,6.41],[3.75,6.07],[3.87,5.36],[3.49,5.10]])
    t=np.r_[0.,np.cumsum(norm(np.diff(root,axis=0)))]
    v=np.linspace(0.,t[-1],78)
    dx,dy=CubicSpline(t,root,axis=0)(v).T
    p=pivot+out*dx[:,None]+down*dy[:,None]
    hook=wire(p,across,.33+.122*np.exp(-((dy-1.18)/1.4)**2),sides=16,capped=True)
    a=np.arange(48)*TAU/48.
    link=wire(end+down*6.82+1.26*(across*np.cos(a[:,None])+down*np.sin(a[:,None])),out,
              .289,sides=12,loop=True)
    cap=spun(end,[(8.,0.),(8.1,.65),(8.42,.81),(8.68,.72),(9.,1.1),
                  (9.31,1.33),(9.85,1.51),(10.2,1.53),(10.31,1.44),(10.52,0.)],48,.088)
    metal,f=group([hook,link,cap])
    key='J'+k
    press.accessory(key,('左' if k=='L' else '右')+'耳环')
    press.part(key,'钩环与珠帽',metal,f,press.direct('Head',len(metal)),'gold',
               fields=dict(pin=pivot,socket=end+down*6.4))
    outline=[(9.,0.),(9.35,.69),(10.25,1.19),(11.15,1.66),(12.7,2.37),(14.18,2.92),
             (14.95,3.),(16.07,2.79),(17.03,2.21),(17.53,1.52),(17.84,.89),(18.,0.)]
    x,t=spun(end,outline,72)
    press.part(key,'单珠',x,t,press.direct('Head',len(x)),'pearl',
               fields=dict(axis=end,profile=np.asarray(outline)))


def jewels(press):
    sun(press)
    for side in ['Left','Right']:drop(press,side)
