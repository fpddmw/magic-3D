"""Offline review pages for one editable rig or a project's recorded comparison frames."""

import json
import os
import zlib
from base64 import b64encode
from pathlib import Path
from uuid import uuid4

import bpy
import numpy as np

from . import bases, measure
from . import history as h
from .files import load_recipe
from .model import stable
from .rig import TEMP, coords
from .surface import MM
from .transfer import ROOT
from .views import BODY, VIEWS

TEMPLATE = ROOT / "review"


def indices(mesh):
    mesh.calc_loop_triangles()
    tris = mesh.loop_triangles
    material = np.empty(len(tris), dtype=np.int32)
    data = np.empty(len(tris) * 3, dtype=np.int32)
    tris.foreach_get("material_index", material)
    tris.foreach_get("vertices", data)
    triangles = data.reshape(-1, 3)
    return [(int(m), triangles[material == m]) for m in np.unique(material)]


def smooth_mesh(obj, alternate=None):
    """Sample Blender subdivision on an isolated cage. Each key goes through the same linear operator."""
    keys = obj.data.shape_keys.key_blocks if obj.data.shape_keys else []
    # Unevaluated copy preserves Blender's edge order (which from_pydata
    # regenerates). Subdivision appends edge vertices in that same order.
    mesh = bpy.data.meshes.new_from_object(obj)
    source = obj.data.vertices
    proxy = bpy.data.objects.new("Review", mesh)
    bpy.context.scene.collection.objects.link(proxy)
    try:
        modifier = proxy.modifiers.new("Preview", "SUBSURF")
        modifier.levels = 1
        proxy.hide_render = True
        dg = bpy.context.evaluated_depsgraph_get()
        results = {}
        co = np.empty(len(mesh.vertices) * 3, dtype=np.float32)
        steps = list(keys) or [None]
        if alternate is not None:
            steps.append("comparison")
        for i, k in enumerate(steps):
            if isinstance(k, str):
                co[:] = (alternate / MM).ravel()
            else:
                (k.data if k else source).foreach_get("co", co)
            mesh.vertices.foreach_set("co", co)
            mesh.update()
            dg.update()
            ev = proxy.evaluated_get(dg)
            geo = ev.to_mesh()
            if i == 0:
                triangles = indices(geo)
            results[k if isinstance(k, str) else k.name if k else "Basis"] = coords(geo.vertices)
            ev.to_mesh_clear()
        return triangles, results
    finally:
        bpy.data.objects.remove(proxy, do_unlink=True)
        bpy.data.meshes.remove(mesh)


def local_mesh(obj):
    keys = obj.data.shape_keys
    if keys:
        positions = {k.name: coords(k.data) for k in keys.key_blocks}
    else:
        positions = {"Basis": coords(obj.data.vertices)}
    return indices(obj.data), positions


def other_shape(rig, recipe):
    """Resolve a complete alternate including differently locked and sculpted layers."""
    if recipe is None:
        return {}
    keys, values = rig.model.compile(recipe)
    mix = [(k, k.amount(values)) for k in keys if k.amount(values)]
    out = {rig.face.name: rig.model.surface.rest.copy()}
    for k, w in mix:
        out[rig.face.name] += k.delta * w
    for obj, rest, binding in rig.follow:
        points = rest.copy()
        for k, w in mix:
            d = binding.for_key(k) if hasattr(binding, "for_key") else binding.project(k.delta)
            if np.max(abs(d)) > 0.0001:
                points += d * w
        out[obj.name] = points
    return out


def encode(rig, comparison=None):
    """Millimetres in portrait coordinates X/right, Y/up, Z/anterior. Per-key sparse local vectors."""
    buf = bytearray()

    def put(values, dtype):
        while len(buf) % 4:
            buf.append(0)
        start = len(buf)
        buf.extend(np.ascontiguousarray(values, dtype=dtype).tobytes())
        return [start, values.size]

    state = rig.state()
    factors = {k.name: k.factors for k in rig.current_keys}
    alt = other_shape(rig, comparison)
    if alt:
        factors["comparison"] = (("comparison", 0),)
    content = {
        "recipe": state,
        "face": rig.face.name,
        "channels": list(rig.model.spec.values()),
        "factors": factors,
        "parts": [],
        "style": rig.scene.get("os_style", "full"),
        "examples": [],
    }
    sample_file = ROOT / "recipes/mix.json"
    if not rig.model.profile.get("native") and sample_file.is_file():
        sample = json.loads(sample_file.read_text())
        if set(sample["controls"]) <= rig.model.spec.keys():
            content["examples"].append(sample)
    content["base"] = rig.model.profile.get("native", "c1")
    if content["base"] in ("mpfb", "gnm"):
        code = content["base"]
        content["attribution"] = {
            "info": rig.model.profile["source_info"],
            "license": bases.notice(code),
        }
    content["inspection"] = measure.report(rig)
    content["cameras"] = VIEWS
    ids = list(measure.index(rig).values())
    points = {k.name: k.delta[ids].tolist() for k in rig.current_keys}
    rest = rig.model.surface.rest[ids]
    if alt:
        points["comparison"] = (alt[rig.face.name][ids] - rest).tolist()
        content["alternate"] = comparison["name"]
        content["alternateInputs"] = {
            "controls": comparison["controls"],
            "layers": [
                {k: op.get(k) for k in ("name", "tool", "weight", "degrees")}
                for op in comparison["layers"]
            ],
        }
    content["inspection"]["drivers"] = {"basis": rest.tolist(), "offsets": points}
    rails = {}
    for kind in ("lid_edges", "lip_edges"):
        for half, rows in rig.model.profile.get(kind, {}).items():
            for side, row in enumerate(rows):
                offsets = {
                    k.name: k.delta[row].round(6).tolist()
                    for k in rig.current_keys
                    if np.any(k.delta[row])
                }
                if alt:
                    offsets["comparison"] = (
                        (alt[rig.face.name][row] - rig.model.surface.rest[row]).round(6).tolist()
                    )
                rails[f"{kind}.{half}.{side}"] = {
                    "basis": rig.model.surface.rest[row].round(6).tolist(),
                    "offsets": offsets,
                }
    content["inspection"]["rails"] = rails
    if measure.reference(rig.scene):
        content["referenceImage"] = rig.scene["os_plate"]
    edits = [k.delta for k in rig.current_keys if k.name.startswith("edit_")]
    if edits:
        importance = np.linalg.norm(edits, axis=2).sum(axis=0) ** 2
        if importance.sum() > 1.0e-8:
            center = np.average(rig.model.surface.rest, weights=importance, axis=0)
            yaw = np.clip(-np.rad2deg(np.arctan2(center[0], center[1])), -78.0, 78.0)
            content["focus"] = [round(float(yaw), 1), float(center[2])]
    for obj in rig.scene.objects:
        if obj.type != "MESH" or obj.name == TEMP:
            continue
        smooth = len(obj.data.materials) <= 1 and any(
            m.type == "SUBSURF" and m.show_viewport and m.levels for m in obj.modifiers
        )
        other = alt.get(obj.name)
        tris, positions = smooth_mesh(obj, other) if smooth else local_mesh(obj)
        if not smooth and other is not None:
            positions["comparison"] = other
        transform = np.array(obj.matrix_world)
        base = positions.pop("Basis")

        def world(p, matrix=transform):
            blender = np.einsum("ij,kj->ik", p * [1.0, -1.0, 1.0], matrix[:3, :3])
            if not np.isfinite(blender).all():
                raise ValueError("Non-finite geometry")
            return blender[:, [0, 2, 1]] * [1.0, 1.0, -1.0]

        points = world(base) + transform[[0, 2, 1], 3] * [1000.0, 1000.0, -1000.0]
        step = max(0.01, float(np.max(abs(points))) / 32766.0)
        part = {
            "id": obj.name,
            "base": put(np.rint(points / step), "<i2"),
            "step": step,
            "faces": [(m, put(tri, "<u4")) for m, tri in tris],
            "targets": [],
        }
        for name, pts in positions.items():
            delta = world(pts - base)
            scale = max(0.001, float(np.max(abs(delta))) / 32766.0)
            quantized = np.rint(delta / scale)
            ids = np.flatnonzero(np.any(quantized != 0, axis=1))
            if len(ids) and name in factors:
                part["targets"].append([name, put(ids, "<u4"), put(quantized[ids], "<i2"), scale])
        content["parts"].append(part)
    return content, b64encode(zlib.compress(buf, 6)).decode("ascii")


def publish(rig, path, comparison=None, plates=None):
    if rig.scene.objects.get(TEMP) or bpy.context.mode != "OBJECT":
        raise ValueError("Finish the sculpt first")
    meta, body = encode(rig, comparison)
    meta["plates"] = plates or []
    desc = json.dumps(meta, ensure_ascii=False, allow_nan=False, separators=(",", ":")).replace(
        "<", r"\u003c"
    )
    source = (TEMPLATE / "index.html").read_text()
    page = source.replace("/*@style*/", (TEMPLATE / "desk.css").read_text())
    script = (
        (TEMPLATE / "desk.js")
        .read_text()
        .replace("/*@inspection*/", (TEMPLATE / "inspection.js").read_text())
        .replace("/*@mesh*/", (TEMPLATE / "mesh.js").read_text())
    )
    page = page.replace("/*@app*/", script)
    page = page.replace("@binary@", body).replace("@metadata@", desc)
    with path.open("x", encoding="utf8") as out:
        out.write(page)


def changes(old, new, labels):
    def values(study):
        data = {labels.get(k, k): round(v, 5) for k, v in study["controls"].items()}
        data.update(
            {
                f"{i + 1} · {layer['name']}": round(layer["weight"], 5)
                for i, layer in enumerate(study["layers"])
            }
        )
        if study.get("profile") == "old_sea_studio":
            data.update(
                {
                    "动作": study["pose"],
                    "帧": study["frame"],
                    "视口": str(study["display"]),
                    "控制点数": study["geometry"]["points"],
                    "接合次数": len(study["joins"]),
                    "可见": "、".join(study["show"]),
                    "撤下": "、".join(study.get("unmounted", {})) or "无",
                }
            )
            for name, rec in study["pattern"].items():
                status = "包覆"
                if rec["solve"]:
                    status = f"落布 {rec['solve']['steps']} 步"
                data[f"{name} · 试穿"] = f"第 {rec['frame']} 帧 · {status}"
                data[f"{name} · 纸样"] = h.digest(stable(rec["spec"]).encode())[:10]
                data[f"{name} · 支撑"] = "、".join(rec["support"]) or "无"
                for i, fold in enumerate(rec["folds"], 1):
                    label = fold["op"].get("name") or "布面修形"
                    data[f"{name} · {i} {label}"] = round(fold["weight"], 5)
                data[f"{name} · 解算与编辑"] = rec["signature"][:10]
            for name, item in study.get("proxies", {}).items():
                data[f"{name} · MHCLO 间隙 mm"] = item["offset_mm"]
                data[f"{name} · 贴合网格"] = item["mesh"][:10]
        if study.get("profile") == "old_sea_body":
            data.update(
                {
                    "动作": study["pose"],
                    "帧": study["frame"],
                    "可见": "、".join(study["show"]),
                    "只读参照": study["reference"],
                    "点号": stable(study["marks"]),
                    "落布": "、".join(study["pattern"].get("drape", {})) or "无",
                    "纸样与落布记录": h.digest(stable(study["pattern"]).encode())[:10],
                }
            )
        data["锁定区域"] = "、".join(study["locks"]) or "无"
        return data

    a, b = values(old), values(new)
    rows = [
        [k, a.get(k, "—"), b.get(k, "—")] for k in dict.fromkeys([*a, *b]) if a.get(k) != b.get(k)
    ]
    for i, (left, right) in enumerate(zip(old["layers"], new["layers"])):

        def settings(layer):
            return {k: v for k, v in layer.items() if k not in ("weight", "name")}

        if settings(left) != settings(right):
            rows.append([str(i + 1) + " · 操作参数", left["tool"], right["tool"] + "（已变）"])
    return rows


def latest_desk(folder, rec):
    """Local convenience link only. A desk is never counted as a verified comparison shot."""
    project = folder.parent.parent
    root = project / "inspections" / folder.name
    if root.is_symlink() or root.parent.is_symlink() or not root.is_dir():
        return None
    try:
        pages = sorted(
            root.glob("*/measure.json"), key=lambda path: path.stat().st_mtime_ns, reverse=True
        )
    except OSError:
        return None
    for path in pages:
        page = path.with_name("desk.html")
        if any(p.is_symlink() for p in (path, page, path.parent)):
            continue
        try:
            report = load_recipe(path)
            if (
                report.get("source_key") == rec["key"]
                and report.get("identity") == rec["source"]["identity"]
                and report.get("study") == load_recipe(folder / "study.json")
                and report.get("desk_sha256") == h.checksum(page)
            ):
                return page.relative_to(project).parts
        except (OSError, ValueError, TypeError):
            continue
    return None


def card(folder, verified, local=True):
    rec = h.read(folder)
    src = rec["source"]
    parent = src["parent"]
    setup = src["setup"]
    entry = {
        "id": src["id"],
        "name": src["name"],
        "at": src["at"],
        "state": rec["state"],
        "parent": parent and parent["id"],
        "key": rec["key"][:12],
        "origin": src["origin"],
        "required": src["required"],
        "notes": rec["notes"],
        "events": rec["events"],
        "manual": [],
        "issues": h.audit(folder, rec, verified),
        "changes": [],
        "images": {},
        "bad": {},
        "pose": setup["view"],
        "body": setup.get("body"),
        "projection": setup["camera"]["data"]["type"],
        "light": setup.get("lighting", "follow"),
        "soft": setup["soft"],
        "style": setup["style"],
        "renderer": src["render"],
        "lens": setup["camera"]["data"]["lens"],
        "blender": src["blender"],
    }
    if parent and not any(i.startswith("无法复查源件") for i in entry["issues"]):
        old = folder.parent / parent["id"] / "study.json"
        if old.exists():
            entry["changes"] = changes(
                load_recipe(old), load_recipe(folder / "study.json"), src["labels"]
            )
    if local and not any(i.startswith("无法复查源件") for i in entry["issues"]):
        entry["desk"] = latest_desk(folder, rec)
    photos, entry["bad"] = h.shots(folder, rec, dict.fromkeys([*src["required"], *rec["images"]]))
    for key, data in photos.items():
        pic = rec["images"][key]
        entry["images"][key] = {
            "src": b64encode(data).decode("ascii"),
            "shot": pic["sha256"][:12],
            "style": pic["setup"]["style"],
            "soft": pic["setup"]["soft"],
            "projection": pic["setup"]["camera"]["data"]["type"],
            "light": pic["setup"].get("lighting", "follow"),
            "conditions": h.digest(stable(pic["setup"]).encode()),
        }
    for item in rec["manual"]:
        try:
            data = h.image_path(folder, item["file"]).read_bytes()
        except (ValueError, OSError):
            data = b""
        ok = data.startswith(h.PNG) and h.digest(data) == item["sha256"]
        entry["manual"].append(
            {"name": item["name"], "src": b64encode(data).decode("ascii") if ok else ""}
        )
    return entry


def publish_history(project, focus=None, out=None, view=None):
    """Portable read-only snapshot. Never write display data back into a revision."""
    project = Path(project).expanduser().resolve()
    entries = []
    verified = set()
    for folder in h.folders(project):
        try:
            entries.append(card(folder, verified, not out))
        except (OSError, ValueError, KeyError, TypeError, AttributeError) as exc:
            entries.append({"id": folder.name, "at": "", "parent": None, "fault": str(exc)})
    if not entries:
        raise ValueError("工程内没有版本 · " + str(project))
    if focus and not any(e["id"] == focus for e in entries):
        raise ValueError("找不到指定的版本 · " + focus)
    entries.sort(key=lambda v: (v["at"], v["id"]))
    data = {
        "project": project.name,
        "at": h.now(),
        "focus": focus,
        "view": view,
        "entries": entries,
        "status": h.STATUS,
        "local": not out,
        "views": {
            k: v[0] for k, v in (BODY if any(e.get("body") for e in entries) else VIEWS).items()
        },
    }
    payload = json.dumps(data, ensure_ascii=False, allow_nan=False, separators=(",", ":")).replace(
        "<", r"\u003c"
    )
    html = (TEMPLATE / "history.html").read_text()
    html = html.replace("/*@style*/", (TEMPLATE / "history.css").read_text())
    html = html.replace("/*@app*/", (TEMPLATE / "history.js").read_text()).replace(
        "@metadata@", payload
    )
    if out:
        path = Path(out).expanduser().resolve()
        if path.suffix.lower() != ".html":
            raise ValueError("导出请使用新的 .html 路径")
        with path.open("x", encoding="utf8") as f:
            f.write(html)
        return path
    path = project / "history.html"
    if path.is_symlink():
        raise ValueError("检视页路径不能是链接")
    if path.exists():
        with path.open("rb") as f:
            if b"<!-- old-sea-history -->" not in f.read(100):
                raise FileExistsError("已有其他同名文件，未覆盖 · " + str(path))
    tmp = project / (".history-" + uuid4().hex)
    try:
        with tmp.open("x", encoding="utf8") as f:
            f.write(html)
        os.replace(tmp, path)
    finally:
        tmp.unlink(missing_ok=True)
    return path


def body_samples(rig, comparison):
    """Pack evaluated figure samples for the shared viewer. No solver or driver in the browser."""
    from . import body_inspect, views

    original = rig.state()
    sc = rig.scene
    blob = bytearray()

    def put(a, dtype):
        while len(blob) % 4:
            blob.append(0)
        start = len(blob)
        blob.extend(np.ascontiguousarray(a, dtype=dtype).tobytes())
        return [start, a.size]

    def sample_study():
        objects = [
            o
            for o in sc.objects
            if o.type == "MESH"
            and o.get("os_part")
            and o.get("os_part") != "guide"
            and (o["os_part"] != "ref" or not o.hide_render)
        ]
        frames = {o.name: [] for o in objects}

        def sample(i):
            for obj in objects:
                if i > 1 and obj["os_part"] == "ref":
                    continue
                v = body_inspect.world_points(obj)[:, [0, 2, 1]] * [1000, 1000, -1000]
                if not np.isfinite(v).all():
                    raise ValueError("预览含非有限坐标")
                frames[obj.name].append(v.astype("<f4"))

        report = body_inspect.scan(rig, True, sample)
        parts = []
        for obj in objects:
            group = obj["os_part"]
            roles = {
                "skin": [9, 10, 11, 12, 13],
                "eye": [12, 12, 12],
                "rod": [14, 15],
                "cape": [16],
                "sleeve": [17],
                "skirt": [18],
                "ref": [12, 10, 9],
            }[group]
            raw = np.asarray(frames.pop(obj.name))
            step = max(0.025, float(np.max(abs(raw))) / 32766.0)
            packed = [put(np.rint(points / step), "<i2") for points in raw]
            parts.append(
                {
                    "id": obj.name,
                    "group": group,
                    "roles": roles,
                    "targets": [],
                    "step": step,
                    "base": packed[0],
                    "samples": packed if len(packed) > 1 else None,
                    "faces": [[m, put(tris, "<u4")] for m, tris in indices(obj.data)],
                }
            )
        return report, parts

    comparison_report = None
    meshes = []
    if comparison:
        try:
            rig.update(comparison)
            comparison_report, other = sample_study()
            meshes.append(other)
        finally:
            rig.update(original)
    report, current = sample_study()
    meshes.append(current)
    centers = {
        k: (np.array(views.centre(sc, k))[[0, 2, 1]] * [1000, 1000, -1000]).tolist() for k in BODY
    }
    return (
        report,
        {
            "base": "body",
            "cameras": BODY,
            "centers": centers,
            "parts": meshes,
            "other": comparison_report,
            "style": sc["os_style"],
            "projection": sc.camera.data.type,
            "labels": body_inspect.LABELS,
            "notice": sc["os_asset_notice"].split("\n")[0],
        },
        b64encode(zlib.compress(blob, 5)).decode("ascii"),
    )


def publish_body(path, meta, binary, report, plates):
    """The same inspection record drives the interactive motion view and source-image pairs."""
    from . import views

    meta.update(current=report, plates=plates, lights=views.LIGHTS)
    html = (TEMPLATE / "body.html").read_text()
    script = (
        (TEMPLATE / "body.js").read_text().replace("/*@mesh*/", (TEMPLATE / "mesh.js").read_text())
    )
    html = html.replace("/*@app*/", script).replace("@binary@", binary)
    desc = json.dumps(meta, ensure_ascii=False, allow_nan=False, separators=(",", ":")).replace(
        "<", r"\u003c"
    )
    with path.open("x", encoding="utf8") as out:
        out.write(html.replace("@metadata@", desc))
