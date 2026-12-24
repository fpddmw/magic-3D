"""Gauge a fitted seam in metres, in its local y-up frame.

Only a measurement on the actual mesh. The interpolant never moves at run time.
"""
import numpy as np
from scipy.interpolate import RectBivariateSpline
from scipy.ndimage import gaussian_filter


class Section:
    def __init__(self, p, f, center, heights, steps=160, inner=True, smooth=(.7,1.)):
        self.center = np.array(center)
        # Ray and cut-triangle intersections in the horizontal plane.
        angles = np.linspace(0, 2*np.pi, steps, endpoint=False)
        uv = np.array([np.sin(angles),np.cos(angles)])
        radii = []
        for y in heights:
            ids = f[(np.count_nonzero(p[f,1] > y,axis=1) % 3) != 0]
            faces = p[ids]
            side = faces[:,:,1] > y
            i = np.arange(len(faces))
            j = np.flatnonzero(side == (side.sum(1,keepdims=True)==1)) % 3
            base = faces[i,j]
            def at(k):
                arm = faces[i,(j+k)%3]-base
                return (base+arm*((y-base[:,1])/arm[:,1])[:,None])[:,::2]-self.center
            a = at(1)
            d = at(2)-a
            den = d[:,0:1]*uv[1] - d[:,1:]*uv[0]
            cross = (a[:,1:]*uv[0]-a[:,0:1]*uv[1])/np.where(abs(den)>1e-12,den,1e-12)
            length = a@uv+cross*(d@uv)
            ok = (cross>=-1e-7)&(cross<=1+1e-7)&(length>0.)
            r = (np.min(np.where(ok,length,np.inf),axis=0,initial=np.inf) if inner
                 else np.max(np.where(ok,length,-np.inf),axis=0,initial=-np.inf))
            live = np.isfinite(r)
            if live.sum() < steps*.90:
                raise ValueError(f'截面在 {y:.4f} 未合围')
            radii.append(np.interp(angles,angles[live],r[live],period=2*np.pi))
        rows = gaussian_filter(radii,smooth,mode=('nearest','wrap'))
        self.field = RectBivariateSpline(heights,
            np.r_[angles[-6:]-2*np.pi,angles,angles[:6]+2*np.pi],
            np.pad(rows,((0,0),(6,6)),mode='wrap'))

    def r(self, y, theta):
        return self.field.ev(y, theta%(2.*np.pi))

    def polar(self, p):
        local = p[:,::2]-self.center
        return np.arctan2(*local.T), p[:,1], np.linalg.norm(local,axis=1)

    def xyz(self, a, y, r):
        return np.column_stack((self.center[0]+r*np.sin(a),
                                np.broadcast_to(y,len(a)),self.center[1]+r*np.cos(a)))


def sleeve(path, rows, count):
    """Join measured rings. Each row is a source bone and a section in 05 space."""
    coords, anchors = zip(*[(points,[bone]*count) for bone,points in rows])
    t = np.arange(count*(len(rows)-1))
    a = t+(np.where((t+1)%count==0,1-count,1))
    faces = np.vstack((np.c_[t,a,a+count], np.c_[t,a+count,t+count]))
    np.savez_compressed(path,xyz=np.vstack(coords),triangles=faces,anchors=np.hstack(anchors))

class PressSpace:
    """Measure the gap between two facing surfaces in a fitting pose.
    Local x crosses the gap. Inputs and output use the same length unit.
    The map is for tailoring rests only; no frame or camera samples.
    """
    def __init__(self, one, other, bounds, step):
        from scipy.ndimage import distance_transform_edt
        self.bounds = bounds
        self.axes = [np.arange(a,b+step,step) for a,b in bounds]
        shape = [len(r) for r in self.axes]
        self.maps = []
        for p,faces,direction in ((one[0],one[1],1.),(other[0],other[1],-1.)):
            x = np.full(shape,-np.inf)
            for tri in p[faces]:
                iy,iz=zip(*[(np.searchsorted(a,low),np.searchsorted(a,high,'right'))
                             for a,low,high in zip(self.axes,tri.min(0)[1:],tri.max(0)[1:])])
                if iy[0]>=iz[0] or iy[1]>=iz[1]: continue
                a,b,c = tri
                u=b-a
                v=c-a
                det = u[1]*v[2]-u[2]*v[1]
                if abs(det)<1.e-12:continue
                y = self.axes[0][iy[0]:iz[0],None]-a[1]
                z = self.axes[1][None,iy[1]:iz[1]]-a[2]
                s = (y*v[2]-z*v[1])/det
                t = (z*u[1]-y*u[2])/det
                w = (s>=0)&(t>=0)&(s+t<=1.)
                view = x[iy[0]:iz[0],iy[1]:iz[1]]
                view[w] = np.maximum(view[w],direction*(a[0]+s*u[0]+t*v[0])[w])
            missing = ~np.isfinite(x)
            if missing.all():raise ValueError('截面未穿过裁片')
            dist,ix = distance_transform_edt(missing,return_indices=True)
            field = x[tuple(ix)]-dist*step*1.7
            self.maps.append(RectBivariateSpline(*self.axes,direction*gaussian_filter(field,1.15)))

    def surfaces(self,p):
        low, high = [a.ev(p[:,1],p[:,2]) for a in self.maps]
        return low, high

def envelope(points, tolerance, limit):
    """Sparse convex contact envelope on actual skinned samples.

    Return indices, not interpolated positions. This lets the caller carry
    the donor's complete attachment. The bound applies in the fitting pose.
    Measure again under flexion. An articulated fold may need separate hulls.
    """
    from scipy.spatial import ConvexHull
    p = np.asarray(points,dtype=float)
    if tolerance <= 0 or limit < 4 or not np.isfinite(p).all():
        raise ValueError('接触壳需要有效的采样与正容差')
    # Seed with support points on the principal directions. Refine the
    # worst signed face distance, using only vertices of the full hull.
    src = ConvexHull(p).vertices
    v = p[src]
    axes = np.linalg.svd(v-v.mean(0),full_matrices=False)[2]
    picked = np.unique(np.argmax(v@np.vstack([axes,-axes]).T,axis=0)).tolist()
    if len(picked)>limit: raise ValueError('接触壳无法容纳初始点')
    while True:
        hull = ConvexHull(v[picked])
        f = hull.equations
        d = np.einsum('ik,jk->ij',v,f[:,:3])+f[:,3]
        high = d.max(axis=1)
        if high.max() <= tolerance: break
        if len(picked)>=limit: raise ValueError('接触壳未达到拟合容差')
        picked.append(int(np.argmax(high)))
    ids = src[picked]
    tri = hull.simplices.copy()
    a,b,c = p[ids[tri]].transpose(1,0,2)
    rev = np.einsum('ij,ij->i',np.cross(b-a,c-a),f[:,:3])<0
    tri[rev] = tri[rev,::-1]
    used, index = np.unique(tri,return_inverse=True)
    return ids[used],index.reshape(tri.shape)
