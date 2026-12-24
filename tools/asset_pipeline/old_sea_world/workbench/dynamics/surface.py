"""Generate a physical mesh by contracting only *existing* paper edges.

The skin may use a completely different triangulation and several material
surfaces. All of them transfer through the same undeformed, sewn sheet.
"""
from dataclasses import dataclass
import heapq
import numpy as np
from scipy.spatial import cKDTree
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components, dijkstra
from fabric import length, topology, unit


@dataclass
class Sheet:
    source: np.ndarray
    faces: np.ndarray
    xyz: np.ndarray
    triangles: np.ndarray
    pin: np.ndarray
    grain: np.ndarray
    owner: np.ndarray
    samples: np.ndarray
    cut_area: np.ndarray | None = None

    def metric(self, allowance):
        """Recover cloth area hidden in fine pleats of a coarse control mesh.

        Deposit each cut triangle once via the sew map. Diffuse both measures
        along identical mesh edges to remove the noise of uneven clusters.
        This compares areas, not positions. It cannot prescribe a trajectory.
        """
        if self.cut_area is None or not 0 <= allowance <= 1:
            raise ValueError('缺少展开面积或还原量无效')
        a,b,c=self.xyz[self.triangles].transpose(1,0,2)
        area=.5*length(np.cross(b-a,c-a))
        surface=np.bincount(self.triangles.ravel(),np.repeat(area/3,3),minlength=len(self.xyz))
        cut=np.bincount(self.owner,self.cut_area,minlength=len(self.xyz))
        links,_=topology(self.triangles)
        i,j=np.vstack((links,links[:,::-1])).T
        n=len(surface)
        mass=np.column_stack((surface,cut))
        walk=coo_matrix((.5/np.bincount(j)[j],(i,j)),shape=(n,n)).tocsr()
        for _ in range(8):mass=.5*mass+walk@mass
        ratio=mass[:,1]/mass[:,0]
        ratio*=cut.sum()/surface.dot(ratio)
        return 1+allowance*(ratio-1)

    def refine(self, regions, metric, fixed):
        """Bisect long edges in fitted contact regions without moving the cloth.

        A point already attached to an original material triangle must follow
        a child of that triangle. Re-projecting in space can jump a fold.
        Retain the split tree for the embedding and interpolate areal density.
        """
        from dataclasses import replace
        fields=[]
        for site in regions:
            centre=np.array(site['center'],float)
            radii=np.broadcast_to(site['radii'],(3,))
            spacing=float(site['max_edge'])
            if (centre.shape!=(3,) or not np.isfinite([centre,radii]).all()
                    or not np.isfinite(spacing) or min(spacing,radii.min())<=0):
                raise ValueError('加密区需要有效的中心、范围与最大边长')
            fields.append((centre,radii,spacing))
        positions,tri=self.xyz,self.triangles
        # Retain boundary ids (including the original seam and fixed points).
        pin,grain=self.pin,self.grain
        anchors={i:args for i,*args in fixed}
        samples=self.samples
        levels=[]
        while True:
            edges,_=topology(tri)
            middle=positions[edges].mean(axis=1)
            span=length(positions[edges[:,0]]-positions[edges[:,1]])
            wanted=np.zeros(len(edges),bool)
            for centre,radii,interval in fields:
                wanted|=(length((middle-centre)/radii)<1.) & (span>interval)
            queue=np.flatnonzero(wanted)
            if not len(queue):break
            # Split across both incident faces, retaining edge orientation.
            # A matching lets the same contraction be applied to all feet.
            opposite=np.full(len(positions),-1,int)
            add=[]
            for i in queue[np.argsort(-span[queue],kind='stable')]:
                a,b=edges[i]
                if opposite[a]<0 and opposite[b]<0:
                    opposite[a]=b
                    opposite[b]=a
                    add.append((a,b))
            pairs=np.asarray(add)
            if len(positions)+len(pairs)>65535:
                raise ValueError('加密超出关节地址空间，请复查单位')
            ids=np.arange(len(positions),len(positions)+len(pairs))
            for (a,b),i in zip(pairs,ids):
                if a in anchors and anchors.get(b)==anchors[a]:
                    fixed.append((int(i),*anchors[a]))
                    anchors[i]=anchors[a]
            at=np.full_like(opposite,-1)
            at[pairs[:,0]]=at[pairs[:,1]]=ids
            levels.append((opposite,at,pairs))
            hit=opposite[tri]==np.roll(tri,-1,axis=1)
            rows=np.flatnonzero(hit.any(1))
            col=hit[rows].argmax(1)
            a,b,c=tri[rows[:,None],(col[:,None]+np.arange(3))%3].T
            h=at[a]
            tri=tri.copy()
            tri[rows]=np.column_stack((a,h,c))
            tri=np.vstack([tri,np.column_stack((h,b,c))])
            positions=np.vstack([positions,positions[pairs].mean(1)])
            pin=np.r_[pin,pin[pairs].mean(1)]
            grain=np.vstack([grain,grain[pairs].mean(1)])
            if metric is not None:metric=np.r_[metric,metric[pairs].mean(1)]
        if not levels:return self,metric
        base=self.embedding()
        def transfer(vertices):
            idx,w,dist=base(vertices)
            for opposite,at,pairs in levels:
                matches=opposite[idx]==np.roll(idx,-1,axis=1)
                rows=np.flatnonzero(matches.any(1))
                if not len(rows):continue
                i=matches[rows].argmax(1)
                j=(i+1)%3
                swap=w[rows,i]<w[rows,j]
                high=np.where(swap,j,i)
                low=np.where(swap,i,j)
                idx[rows,low]=at[idx[rows,low]]
                w[rows,high]-=w[rows,low]
                w[rows,low]*=2.
            order=np.argsort(-w,axis=1,kind='stable')
            return (np.take_along_axis(idx,order,axis=1),np.take_along_axis(w,order,axis=1),dist)
        idx,weights,_=transfer(self.source)
        owner=idx[:,0]
        # Material representatives remain on the original F2 chart.
        for _,__,pairs in levels:
            samples=np.r_[samples,samples[pairs[:,0]]]
        order=np.lexsort((np.arange(len(owner)),-weights[:,0],owner))
        central=order[np.r_[True,np.diff(owner[order])!=0]]
        samples[owner[central]]=central
        result=replace(self,xyz=positions,triangles=tri,pin=pin,grain=grain,
                       owner=owner,samples=samples)
        result.project_children=transfer
        return result,metric

    def embedding(self):
        """Project to a face in the original material neighbourhood.

        Rigid skinning of a folded surface puts the same vertex through
        several, different, rotations about different centres. Instead, carry
        the foot by barycentric interpolation and rotate only the residual.
        The three offsets fit in an ordinary glTF skin (see map_sheet).
        """
        if hasattr(self,'project_children'):return self.project_children
        from trimesh.triangles import closest_point
        tri=self.xyz[self.triangles]
        tree=cKDTree(self.source)
        centers=cKDTree(tri.mean(axis=1))
        # A fold or slit can bring unrelated chart points within a few mm.
        # Travel in the welded one-ring of the closest material sample.
        ring=[{i} for i in range(len(self.xyz))]
        for a,b,c in self.triangles:
            for p in (a,b,c):ring[p].update((a,b,c))
        row=np.repeat(np.arange(len(ring)),[len(r) for r in ring])
        col=np.concatenate([np.fromiter(r,int) for r in ring])
        linked=coo_matrix((np.ones(len(row),bool),(row,col)),shape=(len(ring),)*2).tocsr()
        stars=[[] for _ in self.xyz]
        for f,t in enumerate(self.triangles):
            for q in t:stars[q].append(f)
        first=np.array([v[0] for v in stars])
        k=min(len(tri),14)
        def sample(p):
            dist,seed=tree.query(p)
            owners=self.owner[seed]
            _,indices=centers.query(p,k=k)
            indices=np.column_stack((indices.reshape(len(p),k),first[owners]))
            f=self.triangles[indices]
            ok=linked[np.repeat(owners,3*(k+1)),f.ravel()].A1.reshape(f.shape).sum(axis=2)>=2
            offset=(np.repeat(p,k+1,axis=0)-closest_point(
                tri[indices.ravel()],np.repeat(p,k+1,axis=0))).reshape(len(p),k+1,3)
            cost=np.where(ok,np.sum(offset*offset,axis=2),np.inf)
            i=np.arange(len(p)); j=cost.argmin(axis=1)
            face=indices[i,j]
            a,b,c=tri[face].transpose(1,0,2)
            r=p-offset[i,j]-a
            u,v=b-a,c-a
            n=np.cross(u,v)
            den=np.sum(n*n,1)
            if np.any(den<=1.e-20):
                raise ValueError('受力面退化，请减小间距或重新布线')
            s=np.sum(np.cross(r,v)*n,axis=1)/den
            t=np.sum(np.cross(u,r)*n,axis=1)/den
            weights=np.maximum(0,np.column_stack((1-s-t,s,t)))
            weights/=weights.sum(axis=1)[:,None]
            order=np.argsort(-weights,axis=1,kind='stable')
            ids=np.take_along_axis(self.triangles[face],order,axis=1)
            return ids, np.take_along_axis(weights,order,axis=1), dist
        def weights(p):
            batches=[sample(p[i:i+4096]) for i in range(0,len(p),4096)]
            return tuple(np.concatenate(group) for group in zip(*batches))
        return weights

    def _stencil(self, falloff, k):
        # From each fine point search along the original surface for its
        # nearest surviving control vertices. Avoid influence across slits.
        links, _ = topology(self.faces)
        d = length(self.source[links[:,0]]-self.source[links[:,1]])
        graph = coo_matrix((d,links.T),shape=(len(self.source),)*2).tocsr()
        n = len(self.source)
        which = np.empty((n,k), np.int32)
        cost = np.full((n,k),np.inf)
        which.fill(0)
        for start in range(0,len(self.samples),64):
            dst = dijkstra(graph, directed=False, indices=self.samples[start:start+64],
                           limit=falloff*4).T
            selection = np.hstack((cost, dst))
            rows = np.argpartition(selection,k-1,axis=1)[:,:k]
            cost = np.take_along_axis(selection,rows,axis=1)
            which = np.where(rows<k, np.take_along_axis(which,rows%k,axis=1), start+rows-k)
        return which,cost

    def map_skin(self, falloff, count=8):
        if len(self.xyz)<3:
            raise ValueError('支撑面过小')
        ids, dist = self._stencil(falloff,count)
        xyz = self.xyz
        tree = cKDTree(self.source)
        # Use three nearby samples for smooth weights across a dense game
        # mesh, with a local geodesic neighbourhood picked by the closest one.
        def weights(vertices):
            offset, near = tree.query(vertices,k=3)
            index = near[:,0]
            control = ids[index]
            d = dist[index]
            euclidean = length(xyz[control]-vertices[:,None])
            cost = np.maximum(euclidean, d-offset[:,0,None]-falloff*.35)
            mass = np.exp(-np.square(cost/falloff))
            invalid = mass.sum(1)<1.e-10
            if invalid.any():
                control[invalid,0]=self.owner[index[invalid]]
                mass[invalid,0]=1
            mass /= mass.sum(1)[:,None]
            order = np.argsort(-mass,axis=1,kind='stable')
            return (np.take_along_axis(control,order,axis=1),
                    np.take_along_axis(mass,order,axis=1),offset[:,0])
        return weights


def simplify(positions, faces, pins, grain, spacing, detail=0.):
    """Short edge contraction on the welded manifold with boundary link tests."""
    src = np.ascontiguousarray(positions, float)
    f = np.asarray(faces, np.int32)
    anchor = np.array(pins, float)
    if len(anchor)!=len(src) or len(grain)!=len(src) or not np.isfinite(src).all():
        raise ValueError('落布点、挂点与纸样不完整')
    lines, _ = topology(f)
    ring = [set() for _ in src]
    for i,j in lines.tolist():
        ring[i].add(j);ring[j].add(i)
    raw = np.sort(f[:,[0,1,1,2,2,0]].reshape(-1,2),axis=1)
    unique, frequency = np.unique(raw, axis=0, return_counts=True)
    rim = [set() for _ in src]
    for i,j in unique[frequency==1].tolist():
        rim[i].add(j);rim[j].add(i)
    xyz = src.copy()
    n = len(xyz)
    representative = list(range(n))
    size = [1]*n
    revision = [0]*n
    # A Euclidean collapse can silently remove a great deal of material
    # across a folded edge. Integrate tangent-plane quadrics on the real
    # fitted surface. A fold may simplify along the crease much more
    # freely than across it. Store only the symmetric coefficients.
    if detail<0:raise ValueError('折面采样权重不能为负')
    if detail:
        a,b,c=src[f].transpose(1,0,2)
        normal=unit(np.cross(b-a,c-a))
        planes=np.column_stack((normal,-np.sum(a*normal,1)))
        quadrics=np.zeros((n,4,4))
        for column in f.T:
            np.add.at(quadrics,column,planes[:,:,None]*planes[:,None,:])
        count=np.bincount(f.ravel()).tolist()
        metric=quadrics[:,[0,1,2,0,0,1],[0,1,2,1,2,2]].tolist()
        def penalty(i,j,x,y,z):
            a,b,c,d,e,f=metric[i]
            l,m,n,o,p,q=metric[j]
            v=(x*x*(a+l)+y*y*(b+m)+z*z*(c+n)+
               2*(x*y*(d+o)+x*z*(e+p)+y*z*(f+q)))
            return detail*v/(count[i]+count[j])
    def dist(a,b):
        x = xyz[a,0]-xyz[b,0]
        y = xyz[a,1]-xyz[b,1]
        z = xyz[a,2]-xyz[b,2]
        d=x*x+y*y+z*z
        return d+penalty(a,b,x,y,z) if detail else d
    queue = [(dist(i,j) if detail else d,i,j,0,0) for (i,j),d in zip(lines.tolist(),np.sum((src[lines[:,0]]-src[lines[:,1]])**2,axis=1))]
    heapq.heapify(queue)
    threshold = spacing**2
    while queue and queue[0][0]<threshold:
        _,i,j,a,b = heapq.heappop(queue)
        if revision[i]!=a or revision[j]!=b or not ring[j] or not ring[i]:
            continue
        if rim[i] and rim[j] and j not in rim[i]:
            continue
        boundary = j in rim[i]
        if len(ring[i]&ring[j])!=(1 if boundary else 2):
            continue
        if boundary and (rim[i]&rim[j]):
            continue
        if (bool(rim[j]),anchor[j],size[j])>(bool(rim[i]),anchor[i],size[i]):
            i,j = j,i
        # Do not pull a pinned or finished rim into the interior.
        if bool(rim[i])==bool(rim[j]) and (anchor[i]>.5)==(anchor[j]>.5):
            xyz[i]=(xyz[i]*size[i]+xyz[j]*size[j])/(size[i]+size[j])
        elif anchor[j]>.5 and anchor[i]<=.5:
            continue
        if detail:
            quadrics[i]+=quadrics[j]
            metric[i]=[v+w for v,w in zip(metric[i],metric[j])]
            count[i]+=count[j]
        anchor[i]=max(anchor[i],anchor[j])
        size[i]+=size[j]
        revision[i]+=1;revision[j]+=1
        ring[i].update(ring[j])
        ring[i].discard(j);ring[i].discard(i)
        for k in ring[j]:
            ring[k].discard(j)
            if k!=i:ring[k].add(i)
        ring[j].clear()
        if boundary:
            rim[i].discard(j)
            for k in rim[j]:
                if k!=i:
                    rim[k].discard(j);rim[k].add(i);rim[i].add(k)
            rim[j].clear()
        representative[j]=i
        for k in ring[i]:
            d=dist(i,k)
            if d<threshold:
                heapq.heappush(queue,(d,i,k,revision[i],revision[k]))
    for j in range(n):
        while representative[j]!=representative[representative[j]]:
            representative[j]=representative[representative[j]]
    surviving,owner = np.unique(representative,return_inverse=True)
    triangles = owner[f]
    triangles = triangles[(triangles[:,0]!=triangles[:,1]) &
                          (triangles[:,0]!=triangles[:,2]) &
                          (triangles[:,1]!=triangles[:,2])]
    links,_=topology(triangles)
    if len(np.unique(triangles))!=len(surviving):
        raise ValueError('存在孤点，请缩小采样间隔')
    old = coo_matrix((np.ones(len(lines)),lines.T),shape=(n,n))
    new = coo_matrix((np.ones(len(links)),links.T),shape=(len(surviving),)*2)
    if connected_components(old,directed=False,return_labels=False)!=connected_components(new,directed=False,return_labels=False):
        raise ValueError('简化改变了独立裁片数量')
    controls = xyz[surviving]
    if detail:
        # A bounded projection recovers the peaks lost by taking centroids.
        q=quadrics[surviving]
        a=q[:,:3,:3]
        v=-q[:,:3,3]-np.einsum('nij,nj->ni',a,controls)
        reg=np.asarray(count)[surviving,None,None]*.12
        dx=np.linalg.solve(a+np.eye(3)*reg,v[:,:,None])[:,:,0]
        radius=np.minimum(1.,spacing*.2/np.maximum(1.e-10,length(dx)))
        radius[anchor[surviving]>.5]=0.
        controls+=dx*radius[:,None]
    order = np.lexsort((np.arange(n),length(src-controls[owner]),owner))
    central = order[np.r_[True,np.diff(owner[order])!=0]]
    return Sheet(src,f,controls,triangles,anchor[surviving],np.asarray(grain)[central],owner,central)


def paper(source, spacing, formed=None, *, detail=0.):
    """Adapt the existing F2 archive, in mm, and optional F3 roll-out, in m."""
    with np.load(source,allow_pickle=False) as f:
        m=f['mapping']
        ids=np.unique(m,return_index=True)[1]
        xyz=f['xyz'][:,[0,2,1]]*.001
        grain=f['flat'][ids]*.001
        if formed:
            with np.load(formed,allow_pickle=False) as pack:
                if len(pack['cut_points'])!=len(m):
                    raise ValueError('立体裁片和母纸样不配对')
                xyz=pack['cut_points'][ids]
                grain=pack['grain'][ids]
        sheet=simplify(xyz,f['tri'],f['pins'],grain,spacing,detail)
        if 'faces' in f:
            triangles=f['faces']
            u,v,w=(f['flat']*.001)[triangles].transpose(1,0,2)
            x=v-u
            y=w-u
            area=.5*abs(x[:,0]*y[:,1]-x[:,1]*y[:,0])
            sheet.cut_area=np.bincount(m[triangles.ravel()],np.repeat(area/3,3),minlength=len(xyz))
        return sheet

def measure(sheet, render, quantile):
    """Signed relief of finished folds relative to the current support mesh.

    Area outside the lateral edge is not thickness. Only the normal component
    contributes to the two contact sides. No offset is applied at rest.
    """
    from trimesh.triangles import closest_point
    if not .5<=quantile<=1:raise ValueError('褶面覆盖分位须在 0.5–1 内')
    tri=sheet.xyz[sheet.triangles]
    center=tri.mean(1)
    normals=unit(np.cross(tri[:,1]-tri[:,0],tri[:,2]-tri[:,0]))
    tree=cKDTree(center)
    local=cKDTree(sheet.source)
    bins=[[] for _ in sheet.xyz]
    support,coeff,relief=[],[],[]
    for start in range(0,len(render),8000):
        p=render[start:start+8000]
        k=min(8,len(center))
        _,index=tree.query(p,k=k)
        index=index.reshape(-1,k)
        offsets=(np.repeat(p,k,axis=0)-closest_point(
            tri[index.ravel()],np.repeat(p,k,axis=0))).reshape(len(p),k,3)
        nearest=length(offsets).argmin(axis=1)
        i=np.arange(len(p))
        h=np.sum(offsets[i,nearest]*normals[index[i,nearest]],axis=1)
        # Barycentric support on the chosen material triangle.
        cell=index[i,nearest]
        u,v,w=tri[cell].transpose(1,0,2)
        off=p-offsets[i,nearest]-u
        l,r=v-u,w-u
        z=np.cross(l,r)
        den=np.maximum(1.e-16,np.sum(z*z,axis=1))
        b=np.sum(np.cross(off,r)*z,axis=1)/den
        c=np.sum(np.cross(l,off)*z,axis=1)/den
        support.append(sheet.triangles[cell])
        coeff.append(np.maximum(0,np.column_stack([1-b-c,b,c])))
        relief.append(h)
        # Gather only the connected neighbourhood of the closest original
        # material point. The cap is the measured local absolute residual.
        _,which=local.query(p)
        for j,t in zip(sheet.owner[which],h):
            bins[j].append(t)
    values=np.zeros((len(bins),2))
    for j,dist in enumerate(bins):
        if dist:
            lo,hi=np.quantile(dist,[1-quantile,quantile])
            values[j]=[max(0,hi),max(0,-lo)]
    # A point lying near the middle of a face draws clearance from all
    # three corners. Project missing coverage onto those same three weights.
    face=np.concatenate(support)
    bary=np.concatenate(coeff)
    height=np.concatenate(relief)
    den=np.maximum(1.e-7,np.sum(bary*bary,axis=1))
    for side in range(2):
        desired=np.maximum(0,height if side==0 else -height)
        bound=np.zeros(len(values))
        np.maximum.at(bound,face.ravel(),np.repeat(desired,3))
        for _ in range(2):
            lack=np.maximum(0,desired-np.sum(values[face,side]*bary,axis=1))
            correction=np.zeros(len(values))
            np.maximum.at(correction,face.ravel(),(bary*(lack/den)[:,None]).ravel())
            values[:,side]+=np.minimum(correction,np.maximum(0,bound-values[:,side]))
    return values
