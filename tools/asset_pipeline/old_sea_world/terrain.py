"""Triangulate the surveyed bed. Both the drawn surface and the collider stop at cuts."""
import numpy as np
import shapely as sh
from scipy.ndimage import map_coordinates
from scipy.spatial import Delaunay, cKDTree

from survey import Part, smooth, unit


SHORE = sh.Polygon([(-6,0),(6,0),(6,4),(4,6),(-6,6)])
# Give the stone tray, channel and slab their own footprints, down to the underside.
TRAY = sh.union(sh.box(15,4,20,11), sh.box(16.7,-8.5,18.5,4))
CUTS = [SHORE, TRAY]


def grid(x0, x1, z0, z1, step):
    return np.stack(np.meshgrid(np.arange(x0, x1, step), np.arange(z0, z1, step)), -1).reshape(-1,2)


def grade(site, x, z):
    h = site.natural(x,z)
    if z.max() > 480 and x.min() < -190:
        # Quay edge, two ramp toes, and the southern approach.
        inset = np.minimum(6.-np.abs(x+220.), 9.-np.abs(z-511.))
        apron = np.clip((z-520.)*.065,0,.52)+16.80
        blend = smooth((7.5-np.abs(x+220.))/1.5)*smooth((z-518.)/2.)*smooth((530.-z)/2.)
        h += blend*(apron-h)
        h -= np.maximum(h-16.51,0)*smooth(inset/.65)
        for name, key in (("WEST","W"),("EAST","E")):
            line = site[name]
            p,q = [line.at(line.station(k+"-"+key)) for k in ("quay","ramp")]
            tangent = unit(q[:2]-p[:2])
            u,v = tangent
            along = (x-q[0])*u+(z-q[1])*v
            across = (x-q[0])*v-(z-q[1])*u
            ramp = q[2] + along*(q[2]-p[2])/12
            h += smooth((3-abs(across))/.9)*smooth((1.6-np.abs(along))/.95)*(ramp-h)
            cut = smooth((2.6-abs(across))/.5)*smooth((-along-.32)/.8)*smooth((along+12)/2.)
            h -= np.maximum(h-ramp+.22,0.)*cut
    if x.min() < 100 and x.max() > -60 and z.max() > -30:
        for x0,x1,z0,bump in [(24,51,37,.58),(78,40,420,1.57)]:
            a,b = [site.natural(px,z0) for px in (x0,x1)]
            u = (x-x0)/(x1-x0)
            blend = smooth((3.-np.abs(z-z0)))*smooth((2.-np.minimum(abs(x-x0),abs(x-x1)))/1.6)
            h += blend*((a+(b-a)*u+bump*np.sin(np.pi*u))-h)
            ceiling = a+(b-a)*u+bump*np.sin(np.pi*u)
            cut = smooth((2.4-np.abs(z-z0))/.4)*smooth(u*24)*smooth((1-u)*24)
            h -= cut*np.maximum(h-ceiling+.28,0.)
        edge = np.maximum.reduce((abs(x)-6,abs(z-3)-3,(x+z-10)*.707))
        h += smooth(1.-edge/1.2)*(1.20-h)
        bank = np.maximum(abs(x-17.5)-2.5,abs(z-7.5)-3.5)
        h += smooth(1-bank/1.2)*(1.35-h)
        toe = np.maximum(abs(x-14.62)-.36,abs(z-7.6)-.25)
        h += smooth(1.-toe/.3)*(1.23-h)
        # Relief below the first visible dike and the open northern mouth.
        h -= smooth((3.55-abs(x))/.35)*smooth(-z/.65)*smooth((z+9)/2)*.36
        outlet = smooth((1.25-abs(x-17.6))/.52)*smooth((.61-abs(z+8.5))/.6)
        h += outlet*(-.14-h)
    return h


def excavate(points):
    for cut in CUTS:
        if not cut.intersects(sh.box(*points.min(axis=0),*points.max(axis=0))):
            continue
        # Both shore cuts fall fully inside the central tile.
        target = cut.buffer(.17, join_style="mitre")
        points = points[~sh.contains_xy(target, *points.T)]
        points = np.vstack([points, sh.get_coordinates(cut.segmentize(.19))[:-1]])
    return points


def tile(site, creek, i, k):
    a,b = (i-6.5)*120.,(k-6.5)*1500/13
    c,d = a+120,b+1500/13
    # Neighbours share the whole ordered edge. No skirts, no overlapping collision.
    rim = np.array([[a,b],[c,b],[c,d],[a,d]])
    edge = np.vstack([np.linspace(p,q,80,endpoint=False) for p,q in zip(rim,np.roll(rim,-1,axis=0))])
    patch = grid(a+.5,c,b+.5,d,1.)
    x,z = patch.T
    h = site.natural(x,z)
    detail = (site.road_distance(patch)<4.7) | (creek.query(patch,distance_upper_bound=6)[0]<6)
    detail |= (np.abs(h)<.9) & (z>-330)
    detail |= (np.abs(h-16)<1.5)
    mid = ((x-a-.5)%3==0) & (np.mod((z-b-.5)+.01,3.)<.1)
    mid &= h>-6
    coarse = ((x-a-.5)%9==0) & (np.mod((z-b-.5)+.01,9.)<.1)
    base = patch[detail|mid|coarse]
    if i==6 and k==6:
        base = np.vstack([base,grid(-8,22,-12,15,.25),grid(19,54,33,41,.4)])
    if i==4 and k==10:
        base = np.vstack([base,grid(-234,-202,492,529,.4)])
    if 39<c and a<79 and b<420<d:
        base = np.vstack([base,grid(37,81,416,424,.4)])
    base = base[((base>[a+.1,b+.1]) & (base<[c-.1,d-.1])).all(axis=1)]
    points = np.unique(np.vstack([edge,base]).round(5),axis=0)
    if i==6 and k==6:
        points = excavate(points)
    faces = Delaunay(points).simplices
    if i==6 and k==6:
        for cut in CUTS:
            faces = faces[~sh.contains_xy(cut,*points[faces].mean(axis=1).T)]
            if np.max(sh.area(sh.intersection(sh.polygons(points[faces]),cut)))>1e-6:
                raise ValueError("Triangle over excavated bed")
    x,z = points.T
    xyz = np.c_[points,grade(site,x,z)]
    dx = grade(site,x+.34,z)-grade(site,x-.34,z)
    dz = grade(site,x,z+.34)-grade(site,x,z-.34)
    n = unit(np.c_[-dx,-dz,np.full_like(dx,.68)])
    uv = np.c_[np.minimum(site.road_distance(points),12.),np.minimum(creek.query(points)[0],14.)]
    patch = Part(f"Bed_{i:02}_{k:02}",[(a+c)/2,(b+d)/2,0],"ground")
    patch.surface(xyz,faces,n,uv)
    return patch


def horizon(site):
    # Extended uplands outside the survey. Keep the mouth to the north open to the sky.
    rng = np.random.default_rng(1829)
    noise = rng.normal(size=(156,156))
    def relief(x,z,scale):
        return map_coordinates(noise, [76+x/scale,76+z/scale], order=3, prefilter=False)
    for j, (p,q,vec) in enumerate([
        ((-780,750),(780,750),(0,1)),
        ((780,750),(780,-750),(1,0)),
        ((-780,-750),(-780,750),(-1,0))
    ]):
        width = 241
        baseline = np.linspace(p,q,width)
        side = unit(baseline[-1]-baseline[0])
        outward = np.array(vec)[None,:]+np.linspace(-1.,1.,width)[:,None]*side
        rows = []
        for r in np.r_[0.,5.,15.,np.arange(30,2401,30)]:
            xy = baseline + outward*r
            x,z = xy.T
            k = relief(x,z,334.)*.58+relief(x,z,137.)*.27+relief(x,z,52.)*.15
            ridge = np.exp(-((r-500.)/250.)**2)*.62 + np.exp(-((r-1550.)/500.)**2)
            hills = ((.9+k)*ridge*98. + .027*r)*smooth((z+740)/650)
            height = site.natural(*baseline.T) + hills - 48*smooth((-z-100)/650)*smooth(r/400)
            height -= (1-smooth(r/25))*1.7
            rows.append(np.c_[xy,height])
        shape = np.array(rows)
        dz,dx = np.gradient(shape, axis=(0,1))
        normals = unit(np.cross(dx,dz)).reshape(-1,3)
        a = np.arange((len(rows)-1)*width)
        a = a[a%width != width-1]
        indices = np.vstack([np.c_[a,a+1,a+width],np.c_[a+1,a+width+1,a+width]])
        part = Part(f"FarBank_{j}", [*baseline[width//2],0],"ground",False)
        part.surface(shape.reshape(-1,3),indices,normals,np.full((shape.size//3,2),12.))
        yield part


def ground(site):
    creek = cKDTree(site["CREEK"].at(np.arange(0,site["CREEK"].length,.5))[:,:2])
    for i in range(13):
        for k in range(13):
            yield tile(site,creek,i,k)
    yield from horizon(site)
