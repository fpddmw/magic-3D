"""Measurements, contacts and moving markers on the evaluated body, in world millimetres."""

from contextlib import contextmanager
from itertools import combinations

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

from . import body, pattern
from .body_motion import ROOT, SOCKET
from .body_shape import PARTS, SCALE
from .surface import MM

LABELS = {"skin": "身体", "hand": "右手", **PARTS}
MILESTONES = (
    ROOT,
    "Hips",
    "Spine2",
    "Neck",
    "Head",
    SOCKET,
    *(
        side + k
        for side in ("Left", "Right")
        for k in ("Arm", "ForeArm", "Hand", "UpLeg", "Leg", "Foot", "ToeBase")
    ),
)


def mm(vec):
    return np.round(np.asarray(vec) * MM, 3).tolist()


@contextmanager
def evaluate_all(scene):
    """Blender may skip modifiers on hidden layers. Include those meshes without changing the file."""
    old = scene.frame_current
    hidden = [o for o in scene.objects if o.get("os_part") and o.hide_get()]
    try:
        for ob in hidden:
            ob.hide_set(False)
        bpy.context.view_layer.update()
        yield
    finally:
        if scene.frame_current != old:
            scene.frame_set(old)
        for ob in hidden:
            ob.hide_set(True)
        bpy.context.view_layer.update()


def dimensions(rig):
    model = rig.model
    state = rig.state()
    xyz = model.coordinates(state)
    skin = xyz[: model.surface.n]
    joints = model.joint_map(xyz)

    def point(key):
        return joints[key][0] * MM

    def length(a, b):
        return round(float(np.linalg.norm(point(a) - point(b))), 2)

    measures = {
        "height": round(float(np.ptp(skin[:, 2])), 2),
        "shoulders": length("LeftArm", "RightArm"),
        "hips": length("LeftUpLeg", "RightUpLeg"),
        "upper_arm": length("RightArm", "RightForeArm"),
        "forearm": length("RightForeArm", "RightHand"),
        "thigh": length("RightUpLeg", "RightLeg"),
        "shin": length("RightLeg", "RightFoot"),
    }
    ref = None
    key = state["reference"]
    if key != "none":
        obj = rig.scene.objects["Studio." + key]
        ref = {
            "source": model.meta["studio"][key],
            "bounds_mm": np.round(np.ptp(body.coords(obj.data.vertices), axis=0), 3).tolist(),
        }
    quad = model.surface.faces
    edges = np.column_stack((quad.ravel(), np.roll(quad, -1, axis=1).ravel()))
    _, counts = np.unique(np.sort(edges, axis=1), axis=0, return_counts=True)
    _, oriented = np.unique(edges, axis=0, return_counts=True)
    a, b, c, d = np.moveaxis(skin[quad], 1, 0)
    normal = np.cross(c - a, d - b)
    return {
        "mm": measures,
        "reference": ref,
        "mesh": {
            "open_edges": int(sum(counts == 1)),
            "nonmanifold": int(sum(counts > 2)),
            "bad_winding": int(sum(oriented > 1)),
            "collapsed": int((np.linalg.norm(normal, axis=1) < 1e-5).sum()),
            "collar": len(model.data["collar"]),
        },
        "joints": {k: mm(p[0]) for k, p in joints.items()},
    }


def world_points(obj):
    v = pattern.evaluated(obj)
    mat = np.array(obj.matrix_world)
    return np.einsum("ij,nj->ni", mat[:3, :3], v) + mat[:3, 3]


class Station:
    def __init__(self, rig):
        self.rig = rig
        self.state = rig.state()
        self.objects = {
            o["os_part"]: o
            for o in rig.scene.objects
            if o.get("os_part") in ("skin", "rod", *pattern.PIECES)
        }
        self.faces = {
            k: [tuple(p.vertices) for p in o.data.polygons] for k, o in self.objects.items()
        }
        owner = np.array(list(rig.model.meta["bones"]))[rig.model.skin.argmax(1)]
        self.fingers = {
            k: np.flatnonzero(np.char.startswith(owner, "RightHand" + k))
            if k
            else np.flatnonzero(owner == "RightHand")
            for k in ("", "Index", "Middle", "Ring", "Pinky", "Thumb")
        }
        selected = np.char.startswith(owner, "RightHand")
        self.hand = [face for face in self.faces["skin"] if any(selected[i] for i in face)]
        self.feet = {
            k: np.flatnonzero((owner == k + "Foot") | (owner == k + "ToeBase"))
            for k in ("Right", "Left")
        }

    def frame(self):
        rig = self.rig
        arm = rig.arm
        state = self.state
        show = state["show"]
        c = state["controls"]
        p = {k: world_points(o) for k, o in self.objects.items()}
        tree = {k: BVHTree.FromPolygons(points.tolist(), self.faces[k]) for k, points in p.items()}
        poses = arm.pose.bones
        joints = {k: mm(poses[k].head) for k in MILESTONES}
        base = np.array(self.objects["rod"].matrix_world.translation)
        direction = np.array(self.objects["rod"].matrix_world.col[2].xyz)
        skin = p["skin"]
        feet = {}
        for side, ids in self.feet.items():
            i = ids[skin[ids, 2].argmin()]
            foot = skin[ids]
            feet[side] = {
                "low": mm(skin[i]),
                "id": int(i),
                "toe": joints[side + "ToeBase"],
                "heel": mm(foot[foot[:, 1].argmax()]),
            }
        fingers = {}
        for digit, ids in self.fingers.items():
            # Analytic distance from each vertex to the finite cylinder, independent of the
            # tessellated mesh overlap check. End cap distance matters on short probes.
            a = (skin[ids] - base) * 1000
            t = np.einsum("ni,i->n", a, direction)
            radius = np.linalg.norm(a - t[:, None] * direction, axis=1)
            dist = np.stack([radius - c["diameter"] / 2, np.maximum(-t, t - c["length"])], axis=1)
            sd = np.linalg.norm(np.maximum(dist, 0), axis=1) + np.minimum(0, np.max(dist, axis=1))
            i = sd.argmin()
            fingers[digit or "palm"] = {
                "point": mm(skin[ids[i]]),
                "gap": round(float(sd[i]), 3),
                "id": int(ids[i]),
            }
        # Orange and red are deliberately different. Close vertices alone cannot prove penetration.
        crossings = []
        for a, b in combinations(sorted(tree), 2):
            hits = tree[a].overlap(tree[b])
            if not hits:
                continue
            i, j = min(hits)
            # Show an actual affected patch on the finer mesh, not a mean between two distant hits.
            patches = [p[a][list(self.faces[a][i])], p[b][list(self.faces[b][j])]]
            patch = min(patches, key=lambda pts: np.linalg.norm(np.ptp(pts, axis=0)))
            crossings.append(
                {
                    "parts": [a, b],
                    "pairs": len(hits),
                    "at": mm(patch.mean(0)),
                    "faces": [i, j],
                    "visible": all(k in show or k == "skin" for k in (a, b)),
                }
            )
        for key in pattern.PIECES:
            mesh = self.faces[key]
            self_hits = [
                (i, j)
                for i, j in tree[key].overlap(tree[key])
                if i < j and not set(mesh[i]).intersection(mesh[j])
            ]
            if self_hits:
                i, j = self_hits[0]
                crossings.append(
                    {
                        "parts": [key, key],
                        "pairs": len(self_hits),
                        "at": mm(p[key][list(mesh[i])].mean(0)),
                        "faces": [i, j],
                        "visible": key in show,
                    }
                )
        hand = BVHTree.FromPolygons(skin.tolist(), self.hand)
        folds = [
            (a, b)
            for a, b in hand.overlap(hand)
            if a < b and not set(self.hand[a]).intersection(self.hand[b])
        ]
        if folds:
            i, j = folds[0]
            crossings.append(
                {
                    "parts": ["hand", "hand"],
                    "pairs": len(folds),
                    "at": mm(skin[list(self.hand[i])].mean(0)),
                    "faces": [list(self.hand[i]), list(self.hand[j])],
                    "visible": True,
                }
            )
        marks = {key: mm(skin[idx]) for key, idx in state["marks"].items()}
        # A camera ray can meet a sleeve in front of a knuckle with no intersection at all.
        obscured = {}
        camera = rig.scene.camera
        for key, at in {
            "握点": joints[SOCKET],
            "右腕": joints["RightHand"],
            "右脚尖": joints["RightToeBase"],
            "左脚尖": joints["LeftToeBase"],
            **marks,
        }.items():
            target = Vector(np.array(at) / MM)
            axis = (
                (camera.matrix_world.translation - target).normalized()
                if camera.data.type == "PERSP"
                else camera.matrix_world.col[2].xyz
            )
            hits = []
            for k in pattern.PIECES:
                if k in show and tree[k].ray_cast(target, axis, 4)[0] is not None:
                    hits.append(k)
            if hits:
                obscured[key] = hits
        return {
            "frame": rig.scene.frame_current,
            "joints": joints,
            "marks": marks,
            "feet": feet,
            "rod": {"base": mm(base), "tip": mm(base + direction * c["length"] * 0.001)},
            "fingers": fingers,
            "crossings": crossings,
            "occlusion": obscured,
            "low": {k: round(float(v[:, 2].min() * 1000), 3) for k, v in p.items()},
        }


def scan(rig, full=False, sample=None):
    rig.guard()
    state = rig.state()
    sc = rig.scene
    rows = []
    with evaluate_all(sc):
        station = Station(rig)
        for i in range(sc.frame_start, sc.frame_end + 1) if full else (sc.frame_current,):
            sc.frame_set(i)
            rows.append(station.frame())
            if sample:
                sample(i)
    return {
        "format": "old-sea-body-measure/1",
        "subject": state["name"],
        "axis": "+X left, +Y anterior, +Z up",
        "unit": "mm",
        "fps": SCALE,
        "pose": state["pose"],
        "view": sc["os_view"],
        "shown": state["show"],
        "camera": [list(row) for row in sc.camera.matrix_world],
        "frame": state["frame"],
        "static": dimensions(rig),
        "frames": rows,
    }


def floor_grip(rig):
    rig.guard()
    state = rig.state()
    bone = rig.arm.pose.bones[SOCKET]
    vertical = bone.matrix.col[1].z
    if vertical < 0.35:
        raise ValueError("杆轴斜度过大，无法由当前握点向下点地")
    state["controls"]["grip"] = round(1000 * bone.head.z / vertical, 3)
    return rig.model.recipe(state)
