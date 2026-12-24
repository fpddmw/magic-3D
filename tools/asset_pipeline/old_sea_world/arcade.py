"""Forty removable stair bays, their piers and the independent return belvedere."""
import numpy as np
import shapely as sh

from survey import Part, UP, cross2, unit


def opening(length, apex, rise, bearing):
    u = .5-.5*np.cos(np.linspace(0.,np.pi,21))
    return np.c_[bearing+(length-2*bearing)*u,
                 apex-rise+rise*(4*u*(1-u))**.63]


def arch(part, project, length, width, bottom, crest, tangent, *, band=True):
    """Extrude the actual stepped silhouette. No ramp below the flight."""
    rim = np.vstack([bottom,crest[::-1]])
    sides = sh.get_parts(sh.constrained_delaunay_triangles(sh.Polygon(rim)))
    for sign in (-1,1):
        outward = np.r_[cross2(tangent)*sign,0.]
        for face in sides:
            part.face([project(x,sign*width,h) for x,h in sh.get_coordinates(face)[:3]],outward,.89)
    for edge,direction in ((bottom,-1),(crest,1)):
        for i,((s,h),(t,k)) in enumerate(zip(edge,edge[1:])):
            normal = UP*direction if t>s else -np.r_[tangent,0.]
            tone = .73 if direction==-1 else (.77 if t==s else (.92,1.0,.94,.97,.88)[i%5])
            part.face([project(s,-width,h),project(s,width,h),
                       project(t,width,k),project(t,-width,k)],normal,tone)
    for j,sign in [(0,-1),(-1,1)]:
        s,h = bottom[j]
        k = crest[j,1]
        part.face([project(s,-width,h),project(s,width,h),project(s,width,k),project(s,-width,k)],
                  np.r_[tangent,0.]*sign,.81)
    if not band:
        return
    for i,((s,h),(t,k)) in enumerate(zip(bottom[1:-2],bottom[2:-1])):
        for side in (1,-1):
            brim = np.array([project(a,side*b,y) for a,y in ((s,h),(t,k))
                             for b in (width-.02,width+.21)])
            rolled = brim[[0,1,3,2]]
            part.loft(rolled,rolled+UP*.64,1.02 if i%3 else .94)


def pier(part, center, direction, bed, top, level):
    # Chamfered and flared bases distinguish a pier from void even at water level.
    def rim(a,b,c,h):
        xy = [(-a,-b+c),(-a+c,-b),(a-c,-b),(a,-b+c),
              (a,b-c),(a-c,b),(-a+c,b),(-a,b-c)]
        return np.array([[*(center+direction*u+cross2(direction)*v),h] for u,v in xy])
    toe = min(.67,top-1.)
    part.loft(rim(1.61,4.62+level,.5,bed),rim(1.44,4.22+level,.48,toe),.72)
    part.loft(rim(1.25,4.02+level,.35,toe),rim(1.245,3.95,.34,top),.83)
    part.post(center,direction,2.73,8.25,top-.71,top,.99,.34)


def gallery(site, direction):
    line = site["ARC-"+direction]
    axis = line.points[:,:2]
    tangents = unit(np.diff(axis,axis=0))
    end = np.array([0.,1. if direction=="S" else -1.])
    bearings = np.vstack([end,unit(tangents[1:]+tangents[:-1]),-end])
    for i in range(20):
        a,b = line.points[i:i+2]
        tangent = tangents[i]
        length = np.linalg.norm(b[:2]-a[:2])
        deck = Part(f"{direction}{i+1:02}",a,forward=tangent)
        solid = i < (2 if direction=="S" else 1)
        lower = a[2]
        w = 3.6

        def project(s,v,h):
            # The short, flat shared ends have parallel sides at the two T-junctions.
            l,r = (3.6 if i==0 else 0.),(3.6 if i==19 else 0.)
            left = a[:2]+bearings[i]*l
            right = b[:2]-bearings[i+1]*r
            at = np.clip((s-l)/(length-l-r),0.,1.)
            n = cross2(bearings[i]*(1-at)+bearings[i+1]*at)
            p = (1-at)*left + at*right + v*n
            p += bearings[i]*min(0,s-l)+bearings[i+1]*max(0,s-length+r)
            return np.r_[p,h]

        left = 3.6 if i==0 else (2. if i%5==0 else .6)
        right = 3.6 if i==19 else (2. if (i+1)%5==0 else .6)
        treads = np.linspace(left,length-right,line.steps[i]+1)
        crest = [(0,lower),(left,lower)]
        for j,(s,t) in enumerate(zip(treads,treads[1:])):
            value = lower+.15*(j+1)
            crest.extend([(s,value),(t,value)])
        crest.append((length,b[2]))
        bed = min(site.natural(*a[:2]),site.natural(*b[:2]))-1.6
        if solid:
            bottom = np.array([[0,bed],[length,bed]])
        else:
            opening_curve = opening(length,lower-1.24,min(5.4,lower+1.3),1.245)
            spring = opening_curve[0,1]
            bottom = np.vstack([[0,spring],opening_curve,[length,spring]])
        arch(deck,project,length,w,bottom,np.array(crest),tangent,band=not solid)

        # Continuous low edge on either side. Leave the four transverse exits open.
        for v in (-1,1):
            s0 = 3.6 if (i==0 and v*end[1]>0) else 0
            s1 = length-(3.6 if (i==19 and v*end[1]>0) else 0.)
            for s,t in zip([s0,left,length-right],[left,length-right,s1]):
                if t-s<.0001:
                    continue
                top = np.array([project(u,v*d,.55+np.interp(u,[left,length-right],[lower,b[2]]))
                                for u,d in [(s,3.07),(s,w+.08),(t,w+.08),(t,3.07)]])
                deck.loft(top-UP*.75,top,1.04)
            if i%5==0 and i:
                p = project(0,3.36*v,lower)
                deck.post(p[:2],bearings[i],.96,.62,lower+.49,lower+1.14,.88,.09)
                deck.post(p[:2],bearings[i],1.02,.68,lower+1.14,lower+1.27,1.02,.08)
        if lower>33:
            # A low row of through-arches braces the tallest spans.
            haunch = opening(length,lower*.39,4.85,1.245)
            spring = haunch[0,1]
            apron = np.vstack([[0,spring],haunch,[length,spring]])
            arch(deck,project,length,3.0,apron,np.array([[0,lower*.39+1.0],[length,b[2]*.39+1.0]]),
                 tangent,band=False)
        yield deck
        if i>0:
            post = Part(f"Foot_{direction}{i:02}", [*a[:2],bed])
            pier(post,a[:2],bearings[i],bed,lower-.45,np.clip((lower-16)*.041,0.,1.80))
            yield post


def upper(site):
    # T and H are independently supported. No solid curtain below the outer balcony.
    landing = Part("UpperGallery",[231.6,-580,60],forward=[1.,0.])
    landing.box(231.6,241,-583,-577,58.75,60,.96)
    landing.box(235,241,-577,-556,58.75,60,1.)
    landing.box(231.6,241,-583,-582.55,60,60.53,1.05)
    landing.box(231.6,235.4,-577.45,-577,60,60.53,1.05)
    landing.box(235,235.4,-577,-556,60,60.53,1.05)
    landing.box(240.55,241,-582.55,-556,60,60.53,1.05)
    for z in (-580.,-566.):
        landing.post(np.array([238.,z]),np.array([0,1]),3.1,5.4,55.4,58.75,.83,.4)
    yield landing
    stand = Part("HighLedge",[231,-552,60])
    stand.box(228,241,-556,-548,58.6,60,.94)
    stand.box(228,235,-556,-555.58,60,60.48,1.04)
    stand.box(240.55,241,-556,-548,60,60.48,1.04)
    stand.box(228,240.55,-548.4,-548,60,60.32,1.04)
    stand.box(228,228.4,-555.58,-548.4,60,60.32,1.04)
    for x,z in ((228.43,-548.43),(240.51,-548.48),(228.43,-555.57)):
        stand.post(np.array([x,z]),np.array([1,0]),.78,.78,60.,60.87,.85,.08)
    yield stand
    for j,(x,z,rise) in enumerate(((228,-580,59.6),(238,-580,55.4),(238,-566,55.4),
                                  (238,-552,58.6),(231,-552,58.6))):
        h = site.natural(x,z)-1.55
        pillar = Part(f"HighPier_{j}",[x,z,h])
        along = np.array([0,1])
        if not j:
            pier(pillar,np.array([x,z]),along,h,rise,0.)
        else:
            # A pair of battered legs leaves daylight below the eastern spur.
            for sign in (-1,1):
                offset = 5.4 if x==238 and sign==1 else 2.45
                foot = np.array([x+sign*offset,z])
                head = np.array([x+sign*1.69,z])
                shape = np.array([[-1,-1.3],[1,-1.3],[1,1.3],[-1,1.3]])
                pillar.loft(np.c_[shape*1.17+foot,[h]*4],np.c_[shape*.78+head,[rise-1.2]*4],.83)
            pillar.post(np.array([x,z]),along,2.52,5.64,rise-1.2,rise,.94,.21)
        yield pillar


def ribs(site):
    # Two oblique fracture planes facing one another, with an open slit.
    for j,(x,z,peak) in enumerate(((158,-560,63),(176,-560,65))):
        floor = site.natural(x,z)-1.5
        piece = Part(f"Rib_{j+1}",[x,z,floor])
        profile = np.array([[-5.45,-1.5],[-3.1,-3.98],[3.6,-3.7],[5.4,-2.5],
                            [5.4,2.1],[3.6,3.84],[-3,3.4],[-5.45,1.9]])
        flip = 1 if j==0 else -1
        base = np.c_[profile+[x,z],np.repeat(floor,8)]
        shoulder = np.c_[profile*[.83,.88]+[x+.65*flip,z],np.full(8,38.)]
        crown = np.c_[profile*[.53,.71]+[x+2.54*flip,z+.83],
                      peak-7+profile[:,0]*1.28*flip]
        piece.loft(base,shoulder,.82)
        piece.loft(shoulder,crown,1.)
        for sign in (-1,1):
            foot = profile*[.46,.19]+[x-2.1*flip,z+sign*3.15]
            brim = profile*[.29,.23]+[x-.28*flip,z+sign*2.9]
            piece.loft(np.c_[foot,np.full(8,floor)],np.c_[brim,32+profile[:,0]*flip],.9)
        yield piece


def arcade(site):
    yield from gallery(site,"S")
    yield from gallery(site,"N")
    yield from ribs(site)
    yield from upper(site)
