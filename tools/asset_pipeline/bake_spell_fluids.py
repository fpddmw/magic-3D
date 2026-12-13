"""Bake neutral spell density atlases with Blender 4.5 Mantaflow and OpenVDB."""

import argparse
import hashlib
import json
import math
import struct
import sys
import zlib
from pathlib import Path

import bpy
import numpy as np
import openvdb

ROOT = Path(__file__).resolve().parents[2]
SCRATCH = ROOT / ".local/spell_build"
TEXTURES = ROOT / "game/art_kit/B_media/fluid_textures"
FRAMES = 64
RESOLUTION = 56
CELL = 128
PROFILES = {
    "ribbon": dict(top=False, turbulence=2.9, vorticity=.56, dissolve=20, gain=2.6),
    "burst": dict(top=False, turbulence=2.8, vorticity=.49, dissolve=28, gain=2.5),
    "chill": dict(top=True, turbulence=1.5, vorticity=.62, dissolve=34, gain=3.5),
    "ring": dict(top=True, turbulence=1.9, vorticity=.39, dissolve=25, gain=2.7),
}


def png(path, pixels):
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    height, width = pixels.shape
    rows = b"".join(b"\0" + np.repeat(row, 3).tobytes() for row in pixels)
    header = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header)
                     + chunk(b"IDAT", zlib.compress(rows, 7)) + chunk(b"IEND", b""))


def emit(position, dimensions, velocity, density, temperature, end):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=1, location=position)
    obj = bpy.context.object
    obj.scale = dimensions
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    modifier = obj.modifiers.new("Neutral gas source", "FLUID")
    modifier.fluid_type = "FLOW"
    bpy.context.view_layer.update()
    settings = modifier.flow_settings
    settings.flow_type = "SMOKE"
    settings.flow_behavior = "INFLOW"
    settings.density = density
    settings.temperature = temperature
    settings.surface_distance = .8
    settings.use_initial_velocity = True
    settings.velocity_factor = 0
    settings.velocity_coord = velocity
    settings.use_inflow = True
    settings.keyframe_insert(data_path="use_inflow", frame=1)
    settings.keyframe_insert(data_path="use_inflow", frame=end)
    settings.use_inflow = False
    settings.keyframe_insert(data_path="use_inflow", frame=end + 1)


def sources(name, frames):
    if name == "ribbon":
        for y, z, rise in [(-.13, -.23, .09), (.07, -.17, .21), (.15, -.28, -.05)]:
            emit((-.72, y, z), (.075, .085, .072), (1.67, y * 1.9, rise), .54, .08, frames)
    elif name == "burst":
        for i in range(7):
            angle = i * math.tau / 7
            x, y = math.cos(angle), math.sin(angle)
            emit((x * .115, y * .115, -.46), (.12, .11, .12), (1.25*x, 1.1*y, .93), .72, .21, 8)
    else:
        count = 12 if name == "ring" else 8
        for i in range(count):
            angle = i * math.tau / count
            x, y = math.cos(angle), math.sin(angle)
            if name == "ring":
                emit((x*.33, y*.33, -.59), (.104, .104, .09), (.85*x, .85*y, .05), .56, -.10, 9)
            else:
                emit((x*.24, y*.16, -.76), (.14, .09, .063), (.37*x+.12, .32*y, .03), .58, -.5, 29)


def simulate(name, cache, spec, frames, resolution):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.frame_end = frames
    scene.render.fps = 24
    bpy.ops.mesh.primitive_cube_add(size=2)
    domain = bpy.context.object
    domain.name = "Neutral gas domain"
    modifier = domain.modifiers.new("Mantaflow gas", "FLUID")
    modifier.fluid_type = "DOMAIN"
    bpy.context.view_layer.update()
    settings = modifier.domain_settings
    settings.domain_type = "GAS"
    settings.cache_directory = str(cache)
    settings.cache_type = "MODULAR"
    settings.cache_data_format = "OPENVDB"
    settings.cache_frame_end = frames
    settings.resolution_max = resolution
    settings.time_scale = .55 if name in ("burst", "ring") else .8
    settings.vorticity = spec["vorticity"]
    settings.use_dissolve_smoke = True
    settings.dissolve_speed = spec["dissolve"]
    settings.use_collision_border_top = False
    sources(name, frames)
    bpy.ops.object.effector_add(type="TURBULENCE", location=(.11, -.15, -.43))
    field = bpy.context.object.field
    field.strength = spec["turbulence"]
    field.size = .32
    field.noise = .26
    scene.frame_set(1)
    bpy.ops.object.select_all(action="DESELECT")
    domain.select_set(True)
    bpy.context.view_layer.objects.active = domain
    if bpy.ops.fluid.bake_data() != {"FINISHED"}:
        raise RuntimeError(f"{name}: Mantaflow did not finish")
    if len(list((cache/"data").glob("fluid_data_*.vdb"))) != frames:
        raise RuntimeError(f"{name}: incomplete OpenVDB cache")


def project(path, spec, resolution):
    shape = (resolution,) * 3
    density = np.zeros(shape, dtype=np.float32)
    velocity = np.zeros((*shape, 3), dtype=np.float32)
    openvdb.read(str(path), "density").copyToArray(density)
    openvdb.read(str(path), "velocity").copyToArray(velocity)
    gradient = np.linalg.norm(velocity, axis=-1)
    column = (density * (.82 + .18 * np.clip(gradient, 0, 1))).sum(axis=2 if spec["top"] else 1)
    depth = -np.expm1(-column.T[::-1] * spec["gain"] / resolution)
    sample = np.linspace(0, resolution - 1, CELL)
    voxels = np.arange(resolution)
    smooth_x = np.array([np.interp(sample, voxels, row) for row in depth])
    image = np.array([np.interp(sample, voxels, column) for column in smooth_x.T]).T
    # Black padding suppresses tile seams throughout the useful mip range.
    border = np.minimum(np.arange(CELL), np.arange(CELL)[::-1])
    fade = np.clip((border-3)/11, 0, 1)
    return image * fade[:, None] * fade


def bake(name, cache, smoke_test):
    spec = PROFILES[name]
    frames = 8 if smoke_test else FRAMES
    resolution = 32 if smoke_test else RESOLUTION
    if not (cache/"data"/f"fluid_data_{frames:04}.vdb").exists():
        simulate(name, cache, spec, frames, resolution)
    fields = [project(cache/"data"/f"fluid_data_{i:04}.vdb", spec, resolution) for i in range(1, frames+1)]
    peak = max(field.max() for field in fields)
    if peak <= .001:
        raise RuntimeError(f"{name}: empty density projection")
    if smoke_test:
        print(f"{name}: VDB smoke test passed, projected peak {peak:.4f}", flush=True)
        return {}
    atlas = np.zeros((CELL*8, CELL*8), dtype=np.uint8)
    distinct = set()
    for i, field in enumerate(fields):
        tile = np.rint(np.power(np.clip(field / peak, 0, 1), .71)*255).astype(np.uint8)
        atlas[(i//8)*CELL:(i//8+1)*CELL, (i%8)*CELL:(i%8+1)*CELL] = tile
        distinct.add(hashlib.sha256(tile.tobytes()).hexdigest())
    if len(distinct) < 60:
        raise RuntimeError(f"{name}: only {len(distinct)} distinct simulated frames")
    output = TEXTURES/f"fluid_{name}_8x8.png"
    png(output, atlas)
    sidecar = Path(str(output)+".import")
    if not sidecar.exists():
        sidecar.write_text('[remap]\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\n'
                           'compress/mode=2\ncompress/high_quality=false\nmipmaps/generate=true\n')
    digest = lambda p: hashlib.sha256(p.read_bytes()).hexdigest()
    return dict(frames=frames, distinct=len(distinct), resolution=resolution, width=atlas.shape[1],
                view="XY" if spec["top"] else "XZ", channels="R=G=B density weighted by speed",
                atlas_sha256=digest(output), projected_peak=float(peak),
                vdb_samples={str(i): digest(cache/"data"/f"fluid_data_{i:04}.vdb") for i in (1, 12, 32, 64)})


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--smoke-test", action="store_true")
    parser.add_argument("--job", default="mantaflow_d1")
    args = parser.parse_args(sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else [])
    cache = SCRATCH/args.job
    if cache.resolve().parent != SCRATCH.resolve():
        parser.error("Use a job name directly under .local/spell_build")
    cache.mkdir(parents=True, exist_ok=True)
    result = {}
    for name in PROFILES:
        result[name] = bake(name, cache/(name + ("_test" if args.smoke_test else "")), args.smoke_test)
        print(f"D Mantaflow {name} {result[name]}", flush=True)
    if not args.smoke_test:
        (TEXTURES/"fluid_bake.json").write_text(json.dumps(
            dict(blender=bpy.app.version_string, solver="Mantaflow FLUID/GAS → OpenVDB", atlases=result),
            indent=2)+"\n")


if __name__ == "__main__":
    main()
