"""Input adapters. Use Blender's distributed BVH reader, the existing UAL library
and native Actions. Source files are never opened for writing.
"""

from dataclasses import dataclass
from math import pi
from pathlib import Path
from tempfile import TemporaryDirectory
from zipfile import ZipFile

import bpy
import numpy as np
from mathutils import Euler, Quaternion as Q, Vector as V

from . import body_motion, body_shape, history
from .kinematics import interval, clean, turn, retime, ROOT
from .transfer import ROOT as DESK

PACK = DESK / "library" / "ACCAD-Female1.zip"
ACCAD = {
    "author": "Open Motion Project by ACCAD / The Ohio State University",
    "url": "https://accad.osu.edu/research/motion-lab/mocap-system-and-data",
    "license": "CC BY 3.0 · https://creativecommons.org/licenses/by/3.0/",
    "archive": "84543297a24fe9900449675837b5b7758c5208d0f56b699d10a3eb362a46530a",
}
UAL = {
    "author": "Quaternius · Universal Animation Library Standard",
    "url": "https://quaternius.com/packs/universalanimationlibrary.html",
    "license": "CC0 1.0 · https://creativecommons.org/publicdomain/zero/1.0/",
}
Y_UP = Q((1, 0, 0), pi / 2)


def clips(kind):
    if kind == "ual":
        return sorted(body_shape.library()[0]["ual"]["clips"])
    if kind == "accad":
        with ZipFile(PACK) as z:
            return sorted(
                n[8:-4] for n in z.namelist() if n.startswith("Female1_") and n.endswith(".bvh")
            )
    if kind == "action":
        return sorted(bpy.data.actions.keys())
    return []


@dataclass
class Capture:
    names: tuple
    parents: dict
    offsets: dict
    rest: dict
    xyz: dict
    rotations: list
    fps: float
    notice: dict


def read_capture(op):
    """Map the incoming *file* to Y-up coordinates, without changing scene FPS."""
    from io_anim_bvh import import_bvh

    if op["kind"] == "accad":
        clip = op["clip"]
        if clip not in clips("accad") or history.checksum(PACK) != ACCAD["archive"]:
            raise ValueError("ACCAD 原始档与索引不符")
        filename = f"Female1_{clip}.bvh"
        with ZipFile(PACK) as z:
            data = z.read(filename)
        info = dict(ACCAD, file=filename)
        scale = 0.01
    else:
        src = Path(op["source"]).expanduser()
        if src.suffix.lower() != ".bvh" or src.stat().st_size > 128 * 1024**2:
            raise ValueError("只接受 BVH 文件，单件上限 128 MB")
        info = {k: op.get(k, "").strip() for k in ("author", "url", "license")}
        if not info["author"] or not info["license"]:
            raise ValueError("外部 BVH 须登记作者和许可")
        info["file"] = src.name
        data = src.read_bytes()
        scale = float(op.get("unit", 0.01))
    if not 0 < scale <= 10:
        raise ValueError("无效的米制比例")
    info.update(
        sha256=history.digest(data),
        metre=scale,
        axes="Y up / +Z forward",
        reader="Blender io_anim_bvh " + bpy.app.version_string,
    )
    if op.get("sha256", info["sha256"]) != info["sha256"]:
        raise ValueError("参考动作摘要已变，未应用")
    with TemporaryDirectory(prefix="old-sea-bvh-") as d:
        path = Path(d) / "raw.bvh"
        path.write_bytes(data)
        try:
            raw, dt, count = import_bvh.read_bvh(bpy.context, str(path), global_scale=scale)
        except (KeyError, IndexError, TypeError, ValueError, AttributeError) as exc:
            raise ValueError("BVH 通道、帧数或语法错误") from exc
    if not dt or not 0 < dt <= 1 or not count or not 1 <= count <= 60000:
        raise ValueError("无效帧率或长度")
    mapping = op.get("mapping", {})

    def key(n):
        return mapping.get(n, n)

    names = tuple(key(b.name) for b in import_bvh.sorted_nodes(raw))
    if len(set(names)) != len(names) or not names or names[0] != "Hips":
        raise ValueError("源骨架必须以 Hips 为根且映射一一对应")
    info.update(mapping=mapping, samples=count, fps=round(1 / dt, 4))
    parents, offsets, rest = {}, {}, {}
    xyz = {n: np.empty((count, 3)) for n in names}
    world = [{} for _ in range(count)]
    for bone in import_bvh.sorted_nodes(raw):
        n = key(bone.name)
        parent = parents[n] = key(bone.parent.name) if bone.parent else None
        if len(bone.anim_data) != count + 1 or not bone.has_rot or (parent and bone.has_loc):
            raise ValueError("需要等帧数的旋转骨与一条根平移 · " + n)
        off = offsets[n] = Y_UP @ bone.rest_head_local
        rest[n] = rest[parent] + off if parent else V()
        for i, data in enumerate(bone.anim_data[1:]):
            r = Euler(data[3:], bone.rot_order_str[::-1]).to_quaternion()
            q = Y_UP @ r @ Y_UP.inverted()
            if parent:
                wd = world[i][parent]
                xyz[n][i] = xyz[parent][i] + np.array(wd @ off)
                world[i][n] = wd @ q
            else:
                xyz[n][i] = Y_UP @ V(data[:3])
                world[i][n] = q
    if any(not np.isfinite(values).all() for values in xyz.values()):
        raise ValueError("BVH 含无效坐标")
    native = 1.0 / dt
    fps = round(native) if abs(native - round(native)) < 0.001 else native
    return Capture(names, parents, offsets, rest, xyz, world, fps, info)


def smooth_curve(samples, sigma):
    a = np.asarray(samples, dtype=float)
    if len(a) < 3 or sigma < 0.2:
        return a.copy()
    half = min(len(a) - 1, max(1, round(3 * sigma)))
    k = np.exp(-0.5 * (np.arange(-half, half + 1) / sigma) ** 2)
    pad = np.pad(a, [(half, half)] + [(0, 0)] * (a.ndim - 1), mode="reflect", reflect_type="odd")
    return np.apply_along_axis(lambda col: np.convolve(col, k / k.sum(), mode="valid"), 0, pad)


def transfer(sk, cap, op):
    """Map world-space segment swings. Keep target bone length and local roll.

    Pelvis is separated into smooth planar locomotion and an animated residual.
    An optional calibration heading preserves turns within the selected take.
    """
    n = len(cap.rotations)
    a, b = interval(op.get("first", 1), op.get("last", n), n)
    names = set(cap.names)
    required = {"Hips", "Spine", "Neck", "Head"}
    align = {}
    lengths = []
    for s in ("Left", "Right"):
        for part, next_ in (
            ("Arm", "ForeArm"),
            ("ForeArm", "Hand"),
            ("UpLeg", "Leg"),
            ("Leg", "Foot"),
            ("Foot", "ToeBase"),
        ):
            key, child = s + part, s + next_
            if child not in names or key not in names or child not in sk.t:
                raise ValueError("BVH/目标缺少人形骨 " + key + " 或 " + child)
            target = sk.t[child] - sk.t[key]
            source = cap.rest[child] - cap.rest[key]
            if min(target.length, source.length) < 0.0001:
                raise ValueError("参考骨长度为零 · " + key)
            if part in ("Leg", "UpLeg"):
                lengths.append((target.length, source.length))
            # Preserve the recipient's sole plane and the roll of the fingers.
            if part != "Foot":
                align[key] = target.rotation_difference(source)
            if part == "ForeArm":
                align[child] = align[key]
    if required - names:
        raise ValueError("BVH 中轴缺骨 " + ", ".join(sorted(required - names)))
    ratio = sum(x for x, _ in lengths) / sum(y for _, y in lengths)
    if not 0.05 < ratio < 20:
        raise ValueError("检查 BVH 单位。当前腿长相差过大")
    xyz = cap.xyz["Hips"].copy() * ratio
    trajectory = smooth_curve(xyz[:, :2], float(cap.fps) * 0.205)
    side = cap.xyz["LeftUpLeg"] - cap.xyz["RightUpLeg"]
    heading = np.unwrap(np.arctan2(side[:, 1], side[:, 0]))
    yaw = smooth_curve(heading, float(cap.fps) * 0.21)
    q0 = turn(np.deg2rad(float(op.get("heading", 0.0))) - float(yaw[a - 1]))
    # BVH joint pivots need not sit on the mesh surface. Calibrate with the
    # source ankle height and original hip offset. Vertical excursions survive.
    src_h = abs(cap.rest["LeftFoot"].z)
    dst_h = sum((sk.t["Hips"] - sk.t[s + "Foot"]).z for s in ("Left", "Right")) * 0.5
    natural = np.percentile(np.minimum(cap.xyz["LeftFoot"][:, 2], cap.xyz["RightFoot"][:, 2]), 10)
    ref = (src_h + natural) * ratio
    leg_rise = sum((sk.t[s + "UpLeg"] - sk.t[s + "Foot"]).length for s in ("Left", "Right")) * 0.5
    adjusted = sum(x for x, _ in lengths) / 2 - leg_rise
    datum = float(op.get("datum", 0)) * 0.001
    out = sk.empty(b - a + 1)
    for j, i in enumerate(range(a - 1, b)):
        base = q0 @ turn(yaw[i])
        travel = q0 @ V((*list(trajectory[i] - trajectory[a - 1]), 0.0))
        hip = q0 @ V((*list(xyz[i, :2] - trajectory[i]), 0.0))
        hip.z = xyz[i, 2] - ref + src_h * ratio - dst_h + adjusted + datum
        delta = {ROOT: base}
        for key in sk.names:
            source = "Spine1" if key == "Spine2" and key not in names else key
            if source not in names or key in (ROOT, "StaffSocket"):
                continue
            delta[key] = q0 @ cap.rotations[i][source] @ align.get(key, Q())
        out[j] = sk.compose(delta, travel, hip)
    return clean(out), dict(
        cap.notice,
        first=a,
        last=b,
        scale=ratio,
        rest="BVH offsets / Blender target rest",
        heading=float(op.get("heading", 0)),
        datum_mm=datum * 1000,
    )


def ual(sk, op):
    model = body_shape.BodyModel()
    joints = {n: (sk.t[n], sk.tail[n]) for n in model.meta["bones"] if n in sk.i}
    missing = set(model.meta["bones"]) - set(joints)
    if missing:
        raise ValueError("UAL 需要原人形映射，缺 " + ", ".join(sorted(missing)))
    clip = op["clip"]
    src = body_motion.Motion(model, joints, clip)
    controls = {
        key: float(op.get(key, body_shape.POSE[key][-1])) for key in ("stride", "flex", "datum")
    }
    fps = int(op.get("sample_rate", body_shape.SCALE))
    if not 1 <= fps <= 240:
        raise ValueError("采样率无效")
    count = 1 + round(src.duration * fps)
    a, b = interval(op.get("first", 1), op.get("last", count), count)
    rows = [
        sk.compose(*src.at(src.duration * (i - 1) / max(1, count - 1), controls))
        for i in range(a, b + 1)
    ]
    return clean(rows), dict(
        UAL,
        revision=model.meta["ual"]["revision"],
        clip=clip,
        fps=fps,
        duration=src.duration,
        first=a,
        last=b,
        sha256=history.checksum(DESK / "library/body.npz"),
        rest="UAL bind / Blender target rest",
        metre=1,
        axes="glTF Y up to Blender Z up",
        **controls,
    )


def sample(sk, op, scene):
    kind = op["kind"]
    if kind in ("accad", "bvh"):
        raw = read_capture(op)
        k, info = transfer(sk, raw, op)
    elif kind == "ual":
        k, info = ual(sk, op)
    elif kind == "action":
        action = (
            bpy.data.actions.get(op["clip"]) if op.get("clip") else sk.arm.animation_data.action
        )
        if not action:
            raise ValueError("请先选绑定到该骨架的 Blender 动作")
        a, b = map(int, action.frame_range)
        start, stop = int(op.get("first", a)), int(op.get("last", b))
        if not a <= start <= stop <= b or stop - start > 25000:
            raise ValueError("关键帧范围无效")
        k = sk.read(action, range(start, stop + 1))
        info = dict(
            clip=action.name,
            first=start,
            last=stop,
            fps=float(op.get("source_fps", scene.render.fps / scene.render.fps_base)),
            author=op.get("author", "本工程"),
            license=op.get("license", "随本工程原件"),
            sha256=history.digest(k.astype("<f4").tobytes()),
            metre=1,
            axes="Blender Z up",
            rest=sk.stamp,
        )
    else:
        raise ValueError("未知动作输入 " + kind)
    info["kind"] = kind
    speed = float(op.get("speed", 1))
    if not 0.05 <= speed <= 10 or not 0 < info["fps"] <= 1000:
        raise ValueError("无效速率")
    n = 1 + round((len(k) - 1) * scene.render.fps / scene.render.fps_base / info["fps"] / speed)
    return retime(k, max(1, n)), dict(info, play_rate=speed)
