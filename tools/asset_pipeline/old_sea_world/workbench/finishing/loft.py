"""F6. Subdivision and transfer of a sculpt back to the SAME fitted cloth.
Coordinates may be millimetres or metres, but must agree within a chart.
"""
import numpy as np
from scipy.spatial import cKDTree
from scipy.sparse import csr_matrix, eye, vstack
from .relief import unit


def mapping(index, weights, n):
    """Sparse attachment. Supports a different number of rows per operation."""
    m, k = weights.shape
    a = csr_matrix((weights.reshape(-1), index.ravel(), np.arange(m+1)*k), shape=(m,n))
    a.sum_duplicates()
    a.eliminate_zeros()
    return a


def loop(faces, count, levels, strength=1.):
    """Loop mask with cubic open boundaries. Return the stencil as well as faces.

    A common stencil is essential. Sculpt, correctives, pattern and attachment
    have to agree even on an edge just a few mm from another sheet.
    """
    f = faces.astype(int)
    transfer = eye(count,format='csr')
    for _ in range(levels):
        n = transfer.shape[0]
        ordered = np.stack((f,np.roll(f,-1,axis=1)),axis=2).reshape(-1,2)
        e, rev, copies = np.unique(np.sort(ordered,axis=1),return_inverse=True,
                                    return_counts=True,axis=0)
        rev = rev.ravel()
        if copies.max()>2:
            raise ValueError('分叉边不能作衣面细分')
        old, other = e.T
        degree = np.bincount(e.ravel(),minlength=n)
        if np.any(degree==0):
            raise ValueError('细分输入含孤点')
        beta = (.625-(.375+.25*np.cos(2.*np.pi/degree))**2)/degree
        boundary = copies==1
        border = np.bincount(e[boundary].ravel(),minlength=n)
        if np.any((border!=0)&(border!=2)):
            raise ValueError('检查翻口是否封错边')
        beta[border>0] = .125
        i = np.r_[old,other]
        j = np.r_[other,old]
        valid = (border[i]==0)|np.tile(boundary,2)
        i,j = i[valid],j[valid]
        link = beta[i]*strength
        idx = np.arange(n)
        originals = csr_matrix((np.r_[link,1-np.bincount(i,link,minlength=n)],
                               (np.r_[i,idx],np.r_[j,idx])),shape=(n,n))
        k = np.repeat(np.arange(len(e)),2)
        fraction = strength*.125*(~boundary)
        edges = csr_matrix((np.r_[.5-fraction[k],fraction[rev]],
                           (np.r_[k,rev],np.r_[e.ravel(),np.roll(f,1,axis=1).ravel()])),
                           shape=(len(e),n))
        transfer = (vstack((originals,edges),format='csr') @ transfer).tocsr()
        m = rev.reshape(-1,3)+n
        f = np.vstack((np.stack([f,m,np.roll(m,1,axis=1)],axis=2).reshape(-1,3),m))
    return f,transfer


def rings(t):
    e = np.stack([t,np.roll(t,-1,axis=1)],axis=-1).reshape(-1,2)
    _,first,counts = np.unique(np.sort(e,axis=1),axis=0,return_index=True,return_counts=True)
    ends = e[first[counts==1]]
    link = dict(ends.tolist())
    if len(link)!=len(ends):
        raise ValueError('边界分岔或法向反转')
    while link:
        a = min(link)
        path = [a]
        while (b:=link.pop(path[-1]))!=a:
            path.append(b)
        yield np.asarray(path)


def lift(chart,faces,target,k=12):
    """Barycentric map evaluated on paper, or on a single unwrapped rest panel."""
    from trimesh.triangles import closest_point,points_to_barycentric
    if chart.shape[1]==2:
        chart = np.column_stack((chart,np.zeros(len(chart))))
        target = np.column_stack((target,np.zeros(len(target))))
    tree = cKDTree(chart[faces].mean(1))
    out = []
    for i in range(0,len(target),4096):
        p = target[i:i+4096]
        k=min(k,len(faces))
        index = tree.query(p,k=k)[1].reshape(-1,k)
        tris = chart[faces[index.ravel()]]
        near = closest_point(tris,np.repeat(p,k,axis=0)).reshape(-1,k,3)
        first = (np.arange(len(p)),np.linalg.norm(near-p[:,None],axis=2).argmin(1))
        f = faces[index[first]]
        w = np.maximum(points_to_barycentric(chart[f],near[first]),0.)
        if not np.isfinite(w).all():
            raise ValueError('投影图含零面积面')
        out.append(mapping(f,w/np.sum(w,1,keepdims=True),len(chart)))
    return vstack(out,format='csr')

def compact_sheet(matrix, start, positions, budget=8):
    """Retain seam joints and the affine response of a subdivided cloth patch.

    Five points in space have an affine dependence. Move weight in that
    direction just until one sample vanishes. Choose the smaller step on
    each group of five lightest contributors. Bending inside the patch is
    approximate. The sum and first moment in the fitting pose are exact.
    """
    a = matrix.tocsr(copy=True).astype(float)
    a.sum_duplicates()
    a.eliminate_zeros()
    p = np.asarray(positions, dtype=float)
    if (p.shape != (len(p),3) or start < 0 or start+len(p) > a.shape[1]
            or not np.isfinite(p).all() or np.any(a.data < 0)):
        raise ValueError('请检查受力面索引、坐标和非负权重')
    ix = a.indices-start
    on = (ix>=0) & (ix<len(p))
    # Only rows that cannot be represented directly require any reduction.
    n = np.diff(a.indptr)
    row = np.repeat(np.arange(len(n)), n)
    while np.any(n>budget):
        active = np.flatnonzero(n>budget)
        use = np.flatnonzero((n[row]>budget) & on & (a.data>0))
        order = use[np.lexsort((ix[use],a.data[use],row[use]))]
        count = np.bincount(row[use],minlength=len(n))[active]
        if np.any(count<5):
            raise ValueError('接缝保留量过大，无法无偏压缩衣面')
        loc = order[(count.cumsum()-count)[:,None]+np.arange(5)]
        w = a.data[loc]
        v = p[ix[loc]]
        v -= v.mean(axis=1,keepdims=True)
        v /= np.maximum(np.abs(v).max(axis=(1,2),keepdims=True),1.e-12)
        mat = np.concatenate([v,np.ones((*v.shape[:2],1))],axis=2)
        direction = np.linalg.svd(mat.transpose(0,2,1),full_matrices=True)[2][:,-1]
        ratio = np.divide(w,direction,out=np.full_like(w,np.inf),where=direction!=0)
        j = np.argmin(np.abs(ratio),axis=1)
        at = np.arange(len(j)),j
        w = np.maximum(0.,w-ratio[at][:,None]*direction)
        w[at] = 0.
        a.data[loc] = w
        n[active] -= np.sum(w==0,axis=1)
    a.eliminate_zeros()
    return a


def palette(matrix, n=8):
    """Pack a common glTF influence table. Preserve a partition of unity."""
    a = matrix.tocsr(copy=True)
    a.sum_duplicates()
    a.eliminate_zeros()
    length = np.diff(a.indptr)
    if not length.min() or a.data.min()< -1.e-8:
        raise ValueError('无支承或负权')
    ii = np.repeat(np.arange(len(length)),length)
    order = np.lexsort((a.indices,-a.data,ii))
    rank = np.arange(len(order))-a.indptr[ii]
    live = rank<n
    pos = (ii[live],rank[live])
    sel = order[live]
    j = np.zeros((len(length),n),dtype=int)
    w = np.zeros(j.shape)
    j[pos],w[pos] = a.indices[sel],a.data[sel]
    if not np.isfinite(w).all() or w.sum(1).min()<.9:
        raise ValueError('请缩短衣面上的投影路径')
    return j,w/w.sum(1,keepdims=True)


def collapse(bundle):
    """Release scratch buffers, never touch a referenced field, even a sparse morph.

    Bundle.save appends fresh inverse binds. The original GLB stays immutable.
    """
    g = bundle.g
    slots = []
    def remember(d):
        slots.extend((d,key) for key in d)
    for mesh in g['meshes']:
        for p in mesh['primitives']:
            remember(p['attributes'])
            if 'indices' in p:
                slots.append((p,'indices'))
            for target in p.get('targets',[]):
                remember(target)
            if p.get('extensions'):
                raise ValueError('需保留扩展的专用缓冲')
    for a in g.get('animations',[]):
        for s in a['samplers']:
            slots.extend((s,key) for key in ('input','output'))
    for skin in g.get('skins',[]):
        slots.append((skin,'inverseBindMatrices'))
    def prune(data,links):
        live = sorted({d[k] for d,k in links})
        order = {i:j for j,i in enumerate(live)}
        new = [(d,k,order[d[k]]) for d,k in links]
        for d,k,v in new:
            d[k] = v
        return [data[i] for i in live]
    acc = g['accessors'] = prune(g['accessors'],slots)
    views = [(a,'bufferView') for a in [*acc,*g.get('images',[])] if 'bufferView' in a]
    for a in acc:
        if 'sparse' in a:
            views.extend((a['sparse'][k],'bufferView') for k in ('indices','values'))
    take = g['bufferViews'] = prune(g['bufferViews'],views)
    buf = bytearray()
    for a in take:
        if a['buffer']!=0:
            raise ValueError('未合并的外部缓冲')
        offset = a.get('byteOffset',0)
        buf.extend(bytes(-len(buf)%4))
        a['byteOffset'] = len(buf)
        buf.extend(bundle.buf[offset:offset+a['byteLength']])
    bundle.buf = buf


def corner_lengths(v,faces):
    a,b,c=v[faces].transpose(1,0,2)
    return np.stack([np.linalg.norm(b-a,axis=1),np.linalg.norm(c-b,axis=1),
                     np.linalg.norm(a-c,axis=1)],axis=1)

def press_relief(points, faces, movements, keep=.22):
    """Limit transverse slip on narrow pleats using oriented triangle area.

    Only the sculpt is attenuated. Transfer a common factor to all named
    channels so they can still be switched off without changing topology.
    """
    ab,ac = (points[faces[:,k]]-points[faces[:,0]] for k in (1,2))
    before = np.cross(ab,ac)
    area2 = np.maximum(1.e-20,np.sum(before*before,axis=1))
    v = sum(movements)
    edges = faces.ravel()
    adj = csr_matrix((np.ones(len(edges)),(edges,np.roll(faces,1,axis=1).ravel())),
                     shape=(len(v),len(v)))
    adj += adj.T
    adj = adj.multiply(1./np.maximum(1.e-12,adj.sum(1).A)).tocsr()
    share = np.ones(len(v))
    for j in range(24):
        q = points+v*share[:,None]
        c = np.cross(q[faces[:,1]]-q[faces[:,0]],q[faces[:,2]]-q[faces[:,0]])
        ratio = np.einsum('ij,ij->i',before,c)/area2
        bad = ratio<keep
        if not np.any(bad):
            return tuple(d*share[:,None] for d in movements)
        seed = np.zeros(len(v))
        seed[faces[bad]] = .6
        # Feather the reduction out through the same local chart. Avoid
        # opening a slit by moving two sides of a crease independently.
        for _ in range(3):
            seed = np.maximum(seed,adj @ seed)
        share *= (1.-seed)
    raise ValueError('局部挤褶仍翻面，回查原片与笔宽')
