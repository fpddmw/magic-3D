"""Version-independent measurements of posed native, joined and sewn meshes."""

import zlib
from base64 import b64encode
from contextlib import contextmanager
from itertools import combinations_with_replacement

import bpy
import numpy as np
from mathutils.bvhtree import BVHTree

from . import body_inspect, form, history, views
from . import multires as mr
from .surface import MM


def axes(points):
    return np.asarray(points)[..., [0, 2, 1]]


def gather(obj, graph=None):
    ev = obj.evaluated_get(graph or bpy.context.evaluated_depsgraph_get())
    mesh = ev.data
    mesh.calc_loop_triangles()
    triangles = mr.get(mesh.loop_triangles, "vertices", "<i4", 3)
    slots = mr.get(mesh.loop_triangles, "material_index", "<i4")
    m = np.asarray(ev.matrix_world)
    p = (np.einsum("ij,kj->ik", mr.points(mesh), m[:3, :3]) + m[:3, 3]) * MM
    if not np.isfinite(p).all() or not len(p):
        raise ValueError("工作面含无效坐标 · " + obj.name)
    return p, triangles, slots


def tree(p, tri):
    # Consistent metre scale for Blender's intersection tolerances.
    return BVHTree.FromPolygons((p / 1000.0).astype("<f4"), tri, all_triangles=True)


def contacts(meshes, hidden):
    """Record the actual intersecting triangle pairs. Adjacent faces share vertices by design."""
    trees = {k: tree(p, t) for k, (p, t) in meshes.items()}
    issues = []
    for a, b in combinations_with_replacement(meshes, 2):
        if a == b == "rod":
            continue
        pa, fa = meshes[a]
        pb, fb = meshes[b]
        raw = trees[a].overlap(trees[b])
        if a == b:
            raw = [(i, j) for i, j in raw if i < j and not set(fa[i]).intersection(fb[j])]
        if not raw:
            continue
        issues.extend(regions(a, b, meshes, raw, hidden))
    return issues


def regions(a, b, meshes, raw, hidden):
    """Cluster intersections, also used by the frame-by-frame motion inspector."""
    pa, fa = meshes[a]
    pb, fb = meshes[b]
    issues = []
    ids = np.asarray(sorted(raw), dtype="<i4")
    c = 0.5 * (pa[fa[ids[:, 0]]].mean(1) + pb[fb[ids[:, 1]]].mean(1))
    # Separate distinct sites, so a cuff remains locatable even if fingers already touch.
    cells = np.floor(c / 60).astype(int)
    regions = {}
    for k, cell in enumerate(cells):
        regions.setdefault(tuple(cell), []).append(k)
    while regions:
        seed = next(iter(regions))
        stack = [seed]
        selected = []
        while stack:
            key = stack.pop()
            if key not in regions:
                continue
            selected.extend(regions.pop(key))
            stack.extend(k for k in regions if max(abs(i - j) for i, j in zip(k, key)) <= 1)
        centroid = c[selected].mean(0)
        pick = selected[np.argmin(np.linalg.norm(c[selected] - centroid, axis=1))]
        i, j = ids[pick]
        issues.append(
            {
                "parts": [a, b],
                "visible": a not in hidden and b not in hidden,
                "pairs": len(selected),
                "at": c[pick].round(4).tolist(),
                "bounds": [
                    c[selected].min(0).round(4).tolist(),
                    c[selected].max(0).round(4).tolist(),
                ],
                "triangles": [fa[i].tolist(), fb[j].tolist()],
            }
        )
    return issues


def candidates(rig):
    for o in rig.scene.objects:
        if o.type != "MESH" or o.hide_viewport:
            continue
        part = o.get("os_part")
        if o == rig.face:
            yield "skin", o
        elif o.get("os_fabric"):
            yield "fabric." + o["os_fabric"], o
        elif part in (
            "rod",
            "cape",
            "sleeve",
            "skirt",
            "eye",
            "attached",
            "port",
            "hair",
        ) and not o.get("os_retired"):
            if part in ("eye", "attached", "port", "hair") and o.hide_render:
                continue
            yield part, o


def scan(rig, frames, hook=None):
    sc = rig.scene
    state = rig.state()
    objects = list(candidates(rig))
    levels = state["display"]
    with mr.rest_copy(rig.face, copy=False) as tmp:
        rest = mr.real(tmp, None if levels == "plain" else levels, plain=levels == "plain")
    extent = np.ptp(rest, axis=0)
    foot = rest[:, 2] < rest[:, 2].min() + extent[2] * 0.12
    feet = {
        k: np.flatnonzero(foot & (rest[:, 0] * sgn > 0)) for k, sgn in (("Left", 1), ("Right", -1))
    }
    if not all(len(ids) for ids in feet.values()):
        raise ValueError("检查身体原点与竖直轴，左右足最低带不完整")
    available = sorted({k for k, _ in objects})
    shown = sorted({k for k, o in objects if not o.hide_render})
    if "guide" in state["show"]:
        shown.append("guide")
    hidden = set(available) - set(shown)
    selected = state["frame"]
    with body_inspect.evaluate_all(sc):
        result = []
        for number in frames:
            if not sc.frame_start <= number <= sc.frame_end:
                raise ValueError("检查帧不在动作范围内")
            sc.frame_set(number)
            graph = bpy.context.evaluated_depsgraph_get()
            meshes = {}
            row = {"frame": number, "occlusion": {}, "marks": {}, "low": {}, "fingers": {}}
            for k, o in objects:
                p, tri, slots = gather(o, graph)
                if hook:
                    hook(k, o, p, tri, slots)
                if k not in ("skin", "rod", "sleeve", "skirt", "cape") and not k.startswith(
                    "fabric."
                ):
                    continue
                if k in meshes:
                    raise ValueError("重名检测层 · " + k)
                meshes[k] = (p, tri)
                row["low"][k] = float(np.round(p[:, 2].min(), 5))
                if k == "rod":
                    row["rod"] = {"base": p[p[:, 2].argmin()].round(4).tolist()}
            current = meshes["skin"][0]
            if len(current) != len(rest):
                raise ValueError("动作改变了工作面的点序")
            row["feet"] = {}
            for key, ids in feet.items():
                j = ids[current[ids, 2].argmin()]
                row["feet"][key] = {"low": current[j].round(5).tolist(), "index": int(j)}
            if state["marks"]:
                with mr.evaluated(rig.face, 0) as mesh:
                    cage = mr.points(mesh) * MM
                    row["marks"] = {
                        name: cage[i].round(5).tolist() for name, i in state["marks"].items()
                    }
            row["crossings"] = contacts(meshes, hidden)
            result.append(row)
    primary = frames.index(selected) if selected in frames else 0
    return {
        "format": "old-sea-body-measure/2",
        "subject": state["name"],
        "unit": "mm",
        "pose": state["pose"],
        "axis": "+X left, +Y anterior, +Z up",
        "view": sc["os_view"],
        "fps": sc.render.fps / sc.render.fps_base,
        "frame": primary + 1,
        "shown": shown,
        "source_frame": selected,
        "sampled": frames,
        "frames": result,
        "available": available,
        "level": levels,
        "origin": state["source"],
        "skin": rig.face.name,
        "camera": [list(row) for row in sc.camera.matrix_world],
        "static": {"mm": dict(zip(("width", "depth", "height"), extent.round(4).tolist()))},
        "unmounted": state.get("unmounted", {}),
        "colliders": sorted(meshes),
    }


@contextmanager
def alternate(rig, folder):
    """Append the exact parent scene, including native grids and its own armature, for A/B."""
    if not folder:
        yield None
        return
    path, record = history.checked(folder)
    if record["source"]["identity"] != rig.model.stamp:
        raise ValueError("需要同一个分层起点，不能跨来源比较")
    win = bpy.context.window
    before = set(bpy.data.user_map())
    try:
        with bpy.data.libraries.load(str(path / "edit.blend"), link=False) as (src, dest):
            if len(src.scenes) != 1:
                raise ValueError("对照需要单一场景")
            dest.scenes = list(src.scenes)
        sc = dest.scenes[0]
        win.scene = sc
        bpy.context.view_layer.update()
        if "os_form" not in sc:
            raise ValueError("对照 A 缺少分层资料")
        other = form.FormRig(sc)
        other.guard()
        if other.state() != form.load_recipe(path / "study.json"):
            raise ValueError("对照 A 与版本记录不对应")
        aa, bb = sc.render, rig.scene.render
        if (
            abs(aa.fps / aa.fps_base - bb.fps / bb.fps_base) > 1.0e-7
            or other.state()["pose"] != rig.state()["pose"]
            or (sc.frame_start, sc.frame_end) != (rig.scene.frame_start, rig.scene.frame_end)
            or (aa.frame_map_old, aa.frame_map_new) != (bb.frame_map_old, bb.frame_map_new)
            or sc.frame_subframe
            or rig.scene.frame_subframe
        ):
            raise ValueError("对照需要相同动作来源、帧范围与时间基")
        if sc.frame_current != rig.scene.frame_current and not hasattr(rig, "chosen_frame"):
            raise ValueError("两版停帧不同。请显式指定 --frame 同步临时副本")
        other.saved_frame = sc.frame_current
        sc.frame_set(rig.scene.frame_current)
        win.scene = rig.scene
        yield other
    finally:
        win.scene = rig.scene
        # Only remove data created by the appended scene. Keep render results and editor UI.
        extra = {
            item
            for item in set(bpy.data.user_map()) - before
            if not isinstance(
                item,
                (bpy.types.Image, bpy.types.Screen, bpy.types.WorkSpace, bpy.types.WindowManager),
            )
        }
        if extra:
            bpy.data.batch_remove(ids=extra)
        bpy.context.view_layer.update()


@contextmanager
def use_scene(scene):
    win = bpy.context.window
    original = win.scene
    try:
        win.scene = scene
        bpy.context.view_layer.update()
        yield
    finally:
        win.scene = original
        bpy.context.view_layer.update()


def light_pair(rig, other):
    """Copy the B lens and lighting to the temporary A scene, never the pose or mesh."""
    from . import revisions

    a, b = other.scene, rig.scene
    revisions.put(a.camera.data, revisions.props(b.camera.data, revisions.CAMERA))
    a.camera.matrix_world = b.camera.matrix_world.copy()
    lights = [o for o in a.objects if o.type == "LIGHT"]
    for obj in b.objects:
        if obj.type != "LIGHT":
            continue
        lamp = next(
            (o for o in lights if o.name == obj.name or o.name.startswith(obj.name + ".")), None
        )
        if not lamp:
            raise ValueError("对照场景的灯不一致")
        lights.remove(lamp)
        lamp.matrix_world = obj.matrix_world.copy()
        lamp.hide_render = obj.hide_render
        revisions.put(lamp.data, revisions.props(obj.data, revisions.LIGHT))
        lamp.data.color = obj.data.color
    if lights:
        raise ValueError("对照场景多出灯光")
    views.set_layers(a, b["os_style"])
    a.world = b.world
    revisions.put(a.view_settings, revisions.props(b.view_settings, revisions.DISPLAY))


def pack(rig, other=None):
    """Use the existing body viewer and its quantisation; keep original frame numbers."""
    blob = bytearray()
    labels = {
        "skin": "身体",
        "eye": "眼部",
        "guide": "地面",
        "attached": "附件",
        "port": "接入附件",
        "hair": "发组",
        "rod": "杆",
        "skirt": "原试下摆",
        "cape": "原试肩披",
        "sleeve": "原试袖",
    }

    def put(array, dtype):
        while len(blob) % 4:
            blob.append(0)
        start = len(blob)
        blob.extend(np.ascontiguousarray(array, dtype=dtype).tobytes())
        return [start, array.size]

    def take(target):
        parts = {}

        def capture(k, obj, xyz, tri, slots):
            if obj.name not in parts:
                labels.setdefault(k, k.removeprefix("fabric."))
                idx = [(int(i), tri[slots == i]) for i in np.unique(slots)]
                roles = {
                    "skin": [9, 12, 11, 12, 13]
                    if len(slots) and slots.max() < 2
                    else [9, 10, 11, 12, 13],
                    "hair": [2],
                    "eye": [12] * 4,
                    "rod": [14, 15],
                    "skirt": [18],
                    "cape": [16],
                    "sleeve": [17],
                }.get(k, [16 + len(parts) % 3] if k.startswith("fabric.") else [12])
                if k.startswith("fabric.") and obj.get("os_mat_0"):
                    r, g, b = obj["os_mat_0"].diffuse_color[:3]
                    roles = [17 if r > g else 16 if g > b else 18]
                roles.extend([roles[-1]] * max(0, int(slots.max()) + 1 - len(roles)))
                parts[obj.name] = {
                    "id": obj.name,
                    "group": k,
                    "roles": roles,
                    "targets": [],
                    "offsets": [],
                    "steps": [],
                    "samples": [],
                    "faces": [[i, put(f, "<u4")] for i, f in idx],
                }
                surface = obj.evaluated_get(bpy.context.evaluated_depsgraph_get()).data
                attr = surface.attributes.get("OS.Inspection")
                if k == "skin" and attr and attr.domain == "POINT":
                    # Preserve the continuous display cut rather than the original slot IDs.
                    dist = np.clip(mr.get(attr.data, "value", "<f4"), -8.0, 8.0)
                    parts[obj.name]["cut"] = put(np.rint(dist * 4095), "<i2")
            entry = parts[obj.name]
            # Fit each moving part in its own range. A moving rod can swing well
            # outside the bounds of the first frame. Contacts use unquantised points.
            points = axes(xyz)
            centre = (points.min(0) + points.max(0)) * 0.5
            step = max(0.0001, float(np.abs(points - centre).max()) / 32766.0)
            entry["step"] = entry.get("step", step)
            entry["offsets"].append(centre.tolist())
            entry["steps"].append(step)
            encoded = np.rint((points - centre) / step)
            entry["samples"].append(put(encoded, "<i2"))

        with use_scene(target.scene):
            frames = sorted({*getattr(rig, "samples", []), target.scene.frame_current})
            report = scan(target, frames, capture)
            report["stored_frame"] = getattr(target, "saved_frame", target.state()["frame"])
        for entry in parts.values():
            entry["base"] = entry["samples"][0]
            if len(entry["samples"]) == 1:
                entry["samples"] = None
        return report, list(parts.values())

    models = []
    previous = None
    if other:
        previous, parts = take(other)
        models.append(parts)
    current, parts = take(rig)
    models.append(parts)
    sc = rig.scene
    centres = {k: axes(np.array(views.centre(sc, k)) * MM).tolist() for k in views.BODY}
    return (
        current,
        {
            "base": "body",
            "native": True,
            "cameras": views.BODY,
            "centers": centres,
            "parts": models,
            "other": previous,
            "style": sc["os_style"],
            "projection": sc.camera.data.type,
            "labels": labels,
            "notice": sc.get("os_asset_notice", "外部工程").split("\n")[0],
        },
        b64encode(zlib.compress(blob, 5)).decode("ascii"),
    )
