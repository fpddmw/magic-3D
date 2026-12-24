"""Bridge two explicit neck loops and carry Multires by original face and patch coordinates.

The map is built on two temporary meshes with LINEAR, per-face UVs. The source's own UVs
are not used as addresses: overlaps, islands and coincident positions cannot swap hands.
"""

from collections import defaultdict
from contextlib import contextmanager
from pathlib import Path

import bpy
import numpy as np

from . import body, history
from . import multires as mr
from .form import SOURCE, encode, weights_digest
from .model import stable
from .rig import TARGET
from .surface import MM, bounded, fade, triple


def edges(row):
    return zip(row, (*row[1:], row[0]))


def edge(i, j):
    return (i, j) if i < j else (j, i)


class Section:
    def __init__(self, mesh):
        self.mesh = mesh
        self.xyz = mr.points(mesh) * MM
        self.faces = [tuple(p.vertices) for p in mesh.polygons]
        self.neighbours = defaultdict(list)
        for i, row in enumerate(self.faces):
            for a, b in edges(row):
                self.neighbours[edge(a, b)].append(i)

    def keep(self, ring, upper=False):
        """Cut only on an existing edge loop. Require exactly one contiguous retained section."""
        barriers = {edge(i, j) for i, j in edges(ring)}
        if (
            len(set(ring)) != len(ring)
            or len(ring) < 3
            or any(
                i < 0 or i >= len(self.xyz) or not isinstance(i, (int, np.integer)) for i in ring
            )
        ):
            raise ValueError("接口需要一条无重复点的闭环")
        if any(len(self.neighbours[e]) not in (1, 2) for e in barriers):
            raise ValueError("接口未闭合、含非流形边或包含不相邻点")
        seed = (max if upper else min)(
            range(len(self.faces)), key=lambda i: self.xyz[self.faces[i][0], 2]
        )
        keep = set()
        todo = [seed]
        while todo:
            i = todo.pop()
            if i in keep:
                continue
            keep.add(i)
            for a, b in edges(self.faces[i]):
                k = edge(a, b)
                if k not in barriers:
                    todo.extend(j for j in self.neighbours[k] if j not in keep)
        boundary = {}
        for i in keep:
            for a, b in edges(self.faces[i]):
                if edge(a, b) in barriers:
                    if a in boundary:
                        raise ValueError("接口交叉，不能沿该环分离")
                    boundary[a] = b
        if set(boundary) != set(ring) or set(boundary.values()) != set(ring):
            raise ValueError("未分出连续颈环，检查上下方向和点号")
        if boundary[ring[0]] != ring[1]:
            ring = list(reversed(ring))
        self.ring = list(ring)
        self.selected = np.array(sorted(keep), dtype="<i4")
        self.used = np.unique(
            np.fromiter((i for f in self.selected for i in self.faces[f]), dtype="<i4")
        )
        self.corners = np.fromiter(
            (i for f in self.selected for i in self.mesh.polygons[f].loop_indices), dtype="<i4"
        )
        return self

    def find(self, height, upper=False):
        """Find a whole edge loop near a horizontal cut, or fail without changing the source."""
        incident = set()
        for i, row in enumerate(self.faces):
            zz = self.xyz[list(row), 2]
            if (zz.min() >= height) if upper else (zz.max() <= height):
                incident.add(i)
        graph = defaultdict(set)
        for (a, b), faces in self.neighbours.items():
            if len(faces) == 2 and sum(k in incident for k in faces) == 1:
                graph[a].add(b)
                graph[b].add(a)
        choices = []
        while graph:
            i = min(graph)
            loop = []
            queue = [i]
            cluster = {}
            while queue:
                j = queue.pop()
                if j in graph:
                    cluster[j] = graph.pop(j)
                    queue.extend(cluster[j])
            if not all(len(adj) == 2 for adj in cluster.values()):
                continue
            while i not in loop:
                loop.append(i)
                i = min(cluster[i] - set(loop[-2:-1]))
            if i != loop[0] or len(loop) != len(cluster):
                continue
            p = self.xyz[loop]
            # Prefer the central cross-section, never an arm passing the cut plane.
            choices.append((np.linalg.norm(p.mean(0)[:2]), loop))
        if not choices:
            raise ValueError("该高度没有独立边环，请指定闭合点序")
        return self.keep(min(choices)[1], upper)

    def flow(self, height, upper=False, centre=None, band=30.0):
        """Shortest edge loop winding once about the neck axis, biased toward tangent flow."""
        import heapq

        if centre is None:
            self.find(height, upper)
            centre = self.xyz[self.ring, :2].mean(0)
        p = self.xyz[:, :2] - np.array(centre)
        angle = np.arctan2(p[:, 1], p[:, 0])
        delta = self.xyz[:, 2] - height
        graph = defaultdict(list)
        for a, b in self.neighbours:
            if abs(delta[a]) > band or abs(delta[b]) > band:
                continue
            span = self.xyz[b] - self.xyz[a]
            length = np.linalg.norm(span)
            if length <= 1e-6:
                continue
            k = int(np.rint((angle[a] - angle[b]) / (2 * np.pi)))
            advance = angle[b] - angle[a] + k * 2 * np.pi
            price = length * (
                1 + 0.6 * ((delta[a] + delta[b]) / band) ** 2 + 0.45 * (span[2] / length) ** 2
            )
            if advance >= -0.035:
                graph[a].append((b, k, price, span / length))
            if advance <= 0.035:
                graph[b].append((a, -k, price, -span / length))
        starts = sorted(
            (v for v in graph if p[v, 1] < 0), key=lambda v: abs(p[v, 0]) + abs(delta[v])
        )
        best = (np.inf, None)
        for start in starts[:8]:
            costs = {(start, 0): 0.0}
            back = {}
            directions = {}
            heap = [(0.0, start, 0)]
            while heap:
                d, i, w = heapq.heappop(heap)
                if d > costs[i, w] or d >= best[0]:
                    continue
                if i == start and w == 1:
                    loop = []
                    key = (i, w)
                    while key in back:
                        key = back[key]
                        loop.append(key[0])
                    if len(set(loop)) == len(loop):
                        best = (d, loop)
                    break
                for j, k, span, direction in graph[i]:
                    z = w + k
                    if z not in (0, 1):
                        continue
                    turn = 1.0 - direction @ directions.get((i, w), direction)
                    new = d + span * (1.0 + 1.25 * turn)
                    if new < costs.get((j, z), np.inf):
                        back[j, z] = (i, w)
                        directions[j, z] = direction
                        costs[j, z] = new
                        heapq.heappush(heap, (new, j, z))
        if best[1] is None:
            raise ValueError("此处未找到沿布线闭合的颈环，请明确指定环")
        return self.keep(best[1], upper)

    def select(self, spec, upper):
        if "ring" in spec:
            if spec.get("topology") != mr.topology(self.mesh):
                raise ValueError("显式颈环所属点序不同")
            return self.keep(spec["ring"], upper)
        if "height_mm" in spec:
            return self.flow(
                float(spec["height_mm"]),
                upper,
                spec.get("centre_mm"),
                bounded(spec.get("band_mm", 30), 2.0, 120.0, "band_mm"),
            )
        raise ValueError("需要 height_mm 或带来源点序的 ring")


def bridge(p, q):
    """Cyclic, order-preserving shortest strip, only count-difference triangles allowed."""
    n, m = len(p), len(q)

    # Estimate orientation and origin before solving the unequal-length strip.
    def normal(x):
        return np.cross(x - x.mean(0), np.roll(x, -1, axis=0) - x.mean(0)).sum(0)

    if normal(p) @ normal(q) <= 0:
        raise ValueError("两个接口朝向相反，检查接入网格法线")
    p = np.vstack((p, p[0]))
    step = min(
        np.linalg.norm(np.diff(p, axis=0), axis=1).mean(),
        np.linalg.norm(q - np.roll(q, 1, axis=0), axis=1).mean(),
    )
    if not step > 0:
        raise ValueError("接口周长为零")
    # Each end must be connected at least once. Only admissible |n-m| diagonals are visited.
    best = (float("inf"), None)
    for shift in range(m):
        r = q[(np.arange(m + 1) + shift) % m]
        cost = np.linalg.norm(p[:, None, :] - r, axis=2) ** 2
        costs = {(0, 0): 0.0}
        prev = {}
        for i in range(n + 1):
            for j in range(max(0, i + min(0, m - n)), min(m, i + max(0, m - n)) + 1):
                if i == j == 0:
                    continue
                moves = [(i - 1, j - 1), (i - 1, j) if n > m else (i, j - 1)]
                score = float("inf")
                last = None
                for a, b in moves:
                    if (a, b) not in costs:
                        continue
                    # Penalise a doubled triangle or a folded connection.
                    dv = (p[i] - r[j]) - (p[a] - r[b])
                    candidate = costs[a, b] + cost[i, j] + float(dv @ dv) * 0.42
                    if candidate < score:
                        last, score = (a, b), candidate
                if last is not None:
                    costs[i, j] = score
                    prev[i, j] = last
        if costs[n, m] >= best[0]:
            continue
        idx = (n, m)
        strip = []
        while idx != (0, 0):
            i, j = idx
            a, b = prev[idx]
            corners = [i % n, a % n, n + (b + shift) % m, n + (j + shift) % m]
            strip.append(list(dict.fromkeys(corners)))
            idx = (a, b)
        best = costs[n, m], strip[::-1]
    return best[1]


def transition(p, rows, ids, strip, radius, passes):
    """A middle row resolves long spans. Diffusion dies out at the two retained surfaces."""
    n = len(p)
    first = []
    for i, raw in enumerate(strip):
        a = [v for v in raw if v <= int(ids[0].max())]
        b = [v for v in raw if v > int(ids[0].max())]
        mid, next_mid = n + i, n + (i + 1) % len(strip)
        rows.append([*a, mid, next_mid])
        rows.append([next_mid, mid, *b])
        first.append((p[a[-1]] + p[b[0]]) * 0.5)
    p = np.vstack((p, first))
    band = np.r_[*ids, np.arange(n, len(p))].astype(int)
    pairs = np.unique(np.array([edge(i, j) for row in rows for i, j in edges(row)]), axis=0)
    a, b = np.concatenate((pairs, pairs[:, ::-1])).T
    length = np.linalg.norm(p[a] - p[b], axis=1)
    distance = np.full(len(p), np.inf)
    distance[band] = 0.0
    while True:
        prev = distance.copy()
        np.minimum.at(distance, a, prev[b] + length)
        distance[distance > radius] = np.inf
        if np.array_equal(distance, prev):
            break
    src, dst = b[distance[a] < radius], a[distance[a] < radius]
    initial = p.copy()
    # Weight by the original spacing. Isolated short edges must not dominate a long bridge.
    w = 1.0 / np.maximum(np.linalg.norm(p[src] - p[dst], axis=1), 2.0)
    factor = (
        0.56
        * fade(1.0 - distance / radius)
        / np.maximum(np.bincount(dst, w, minlength=len(p)), 1e-6)
    )
    for _ in range(passes):
        delta = (p[src] - p[dst]) * w[:, None]
        p += factor[:, None] * np.column_stack(
            [np.bincount(dst, v, minlength=len(p)) for v in delta.T]
        )
    lift = np.linalg.norm(p - initial, axis=1)
    return p, {
        "rows": 2,
        "passes": passes,
        "band_mm": radius,
        "moved": int((lift[:n] > 1e-7).sum()),
        "peak_mm": float(lift.max()),
        "new_points": len(first),
    }


def layout(base, top, gap, shift, scale, blend=0.0, passes=10):
    pa, pb = base.xyz[base.ring], top.xyz[top.ring]
    offset = pa.mean(0) + triple(shift) + np.array([0.0, 0.0, gap]) - pb.mean(0) * scale
    dst = top.xyz * scale + offset
    body_ids = np.full(len(base.xyz), -1, dtype="<i4")
    head_ids = np.full(len(top.xyz), -1, dtype="<i4")
    body_ids[base.used] = np.arange(len(base.used))
    head_ids[top.used] = np.arange(len(top.used)) + len(base.used)
    p = np.vstack((base.xyz[base.used], dst[top.used]))
    ids = np.r_[body_ids[base.ring], head_ids[top.ring[::-1]]]
    strip = bridge(pa, dst[top.ring[::-1]])
    rows = [
        tuple(mapped[list(section.faces[i])])
        for section, mapped in ((base, body_ids), (top, head_ids))
        for i in section.selected
    ]
    first = len(rows)
    patch = [ids[corners].tolist() for corners in strip]
    detail = {"rows": 1, "band_mm": 0.0, "new_points": 0}
    if blend:
        p, detail = transition(
            p, rows, (body_ids[base.ring], head_ids[top.ring[::-1]]), patch, blend, passes
        )
    else:
        rows.extend(patch)
    for row in rows[first:]:
        points = p[row]
        centre = points.mean(0)
        rad = centre - (p[ids].mean(0))
        rad[2] = 0
        # Forward in mm is -Y in Blender, hence the sign.
        normals = np.cross(np.roll(points, -1, axis=0) - centre, points - centre)
        if (normals @ rad <= 0).any():
            raise ValueError("接环含翻折，增大垂直留距或重新选环")
    return p, rows, ids, offset, detail


def addresses(obj, face_ids, taper=None):
    """One key per original-face corner of the subdivided mesh, independent of point order."""
    with mr.rest_copy(obj) as tmp:
        mesh = tmp.data
        marker = mesh.attributes.new("OS.Patch", "INT", "FACE")
        marker.data.foreach_set("value", np.ascontiguousarray(face_ids, dtype="<i4"))
        face_name = marker.name
        if taper is not None:
            influence = mesh.attributes.new("OS.Taper", "FLOAT", "POINT")
            influence.data.foreach_set("value", np.ascontiguousarray(taper, dtype="<f4"))
            influence_name = influence.name
        uv = mesh.uv_layers.new(name="OS.Patch.UV", do_init=False)
        uv_name = uv.name
        patch = np.array([[0.0, 0.0], [1.0, 0.0], [1.0, 1.0], [0.0, 1.0]], dtype="<f4")
        rows = mr.get(mesh.polygons, "loop_total", "<i4")
        idx = np.arange(len(mesh.loops)) - np.repeat(
            mr.get(mesh.polygons, "loop_start", "<i4"), rows
        )
        coords = patch[idx]
        coords[np.repeat(rows == 3, rows) & (idx == 2)] = [0.0, 1.0]
        uv.data.foreach_set("uv", coords.ravel())
        mesh.update()
        mr.grids(tmp).uv_smooth = "NONE"
        with mr.evaluated(tmp) as hi:
            parents = mr.get(hi.attributes[face_name].data, "value", "<i4")
            st = mr.get(hi.uv_layers[uv_name].data, "uv", "<f4", 2)
            uvkey = np.rint(st * 4095).astype(np.int64)
            codes = (
                (np.repeat(parents.astype(np.int64), 4) << 24) + (uvkey[:, 0] << 12) + uvkey[:, 1]
            )
            ids = mr.get(hi.loops, "vertex_index", "<i4")
            strength = (
                mr.get(hi.attributes[influence_name].data, "value", "<f4")
                if taper is not None
                else None
            )
    return codes, ids, strength


def lookup(source, keys, corners, count, first):
    source_keys, source_ids, _ = addresses(source, np.arange(len(source.data.polygons)) + first)
    index = np.argsort(source_keys)
    sorted_keys = source_keys[index]
    if (np.diff(sorted_keys) == 0).any():
        dup = np.flatnonzero(np.diff(sorted_keys) == 0)
        if not np.array_equal(source_ids[index[dup]], source_ids[index[dup + 1]]):
            raise ValueError("同一面内的地址重复，中止高层转移")
    selected = (keys >= first << 24) & (keys < (first + len(source.data.polygons)) << 24)
    chosen = keys[selected]
    slot = np.searchsorted(sorted_keys, chosen)
    if (slot >= len(index)).any() or not np.array_equal(sorted_keys[slot], chosen):
        raise ValueError("存在没有来源的原面内坐标")
    src = source_ids[index[slot]]
    target = corners[selected]
    result = np.full(count, -1, dtype="<i4")
    result[target] = src
    if not np.array_equal(result[target], src):
        raise ValueError("交界点有多个来源")
    return result


def transfer(out, sources, ring, strip, fade_mm):
    depth = mr.level(out)
    plain, _ = mr.difference(out)
    shape = plain.copy()
    surf = mr.WorkingSurface(out.data)
    d = surf.distance(ring, fade_mm * 1.5)
    amount = fade((d - 0.16 * fade_mm) / fade_mm)
    starts = [0, len(sources[0][0].data.polygons)]
    ids = np.concatenate(
        [section.selected + starts[k] for k, (_, section, _) in enumerate(sources)]
        + [np.full(strip, -1, dtype="<i4")]
    )
    keys, corner, strength = addresses(out, ids, amount)
    strength = np.clip(strength, 0, 1)
    strength[strength < 1e-5] = 0.0
    strength[strength > 0.99999] = 1.0
    maps = {"amount": strength}
    reports = []
    for i, (obj, section, scale) in enumerate(sources):
        if not mr.level(obj):
            reports.append({"levels": 0})
            continue
        if mr.level(obj) != depth:
            raise ValueError("两边已有的雕刻层级数不同，不降级覆盖")
        original, detail = mr.difference(obj)
        index = lookup(obj, keys, corner, len(shape), starts[i])
        valid = np.flatnonzero(index >= 0)
        v = index[valid]
        if len(np.unique(v)) != len(valid):
            raise ValueError("发现多对一的高层对应")
        delta = detail[v] * scale
        shape[valid] += delta * strength[valid, None]
        maps["body" if i == 0 else "head"] = index
        unchanged = valid[strength[valid] > 0.99999]
        record = {
            "levels": depth,
            "mapped": len(valid),
            "full": len(unchanged),
            "taper": int(np.count_nonzero((strength[valid] > 0) & (strength[valid] < 1))),
            "peak_mm": float(np.linalg.norm(delta, axis=1).max()),
        }
        if i == 0 and len(unchanged):
            record["plain_shift_mm"] = float(
                np.linalg.norm(plain[unchanged] - original[index[unchanged]], axis=1).max()
            )
        reports.append(record)
    maps["ring"] = ring
    err = mr.reshape(out, shape)
    return maps, {
        "regions": reports,
        "error_mm": err,
        "bridge_faces": strip,
        "bridge_interior": len(np.unique(corner[keys < 0])) - len(ring) * (2**depth),
    }


def attributes(out, base, top, strip, slot):
    """Preserve original UV islands, mask and Face Sets. Mark the bridge as a new island."""
    a, b = base.mesh, top.mesh
    if len(a.materials):
        for m in a.materials:
            out.materials.append(m)
        materials = np.r_[
            mr.get(a.polygons, "material_index", "<i4")[base.selected],
            np.full(len(top.selected) + strip, slot, dtype="<i4"),
        ]
        out.polygons.foreach_set("material_index", materials)
    out.polygons.foreach_set("use_smooth", np.ones(len(out.polygons), dtype=bool))
    for i, src in enumerate(a.uv_layers):
        layer = out.uv_layers.new(name=src.name, do_init=False)
        uv = np.zeros((len(out.loops), 2), dtype="<f4")
        k = len(base.corners)
        uv[:k] = mr.get(src.data, "uv", "<f4", 2)[base.corners]
        donor = b.uv_layers.get(src.name) or (b.uv_layers.active if i == 0 else None)
        if donor is not None:
            uv[k : k + len(top.corners)] = mr.get(donor.data, "uv", "<f4", 2)[top.corners]
        # A temporary strip outside tile 1001 keeps the old islands untouched.
        ring_a, ring_b = base.ring, top.ring[::-1]
        mapping = {
            int(v): (j / len(ring_a), 0.0) for j, v in enumerate(np.searchsorted(base.used, ring_a))
        }
        mapping.update(
            {
                int(v) + len(base.used): (j / len(ring_b), 1.0)
                for j, v in enumerate(np.searchsorted(top.used, ring_b))
            }
        )
        med = len(base.used) + len(top.used)
        if len(out.vertices) > med:
            mapping.update(
                {
                    j + med: (j / (len(out.vertices) - med), 0.5)
                    for j in range(len(out.vertices) - med)
                }
            )
        for f in list(out.polygons)[-strip:]:
            row = [mapping[v] for v in f.vertices]
            x = np.unwrap(np.array(row)[:, 0], period=1.0)
            uv[list(f.loop_indices)] = np.c_[x + 2.0, np.array(row)[:, 1] * 0.08]
        layer.data.foreach_set("uv", uv.ravel())
    for name, kind, domain in (
        (".sculpt_mask", "FLOAT", "POINT"),
        (".sculpt_face_set", "INT", "FACE"),
    ):
        if name not in a.attributes and name not in b.attributes:
            continue
        target = out.attributes.get(name) or out.attributes.new(name, kind, domain)
        dtype = "<f4" if kind == "FLOAT" else "<i4"
        value = np.zeros(len(target.data), dtype=dtype)
        offset = 0
        for s in (base, top):
            ix = s.used if domain == "POINT" else s.selected
            if name in s.mesh.attributes:
                value[offset : offset + len(ix)] = mr.get(
                    s.mesh.attributes[name].data, "value", dtype
                )[ix]
            offset += len(ix)
        if domain == "FACE":
            value[offset:] = int(value.max()) + 1
        target.data.foreach_set("value", value)
    out.update()


def copy_weights(out, src, base, head, top, anchor):
    # Recreate groups in exactly the same order before the data swap.
    for group in src.vertex_groups:
        out.vertex_groups.new(name=group.name)
    if not src.vertex_groups:
        return
    for i, k in enumerate(base.used):
        for entry in src.data.vertices[k].groups:
            out.vertex_groups[entry.group].add([i], entry.weight, "REPLACE")
    if not mr.armature(src):
        return
    bones = {b.name for b in mr.armature(src).data.bones if b.use_deform} & set(
        src.vertex_groups.keys()
    )
    if anchor and anchor not in bones:
        raise ValueError("头部挂骨不在原变形组中")
    for i, k in enumerate(top.used):
        pairs = [(head.vertex_groups[w.group].name, w.weight) for w in top.mesh.vertices[k].groups]
        valid = [(name, w) for name, w in pairs if name in bones]
        if abs(sum(w for name, w in valid) - 1) > 1e-4:
            if not anchor:
                raise ValueError("头部缺少兼容蒙皮，请明确指定挂骨或预先绑定")
            valid = [(anchor, 1.0)]
        for name, weight in valid:
            out.vertex_groups[name].add([i + len(base.used)], weight, "REPLACE")


@contextmanager
def donor(op):
    path = Path(op["source"]).expanduser()
    if path.suffix != ".blend" or not path.is_file():
        raise ValueError("接入端需要本地 .blend")
    names = [op["object"], *op.get("carry", [])]
    with bpy.data.libraries.load(str(path.resolve()), link=False) as (src, dest):
        if len(set(names)) != len(names) or any(name not in src.objects for name in names):
            raise ValueError("未找到接入网格或指定的附件")
        dest.objects = list(names)
    try:
        if any(not ob or ob.type != "MESH" for ob in dest.objects):
            raise ValueError("接入端只接受网格")
        head, *accessories = dest.objects
        with mr.rest_copy(head) as tmp:
            if not np.allclose(np.array(head.matrix_basis), np.eye(4), rtol=0, atol=1.0e-6):
                raise ValueError("接入网格需要无缩放和旋转的局部原点")
            if tmp.data.shape_keys:
                if mr.level(tmp):
                    raise ValueError("有形态键的接入端需先另存求值后的静态控制网")
                data = mr.exact_mesh(tmp)
                old = tmp.data
                tmp.data = data
                if not old.users:
                    bpy.data.meshes.remove(old)
            yield tmp, accessories
    finally:
        for ob in dest.objects:
            mr.discard(ob)


def accessory(scene, source, offset, scale, arm, anchor):
    from . import body_motion

    # Bake the selected attachment in rest space. No foreign skeleton or drivers are retained.
    with mr.rest_copy(source) as tmp:
        data = mr.exact_mesh(tmp)
    ob = bpy.data.objects.new("Port." + source.name, data)
    scene.collection.objects.link(ob)
    data.transform(source.matrix_basis)
    data.vertices.foreach_set(
        "co", np.ascontiguousarray(mr.points(data) * scale + offset / MM, dtype="<f4").ravel()
    )
    data.update()
    body.part(ob, "eye" if "eye" in source.name.lower() else "port")
    if arm:
        body_motion.bind(ob, arm, np.ones((len(data.vertices), 1)), [anchor])
    return ob


def join(rig, op):
    s, src = rig.state(), rig.face
    if (
        s["pattern"]
        or s.get("proxies")
        or s["locks"]
        or s["masks"]
        or s["layers"]
        or s["marks"]
        or s["joins"]
    ):
        raise ValueError("接合请从无笔触、无裁片的起点另开，原有点号不随换网沿用")
    if s["display"] == "plain":
        raise ValueError("请先切回实际雕刻层")
    omit = [rig.scene.objects.get(n) for n in op.get("omit", [])]
    if any(o is None or o.type != "MESH" or o == src for o in omit):
        raise ValueError("要撤下的旧附件不在场景里")
    arm = rig.arm
    anchor = op.get("anchor")
    if arm and op.get("carry") and (not anchor or not arm.pose.bones.get(anchor)):
        raise ValueError("接入附件需要一根现有头部骨")
    gap = bounded(op.get("gap_mm", 22), 0.5, 120, "gap_mm")
    scale = bounded(op.get("scale", 1), 0.2, 4, "scale")
    blend = bounded(op.get("blend_mm", 32), 0, 100, "blend_mm")
    fee = bounded(op.get("fade_mm", max(45, blend + 28)), 1, 250, "fade_mm")
    path = Path(op["source"])
    slot = int(op.get("slot", 0))
    if not 0 <= slot < max(len(src.data.materials), 1):
        raise ValueError("接入端材质槽不在身体上")
    with donor(op) as (head, extras), mr.rest_copy(src, copy=False) as rest:
        base = Section(rest.data).select(op["body"], False)
        top = Section(head.data).select(op["head"], True)
        passes = int(bounded(op.get("passes", 10), 0, 48, "passes"))
        p, rows, ring, offset, detail = layout(
            base, top, gap, op.get("offset_mm", 0), scale, blend, passes
        )
        strip = len(rows) - len(base.selected) - len(top.selected)
        data = bpy.data.meshes.new("拼接控制网")
        out = bpy.data.objects.new("拼接副本", data)
        rig.scene.collection.objects.link(out)
        carry = []
        try:
            data.from_pydata((p / MM).tolist(), [], rows)
            if data.validate():
                raise ValueError("桥接产生无效网格")
            mesh = Section(data)
            if any(len(adj) != 2 for adj in mesh.neighbours.values()):
                raise ValueError("接后仍有开放边或非流形边")
            attributes(data, base, top, strip, slot)
            if "OS.Inspection" in base.mesh.attributes:
                from .form import inspection_tint

                inspection_tint(data, base.xyz[:, 2].max())
            copy_weights(out, src, base, head, top, anchor)
            if arm and detail["new_points"]:
                # Each midpoint inherits the normalised mean of both neighbouring rows.
                start = len(base.used) + len(top.used)
                for i in range(start, len(data.vertices)):
                    near = [
                        j for a, b in mesh.neighbours if i in (a, b) for j in (a, b) if j < start
                    ]
                    combined = defaultdict(float)
                    for j in near:
                        for w in data.vertices[j].groups:
                            combined[w.group] += w.weight / len(near)
                    for group, value in combined.items():
                        out.vertex_groups[group].add([i], value, "REPLACE")
            depth = mr.level(src)
            if mr.level(head) and mr.level(head) != depth:
                raise ValueError("接入雕刻层与身体级数不符")
            maps = {"ring": ring}
            report = {"bridge_faces": strip}
            if depth:
                mr.subdivide(out, depth, mr.grids(src))
                maps, report = transfer(
                    out, [(rest, base, 1.0), (head, top, scale)], ring, strip, fee
                )
            shape = mr.shape_id(out)
            for part in extras:
                carry.append(accessory(rig.scene, part, offset, scale, arm, anchor))
            blob = encode(**maps, body_cage=base.used, head_cage=top.used)
            info = {
                "source": path.name,
                "sha256": history.checksum(path),
                "object": op["object"],
                "body_ring": base.ring,
                "head_ring": top.ring,
                "head_scale": scale,
                "offset_mm": offset.tolist(),
                "fade_mm": fee,
                "transition": detail,
                "head_slot": slot,
                "map": history.digest(blob.encode()),
                "anchor": anchor,
                "carry": [o.name for o in carry],
                "omit": [o.name for o in omit],
                **report,
            }
            s.update(geometry=shape, base=shape, weights=weights_digest(data), joins=[info])
            saved = stable(s)
        except Exception:
            for o in carry:
                mr.discard(o)
            mr.discard(out)
            raise
        for o in omit:
            o["os_retired"] = True
            o.hide_set(True)
            o.hide_render = True
        old = src.data
        src.data = data
        rig.controller["os_graft_map"] = blob
        rig.controller[SOURCE] = data.copy()
        rig.scene[TARGET] = saved
        if not old.users:
            bpy.data.meshes.remove(old)
        mr.discard(out)
        rig.refresh()
        return info
