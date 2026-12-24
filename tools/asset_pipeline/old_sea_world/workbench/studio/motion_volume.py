"""Bake the effect of a rigid, volume-preserving armature into a linear skin.

Only the export copy receives the derived morphs. No changes to the source rig,
the authored corrective fields or the set of deform bones. Fit to the actual
takes in this package, not to poses outside it.
"""

import numpy as np

from . import multires as mr

MAX_TARGETS = 24


def influences(body, sk):
    groups = {g.index: sk.i[g.name] for g in body.vertex_groups if g.name in sk.i}
    if not groups:
        raise ValueError("保持体积需要已绑定的网格")
    rows = []
    indices = []
    for vertex in body.data.vertices:
        pairs = sorted(
            (
                (p.weight, groups[p.group])
                for p in vertex.groups
                if p.group in groups and p.weight > 1.0e-7
            ),
            reverse=True,
        )
        if len(pairs) <= 1:
            continue
        if len(pairs) > 8:
            raise ValueError("保持体积需要每点至多八个权重，请先核对绑定")
        indices.append(vertex.index)
        rows.append(pairs)
    if not rows:
        raise ValueError("主体没有需要保持体积的混合权重")
    width = max(map(len, rows))
    pairs = np.asarray([row + [(0.0, 0)] * (width - len(row)) for row in rows], dtype="<f4")
    weights = pairs[:, :, 0]
    weights /= weights.sum(axis=1, keepdims=True)
    return np.asarray(indices), pairs[:, :, 1].astype(np.int32), weights


def dot(a, b):
    return np.einsum("ij,ij->i", a, b)


def transforms(sk, keys):
    """Return real + dual quaternion and 3x4 rest-to-pose matrix per joint."""
    result = np.empty((len(keys), len(sk.names), 20), dtype="<f4")
    inverse = [sk.r[n].inverted() for n in sk.names]
    for target, row in zip(result, keys):
        f = sk.frame(row)
        for i, n in enumerate(sk.names):
            q = (f.q[n] @ inverse[i]).normalized()
            shift = f.pos[n] - q @ sk.t[n]
            target[i, :4] = q.x, q.y, q.z, q.w
            mat = q.to_matrix()
            target[i, 8:].reshape(3, 4)[:, :3] = mat
            target[i, 11::4] = shift
        t = target[:, 11::4]
        target[:, 4:7] = 0.5 * (t * target[:, 3:4] + np.cross(t, target[:, :3]))
        target[:, 7] = -0.5 * dot(t, target[:, :3])
    return result


def offset(bones, ids, weights, source):
    """Solve the difference back into pre-skin coordinates, including screw translation."""
    blended = np.zeros((len(ids), 20), dtype="<f4")
    reference = bones[ids[:, 0], :4]
    for indices, values in zip(ids.T, weights.T):
        used = np.flatnonzero(values)
        row = bones[indices[used]] * values[used, None]
        flip = dot(row[:, :4], reference[used]) < 0.0
        row[flip, :8] *= -1
        blended[used] += row
    dq = blended[:, :8] / np.linalg.norm(blended[:, :4], axis=1, keepdims=True)
    v, w, d, e = dq[:, :3], dq[:, 3:4], dq[:, 4:7], dq[:, 7:8]
    spin = np.cross(v, source)
    target = source + 2.0 * (w * (spin + d) - e * v + np.cross(v, spin + d))
    skin = blended[:, 8:].reshape(-1, 3, 4)
    error = target - (np.einsum("ijk,ik->ij", skin[:, :, :3], source) + skin[:, :, 3])
    a, b, c = skin[:, :, 0], skin[:, :, 1], skin[:, :, 2]
    bc = np.cross(b, c)
    det = dot(a, bc)
    if not np.all(np.isfinite(det)) or np.min(det) < 0.02:
        raise ValueError("骨骼翻折使线性蒙皮不可逆，请查关节轴与权重。也可关闭体积补偿输出对照")
    return (
        np.column_stack((dot(error, bc), dot(error, np.cross(c, a)), dot(error, np.cross(a, b))))
        / det[:, None]
    )


def fit(body, sk, motion, factors, count):
    """Fit signed glTF targets on the temporal subspace of the supplied motions."""
    if not 1 <= count <= MAX_TARGETS:
        raise ValueError(f"体积补偿上限为 {MAX_TARGETS} 个")
    verts, links, weights = influences(body, sk)
    base = mr.points(body.data).astype("<f4")
    shapes = []
    for j in range(factors.shape[1]):
        attr = body.data.attributes[f"OS.Amend.{j}"]
        shapes.append(mr.get(attr.data, "vector", "<f4", 3)[verts])
    shapes = np.asarray(shapes)
    skin = transforms(sk, motion)
    n = len(skin)

    def collect(points):
        p0 = base[verts[points]]
        delta = np.empty((n, len(points), 3), dtype="<f4")
        ids, strength = links[points], weights[points]
        vectors = shapes[:, points] if len(shapes) else None
        for k, (poses, f) in enumerate(zip(skin, factors)):
            rest = p0
            if vectors is not None:
                rest = rest + np.einsum("ijk,i->jk", vectors, f)
            delta[k] = offset(poses, ids, strength, rest)
        return delta.reshape(n, -1)

    # Deterministic subsampling for the time basis only. Project every blended
    # vertex and check every frame below. Keep scratch arrays bounded.
    if n > 2048:
        raise ValueError("单次体积补偿支持最多 2048 个源帧，请分批交接")
    sample = np.linspace(0, len(verts) - 1, min(len(verts), 6144), dtype=int)
    sketch = collect(sample)
    gram = np.einsum("ik,jk->ij", sketch, sketch, optimize=True)
    values, axes = np.linalg.eigh(gram.astype(float))
    rank = min(count, int(np.sum(values > max(1.0e-11, 1.0e-7 * values[-1]))))
    if not rank:
        return [], np.zeros((n, 0), dtype="<f4"), dict(frames=n, rank=0)
    axes = axes[:, -rank:][:, ::-1].astype("<f4")
    # Choose a stable sign and use [-1,1] so the exposed weights are inspectable.
    scale = axes[np.argmax(np.abs(axes), axis=0), np.arange(rank)]
    channels = axes / scale
    del sketch, gram
    targets = np.zeros((rank, len(verts), 3), dtype="<f4")
    worst, rms = 0.0, 0.0
    affected = np.zeros(rank, dtype=int)
    chunk = max(1, (48 * 1024 * 1024) // (12 * n))
    for start in range(0, len(verts), chunk):
        where = slice(start, start + chunk)
        raw = collect(np.arange(start, min(len(verts), start + chunk)))
        coeff = np.einsum("ki,kj->ij", axes, raw, optimize=True) * scale[:, None]
        vectors = coeff.reshape(rank, -1, 3)
        # Drop very small, high-frequency terms to keep glTF sparse.
        used = np.einsum("ijk,ijk->ij", vectors, vectors) > (0.000015**2)
        vectors[~used] = 0
        affected += used.sum(axis=1)
        targets[:, where] = vectors
        raw -= np.einsum("ik,kj->ij", channels, coeff, optimize=True)
        residual = raw.reshape(-1, 3)
        squared = dot(residual, residual)
        worst = max(worst, float(np.max(squared)))
        rms += np.sum(squared, dtype=np.float64)
        del raw, residual
    if not np.isfinite(targets).all():
        raise ValueError("体积补偿包含无效数值")
    kept = np.flatnonzero(affected)
    if len(kept) and not body.data.shape_keys:
        body.shape_key_add(name="Basis", from_mix=False)
    entries = []
    for number, j in enumerate(kept, 1):
        diff = targets[j]
        target = body.shape_key_add(name=f"Volume_{number:02d}", from_mix=False)
        target.slider_min = -1.0
        points = base.copy()
        points[verts] += diff
        target.data.foreach_set("co", points.ravel())
        entries.append(
            dict(
                name=target.name,
                kind="volume",
                layer=f"保持体积 {number:02d}",
                points=int(affected[j]),
                range=[-1, 1],
            )
        )
    return (
        entries,
        channels[:, kept],
        dict(
            frames=n,
            rank=len(kept),
            blended_vertices=len(verts),
            temporal_sample_points=len(sample),
            max_bind_residual_mm=round(np.sqrt(worst) * 1000, 6),
            rms_bind_residual_mm=round(np.sqrt(rms / (len(verts) * n)) * 1000, 6),
        ),
    )
