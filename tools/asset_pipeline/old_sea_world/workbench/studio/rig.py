"""Native Blender shape keys and simple drivers. A saved working copy also works without the panel."""

import json
from pathlib import Path

import bpy
import numpy as np

from . import bases
from .bind import attach
from .model import Model, apply_keys, offset_layer, stable
from .surface import MM, Surface
from .transfer import ROOT

TARGET = "旧海 · 造型控制"
WORK = ROOT.parents[3] / ".local/old_sea_workbench"
CHARACTERS = WORK.parent / "old_sea_characters"
TOKEN = "old_sea_session"
PREFIX = "OS."
TEMP = "旧海 · 手雕副本"


def dump(path, data):
    with Path(path).open("x", encoding="utf8") as f:
        json.dump(data, f, ensure_ascii=False, indent=2, allow_nan=False)
        f.write("\n")


def coords(vertices):
    a = np.empty(len(vertices) * 3, dtype=np.float32)
    vertices.foreach_get("co", a)
    return a.reshape(-1, 3) * MM


def basis(o):
    keys = o.data.shape_keys
    return coords(keys.key_blocks[0].data if keys else o.data.vertices)


def write(vertices, mm):
    vertices.foreach_set("co", np.ascontiguousarray(mm / MM, dtype=np.float32).ravel())


def open_source(path, *, preserve=False):
    """For a fresh Blender process only. Append the scene. Never make the input the save target."""
    path = Path(path).resolve()
    if not path.is_file() or path.suffix.lower() != ".blend":
        raise ValueError(f"Expected a Blender source: {path}")
    if bpy.data.filepath or len(bpy.data.scenes) != 1:
        raise ValueError("Launch from studio.command in a fresh Blender process")
    old = bpy.context.scene
    with bpy.data.libraries.load(str(path), link=False) as (src, dest):
        if len(src.scenes) != 1:
            raise ValueError("Use a single-scene source for the portrait studio")
        dest.scenes = list(src.scenes)
    scene = dest.scenes[0]
    bpy.context.window.scene = scene
    bpy.data.scenes.remove(old)
    bpy.context.view_layer.update()
    # Only on the appended copy. Keep the old comparisons in the original document.
    for obj in list(scene.objects):
        if (
            not preserve
            and "os_form" not in scene
            and obj.name.startswith("Study.")
            and obj.hide_render
        ):
            bpy.data.objects.remove(obj, do_unlink=True)
    return scene


def cage(obj, profile):
    me = obj.data
    if len(me.loops) != 4 * len(me.polygons) or any(len(f.vertices) != 4 for f in me.polygons):
        raise ValueError("Use the quadrilateral control cage, before subdivision")
    f = np.empty(len(me.loops), np.int32)
    me.loops.foreach_get("vertex_index", f)
    groups = {g.name: np.zeros(len(me.vertices)) for g in obj.vertex_groups}
    names = [g.name for g in obj.vertex_groups]
    for v in me.vertices:
        for e in v.groups:
            groups[names[e.group]][v.index] = e.weight
    return Surface(basis(obj), f.reshape(-1, 4), groups, profile["regions"])


def driver(key, controller, factors):
    curve = key.driver_add("value")
    drv = curve.driver
    terms = []
    for j, (name, sign) in enumerate(factors):
        var = drv.variables.new()
        var.name = f"w{j}"
        var.type = "SINGLE_PROP"
        var.targets[0].id = controller
        var.targets[0].data_path = '["' + PREFIX + name + '"]'
        terms.append(f"max(0,{sign}*w{j})" if sign else var.name)
    drv.expression = "*".join(terms)


def set_keys(obj, controller, rest, entries):
    if obj.data.shape_keys:
        old = obj.data.shape_keys
        if TOKEN not in old:
            raise ValueError("Refusing to replace unowned shape keys on " + obj.name)
        # Key blocks with drivers must be removed together, including old F-curves.
        old.animation_data_clear()
        obj.shape_key_clear()
    if not entries:
        return
    obj.shape_key_add(name="Basis", from_mix=False)
    obj.data.shape_keys[TOKEN] = True
    for k, d in entries:
        kb = obj.shape_key_add(name=k.name, from_mix=False)
        write(kb.data, rest + d)
        if k.name.startswith("edit_"):
            kb.slider_min, kb.slider_max = -2, 2
        driver(kb, controller, k.factors)
    obj.active_shape_key_index = 0
    obj.data.update()


class Rig:
    def __init__(self, scene, profile):
        self.scene = scene
        self.profile_path = Path(profile)
        cfg = bases.profile(self.profile_path)
        self.face = scene.objects[cfg["mesh"]]
        if scene.get("os_face") != self.face.name:
            scene["os_face"] = self.face.name
        self.model = Model(cage(self.face, cfg), cfg, self.profile_path.parent)
        self.controller = scene.objects.get(TARGET)
        self.follow = []
        for o in scene.objects:
            if o.type != "MESH" or o == self.face:
                continue
            mode = cfg.get("attachments", {}).get(o.name.split(".")[0])
            if mode:
                if not np.allclose(o.matrix_world, self.face.matrix_world, atol=1.0e-6):
                    raise ValueError("Apply transforms on " + o.name + " before attaching")
                points = basis(o)
                self.follow.append((o, points, attach(o, points, mode, self.model)))
        for obj in [self.face] + [item[0] for item in self.follow]:
            if obj.data.shape_keys and TOKEN not in obj.data.shape_keys:
                raise ValueError("Use an untouched baseline, found other keys on " + obj.name)
        if self.controller is None:
            self.controller = bpy.data.objects.new(TARGET, None)
            scene.collection.objects.link(self.controller)
            self.controller.empty_display_size = 0.004
            self.controller.hide_render = True
            self.controller[TOKEN] = True
        elif not self.controller.get(TOKEN):
            raise ValueError("Name collision: " + TARGET)
        self.last_signature = None
        self.current_keys = []

    def state(self):
        ctrl = self.controller
        current = json.loads(ctrl.get("recipe", "{}"))
        if current:
            current["controls"] = {key: float(ctrl[PREFIX + key]) for key in self.model.spec}
            for i, layer in enumerate(current["layers"]):
                layer["weight"] = float(ctrl[PREFIX + f"edit_{i:03d}"])
        return self.model.recipe(current)

    def bind(self, keys):
        set_keys(self.face, self.controller, self.model.surface.rest, [(k, k.delta) for k in keys])
        for obj, points, binding in self.follow:
            items = []
            for k in keys:
                # No dense, empty keys for remote details such as the ends of curls.
                d = binding.for_key(k) if hasattr(binding, "for_key") else binding.project(k.delta)
                if np.max(abs(d)) > 0.0001:
                    items.append((k, d))
            set_keys(obj, self.controller, points, items)

    @staticmethod
    def signature(state):
        return stable(
            [
                state["locks"],
                [{k: v for k, v in layer.items() if k != "weight"} for layer in state["layers"]],
            ]
        )

    def reconnect(self):
        """Undo already restored the drivers. Rebuild only the Python lookup tables."""
        state = self.state()
        self.current_keys, _ = self.model.compile(state)
        self.last_signature = self.signature(state)

    def update(self, study):
        state = self.model.recipe(study)
        spec = self.model.spec
        signature = self.signature(state)
        rebuild = signature != self.last_signature
        if rebuild:
            keys, values = self.model.compile(state)
        else:
            keys = self.current_keys
            values = {label: state["controls"].get(label, 0.0) for label in spec}
            values.update(
                {f"edit_{i:03d}": float(op.get("weight", 1.0)) for i, op in enumerate(state["layers"])}
            )
            if not all(-2 <= v <= 2 for v in values.values()):
                raise ValueError("Invalid layer weight")
        ctrl = self.controller
        for k, v in values.items():
            prop = PREFIX + k
            ctrl[prop] = float(v)
            limit = 1.0 if k in spec else 2.0
            desc = spec[k]["label"] if k in spec else state["layers"][int(k[5:])]["name"]
            ctrl.id_properties_ui(prop).update(
                min=-limit,
                max=limit,
                soft_min=-limit,
                soft_max=limit,
                default=0.0,
                precision=3,
                description=desc,
            )
        if rebuild:
            self.bind(keys)
            for prop in list(ctrl.keys()):
                if prop.startswith(PREFIX) and prop[len(PREFIX) :] not in values:
                    del ctrl[prop]
            self.last_signature = signature
            self.current_keys = keys
        ctrl["recipe"] = stable(state)
        ctrl["summary"] = stable(
            {
                "name": state["name"],
                "locks": [k for k in state["locks"] if isinstance(k, str)],
                "layers": [x["name"] for x in state["layers"]],
            }
        )
        ctrl.update_tag()
        bpy.context.view_layer.update()

    def evaluate(self):
        return apply_keys(self.current_keys, self.values(), self.model.surface.rest)

    def values(self):
        return {
            prop[len(PREFIX) :]: float(value)
            for prop, value in self.controller.items()
            if prop.startswith(PREFIX)
        }

    def new_sculpt(self):
        if self.scene.objects.get(TEMP):
            raise ValueError("Finish the current sculpt first")
        if bpy.context.mode != "OBJECT":
            raise ValueError("Return to Object mode")
        obj = self.face.copy()
        # A mesh.copy() would also duplicate driven keys. Clearing those keys can
        # leave stale Key.from references after the temporary mesh is removed.
        mesh = bpy.data.meshes.new_from_object(self.face)
        write(mesh.vertices, self.evaluate())
        obj.data = mesh
        obj.name = TEMP
        obj.hide_render = True
        self.scene.collection.objects.link(obj)
        obj[TOKEN] = stable(self.state())
        obj.data.update()
        self.face.hide_set(True)
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        return obj

    def finish_sculpt(self, name=None, mask="all", when=None):
        scratch = self.scene.objects.get(TEMP)
        if not scratch or TOKEN not in scratch:
            raise ValueError("No working sculpt")
        if bpy.context.mode != "OBJECT":
            bpy.ops.object.mode_set(mode="OBJECT")
        state = self.state()
        if name:
            if not np.allclose(scratch.matrix_world, self.face.matrix_world, atol=1.0e-7):
                raise ValueError("Sculpt the vertices, without moving the object transform.")
            if stable(state) != scratch[TOKEN]:
                raise ValueError(
                    "Baseline changed during sculpt. Restore the original control values."
                )
            edited = cage(scratch, self.model.profile)
            if edited.topology != self.model.surface.topology:
                raise ValueError("Retopology is not supported as a layer. Preserve the working copy.")
            # Compare against the exact float32 coordinates written to the scratch
            # mesh. A storage round-trip alone is never a sculpt stroke.
            delta = edited.rest - (self.evaluate() / MM).astype(np.float32) * MM
            if when:
                factor = np.prod(
                    [max(0.0, sign * state["controls"][key]) for key, sign in when.items()]
                )
                if factor < 0.08:
                    raise ValueError(
                        "This combination is too weak. Save a free layer or sculpt near the endpoints."
                    )
                delta /= factor
            s = self.model.surface
            allowed = (1.0 - s.mask(state["locks"])) * s.mask(mask)
            if np.max(np.abs(delta) * allowed[:, None]) < 1.0e-5:
                raise ValueError("No edited vertices in the open region. Adjust the mask or cancel.")
            layer = offset_layer(edited, delta, name)
            layer["mask"] = mask
            if when:
                layer["when"] = when
            state["layers"].append(layer)
            self.update(state)
        mesh = scratch.data
        bpy.data.objects.remove(scratch, do_unlink=True)
        if not mesh.users:
            bpy.data.meshes.remove(mesh)
        self.face.hide_set(False)
        bpy.context.view_layer.objects.active = self.face
        self.face.select_set(True)
