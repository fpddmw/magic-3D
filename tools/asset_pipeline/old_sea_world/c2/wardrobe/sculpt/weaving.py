"""A · Two narrow continuous cords. Split on distance in the cut pattern.

The end of a stripe meets the real opening. No decaled patches, no world
or camera projection. The cloth is a single connected mesh, with an int per
triangle for the removable finish and a separate reversible relief key.
"""
from cut import *
from finishing.loft import mapping, press_relief
from fibula.fibre import norm, normals, CENTRE, bell

# The measured spacing of the two lines is the same on the main leaves.
TRIM = {'C1':(0,), 'C2':(0,), 'C3':(0,3), 'C4':(0,1), 'C6':(0,),
        'E1':(3,), 'F1':(1,2), 'G1':(2,), 'G2':(2,)}
# Centre from the fabric edge, half-width and thread rise in mm.
TUCKS = {'F1':.132}  # turn under the shoulder seam before entering the clasp
PICKS = [(11.67,.74,.16),(20.22,1.21,.235)]
TURNS = (-1.,-.72,0.,.72,1.)


def clip_faces(f, dist, levels):
    """Split the original triangles only along intersected edges. Retain
    the same edge stencil on either face (including the far side of a fold).
    """
    levels = np.asarray(levels)
    d = dist.copy()
    # Do not place a second vertex within 1/50 mm of an old one.
    for h in levels:
        d[np.abs(d-h)<.02]=h
    lo,hi = d[f].min(1),d[f].max(1)
    cross = np.searchsorted(levels,lo,'right')<np.searchsorted(levels,hi,'left')
    n=len(d)
    prev={}
    left=[]
    right=[]
    values=d.tolist()
    cuts=[]
    def on_edge(a,b,i):
        if values[a]==levels[i]:return a
        if values[b]==levels[i]:return b
        if a>=n:
            a=left[a-n]
        if b>=n:
            b=left[b-n]
        if d[b]<d[a]:a,b=b,a
        key=(a,b,i)
        if key in prev:return prev[key]
        dst=prev[key]=len(values)
        values.append(levels[i])
        left.append(a)
        right.append(b)
        return dst

    def planar(poly):
        if len(poly)<3:return
        a=poly[0]
        for i in range(1,len(poly)-1):
            b,c=poly[i],poly[i+1]
            if a!=b and a!=c and b!=c:
                cuts.append((a,b,c))

    start=np.searchsorted(levels,lo[cross],'right')
    stop=np.searchsorted(levels,hi[cross],'left')
    for base,i,j in zip(f[cross].tolist(),start,stop):
        active=base
        for l in range(i,j):
            h=levels[l]
            under,above=[],[]
            for a,b in zip(active,active[1:]+active[:1]):
                if values[a]<=h:under.append(a)
                if values[a]>=h:above.append(a)
                if (values[a]<h<values[b]) or (values[b]<h<values[a]):
                    k=on_edge(a,b,l)
                    under.append(k)
                    above.append(k)
            planar(under)
            active=above
        planar(active)
    a=np.r_[np.arange(n),left]
    b=np.r_[np.arange(n),right]
    v=np.asarray(values)
    amount=(v[n:]-d[left])/(d[right]-d[left])
    if len(amount)==0 or amount.min()<=0. or amount.max()>=1.:
        raise ArithmeticError('无效插值')
    mix=np.r_[np.zeros(n),amount]
    weights=mapping(np.column_stack((a,b)),np.column_stack((1.-mix,mix)),n)
    t=np.vstack((f[~cross],cuts))
    return weights,t,v


def band(press,k,name,x,t,skin,layers,fields):
    number=np.arange(len(x))
    edge=fields['selvage'][:,TRIM[k]]
    d,a=edge[number,np.argmin(edge[:,:,0],axis=1)].astype(float).T
    # The very small drift follows the weave, equally for both lines.
    d+=.15*np.sin(.042*a+.3)+.086*np.sin(.091*a+1.17)
    if len(TRIM[k])==2:
        # Round the mitre on its own pattern. No connection across cuts.
        diff=abs(edge[:,0,0]-edge[:,1,0])
        d-=2.45*np.square(1.-np.minimum(diff/9.8,1.))
    levels=[h+r*c for h,r,_ in PICKS for c in TURNS]
    l,f,v=clip_faces(t,d,levels)
    end=None
    if k in TUCKS:
        # Physically end the returning weave inside the shoulder seam.
        # Use the pattern section, not a visibility test on the mannequin.
        along=1000.*(l@fields['grain'][:,1])
        cut=1000.*TUCKS[k]
        cap,f,end=clip_faces(f,along,[cut])
        end-=cut
        l=cap@l
        v=cap@v
    base=l@x
    weights=l@skin
    steps={layer:l@shift for layer,shift in layers.items()}
    extra={key:(l@arr.reshape(len(x),-1)).reshape((l.shape[0],*arr.shape[1:])).astype('f')
           for key,arr in fields.items()}
    old=x+sum(layers.values())
    live=l@old
    live=base.astype('f').astype(float)+sum(v.astype('f').astype(float) for v in steps.values())
    n=unit(l@normals(old,t))
    delta=np.zeros(len(v))
    ink=np.zeros(len(f),np.int8)
    pressure=fade(norm(live-CENTRE),17.,44.)
    # Sinking and reemerging from the cut ends. The back wraps via the
    # second edge. Never span a dart or join one sleeve to another.
    across=[i for i in range(4) if i not in TRIM[k]]
    cutoff=np.min(extra['selvage'][:,across,0],axis=1)
    pressure*=.28+.72*fade(cutoff,.75,17.)
    lane=v[f].mean(1)
    for slot,(h,r,z) in enumerate(PICKS):
        ink[np.abs(lane-h)<r]=slot+1
        profile=np.clip(1.-((v-h)/r)**2,0.,1.)**.67
        delta+=profile*z
    if end is not None:
        ink[end[f].mean(1)<0.]=0
        pressure*=fade(end,0.,14.)
    delta*=pressure*(1.+.084*np.sin((l@a)*.92))
    delta[delta<.0005]=0.
    change,=press_relief(live,f,[delta[:,None]*n],.38)
    steps['S5_双线']=change
    # Interpolate the old normals on the broad cloth. Only the strip
    # contributes a change in inclination.
    after=normals(live+change,f)
    before=normals(live,f)
    soft=unit(n+.84*(after-before)*fade(delta,.0,.052)[:,None])
    extra.update(inlay=ink,dist=v.astype('f'))
    press.part(k,name,base,f,weights,steps=steps,fields=extra,normal=soft)
    press.woven(k,dict(shift=change,colour=ink,flat_normal=n))
