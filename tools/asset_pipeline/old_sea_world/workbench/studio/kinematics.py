"""Blender-basis pose samples shared by import, editing, contact and exchange.

Coordinates inside this module are Blender metres (+X actor left, -Y forward, +Z up).
Keys are local Quaternion WXYZ followed by local translations. Root owns travel.
"""

from math import atan2
import bpy
import numpy as np
from mathutils import Quaternion as Q, Vector as V

from . import deformation
from .body_motion import ROOT, SOCKET as SOCKET

SIDES = ("Left", "Right")
LIMBS = {
    side + end: tuple(side + n for n in names)
    for side in SIDES
    for end, names in [
        ("Hand", ("Arm", "ForeArm", "Hand")),
        ("Foot", ("UpLeg", "Leg", "Foot")),
    ]
}
ZERO = V((0, 0, 0))
UP = V((0, 0, 1))
FRONT = V((0, -1, 0))


def turn(angle):
    return Q(UP, angle)


def unit(v, fallback):
    return v.normalized() if v.length_squared > 1e-12 else fallback.copy()


def axis(v):
    v = V(v)
    return Q(v.normalized(), v.length) if v.length > 1e-8 else Q()


def interval(a, b, n, allow_point=True):
    a, b = int(a), int(b)
    if not 1 <= a <= b <= n or a == b and not allow_point:
        raise ValueError(f"片段范围 {a} 到 {b} 越界，需在 1 到 {n} 内")
    return a, b


def smooth(a, b, t):
    x = min(1.0, max(0.0, (t - a) / (b - a))) if a != b else float(t >= b)
    return x * x * (3.0 - 2.0 * x)


def rot_vector(q):
    q = q.normalized()
    if q.w < 0:
        q.negate()
    v = V(q.xyz) if hasattr(q, "xyz") else V((q.x, q.y, q.z))
    return v * (2 * atan2(v.length, q.w) / v.length) if v.length > 1e-9 else V()


def clean(keys):
    """Normalize rotations and unwrap antipodal signs before F-curve interpolation."""
    k = np.array(keys, dtype=float, copy=True)
    if (
        k.ndim != 3
        or k.shape[-1] != 7
        or not len(k)
        or not np.isfinite(k).all()
        or np.abs(k[..., 4:]).max() > 1.0e4
    ):
        raise ValueError("动作含无效的骨位移或姿态")
    q = k[..., :4]
    length = np.linalg.norm(q, axis=-1, keepdims=True)
    if np.any(length < 1.0e-7):
        raise ValueError("动作含零旋转")
    q /= length
    dot = (q[:-1] * q[1:]).sum(-1)
    q[1:] *= np.cumprod(np.where(dot < 0.0, -1.0, 1.0), axis=0)[..., None]
    return k


def interpolate(a, b, factor):
    """Shortest-arc per joint, linear for local translation."""
    if factor <= 0:
        return a.copy()
    if factor >= 1:
        return b.copy()
    q = a + (b - a) * factor
    for j, (r, s) in enumerate(zip(a, b)):
        q[j, :4] = Q(r[:4]).slerp(Q(s[:4]), factor)
    return q


def retime(k, count):
    if not 1 <= count <= 25000:
        raise ValueError("输出帧数超出编辑范围")
    if len(k) == count:
        return k.copy()
    return clean(
        [
            interpolate(k[int(f)], k[min(len(k) - 1, int(f) + 1)], f - int(f))
            for f in np.linspace(0.0, len(k) - 1, count)
        ]
    )


class Skeleton:
    """Parent order is explicit. The original rest matrices and bone rolls never change."""

    def __init__(self, arm):
        if arm is None or arm.type != "ARMATURE":
            raise ValueError("需要已蒙皮的人形骨架")
        if not np.allclose(np.array(arm.matrix_world), np.eye(4), atol=1.0e-5):
            raise ValueError("请先在副本应用骨架对象变换，世界单位使用米")
        self.arm = arm
        self.names = sorted(
            arm.data.bones.keys(), key=lambda n: len(arm.data.bones[n].parent_recursive)
        )
        self.i = {n: i for i, n in enumerate(self.names)}
        self.parent, self.t, self.r, self.dr, self.dt, self.tail = {}, {}, {}, {}, {}, {}
        bones = arm.data.bones
        for n in self.names:
            b = bones[n]
            if not b.use_inherit_rotation or not b.use_local_location:
                raise ValueError("需要继承旋转与局部位置 · " + n)
            self.parent[n] = b.parent.name if b.parent else None
            self.r[n] = b.matrix_local.to_quaternion()
            self.t[n] = b.head_local.copy()
            self.tail[n] = b.tail_local.copy()
            rel = b.parent.matrix_local.inverted() @ b.matrix_local if b.parent else b.matrix_local
            self.dr[n], self.dt[n] = rel.to_quaternion(), rel.translation
        needed = {ROOT, "Hips", "Head", "Spine", *[b for group in LIMBS.values() for b in group]}
        if needed - set(bones.keys()):
            raise ValueError("人形映射缺少 " + ", ".join(sorted(needed - set(bones.keys()))))
        if self.parent[ROOT] or self.parent["Hips"] != ROOT:
            raise ValueError("请保留 Root → Hips 两级")
        for a, b, c in LIMBS.values():
            if self.parent[b] != a or self.parent[c] != b:
                raise ValueError("手脚求解需要连续两段骨 · " + a)
        self.stamp = deformation.binding(arm)

    def empty(self, count):
        k = np.zeros((count, len(self.names), 7), float)
        k[..., 0] = 1.0
        return k

    def frame(self, row=None):
        return Frame(self, row if row is not None else self.empty(1)[0])

    def read(self, action, frames):
        if not action or len(action.slots) != 1:
            raise ValueError("请选择一条单槽 Blender 动作")
        k = self.empty(len(frames))
        curves = {(f.data_path, f.array_index): f for f in action.fcurves if not f.mute}
        if not curves:
            raise ValueError("没有动画通道")
        seen = 0
        for i, n in enumerate(self.names):
            pb = self.arm.pose.bones[n]
            for field in ("rotation_euler", "rotation_axis_angle", "scale"):
                if any((pb.path_from_id(field), j) in curves for j in range(4)):
                    raise ValueError("需先将欧拉角、骨缩放等烘焙到四元数骨架 · " + n)
            for field, low, count in (("location", 4, 3), ("rotation_quaternion", 0, 4)):
                path = pb.path_from_id(field)
                for j in range(count):
                    f = curves.get((path, j))
                    if f is not None:
                        k[:, i, low + j] = [f.evaluate(float(t)) for t in frames]
                        seen += 1
        if not seen:
            raise ValueError("动作与目标骨架没有共同的旋转或位移轨道")
        return clean(k)

    def compose(self, deltas, travel, hip):
        """Convert global swings (relative to bind) to Blender bone space."""
        row = self.empty(1)[0]
        world = {}
        for n in self.names:
            parent = world.get(self.parent[n], Q())
            d = world[n] = deltas.get(n, parent)
            r = self.r[n]
            row[self.i[n], :4] = r.inverted() @ parent.inverted() @ d @ r
        row[self.i[ROOT], 4:] = self.r[ROOT].inverted() @ travel
        row[self.i["Hips"], 4:] = self.r["Hips"].inverted() @ world[ROOT].inverted() @ hip
        return row


class Frame:
    """A pose backed by a writable row of the same array used for native Actions."""

    def __init__(self, skeleton, row):
        self.sk, self.row = skeleton, row
        self.pos, self.q = {}, {}
        self.evaluate()

    def step(self, n):
        sk = self.sk
        row = self.row[sk.i[n]]
        parent = sk.parent[n]
        basis = self.q.get(parent, Q()) @ sk.dr[n]
        self.q[n] = (basis @ Q(row[:4])).normalized()
        self.pos[n] = (
            self.pos.get(parent, ZERO) + self.q.get(parent, Q()) @ sk.dt[n] + basis @ V(row[4:])
        )

    def evaluate(self):
        for n in self.sk.names:
            self.step(n)
        return self

    def set_position(self, n, target):
        sk = self.sk
        parent = sk.parent[n]
        q = self.q.get(parent, Q())
        self.row[sk.i[n], 4:] = sk.dr[n].inverted() @ (
            q.inverted() @ (V(target) - self.pos.get(parent, ZERO)) - sk.dt[n]
        )
        self.step(n)

    def set_rotation(self, n, target):
        sk = self.sk
        parent = self.q.get(sk.parent[n], Q())
        self.row[sk.i[n], :4] = (sk.dr[n].inverted() @ parent.inverted() @ target).normalized()
        self.step(n)

    def rotate(self, n, delta):
        self.set_rotation(n, delta @ self.q[n])

    def delta(self, n):
        return self.q[n] @ self.sk.r[n].inverted()

    def point(self, n, local):
        return self.pos[n] + self.q[n] @ V(local)

    def tip(self, n):
        return self.pos[n] + self.delta(n) @ (self.sk.tail[n] - self.sk.t[n])

    def local(self, n, world):
        return self.q[n].inverted() @ (V(world) - self.pos[n])

    def aim(self, bone, child, vector):
        a = self.pos[child] - self.pos[bone]
        self.rotate(bone, a.rotation_difference(V(vector)))
        self.step(child)

    def solve(self, end, target, pole=None, rot=None, soften=0.0):
        """Two rigid links; preserve endpoint rotation, clamp rather than stretch.

        Calling with the current joint itself as pole is the FK→IK match. Supplying
        an out-of-reach handle returns its residual explicitly to the caller.
        """
        a, b, c = LIMBS[end]
        origin = self.pos[a].copy()
        la = (self.pos[b] - origin).length
        lb = (self.pos[c] - self.pos[b]).length
        off = V(target) - origin
        d = unit(off, unit(self.pos[c] - origin, -UP))
        goal = min(la + lb, max(abs(la - lb) + 1.0e-7, off.length))
        if soften > 0 and goal > la + lb - soften:
            r = la + lb - soften
            goal = r + soften * (1.0 - np.exp(-(off.length - r) / soften))
        pole = V(pole) if pole is not None else self.pos[b]
        v = pole - origin
        h = v - v.dot(d) * d
        if h.length < 1.0e-5:
            default = self.delta("Hips") @ (FRONT if end.endswith("Foot") else -FRONT)
            h = default - d.dot(default) * d
        x = (la * la - lb * lb + goal * goal) / (2.0 * goal)
        elbow = d * x + unit(h, d.orthogonal().normalized()) * max(0.0, la * la - x * x) ** 0.5
        dst = d * goal
        wanted = self.q[c].copy() if rot is None else rot.copy()
        self.aim(a, b, elbow)
        self.step(c)
        self.aim(b, c, dst - elbow)
        self.set_rotation(c, wanted)
        return (self.pos[c] - V(target)).length

    def pin(self, bone, anchor, at, *args, rotation=None, **kw):
        """Lock only the material point currently supporting the foot or grip."""
        q = self.q[bone] if rotation is None else rotation
        return self.solve(bone, V(at) - q @ V(anchor), *args, rot=q, **kw)


def write_action(sk, keys, name, events=(), *, stepped=False):
    keys = clean(keys)
    act = bpy.data.actions.new(name)
    frames = np.arange(1, len(keys) + 1, dtype="<f4")
    try:
        for i, bone in enumerate(sk.names):
            pb = sk.arm.pose.bones[bone]
            for field, cols in (
                ("rotation_quaternion", keys[:, i, :4]),
                ("location", keys[:, i, 4:]),
            ):
                if (
                    field == "location"
                    and bone not in (ROOT, "Hips")
                    and not np.any(np.abs(cols) > 1.0e-7)
                ):
                    continue
                for j, values in enumerate(cols.T):
                    curve = act.fcurves.new(pb.path_from_id(field), index=j, action_group=bone)
                    pts = curve.keyframe_points
                    pts.add(len(keys))
                    pts.foreach_set("co", np.column_stack([frames, values]).astype("<f4").ravel())
                    mode = (
                        bpy.types.Keyframe.bl_rna.properties["interpolation"]
                        .enum_items["CONSTANT" if stepped else "LINEAR"]
                        .value
                    )
                    pts.foreach_set("interpolation", np.full(len(keys), mode, "<i4"))
                    curve.update()
        for event in events:
            act.pose_markers.new(event["name"]).frame = int(event["frame"])
    except Exception:
        bpy.data.actions.remove(act)
        raise
    return act
