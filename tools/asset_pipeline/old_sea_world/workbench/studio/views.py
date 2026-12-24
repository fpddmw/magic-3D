"""Art direction tools shared by the Blender panel and offline variants."""

from contextlib import contextmanager
from math import cos, radians, sin
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

VIEWS = {
    "front": ("正面", 0, 0, -0.016, 0.308, 0),
    "three": ("斜侧", 37, -3, -0.016, 0.308, 0),
    "other": ("左斜", -37, -3, -0.016, 0.308, 0),
    "side": ("侧面", 90, 0, -0.016, 0.308, 0),
    "left": ("左侧", -90, 0, -0.016, 0.308, 0),
    "ear": ("耳廓", -72, 1, -0.016, 0.138, 0),
    "back": ("后脑", 180, 0, -0.038, 0.389, 0),
    "up": ("仰视", 7.63, -18.07, -0.021, 0.278, 5.54),
    "down": ("俯视", -27, 15, -0.02, 0.325, 0),
    "portrait": ("肖像", 21, -6.5, -0.03, 0.365, 0),
    "eyes": ("眼睑", 7, 0, 0.001, 0.136, 0),
    "lips": ("口鼻", 13, -5, -0.052, 0.128, 0),
}
LIGHTS = {"follow": "跟随", "reference": "固定参考", "rake": "侧掠", "top": "顶光"}

# Every origin fixes its own lens and detail centres. Children must not silently
# re-centre a changed wrist or foot. Right is always the subject's own right.
BODY = {
    "front": ("正面", 0, 0, 0.925, 2.12, 0),
    "three": ("右斜", 37, 1, 0.925, 2.12, 0),
    "other": ("左斜", -37, 1, 0.925, 2.12, 0),
    "side": ("右侧", 90, 0, 0.925, 2.12, 0),
    "left": ("左侧", -90, 0, 0.925, 2.12, 0),
    "back": ("背面", 180, 0, 0.925, 2.12, 0),
    "rear": ("右后", 136, 9, 0.925, 2.12, 0),
    "neck": ("颈肩", -52, 9, 1.415, 0.69, 0),
    "palm": ("右腕", 42, 17, 1.04, 0.47, 0),
    "inner": ("掌内", -29, -9, 1.04, 0.42, 0),
    "sole": ("落脚", 54, 10, 0.13, 0.88, 0),
    "plan": ("俯视足位", 0, 89.9, 0.05, 1.13, 0),
    "shoulder": ("肩腋", 28, 3, 1.328, 0.73, 0),
    "spine": ("肩背", 154, 2, 1.211, 0.84, 0),
    "pelvis": ("髋腰", 31, 3, 0.904, 0.82, 0),
    "knee": ("双膝", 32, 3, 0.476, 0.59, 0),
    "hollow": ("膝后", 156, -2, 0.469, 0.60, 0),
    "hem": ("下摆", -18, 4, 0.829, 0.82, 0),
    "pair": ("异网对照", 0, 0, 0.93, 2.34, 0),
    "detail": ("异网局部", 32, 18, 0.9, 0.48, 0),
}


def table(scene):
    return BODY if scene.get("os_base") == "body" else VIEWS


def centre(scene, name):
    if name in ("pair", "detail"):
        ref = next(
            (o for o in scene.objects if o.get("os_part") == "ref" and not o.hide_render), None
        )
        if name == "detail" and ref is not None:
            return sum(map(Vector, ref.bound_box), Vector()) / 8
        return Vector((0.52, 0, 0.93))
    offset = scene.get("os_centres", {}).get(name)
    return Vector(offset) if offset is not None else Vector((0, 0, table(scene)[name][3]))


def view(scene, name):
    bpy.context.view_layer.update()
    _, angle, pitch, _mid, span, roll = table(scene)[name]
    a, b = radians(-angle), radians(pitch)
    cam = scene.camera
    aim = centre(scene, name)
    cam.data.lens = 55 if table(scene) is BODY else 91.66
    cam.data.sensor_fit = "VERTICAL"
    if table(scene) is BODY:
        cam.data.clip_start = (
            max(0.005, span * cam.data.lens / cam.data.sensor_height - 0.22)
            if name == "plan"
            else 0.005
        )
    if cam.data.type == "ORTHO":
        cam.data.ortho_scale = span
    dist = span * cam.data.lens / cam.data.sensor_height
    cam.location = aim + Vector((sin(a) * cos(b), -cos(a) * cos(b), sin(b))) * dist
    cam.rotation_euler = (aim - cam.location).to_track_quat("-Z", "Y").to_euler()
    cam.rotation_euler.rotate_axis("Z", radians(roll))
    for ob in scene.objects:
        if ob.type == "LIGHT":
            if "os_matrix" not in ob:
                ob["os_matrix"] = list(sum((tuple(row) for row in ob.matrix_world), ()))
            rows = ob["os_matrix"]
            rest = Matrix([rows[i : i + 4] for i in range(0, 16, 4)])
            if scene.get("os_light", "follow") == "follow":
                ob.matrix_world = Matrix.Rotation(a, 4, "Z") @ rest
    scene["os_view"] = name
    bpy.context.view_layer.update()


def set_layers(scene, style):
    if "os_form" in scene:
        from .form import display

        return display(scene, style)
    if table(scene) is BODY:
        from .body import display

        return display(scene, style)
    if style not in ("clay", "eyes", "full"):
        raise ValueError("Expected clay, eyes or full")
    face = scene.objects[scene.get("os_face", "Face")]
    for ob in scene.objects:
        tag = ob.name.split(".")[0]
        if tag == "Hair" or tag in ("Lids", "Gaze", "Brows"):
            hide = style == "clay" or (tag == "Hair" and style == "eyes")
            ob.hide_render = hide
            ob.hide_set(hide)
        if tag == "Eye":
            if scene.get("os_base") == "gnm":
                ob.hide_render = style != "clay"
                ob.hide_set(ob.hide_render)
                continue
            if scene.get("os_base") == "mpfb":
                for i, slot in enumerate(ob.material_slots):
                    slot.material = (
                        face.data.materials[0] if style == "clay" else ob["os_mat_" + str(i)]
                    )
                continue
            ob.material_slots[0].material = (
                face.data.materials[0] if style == "clay" else ob["os_eye_material"]
            )
    scene["os_style"] = style


def light(scene, soft):
    if scene.get("os_light", "follow") != "follow":
        illumination(scene, "follow")
    for ob in scene.objects:
        if ob.type == "LIGHT" and ob.data.type == "AREA":
            lamp = ob.data
            if "os_energy" not in lamp:
                lamp["os_energy"], lamp["os_size"] = lamp.energy, lamp.size
            factor = 1.0
            if soft:
                factor = {"North": 0.88, "Sky": 1.82, "Window": 2.2}.get(ob.name, 0.28)
            lamp.energy = lamp["os_energy"] * factor
            lamp.size = lamp["os_size"] * (1.36 if soft else 1.0)
    scene["os_soft"] = bool(soft)


def projection(scene, kind):
    if kind not in ("ORTHO", "PERSP"):
        raise ValueError("只支持正交或透视")
    scene.camera.data.type = kind
    scene.camera.data.ortho_scale = table(scene)[scene["os_view"]][4]
    bpy.context.view_layer.update()


def illumination(scene, mode):
    """A fixed camera can now change lights without re-framing. No object-local corrections."""
    if mode not in LIGHTS:
        raise ValueError("未知光位")
    scene["os_light"] = mode
    follow = mode == "follow"
    a = radians(-table(scene)[scene["os_view"]][1]) if follow else 0.0
    scene["os_soft"] = False
    for obj in scene.objects:
        if obj.type != "LIGHT":
            continue
        rows = obj["os_matrix"]
        rest = Matrix([rows[i : i + 4] for i in range(0, 16, 4)])
        obj.matrix_world = Matrix.Rotation(a, 4, "Z") @ rest
        obj.data.energy = obj.data["os_energy"]
        obj.data.size = obj.data["os_size"]
        if mode in ("rake", "top"):
            if obj.name == "North":
                full = table(scene) is BODY
                target = Vector((0, 0, 0.94 if full else -0.02))
                scale = 4.2 if full else 1.0
                obj.location = target + scale * Vector(
                    (-0.62, -0.12, 0.11) if mode == "rake" else (0.015, -0.098, 0.65)
                )
                obj.rotation_euler = (target - obj.location).to_track_quat("-Z", "Y").to_euler()
                obj.data.size = scale * (0.205 if mode == "rake" else 0.32)
                obj.data.energy = 12.0 * scale * scale
            else:
                obj.data.energy *= 0.16
    bpy.context.view_layer.update()


@contextmanager
def turn(scene, degrees):
    """Turn the entire subject about the head's Z axis while camera and lights stay fixed."""
    if "os_form" in scene:
        objects = [
            o
            for o in scene.objects
            if o.type in ("MESH", "ARMATURE", "EMPTY")
            and not o.parent
            and o.get("os_part") != "guide"
        ]
    elif table(scene) is BODY:
        objects = [o for o in scene.objects if o.get("os_part") in ("rig", "ref")]
    else:
        objects = [o for o in scene.objects if o.type == "MESH" and not o.parent]
    before = [o.matrix_world.copy() for o in objects]
    try:
        rot = Matrix.Rotation(radians(degrees), 4, "Z")
        for obj, old in zip(objects, before):
            obj.matrix_world = rot @ old
        bpy.context.view_layer.update()
        yield
    finally:
        for obj, old in zip(objects, before):
            obj.matrix_world = old
        bpy.context.view_layer.update()


def initialize(scene):
    for ob in scene.objects:
        if ob.name.startswith("Eye.") and "os_eye_material" not in ob:
            original = ob.data.materials[0]
            ob["os_eye_material"] = original
    view(scene, "portrait")
    set_layers(scene, "full")
    light(scene, False)


def check_render(size, samples):
    if not 160 <= size <= 4096 or not 1 <= samples <= 512:
        raise ValueError("Size 160–4096, samples 1–512")


def render(scene, path, size=768, samples=16):
    check_render(size, samples)
    if Path(path).exists():
        raise FileExistsError(path)
    devices = bpy.context.preferences.addons["cycles"].preferences
    if "METAL" in {v[0] for v in devices.get_device_types(bpy.context)}:
        devices.compute_device_type = "METAL"
        devices.refresh_devices()
        for item in devices.devices:
            item.use = item.type == "METAL"
        if any(item.use for item in devices.devices):
            scene.cycles.device = "GPU"
    scene.render.engine = "CYCLES"
    scene.cycles.samples = samples
    scene.cycles.max_bounces = 3
    scene.cycles.use_denoising = True
    scene.render.use_persistent_data = True
    scene.render.resolution_x = scene.render.resolution_y = size
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGB"
    scene.render.filepath = str(path)
    if "FINISHED" not in bpy.ops.render.render(write_still=True):
        raise RuntimeError("出图中断，请重试")
