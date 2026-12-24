"""Original receiving surfaces for offline light studies. Blender, Z up, metres.
The inflows and reconstruction do not import this module or know about this set.
"""

import argparse
import sys
from math import cos, pi, sin, tau
from pathlib import Path
from random import Random

import bpy
from mathutils import Vector

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from layout import anchors, floor_z, frame_camera

ROOT = HERE.parents[2]
OUT = ROOT / ".local/pyro_studies"
rng = Random(10556)


def shader(name, base, top, metal, rough, grain, relief, emission=None):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    wire = mat.node_tree.links.new
    surface = nodes.get("Principled BSDF")
    surface.inputs["Metallic"].default_value = metal
    surface.inputs["Roughness"].default_value = rough
    if emission:
        surface.inputs["Emission Color"].default_value = (*emission, 1)
        surface.inputs["Emission Strength"].default_value = 1.0
    geo = nodes.new("ShaderNodeNewGeometry")
    geo.location = (-990, 160)

    def texture(octave, h, pos):
        tex = nodes.new("ShaderNodeTexNoise")
        tex.location = (-755, pos)
        tex.inputs["Scale"].default_value = octave
        tex.inputs["Detail"].default_value = h
        tex.inputs["Roughness"].default_value = 0.67
        wire(geo.outputs["Position"], tex.inputs["Vector"])
        return tex.outputs["Fac"]

    fine = texture(grain * 6.0, 3.0, -175)
    veins = texture(grain * 0.48, 5.0, 330)
    tint = nodes.new("ShaderNodeValToRGB")
    tint.location = (-420, 345)
    a, b = tint.color_ramp.elements
    a.position = 0.32
    a.color = (*base, 1)
    b.position = 0.63
    b.color = (*top, 1)
    wire(veins, tint.inputs["Fac"])
    wire(tint.outputs[0], surface.inputs["Base Color"])
    m = nodes.new("ShaderNodeMapRange")
    m.location = (-455, 40)
    m.inputs["From Min"].default_value = 0.34
    m.inputs["From Max"].default_value = 0.69
    m.inputs["To Min"].default_value = rough - 0.086
    m.inputs["To Max"].default_value = rough + 0.13
    wire(veins, m.inputs[0])
    wire(m.outputs[0], surface.inputs["Roughness"])
    bump = nodes.new("ShaderNodeBump")
    bump.location = (-345, -280)
    bump.inputs["Strength"].default_value = 0.54
    bump.inputs["Distance"].default_value = relief
    wire(fine, bump.inputs["Height"])
    wire(bump.outputs[0], surface.inputs["Normal"])
    if emission:
        heat = nodes.new("ShaderNodeMapRange")
        heat.location = (-280, -580)
        heat.inputs["From Min"].default_value = 0.413
        heat.inputs["From Max"].default_value = 0.656
        heat.inputs["To Min"].default_value = 0.018
        heat.inputs["To Max"].default_value = 1.46
        wire(fine, heat.inputs[0])
        wire(heat.outputs[0], surface.inputs["Emission Strength"])
    return mat


def palette():
    return {
        "slate": shader(
            "Whetstone", (0.017, 0.022, 0.028), (0.092, 0.101, 0.11), 0.11, 0.375, 3.0, 0.011
        ),
        "pillar": shader("Ash", (0.058, 0.069, 0.084), (0.176, 0.177, 0.16), 0.02, 0.68, 2.4, 0.017),
        "bronze": shader(
            "Verdigris", (0.036, 0.069, 0.049), (0.31, 0.128, 0.052), 0.78, 0.36, 11.0, 0.0025
        ),
        "gilt": shader(
            "Burnished lip", (0.149, 0.076, 0.035), (0.65, 0.376, 0.154), 0.88, 0.278, 18.0, 0.0016
        ),
        "iron": shader(
            "Hammered iron", (0.015, 0.019, 0.027), (0.091, 0.069, 0.043), 0.69, 0.425, 7.0, 0.0026
        ),
        "coal": shader(
            "Charcoal", (0.005, 0.003, 0.004), (0.059, 0.043, 0.04), 0.04, 0.76, 41.0, 0.008
        ),
        "ash": shader(
            "Ash bark", (0.019, 0.018, 0.015), (0.166, 0.129, 0.102), 0.04, 0.83, 48.0, 0.006
        ),
        "cinder": shader(
            "Coal heart",
            (0.21, 0.079, 0.031),
            (0.32, 0.156, 0.061),
            0.31,
            0.73,
            41.0,
            0.0012,
            (2.25, 0.21, 0.013),
        ),
    }


def mesh(name, verts, faces, mat, patina=0.0, smooth=False):
    data = bpy.data.meshes.new(name)
    data.from_pydata(verts, [], faces)
    data.materials.append(mat)
    if smooth:
        for p in data.polygons:
            p.use_smooth = True
    obj = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(obj)
    if patina:
        b = obj.modifiers.new("Worn edges", "BEVEL")
        b.width = patina
        b.segments = 3
        b.use_clamp_overlap = True
        b.harden_normals = True
        obj.modifiers.new("Cut planes", "WEIGHTED_NORMAL")
    return obj


def turned(
    name,
    profile,
    mat,
    pos=(0, 0, 0),
    segments=72,
    a=0,
    b=tau,
    axis="Z",
    grooves=0,
    rib=0.0,
    worn=0.0,
    smooth=False,
):
    """Closed lathe cross section. Profiles run upwards on the outer face."""

    def place(r, h, v):
        r += rib * cos(grooves * v) if grooves else 0
        x, y = r * cos(v), r * sin(v)
        if axis == "Y":
            y, h = -h, y
        elif axis == "X":
            x, y, h = h, x, y
        return (x + pos[0], y + pos[1], h + pos[2])

    n = len(profile)
    whole = abs(b - a - tau) < 0.00001
    rings = segments if whole else segments + 1
    verts = [place(r, h, (b - a) * j / segments + a) for j in range(rings) for r, h in profile]
    faces = []
    for j in range(segments):
        left = j * n
        right = ((j + 1) % rings) * n
        for k in range(n):
            h = (k + 1) % n
            faces.append((left + k, right + k, right + h, left + h))
    if not whole:
        faces.extend([tuple(range(n)), tuple(reversed(range(n * segments, n * rings)))])
    return mesh(name, verts, faces, mat, worn, smooth)


def band(name, mat, h, r, d, w, **opts):
    return turned(name, [(r, h), (r, h + d), (r - w, h + d), (r - w, h)], mat, **opts)


def floor(p, z):
    # Worn, separated slabs and narrow brass inset. Reflectance comes from actual light.
    for i, (r1, r2, n) in enumerate(
        zip(
            [0.001, 0.74, 1.6, 2.7, 3.58, 4.76, 6.32, 8.65, 12.04, 16.3],
            [0.74, 1.6, 2.7, 3.58, 4.76, 6.32, 8.65, 12.04, 16.3, 26.45],
            [4, 8, 12, 16, 20, 24, 28, 32, 36, 36],
        )
    ):
        for j in range(n):
            a = tau * (j + 0.37 * (i % 2)) / n
            tol = 0.0033 / r2
            band(
                "Radial voussoir",
                p["slate"],
                z - 0.13,
                r2 - 0.003,
                0.129 + rng.uniform(-0.001, 0.001),
                r2 - r1 - 0.006,
                segments=max(5, 132 // n),
                a=a + tol,
                b=a + tau / n - tol,
                worn=0.008,
            )
    for r in [0.713, 1.56, 3.51, 3.542, 4.655, 4.709, 6.251]:
        band(
            "Brass string",
            p["bronze"] if r < 2.0 else p["gilt"],
            z - 0.004,
            r,
            0.006,
            0.016,
            segments=192,
            worn=0.0016,
        )
    for j in range(96):
        a = tau * j / 96
        length = 0.18 if j % 8 == 0 else 0.088 if j % 2 == 0 else 0.035
        band(
            "Incision",
            p["bronze"],
            z - 0.003,
            4.62,
            0.005,
            length,
            segments=1,
            a=a - 0.0021,
            b=a + 0.0021,
        )
    band("Sub-floor", p["iron"], z - 0.3, 28, 0.145, 27.999)


def gallery(p):
    # Open loggia. Separate arrises, collars and engaged shafts catch the moving light.
    for x in [-15, -10, -5, 0, 5, 10, 15]:
        for y in (9.8, 16.1):
            pos = (x + 0.8, y, 0)
            prof = [
                (0.89, -0.35),
                (0.89, 0.22),
                (0.821, 0.26),
                (0.798, 0.338),
                (0.71, 0.419),
                (0.697, 0.51),
                (0.633, 0.54),
                (0.61, 0.64),
                (0.52, 0.77),
                (0.5, 0.94),
                (0.46, 5.18),
                (0.54, 5.42),
                (0.587, 5.46),
                (0.623, 5.55),
                (0.68, 5.57),
                (0.743, 5.82),
                (0.85, 5.96),
                (0.85, 6.17),
                (0.002, 6.17),
                (0.002, -0.35),
            ]
            turned("Piers", prof, p["pillar"], pos, 72, grooves=12, rib=0.023, worn=0.016)
            for z, r, w in [
                (0.56, 0.634, 0.021),
                (0.98, 0.529, 0.073),
                (4.97, 0.511, 0.18),
                (5.48, 0.63, 0.027),
            ]:
                band("Bronze fillet", p["bronze"], z, r, w, 0.095, pos=pos, worn=0.007)
            for j in range(8):
                v = tau * j / 8
                pos2 = (pos[0] + 0.51 * cos(v), pos[1] + 0.51 * sin(v), 0)
                turned(
                    "Engaged shaft",
                    [(0.103, 0.72), (0.075, 4.99), (0.106, 5.58), (0.001, 5.58), (0.001, 0.72)],
                    p["pillar"],
                    pos2,
                    10,
                )
        if x == 15:
            continue
        pos = (x + 3.3, 9.8, 6.18)
        for j in range(23):
            a = pi / 23 * j
            turned(
                "Soffit",
                [
                    (2.48, -0.75),
                    (2.48, 0.75),
                    (1.94, 0.75),
                    (1.89, 0.64),
                    (1.84, 0.36),
                    (1.79, 0.31),
                    (1.79, -0.31),
                    (1.84, -0.36),
                    (1.89, -0.64),
                    (1.94, -0.75),
                ],
                p["pillar"],
                pos,
                5,
                a + 0.0009,
                a + pi / 23 - 0.0009,
                "Y",
                worn=0.012,
            )
        band(
            "Archivolt",
            p["bronze"],
            0.74,
            2.18,
            0.059,
            0.065,
            pos=pos,
            segments=60,
            axis="Y",
            a=0,
            b=pi,
        )
    for r in [7.9, 8.35, 8.8, 9.25]:
        band(
            "Steps",
            p["pillar"],
            -0.2,
            r + 0.45,
            0.31 + 0.48 * (r - 7.9),
            0.451,
            a=0.12,
            b=pi - 0.12,
            worn=0.018,
            segments=100,
        )
    for j in range(25):
        x = -20 + 1.7 * j
        pos = (x, 25.0, 0)
        h = rng.uniform(6, 17)
        turned(
            "Far silhouette",
            [(0.74, -0.2), (0.5, h), (0.025, h + 1.4), (0.004, -0.2)],
            p["slate"],
            pos,
            8,
        )


def billet_point(u, v, r0, position, length, th, tilt):
    x, y, z = position
    a = u * length * 0.5
    b = cos(v) * r0 + 0.0073 * sin(3 * u)
    return (x + a * cos(th) - b * sin(th), y + a * sin(th) + b * cos(th), z + tilt * a + sin(v) * r0)


def hearth(p, *, empty=False):
    bowl = [
        (0.249, -0.322),
        (0.252, -0.284),
        (0.233, -0.275),
        (0.192, -0.256),
        (0.184, -0.215),
        (0.241, -0.183),
        (0.379, -0.135),
        (0.469, -0.068),
        (0.476, -0.009),
        (0.524, 0.008),
        (0.523, 0.03),
        (0.506, 0.043),
        (0.477, 0.037),
        (0.471, 0.019),
        (0.448, 0.015),
        (0.396, -0.063),
        (0.301, -0.109),
        (0.001, -0.14),
        (0.001, -0.323),
    ]
    turned("Fire basket", bowl, p["bronze"], segments=144, grooves=24, rib=0.0031, worn=0.003)
    for h, r, w in [
        (-0.284, 0.257, 0.009),
        (-0.222, 0.216, 0.017),
        (-0.024, 0.492, 0.011),
        (0.018, 0.526, 0.006),
    ]:
        band("Basket trim", p["gilt"], h, r, w, 0.039, segments=144, worn=0.002)
    for j in range(44):
        t = tau * j / 44
        turned(
            "Gadroons",
            [
                (0.193, -0.229),
                (0.402, -0.137),
                (0.49, -0.055),
                (0.48, -0.021),
                (0.46, -0.023),
                (0.329, -0.138),
                (0.215, -0.184),
            ],
            p["iron"] if j % 3 else p["bronze"],
            segments=6,
            a=t - 0.048,
            b=t + 0.048,
            worn=0.003,
        )
    for j in range(24):
        t = tau * (j + 0.5) / 24
        turned(
            "Collar",
            [(0.477, -0.047), (0.497, -0.025), (0.504, -0.019), (0.474, -0.011), (0.46, -0.037)],
            p["gilt"],
            segments=4,
            a=t - 0.021,
            b=t + 0.021,
            worn=0.0006,
        )
    if empty:
        return
    for j in range(226):
        th = rng.uniform(0, tau)
        r = 0.411 * rng.random() ** 0.6
        pos = (r * cos(th), r * sin(th), rng.uniform(-0.04, -0.015))
        bpy.ops.mesh.primitive_ico_sphere_add(
            subdivisions=2, radius=rng.uniform(0.016, 0.047), location=pos
        )
        o = bpy.context.object
        o.scale = (1.13, 0.89, 0.68)
        o.rotation_euler.z = th
        o.data.materials.append(rng.choice([p["coal"], p["coal"], p["cinder"], p["ash"]]))
    # Split, warped billets with exposed glowing end grain and ridged charcoal.
    for x, y, z, length, r, th, tilt in [
        (-0.026, -0.195, 0.039, 0.611, 0.054, 0.104, -0.11),
        (0.098, 0.034, 0.104, 0.619, 0.048, 1.56, 0.19),
        (-0.179, 0.043, 0.067, 0.599, 0.058, -1.44, -0.21),
        (-0.066, 0.141, 0.077, 0.645, 0.061, 0.28, -0.08),
        (0.186, -0.099, 0.073, 0.514, 0.044, 1.08, -0.26),
        (-0.034, -0.063, 0.144, 0.492, 0.041, 0.68, 0.19),
    ]:
        sides = 47
        strips = 40
        verts = []
        faces = []
        for j in range(strips + 1):
            u = j / strips * 2 - 1
            for i in range(sides):
                v = i * tau / sides
                radius = r * (
                    0.976 + 0.07 * sin(u * 7 + i * 5) + 0.075 * cos(i * 2) + rng.uniform(-0.075, 0.075)
                )
                verts.append(
                    billet_point(u + rng.uniform(-0.013, 0.013), v, radius, (x, y, z), length, th, tilt)
                )
                if j < strips:
                    k = j * sides + i
                    b = j * sides + (i + 1) % sides
                    faces.append((k, b, b + sides, k + sides))
        faces.extend(
            (tuple(reversed(range(sides))), tuple(range(strips * sides, (strips + 1) * sides)))
        )
        o = mesh("Charred billet", verts, faces, p["coal"], 0.0015)
        o.data.materials.append(p["ash"])
        o.data.materials.append(p["cinder"])
        for f in o.data.polygons:
            v = rng.random()
            f.material_index = 2 if v < 0.026 else 1 if v < 0.157 else 0


def nozzle(p):
    pos = (-2.91, 0, 1.12)
    turned(
        "Outlet",
        [
            (0.374, -1.23),
            (0.412, -0.81),
            (0.339, -0.7),
            (0.321, -0.26),
            (0.35, -0.22),
            (0.309, -0.106),
            (0.316, 0.03),
            (0.28, 0.064),
            (0.238, 0.062),
            (0.208, 0.012),
            (0.187, -0.229),
            (0.004, -0.248),
            (0.004, -1.23),
        ],
        p["bronze"],
        pos,
        96,
        axis="X",
        grooves=12,
        rib=0.006,
        worn=0.008,
    )
    for h, r, w in [
        (-1.02, 0.439, 0.064),
        (-0.697, 0.36, 0.043),
        (-0.223, 0.375, 0.067),
        (0.008, 0.331, 0.026),
    ]:
        band("Gilt neck", p["gilt"], h, r, w, 0.104, pos=pos, axis="X", worn=0.006)
    for j in range(14):
        a = tau * j / 14
        turned(
            "Vents",
            [
                (0.381, -0.67),
                (0.461, -0.36),
                (0.447, -0.27),
                (0.379, -0.26),
                (0.364, -0.16),
                (0.356, 0.081),
                (0.35, 0.103),
                (0.304, 0.044),
                (0.282, -0.646),
            ],
            p["iron"],
            pos,
            6,
            a - 0.116,
            a + 0.116,
            "X",
            worn=0.009,
        )
    center = (-3.94, 0, 0)
    turned(
        "Plinth",
        [
            (0.674, -0.03),
            (0.674, 0.095),
            (0.662, 0.138),
            (0.56, 0.178),
            (0.551, 0.232),
            (0.51, 0.246),
            (0.471, 0.28),
            (0.406, 0.61),
            (0.456, 0.66),
            (0.515, 0.78),
            (0.512, 1.5),
            (0.49, 1.581),
            (0.433, 1.631),
            (0.413, 1.724),
            (0.354, 1.791),
            (0.227, 1.868),
            (0.021, 1.879),
            (0.001, -0.03),
        ],
        p["pillar"],
        center,
        96,
        grooves=16,
        rib=0.012,
        worn=0.014,
    )
    for h, r, w in [
        (0.147, 0.649, 0.037),
        (0.23, 0.564, 0.043),
        (0.611, 0.469, 0.057),
        (0.688, 0.474, 0.041),
        (1.566, 0.497, 0.075),
        (1.696, 0.439, 0.047),
        (1.846, 0.261, 0.061),
    ]:
        band("Foot", p["bronze"], h, r, w, 0.114, pos=center, worn=0.007)
        band("Thread", p["gilt"], h + w - 0.015, r + 0.012, 0.009, 0.024, pos=center, worn=0.003)
    for j in range(12):
        a = tau * j / 12
        turned(
            "Buds",
            [
                (0.561, 0.25),
                (0.513, 0.353),
                (0.477, 0.58),
                (0.416, 0.666),
                (0.365, 0.566),
                (0.367, 0.26),
            ],
            p["iron"],
            center,
            6,
            a - 0.092,
            a + 0.092,
            worn=0.006,
        )
        turned(
            "Scales",
            [(0.525, 1.541), (0.449, 1.717), (0.363, 1.79), (0.181, 1.898), (0.429, 1.44)],
            p["bronze"],
            center,
            6,
            a - 0.087,
            a + 0.087,
            worn=0.005,
        )
    band("Boss", p["iron"], 1.901, 0.215, 0.05, 0.213, pos=center, worn=0.016)
    turned(
        "Crown",
        [(0.183, 1.93), (0.213, 1.98), (0.186, 2.007), (0.067, 2.134), (0.003, 2.144), (0.002, 1.921)],
        p["bronze"],
        center,
        48,
        grooves=12,
        rib=0.012,
        worn=0.005,
    )


def start(kind, width, samples):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    prefs = bpy.context.preferences.addons["cycles"].preferences
    try:
        prefs.compute_device_type = "METAL"
        prefs.refresh_devices()
        if any(d.type == "METAL" for d in prefs.devices):
            for d in prefs.devices:
                d.use = d.type == "METAL"
            scene.cycles.device = "GPU"
    except TypeError:
        pass
    scene.render.use_persistent_data = True
    scene.cycles.samples = samples
    scene.cycles.use_denoising = True
    scene.cycles.use_adaptive_sampling = True
    scene.cycles.adaptive_threshold = 0.043
    scene.cycles.max_bounces = 3
    scene.cycles.diffuse_bounces = 2
    scene.cycles.glossy_bounces = 2
    scene.cycles.sample_clamp_indirect = 3.0
    scene.render.image_settings.file_format = "OPEN_EXR_MULTILAYER"
    scene.render.image_settings.color_depth = "32"
    scene.render.image_settings.exr_codec = "ZIP"
    scene.render.resolution_percentage = 100
    scene.render.resolution_x = width
    scene.render.resolution_y = width * 9 // 16
    scene.render.fps = 60
    scene.view_layers[0].use_pass_z = True
    scene.world = bpy.data.worlds.new("Sky")
    scene.world.use_nodes = True
    eye, target, w = frame_camera(kind)
    bpy.ops.object.camera_add(location=eye)
    cam = bpy.context.object
    cam.data.sensor_fit = "HORIZONTAL"
    cam.data.sensor_width = 36.0
    delta = Vector(target) - Vector(eye)
    cam.rotation_euler = delta.to_track_quat("-Z", "Y").to_euler()
    cam.data.lens = 36 * delta.length / w
    scene.camera = cam
    return scene


def light(name, colour, energy, pos, size, point=None):
    data = bpy.data.lights.new(name, "POINT" if point is None else "AREA")
    obj = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(obj)
    obj.location = pos
    if point is None:
        data.shadow_soft_size = size
    else:
        data.shape = "DISK"
        data.size = size
        obj.rotation_euler = (Vector(point) - Vector(pos)).to_track_quat("-Z", "Y").to_euler()
    data.energy = energy
    data.color = colour
    return obj


def make_stage(kind, width, samples, out, only_base=False):
    scene = start(kind, width, samples)
    p = palette()
    floor(p, floor_z(kind))
    gallery(p)
    if kind == "hearth":
        hearth(p)
    if kind == "jet":
        nozzle(p)
    cool = light("Winter light", (0.38, 0.59, 1.0), 2270, (-4.2, 7.4, 8.7), 4.6, (-0.25, -1.4, 0))
    edge = light("Outside", (0.23, 0.52, 0.95), 3580, (6.3, 16, 9.0), 5.0, (0.13, 10, 4.0))
    fill = light("Fill", (0.62, 0.71, 0.95), 412, (2.6, -3.5, 6.9), 7.0, (0.01, 0.13, 1.1))
    side = light("Return", (0.23, 0.39, 0.73), 750, (-7.2, 0.8, 3.18), 3.7, (-0.6, 0, 1))
    sky = scene.world.node_tree.nodes.get("Background")
    sky.inputs[0].default_value = (0.074, 0.136, 0.226, 1.0)
    sky.inputs[1].default_value = 0.36
    out.mkdir(exist_ok=True, parents=True)
    scene.render.filepath = str(out / "base.exr")
    bpy.ops.wm.save_as_mainfile(filepath=str(out / "studio.blend"), compress=True)
    bpy.ops.render.render(write_still=True)
    if only_base:
        return
    for lamp in (cool, edge, fill, side):
        lamp.hide_render = True
    sky.inputs[1].default_value = 0
    cinder = p["cinder"].node_tree
    power_input = cinder.nodes.get("Principled BSDF").inputs["Emission Strength"]
    for link in list(power_input.links):
        cinder.links.remove(link)
    power_input.default_value = 0.0
    fixture = light("Local response", (1.0, 0.316, 0.065), 1.0, (0, 0, 0), 1.0)
    scene.render.image_settings.color_depth = "16"
    scene.view_layers[0].use_pass_z = False
    for j, (pos, r, power) in enumerate(anchors(kind)):
        fixture.location = pos
        fixture.data.shadow_soft_size = r
        fixture.data.energy = power
        scene.render.filepath = str(out / f"basis_{j}.exr")
        bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("cases", nargs="+")
    parser.add_argument("--width", type=int, default=1920)
    parser.add_argument("--samples", type=int, default=40)
    parser.add_argument("--base-only", action="store_true")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1 :])
    for case in args.cases:
        make_stage(
            case, args.width, args.samples, OUT / "stages" / str(args.width) / case, args.base_only
        )
