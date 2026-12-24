"""Silhouette and scale markers for W1. No final environment assets."""
from collections import defaultdict

import numpy as np
from scipy.spatial import ConvexHull, cKDTree

from arcade import arch, opening
from survey import Part, UP, cross2, unit


def bough(p,a,b,r0,r1,tone=.9):
    d = unit(np.subtract(b,a))
    u = unit(np.cross([1.,.3,.1],d))
    v = np.cross(d,u)
    ring = np.array([np.cos(t)*u+np.sin(t)*v for t in np.arange(8)*np.pi/4])
    lo,hi = a+r0*ring,b+r1*ring
    p.face(lo[::-1],tone=tone)
    p.face(hi,tone=tone)
    for i in range(8):
        p.face([lo[i-1],lo[i],hi[i],hi[i-1]],tone=tone)


def mass(p,center,size,tone,rng):
    # A few broad planes stand in for the volume of a crown or rock.
    angles = np.arange(8)*np.pi/4
    shape = []
    for lift,r in ((-.88,.57),(-.23,1.),(.68,.76)):
        for u in angles+rng.uniform(-.22,.22):
            shape.append((r*np.cos(u),r*np.sin(u),lift))
    shape.append([.16,.09,1.])
    points = np.array(shape)*rng.uniform(.86,1.07,(len(shape),3))*size+center
    for f in ConvexHull(points).simplices:
        p.face(points[f],points[f].mean(axis=0)-center,tone)


def oak(site,rng):
    stem = Part("OldTree",[9,13,1.36],"bark")
    crown = Part("OldTree_Canopy",[9,13,1.36],"grove")
    trunk = [(9.,13.,1.11),(9.13,13.16,2.18),(8.87,13.13,4.28),
             (7.76,13.2,6.6),(6.62,13.6,7.98),(5.09,13.66,8.44)]
    radii = [1.15,.95,.76,.59,.41,.19]
    for i,(a,b) in enumerate(zip(trunk,trunk[1:])):
        bough(stem,a,b,radii[i],radii[i+1])
    for t in np.arange(7)*np.pi*2/7+.16:
        ray = np.array([np.cos(t),np.sin(t),0.])
        base = np.array(trunk[0])
        root = base+ray*rng.uniform(2.35,3.52)
        shoulder = base+ray*1.34+UP*.39
        bough(stem,[9,13,2.39],shoulder,.43,.33,.86)
        bough(stem,shoulder,root,.34,.17,.81)
    for j,(p,q,span) in enumerate([
        (2,[12.3,12,7.25],2.44),(3,[10.7,11.7,8.9],2.77),
        (3,[9.5,15.2,8.6],2.89),(4,[8.0,13.2,10.1],3.32),
        (3,[6.2,11.4,7.3],2.23),(4,[5.5,15.1,8.63],2.9),(4,[4.78,13.1,9.27],2.03)
    ]):
        apex = np.array(q)
        joint = np.array(trunk[p])*.45+apex*.55+UP*(.35 if j%2 else -.19)
        bough(stem,trunk[p],joint,.34,.24,.84)
        bough(stem,joint,apex,.25,.11,.88)
        mass(crown,apex,[span,span*.84,span*.48],.87+.13*(j%2),rng)
    yield stem
    yield crown


def groves(site,rng):
    clusters = [(-440,84,11),(-505,379,12),(-361,485,17),(-147,451,10),
                (-226,235,11),(-146,302,7),(-52,427,14),(-116,606,5),(-289,681,14),
                (26,658,21),(289,617,15),(539,382,16),(458,97,9),(174,475,19),
                (180,326,11),(258,189,14),(58,115,6),(6,206,8),(78,241,7),
                (-70,119,6),(-288,138,11),(574,220,20),(-591,202,19),(-549,580,16)]
    for i,(x,z,n) in enumerate(clusters):
        origin = np.array([x,z,site.natural(x,z)])
        wood = Part(f"Grove_{i:02}_Trunks",origin,"bark")
        canopy = Part(f"Grove_{i:02}_Crowns",origin,"grove")
        samples = []
        for a,b in rng.normal([x,z],[n*1.04,n*.79],size=(n*2,2)):
            if len(samples)==n:
                break
            if b>720 or min(abs(a+b*194/370),abs(a+b*220/520))<18:
                continue
            if site.road_distance(np.array([[a,b]]))[0] < 9.:
                continue
            if samples and np.linalg.norm(np.array(samples)-[a,b],axis=1).min()<4.6:
                continue
            h = site.natural(a,b)
            if h<.55:
                continue
            samples.append((a,b))
            size = rng.uniform(3.2,9.9)
            xy = np.array([a,b])
            wood.post(xy,np.array([1.,0]),size*.07,size*.07,h-1.,h+size*.69,.84,.08)
            mass(canopy,[a,b,h+size*.74],size*np.array([.42,.34,.31]),rng.uniform(.66,1.1),rng)
        if samples:
            yield wood
            yield canopy


def geology(site,rng):
    # Sparse outcrops, with a true elevation reference where the old shore intersects rock.
    cliffs = np.where((abs(site.dem-16.)<.06)&(site.dem>0.))
    cliffs = np.c_[cliffs[1]*.6-780,cliffs[0]*.6-750]
    stream = cKDTree(site["CREEK"].points[:,:2])
    units = defaultdict(list)
    used = []
    for x,z in cliffs[rng.permutation(len(cliffs))]:
        if z>705 or abs(x)>746 or abs(x+220)<30 or abs(x)<115:
            continue
        if abs(x+z*220/520)<21 or site.road_distance(np.array([[x,z]]))[0]<11:
            continue
        if stream.query([x,z])[0]<12:
            continue
        if used and np.linalg.norm(np.array(used)-[x,z],axis=1).min()<11.:
            continue
        used.append([x,z])
        high = site.natural(x,z+9)
        low = site.natural(x,z-9)
        if high-low>2.:
            ext = np.array([rng.uniform(6.,10.4),rng.uniform(4.,7.9),max(2.,(high-low)*.55)])
            units[int(x//115)].append(([x,z,16.],ext))
    for j,group in units.items():
        part = Part(f"HighWater_{j+9:02}",group[0][0],"rock")
        for xyz,size in group:
            mass(part,xyz,size,rng.uniform(.88,1.),rng)
        yield part
    for j,(x,z,extent) in enumerate([(21,-4,1.1),(-18,-13,1.22),(-34,5,1.6),
                                    (-63,-12,2.14),(96,18,2.3),(-141,135,1.64),
                                    (-166,369,1.78),(-239,400,1.8),(-150,549,2.6),
                                    (-38,296,1.3),(170,294,2.1),(102,468,2.3)]):
        y = site.natural(x,z)
        part = Part(f"Outcrop_{j}",[x,z,y],"rock")
        for _ in range(10):
            point = rng.normal([x,z],[3.*extent,1.6*extent])
            if site.road_distance(point[None,:])[0] < 7. or (13<point[0]<22 and -12<point[1]<15):
                continue
            p = np.r_[point,site.natural(*point)-.15]
            mass(part,p,extent*np.array([1.85,1.22,rng.uniform(.34,.88)]),rng.uniform(.78,1.),rng)
        if part.faces:
            yield part


def ruin(site):
    for j in range(3):
        x = -209+10*j
        part = Part(f"OldArch_{j+1}",[x,370,5.])
        def project(s,v,h):
            return np.array([x+s,370+v,h])
        curve = opening(10.,14.65,4.5,1.1)
        arch(part,project,10,2.45,np.vstack([[0,10.15],curve,[10,10.15]]),
             np.array([[0,(15.28 if not j else 16.)],[10,15.52 if j==2 else 16.]]),np.array([1,0]))
        yield part
    for j,x in enumerate([-209,-199,-189,-179]):
        low = site.natural(x,370)-.96
        foot = Part(f"OldFoot_{j}",[x,370,low])
        foot.post(np.array([x,370.]),np.array([1.,0]),2.2,5.,low,10.15,.88,.19)
        foot.post(np.array([x,370.]),np.array([1.,0]),2.5,5.28,9.78,10.15,1.01,.22)
        yield foot
    for j,(x,z,w,d,h) in enumerate([(-240,528,13,6,22.84),(-210,380,10,6,11.3),(-221,386,11,7,12.8)]):
        low = site.natural(x,z)-2.
        house = Part(f"LowRoof_{j}",[x,z,low],"rock")
        house.post(np.array([x,z]),np.array([1.,0]),w-.4,d-.3,low,h-1.45,.86,.08)
        a = np.array([(x-w/2,z-d/2),(x+w/2,z-d/2),(x+w/2,z+d/2),(x-w/2,z+d/2)])
        b = (a-[x,z])*[.83,.17]+[x,z]
        house.loft(np.c_[a,[h-1.45]*4],np.c_[b,[h]*4],.62)
        yield house


def trail_markers(site):
    for key in ("WEST","EAST"):
        path = site[key]
        for j,s in enumerate(np.arange(10.,path.length-7.,34.)):
            p = path.at(s)
            if (abs(p[0]+220)<21 and abs(p[1]-516)<27) or abs(p[1]-370)<9:
                continue
            if key=="EAST" and (42<s<80 or 570<s<621 or s<31):
                continue
            v = path.side(s)
            xy = p[:2]+v*(3.15 if j%3 else -3.15)
            h = site.natural(*xy)
            marker = Part(f"{key}_Marker_{j:02}",[*xy,h-.23])
            marker.post(xy,v,.64,.72,h-.23,h+.21,.67,.08)
            marker.post(xy,v,.46,.54,h+.21,h+.87,.86,.06)
            marker.post(xy,v,.49,.57,h+.87,h+1.02,1.1,.06)
            yield marker


def landmarks(site):
    rng = np.random.default_rng(1729)
    yield from oak(site,rng)
    yield from ruin(site)
    yield from trail_markers(site)
    yield from groves(site,rng)
    yield from geology(site,rng)
