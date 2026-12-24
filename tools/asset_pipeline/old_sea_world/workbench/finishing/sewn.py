"""F4 skin transfer for sewn-in lengths on a draped, residual-encoded surface.

A full attachment follows its physical anchor. The unsewn field still
belongs to the solver. All changes are ordinary glTF skin influences.
"""
import numpy as np


def stitch(actor, skin, rest, position, joints, weights, fastener, joint, prefix):
    """Map the attached part using four static offsets in the anchor frame.

    The stored vertex is a material residual, so a simple blend towards an
    existing joint would pin *all* seam points to one place. Reproduce each
    missing foot by its affine coordinates in a tetrahedron. The four helper
    nodes are rigid children; they have no animation and no runtime update.
    """
    from publish import append_controls, point
    if np.max(fastener) <= 0:
        return joints, weights
    first = append_controls(actor, prefix, joint, 4)
    anchor = actor.joint(joint)
    parent = actor.ibm[anchor].reshape(4,4).T
    shift = point(np.linalg.inv(rest),position)-skin
    active = fastener > 0.
    bottom = shift[active].min(0)-.001
    span = np.maximum(.001,(shift[active]-bottom).max(0))*3.03
    vertices = bottom + np.vstack([np.zeros(3),np.diag(span)])
    actor.ibm[first:first+4,12:15] += vertices @ parent[:3,:3].T
    v = (shift-bottom)/span
    v[~active] = 0.
    coords = np.column_stack((1.-v.sum(1),v))
    if coords.min() < -1e-6 or weights.shape[1] > 4: raise ValueError('缝份绑定尺寸不符')
    ids = np.broadcast_to(first+np.arange(4),(len(position),4))
    s = np.clip(fastener[:,None],0.,1.)
    w = np.hstack(((1.-s)*weights,s*coords))
    w /= w.sum(1,keepdims=True)
    return np.hstack((joints,ids)), w

def panels(vertices, faces, y):
    """Connected patches cut by a sizing plane, without spatial welding."""
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import connected_components
    inside = (vertices[:,1] < y)
    cut = faces[inside[faces].all(1)]
    v, w = cut.ravel(), np.roll(cut,1,axis=1).ravel()
    links = coo_matrix((np.ones_like(v),(v,w)),shape=(len(vertices),)*2)
    _, tags = connected_components(links, directed=False)
    return [np.flatnonzero(tags==k) for k in np.flatnonzero(np.bincount(tags)>2)]


def transfer(actor, item, influenced, source, target, rest, bend, delta, inverse, region):
    """Transfer just the isolated patches, with the same donor neighbourhood
    for weights and every corrective. Also recover the original fitted point
    in bind coordinates, or it will shift when the glTF is opened.
    """
    from scipy.spatial import cKDTree
    p,f,j,w = target
    skin, _, joints, weights, blend = source
    attributes = item['attributes']
    old = actor.array(attributes['POSITION'])
    weighted = np.zeros((len(p),rest.shape[0]))
    np.add.at(weighted,(np.arange(len(p))[:,None],j),w)
    for group, bone_ids in region:
        visit = np.isin(joints,bone_ids)
        keep = np.flatnonzero((weights*visit).sum(1)>.55)
        distance, neighbour = cKDTree(skin[keep]).query(p[group],k=6)
        close = keep[neighbour]
        ratio = 1./(distance**2+4.e-6)
        ratio /= ratio.sum(1,keepdims=True)
        row = np.zeros((len(group),rest.shape[0]))
        np.add.at(row,(np.arange(len(row))[:,None,None],joints[close]),weights[close]*ratio[:,:,None])
        row[:,~np.isin(np.arange(rest.shape[0]),bone_ids)] = 0.
        weighted[group] = row/row.sum(1,keepdims=True)
        delta[group] = np.einsum('ij,ijkd->ikd',ratio,blend[close])
    sub = np.flatnonzero(influenced)
    if not len(sub):
        return
    original = np.einsum('nk,nkij->nij',w[sub],rest[j[sub]])
    sel = np.argsort(-weighted[sub],axis=1,kind='stable')[:,:w.shape[1]]
    val = np.take_along_axis(weighted[sub],sel,axis=1)
    j[sub] = sel
    w[sub] = val/val.sum(1,keepdims=True)
    xf = np.einsum('nk,nkij->nij',w[sub],rest[j[sub]])
    n = actor.array(attributes['NORMAL'])
    face = np.einsum('nij,nj->ni',original[:,:3,:3],n[sub])
    pos, n[sub] = inverse(p[sub],face,xf)
    attributes['NORMAL'] = actor.put(n)
    old[sub] = pos - np.einsum('nkd,k->nd',delta[sub],bend)
    attributes['POSITION'] = actor.put(old,bounds=True)
    for i in range(j.shape[1]//4):
        attributes['JOINTS_'+str(i)] = actor.put(j[:,i*4:i*4+4],5123)
        attributes['WEIGHTS_'+str(i)] = actor.put(w[:,i*4:i*4+4])
    for i,t in enumerate(item['targets']):
        t['POSITION'] = actor.put(delta[:,i],bounds=True)
