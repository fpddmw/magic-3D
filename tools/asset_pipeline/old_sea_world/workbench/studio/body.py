"""Full-figure adapter for the existing studio. No dependencies on characters or game files."""

import json
from math import pi

import bpy
import numpy as np
from mathutils import Vector

from . import body_motion as motion
from . import native, pattern, views
from .body_shape import PARTS, PROFILE, SCALE, BodyModel, last_frame
from .model import stable
from .rig import TARGET, TEMP, TOKEN, coords, write
from .surface import MM, hash_array
from .transfer import ROOT

SKIN = "OS.Body"
ROD = "Probe.Rod"
NOTICE = (
    "MakeHuman / MPFB 2 hm08, Data Collection AB, Joel Palmius, Jonas Hauquier. "
    "Blender Studio Human Base Meshes 1.4.1 (reference only). "
    "Quaternius Universal Animation Library Standard. CC0 1.0. "
    "Curated and converted for Old Sea tools. Not production character assets."
)


def part(obj, key):
    obj["os_part"] = key
    for i, slot in enumerate(obj.material_slots):
        if "os_mat_" + str(i) not in obj:
            obj["os_mat_" + str(i)] = slot.material
    return obj


def id_layer(obj, ids):
    attr = obj.data.attributes.new("hm08_id", "INT", "POINT")
    attr.data.foreach_set("value", np.asarray(ids, np.int32))


def point_order(obj, ids, faces):
    mesh = obj.data
    attr = mesh.attributes.get("hm08_id")
    if not attr or len(attr.data) != len(ids) or len(mesh.loops) != faces.size:
        raise ValueError("原始点号或拓扑丢失，禁止回写")
    actual = np.empty(len(ids), np.int32)
    attr.data.foreach_get("value", actual)
    loops = np.empty(len(mesh.loops), np.int32)
    mesh.loops.foreach_get("vertex_index", loops)
    if not np.array_equal(actual, ids) or not np.array_equal(faces.ravel(), loops):
        raise ValueError("点序、面或左右映射已变，未写入原件")


def rod(scene, rig, c):
    radius, height = c["diameter"] / 2, c["length"]
    angles = np.arange(24) * 2 * pi / 24
    sections = [
        (0, 0.85),
        (1, 1),
        (22, 1),
        (c["grip"] - 5, 1),
        (c["grip"] + 5, 1),
        (height - 22, 1),
        (height - 1, 1),
        (height, 0.85),
    ]
    pts = [[r * radius * np.cos(a), r * radius * np.sin(a), z] for z, r in sections for a in angles]
    faces, tags = [], []
    for j in range(len(sections) - 1):
        for i in range(24):
            a, b = j * 24 + i, j * 24 + (i + 1) % 24
            faces.append([a, b, b + 24, a + 24])
            tags.append(int(j in (0, 1, 3, 5, 6)))
    faces += [list(reversed(range(24))), list(range(len(pts) - 24, len(pts)))]
    tags += [1, 1]
    if obj := scene.objects.get(ROD):
        write(obj.data.vertices, np.array(pts))
        obj.data.update()
        obj.matrix_basis = motion.rod_transform(rig, c["grip"] * 0.001)
        return obj
    obj = native.mesh(
        scene,
        ROD,
        np.array(pts),
        faces,
        [
            native.material("Ash", (0.096, 0.117, 0.126)),
            native.material("Datum", (0.88, 0.47, 0.14)),
        ],
        tags=tags,
    )
    obj.parent = rig
    obj.parent_type = "BONE"
    obj.parent_bone = motion.SOCKET
    obj.matrix_basis = motion.rod_transform(rig, c["grip"] * 0.001)
    return part(obj, "rod")


def body_mesh(scene, model, xyz, arm):
    p, s = model.data, model.surface
    if obj := scene.objects.get(SKIN):
        write(obj.data.vertices, xyz[: s.n])
        obj.data.update()
        for i, side in enumerate(("L", "R")):
            eye = scene.objects["Eye." + side]
            center = xyz[14598 + i * 72 : 14670 + i * 72].mean(0)
            # Rebuild from the same canonical local coordinates, avoiding incremental drift.
            write(eye.data.vertices, np.asarray(eye["os_eye_local"]).reshape(-1, 3) + center)
            eye["os_center"] = center.tolist()
            eye.data.update()
        return obj
    # A matte training suit is painted on the actual cage. All points stay accessible.
    q = s.faces
    group = np.zeros(len(q), np.int32)
    # Follow an uninterrupted hm08 waist loop rather than cutting across faces at a height.
    a, b = 4317, 4367
    band = set()
    by_vertex = {}
    for i, row in enumerate(q):
        for j in row:
            by_vertex.setdefault(j, set()).add(i)
    while options := by_vertex[a].intersection(by_vertex[b]) - band:
        i = min(options)
        band.add(i)
        a, b = [v for v in q[i] if v not in (a, b)]
    if len(band) != 42:
        raise ValueError("腰线无法沿原始边环闭合")
    # Flood from the chest, stopping at the waist band.
    queue = [10512]
    seen = set(band)
    while queue:
        i = queue.pop()
        if i in seen:
            continue
        group[i] = 1
        seen.add(i)
        for v in q[i]:
            queue.extend(by_vertex[v] - seen)
    group[list(band)] = 2
    group[(s.group("palm")[q].mean(1) > 0.52) | (s.rest[q, 2].mean(1) > 594)] = 3
    group[s.group("foot")[q].mean(1) > 0.63] = 4
    colors = [
        (0.105, 0.168, 0.20),
        (0.20, 0.328, 0.362),
        (0.62, 0.37, 0.186),
        (0.65, 0.615, 0.54),
        (0.16, 0.204, 0.237),
    ]
    mats = [native.material("Exercise." + str(i), color) for i, color in enumerate(colors)]
    obj = native.mesh(scene, SKIN, xyz[: s.n], p["quads"], mats, tags=group)
    obj.data.uv_layers.new(name="hm08").data.foreach_set("uv", p["uv"].ravel())
    id_layer(obj, np.arange(s.n))
    motion.bind(obj, arm, model.skin, model.meta["bones"])
    part(obj, "skin")
    for i, side in enumerate(("L", "R")):
        center = xyz[14598 + i * 72 : 14670 + i * 72].mean(0)
        # Always quantize the reusable sample in the same unmodified hm08 rest frame.
        # Starting at an edited height would round float32 eye points differently on replay.
        datum = p["xyz"][14598 + i * 72 : 14670 + i * 72].astype(float).mean(0)
        datum[2] -= s.rest[:, 2].min()
        native.fitted_eye(scene, side, {"radius": 14.0, "center": datum}, [mats[3]] * 3)
        eye = scene.objects["Eye." + side]
        local = coords(eye.data.vertices) - datum
        eye["os_eye_local"] = local.ravel().tolist()
        write(eye.data.vertices, local + center)
        eye["os_center"] = center.tolist()
        eye.data.update()
        weights = np.ones((len(eye.data.vertices), 1))
        motion.bind(eye, arm, weights, ["Head"])
        part(eye, "eye")
    return obj


def insert_reference(scene, model, key):
    if key == "none" or scene.objects.get("Studio." + key):
        return
    p = model.data
    rows = np.split(p["loops_" + key], np.cumsum(p["counts_" + key])[:-1])
    scale = model.meta["studio"][key]["scale"]
    points = p["ref_" + key] * np.asarray(scale)
    xyz = points * MM
    xyz -= (xyz.min(0) + xyz.max(0)) / 2
    xyz += [
        1050 if key == "figure" else 780,
        0,
        -xyz[:, 2].min() if key == "figure" else (925 if key == "hand" else 230),
    ]
    mats = [native.material("CC0.Sample", (0.545, 0.483, 0.37))]
    tags = None
    if key == "figure":
        mats.extend(
            [
                native.material("Sample.Top", (0.27, 0.33, 0.33)),
                native.material("Sample.Base", (0.105, 0.15, 0.17)),
            ]
        )
        heights = xyz[np.array(rows), 2].mean(1)
        tags = np.where(heights > 1510, 0, np.where(heights > 1010, 1, 2))
    ref = part(
        native.mesh(scene, "Studio." + key, xyz, [row.tolist() for row in rows], mats, tags=tags),
        "ref",
    )
    ref.hide_select = True
    ref["source"] = stable(model.meta["studio"][key])
    return ref


def display(scene, style):
    if style not in ("clay", "full"):
        raise ValueError("整身只支持分色与白模")
    state = json.loads(scene[TARGET]) if TARGET in scene else {}
    visible = state.get("show", [])
    for obj in scene.objects:
        kind = obj.get("os_part")
        if obj.type != "MESH" or not kind:
            continue
        hide = (kind in PARTS and kind not in visible) or (
            kind == "ref" and obj.name != "Studio." + state.get("reference", "none")
        )
        obj.hide_render = hide
        obj.hide_set(hide)
        for i, slot in enumerate(obj.material_slots):
            slot.material = (
                scene["os_clay"] if style == "clay" and kind != "guide" else obj["os_mat_" + str(i)]
            )
    scene["os_style"] = style


def initialize(scene):
    scene["os_base"] = "body"
    scene["os_profile"] = PROFILE
    scene["os_asset_notice"] = NOTICE + "\n" + (ROOT / "library/CC0-1.0.txt").read_text()
    scene["os_clay"] = native.material("Ceramic", (0.62, 0.64, 0.61))
    scene["os_soft"] = False
    scene["os_style"] = "full"
    scene["os_light"] = "follow"
    native.stage(scene)
    for ob in scene.objects:
        if ob.type == "LIGHT":
            ob.location = ob.location * 4.25 + Vector((0, 0, 1.02))
            ob.data.size *= 4.25
            ob.data.energy *= 18
    scene.camera.data.type = "ORTHO"
    scene.camera.data.clip_end = 11.0
    controller = bpy.data.objects.new(TARGET, None)
    controller[TOKEN] = PROFILE
    controller.empty_display_size = 0.025
    scene.collection.objects.link(controller)
    bpy.context.view_layer.update()
    views.view(scene, "other")
    views.light(scene, False)
    views.illumination(scene, "reference")


def new():
    source = bpy.context.scene
    if bpy.data.filepath or len(bpy.data.scenes) != 1:
        raise ValueError("请从工作台首页另开全身工程")
    scene = bpy.data.scenes.new("旧海 · 整身")
    bpy.context.window.scene = scene
    bpy.data.scenes.remove(source)
    initialize(scene)
    return scene


def centres(rig):
    """Store subject-space centres once. The version baseline owns comparison cameras."""
    arm = rig.arm
    palm = arm.pose.bones["RightHand"].tail.copy()
    joint = arm.pose.bones["Neck"].head.copy()
    soles = [
        (arm.pose.bones[side + "Foot"].head + arm.pose.bones[side + "ToeBase"].tail) / 2
        for side in ("Left", "Right")
    ]
    average = (soles[0] + soles[1]) / 2
    return {
        "palm": list(palm),
        "inner": list(palm),
        "neck": list(joint),
        "sole": list(average + Vector((0, 0, 0.085))),
        "plan": list(average),
    }


class BodyRig:
    is_body = True

    def __init__(self, scene):
        self.scene = scene
        self.model = BodyModel()
        self.controller = scene.objects[TARGET]

    @property
    def arm(self):
        return self.scene.objects[motion.ARM]

    @property
    def face(self):
        return self.scene.objects[SKIN]

    def evaluate(self):
        return pattern.evaluated(self.face) * MM

    def state(self):
        state = json.loads(self.scene[TARGET])
        state["frame"] = self.scene.frame_current
        return self.model.recipe(state)

    def update(self, study):
        if bpy.context.mode != "OBJECT" or self.scene.objects.get(TEMP):
            raise ValueError("请先收回雕刻副本并回到物体模式")
        scene, model = self.scene, self.model
        study = model.recipe(study)
        xyz = model.coordinates(study)
        paper = pattern.resolve(model, xyz, study)
        if TARGET in scene:
            old = json.loads(scene[TARGET])
            if (
                all(
                    old.get(k) == v
                    for k, v in study.items()
                    if k not in ("frame", "name", "show", "marks", "locks")
                )
                and old["locks"] == study["locks"]
            ):
                scene[TARGET] = stable(study)
                scene.frame_set(study["frame"])
                display(scene, scene["os_style"])
                return
        arm = motion.armature(scene, model, xyz, study)
        body_mesh(scene, model, xyz, arm)
        rod(scene, arm, study["controls"])
        pattern.assemble(scene, arm, model, study, paper)
        for name in pattern.PIECES:
            part(scene.objects["Piece." + name], name)
        floor = scene.objects.get("Ground") or native.mesh(
            scene,
            "Ground",
            np.array(
                [
                    [-65000, -65000, -0.4],
                    [65000, -65000, -0.4],
                    [65000, 65000, -0.4],
                    [-65000, 65000, -0.4],
                ],
                float,
            ),
            [[0, 3, 2, 1]],
            [native.material("Floor", (0.135, 0.168, 0.176))],
        )
        floor.hide_select = True
        if not floor.get("os_part"):
            part(floor, "guide")
        for reference in model.meta["studio"]:
            insert_reference(scene, model, reference)
        motion.animate(arm, scene, model, xyz, study)
        scene[TARGET] = stable(study)
        if "os_centres" not in scene:
            scene["os_centres"] = centres(self)
        display(scene, scene["os_style"])
        bpy.context.view_layer.update()
        bpy.context.view_layer.objects.active = self.controller
        self.controller.select_set(True)
        scene["os_guard"] = signature(self)

    def edit_points(self, crop):
        p = self.model.data
        if crop:
            ids = p["crop"]
            lookup = np.full(self.model.surface.n, -1, int)
            lookup[ids] = np.arange(len(ids))
            cut = lookup[p["quads"]]
            return ids, cut[(cut >= 0).all(axis=1)]
        return np.arange(self.model.surface.n), p["quads"]

    def sculpt(self, crop=False):
        self.guard()
        state = self.state()
        if state["pattern"]:
            raise ValueError("请先释放纸样与落布层")
        if crop and "head" in state["locks"]:
            raise ValueError("头部已锁定。只在副本明确解除保护后再打开")
        ids, faces = self.edit_points(crop)
        copy = native.mesh(
            self.scene, TEMP, coords(self.face.data.vertices)[ids], faces, [self.scene["os_clay"]]
        )
        id_layer(copy, ids)
        copy["os_crop"] = crop
        copy["os_base_key"] = pattern.fingerprint(state)
        copy["os_hid"] = [
            o.name for o in self.scene.objects if o.get("os_part") and not o.hide_get()
        ]
        for name in copy["os_hid"]:
            self.scene.objects[name].hide_set(True)
        for obj in bpy.context.selected_objects:
            obj.select_set(False)
        copy.select_set(True)
        bpy.context.view_layer.objects.active = copy
        return copy

    def finish(self, cancel=False, side="both", mask="all"):
        obj = self.scene.objects.get(TEMP)
        if not obj:
            raise ValueError("未打开手雕副本")
        if bpy.context.mode != "OBJECT":
            bpy.ops.object.mode_set(mode="OBJECT")
        if not cancel:
            state = self.state()
            if obj["os_base_key"] != pattern.fingerprint(state):
                raise ValueError("手雕开始后输入有变，请恢复原帧或取消副本")
            if (
                not np.allclose(np.array(obj.matrix_world), np.eye(4), rtol=0, atol=1e-6)
                or obj.modifiers
            ):
                raise ValueError("只收原点号编辑，禁止变换物体或添加修改器")
            crop = obj["os_crop"]
            ids, faces = self.edit_points(crop)
            point_order(obj, ids, faces)
            diff = coords(obj.data.vertices) - coords(self.face.data.vertices)[ids]
            if crop:
                state = self.model.clip_bridge(
                    state,
                    {
                        "profile": "old_sea_mpfb",
                        "unit": "mm",
                        "ids": ids,
                        "topology": self.model.surface.topology,
                        "delta_mm": diff,
                    },
                )
            else:
                state = self.model.append(state, diff, "整身 · 手雕", side, mask)
            self.model.coordinates(state)
        for name in obj["os_hid"]:
            self.scene.objects[name].hide_set(False)
        data = obj.data
        bpy.data.objects.remove(obj, do_unlink=True)
        if not data.users:
            bpy.data.meshes.remove(data)
        bpy.context.view_layer.objects.active = self.controller
        self.controller.select_set(True)
        if not cancel:
            self.update(state)

    def guard(self):
        if (
            self.scene.unit_settings.scale_length != 1
            or self.scene.unit_settings.system != "METRIC"
        ):
            raise ValueError("工程必须是米制，1 Blender 单位 = 1 米")
        if (
            self.scene.render.fps != SCALE
            or self.scene.render.fps_base != 1.0
            or self.scene.frame_subframe != 0
        ):
            raise ValueError("动作时基或相位不符")
        state = self.state()
        if self.scene.frame_start != 1 or self.scene.frame_end != last_frame(state["pose"]):
            raise ValueError("动作帧范围变化，请使用原始相位")
        if self.scene.objects.get(TEMP) or bpy.context.mode != "OBJECT":
            raise ValueError("先退出编辑并完成手雕副本")
        point_order(self.face, np.arange(self.model.surface.n), self.model.surface.faces)
        xyz = self.model.coordinates(state)
        pattern.resolve(self.model, xyz, state)
        if not np.allclose(
            coords(self.face.data.vertices), xyz[: self.model.surface.n], rtol=0, atol=0.00025
        ):
            raise ValueError("控制网与原点号位置不一致。局部调整请使用手雕副本")
        if signature(self) != self.scene["os_guard"]:
            raise ValueError("原始部件、静止轴、权重、挂点或动作轨已改变，保留副本")
        for key in PARTS:
            if any(
                o.hide_render != (key not in state["show"])
                for o in self.scene.objects
                if o.get("os_part") == key
            ):
                raise ValueError("分层与方案不符，请从侧栏切换 · " + key)


def signature(rig):
    """Bind geometry, influence order, parent axes and the unbaked action independently of time."""
    arm = rig.arm
    if arm.get("os_part") != "rig" or rig.face.parent != arm:
        raise ValueError("缺少临时骨架或蒙皮")
    if not arm.animation_data or not arm.animation_data.action:
        raise ValueError("缺少原动作")
    if set(arm.data.bones.keys()) != {motion.ROOT, motion.SOCKET, *rig.model.meta["bones"]}:
        raise ValueError("缺失骨段或附加了未登记骨段")
    bar = rig.scene.objects.get(ROD)
    if (
        not bar
        or bar.parent != arm
        or bar.parent_type != "BONE"
        or bar.parent_bone != motion.SOCKET
    ):
        raise ValueError("右手杆缺少唯一握点")

    def quantized(a):
        return hash_array(np.round(np.asarray(a, float) * 1e5).astype("<i8"))

    if (
        arm.data.pose_position != "POSE"
        or arm.animation_data.nla_tracks
        or arm.animation_data.drivers
    ):
        raise ValueError("只允许当前试件的原始动作轨")
    if any(
        b.constraints
        or b.rotation_mode != "QUATERNION"
        or not np.allclose(b.scale, 1.0, rtol=0, atol=1e-6)
        or (b.name not in (motion.ROOT, "Hips") and b.location.length > 1e-6)
        for b in arm.pose.bones
    ):
        raise ValueError("骨段姿势存在额外变换或约束")
    if not np.allclose(np.array(arm.pose.bones[motion.SOCKET].matrix_basis), np.eye(4), atol=1e-6):
        raise ValueError("挂点重复施加了局部变换")
    bones = [
        (
            b.name,
            b.parent.name if b.parent else "",
            quantized(b.matrix_local),
            round(b.length, 5),
            b.use_deform,
            b.inherit_scale,
            b.use_inherit_rotation,
        )
        for b in arm.data.bones
    ]
    curves = []
    for f in arm.animation_data.action.fcurves:
        a = np.empty(len(f.keyframe_points) * 2, np.float32)
        f.keyframe_points.foreach_get("co", a)
        if any(k.interpolation != "LINEAR" for k in f.keyframe_points):
            raise ValueError("动作轨插值已改变")
        live = arm.path_resolve(f.data_path)[f.array_index]
        if abs(live - f.evaluate(rig.scene.frame_current)) > 1e-5:
            raise ValueError("当前姿势与原始动作轨不一致")
        curves.append([f.data_path, f.array_index, hash_array(a), f.mute, len(f.modifiers)])
    parts = {}
    for obj in rig.scene.objects:
        if not obj.get("os_part"):
            continue
        if obj.constraints or (obj != arm and obj.animation_data):
            raise ValueError("部件存在未记录的动画或约束 · " + obj.name)
        info = {
            "transform": quantized(obj.matrix_basis),
            "parent": obj.parent.name if obj.parent else "",
            "inverse": quantized(obj.matrix_parent_inverse),
            "parent_type": obj.parent_type,
            "bone": obj.parent_bone,
            "part": obj["os_part"],
            "mods": [],
        }
        for mod in obj.modifiers:
            if mod.type != "ARMATURE" or mod.object != arm:
                raise ValueError("部件绑定已变 · " + obj.name)
            info["mods"].append(
                (
                    mod.type,
                    mod.show_render,
                    mod.show_viewport,
                    mod.use_vertex_groups,
                    mod.use_deform_preserve_volume,
                    mod.vertex_group,
                    mod.use_bone_envelopes,
                )
            )
        if obj.type == "MESH":
            data = obj.data
            if data.shape_keys:
                raise ValueError("编辑应先收回手雕副本 · " + obj.name)
            info["uv"] = {}
            for layer in data.uv_layers:
                values = np.empty(2 * len(layer.data), "<f4")
                layer.data.foreach_get("uv", values)
                info["uv"][layer.name] = hash_array(values)
            info["xyz"] = hash_array(coords(data.vertices))
            values = np.array(
                [(v.index, w.group, w.weight) for v in data.vertices for w in v.groups], "<f4"
            )
            info["weights"] = hash_array(values)
            info["names"] = list(obj.vertex_groups.keys())
            loops = np.empty(len(data.loops), np.int32)
            data.loops.foreach_get("vertex_index", loops)
            info["faces"] = hash_array(loops)
            info["edges"] = hash_array(np.asarray([e.vertices[:] for e in data.edges], "<i4"))
        parts[obj.name] = info
    return pattern.fingerprint([parts, sorted(curves), bones])
