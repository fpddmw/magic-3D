"""Blender side of the finishing desk. Never replace a fitting or an older finish."""

import json
import math
from pathlib import Path

import bpy
from mathutils import Quaternion
import numpy as np

from studio import multires as mr, wardrobe
from studio.rig import open_source
from . import relief as art
from . import surface as api


def linear(html):
    a = np.array(list(bytes.fromhex(html.lstrip("#"))), float) / 255
    return np.where(a < 0.04045, a / 12.92, ((a + 0.055) / 1.055) ** 2.4)


def paint(obj, part, paints):
    key = part["material"]
    data = paints[key]
    mat = bpy.data.materials.get("Finish." + key) or bpy.data.materials.new("Finish." + key)
    mat.diffuse_color = (*linear(data["base"]), 1.0)
    mat.metallic = data["metal"]
    mat.roughness = data["rough"]
    obj.color = mat.diffuse_color
    # Imported objects keep their original material tree.
    if part.get("object") is None:
        obj.data.materials.clear()
        obj.data.materials.append(mat)
    obj["finish_material"] = key
    obj["finish_id"] = part["id"]
    obj["finish_role"] = part["role"]


def create(part, pos, wrap):
    key = part["id"]
    me = bpy.data.meshes.new(key)
    faces, uv = art.faces_uv(pos, wrap, part.get("v"))
    me.from_pydata((pos.reshape(-1, 3) / 1000).tolist(), [], faces.tolist())
    me.uv_layers.new(name="Material")
    me.uv_layers.active.data.foreach_set("uv", np.array(uv, "f").ravel())
    me.polygons.foreach_set("use_smooth", np.ones(len(faces), bool))
    if me.validate(verbose=True):
        raise ValueError(f"{key} 无效控制网")
    me.update()
    obj = bpy.data.objects.new(key, me)
    bpy.context.scene.collection.objects.link(obj)
    obj.location = np.array(part.get("offset", [0.0, 0.0, 0.0])) / 1000.0
    bpy.context.view_layer.update()
    return obj


def per_vertex_uv(mesh):
    if not mesh.uv_layers.active:
        raise ValueError("雕刻笔道使用已有 UV。可先自动展开后另存")
    loops = mr.get(mesh.loops, "vertex_index", "i4")
    st = mr.get(mesh.uv_layers.active.data, "uv", "f", 2)
    uv = np.empty((len(mesh.vertices), 2), "f")
    uv[loops] = st
    # A brush map may wrap across U. Never pick an arbitrary side of a cut.
    diff = np.abs(uv[loops] - st)
    if (diff[:, 1] > 0.00001).any() or ((diff[:, 0] > 0.00001) & (abs(diff[:, 0] - 1.0) > 0.00001)).any():
        raise ValueError("已存在多值笔道，先指定连续笔道或手雕")
    uv[np.abs(uv[:, 0] - 1.0) < 1e-6, 0] = 0 if (diff[:, 0] > 0.99).any() else 1
    return uv


def press(obj, part):
    marks = part.get("strokes", [])
    old = json.loads(obj.get("finish_imprint", "[]"))
    if old == marks:
        return 0.0
    if not mr.grids(obj):
        raise ValueError("雕纹需要多分辨率层")
    # Subtract only the previous *procedural* displacement. Hand sculpt edits survive.
    with mr.evaluated(obj, plain=True) as me:
        normal = mr.get(me.vertices, "normal", "f", 3)
        coords = per_vertex_uv(me)
    field = lambda m: art.stroke_field(coords, part["mm"], m)
    # mr.real/reshape use the workbench's Y-reflected mm frame in both directions.
    delta = (field(marks) - field(old))[:, None]
    target = mr.real(obj) + (normal * np.sign(mr.MM)) * delta
    error = mr.reshape(obj, target)
    obj["finish_basis"] = "workbench-mm"
    obj["finish_imprint"] = json.dumps(marks, separators=(",", ":"))
    return error


def area(st, tri):
    uv = st[tri]
    a, b = uv[:, 1] - uv[:, 0], uv[:, 2] - uv[:, 0]
    return a[:, 0] * b[:, 1] - a[:, 1] * b[:, 0]


def param_grid(part, depth, st, src):
    """Recognise the current lattice, including Multires seam roundoff. No re-indexing the cage."""
    if part.get("object") or part.get("unwrap") or "trace" in part:
        return None
    controls, wrap = art.grid(part)
    m, n = controls.shape[:2]
    count = 2**depth
    cols = (n - int(not wrap)) * count
    rows = (m - 1) * count
    vertical = np.array(part.get("v", np.linspace(0, 1, m)))
    if len(vertical) != m or not np.all(np.diff(vertical) > 0):
        raise ValueError("控制网的 v 应严格递增")
    xy = np.column_stack((st[:, 0] * cols, np.interp(st[:, 1], vertical, np.arange(m) * count)))
    if np.max(np.abs(xy - np.rint(xy))) > 0.002:
        return None
    x, y = np.rint(xy).astype(int).T
    ids = y * (cols + 1) + x
    pick, first = np.unique(ids, return_index=True)
    if len(pick) != (cols + 1) * (rows + 1) or np.any(src[first[ids]] != src):
        return None
    return first[ids], first.reshape(rows + 1, cols + 1)


def samples(coords, field, count):
    """Keep rows at the worst remaining chord and normal error, not every nth row."""
    import heapq

    found = [0, len(coords) - 1]
    gaps = []

    def interval(a, b):
        if b <= a + 1:
            return
        t = (coords[a + 1 : b] - coords[a]) / (coords[b] - coords[a])
        chord = field[a] + t[:, None, None] * (field[b] - field[a])
        d = field[a + 1 : b] - chord
        err = np.einsum("ijk,ijk->ij", d, d).max(1)
        balance = 0.02 + np.minimum(t, 1 - t)
        i = int(np.argmax(err * balance + 1.0e-12 * balance))
        heapq.heappush(gaps, (-float(err[i]), a + 1 + i, a, b))

    interval(*found)
    while gaps and len(found) < count:
        _, k, a, b = heapq.heappop(gaps)
        found.append(k)
        interval(a, k)
        interval(k, b)
    return np.array(sorted(found))


def retile(topo, ids, ratio):
    if not 0.0 < ratio <= 1.0:
        raise ValueError("减面比例须在 (0,1] 内")
    if ratio == 1:
        return topo["hi"].copy()
    st = topo["st"][ids]
    u, v = st[0, :, 0], st[:, 0, 1]
    p, n = topo["p"][ids], topo["n"][ids]
    field = np.concatenate((p, n * np.linalg.norm(np.ptp(topo["p"], axis=0)) * 0.008), axis=2)
    scale = math.sqrt(ratio)
    x = samples(u, field.transpose(1, 0, 2), max(5, round(len(u) * scale)))
    y = samples(v, field, max(5, round(len(v) * scale)))
    tile = ids[np.ix_(y, x)]
    a, b, c, d = [arr.ravel() for arr in (tile[:-1, :-1], tile[:-1, 1:], tile[1:, 1:], tile[1:, :-1])]

    def chord(i, j):
        return ((topo["p"][i] - topo["p"][j]) ** 2).sum(1)

    alt = chord(a, c) > chord(b, d)
    tri = np.where(alt[:, None], np.column_stack((a, b, d, d, b, c)), np.column_stack((a, b, c, c, d, a)))
    return np.ascontiguousarray(tri.reshape(-1, 3), "u4")


def simplify(topo, ratio, uv):
    p, n, tri = (topo[k] for k in ("p", "n", "hi"))
    locks = np.zeros(len(p), "u1")
    # The meshoptimizer position border does not include every UV seam. Lock both banks.
    edges = np.sort(tri[:, [0, 1, 1, 2, 2, 0]].reshape(-1, 2), axis=1)
    edge, count = np.unique(edges, axis=0, return_counts=True)
    locks[edge[count != 2].ravel()] = 1
    if not 0.0 < ratio <= 1.0:
        raise ValueError("减面比例须在 (0,1] 内")
    original = area(uv, tri)
    if (np.abs(original) < 1.0e-13).any():
        raise ValueError("有零面积 UV，需回原始面重新展开")
    # LockBorder protects holes. Lock vertices of any inverted UV, then retry.
    face_sign = np.zeros(len(uv), "f")
    face_sign[tri.ravel()] = np.repeat(np.sign(original), 3)
    if (np.sign(original)[:, None] != face_sign[tri]).any():
        raise ValueError("有 UV 折回，检查镜像与缝线")
    for attempt in range(12):
        domain = p if attempt == 0 else np.column_stack((uv, np.zeros(len(uv), "f")))
        reduced = wardrobe.reduce_patch(domain, n, tri, locks, ratio)
        folded = area(uv, reduced) * face_sign[reduced[:, 0]] <= 1.0e-13
        if not folded.any():
            return np.ascontiguousarray(reduced, "u4")
        if attempt:
            locks[reduced[folded]] = 1
    return tri.copy()


def extract(obj, part, spec):
    matrix = np.array(obj.matrix_world)
    transform = matrix[:3, :3]
    if np.linalg.det(transform) <= 0:
        raise ValueError("先应用镜像与负尺度")
    with mr.evaluated(obj) as me:
        me.calc_loop_triangles()
        p = np.ascontiguousarray(np.einsum("ij,kj->ik", mr.points(me), transform) + matrix[:3, 3], "f")
        indices = mr.get(me.loop_triangles, "loops", "i4", 3).ravel()
        src = mr.get(me.loops, "vertex_index", "i4")[indices]
        normals = mr.get(me.corner_normals, "vector", "f", 3)[indices]
        n = np.ascontiguousarray(art.unit(np.einsum("ij,jk->ik", normals, np.linalg.inv(transform))), "f")
        charts = 0
        if me.uv_layers.active is None or part.get("unwrap", False):
            st, charts = api.unwrap(
                p,
                mr.get(me.vertices, "normal", "f", 3),
                src.astype("u4").reshape(-1, 3),
                spec["size"],
                spec["padding"] * 2,
            )
        else:
            st = mr.get(me.uv_layers.active.data, "uv", "f", 2)[indices]
            span = np.ptp(st, axis=0)
            if not (span > 0).all():
                raise ValueError("请指定自动展片或提供正确 UV")
            st = (st - st.min(0)) / span
    # Split at loop seams and hard normals, retaining the original evaluated vertex.
    key = np.column_stack((src, np.rint(st * 1.0e7), np.rint(n * 1.0e6))).astype("i8")
    _, keep, ids = np.unique(key, axis=0, return_index=True, return_inverse=True)
    out = dict(p=p[src[keep]], n=n[keep], st=st[keep], origin=src[keep], hi=ids.reshape(-1, 3).astype("u4"))
    chart = param_grid(part, mr.level(obj), out["st"], out["origin"])
    if chart is not None:
        remap, lattice = chart
        select = lattice.ravel()
        out["hi"] = np.searchsorted(np.sort(select), remap[out["hi"]]).astype("u4")
        lattice = np.searchsorted(np.sort(select), lattice).astype("u4")
        for key in ("p", "n", "st", "origin"):
            out[key] = out[key][np.sort(select)]
    for k, ratio in zip(("near", "far"), part.get("ratios", spec["ratios"])):
        out[k] = retile(out, lattice, ratio) if chart is not None else simplify(out, ratio, out["st"])
    return out, charts


def inspect(obj, part, spec, root, info):
    topo, charts = extract(obj, part, spec)
    base = mr.fingerprint(obj.data)
    delta = 0.0
    if mr.grids(obj):
        delta = float(np.linalg.norm(mr.real(obj) - mr.real(obj, plain=True), axis=1).max())
    np.savez_compressed(root / "forms" / (part["id"] + ".npz"), **topo)
    return topo, dict(
        id=part["id"],
        cage=base,
        levels=mr.level(obj),
        peak_mm=delta,
        charts_auto=charts,
        triangles={k: len(topo[k]) for k in ("hi", "near", "far")},
        **info,
    )


def frame(scene, bounds):
    low, high = np.array(bounds).min(0), np.array(bounds).max(0)
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type != "VIEW_3D":
                continue
            space = area.spaces.active
            space.overlay.show_overlays = False
            space.shading.color_type = "OBJECT"
            space.shading.show_cavity = True
            space.clip_start = 0.0001
            space.region_3d.view_distance = max(high - low) * 1.95
            space.region_3d.view_perspective = "ORTHO"
            space.region_3d.view_rotation = Quaternion((math.sqrt(0.5), math.sqrt(0.5), 0.0, 0.0))
            space.region_3d.view_location = (high + low) * 0.5
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.length_unit = "MILLIMETERS"


def lay(scene, spec, folder):
    folder = Path(folder)
    pieces = {obj["finish_id"]: obj for obj in scene.objects if "finish_id" in obj}
    info, domains, bounds = [], {}, []
    (folder / "forms").mkdir()
    keep = []
    for part in spec["parts"]:
        key = part["id"]
        obj = pieces.get(key)
        meta = {}
        if "trace" in part:
            if obj is not None:
                pieces.pop(key)
                bpy.data.objects.remove(obj, do_unlink=True)
            op = part["trace"]
            parent = domains[op["on"]]
            if "window" in op:
                pos, note, attachment = parent.facing(op)
                part["mm"] = [note["curve_mm"], note["width_mm"]]
            else:
                pos, note, attachment = parent.follow(op, op["step"])
                part["mm"] = [math.pi * sum(op["radii"]), note["curve_mm"]]
            np.savez_compressed(folder / "forms" / (key + ".anchor.npz"), **attachment)
            meta["attachment"] = note
            obj = create(part, pos, "window" not in op)
            obj["finish_binding"] = op["on"]
        elif obj is None:
            if "object" in part:
                obj = scene.objects[part["object"]]
                if obj.type != "MESH":
                    raise ValueError("需选择真实网格")
            else:
                obj = create(part, *art.grid(part))
        if not mr.grids(obj) and part.get("levels", 0):
            mr.subdivide(obj, part["levels"]).uv_smooth = "NONE"
        if mr.grids(obj):
            meta["reshape_error_mm"] = press(obj, part)
        elif part.get("strokes"):
            raise ValueError("笔道需要启用 Multires")
        paint(obj, part, spec["materials"])
        bpy.context.view_layer.update()
        topo, record = inspect(obj, part, spec, folder, meta)
        if any(x.get("trace", {}).get("on") == key for x in spec["parts"]):
            domains[key] = art.Surface(topo)
        bounds.extend((topo["p"].min(0), topo["p"].max(0)))
        keep.append(obj)
        info.append(record)
    for obj in pieces.values():
        if obj not in keep:
            obj.hide_set(True)
            obj["finish_retired"] = obj["finish_id"]
            del obj["finish_id"]
        else:
            obj.hide_set(False)
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = keep[0]
    keep[0].select_set(True)
    scene["finish_recipe"] = json.dumps(spec, ensure_ascii=False)
    frame(scene, bounds)
    api.dump(folder / "recipe.json", spec)
    api.dump(
        folder / "forms.json",
        dict(
            objects=info,
            blender=bpy.app.version_string,
            bounds=[a.tolist() for a in (np.min(bounds, 0), np.max(bounds, 0))],
        ),
    )
    bpy.ops.wm.save_as_mainfile(filepath=str(folder / "source.blend"), compress=True, copy=True)


def build(folder, source):
    if source:
        scene = open_source(source, preserve=True)
    else:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        scene = bpy.context.scene
    lay(scene, api.read(folder / "recipe.json"), folder)
