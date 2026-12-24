"""Create the editable scene from pinned data in a fresh process. No character or game imports."""

import math

import bpy
from mathutils import Vector
import numpy as np

from . import bases
from .surface import MM, unit
from .transfer import Library


def material(name, rgb, rough=0.74):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*rgb, 1.0)
    mat.use_nodes = True
    node = mat.node_tree.nodes.get("Principled BSDF")
    node.inputs["Base Color"].default_value = mat.diffuse_color
    node.inputs["Roughness"].default_value = rough
    return mat


def mesh(scene, name, xyz, faces, mats, smooth=0, tags=None):
    data = bpy.data.meshes.new(name)
    data.from_pydata(
        (xyz / MM).tolist(), [], faces.tolist() if isinstance(faces, np.ndarray) else faces
    )
    if data.validate():
        raise ValueError("Invalid faces in " + name)
    for mat in mats:
        data.materials.append(mat)
    data.polygons.foreach_set("use_smooth", np.ones(len(data.polygons), dtype=bool))
    if tags is not None:
        data.polygons.foreach_set("material_index", np.asarray(tags, dtype=np.int32))
    data.update()
    obj = bpy.data.objects.new(name, data)
    scene.collection.objects.link(obj)
    if smooth:
        sub = obj.modifiers.new("检视细分", "SUBSURF")
        sub.levels = 1
        sub.render_levels = smooth
        sub.show_only_control_edges = True
    return obj


def trace(scene, name, p, row, width, mat):
    """Thin tapered contact strips. All rings are indexed to two known vertices on ONE row."""
    steps = 5
    tube = 8
    line = p[row]
    pts, faces = [], []
    brow = name.startswith("Brows")
    for i in range((len(row) - 1) * steps + 1):
        k = min(i // steps, len(row) - 2)
        u = i / steps - k
        root = line[k] * (1 - u) + line[k + 1] * u
        t = i / ((len(row) - 1) * steps)
        tangent = unit(line[k + 1] - line[k])
        front = np.array([0, 1.0, 0])
        high = unit(np.cross(tangent, front))
        radius = width * (0.14 + math.sin(t * math.pi) ** 0.72)
        for j in range(tube):
            angle = math.tau * j / tube
            d = math.sin(angle) * high + math.cos(angle) * front * (0.34 if brow else 0.85)
            pts.append(root + front * (0.43 if brow else 0.19) + radius * d)
            if i:
                a = (i - 1) * tube + j
                b = (i - 1) * tube + (j + 1) % tube
                faces.append((a, b, b + tube, a + tube))
    ob = mesh(scene, name, np.array(pts), faces, [mat], 1)
    ob["os_row"] = row
    ob["os_steps"], ob["os_ring"] = steps, tube
    return ob


def fitted_eye(scene, side, helper, mats):
    """Straight reference gaze. Sphere fitted to MPFB's own helper, diagnostic iris rings."""
    radius = helper["radius"] * 0.96
    center = np.array(helper["center"])
    count = 64
    pts = [center + [0, radius, 0]]
    faces, tags = [], []
    for i, angle in enumerate(np.radians([4, 8, 10, 15, 19, 22, 24, *range(28, 178, 6)])):
        for j in range(count):
            a = math.tau * j / count
            d = [math.cos(a) * math.sin(angle), math.cos(angle), math.sin(a) * math.sin(angle)]
            pts.append(center + radius * np.asarray(d))
            v, w = 1 + i * count + j, 1 + i * count + (j + 1) % count
            faces.append((0, v, w) if not i else (v - count, v, w, w - count))
            tags.append(2 if i < 3 else 1 if i < 6 else 0)
    end = len(pts)
    pts.append(center - [0, radius, 0])
    for j in range(count):
        faces.append((end - count + j, end, end - count + (j + 1) % count))
        tags.append(0)
    ob = mesh(scene, "Eye." + side, np.array(pts), faces, mats, tags=tags)
    ob["os_center"] = center.tolist()
    for idx, mat in enumerate(mats):
        ob["os_mat_" + str(idx)] = mat


def assemble(scene, profile):
    clay = material("Porcelain · matte", (0.52, 0.47, 0.41))
    sclera = material("Eye · sphere", (0.56, 0.54, 0.5), 0.39)
    iris = material("Eye · iris", (0.086, 0.125, 0.135), 0.34)
    pupil = material("Eye · pupil", (0.014, 0.014, 0.015), 0.31)
    lash = material("Probe · lid attachment", (0.092, 0.075, 0.061))
    brow = material("Probe · brow attachment", (0.16, 0.132, 0.11))
    code = profile["native"]
    scene["os_base"] = code
    source = profile["source_info"]
    if code == "mpfb":
        pack = Library().data
        p = pack["rest"].astype(float)
        mesh(scene, "Face", p, pack["quads"], [clay], 2)
        for side, helper in zip(("L", "R"), source["eye_helpers_mm"]):
            fitted_eye(scene, side, helper, [sclera, iris, pupil])
    elif code == "gnm":
        pack = bases.gnm()
        p = pack["positions"].astype(float)
        names = [
            "Face",
            "Eye.L",
            "Eye.R",
            "Gaze.L",
            "Gaze.R",
            "Oral.upper_teeth_and_gums",
            "Oral.lower_teeth_and_gums",
            "Oral.tongue",
        ]
        total = 0
        for name in names:
            ids = bases.component(pack, name)
            faces = bases.subset(pack["quads"], ids)
            total += len(faces)
            tags = None
            mats = [clay]
            if name.startswith("Gaze."):
                mats = [sclera, iris, pupil]
                tags = np.zeros(len(faces), dtype=np.int32)
                for tag, group in [(1, "irises"), (2, "pupils")]:
                    tags[np.isin(ids[faces], pack[group]).sum(axis=1) >= 3] = tag
            ob = mesh(scene, name, p[ids], faces, mats, 2 if name == "Face" else 1, tags)
            if name.startswith(("Eye.", "Gaze.")):
                ob["os_center"] = source["joint_centers_mm"][int(name.endswith(".R"))]
        if total != len(pack["quads"]):
            raise ValueError("Incomplete GNM component set")
    else:
        raise ValueError("Unknown template")
    for i, side in enumerate(("L", "R")):
        trace(scene, "Brows." + side, p, profile["brow_edges"][i], 1.22, brow)
        for row, width in (("upper", 0.39), ("lower", 0.16)):
            trace(scene, "Lids." + side + "." + row, p, profile["lid_edges"][row][i], width, lash)


def stage(scene):
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.length_unit = "MILLIMETERS"
    scene.world = bpy.data.worlds.new("Studio")
    scene.world.use_nodes = True
    bg = scene.world.node_tree.nodes.get("Background")
    bg.inputs[0].default_value = (0.151, 0.187, 0.217, 1.0)
    bg.inputs[1].default_value = 0.32
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.render.resolution_x = scene.render.resolution_y = 900
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = False
    cam = bpy.data.cameras.new("Portrait")
    cam.clip_start = 0.001
    obj = bpy.data.objects.new("Portrait", cam)
    scene.collection.objects.link(obj)
    scene.camera = obj
    for name, position, size, energy, tint in (
        ("North", (-0.43, -0.55, 0.47), 0.47, 12.5, (1.0, 0.94, 0.87)),
        ("Sky", (0.48, -0.43, 0.13), 0.61, 4.1, (0.82, 0.91, 1.0)),
        ("Window", (0.26, 0.38, 0.42), 0.35, 11.3, (0.87, 0.93, 1.0)),
    ):
        lamp = bpy.data.lights.new(name, "AREA")
        lamp.shape = "DISK"
        lamp.size, lamp.energy, lamp.color = size, energy, tint
        obj = bpy.data.objects.new(name, lamp)
        scene.collection.objects.link(obj)
        obj.location = position
        obj.rotation_euler = (Vector((0, 0, -0.02)) - obj.location).to_track_quat("-Z", "Y").to_euler()


def new(path):
    if bpy.data.filepath or len(bpy.data.scenes) != 1 or bpy.data.objects.get("Face"):
        raise ValueError("请从工作台首页在新进程创建底网")
    source = bpy.context.scene
    scene = bpy.data.scenes.new("旧海 · 造型")
    try:
        assemble(scene, bases.profile(path))
        stage(scene)
    except Exception:
        bpy.data.scenes.remove(scene)
        raise
    bpy.context.window.scene = scene
    bpy.data.scenes.remove(source)
    bpy.context.view_layer.update()
    return scene
