"""Whole-body adaptation of the studio's millimetre surface and sparse sculpt layers."""

import json
from functools import lru_cache

import numpy as np

from .model import offset_layer, sculpt_delta, stable
from .surface import MM, Surface, bounded, fade, hash_array, reject_extra
from .transfer import ROOT

PROFILE = "old_sea_body"
FORMAT = "old-sea-studio/body-1"
POSE = {
    "lift": ("上臂前抬 °", -30, 100, 16),
    "bend": ("肘部屈伸 °", -25, 65, 37),
    "wrist_yaw": ("腕部转角 °", -55, 55, -12),
    "tilt": ("抬臂时转杆 °", -40, 40, -9),
    "curl": ("整手弯曲", 0, 1.25, 1),
    **{
        "curl_" + k: (label + "补偿 °", -60, 60, 0)
        for k, label in zip(
            ("Thumb", "Index", "Middle", "Ring", "Pinky"),
            ("拇指", "食指", "中指", "无名指", "小指"),
        )
    },
    "step": ("试跨 °", -42, 42, 18),
    "diameter": ("杆径 mm", 8, 65, 24),
    "grip": ("握高 mm", 200, 1350, 1152.04),
    "offset": ("掌杆间距 mm", -55, 80, 0),
    "length": ("杆长 mm", 1350, 2100, 1500),
    "stride": ("UAL 跨步幅度", 0.25, 1.35, 1),
    "flex": ("UAL 指节幅度", 0, 1, 0.25),
    "datum": ("UAL 整段抬高 mm", -130, 130, 0),
}
CLOTH = {
    "ease": ("布料松量 mm", 5, 100, 32),
    "hem": ("下摆长度 mm", 190, 680, 412),
    "opening": ("袖口后退 mm", 0, 150, 80),
    "belt": ("腰侧固定", 0, 1, 1),
    "sew": ("袖缝收合", 0, 1, 1),
}
REGIONS = {
    "head": "头部",
    "collar": "颈口",
    "torso": "躯干",
    "arm": "臂",
    "palm": "手指与手掌",
    "leg": "腿",
    "foot": "足",
}
PARTS = {"rod": "直杆", "cape": "肩披", "sleeve": "开口袖", "skirt": "下摆", "guide": "地面"}
REFS = {"none": "不叠参照", "hand": "手", "foot": "足", "figure": "异拓扑整身"}
POSES = {"rest": "原始姿态", "probe": "抬臂 · 跨步", "grasp": "右臂 · 握杆"}
SCALE = 30


@lru_cache(maxsize=1)
def library():
    folder = ROOT / "library"
    meta = json.loads((folder / "body.json").read_text())
    with np.load(folder / "body.npz", allow_pickle=False) as z:
        p = dict(z)
    if (
        meta["format"] != "old-sea-body/1"
        or {k: hash_array(a) for k, a in p.items()} != meta["arrays"]
    ):
        raise ValueError("全身库与来源记录不一致")
    from .history import checksum

    if meta["head_library"] != checksum(folder / "sources.json"):
        raise ValueError("原生头库的点序来源已变，禁止直接回写")
    for a in p.values():
        a.flags.writeable = False
    return meta, p


def describe():
    return {**POSES, **{k: "UAL · " + k for k in library()[0]["ual"]["clips"]}}


def last_frame(clip):
    if clip in POSES:
        return 31 if clip == "probe" else 1
    return 1 + round(library()[0]["ual"]["clips"][clip][1] * SCALE)


def region_masks(meta, p, skin):
    names = list(meta["bones"])
    result = {}
    for k, pieces in {
        "torso": ("Spine", "Hips", "Shoulder", "Neck"),
        "arm": ("Arm",),
        "palm": ("Hand",),
        "leg": ("Leg",),
        "foot": ("Toe", "Foot"),
    }.items():
        result[k] = skin[:, [any(x in n for x in pieces) for n in names]].sum(1).clip(0, 1)
    for k, a in (("head", "crop"), ("collar", "collar")):
        result[k] = np.zeros(len(skin))
        result[k][p[a]] = 1
    return result


def skin_weights(raw):
    total = raw.sum(1, keepdims=True)
    if not np.isfinite(raw).all() or raw.min() < 0 or (total <= 0).any():
        raise ValueError("蒙皮有空点或负权重")
    return raw / total


class BodyModel:
    """Source IDs remain immutable. Helpers and skin move together before joint fitting."""

    def __init__(self):
        from .history import digest

        self.meta, self.data = meta, p = library()
        self.skin = skin_weights(p["skin"].astype(float))
        groups = region_masks(meta, p, self.skin)
        self.surface = s = Surface(p["xyz"][: len(self.skin)], p["quads"], groups, {})
        self.stamp = {
            "profile": PROFILE,
            "unit": "mm",
            "topology": s.topology,
            "basis": s.identity,
            "rules": digest(stable(meta).encode()),
            "solver": 1,
        }
        self.profile = {"id": PROFILE, "unit": "mm", "regions": {}}
        self.spec = {k: dict(v, limits=(-1, 1), default=0) for k, v in meta["channels"].items()}
        for k, (title, low, high, default) in {**POSE, **CLOTH}.items():
            self.spec[k] = {"label": title, "limits": (low, high), "default": default}

    def recipe(self, study):
        reject_extra(
            study,
            "profile format origin name controls pose frame locks layers show reference pattern marks",
        )
        for key, expect in (("profile", PROFILE), ("format", FORMAT), ("origin", self.stamp)):
            if study.get(key, expect) != expect:
                raise ValueError("工程类型、来源、量纲或版本不符 · " + key)
        controls = study.get("controls", {})
        reject_extra(controls, " ".join(self.spec))
        values = {
            k: bounded(controls.get(k, v["default"]), *v["limits"], k) for k, v in self.spec.items()
        }
        if values["grip"] >= values["length"] - 30:
            raise ValueError("握点应位于杆的两端之间")
        pose = study.get("pose", "grasp")
        if pose not in describe():
            raise ValueError("未知动作 · " + str(pose))
        frame = study.get("frame", 1)
        if type(frame) is not int or not 1 <= frame <= last_frame(pose):
            raise ValueError(f"动作相位超出 {pose} · 1–{last_frame(pose)}")
        show = study.get("show", ["rod", "guide"])
        locks = study.get("locks", ["head"])
        if set(locks) - REGIONS.keys() or set(show) - PARTS.keys():
            raise ValueError("不存在的保护区或可见层")
        layers = study.get("layers", [])
        for layer in layers:
            if layer.get("tool") != "delta":
                raise ValueError("局部操作应先存为原点号位移")
            bounded(layer["weight"], -2, 2, "layer weight")
            sculpt_delta(self.surface, layer)
        ref = study.get("reference", "none")
        if ref not in REFS:
            raise ValueError("未知只读参照")
        marks = study.get("marks", {})
        if not isinstance(marks, dict) or any(
            type(i) is not int or i not in range(self.surface.n) for i in marks.values()
        ):
            raise ValueError("标点应使用原生皮肤点号")
        pattern = study.get("pattern", {})
        if not isinstance(pattern, dict):
            raise TypeError("纸样应为独立的裁片记录")
        return {
            "format": FORMAT,
            "profile": PROFILE,
            "origin": self.stamp,
            "name": str(study.get("name", "整身 · 工具试件")).strip() or "整身",
            "controls": values,
            "pose": pose,
            "frame": frame,
            "show": sorted(set(show)),
            "locks": sorted(set(locks)),
            "layers": layers,
            "reference": ref,
            "pattern": pattern,
            "marks": marks,
        }

    def coordinates(self, study):
        p, s = self.data, self.surface
        xyz = p["xyz"].astype(float)
        for name in self.meta["channels"]:
            v = study["controls"][name]
            if v:
                xyz += abs(v) * p[name + ("_incr" if v > 0 else "_decr")]
        # A rigid translation follows growth. Locking the head never pins it in world space.
        # Other masks protect local strokes. Freezing skin alone while stretching
        # an arm would displace the elbow helper from the limb it must control.
        if "head" in study["locks"]:
            ids = p["crop"]
            shift = np.median(xyz[ids] - s.rest[ids], axis=0)
            xyz[ids] = s.rest[ids] + shift
            for b in ["Head"]:
                for key in ("head", "tail"):
                    helpers = np.array(self.meta["bones"][b][key])
                    xyz[helpers] = p["xyz"][helpers] + shift
            xyz[14598:14742] = p["xyz"][14598:14742] + shift
        for layer in study["layers"]:
            xyz[: s.n] += sculpt_delta(s, layer) * layer["weight"]
        # Ground after shaping, before pose. Never force a moving foot onto the ground.
        xyz[:, 2] -= xyz[: s.n, 2].min()
        if not np.isfinite(xyz).all() or not 1150 <= xyz[: s.n, 2].max() <= 2330:
            raise ValueError("人体单位或范围错误 · 毫米输入，Blender 米制")
        return xyz

    def brush(self, study, op):
        """Use the existing brush engine in ground-based rest space, record the resulting stroke."""
        s = self.surface
        if op["tool"] == "delta":
            raw = sculpt_delta(s, op)
            return self.append(study, raw, op.get("name", "位移层"))
        pts = self.coordinates(study)[: s.n]
        delta = s.brush(op, pts)
        return self.append(study, delta, op.get("name", op["tool"]))

    def append(self, study, offset, label, side="both", mask="all"):
        s = self.surface
        weight = s.selection({"mask": mask, "side": side, "protect": study["locks"]})
        d = offset * weight[:, None]
        if (
            d.shape != s.rest.shape
            or not np.isfinite(d).all()
            or np.linalg.norm(d, axis=1).max() > 120
        ):
            raise ValueError("局部位移超过 120 mm，核对比例与点号")
        return self.recipe({**study, "layers": [*study["layers"], offset_layer(s, d, label)]})

    def joint_map(self, xyz):
        return {
            name: tuple(xyz[b[k]].mean(0) / MM for k in ("head", "tail"))
            for name, b in self.meta["bones"].items()
        }

    def clip_bridge(self, study, source, blend_mm=55):
        """Apply only same-source sculpt DIFFERENCES. The crop edge stays on the whole body."""
        ids, boundary = self.data["crop"], self.data["collar"]
        if "head" in study["locks"]:
            raise ValueError("先明确解除头部保护")
        if source.get("profile") != "old_sea_mpfb" or source.get("unit") != "mm":
            raise ValueError("只接收带原点号的 MPFB 头部位移")
        if not np.array_equal(ids, source["ids"]) or source["topology"] != self.surface.topology:
            raise ValueError("点序、底网或头身接合圈不一致")
        delta = np.array(source["delta_mm"], float)
        if delta.shape != (len(ids), 3) or not np.isfinite(delta).all():
            raise ValueError("头部位移无效")
        width = bounded(blend_mm, 5, 130, "neck blend")
        weight = fade(self.surface.distance(boundary, width)[ids] / width)
        full = np.zeros_like(self.surface.rest)
        full[ids] = delta * weight[:, None]
        return self.append(study, full, "接颈 · " + str(source.get("name", "局部副本")))
