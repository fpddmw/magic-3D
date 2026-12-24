"""Non-destructive wardrobe publishing for the existing motion exchange."""

import ctypes as ct
import hashlib
import math
import platform
import subprocess
import sys
import tempfile
import zipfile
from functools import lru_cache
from pathlib import Path

import numpy as np

from . import multires as mr
from . import native
from .rig import WORK
from .surface import bounded, reject_extra
from .transfer import ROOT

SOURCE = "0912221ca7eb58659e54999a330c934eaff2347e98af1ad1e962738a63e928f1"


@lru_cache(maxsize=1)
def simplifier():
    """Compile the locked subset outside the repo's tracked directories."""
    if sys.platform not in ("darwin", "linux"):
        raise ValueError("减面需要 macOS 或 Linux 的 C++ 编译器")
    cache = WORK / "meshoptimizer" / SOURCE / platform.machine()
    cache.mkdir(parents=True, exist_ok=True)
    out = cache / ("meshopt.dylib" if sys.platform == "darwin" else "meshopt.so")
    if not out.exists():
        source = ROOT / "library" / "meshoptimizer-0.23.zip"
        if hashlib.sha256(source.read_bytes()).hexdigest() != SOURCE:
            raise ValueError("meshoptimizer 0.23 源件不匹配")
        with (
            tempfile.TemporaryDirectory(dir=cache) as tmp,
            zipfile.ZipFile(source) as archive,
        ):
            for name in ("allocator.cpp", "simplifier.cpp", "meshoptimizer.h"):
                archive.extract(name, tmp)
            args = [
                "c++",
                "-std=c++11",
                "-O2",
                "-fPIC",
                "-dynamiclib" if sys.platform == "darwin" else "-shared",
                "allocator.cpp",
                "simplifier.cpp",
                "-o",
                out.name,
            ]
            env = __import__("os").environ.copy()
            env.pop("PYTHONHOME", None)
            proc = subprocess.run(
                args, cwd=tmp, env=env, capture_output=True, text=True
            )
            if proc.returncode:
                raise ValueError(proc.stderr[:560])
            (Path(tmp) / out.name).replace(out)
    fn = ct.CDLL(str(out)).meshopt_simplifyWithAttributes
    p, z = ct.c_void_p, ct.c_size_t
    fn.restype = z
    fn.argtypes = [p, p, z, p, z, z, p, z, p, z, p, z, ct.c_float, ct.c_uint, p]
    return fn


def reduce_patch(pos, norm, tri, locks, ratio):
    # All retained vertices keep their exact source indices, even across the UV seam.
    if ratio == 1:
        return tri
    tri = np.ascontiguousarray(tri, np.uint32)
    result = np.empty_like(tri)
    weights = np.full(3, 0.13, dtype="f")
    count = simplifier()(
        result.ctypes.data,
        tri.ctypes.data,
        tri.size,
        pos.ctypes.data,
        len(pos),
        12,
        norm.ctypes.data,
        12,
        weights.ctypes.data,
        3,
        locks.ctypes.data,
        max(3, int(len(tri) * ratio) * 3),
        1.0,
        1,
        None,
    )
    if not 0 < count <= tri.size or count % 3:
        raise ValueError("网格减面失败")
    return result[: count // 3].astype(int)


def boundary(tri):
    edges = {}
    for a, b, c in tri.tolist():
        for i, j in ((a, b), (b, c), (c, a)):
            if (i, j) in edges:
                raise ValueError("布面法线不连续")
            if (j, i) in edges:
                del edges[j, i]
            else:
                edges[i, j] = c
    return sorted(edges)


def resolve(recipe, rig, parts):
    reject_extra(recipe, "items obstacles")
    items = recipe["items"]
    if not items or set(items) - set(parts):
        raise ValueError("请检查衣层名称和可见性")
    for key, params in items.items():
        if not key.startswith("fabric.") or not rig.state()["pattern"].get(
            key[7:], {}
        ).get("solve"):
            raise ValueError("先落布，再交接 · " + key)
        reject_extra(
            params, "ratio thickness_mm facing_mm piping_mm tint crease_deg motion correctives"
        )
        if "motion" not in params:
            continue
        m = params["motion"]
        reject_extra(
            m,
            "anchor start end sections frequency drag gravity clearance_mm over side envelope_mm",
        )
        if m["anchor"] not in rig.arm.data.bones:
            raise ValueError("未找到随动骨 · " + key)
        for k in ("start", "end"):
            if np.shape(m[k]) != (3,) or not np.isfinite(m[k]).all():
                raise ValueError("起止点应为三维毫米数")
        if np.linalg.norm(np.subtract(m["start"], m["end"])) < 10:
            raise ValueError("发力段太短")
        if not 2 <= m.get("sections", 4) <= 8 or type(m.get("sections", 4)) != int:
            raise ValueError("辅助段数 2–8")
        for field, lo, hi in (
            ("frequency", 3, 36),
            ("drag", 0, 1),
            ("gravity", 0, 3),
            ("clearance_mm", 0, 150),
        ):
            if field in m:
                bounded(m[field], lo, hi, field)
        if "envelope_mm" in m:
            x, y, z = m["envelope_mm"]
            bounded(x, 1, 2000, "横向有效半径")
            bounded(z, 1, 2000, "前后有效半径")
            if y != 0:
                raise ValueError("裙围平面使用 XZ")
        if "over" in m and (m["over"] not in items or "motion" not in items[m["over"]]):
            raise ValueError("找不到下层")
        if "side" in m and (
            np.shape(m["side"]) != (3,)
            or not np.isfinite(m["side"]).all()
            or np.linalg.norm(m["side"]) < 0.01
        ):
            raise ValueError("请指定布面朝向")
    for name in items:
        seen = set()
        while name:
            if name in seen:
                raise ValueError("衣物叠层循环")
            seen.add(name)
            name = items[name].get("motion", {}).get("over")
    for ob in recipe.get("obstacles", []):
        reject_extra(ob, "from to radius_mm items")
        if set(ob["items"]) - set(items) or any(
            ob[k] not in rig.arm.data.bones for k in ("from", "to")
        ):
            raise ValueError("碰撞骨或片名不在交接范围")
        bounded(ob["radius_mm"], 1, 500, "胶囊半径")
    return recipe


def finish(obj, src, cfg, materials):
    """Rebuild only the disposable export copy. Preserve split UVs and sewing boundaries."""
    ratio = bounded(cfg.get("ratio", 1), 0.08, 1, "减面比例")
    th = bounded(cfg.get("thickness_mm", 0), 0, 12, "厚度") * 0.001
    rad = bounded(cfg.get("piping_mm", 0), 0, 12, "滚边半径") * 0.001
    ridge = math.cos(
        math.radians(bounded(cfg.get("crease_deg", 47), 0, 180, "褶脊保护"))
    )
    mesh = obj.data
    uv = mesh.uv_layers.get("OS.Paper")
    if (
        uv is None
        or not mesh.attributes.get("OS.Panel")
        or any(len(p.vertices) != 3 for p in mesh.polygons)
    ):
        raise ValueError("需要工作台三角裁片和纸样 UV")
    pos = np.ascontiguousarray(mr.points(mesh), dtype="f")
    ns = np.ascontiguousarray(mr.get(mesh.vertices, "normal", "<f4", 3))
    if not (np.isfinite(pos).all() and np.isfinite(ns).all()):
        raise ValueError("裁片坐标或法线无效")
    tri = mr.get(mesh.loops, "vertex_index", "<i4").reshape(-1, 3)
    old_uv = mr.get(uv.data, "uv", "<f4", 2).reshape(-1, 3, 2)
    labels = mr.get(mesh.attributes["OS.Panel"].data, "value", "<i4")
    locks = np.zeros(len(pos), np.uint8)
    for v in mesh.vertices:
        if any(
            obj.vertex_groups[g.group].name == "OS.Pin" and g.weight > 0
            for g in v.groups
        ):
            locks[v.index] = 1
    edges = boundary(tri)
    if not edges:
        raise ValueError("试衣裁片缺少可辨认的边")
    locks[np.asarray(edges).ravel()] = 1
    normals = mr.get(mesh.polygons, "normal", "<f4", 3)
    neighbors = {}
    for t, n in zip(tri, normals):
        for a, b in zip(t, np.roll(t, -1)):
            if (b, a) in neighbors and neighbors[b, a] @ n < ridge:
                locks[[a, b]] = 1
            neighbors[a, b] = n
    faces = []
    tex = []
    slots = []
    # Material boundaries within a single pattern piece are seams too.
    material_ids = mr.get(mesh.polygons, "material_index", "<i4")
    material_count = len(mesh.materials)
    if (rad or th or cfg.get("facing_mm")) and not material_count:
        raise ValueError("添加边饰前先给衣片指定底色")
    for group, slot in np.unique(np.column_stack([labels, material_ids]), axis=0):
        use = (labels == group) & (material_ids == slot)
        panel = tri[use]
        paper = {}
        for idx, uv in zip(panel.ravel(), old_uv[use].reshape(-1, 2)):
            # A closed dart can have two UVs at one welded vertex.
            paper.setdefault(int(idx), []).append(uv)
        for idx, points in paper.items():
            if np.ptp(points, axis=0).max() > 1.0e-6:
                locks[idx] = 1
        locks[np.asarray(boundary(panel), int).ravel()] = 1
        patch = reduce_patch(pos, ns, panel, locks, ratio)
        for t in patch:
            choices = [np.unique(paper[i], axis=0) for i in t]
            target = np.mean(
                [q[0] for q in choices if len(q) == 1] or [choices[0][0]], axis=0
            )
            tex.append(
                [q[np.argmin(np.linalg.norm(q - target, axis=1))] for q in choices]
            )
        faces.extend(patch.tolist())
        slots.extend([int(slot)] * len(patch))
    if boundary(np.asarray(faces)) != edges:
        raise ValueError("开衩或自由边已变化")
    used = np.unique(faces)
    ids = used.tolist()
    index = np.full(len(pos), -1, int)
    index[used] = np.arange(len(used))
    verts = pos[used].tolist()
    faces = index[faces].tolist()
    count = len(faces)
    hem = bounded(cfg.get("facing_mm", 0), 0, 40, "回折宽") * 0.001
    strip = material_count
    edge_slots = {}
    if th:
        outside = set(edges)
        for (a, b, c), material in zip(tri, material_ids):
            for edge in ((a, b), (b, c), (c, a)):
                if edge in outside:
                    edge_slots[edge] = int(material)
    if th:
        bias = ns[used] * (th * 0.5)
        verts = (pos[used] + bias).tolist() + (pos[used] - bias).tolist()
        ids += ids.copy()
        faces += [list(reversed([i + len(used) for i in f])) for f in faces]
        tex += [list(reversed(v)) for v in tex]
        slots += slots.copy()
    if rad or hem:
        facing = {}
        tangents = np.zeros_like(pos)
        for a, b in edges:
            d = pos[b] - pos[a]
            d /= max(np.linalg.norm(d), 1.0e-9)
            tangents[a] += d
            tangents[b] += d
        rims = {}
        for a, b in edges:
            for i in (a, b):
                if i in rims:
                    continue
                side = np.cross(tangents[i], ns[i])
                side /= max(np.linalg.norm(side), 1.0e-9)
                ring = []
                if hem:
                    facing[i] = [len(verts), len(verts) + 1]
                    ids.extend([i, i])
                    # Turn the face strip under the shell, clear of the inside surface.
                    edge = pos[i] - (th * 0.5 + 0.00035) * ns[i]
                    verts.extend(
                        [edge.tolist(), (edge - hem * side - 0.0008 * ns[i]).tolist()]
                    )
                for angle in np.arange(6 if rad else 0) * math.pi / 3:
                    ring.append(len(verts))
                    ids.append(i)
                    verts.append(
                        (
                            pos[i]
                            + (rad * math.cos(angle) + 0.4 * rad) * side
                            + max(rad, th * 0.55) * math.sin(angle) * ns[i]
                        ).tolist()
                    )
                rims[i] = ring
    for a, b in edges:
        i, j = index[[a, b]]
        width = float(np.linalg.norm(pos[b] - pos[a]))
        if th:
            faces.append([j, i, i + len(used), j + len(used)])
            tex.append([(width, 0), (0, 0), (0, th), (width, th)])
            slots.append(edge_slots[a, b])
        if hem:
            faces.append([facing[a][0], facing[b][0], facing[b][1], facing[a][1]])
            tex.append([(0, 0), (width, 0), (width, hem), (0, hem)])
            slots.append(strip)
        if rad:
            for k in range(6):
                m = (k + 1) % 6
                faces.append([rims[a][k], rims[b][k], rims[b][m], rims[a][m]])
                tex.append(
                    [(0, k / 6), (width, k / 6), (width, (k + 1) / 6), (0, (k + 1) / 6)]
                )
                slots.append(strip)
    groups = [(g.name, g.index) for g in obj.vertex_groups if g.name != "OS.Pin"]
    weights = [{g.group: g.weight for g in v.groups} for v in mesh.vertices]
    mesh.clear_geometry()
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    if mesh.validate(verbose=False):
        raise ValueError("边饰网格出现退化面")
    obj.vertex_groups.clear()
    for name, idx in groups:
        group = obj.vertex_groups.new(name=name)
        buckets = {}
        for j, k in enumerate(ids):
            if w := weights[k].get(idx, 0):
                buckets.setdefault(w, []).append(j)
        for w, indices in buckets.items():
            group.add(indices, w, "REPLACE")
    uv = mesh.uv_layers.new(name="OS.Paper")
    uv.data.foreach_set("uv", np.ascontiguousarray(np.vstack(tex), dtype="f").ravel())
    if rad or hem:
        mat = native.material(
            "OS · 临时包边", tuple(cfg.get("tint", [0.78, 0.45, 0.12]))
        )
        materials.append(mat)
        mesh.materials.append(mat)
    for face, slot in zip(mesh.polygons, slots):
        face.use_smooth = True
        face.material_index = slot
    mesh.update()
    return dict(
        source_vertices=len(pos),
        source_faces=len(tri),
        kept_vertices=len(used),
        outer_faces=count,
        sealed_edges=len(edges) if th else 0,
        source_index=ids,
    )


def corrective_layers(obj, rig, key, cfg, record, world):
    """A parked fold or hand-sculpt layer can become a pose corrective.
    Every copy of a dressed vertex moves with the same piece of paper."""
    from . import tailoring
    from .rig import write
    from .surface import MM

    if not cfg.get("correctives"):
        return
    rec=rig.state()["pattern"][key[7:]]
    data=tailoring.data_for(rig,rec)
    matrix=np.array(world.to_3x3())
    obj.shape_key_add(name="Basis",from_mix=False)
    source=np.array(record["source_index"])
    for i,c in enumerate(cfg["correctives"]):
        reject_extra(c,"layer bone axis start end")
        idx=c["layer"]
        if type(idx)!=int or not 0<=idx<len(rec["folds"]) or rec["folds"][idx]["weight"]!=0:
            raise ValueError("姿态修形请先把对应褶层权重设为零，避免双算")
        if c["bone"] not in rig.arm.data.bones or c["axis"] not in ("X","Y","Z"):
            raise ValueError("姿态修形需要现有骨和局部 X、Y 或 Z 轴")
        if not -180<=c["start"]<c["end"]<=180:
            raise ValueError("修形角度范围错误")
        delta=(data[f"fold_{idx}"][source]/MM)@matrix.T
        sk=obj.shape_key_add(name=f"Fold{i}",from_mix=False)
        write(sk.data,(mr.points(obj.data)+delta)*MM)
