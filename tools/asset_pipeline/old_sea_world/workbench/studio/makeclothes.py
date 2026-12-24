"""File interface to MakeClothes / MPFB 2. No MPFB add-on required in the user's Blender."""

import json
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.geometry import barycentric_transform

from . import body, body_shape, fitting, form, history, native
from . import multires as mr
from .model import stable
from .rig import TARGET
from .surface import MM, bounded, hash_array

DATA = "os_mh_"


def read_obj(file, count):
    """Use OBJ for the face and corner order. The .mhclo correspondence supplies the shape."""
    points = 0
    tex = []
    uv = []
    corners = []
    sizes = []
    for row in file.read_text(encoding="utf-8-sig").splitlines():
        words = row.split("#")[0].split()
        if not words:
            continue
        if words[0] == "v":
            points += 1
        if words[0] == "vt":
            tex.append([float(w) for w in words[1:3]])
        if words[0] == "f":
            if len(words) not in (4, 5):
                raise ValueError("外部 OBJ 只收三或四角面")
            sizes.append(len(words) - 1)
            for token in words[1:]:
                ids = token.split("/")
                corners.append(int(ids[0]) - 1)
                if len(ids) > 1 and ids[1]:
                    j = int(ids[1]) - 1
                    if not 0 <= j < len(tex):
                        raise ValueError("OBJ 贴图索引越界")
                    uv.append(tex[j])
    if count != points or not sizes or not np.array_equal(np.unique(corners), np.arange(count)):
        raise ValueError("MHCLO 点数和 OBJ 不同，或有孤点及非法索引")
    if uv and (len(uv) != len(corners) or not np.isfinite(uv).all()):
        raise ValueError("未完整给出 OBJ 面角 UV")
    return {
        "sizes": np.asarray(sizes, "<i4"),
        "corners": np.asarray(corners, "<i4"),
        "uv": np.asarray(uv, "<f4"),
    }


def load(path):
    path = path.resolve()
    if path.suffix.lower() != ".mhclo":
        raise ValueError("请选择 MakeClothes .mhclo")
    metadata = {}
    scales = {}
    ids = []
    weights = []
    offsets = []
    section = ""
    for row in path.read_text(encoding="utf-8-sig").splitlines():
        words = row.split()
        if not words:
            section = ""
            continue
        key = words[0]
        if key.startswith("#"):
            if key == "#" and len(words) > 2:
                label = words[1].lower().rstrip(":")
                if label in ("license", "author"):
                    metadata[label] = " ".join(words[2:])
            continue
        if key in ("name", "basemesh", "obj_file", "uuid"):
            metadata[key] = " ".join(words[1:])
        elif key in ("x_scale", "y_scale", "z_scale"):
            scales[key[0]] = [int(words[1]), int(words[2]), float(words[3])]
        elif key == "verts":
            section = "verts"
        elif key == "delete_verts":
            section = "hide"
            metadata["body_mask_ignored"] = True
        elif key == "material" or key.startswith("vertexboneweights") or section == "hide":
            continue
        elif section == "verts":
            if len(words) == 1:
                ids.append([int(key)] * 3)
                weights.append([1, 0, 0])
                offsets.append([0, 0, 0])
            elif len(words) == 9:
                ids.append(list(map(int, words[:3])))
                weights.append(list(map(float, words[3:6])))
                offsets.append(list(map(float, words[6:])))
            else:
                raise ValueError("MHCLO 的 verts 每行需要 1 或 9 项")
    if metadata.get("basemesh", "hm08").lower() != "hm08" or not ids:
        raise ValueError("此接口只认 hm08")
    metadata.setdefault("license", "未注明，须另核对")
    obj = (path.parent / metadata["obj_file"]).resolve()
    if not obj.is_relative_to(path.parent) or obj.suffix.lower() != ".obj":
        raise ValueError("需要纸样目录内的 OBJ")
    if scales and set(scales) != set("xyz"):
        raise ValueError("需成套给出 XYZ 的尺度锚点")
    meta = {
        "file": path.name,
        "mapping": history.checksum(path),
        "obj": history.checksum(obj),
        **metadata,
    }
    arrays = read_obj(obj, len(ids))
    arrays.update(
        ids=np.asarray(ids, "<i4"),
        weights=np.asarray(weights, float),
        offsets=np.asarray(offsets, float),
        scales=np.array([scales[k] for k in "xyz"] if scales else []),
    )
    if (
        not all(np.isfinite(a).all() for a in arrays.values())
        or np.max(np.abs(arrays["weights"].sum(1) - 1.0)) > 0.002
    ):
        raise ValueError("MHCLO 权重或偏移异常")
    return meta, arrays


def project(xyz, arrays):
    ids = arrays["ids"]
    if ids.min() < 0 or ids.max() >= len(xyz):
        raise ValueError("源点索引超出 hm08 范围")
    scale = np.full(3, 100.0)
    if len(arrays["scales"]):
        measures = arrays["scales"][[0, 2, 1]]
        a, b = measures[:, :2].astype(int).T
        if (
            measures.min(0)[:2].min() < 0
            or max(a.max(), b.max()) >= len(xyz)
            or measures[:, 2].min() <= 0
        ):
            raise ValueError("尺度锚点越界")
        scale = np.abs(xyz[a] - xyz[b]).diagonal() / measures[:, 2]
        if scale.min() < 0.001:
            raise ValueError("尺度锚点退化")
    # Signed barycentric extrapolation is intentional. Do not normalise or clip these weights.
    return (
        np.einsum("ni,nij->nj", arrays["weights"], xyz[ids])
        + arrays["offsets"][:, [0, 2, 1]] * scale
    )


def helpers(rig, state, mesh):
    """Re-evaluate all native helper targets. Transfer only later local strokes to helper points."""
    model = body_shape.BodyModel()
    prop = json.loads(rig.scene.get("os_proportion", "{}"))
    if (
        state["source"].get("study") != form.digest(prop)
        or state["joins"]
        or mr.topology(mesh) != model.surface.topology
    ):
        raise ValueError("必须使用同一 hm08 点序和辅助点。不能套到接合网或 Studio 上")
    body.point_order(rig.face, np.arange(model.surface.n), model.data["quads"])
    xyz = model.coordinates(prop)
    n = model.surface.n
    source = mr.points(rig.controller[form.SOURCE]) * MM
    target = mr.points(mesh) * MM
    delta = target - source
    xyz[:n] = target
    if np.max(np.abs(delta)) > 1.0e-6:
        q = model.data["quads"]
        tri = np.vstack([q[:, [0, 1, 2]], q[:, [0, 2, 3]]])
        tree = BVHTree.FromPolygons(source, tri, all_triangles=True)
        for i, p in enumerate(xyz[n:], n):
            nearest, _, j, _ = tree.find_nearest(p)
            f = tri[j]
            xyz[i] += np.asarray(
                barycentric_transform(nearest, *map(Vector, source[f]), *map(Vector, delta[f]))
            )
    return xyz


def shape(obj):
    if (
        obj.hide_viewport
        or obj.data.shape_keys
        or obj.parent
        or obj.constraints
        or not np.allclose(obj.matrix_world, np.eye(4), atol=1.0e-6, rtol=0)
        or len(obj.modifiers) != 1
        or not mr.armature(obj)
    ):
        raise ValueError("MHCLO 衣件结构发生改变")
    uv = obj.data.uv_layers.active
    return form.digest(
        [
            mr.fingerprint(obj.data),
            form.weights_digest(obj.data),
            list(obj.vertex_groups.keys()),
            hash_array(mr.get(uv.uv, "vector", "<f4", 2)) if uv else None,
        ]
    )


def make(rig, skin, xyz, name, rec, arrays):
    coords = project(xyz, arrays)
    mesh = bpy.data.meshes.new("OS · " + name)
    obj = bpy.data.objects.new(mesh.name, mesh)
    rig.scene.collection.objects.link(obj)
    try:
        faces = np.split(arrays["corners"], arrays["sizes"].cumsum()[:-1])
        mesh.from_pydata((coords / MM).tolist(), [], [f.tolist() for f in faces])
        mesh.update()
        if mesh.validate(verbose=False):
            raise ValueError("MHCLO 衣件退化")
        if rec.get("offset_mm"):
            shift = mr.get(mesh.vertices, "normal", "<f4", 3) * np.sign(MM) * rec["offset_mm"]
            coords += shift
            mesh.vertices.foreach_set("co", np.ascontiguousarray(coords / MM, "<f4").ravel())
            mesh.update()
        mesh.polygons.foreach_set("use_smooth", np.ones(len(faces), bool))
        if len(arrays["uv"]):
            layer = mesh.uv_layers.new(name="MakeClothes")
            layer.uv.foreach_set("vector", arrays["uv"].ravel())
        mat = "OS · 贴合试件"
        mesh.materials.append(
            bpy.data.materials.get(mat) or native.material(mat, (0.34, 0.55, 0.46))
        )
        names, weights = fitting.transfer(
            rig, coords, rec["binding"], mr.get(mesh.edges, "vertices", "<i4", 2), rest_mesh=skin
        )
        fitting.bind(obj, rig, names, weights)
        body.part(obj, "fabric." + name)
        obj["os_fabric"] = name
        obj["os_proxy"] = True
        obj["os_notice"] = stable(rec["source"])
        obj.hide_render = not rec["visible"]
        obj.hide_set(obj.hide_render)
        rec["mesh"] = shape(obj)
        return obj
    except Exception:
        mr.discard(obj)
        raise


def source(rig, rec):
    data = rig.controller[DATA + rec["data"][:32]]
    if history.digest(data.encode()) != rec["data"]:
        raise ValueError("MHCLO 原映射已改变")
    return form.decode(data)


def guard(rig, state):
    from .tailoring import fabric

    for name, rec in state.get("proxies", {}).items():
        obj = fabric(rig, name)
        if (
            not obj.get("os_proxy")
            or mr.armature(obj) != rig.arm
            or rec["mesh"] != shape(obj)
            or rec["visible"] == obj.hide_render
        ):
            raise ValueError("MHCLO 衣片变更 · " + name)
        source(rig, rec)


def rebuild(rig, state, mesh):
    from .tailoring import fabric

    xyz = helpers(rig, state, mesh)
    old = {k: fabric(rig, k) for k in state["proxies"]}
    items = []
    try:
        for k, rec in state["proxies"].items():
            items.append(make(rig, mesh, xyz, k, rec, source(rig, rec)))
    except Exception:
        for o in items:
            mr.discard(o)
        raise
    for obj in old.values():
        mr.discard(obj)


def edit(rig, op):
    from .tailoring import fabric

    state = rig.state()
    collection = state.setdefault("proxies", {})
    name = op["piece"]
    if not name.strip() or len(name) > 32:
        raise ValueError("需要 1–32 字片组名")
    if op["tool"] == "allowance":
        if name not in collection:
            raise ValueError("没有这件 MHCLO")
        if any(name in p["support"] for p in state["pattern"].values()):
            raise ValueError("先释放依赖这一衣件的上层")
        obj = fabric(rig, name)
        rec = collection[name]
        rec["offset_mm"] = bounded(op["mm"], -30, 30, "留隙 mm")
        xyz = helpers(rig, state, rig.face.data)
        make(rig, rig.face.data, xyz, name, rec, source(rig, rec))
        mr.discard(obj)
    elif op["tool"] == "mhclo":
        if name in collection or name in state["pattern"]:
            raise ValueError("已有同名衣片")
        xyz = helpers(rig, state, rig.face.data)
        meta, arrays = load(Path(op["source"]))
        blob = form.encode(**arrays)
        rec = {
            "source": meta,
            "visible": True,
            "binding": op.get("binding", {}),
            "data": history.digest(blob.encode()),
            "offset_mm": bounded(op.get("mm", 0), -30, 30, "留隙 mm"),
        }
        make(rig, rig.face.data, xyz, name, rec, arrays)
        rig.controller[DATA + rec["data"][:32]] = blob
        collection[name] = rec
    else:
        if name not in collection:
            raise ValueError("没有这件 MHCLO")
        rec = collection[name]
        obj = fabric(rig, name)
        if op["tool"] == "visible":
            obj.hide_render = not bool(op["visible"])
            obj.hide_set(obj.hide_render)
            rec["visible"] = not obj.hide_render
        else:
            if any(name in p["support"] for p in state["pattern"].values()):
                raise ValueError("先释放依赖这一衣件的上层")
            mr.discard(obj)
            del collection[name]
            if all(f["data"] != rec["data"] for f in collection.values()):
                del rig.controller[DATA + rec["data"][:32]]
    state["show"] = form.attachment_groups(rig.scene)
    rig.scene[TARGET] = stable(state)
    form.display(rig.scene, rig.scene["os_style"])
    rig.refresh()
