"""Editable landmark records, head-space calipers and rigid image registration, in mm."""

from base64 import b64encode, b64decode
import hashlib
import json
from pathlib import Path

import numpy as np

from . import bases
from .surface import MM, bounded, reject_extra

POINTS = {
    "crown": "颅顶",
    "brow_l": "左眉弓",
    "brow_r": "右眉弓",
    "medial_l": "左内眦",
    "lateral_l": "左外眦",
    "medial_r": "右内眦",
    "lateral_r": "右外眦",
    "root": "鼻根",
    "tip": "鼻尖",
    "base": "鼻底",
    "upper": "上唇缘",
    "lower": "下唇缘",
    "chin": "颏尖",
}
MEASURES = {
    "height": ("颅顶至颏尖", "mm", "Z · 颅顶 − 颏尖"),
    "width": ("外眦间宽", "mm", "X · 左外眦 − 右外眦"),
    "gap": ("内眦间宽", "mm", "X · 左内眦 − 右内眦"),
    "depth": ("鼻尖前突", "mm", "Y · 鼻尖 − 鼻根"),
    "mouth": ("唇缝深度", "mm", "Y · 上下唇缘中点"),
    "seam": ("唇缘间距", "mm", "上下唇缘中点标记的三维距离，非最小缝宽"),
    "tilt_l": ("左眼倾角", "°", "XZ · 左内眦为顶点，向外水平线 → 内眦至外眦连线，向上为正"),
    "tilt_r": ("右眼倾角", "°", "XZ · 右内眦为顶点，向外水平线 → 内眦至外眦连线，向上为正"),
    "nasal": ("鼻尖夹角", "°", "YZ · 鼻尖为顶点，指向鼻根和鼻底两条射线的夹角"),
}


def index(rig):
    ids = dict(bases.markers(rig.model.profile))
    changes = json.loads(rig.scene.get("os_marks", "{}"))
    for k, i in changes.items():
        if k not in ids or type(i) != int or not 0 <= i < rig.model.surface.n:
            raise ValueError("标点与控制网不符")
        ids[k] = i
    return ids


def remark(rig, key, vertex):
    marks = json.loads(rig.scene.get("os_marks", "{}"))
    if key not in POINTS:
        raise ValueError("未知标点")
    if vertex is None:
        marks.pop(key, None)
    elif type(vertex) == int and 0 <= vertex < rig.model.surface.n:
        marks[key] = vertex
    else:
        raise ValueError("请先拾取控制点")
    rig.scene["os_marks"] = json.dumps(marks)


def angle(a, b, c, plane=(1, 2)):
    rays = np.asarray([a - b, c - b])[:, list(plane)]
    if min(np.linalg.norm(rays, axis=1)) < 1e-7:
        return None
    u, v = rays
    return float(np.degrees(np.arctan2(abs(u[0] * v[1] - u[1] * v[0]), u @ v)))


def values(p):
    def tilt(side):
        v = p["lateral_" + side] - p["medial_" + side]
        x = v[0] * (1 if side == "l" else -1)
        if x <= 1e-6:
            return None
        return float(np.degrees(np.arctan2(v[2], x)))

    return {
        "height": float(p["crown"][2] - p["chin"][2]),
        "width": float(p["lateral_l"][0] - p["lateral_r"][0]),
        "gap": float(p["medial_l"][0] - p["medial_r"][0]),
        "depth": float(p["tip"][1] - p["root"][1]),
        "mouth": float((p["upper"][1] + p["lower"][1]) / 2),
        "seam": float(np.linalg.norm(p["upper"] - p["lower"])),
        "tilt_l": tilt("l"),
        "tilt_r": tilt("r"),
        "nasal": angle(p["root"], p["tip"], p["base"]),
    }


def section(points, triangles, axis, cut):
    """Actual plane intersections as independent segments, including cavities. Never join islands."""
    v = points[:, axis] - cut
    signs = v[triangles] >= 0
    tri = triangles[signs.any(1) & ~signs.all(1)]
    end = np.roll(tri, -1, axis=1)
    crossing = (v[tri] >= 0) != (v[end] >= 0)
    a, b = tri[crossing], end[crossing]
    f = v[a] / (v[a] - v[b])
    p = points[a] + (points[b] - points[a]) * f[:, None]
    segments = p.reshape(-1, 2, 3)
    return segments[np.linalg.norm(segments[:, 0] - segments[:, 1], axis=1) > 1e-7]


def surface_slice(rig, axis, mm):
    """Intersect the evaluated viewport surface after subdivision, in local head coordinates."""
    import bpy
    from .rig import coords

    owner = rig.face.evaluated_get(bpy.context.evaluated_depsgraph_get())
    geo = owner.to_mesh()
    try:
        geo.calc_loop_triangles()
        ids = np.empty(3 * len(geo.loop_triangles), dtype=np.int32)
        geo.loop_triangles.foreach_get("vertices", ids)
        pts = coords(geo.vertices)
        return section(pts, ids.reshape(-1, 3), axis, mm)
    finally:
        owner.to_mesh_clear()


def projected(scene, points, size):
    """Blender film gate in pixels. Origin top left. Includes shift, roll and perspective."""
    from bpy_extras.object_utils import world_to_camera_view
    from mathutils import Vector

    out = []
    for p in points:
        v = world_to_camera_view(scene, scene.camera, Vector(p / MM))
        if v.z <= 0:
            raise ValueError("标点在相机后方，无法叠合")
        out.append([v.x * size, (1 - v.y) * size])
    return np.array(out)


def similarity(xy, target):
    """One least-squares scale, rotation and translation. No anisotropic scale or reflection."""
    p, q = np.asarray(xy, float), np.asarray(target, float)
    if p.ndim != 2 or p.shape[1] != 2 or p.shape != q.shape or len(p) < 2:
        raise ValueError("整图对齐至少需要两个对应点")
    x, y = p - p.mean(0), q - q.mean(0)
    den = (x * x).sum()
    if den < 1e-8:
        raise ValueError("对应点重合")
    a = (x * y).sum() / den
    b = (x[:, 0] @ y[:, 1] - x[:, 1] @ y[:, 0]) / den
    if np.hypot(a, b) < 1e-7:
        raise ValueError("无法求单一整图相似变换")
    matrix = np.array([[a, -b], [b, a]])
    offset = q.mean(0) - matrix @ p.mean(0)
    errors = np.linalg.norm(p @ matrix.T + offset - q, axis=1)
    return {
        "matrix": matrix.tolist(),
        "offset": offset.tolist(),
        "rms_px": float(np.mean(errors**2) ** 0.5),
        "scale": float(np.hypot(a, b)),
        "degrees": float(np.degrees(np.arctan2(b, a))),
        "errors_px": errors.tolist(),
    }


def reference(scene):
    return json.loads(scene.get("os_reference", "null"))


def install_card(scene, path):
    """Read an external brief into this project only. Keep original bytes, not a stretched derivative."""
    import bpy
    from .views import VIEWS

    path = Path(path)
    if path.suffix.lower() in (".png", ".jpg", ".jpeg"):
        card = {
            "image": path.name,
            "label": path.stem,
            "view": scene.get("os_view", "front"),
            "estimate": None,
            "uncertainty": None,
            "confidence": "unknown",
        }
    else:
        card = json.loads(path.read_text())
    reject_extra(
        card, "image label crop view estimate uncertainty confidence points targets source_sha256 size"
    )
    src = path.parent / card["image"]
    if src.suffix.lower() not in (".jpg", ".jpeg", ".png"):
        raise ValueError("参照须为 PNG 或 JPEG")
    packed = reference(scene)
    reuse = not src.is_file() and packed and card.get("source_sha256") == packed["source_sha256"]
    if not reuse and not src.is_file():
        raise ValueError("缺少与参照卡同目录的原图。也可先在当前工程载入该原图")
    raw = b64decode(scene["os_plate"], validate=True) if reuse else src.read_bytes()
    sha = hashlib.sha256(raw).hexdigest()
    if card.get("source_sha256", sha) != sha:
        raise ValueError("参照原件已改变")
    if reuse:
        w, h = packed["size"]
    else:
        img = bpy.data.images.load(str(src), check_existing=False)
        try:
            w, h = img.size
        finally:
            bpy.data.images.remove(img)
    if min(w, h) < 1:
        raise ValueError("参照图无法读取")
    crop = card.get("crop", [0, 0, w, h])
    x, y, cw, ch = crop
    if (
        not all(type(v) == int for v in crop)
        or min(x, y) < 0
        or min(cw, ch) < 1
        or x + cw > w
        or y + ch > h
    ):
        raise ValueError("裁框超出原件")
    if card["view"] not in VIEWS or card["confidence"] not in ("unknown", "low", "medium", "high"):
        raise ValueError("请记录估计机位和置信程度")
    if not isinstance(card["label"], str) or not card["label"].strip():
        raise ValueError("请命名参照并标明依据")
    for field, lo in (("estimate", -360), ("uncertainty", 0)):
        data = card.get(field)
        if data is not None:
            if not isinstance(data, list) or len(data) != 3:
                raise ValueError("估计与误差范围各需偏航、俯仰和滚转")
            card[field] = [bounded(v, lo, 360, field) for v in data]
    points = card.get("points", {})
    for k, (u, v) in points.items():
        if k not in POINTS or not (x <= u < x + cw and y <= v < y + ch):
            raise ValueError("标点不在裁框内或名称无效")
    if len(points) >= 2:
        similarity(list(points.values()), list(points.values()))
    targets = card.get("targets", {})
    for k, item in targets.items():
        if (
            k not in MEASURES
            or not isinstance(item.get("basis"), str)
            or not item["basis"].strip()
            or not np.isfinite(float(item["value"]))
        ):
            raise ValueError("每个设计目标都须说明可信依据")
        item["value"] = float(item["value"])
    card.update(
        image="reference" + src.suffix.lower(),
        size=[w, h],
        crop=crop,
        targets=targets,
        points=points,
        source_sha256=sha,
    )
    scene["os_reference"] = json.dumps(card, ensure_ascii=False, allow_nan=False)
    scene["os_plate"] = b64encode(raw).decode()


def write_card(scene, folder):
    card = reference(scene)
    if not card:
        return []
    raw = b64decode(scene["os_plate"], validate=True)
    name = card["image"]
    if (
        name not in ("reference.png", "reference.jpg", "reference.jpeg")
        or hashlib.sha256(raw).hexdigest() != card["source_sha256"]
    ):
        raise ValueError("图版原件与参照指纹不符")
    with (folder / name).open("xb") as f:
        f.write(raw)
    from .rig import dump

    dump(folder / "reference.json", card)
    return [name, "reference.json"]


def report(rig, size=1024):
    marks = index(rig)
    xyz = rig.evaluate()
    pts = {k: xyz[i] for k, i in marks.items()}
    state = rig.state()
    rot = [
        {k: layer.get(k) for k in ("name", "axis", "degrees", "weight", "when", "pivot")}
        for layer in state["layers"]
        if layer["tool"] == "rotate"
    ]
    data = {
        "coordinates": "Control cage mm · X screen-right / Y anterior / Z up",
        "marks": {k: {"id": i, "label": POINTS[k], "xyz": pts[k].tolist()} for k, i in marks.items()},
        "definitions": MEASURES,
        "measured": values(pts),
        "inputs": {"rotations": rot, "controls": state["controls"]},
        "targets": {},
        "view": rig.scene["os_view"],
        "projection": rig.scene.camera.data.type,
        "gate_px": size,
        "corrected": json.loads(rig.scene.get("os_marks", "{}")),
    }
    card = reference(rig.scene)
    if card:
        data["targets"] = card.get("targets", {})
        data["reference"] = card
        if card["view"] == data["view"] and len(card["points"]) >= 2:
            xy = projected(rig.scene, [pts[k] for k in card["points"]], size)
            data["alignment"] = similarity(list(card["points"].values()), xy)
    return data
