"""Native, layered body editing inside the studio's existing project and revision system.

BodyRig's hm08 sliders are evaluated once on entry. The actual mesh, rig, attachments and
multires grids become the local source. A revision never depends on a character's Python code.
"""

import json
from base64 import b64decode, b64encode
from io import BytesIO
from pathlib import Path
from tempfile import TemporaryDirectory
from types import SimpleNamespace
from zipfile import ZipFile

import bpy
import numpy as np

from . import body, history, native
from . import multires as mr
from .files import load_recipe
from .model import sculpt_delta, stable
from .rig import TARGET, TEMP, TOKEN, write
from .surface import MM, bounded, hash_array, triple
from .transfer import ROOT

PROFILE = "old_sea_studio"
LIBRARY = ROOT / "library" / "realistic.json"
SOURCE = "os_source_mesh"
ACTION = "os_source_action"
PLAIN = "OS · 同级普通细分"
LAYER = "os_delta_"


def digest(value):
    return history.digest(stable(value).encode())


def encode(**arrays):
    stream = BytesIO()
    np.savez_compressed(stream, **arrays)
    return b64encode(stream.getvalue()).decode("ascii")


def decode(content):
    with np.load(BytesIO(b64decode(content, validate=True)), allow_pickle=False) as data:
        return dict(data)


def store_layer(ctrl, layer, arrays):
    blob = encode(**arrays)
    layer["data"] = history.digest(blob.encode())
    ctrl[LAYER + layer["data"][:32]] = blob


def payload(ctrl, layer):
    key = layer["data"]
    data = ctrl.get(LAYER + key[:32])
    if not data or history.digest(data.encode()) != key:
        raise ValueError("编辑层缺失或被修改 · " + layer["name"])
    return decode(data)


def inspection_tint(mesh, height):
    """A continuous inspection suit on native points. No shell or seam at an edge loop."""
    x, _, z = (mr.points(mesh) * MM).T
    edge = np.maximum.reduce(
        [
            z - 0.862 * height,
            0.057 * height - z,
            np.minimum(np.abs(x) - 0.206 * height, 0.576 * height - z),
        ]
    )
    mask = mesh.attributes.new("OS.Inspection", "FLOAT", "POINT")
    mask.data.foreach_set("value", np.ascontiguousarray(0.5 + edge / 100.0, dtype="<f4"))
    for mat in mesh.materials:
        if mat.get("os_inspection"):
            continue
        tree = mat.node_tree
        attr = tree.nodes.new("ShaderNodeAttribute")
        attr.attribute_name = mask.name
        attr.location = (-680, 160)
        color = tree.nodes.new("ShaderNodeValToRGB")
        color.location = (-425, 160)
        a, b = color.color_ramp.elements
        a.position, b.position = 0.491, 0.509
        a.color = (0.115, 0.235, 0.303, 1)
        b.color = (0.55, 0.55, 0.50, 1)
        tree.links.new(attr.outputs["Fac"], color.inputs["Fac"])
        tree.links.new(color.outputs[0], tree.nodes["Principled BSDF"].inputs["Base Color"])
        mat["os_inspection"] = True


def studio_body(variant):
    """Append only the selected upstream collection and preserve the native grid object."""
    book = load_recipe(LIBRARY)
    src = book["bodies"][variant]
    with TemporaryDirectory() as td:
        path = Path(td) / "realistic.blend"
        with ZipFile(LIBRARY.with_suffix(".zip")) as lib:
            data = lib.read(path.name)
        if history.digest(data) != book["blend"]:
            raise ValueError("原层库与来源记录不同")
        path.write_bytes(data)
        with bpy.data.libraries.load(str(path), link=False) as (_, dest):
            dest.collections = [src["collection"]]
        col = dest.collections[0]
    if not col or not col.asset_data or col.asset_data.license != "CC0":
        raise ValueError("缺少原始 CC0 资产")
    sc = body.new()
    sc.collection.children.link(col)
    obj = col.objects[src["object"]]
    offset = obj.location.copy()
    for part in col.objects:
        part.location -= offset
        if part == obj:
            # Inspection colour sits on the surface. It never changes the shape or normals.
            p = mr.points(obj.data) * MM
            ids = mr.get(obj.data.loops, "vertex_index", np.int32)
            starts = mr.get(obj.data.polygons, "loop_start", np.int32)
            centre = (
                np.add.reduceat(p[ids], starts, axis=0)
                / mr.get(obj.data.polygons, "loop_total", np.int32)[:, None]
            )
            height = p[:, 2].max()
            ends = (
                (centre[:, 2] > height * 0.853)
                | (centre[:, 2] < height * 0.061)
                | ((np.abs(centre[:, 0]) > height * 0.199) & (centre[:, 2] < height * 0.574))
            )
            obj.data.materials.append(native.material("OS · 结构检视", (0.115, 0.235, 0.303)))
            obj.data.materials.append(native.material("OS · 陶土", (0.55, 0.55, 0.50)))
            obj.data.polygons.foreach_set("material_index", ends.astype(np.int32))
            inspection_tint(obj.data, height)
            body.part(part, "skin")
        else:
            part.data.materials.append(native.material("OS · 试件眼球", (0.345, 0.351, 0.330)))
            body.part(part, "eye")
    bpy.context.view_layer.update()
    for n, original in enumerate(src["levels"]):
        with mr.evaluated(obj, n) as mesh:
            if (
                len(mesh.vertices) != original["points"]
                or hash_array(mr.points(mesh)) != original["coords"]
            ):
                raise ValueError(f"上游第 {n} 级坐标与记录不一致")
    sc["os_asset_notice"] = (
        "Blender Studio Human Base Meshes 1.4.1 · "
        + src["collection"]
        + " · CC0. Removed display offset. Added inspection colours.\n"
        + (LIBRARY.parent / "CC0-1.0.txt").read_text()
    )
    mr.grids(obj).levels = 2
    return adopt(sc, obj, src["collection"], {"bundle": book["bundle"], "asset": src["object"]})


def promote(rig, depth=0):
    """Freeze the slider result on a working copy, retaining its rig and pose."""
    rig.guard()
    sc = rig.scene
    original = rig.state()
    if depth:
        mr.subdivide(rig.face, depth)
    sc["os_proportion"] = stable(original)
    return adopt(
        sc,
        rig.face,
        original["name"],
        {"profile": original["profile"], "study": digest(original)},
        old=original,
    )


def choose_skin(scene, name):
    if name:
        obj = scene.objects.get(name)
        if not obj or obj.type != "MESH":
            raise ValueError("找不到身体对象 · " + name)
        return obj
    options = [o for o in scene.objects if o.type == "MESH" and mr.grids(o)]
    if len(options) != 1:
        raise ValueError("请用 --skin 指定唯一身体网格名")
    return options[0]


def external(scene, source, name=None):
    obj = choose_skin(scene, name)
    mr.validate(obj)
    if scene.unit_settings.scale_length != 1 or scene.unit_settings.system == "IMPERIAL":
        raise ValueError("源工程需以米为单位，比例为 1")
    if scene.objects.get(TARGET) or scene.objects.get(TEMP) or TARGET in scene:
        raise ValueError("源工程已有工作台控制或手雕副本")
    if len(scene.view_layers) != 1:
        raise ValueError("外部原件需为单个场景、单一视图层")
    # Preserve the source light/camera data in the working copy. Keep it outside the
    # comparison setup so an imported key or animated camera cannot change the plates.
    saved = scene["os_asset_notice"] if "os_asset_notice" in scene else "外部整身 · " + source.name
    if scene.world:
        scene["os_source_world"] = scene.world
    archive = bpy.data.collections.new("OS · 原件相机与灯光")
    scene["os_original_stage"] = archive
    for i, o in enumerate(list(scene.objects)):
        if o.type not in ("LIGHT", "CAMERA"):
            continue
        if o == scene.camera:
            scene["os_source_camera"] = o
        o["os_original_name"] = o.name
        o.name = f"OS.Source.{i:03} · " + o.name
        parents = list(o.users_collection)
        archive.objects.link(o)
        for parent in parents:
            parent.objects.unlink(o)
    for marker in scene.timeline_markers:
        if marker.camera:
            marker.camera = None
    scene.render.use_compositing = False
    scene.render.use_sequencer = False
    scene.render.pixel_aspect_x = scene.render.pixel_aspect_y = 1
    scene.render.use_border = False
    scene.render.use_motion_blur = False
    scene.view_settings.exposure = 0
    scene.view_settings.gamma = 1
    scene.view_layers[0].material_override = None
    body.initialize(scene)
    scene["os_asset_notice"] = saved
    bpy.context.view_layer.update()
    for ob in scene.objects:
        if ob.type == "MESH":
            body.part(ob, "skin" if ob == obj else ob.get("os_part", "attached"))
    return adopt(scene, obj, source.stem, {"file": source.name, "sha256": history.checksum(source)})


def weights_digest(mesh):
    if not mesh.vertices:
        return None
    data = np.array(
        [(v.index, w.group, w.weight) for v in mesh.vertices for w in v.groups], dtype="<f8"
    )
    return hash_array(data)


def attachment_groups(scene):
    return sorted(
        {
            o.get("os_part")
            for o in scene.objects
            if o.type == "MESH"
            and o.get("os_part")
            and o.get("os_part") not in {"skin", "ref", "attached"}
            and not o.hide_render
        }
    )


def adopt(scene, obj, name, source, old=None):
    from . import deformation

    cage = mr.validate(obj)
    shape = mr.shape_id(obj)
    show_level(obj, mr.grids(obj).levels if mr.level(obj) else 0)
    if not 0.15 < np.ptp(mr.points(obj.data)[:, 2]) < 12:
        raise ValueError("检查源工程长度单位与朝向，身体高度应以米计")
    ctrl = scene.objects[TARGET]
    ctrl[TOKEN] = PROFILE
    scene["os_profile"] = PROFILE
    scene["os_base"] = "body"
    scene["os_form"] = obj.name
    ctrl[SOURCE] = obj.data.copy()
    arm = mr.armature(obj)
    binding = deformation.binding(arm)
    if arm and arm.animation_data and arm.animation_data.action:
        ctrl[ACTION] = arm.animation_data.action.copy()
    identity = {
        "profile": PROFILE,
        "format": 2,
        "topology": cage["topology"],
        "basis": digest(shape),
        "origin": digest(source),
        "rig": binding,
    }
    if "os_centres" not in scene:
        scene["os_centres"] = {}
    if not scene["os_centres"]:
        p = mr.points(obj.data)
        height = float(p[:, 2].max())
        hand = p[np.argmin(p[:, 0])]
        scene["os_centres"] = {
            "neck": [0.0, 0.0, height * 0.84],
            "palm": hand.tolist(),
            "inner": hand.tolist(),
            "sole": [0.0, 0.0, height * 0.08],
        }
    state = {
        "profile": PROFILE,
        "identity": identity,
        "editor": 1,
        "source": source,
        "name": name,
        "show": attachment_groups(scene),
        "pose": old["pose"] if old else ("native" if arm else "rest"),
        "frame": scene.frame_current,
        "controls": {},
        "layers": [],
        "marks": {},
        "reference": (old or {}).get("reference", "none"),
        "pattern": {},
        "locks": [],
        "masks": {},
        "geometry": shape,
        "base": shape,
        "weights": weights_digest(obj.data),
        "groups": list(obj.vertex_groups.keys()),
        "grid": mr.level(obj),
        "display": mr.grids(obj).levels if mr.level(obj) else 0,
        "track": deformation.action_key(arm),
        "joins": [],
        "actions": [],
    }
    scene[TARGET] = stable(state)
    rig = FormRig(scene)
    rig.refresh()
    return rig


def show_level(obj, mode):
    multi = mr.grids(obj)
    sub = obj.modifiers.get(PLAIN)
    if sub:
        obj.modifiers.remove(sub)
    if not multi:
        if mode not in (0, "top"):
            raise ValueError("当前只有控制网")
        return
    if mode == "plain":
        sub = obj.modifiers.new(PLAIN, "SUBSURF")
        obj.modifiers.move(len(obj.modifiers) - 1, 1)
        mr.plain_options(multi, sub)
        sub.levels = sub.render_levels = multi.total_levels
        multi.show_viewport = multi.show_render = False
    else:
        n = mr.resolution(obj, mode)
        multi.show_viewport = multi.show_render = bool(n)
        multi.levels = multi.render_levels = n


def display(scene, style):
    if style not in ("clay", "full"):
        raise ValueError("整身只支持分色或白泥")
    for ob in scene.objects:
        if ob.type != "MESH" or ob.name == TEMP:
            continue
        for i, slot in enumerate(ob.material_slots):
            key = "os_mat_" + str(i)
            if key in ob:
                slot.material = (
                    scene["os_clay"]
                    if style == "clay" and ob.get("os_part") != "guide"
                    else ob[key]
                )
    scene["os_style"] = style


class FormRig(body.BodyRig):
    is_form = True

    def __init__(self, scene):
        self.scene = scene
        self.controller = next(o for o in scene.objects if o.get(TOKEN) == PROFILE)
        self.model = SimpleNamespace(
            profile={"id": PROFILE}, stamp=self.state()["identity"], spec={}
        )

    @property
    def face(self):
        obj = self.scene.objects.get(self.scene["os_form"])
        if not obj:
            obj = next((o for o in self.scene.objects if o.get("os_part") == "skin"), None)
        if not obj:
            raise ValueError("找不到登记的身体，请恢复原名")
        return obj

    @property
    def arm(self):
        return mr.armature(self.face)

    def state(self):
        state = json.loads(self.scene[TARGET])
        state["frame"] = self.scene.frame_current
        return state

    def refresh(self):
        state = self.state()
        self.controller["summary"] = stable(
            {
                k: state[k]
                for k in (
                    "name",
                    "locks",
                    "marks",
                    "grid",
                    "geometry",
                    "groups",
                    "display",
                    "pose",
                    "joins",
                )
            }
        )
        bpy.context.view_layer.update()

    def update(self, state):
        """Revision panel can rename the current file. Geometry changes go through transact."""
        if {**state, "name": self.state()["name"]} != self.state():
            raise ValueError("形体版本请从原 edit.blend 恢复")
        self.scene[TARGET] = stable(state)
        self.refresh()

    def guard(self):
        from . import deformation, response

        if bpy.context.mode != "OBJECT" or self.scene.objects.get(TEMP):
            raise ValueError("请先收回或放弃手雕副本")
        s, obj = self.state(), self.face
        response.validate(self, s)
        for key, name in s.get("unmounted", {}).items():
            part = self.controller.get("os_unmounted_" + key)
            if (
                not part
                or part.name not in bpy.data.objects
                or self.scene.objects.get(part.name)
                or part.get("os_part") != key
            ):
                raise ValueError("撤下的原件缺失或被手工重装 · " + name)
        if (
            self.scene.unit_settings.scale_length != 1
            or self.scene.unit_settings.system == "IMPERIAL"
        ):
            raise ValueError("身体工程的长度单位应为米，比例 1")
        if (
            list(obj.vertex_groups.keys()) != s["groups"]
            or weights_digest(obj.data) != s["weights"]
        ):
            raise ValueError("顶点组或权重已在图层外修改")
        if mr.level(obj) != s["grid"] or mr.validate(obj) != {
            k: v for k, v in s["geometry"].items() if k != "upper"
        }:
            raise ValueError("控制网、点序或级数已在图层外修改")
        if mr.level(obj) and mr.shape_id(obj) != s["geometry"]:
            raise ValueError("Multires 已在图层外修改，不能把新动作套到未知表面")
        if s["joins"]:
            mapping = self.controller.get("os_graft_map", "")
            if history.digest(mapping.encode()) != s["joins"][-1]["map"]:
                raise ValueError("接颈的点面对应已变")
        for value in s["masks"].values():
            if isinstance(value, dict) and "attribute" in value:
                for mesh in (self.face.data, self.controller[SOURCE]):
                    a = mesh.attributes.get(value["attribute"])
                    if not a or hash_array(mr.get(a.data, "value", "<f4")) != value["digest"]:
                        raise ValueError("固定分区已在图层外修改")
        if s.get("editor") and mr.level(obj):
            m = mr.grids(obj)
            n = s["display"]
            show = n not in ("plain", 0)
            if (
                m.show_viewport != show
                or m.show_render != show
                or (show and (m.levels != n or m.render_levels != n))
            ):
                raise ValueError("视口与渲染级别不一致，请用分层面板切换")
        if (
            deformation.binding(self.arm) != s.get("bind", s["identity"]["rig"])
            or deformation.action_key(self.arm) != s["track"]
        ):
            raise ValueError("骨架或动作已在图层外修改")
        if s["display"] == "plain":
            sub = obj.modifiers.get(PLAIN)
            if (
                not sub
                or not sub.show_viewport
                or sub.levels != mr.level(obj)
                or not sub.show_render
                or sub.render_levels != sub.levels
            ):
                raise ValueError("请恢复同级细分显示")
        for layer in s["layers"]:
            payload(self.controller, layer)
        if s.get("proxies"):
            from . import makeclothes

            makeclothes.guard(self, s)
        if s["pattern"]:
            from . import tailoring

            tailoring.guard(self)
        if s.get("motion"):
            from . import motion

            motion.check(self, s)

    def set_view(self, mode):
        if mode != "plain":
            mode = mr.resolution(self.face, mode)
        if mode == "plain" and not mr.level(self.face):
            raise ValueError("此网没有雕刻层")
        show_level(self.face, mode)
        self.scene[TARGET] = stable({**self.state(), "display": mode})
        self.refresh()

    def remember(self, op):
        state = self.state()
        name = op["name"]
        masked = state["masks"]
        if not name or name in state["groups"] or name in masked or name == "all":
            raise ValueError("分区需要一个不重复的名字")
        part = op["mask"]
        mesh = self.face.data
        if isinstance(part, dict) and "indices" in part:
            if part.get("topology") != state["base"]["topology"] or set(part) != {
                "indices",
                "topology",
            }:
                raise ValueError("点号分区需给出对应的控制网拓扑")
            ids = np.asarray(part["indices"])
            if (
                ids.ndim != 1
                or not np.issubdtype(ids.dtype, np.integer)
                or not len(ids)
                or ids.min() < 0
                or ids.max() >= len(mesh.vertices)
            ):
                raise ValueError("点号分区越界或为空")
            field = np.zeros(len(mesh.vertices))
            field[ids] = 1.0
        else:
            field = mr.WorkingSurface(mesh, state["groups"], masked).mask(part)
        if not (field > 0).any():
            raise ValueError("此区域未覆盖控制点")
        if op.get("fixed") or isinstance(part, dict) and "indices" in part:
            # These are point attributes on both copies. Blender interpolates the
            # boundary on each grid. A hard lock protects every influenced point.
            key = "OS.Fixed." + digest(name)[:16]
            copies = (mesh, self.controller[SOURCE])
            if any(key in item.attributes for item in copies):
                raise ValueError("已存在同名点域")
            field = np.ascontiguousarray(field, dtype="<f4")
            part = {
                "attribute": key,
                "hard": bool(op.get("hard", True)),
                "digest": hash_array(field),
            }
            for item in copies:
                a = item.attributes.new(key, "FLOAT", "POINT")
                a.data.foreach_set("value", field)
                item.update()
        masked[name] = part
        if op.get("lock"):
            state["locks"].append(name)
        self.scene[TARGET] = stable(state)
        self.refresh()

    def selection(self, surface, state):
        return 1.0 - surface.mask(state["locks"])

    def write_surface(self, op, delta=None):
        state = self.state()
        n = mr.resolution(self.face, op.get("level", 0))
        if n not in (0, mr.level(self.face)):
            raise ValueError("直接写低网或最高层，中间层供观察")
        kind = "surface"
        if "trigger" in op:
            from . import response

            if n:
                raise ValueError("关节驱动从控制网传到高层，请选控制网")
            response.check(self, op["trigger"])
            kind = "corrective"
        with mr.rest_copy(self.face, copy=False) as tmp, mr.evaluated(tmp, n) as mesh:
            surface = mr.WorkingSurface(mesh, state["groups"], state["masks"])
            if op.get("topology", surface.topology) != surface.topology:
                raise ValueError("笔触不属于当前网格或当前层")
            if delta is None:
                if op["tool"] == "delta":
                    delta = sculpt_delta(surface, op)
                elif op["tool"] == "fold":
                    from .tailoring import fold

                    delta = fold(surface, op)
                else:
                    delta = surface.brush(op, surface.rest)
            if delta.shape != (surface.n, 3) or not np.isfinite(delta).all():
                raise ValueError("位移层数据异常")
            delta = delta * self.selection(surface, state)[:, None]
            if op.get("tool") == "sculpt":
                delta *= surface.selection(op)[:, None]
            idx = np.flatnonzero(np.linalg.norm(delta, axis=1) > 1e-5)
            if not len(idx):
                raise ValueError("没有点改变，检查分区、保护范围与级别")
            key = surface.topology
        self.push(
            op,
            kind,
            {"indices": idx.astype("<i4"), "mm": delta[idx].astype("<f4")},
            level=n,
            topology=key,
            points=len(idx),
            max_mm=float(np.linalg.norm(delta[idx], axis=1).max()),
        )

    def push(self, op, kind, data, **meta):
        name = op.get("name", op["tool"]).strip()
        if not name:
            raise ValueError("请给修改层命名")
        state = self.state()
        layer = {
            "name": name,
            "tool": op["tool"],
            "kind": kind,
            "weight": bounded(op.get("weight", 1), -2, 2, "layer"),
            "locked": list(state["locks"]),
            "operation": {
                k: v
                for k, v in op.items()
                if k not in ("mm", "indices", "values") or np.isscalar(v)
            },
            **meta,
        }
        store_layer(self.controller, layer, data)
        state["layers"].append(layer)
        try:
            self.rebuild(state, kind)
        except Exception:
            key = LAYER + layer["data"][:32]
            if all(other["data"] != layer["data"] for other in self.state()["layers"]):
                del self.controller[key]
            raise

    def weight(self, i, value):
        state = self.state()
        if not isinstance(i, int) or not 0 <= i < len(state["layers"]):
            raise ValueError("图层号超出范围")
        layer = state["layers"][i]
        layer["weight"] = bounded(value, -2, 2, "layer")
        self.rebuild(state, layer["kind"])

    def rebuild(self, state, kind):
        """Re-evaluate from the immutable source. Publish only a fully solved replacement."""
        from . import deformation

        if state["pattern"]:
            raise ValueError("已有绑定的纸样。先另存并释放纸样，再改身体或姿态")
        layers = state["layers"]

        def entries(what):
            for layer in layers:
                if layer["kind"] == what and layer["weight"] != 0:
                    yield layer, payload(self.controller, layer)

        if kind == "pose":
            deformation.rebuild(self, list(entries("pose")), state)
        elif kind == "joint":
            deformation.rest_edit(self, list(entries("joint")), state)
        else:
            source = self.controller[SOURCE]
            if mr.shape_id(self.face, source) != state["base"]:
                raise ValueError("基准已变，不能叠加位移")
            with mr.rest_copy(self.face, base=source) as tmp:

                def push_level(level, xyz):
                    key = state["base"]["upper" if level else "topology"]
                    for layer, p in entries("surface"):
                        if layer["level"] != level:
                            continue
                        if (key["topology"] if level else key) != layer["topology"]:
                            raise ValueError("操作层与当前点序不同")
                        xyz[p["indices"]] += p["mm"] * layer["weight"]
                    return xyz

                if any(l["kind"] == "surface" and l["level"] == 0 and l["weight"] for l in layers):
                    write(tmp.data.vertices, push_level(0, mr.points(tmp.data) * MM))
                    tmp.data.update()
                deformation.weights(tmp, list(entries("weights")))
                if any(l["kind"] == "surface" and l["level"] and l["weight"] for l in layers):
                    desired = push_level(state["grid"], mr.real(tmp))
                    state["write_error_mm"] = mr.reshape(tmp, desired)
                else:
                    state.pop("write_error_mm", None)
                state["geometry"] = mr.shape_id(tmp)
                state["weights"] = weights_digest(tmp.data)
                if state.get("proxies"):
                    from . import makeclothes

                    makeclothes.rebuild(self, state, tmp.data)
                from . import response

                response.apply(self, tmp, entries("corrective"), state)
                old = self.face.data
                self.face.data = tmp.data
                if not old.users:
                    bpy.data.meshes.remove(old)
        self.scene[TARGET] = stable(state)
        display(self.scene, self.scene["os_style"])
        self.refresh()

    def mark(self, name, index):
        if not isinstance(index, int) or not 0 <= index < len(self.face.data.vertices):
            raise ValueError("标点超出控制网")
        state = self.state()
        state["marks"][name] = index
        self.scene[TARGET] = stable(state)
        self.refresh()

    def edit(self, op):
        from . import deformation

        self.guard()
        tool = op["tool"]
        if tool.startswith("motion_"):
            from . import motion

            return motion.edit(self, op)
        if self.state().get("motion") and (
            tool in ("pose","joint") or
            (tool == "weight" and self.state()["layers"][int(op["index"])]["tool"] in ("pose","joint"))
        ):
            raise ValueError("请在动作层编辑姿态。改静止骨架须回到导入动作前的父版")
        if tool in ("detach", "restore_piece"):
            return self.mount(op["piece"], tool == "restore_piece")
        if tool in ("mhclo", "remove_proxy", "allowance") or (
            tool == "visible" and op.get("piece") in self.state().get("proxies", {})
        ):
            from . import makeclothes

            return makeclothes.edit(self, op)
        if tool == "weight":
            return self.weight(op["index"], op["weight"])
        if tool == "display":
            return self.set_view(op["level"])
        if tool == "parts":
            return self.parts(op)
        if tool == "centre":
            from . import views

            key = op["view"]
            if key not in views.BODY or key in ("pair", "detail"):
                raise ValueError("需要一个固定的整身机位")
            self.scene["os_centres"][key] = (triple(op["mm"]) / MM).tolist()
            if self.scene["os_view"] == key:
                views.view(self.scene, key)
            return
        if tool == "mask":
            return self.remember(op)
        if tool in ("lock", "unlock"):
            s = self.state()
            name = op["name"]
            if name not in s["masks"] and name not in s["groups"] and name != "all":
                raise ValueError("无此分区 · " + name)
            locked = set(s["locks"])
            (locked.add if tool == "lock" else locked.discard)(name)
            s["locks"] = sorted(locked)
            self.scene[TARGET] = stable(s)
            self.refresh()
            return
        if tool == "weights":
            return deformation.paint(self, op)
        if tool == "pose":
            return deformation.pose(self, op)
        if tool == "joint":
            return deformation.joints(self, op)
        if tool == "graft":
            from . import graft

            return graft.join(self, op)
        if tool in (
            "cut",
            "sew",
            "release",
            "fold",
            "refit",
            "unpin",
            "fit",
            "recut",
            "pin",
            "unpick",
            "adjust",
            "stitch",
            "visible",
            "cloth_weight",
            "tailor",
        ):
            from . import tailoring

            return tailoring.edit(self, op)
        return self.write_surface(op)

    def parts(self, op):
        """Name a real attachment group for inspection. Never join its geometry to the skin."""
        role = op["role"]
        if role not in ("hair", "eye", "attached", "rod", "guide", "port"):
            raise ValueError("附件用途应为 hair、eye、attached、rod、guide 或 port")
        if role in ("guide", "rod") and self.state()["pattern"]:
            raise ValueError("调整布面环境之前请先释放纸样")
        objects = (
            [self.scene.objects.get(name) for name in op["objects"]]
            if "objects" in op
            else [
                o
                for o in self.scene.objects
                if o.get("os_part") == role and not o.get("os_retired")
            ]
        )
        if not objects or any(
            not o
            or o == self.face
            or o.type != "MESH"
            or o.get("os_retired")
            or o.get("os_fabric")
            or o.get("os_part") in ("cape", "skirt", "sleeve")
            for o in objects
        ):
            raise ValueError("需要指定已有的独立附件网格")
        if role == "rod" and (
            len(objects) != 1
            or any(o.get("os_part") == "rod" and o not in objects for o in self.scene.objects)
        ):
            raise ValueError("试杆需要一个独立网格")
        for o in objects:
            body.part(o, role)
            if "visible" in op:
                o.hide_render = not bool(op["visible"])
                o.hide_set(o.hide_render)
        s = self.state()
        s["show"] = attachment_groups(self.scene)
        s["parts"] = {
            o.name: [o.get("os_part"), not o.hide_render]
            for o in self.scene.objects
            if o.type == "MESH"
            and o.get("os_part") in ("hair", "eye", "rod", "attached", "guide", "port")
        }
        self.scene[TARGET] = stable(s)
        self.refresh()

    def mount(self, key, link):
        """Remove an old probe piece from the actual assembly. Keep an ID pointer for restoration."""
        from .pattern import PIECES

        s = self.state()
        if key not in PIECES:
            raise ValueError("只对原来的演示衣片执行撤件")
        inventory = s.setdefault("unmounted", {})
        owner = "os_unmounted_" + key
        if link:
            if key not in inventory:
                raise ValueError("这件衣片未撤下")
            part = self.controller[owner]
            self.scene.collection.objects.link(part)
            part.hide_set(part.hide_render)
            del self.controller[owner]
            del inventory[key]
        else:
            live = [o for o in self.scene.objects if o.get("os_part") == key and o.type == "MESH"]
            if (
                len(live) != 1
                or len(live[0].users_collection) != 1
                or len(live[0].users_scene) != 1
            ):
                raise ValueError("原试片不存在或仍与其他集合共用")
            part = live[0]
            self.controller[owner] = part
            inventory[key] = part.name
            part.users_collection[0].objects.unlink(part)
        s["show"] = attachment_groups(self.scene)
        self.scene[TARGET] = stable(s)
        self.refresh()

    def sculpt(self, level=0):
        self.guard()
        state = self.state()
        if state["pattern"]:
            raise ValueError("请先释放纸样")
        depth = mr.resolution(self.face, level)
        if depth not in (0, state["grid"]):
            raise ValueError("请选择控制网或最高层手雕")
        with mr.rest_copy(self.face, copy=False) as tmp, mr.evaluated(tmp, depth):
            mesh = mr.exact_mesh(tmp)
        scratch = bpy.data.objects.new(TEMP, mesh)
        self.scene.collection.objects.link(scratch)
        scratch["os_base_key"] = digest(state)
        scratch["os_level"] = depth
        scratch["os_order"] = mr.topology(mesh)
        ids = mesh.attributes.new("os_edit_index", "INT", "POINT")
        ids.data.foreach_set("value", np.arange(len(mesh.vertices), dtype=np.int32))
        lock = mesh.attributes.get(".sculpt_mask") or mesh.attributes.new(
            ".sculpt_mask", "FLOAT", "POINT"
        )
        s = mr.WorkingSurface(mesh, state["groups"], state["masks"])
        lock.data.foreach_set("value", (1.0 - self.selection(s, state)).astype("<f4"))
        hidden = [
            o.name
            for o in self.scene.objects
            if o != scratch and o.type in ("ARMATURE", "MESH") and not o.hide_get()
        ]
        scratch["os_hid"] = hidden
        for name in hidden:
            self.scene.objects[name].hide_set(True)
        bpy.context.view_layer.objects.active = scratch
        scratch.select_set(True)
        return scratch

    def finish(self, cancel=False, name="局部手雕"):
        scratch = self.scene.objects.get(TEMP)
        if not scratch:
            raise ValueError("未打开手雕副本")
        if bpy.context.mode != "OBJECT":
            bpy.ops.object.mode_set(mode="OBJECT")
        if scratch.get("os_fabric_edit"):
            from . import tailoring

            return tailoring.finish(self, scratch, cancel, name)
        if not cancel:
            if scratch["os_base_key"] != digest(self.state()):
                raise ValueError("手雕后改过输入，请恢复原帧与设置")
            if scratch.modifiers or not np.allclose(
                np.array(scratch.matrix_world), np.eye(4), atol=1e-6, rtol=0
            ):
                raise ValueError("只收顶点修改，不能改对象变换或添加修改器")
            ids = scratch.data.attributes.get("os_edit_index")
            if (
                not ids
                or not np.array_equal(
                    mr.get(ids.data, "value", np.int32), np.arange(len(scratch.data.vertices))
                )
                or mr.topology(scratch.data) != scratch["os_order"]
            ):
                raise ValueError("点序或面已变，保留副本，不回写")
            n = scratch["os_level"]
            with mr.rest_copy(self.face, copy=False) as tmp:
                delta = mr.points(scratch.data) * MM - mr.real(tmp, n)
            self.write_surface(
                {"tool": "sculpt", "level": n, "name": name, "topology": scratch["os_order"]}, delta
            )
        for key in scratch["os_hid"]:
            if self.scene.objects.get(key):
                self.scene.objects[key].hide_set(False)
        mr.discard(scratch)
        bpy.context.view_layer.objects.active = self.face
        self.face.select_set(True)
        self.refresh()
