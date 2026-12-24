"""Offline fire motion studies. Run under Blender in background; controls are only emission/forces."""

import argparse
import json
import sys
import time
from math import cos, exp, pi, sin
from pathlib import Path

import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[3]
CACHE = ROOT / ".local/pyro_studies"
FPS = 60


def init(box, bottom, resolution, frames, rate, opts, cache):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.fps = FPS
    scene.frame_end = frames
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, bottom + box[2] * 0.5))
    obj = bpy.context.object
    obj.name = "Atmosphere"
    obj.display_type = "WIRE"
    obj.dimensions = box
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    mod = obj.modifiers.new("Transport", "FLUID")
    mod.fluid_type = "DOMAIN"
    bpy.context.view_layer.update()
    ds = mod.domain_settings
    ds.domain_type = "GAS"
    ds.cache_directory = str(cache)
    ds.cache_type = "MODULAR"
    ds.cache_data_format = "OPENVDB"
    ds.resolution_max = resolution
    ds.cache_frame_end = frames
    ds.time_scale = rate
    ds.use_dissolve_smoke = True
    ds.use_dissolve_smoke_log = True
    ds.dissolve_speed = 25
    ds.timesteps_max = 5
    ds.timesteps_min = 1
    ds.cfl_condition = 3
    for border in ("left", "right", "front", "back", "top", "bottom"):
        setattr(ds, "use_collision_border_" + border, False)
    for k, v in opts.items():
        setattr(ds, k, v)
    return scene, obj


def inlet(name, r, centre, fuel, velocity=(0, 0, 0), smoke=0.12, heat=1.3, active=None):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=18, ring_count=10, radius=1, location=centre)
    obj = bpy.context.object
    obj.scale = r
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.name = name
    mod = obj.modifiers.new("Inflow", "FLUID")
    mod.fluid_type = "FLOW"
    bpy.context.view_layer.update()
    f = mod.flow_settings
    f.flow_type = "BOTH"
    f.flow_behavior = "INFLOW"
    f.fuel_amount = fuel
    f.density = smoke
    f.temperature = heat
    f.surface_distance = 0.9
    f.use_initial_velocity = True
    f.velocity_factor = 0
    f.velocity_coord = velocity
    if active:
        for frame, switch in active:
            f.use_inflow = switch
            f.keyframe_insert(data_path="use_inflow", frame=frame)
    return obj, f


def stir(centre, amount, size, noise=0.25):
    bpy.ops.object.effector_add(type="TURBULENCE", location=centre)
    obj = bpy.context.object
    obj.field.strength = amount
    obj.field.size = size
    obj.field.noise = noise
    obj.field.seed = 245
    return obj


def hearth(frames):
    # Split bed of kindling, lopsided openings between the billets.
    for i, (x, y, r, l, fuel, end) in enumerate(
        [
            (-0.27, 0.02, 0.097, 0.115, 1.19, 193),
            (-0.111, -0.084, 0.10, 0.112, 1.34, 222),
            (0.045, 0.085, 0.125, 0.117, 1.58, 213),
            (0.16, -0.12, 0.074, 0.064, 1.0, 176),
            (0.248, 0.032, 0.08, 0.109, 1.18, 204),
            (-0.115, 0.178, 0.073, 0.078, 1.23, 179),
            (0.06, -0.175, 0.045, 0.057, 0.83, 183),
        ]
    ):
        _, f = inlet(
            f"Between coals {i:02d}",
            (0.79 * r, 0.74 * l, 0.026),
            (x * 0.85, y * 0.76, 0.031 + 0.013 * sin(i * 2.0)),
            fuel,
            (-0.82 * x, -0.12 * y, 0.48),
            0.1,
            1.22,
            [(1, False), (3 + i % 3 * 3, True), (end + 20, False)],
        )
        for k in range(1, frames + 6, 6):
            f.fuel_amount = fuel * (
                0.86 + 0.13 * sin(0.17 * k + i * 2.3) + 0.09 * sin(0.078 * k - 1.77 * i)
            )
            f.keyframe_insert(data_path="fuel_amount", frame=k)
            f.velocity_coord = (
                -0.93 * x + 0.17 * cos(0.084 * k + 1.3 * i),
                -0.22 * y,
                0.6 + 0.46 * sin(0.098 * k + 2.4 * i),
            )
            f.keyframe_insert(data_path="velocity_coord", frame=k)
    stir((-0.09, 0.15, 0.49), 0.32, 0.46)
    stir((0.09, -0.05, 0.85), 0.25, 0.22)


def jet(frames):
    # A changing, finite inlet on one side of the room. Nothing deposits along the jet.
    for i, (y, z, r, s) in enumerate(
        [(-0.045, -0.027, 0.182, 1.0), (0.117, 0.086, 0.118, 0.79), (-0.119, 0.105, 0.064, 0.74)]
    ):
        _, f = inlet(
            f"Vent {i:02d}",
            (0.142, 0.84 * r, 0.74 * r),
            (-2.75, y, 1.12 + z),
            1.55,
            (5.0, 0.0, 0.25),
            0.058,
            1.0,
            [(1, False), (9 + i, True), (134 + i * 3, False)],
        )
        for k in range(1, frames + 4, 4):
            t = k / 60
            a = max(0, min(1, (t - 0.16) * 7))
            pulse = (
                0.64
                + 0.49 * exp(-(((t - 0.48) / 0.245) ** 2))
                + 0.45 * exp(-(((t - 1.59) / 0.285) ** 2))
            )
            speed = (1.0 + a * 25.7 * pulse) * s
            f.velocity_coord = (
                speed,
                speed * (0.081 * sin(6 * t) + y),
                speed * (0.075 + 0.083 * cos(5 * t) + z),
            )
            f.fuel_amount = 1.62 * (0.62 + 0.43 * pulse + 0.12 * sin(0.287 * k + i))
            for prop in ("velocity_coord", "fuel_amount"):
                f.keyframe_insert(data_path=prop, frame=k)
    stir((-0.23, 0.08, 1.28), 1.38, 0.81)
    stir((1.56, -0.2, 1.98), 1.81, 0.46)


def sweep(name, start, length, keys, wide, tilt, energy):
    # A travelling source moves across the floor; hot gases keep their own simulated velocity.
    for i, k in enumerate(keys):
        t = i / max(len(keys) - 1, 1)
        first = round(start + t * length)
        span = k[2]
        v = Vector(k[1])
        obj, f = inlet(
            f"{name} {i:02d}",
            (wide[0], wide[1], wide[2]),
            Vector(k[0]) + Vector((0, 0, 0.048)),
            energy,
            v,
            0.062,
            1.0,
            [(1, False), (first, True), (first + span, False)],
        )
        obj.rotation_euler.y = tilt
        obj.rotation_euler.z = 0.22 * sin(i * 2.39)
        f.surface_distance = 0.53
        for j in range(0, span + 4, 3):
            u = j / span
            force = (1.02 + 0.19 * cos(j * 0.23 + i * 2.97)) * min(1.0, 0.35 + u * 5, 1.85 - u)
            f.velocity_coord = v * force + Vector(
                (1.13 * sin(0.14 * j + i), 1.35 * cos(0.21 * j - i), 1.03 * cos(0.28 * j + 2 * i))
            )
            f.fuel_amount = energy * (0.68 + 0.31 * sin(pi * u) + 0.13 * cos(0.23 * j + 2.3 * i))
            for prop in ("velocity_coord", "fuel_amount"):
                f.keyframe_insert(data_path=prop, frame=first + j)


def breaker(frames):
    # Low split seam, then a higher-pressure, more upright section. The space over
    # the aperture is left empty; free gas determines any overhang and rips.
    sweep(
        "Crest",
        9,
        85,
        [
            ((-3.89, 0.13, 0.004), (8.5, 1.3, 4.9), 29),
            ((-3.49, 0.22, 0.001), (11.3, 0.23, 5.2), 51),
            ((-3.11, 0.19, 0.027), (16.4, -0.8, 6.9), 75),
            ((-2.73, 0.10, 0.014), (13.1, 0.13, 13.55), 66),
            ((-2.35, -0.14, 0.028), (12.0, 1.25, 14.4), 77),
            ((-1.88, -0.21, 0.01), (13.73, -1.0, 13.7), 71),
            ((-1.48, -0.38, 0.01), (10.4, 1.3, 13.8), 83),
            ((-1.04, -0.39, 0.04), (15.1, 0.6, 11.9), 48),
            ((-0.65, -0.33, 0.02), (16.1, 0.13, 5.35), 37),
            ((-0.23, -0.11, 0.03), (10.6, 0.76, 6.67), 23),
            ((0.24, 0.21, 0.029), (14.7, 1.7, 10.86), 58),
            ((0.65, 0.31, 0.008), (14.4, 0.3, 6.5), 55),
            ((1.13, 0.36, 0.009), (13.9, -1.1, 8.9), 43),
            ((1.51, 0.19, 0.013), (10.3, -3.2, 6.6), 37),
            ((1.89, 0.05, 0.005), (11.8, -2.1, 3.9), 37),
            ((2.26, -0.13, 0.018), (9.4, 0.2, 3.2), 24),
        ],
        (0.255, 0.182, 0.057),
        0.135,
        1.58,
    )
    sweep(
        "Return",
        51,
        78,
        [
            ((-3.23, 0.57, 0.016), (7.5, 2.4, 6.0), 38),
            ((-2.74, 0.69, 0.013), (7.9, -1.7, 8.2), 37),
            ((-2.22, 0.42, 0.028), (6.2, 0.9, 11.6), 55),
            ((-1.73, 0.15, 0.015), (8.9, 0.9, 16.1), 63),
            ((-1.14, -0.02, 0.016), (8.0, 0.4, 14.5), 37),
            ((-0.61, -0.1, 0.009), (5.95, 0.61, 10.1), 18),
            ((-0.16, 0.1, 0.018), (11.3, 2.4, 7.2), 16),
            ((0.41, 0.42, 0.004), (10.3, 0.17, 6.2), 49),
            ((0.91, 0.01, 0.014), (9.8, -0.11, 3.6), 41),
            ((1.48, -0.28, 0.001), (7.9, -1.0, 4.4), 32),
        ],
        (0.249, 0.19, 0.049),
        -0.14,
        1.13,
    )
    stir((1.39, 0.0, 2.31), 1.31, 1.16)
    stir((-1.6, -0.7, 0.67), 1.12, 0.86)


def ribbon(samples, when):
    """Chord slopes and smooth interpolation for moving inlet and jet momentum."""
    when = min(samples[-1][0], max(samples[0][0], when))
    i = next(n for n in range(len(samples) - 1) if samples[n + 1][0] >= when)
    a, b = samples[i], samples[i + 1]
    length = b[0] - a[0]
    u = (when - a[0]) / length

    def slope(j):
        p = samples[max(0, j - 1)]
        q = samples[min(len(samples) - 1, j + 1)]
        return (Vector(q[1:]) - Vector(p[1:])) * (length / (q[0] - p[0]))

    return (
        Vector(a[1:]) * (1 - u * u * (3 - 2 * u))
        + Vector(b[1:]) * (u * u * (3 - 2 * u))
        + slope(i) * (u * (1 - u) ** 2)
        - slope(i + 1) * ((1 - u) * u * u)
    )


def vigil(frames):
    # The inlet follows the inner edge of the gesture. Keys direct the aperture and
    # its discharge, never the extent or lifetime of the resulting hot gas.
    # frame, centre, velocity, opening
    line = [
        (15, -0.52, -1.57, 1.36, -2.0, 0.8, 0.3, 0.07),
        (28, -1.01, -1.28, 1.41, -6.2, 2.8, 1.1, 0.31),
        (43, -2.21, -0.84, 1.13, -12.2, 4.1, 2.3, 0.66),
        (57, -3.26, -0.02, 0.72, -7.3, 6.9, 5.2, 0.88),
        (71, -3.56, 0.85, 0.89, 3.6, 7.1, 13.3, 1.13),
        (86, -3.05, 1.59, 1.18, 14.3, 3.6, 10.8, 1.25),
        (104, -1.24, 2.13, 1.04, 19.2, 0.3, 4.6, 1.13),
        (120, 0.64, 2.23, 0.71, 18.6, -2.5, 2.8, 0.82),
        (135, 2.18, 1.75, 0.84, 13.6, -5.1, 7.2, 1.06),
        (151, 3.71, 0.66, 1.14, 6.7, -7.4, 15.2, 1.28),
        (166, 4.17, -0.37, 1.91, -0.1, -6.1, 13.7, 1.35),
        (178, 3.98, -1.11, 2.86, -8.3, -3.2, 10.4, 1.28),
        (194, 2.82, -1.46, 3.44, -18.5, -0.22, 4.7, 1.06),
        (210, 1.24, -1.63, 3.84, -25.4, 1.43, -1.2, 1.24),
        (228, -0.85, -1.51, 3.48, -23.6, 3.77, -3.14, 0.96),
        (240, -2.32, -0.89, 3.01, -16.4, 5.0, -3.7, 0.43),
        (251, -3.24, -0.08, 2.55, -11.8, 5.4, -2.42, 0.13),
    ]
    for i, (delay, width, depth, opening, speed) in enumerate(
        [
            (0, 0.823, 0.202, 0.122, 1.35),
            (11, 0.725, 0.146, 0.122, 1.65),
            (24, 0.772, 0.164, 0.128, 1.25),
            (35, 0.823, 0.169, 0.117, 1.01),
            (51, 0.821, 0.178, 0.109, 1.06),
            (65, 0.631, 0.159, 0.097, 0.83),
            (79, 0.622, 0.125, 0.098, 0.69),
        ]
    ):
        begin = line[0][0] + round(0.19 * delay)
        end = line[-1][0] + round(0.227 * delay)
        obj, f = inlet(
            f"Aperture {i}",
            (width, depth, opening),
            line[0][1:4],
            1.59,
            smoke=0.043,
            active=[(1, False), (begin, True), (end, False)],
        )
        f.subframes = 1
        f.surface_distance = 0.34
        obj.rotation_mode = "QUATERNION"
        for k in range(begin, end + 2, 2):
            # Pull one source into a progressively longer stroke. All filaments
            # start near the same hand instead of re-igniting there at late times.
            drift = min(1.0, max(0.0, (k - begin) / 115.0))
            t = (
                k
                - (begin - line[0][0])
                - (delay - begin + line[0][0]) * drift * drift * (3.0 - 2.0 * drift)
            )
            c = ribbon(line, t)
            radius = c[6] * (0.86 + 0.14 * max(0.0, min(1.0, (t - 46) / 19.0)))
            offset = radius * (0.146 * i)
            obj.location = (
                Vector(c[:3])
                + Vector(
                    (
                        cos(0.051 * k + 2 * i),
                        0.92 * sin(0.09 * k + 3 * i),
                        0.95 * sin(0.061 * k + 3.5 * i),
                    )
                )
                * offset
            )
            vec = Vector(c[3:6])
            # Let the two margins curl away from the more forceful centre.
            rise = max(0.0, min(1.0, (t - 37) * 0.042))
            advect = rise * min(1.0, radius * 1.82)
            vec += (
                Vector(
                    (
                        3.31 * cos(0.086 * k + i * 1.9),
                        2.94 * sin(0.093 * k + i * 3.5),
                        0.73 * i + 4.65 * cos(0.128 * k + 3.65 * i),
                    )
                )
                * advect
            )
            tangent = Vector((ribbon(line, t + 1) - ribbon(line, t - 1))[:3]).normalized()
            along = (tangent + vec.normalized() * 0.41).normalized()
            rot = Vector((1.0, 0.0, 0.0)).rotation_difference(along)
            # Use the same hemisphere across keys. Avoid a flip when the stroke reverses.
            if rot.dot(obj.rotation_quaternion) < 0:
                rot.negate()
            obj.rotation_quaternion = rot
            obj.scale = (radius, radius, radius)
            for prop in ("location", "scale", "rotation_quaternion"):
                obj.keyframe_insert(data_path=prop, frame=k)
            f.velocity_coord = vec * (speed * (0.93 + 0.14 * cos(0.19 * k + 1.88 * i))) + Vector(
                (1.1 * sin(0.137 * k + i), 1.44 * cos(0.071 * k - i * 2), 1.24 * cos(0.11 * k + 3 * i))
            )
            taper = max(0.041, min(1.0, (end - k) / 17.0, (k - begin + 1) / 12.0))
            f.fuel_amount = (
                (1.73 - 0.092 * i)
                * (0.93 + 0.121 * sin(0.26 * k + i * 2.1))
                * min(1.16, 0.49 + radius)
                * taper
            )
            for prop in ("velocity_coord", "fuel_amount"):
                f.keyframe_insert(data_path=prop, frame=k)
    stir((0.89, 0.19, 1.6), 1.45, 1.78)
    stir((2.54, 1.75, 2.88), 1.25, 1.1)


CASES = {
    "vigil": (
        (16.0, 12.0, 10.0),
        -16.0 / 288.0,
        288,
        358,
        0.815,
        {
            "use_collision_border_bottom": True,
            "vorticity": 0.054,
            "flame_vorticity": 0.077,
            "burning_rate": 0.683,
            "flame_smoke": 0.25,
            "flame_ignition": 1.08,
            "flame_max_temp": 2.05,
        },
        vigil,
    ),
    "breaker": (
        (12.0, 6.0, 6.75),
        -0.046875,
        256,
        214,
        0.68,
        {
            "use_collision_border_bottom": True,
            "vorticity": 0.056,
            "flame_vorticity": 0.06,
            "burning_rate": 0.665,
            "flame_smoke": 0.23,
            "flame_ignition": 1.12,
            "flame_max_temp": 2.18,
        },
        breaker,
    ),
    "jet": (
        (7.68, 3.2, 4.48),
        -7.68 / 216.0,
        216,
        210,
        0.82,
        {
            "use_collision_border_bottom": True,
            "vorticity": 0.024,
            "flame_vorticity": 0.038,
            "burning_rate": 0.647,
            "flame_smoke": 0.28,
            "flame_ignition": 1.05,
            "flame_max_temp": 2.12,
        },
        jet,
    ),
    "hearth": (
        (1.76, 1.28, 2.24),
        -0.24,
        192,
        321,
        0.77,
        {
            "vorticity": 0.024,
            "flame_vorticity": 0.036,
            "burning_rate": 0.967,
            "flame_smoke": 0.32,
            "flame_ignition": 1.22,
            "flame_max_temp": 2.53,
        },
        hearth,
    ),
}


def main():
    a = argparse.ArgumentParser()
    a.add_argument("case", choices=CASES)
    a.add_argument("--name")
    a.add_argument("--res", type=int)
    a.add_argument("--frames", type=int)
    args = a.parse_args(sys.argv[sys.argv.index("--") + 1 :])
    out = CACHE / (args.name or args.case)
    if (out / "sim.json").exists():
        raise FileExistsError(f"Choose a new --name for {out}")
    out.mkdir(parents=True, exist_ok=True)
    dims, base, res, steps, speed, opts, populate = CASES[args.case]
    n = args.frames or steps
    res = args.res or res
    scene, domain = init(dims, base, res, n, speed, opts, out)
    populate(n)
    scene.frame_set(1)
    bpy.ops.object.select_all(action="DESELECT")
    domain.select_set(True)
    bpy.context.view_layer.objects.active = domain
    (out / "sim.json").write_text(
        json.dumps(
            {
                "case": args.case,
                "dimensions": dims,
                "bottom": base,
                "resolution": res,
                "frames": n,
                "rate": speed,
                "settings": opts,
                "fps": FPS,
            },
            indent=2,
        )
    )
    bpy.ops.wm.save_as_mainfile(filepath=str(out / "inlets.blend"), compress=True)
    t = time.monotonic()
    status = bpy.ops.fluid.bake_data()
    files = sorted((out / "data").glob("*.vdb"))
    if status != {"FINISHED"} or len(files) < n:
        raise RuntimeError((status, len(files), n))
    print("Baked", args.case, len(files), "frames in", time.monotonic() - t)


if __name__ == "__main__":
    main()
