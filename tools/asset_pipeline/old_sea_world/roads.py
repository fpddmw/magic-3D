"""Causeway slabs, main road forks, old landing and creek crossings."""
import numpy as np
import shapely as sh

from survey import Part, UP, cross2, unit


def span(part, start, end, depth, tone, widening=0., bed=None):
    """Solid between two matching transverse cuts, including its bearing faces."""
    crown = np.array([*start,*end[::-1]])
    base = crown - UP*depth
    if bed is not None:
        base[:,2] = bed
    for a,b in ((0,1),(3,2)):
        off = unit(crown[b]-crown[a])*widening
        base[a] -= off
        base[b] += off
    part.loft(base,crown,tone)


def shoulders(line, s):
    p = line.at(s)
    axis = np.r_[line.side(s),0.]
    return p + np.array([[-1],[1]]) * axis * np.interp(s, line.s, line.widths)*.5


def edging(part, start, end, side, width, height, tone=1.):
    def lip(pair):
        outer = pair[side]
        inner = outer + unit(pair[1-side]-outer)*width
        return np.array([inner,outer])+UP*height
    span(part,lip(start),lip(end),height,tone)


def causeway(site):
    lake = site["DIKE"]
    loop = site["UNDER"]
    portals = [lake.station(k) for k in ("under-in","under-out")]
    stops = lake.length-3.6
    # Cut the eastern face on the dike itself. The branch receives the very same vertices.
    forks = [(s-2,s+2) for s in portals]
    ends = []
    for start,end in forks:
        ends.append(np.array([shoulders(lake,end)[1],shoulders(lake,start)[1]]))
    # Loop first tangent points east, final tangent west.
    ends[1] = ends[1][::-1]
    for line,name in ((lake,"Dike"),(loop,"LowPass")):
        if line is lake:
            targets = np.r_[0.,np.arange(3.,stops-2.,2.5),stops]
            for a,b in forks:
                targets = np.sort(np.r_[targets[(targets < a-.8)|(targets > b+.8)],a,b])
            sections = [shoulders(line,s) for s in targets]
            sections[0] = np.array([[-3.2,0.,1.2],[3.2,0.,1.2]])
        else:
            targets = np.r_[3.4,np.arange(5.75,line.length-5.,2.35),line.length-3.4]
            sections = [ends[0]]+[shoulders(line,s) for s in targets[1:-1]]+[ends[1]]
        for i,(s,t) in enumerate(zip(targets,targets[1:])):
            if i%5 == 0:
                part = Part(f"{name}_{i//5:02}",sections[i].mean(axis=0),
                            forward=line.at(s+.1)-line.at(s))
            start,end = sections[i:i+2]
            is_open = line is lake and any(abs(s-a)<.001 for a,_ in forks)
            bed = min(site.natural(*np.vstack([start,end])[:,:2].T))-.8
            depth = .23 if line is lake else .19
            expand = 2. if line is lake else .75
            width = expand*min(1.,max(0.,(-bed+start[0,2])*.28))
            span(part,start-UP*depth,end-UP*depth,.4,.69,width,bed)
            # Individual flat cover stones, never a second support layer at the surface.
            divisions = 3 if line is lake else 2
            a = np.linspace(*start,divisions+1)
            b = np.linspace(*end,divisions+1)
            for k in range(divisions):
                tone = (.99,.89,.93,.87,1.02,.96,.91)[(i*2+3*k)%7]
                span(part,a[k:k+2],b[k:k+2],depth,tone)
            for side in (0,1):
                if side==1 and is_open:
                    continue
                edging(part,start,end,side,.3,.11,1.07)
                clear = (min(abs(s-f) for f in portals)>4 if line is lake else
                         min(abs(s-loop.station(k)) for k in ("bay-S05","bay-S07"))>6)
                if i%8==3 and clear:
                    p = start[side]*.55+end[side]*.45
                    v = unit(end[side][:2]-start[side][:2])
                    p[:2] += unit(start[1-side][:2]-start[side][:2])*.16
                    part.post(p[:2],v,.76,.39,p[2]-.05,p[2]+.39,.96,.05)
            if i%5==4 or i==len(targets)-2:
                yield part
    for n, (s,p) in enumerate(zip(site["POST"].s,site["POST"].points)):
        x,z,top = p
        y = site.natural(x,z)-.55
        plinth = Part(f"Sounding_{n+1:02}",[x,z,y])
        along = lake.side(s)
        plinth.post(p[:2],along,1.64,1.64,y,min(.14,top*.4),.70,.09)
        plinth.post(p[:2],along,1.16,1.16,min(.14,top*.4),top-.23,.88,.09)
        plinth.post(p[:2],along,1.24,1.24,top-.23,top,.98,.08)
        yield plinth


def bridge(site, n, a, b, z, rise):
    xa,xb = min(a,b),max(a,b)
    length = xb-xa
    ys,ye = [float(site.natural(px,z)) for px in (xa,xb)]

    def section(x):
        t = (x-xa)/length
        h = ys*(1-t)+ye*t+rise*np.sin(np.pi*t)
        return np.array([[x,z-2,h],[x,z+2,h]])
    p = Part(f"CreekBridge_{n}",section(a).mean(axis=0),forward=[b-a,0.])
    cuts = [section(x) for x in np.linspace(xa,xb,int(length/1.5)+1)]
    for j,(start,end) in enumerate(zip(cuts,cuts[1:])):
        span(p,start,end,.26,.92+.08*(j%2))
        for k in (0,1):
            edging(p,start,end,k,.23,.22,1.05)
            if j%4==1:
                center = start[k][:2]+[0,.13*(1-2*k)]
                h = start[k][2]
                p.post(center,np.array([1,0]),.45,.35,h+.1,h+.75,.93,.04)
    yield p
    cx = site["CREEK"].at(site["CREEK"].station(f"bridge{n}"))[0]
    for j,x in enumerate([cx-3.4,cx+3.4,*np.arange(cx+10,xb-2,6.6),*np.arange(cx-10,xa+2,-6.6)]):
        h = section(x)[0,2]
        y = site.natural(x,z)-.62
        support = Part(f"BridgeFoot_{n}_{j}",[x,z,y])
        support.box(x-.68,x+.68,z-2.08,z+2.08,y,h-.19,.77)
        yield support


def quay(site):
    # The two oblique approach cuts follow the local normal of each ramp.
    leaves = []
    for name, key in (("WEST","W"),("EAST","E")):
        line = site[name]
        a,b = [line.at(line.station(k+"-"+key)) for k in ("quay","ramp")]
        n = np.r_[cross2(unit(b[:2]-a[:2])),0.]*2.1
        top = np.array([a-n,a+n])
        foot = np.array([b-n,b+n])
        leaves.append(top)
        p = Part("QuayRamp_"+key,a,forward=b-a)
        frames = np.linspace(top,foot,7)
        for j,(start,end) in enumerate(zip(frames,frames[1:])):
            start3,end3 = np.linspace(*start,3),np.linspace(*end,3)
            for col in (0,1):
                span(p,start3[col:col+2],end3[col:col+2],.48,.92 if j%2 else 1.02)
            for side in (0,1):
                if j>0:
                    edging(p,start,end,side,.20,.1,1.09)
        yield p
    west,east = leaves
    # Keep the full northern tip. A trapezoid on each side connects to the bevelled ramp.
    outline = [(-226,520),(-226,511),west[0,:2],west.mean(axis=0)[:2],west[1,:2],
               (west[1,0],502),(-214,502),(-214,509.8),east[0,:2],east.mean(axis=0)[:2],east[1,:2],
               (-214,518),(-214,520)]
    poly = sh.Polygon(outline)
    p = Part("QuayHead",[-220,520,16.8])
    for tri in sh.get_parts(sh.constrained_delaunay_triangles(poly)):
        p.prism(sh.get_coordinates(tri)[:-1],16.35,16.8,.96)
    for i in range(4):
        start = np.array([[-226,520+2*i,16.8+.13*i],[-214,520+2*i,16.8+.13*i]])
        span(p,start,start+[0,2,.13],.39,.90+.07*(i%2))
    for x in (-223.2,-215.2):
        for z in (503.1,509.3,516.5):
            p.post(np.array([x,z]),np.array([1.,0]),1.54,1.64,site.natural(x,z)-.64,16.35,.76,.1)
    for x in (-223.25,-215.05):
        p.post(np.array([x,503.15]),np.array([1.,0]),.90,1.02,16.80,17.97,.82,.11)
        p.post(np.array([x,503.15]),np.array([1.,0]),1.04,1.14,17.97,18.14,1.,.11)
    for x,z in [(-225.5,511.4),(-225.5,517.6),(-214.5,509.3),(-214.5,518.5)]:
        p.post(np.array([x,z]),np.array([1.,0]),.65,.7,16.8,17.40,.8,.1)
    yield p


def roads(site):
    yield from causeway(site)
    yield from bridge(site,1,24,51,37,.58)
    yield from bridge(site,2,78,40,420,1.57)
    yield from quay(site)
