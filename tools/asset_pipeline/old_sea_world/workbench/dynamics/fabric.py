"""Compile F4 surfaces, seams and guides. SI units throughout, y up.

Positions are in the fitting pose. Frame samples are changes *from* that
pose, not desired positions. Only attachments follow a frame after placement.
"""
from dataclasses import dataclass
from collections import defaultdict
from pathlib import Path
import ctypes as ct
import json

import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import dijkstra

IDENTITY = (0., 0., 0., 0., 0., 0., 1.)
WIRE = 4411
HEADER = 9


@dataclass(frozen=True)
class Weave:
    density: float = .185       # kg / m²
    thickness: float = .006    # effective two-sided collision thickness in m
    warp: float = 5800.        # effective link stiffness in N / m
    weft: float = 4200.
    bias: float = 480.
    bend: float = .00024       # dihedral stiffness in N m / rad
    fold: float = .45          # rest curvature retained from formed cloth
    loss: float = .00075       # extensional viscosity / stiffness in seconds
    bend_loss: float = .0015
    friction: float = .24
    pressure: float = 1.13
    skin: float = .047
    packing: float = 0.        # normal compliance of pleats (1/Pa), zero for a hard shell
    straightening: float = 0.  # optional strain at which yarns are taut
    tether_slack: float = .024  # optional geodesic stretch limit. Negative disables it.

    def __post_init__(self):
        if self.packing < 0.:
            raise ValueError("褶面压缩柔度不可为负")
        if min(self.density, self.thickness, self.warp, self.weft, self.bias) <= 0:
            raise ValueError('布料质量、厚度与面内刚度必须为正')
        if not (0 <= self.fold <= 1) or self.bend < 0:
            raise ValueError('检查压褶保留量和弯曲刚度')


@dataclass(frozen=True)
class Fibre:
    density: float = .0032     # kg / m
    width: float = .009        # projected width in m
    thickness: float = .009
    stretch: float = 3600.
    rigidity: float = 4.0e-5   # EI and GJ in N m²
    torsion: float = 1.8e-5
    drag: float = .95
    friction: float = .17
    spin_loss: float = .25
    tether_slack: float = -1.  # relative travel beyond the original arc. Negative disables.
    bundle: int = 0           # guides sampling the same volume share a positive id
    loose: bool = False       # a filament can slide inside its own envelope

    def __post_init__(self):
        if int(self.bundle)!=self.bundle or not 0<=self.bundle<=65535:
            raise ValueError('同束编号应为 0 到 65535 的整数')
        if self.loose and not self.bundle:
            raise ValueError('松丝需要指定所在的束')


def length(x):
    return np.linalg.norm(x, axis=-1)


def unit(x):
    return x / np.maximum(1.e-14, length(x))[..., None]


def angles(x, ids):
    a, b, c, d = np.asarray(x)[np.asarray(ids, int)].transpose(1, 0, 2)
    ab = unit(b - a)
    n0 = np.cross(ab, c - b)
    n1 = np.cross(d - b, ab)
    return np.arctan2(np.sum(np.cross(n1, n0) * ab, axis=1), np.sum(n0*n1, axis=1))


def topology(triangles):
    edges = defaultdict(list)
    for a, b, c in np.asarray(triangles, int).tolist():
        for i, j, k in ((a,b,c), (b,c,a), (c,a,b)):
            edges[min(i,j), max(i,j)].append(k)
    if any(len(v) > 2 for v in edges.values()):
        raise ValueError('裁片含非流形边')
    links = np.asarray(list(edges), int).reshape(-1, 2)
    hinges = np.array([(i,j,*v) for (i,j),v in edges.items() if len(v) == 2], int).reshape(-1, 4)
    return links, hinges


def travel_limits(points, triangles, anchored):
    """Short paths through faces instead of grid-aligned pin distances.

    Two intermediate points per edge give paths crossing an edge at 1/3
    or 2/3, always on the surface. The second nearest pin supplies another
    direction near isolated supports. No tethers across an open cut.
    """
    if not len(anchored):
        return
    size = len(points)
    directed = triangles[:, [0,1,1,2,2,0]].reshape(-1,2)
    shared, inv = np.unique(np.sort(directed, axis=1), axis=0, return_inverse=True)
    a,b = points[shared.T]
    refined = np.vstack((points,(a+2*b)/3,(b+2*a)/3))
    cells = np.column_stack((triangles, size+inv.reshape(-1,3),
                             size+len(shared)+inv.reshape(-1,3)))
    u,v = np.triu_indices(cells.shape[1],1)
    edges = np.stack((cells[:,u],cells[:,v]),axis=2).reshape(-1,2)
    i,j = np.unique(np.sort(edges,axis=1),axis=0).T
    dist = length(refined[i]-refined[j])
    graph = coo_matrix((dist,(i,j)), shape=(len(refined),)*2).tocsr()
    if len(anchored)*len(refined)>6_000_000:
        travel, _, source = dijkstra(graph, indices=anchored, directed=False,
                                     min_only=True,return_predecessors=True)
        for i in np.flatnonzero(np.isfinite(travel[:size]) & (travel[:size]>0)):
            yield i, int(source[i]), float(travel[i])
        return
    dist = dijkstra(graph, indices=anchored, directed=False)[:,:size]
    ids = np.argsort(dist,axis=0,kind='stable')[:2].T
    for i,choices in enumerate(ids):
        if dist[choices[0],i]>0:
            for k in choices:
                if np.isfinite(dist[k,i]):
                    yield i, anchored[k], float(dist[k,i])


class Pattern:
    def __init__(self, frames, gates=0, hz=180, passes=3, margin=.002, preserve_layers=False):
        self.wire = 4408 if preserve_layers else 4407
        self.weighted = {}
        self.values = 0
        self.shapes = {}
        self.settings = [hz, passes, margin, frames, gates]
        self.points, self.eyes, self.links, self.hinges = [], [], [], []
        self.faces, self.guides, self.obstacles, self.skins = [], [], [], []
        self.sewn = []
        self.bundles = []
        self.relief = {}
        self.crest = {}
        self.crush = {}
        self.pivots = {}
        self.limits = {}

    def hold(self, point, frame, position=None, *, gate=-1, compliance=0.):
        if position is None:
            position = self.points[point][:3]
        self.eyes.append((point, frame, gate, *position, compliance))

    def hold_skin(self, point, parts):
        if self.wire<4408:
            raise ValueError('多骨接触面需启用 preserve_layers')
        if not 1<=len(parts)<=16 or not np.isclose(sum(p[-1] for p in parts),1.):
            raise ValueError('接触支承未归一')
        self.wire = max(4409, self.wire)
        self.weighted[len(self.eyes)] = parts
        self.hold(point,parts[0][0])

    def shape(self, index, count, terms):
        """Sparse, preweighted (frame, channel, dx, dy, dz) on a fitted eye."""
        if (self.wire<4409 or not 1<=count<=2048 or self.values not in (0,count)
                or not terms or index not in self.weighted or index in self.shapes):
            raise ValueError('修形需要同一套通道和有效的多骨挂点')
        if any(not 0<=term[1]<count or len(term)!=5 for term in terms):
            raise ValueError('无效的挂点修形增量')
        self.wire = WIRE
        self.values = count
        self.shapes[index] = terms

    def seam(self, i, j, distance=0., compliance=.00001, viscosity=.001):
        self.links.append((i, j, distance, compliance, viscosity, 0))
        self.sewn.append((i, j))

    def thread(self, i, j, length, compliance, viscosity):
        """A flexible internal loop carried by two moving surfaces.
        Keep the surfaces in contact detection. No force on shortening.
        """
        if self.wire<4408 or length<=0 or i==j:
            raise ValueError('请核对线袢端点、长度和裁片版本')
        self.wire = WIRE
        self.links.append((i,j,length,compliance,viscosity,2))

    def capsule(self, frame_a, frame_b, a, b, radius, friction=.18):
        r0, r1 = np.broadcast_to(radius, (2,))
        self.obstacles.append((frame_a, frame_b, *a, *b, r0, r1, friction))

    def bind(self, point_ids, weights, *, frame=-1, bind=IDENTITY, axis=(0,0,0)):
        ids = np.broadcast_to(point_ids, (3,)).tolist()
        if min(ids)<0 or max(ids)>=len(self.points):
            raise IndexError('无效的显示面挂接')
        self.skins.append((*ids, *weights, *axis, frame, *bind))

    def cloth(self, xyz, faces, cloth=Weave(), *, frame=-1, grain=None, fixed=(), rest=None, metric=None):
        x, f = np.asarray(xyz, float), np.asarray(faces, int)
        x0 = x if rest is None else np.asarray(rest, float)
        if not len(f) or f.min()<0 or f.max()>=len(x) or x.shape!=x0.shape:
            raise ValueError('无效裁片')
        a, b, c = x0[f].transpose(1,0,2)
        area = .5 * length(np.cross(b-a,c-a))
        mass = np.bincount(f.ravel(), np.repeat(area*cloth.density/3, 3), minlength=len(x))
        if metric is not None:
            mass*=metric
        if min(mass)<=1.e-10 or min(area)<=1.e-10:
            raise ValueError('裁片有悬空顶点或零面积面')
        offset = len(self.points)
        self.points.extend((*p, m, cloth.thickness*.5, cloth.friction, frame) for p,m in zip(x,mass))
        if cloth.packing:
            self.crush.update((offset+i,cloth.packing*cloth.density/m) for i,m in enumerate(mass))
        self.faces.extend((*tri, cloth.pressure, cloth.skin) for tri in f + offset)
        links, hinges = topology(f)
        i, j = links.T
        distances = length(x0[i] - x0[j])
        if min(distances)<1.e-6:
            raise ValueError('裁片含重合顶点')
        # Resolve the periodic transverse coordinate before measuring the
        # angle. A material grid can have either winding around the seam.
        if grain is None:
            axes = np.linalg.svd((x0-x0.mean(0)), full_matrices=False)[2]
            grain = x0 @ axes[:2].T
        uv = np.asarray(grain, float)
        diff = uv[i] - uv[j]
        ds = length(diff[:,:-1])
        dt = abs(diff[:,-1])
        # Normalise the two paper axes for charts stored in [0,1].
        if np.any(ds>1.e-7) and np.any(dt>1.e-7):
            scale = np.linalg.lstsq(np.stack([ds*ds, dt*dt], axis=1), distances**2, rcond=None)[0]
            if min(scale)>0:
                ds *= np.sqrt(scale[0])
                dt *= np.sqrt(scale[1])
        s2 = ds**2 / np.maximum(ds**2+dt**2, 1.e-15)
        bias = 4*s2*(1-s2)
        if metric is not None:
            # Woven bends store most of their spare length across the
            # grain. The warp retains its measured length under gravity.
            lateral=(metric[i]+metric[j])*.5
            distances*=np.sqrt(1+s2*(lateral**2-1))
        stiffness = (1-bias)*(s2*cloth.weft+(1-s2)*cloth.warp)+bias*cloth.bias
        if cloth.straightening:
            start=len(self.links)
            self.limits.update((start+t,cloth.straightening*(1+.5*b))
                               for t,b in enumerate(bias))
        self.links.extend((a+offset,b+offset,d,1/k,cloth.loss,0)
                          for (a,b),d,k in zip(links,distances,stiffness))
        if cloth.bend>0 and len(hinges):
            angles0 = angles(x0, hinges) * cloth.fold
            # Discrete shell scaling by edge length / mean altitude.
            u,v,p,q = x0[hinges].transpose(1,0,2)
            arm = v-u
            alt = length(np.cross(arm,p-u))+length(np.cross(arm,q-u))
            ratio = 2*length(arm)**2 / np.maximum(alt, 1.e-13)
            self.hinges.extend((*row, angle, 1/(cloth.bend*r), cloth.bend_loss)
                               for row,angle,r in zip(hinges+offset,angles0,ratio))
        supports = []
        for item in fixed:
            k, support, *rest_args = item
            gate = rest_args[0] if rest_args else -1
            compliance = rest_args[1] if len(rest_args)>1 else 0
            self.hold(offset+k, support, gate=gate, compliance=compliance)
            if not compliance:
                supports.append(k)
        if cloth.tether_slack>=0:
            for i,j,d in travel_limits(x0, f, supports):
                if metric is not None:d*=max(1.,np.sqrt(metric[i]))
                self.links.append((i+offset,j+offset,d*(1+cloth.tether_slack),
                                   1/max(cloth.warp,cloth.weft),0.,1))
        return np.arange(offset, offset+len(x))

    def guide(self, xyz, fibre=Fibre(), *, frame, clamp=True, gate=-1, branch=-1):
        x = np.asarray(xyz, float)
        lengths = length(np.diff(x,axis=0))
        if not len(lengths) or min(lengths)<1.e-5:
            raise ValueError('引导线过短')
        offset = len(self.points)
        mass = .5*fibre.density*(np.r_[0,lengths]+np.r_[lengths,0])
        if branch>=0:
            if gate>=0 or clamp:raise ValueError('分支与主线共用实际结点')
            shared=self.guides[branch][1]
            row=list(self.points[shared])
            if length(np.asarray(row[:3])-x[0])>.000001:raise ValueError('分支与主线不共点')
            row[3]+=mass[0]
            self.points[shared]=tuple(row)
            ids=np.r_[shared,np.arange(offset,offset+len(x)-1)].astype(int)
            start=1
        else:
            ids=np.arange(offset,offset+len(x))
            self.hold(offset, frame, x[0], gate=gate)
            start=0
        self.points.extend((*p,m,.5*fibre.thickness,fibre.friction,frame)
                           for p,m in zip(x[start:],mass[start:]))
        for i,d in enumerate(lengths):
            parent = len(self.guides)-1 if i else branch
            root = frame if not i and clamp else -1
            if root>=0 and gate>=0:
                raise ValueError('可释放的线端须使用铰接')
            # Quaternion inverse inertia is one fourth of the inverse
            # transverse inertia. Discrete Darboux strain is half-angle.
            wi = 3/(fibre.density*d**3)
            if fibre.bundle:
                if self.wire<4408:
                    raise ValueError('同束接触需启用 preserve_layers')
                self.wire = max(self.wire,4410)
            self.bundles.append((int(fibre.bundle),int(fibre.loose)))
            self.guides.append((ids[i],ids[i+1],parent,root,wi,1/fibre.stretch,
                                d/(4*fibre.rigidity),d/(4*fibre.torsion),fibre.width,
                                fibre.drag,fibre.spin_loss))
            self.links.append((ids[i],ids[i+1],d,1/fibre.stretch,.001,0))
        if fibre.tether_slack >= 0 and branch < 0:
            # Same unilateral attachment as cloth. Only tension at the
            # material length, never the chord in a styled or curled pose.
            # A released pin cannot provide a reaction.
            for i,distance in enumerate(np.cumsum(lengths)[1:],2):
                self.links.append((ids[i],ids[0],distance*(1+fibre.tether_slack),
                                   1/fibre.stretch,0.,1))
        return ids

    def data(self):
        # Remove one-ring and true stitch neighbours only. Spatial
        # proximity in the fitting pose never implies a welded edge.
        neighbours = [set() for _ in self.points]
        cells = [f[:3] for f in self.faces]+[g[:2] for g in self.guides]
        for cell in cells + self.sewn:
            for p in cell:
                neighbours[p].update(cell)
        # A stitch pairs two material points. Their immediate neighbours
        # share its contact exclusion, just like an uncut internal edge.
        for i,j in self.sewn:
            near = neighbours[i] | neighbours[j]
            neighbours[i].update(near)
            neighbours[j].update(near)
            for adjacent in near:
                neighbours[adjacent].update((i,j))
        exclude = []
        for i,cell in enumerate(cells):
            adjacent = set().union(*(neighbours[p] for p in cell))
            adjacent.difference_update(cell)
            exclude.extend((j,i) for j in sorted(adjacent))
        batches = (self.points,self.eyes,self.links,self.hinges,self.faces,self.guides,
                   self.obstacles,self.skins,exclude)
        header = [0,0,self.wire,*self.settings,*(len(m) for m in batches)]
        clearance = np.zeros((len(self.points),2))
        for point,pair in self.relief.items():clearance[point]=pair
        crush=np.zeros(len(self.points))
        for i,c in self.crush.items():crush[i]=c
        crest=clearance.max(axis=1)
        for point,depth in self.crest.items():crest[point]=depth
        pivots=np.zeros((self.settings[3],3))
        for i,position in self.pivots.items():pivots[i]=position
        limits=np.zeros(len(self.links))
        for i,limit in self.limits.items():limits[i]=limit
        pins = []
        if self.wire>=4409:
            pins.append(len(self.weighted))
            for i,parts in self.weighted.items():
                pins.extend([i,len(parts)])
                for part in parts:pins.extend(part)
        if self.wire>=4410:
            for group in self.bundles:pins.extend(group)
        if self.wire>=4411:
            pins.extend([self.values,len(self.shapes)])
            for i,terms in self.shapes.items():
                pins.extend([i,len(terms)])
                for row in terms:pins.extend(row)
        out = np.concatenate([header, *(np.asarray(m).ravel() for m in batches),
                              clearance.ravel(),pivots.ravel(),limits,crush,crest,pins]).astype('<f4')
        if not np.isfinite(out).all():
            raise ValueError('无效数值')
        return out


def packet(frames, dt=None, *, mode=1, gravity=(0,-9.81,0), wind=(0,0,0),
           density=1.225, floor=(0,1,0,0), gates=(), contacts=True, gusts=(), initial=(0,0,0), values=()):
    head = [1,mode,*initial] if dt is None else [2,mode,dt]
    return np.r_[head,gravity,wind,density,floor,int(contacts),
                 np.asarray(frames).reshape(-1),gates,values,len(gusts),
                 np.asarray(gusts).reshape(-1)].astype('<f4')


class Dynamics:
    """Same binary used by the workbench and by Godot."""
    def __init__(self, data, platform=None):
        if platform is None:
            platform = Path(__file__).resolve().parents[5]/'.local/old_sea_workbench/dynamics/platform'
        info = json.loads((platform/'build.json').read_text())
        self.lib = lib = ct.CDLL(str(platform/info['library']))
        lib.drape_create.restype = ct.c_void_p
        lib.drape_free.argtypes = (ct.c_void_p,)
        lib.drape_free.restype = None
        lib.drape_request.restype = ct.POINTER(ct.c_float)
        lib.drape_request.argtypes = (ct.c_void_p, ct.c_void_p, ct.c_size_t, ct.POINTER(ct.c_size_t))
        self.handle = lib.drape_create()
        self.call(data)

    def __del__(self):
        if getattr(self,'handle',None):
            self.lib.drape_free(self.handle)

    def call(self, data):
        data = np.ascontiguousarray(data, dtype='<f4')
        size = ct.c_size_t()
        ptr = self.lib.drape_request(self.handle, data.ctypes.data, data.size, ct.byref(size))
        if not size.value:
            raise ValueError('求解器拒绝输入，请检查格式、引用和数值')
        values = np.ctypeslib.as_array(ptr, (size.value,)).copy()
        self.stats = values[:HEADER]
        self.count = int(self.stats[7])
        return values[HEADER:]

    def sample(self, *args, **kwargs):
        return self.call(packet(*args,**kwargs)).reshape(-1,3)
