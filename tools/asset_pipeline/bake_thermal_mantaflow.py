"""Blender 4.5 LTS: -b -t 5 --python-exit-code 1 -P <this file> -- [--test].

Bake a modular fire+smoke cache, then integrate its evaluated scalar fields along
the local Y axis. PNGs carry linear data, never a display transform. No renderer,
colour ramp or individually designed flame silhouettes enter the atlas.
"""
import argparse
import hashlib
import json
import struct
import sys
import tempfile
import zlib
from functools import lru_cache
from pathlib import Path

import bpy
import numpy as np
import openvdb

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "game/art_kit/B_media/thermal/textures"
EVIDENCE = ROOT / ".local/thermal_bake"
CELL = 256
RESOLUTION = 88
SOLVER_FPS = 24
ATLAS_FPS = 60
TIME_SCALE = 0.59


def png(path, pixels):
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    rows = b"".join(b"\x00" + row.tobytes() for row in pixels)
    header = struct.pack(">IIBBBBB", pixels.shape[1], pixels.shape[0], 8, 2, 0, 0, 0)
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"IDAT", zlib.compress(rows, 7)) + chunk(b"IEND", b""))


def build(cache, test):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.fps = 24
    scene.frame_end = 7 if test else 115
    bpy.ops.mesh.primitive_cube_add(size=2)
    domain = bpy.context.object
    domain.name = "Finite-volume combustion chamber"
    domain.display_type = "WIRE"
    mod = domain.modifiers.new("Mantaflow gas", 'FLUID')
    mod.fluid_type = 'DOMAIN'
    bpy.context.view_layer.update()
    ds = mod.domain_settings
    ds.domain_type = 'GAS'
    ds.cache_directory = str(cache)
    ds.cache_type = 'MODULAR'
    ds.cache_data_format = 'OPENVDB'
    ds.resolution_max = 32 if test else RESOLUTION
    ds.cache_frame_end = scene.frame_end
    ds.time_scale = TIME_SCALE
    ds.vorticity = 0.48
    ds.flame_vorticity = 0.77
    ds.burning_rate = 0.72
    ds.flame_smoke = 0.60
    ds.flame_ignition = 1.05
    ds.flame_max_temp = 2.8
    ds.use_dissolve_smoke = True
    ds.dissolve_speed = 19
    ds.use_collision_border_top = False
    for i, (x, y, radius, fuel) in enumerate([(-0.27, -0.09, 0.19, 0.96),
            (0.03, 0.12, 0.21, 1.4), (0.29, -0.04, 0.15, 0.84), (0.02, -0.21, 0.13, 0.88)]):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=18, ring_count=10, radius=1, location=(x, y, -0.69))
        src = bpy.context.object
        src.scale = (radius, radius * 0.86, 0.085)
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
        flow = src.modifiers.new("Fuel and soot", 'FLUID')
        flow.fluid_type = 'FLOW'
        bpy.context.view_layer.update()
        fs = flow.flow_settings
        fs.flow_type = 'BOTH'
        fs.flow_behavior = 'INFLOW'
        fs.fuel_amount = fuel
        fs.density = 0.33
        fs.temperature = 1.3
        fs.surface_distance = 1.15
        for frame in range(1, scene.frame_end + 8, 7):
            fs.fuel_amount = fuel * (0.84 + 0.16 * np.sin(frame * 0.21 + i * 1.8))
            fs.keyframe_insert(data_path="fuel_amount", frame=frame)
    bpy.ops.object.effector_add(type='TURBULENCE', location=(0.08, 0.05, -0.20))
    bpy.context.object.field.strength = 1.55
    bpy.context.object.field.size = 0.39
    bpy.context.object.field.noise = 0.45
    scene.frame_set(1)
    bpy.ops.object.select_all(action='DESELECT')
    domain.select_set(True)
    bpy.context.view_layer.objects.active = domain
    result = bpy.ops.fluid.bake_data()
    files = sorted(cache.glob("data/*.vdb"))
    if result != {'FINISHED'} or len(files) < scene.frame_end:
        raise RuntimeError(f"Mantaflow incomplete: {result}, {len(files)} VDBs")
    return scene, domain, len(files)


@lru_cache(maxsize=3)
def grids(cache, frame, size):
    """OpenVDB exposes scalar and vector buffers in (x, y, z) index order."""
    filename = str(cache / f"fluid_data_{frame:04}.vdb")
    fields = []
    for name in ("flame", "temperature", "density", "velocity"):
        shape = (size, size, size, 3) if name == "velocity" else (size, size, size)
        field = np.zeros(shape, dtype=np.float32)
        openvdb.read(filename, name).copyToArray(field)
        fields.append(field)
    return np.stack(fields[:3], axis=-1), fields[3]


def transport(fields, velocity, grid, seconds):
    """Semi-Lagrangian backtrace in voxel space, trilinear reconstruction."""
    size = fields.shape[0]
    p = np.clip(grid - velocity*seconds, 0, size-1.0001)
    base = p.astype(np.int32)
    blend = (p-base).astype(np.float32)
    result = np.zeros_like(fields)
    for dx in (0,1):
        for dy in (0,1):
            for dz in (0,1):
                weight = ((blend[...,0] if dx else 1-blend[...,0])
                          * (blend[...,1] if dy else 1-blend[...,1])
                          * (blend[...,2] if dz else 1-blend[...,2]))
                result += fields[base[...,0]+dx,base[...,1]+dy,base[...,2]+dz] * weight[...,None]
    return result


def project(cache, instant, size, grid=None):
    frame = int(np.floor(instant))
    fraction = instant-frame
    fields, vel = grids(cache,frame,size)
    if fraction > .00001:
        next_fields, next_vel = grids(cache,frame+1,size)
        interval = TIME_SCALE / SOLVER_FPS
        predicted = transport(fields,vel,grid,fraction*interval)
        corrected = transport(next_fields,next_vel,grid,(fraction-1)*interval)
        fields = predicted*(1-fraction) + corrected*fraction
    flame, heat, smoke = fields.transpose(3,2,1,0)
    # Hot active reaction zones supply luminous optical thickness; the diffuse
    # soot above the reaction remains in the separate scattering field.
    reaction = flame ** 2.8
    column = reaction.sum(axis=1)
    optical = -np.expm1(-column * (10.2 / size))
    temperature = (heat * reaction).sum(axis=1) / np.maximum(column, 1e-6)
    temp = np.clip((temperature - 1.05) / (2.8 - 1.05), 0, 1)
    # A shallow optical slab preserves internal wisps of an otherwise dense
    # box-filling cloud. Retain coherent eddies above their neighborhood.
    depth_axis = (np.arange(size)+.5)/size
    thickness = np.exp(-((depth_axis-.52)/.14)**2)[None,:,None]
    depth = (smoke * thickness).sum(axis=1) / thickness.sum()
    broad = depth.copy()
    for radius in [2,4,7]:
        pad = np.pad(broad,radius,mode="edge")
        broad = (.4*broad + .15*(pad[radius:-radius,:-2*radius]+pad[radius:-radius,2*radius:]
                +pad[:-2*radius,radius:-radius]+pad[2*radius:,radius:-radius]))
    smoke_depth = -np.expm1(-np.maximum(0,depth-.76*broad)*9.0)
    return np.stack((optical, temp, smoke_depth), axis=-1)[::-1], float(heat.max())


def resample(field, x, y):
    # Cubic B-spline reconstruction of cell averages, with constant extension.
    def axis(src, positions, axis):
        base = np.floor(positions).astype(int)
        t = positions - base
        weights = [(1-t)**3/6, (3*t**3-6*t*t+4)/6, (-3*t**3+3*t*t+3*t+1)/6, t**3/6]
        result = None
        for j, w in enumerate(weights):
            shape = [1] * src.ndim
            shape[axis] = -1
            a = np.take(src, (base+j-1).clip(0, src.shape[axis]-1), axis=axis) * w.reshape(shape)
            result = a if result is None else result + a
        return result
    return axis(axis(field, x, 1), y, 0)


def smooth(a, b, v):
    t = np.clip((v-a)/(b-a), 0, 1)
    return t*t*(3-2*t)


def interpolate_plumes(a, b, mix):
    # Align the reaction centroid of each horizontal slice before the loop
    # dissolve. This keeps the crown single when the two VDB plumes lean apart.
    width = a.shape[1]
    x = np.arange(width)
    def center(field):
        weight = np.power(field[:,:,0], 1.3)
        total = weight.sum(axis=1)
        return ((weight*x[None,:]).sum(axis=1) + .18*width*.5) / (total+.18)
    delta = np.convolve(np.pad(center(b)-center(a),3,mode="edge"), np.ones(7)/7, mode="valid")
    delta = np.clip(delta, -width*.18, width*.18)
    def shift(field, offset):
        out = np.empty_like(field)
        for row in range(field.shape[0]):
            for channel in range(3):
                out[row,:,channel] = np.interp(x-offset[row], x, field[row,:,channel], left=0,right=0)
        return out
    left, right = shift(a, mix*delta), shift(b, (mix-1)*delta)
    result = (1-mix)*left + mix*right
    emission = (1-mix)*left[:,:,0]*left[:,:,1] + mix*right[:,:,0]*right[:,:,1]
    result[:,:,1] = emission/np.maximum(result[:,:,0],1e-6)
    return result


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--test", action="store_true")
    parser.add_argument("--vdb-cache", type=Path, help="Project the data/ directory of this production bake")
    parser.add_argument("--bake-cache", type=Path, help="Keep this job's VDBs in a new directory")
    args = parser.parse_args(sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else [])
    with tempfile.TemporaryDirectory(prefix="thermal-vdb-", dir=ROOT / ".local/blender") as tmp:
        if args.vdb_cache:
            cache = args.vdb_cache
            count = len(list(cache.glob("fluid_data_*.vdb")))
            if count != 115 or args.test:
                raise ValueError("Expected the complete 115-frame production cache")
            reference = openvdb.read(str(cache/"fluid_data_0024.vdb"),"shadow")
            minimum, maximum = reference.evalActiveVoxelBoundingBox()
            if minimum != (0,0,0) or maximum != (RESOLUTION-1,)*3:
                raise ValueError("Unexpected voxel bounds for the production cache")
        else:
            job = args.bake_cache.resolve() if args.bake_cache else Path(tmp)
            if args.bake_cache:
                job.mkdir(parents=True,exist_ok=False)
            scene, domain, count = build(job, args.test)
            cache = job / "data"
        if args.test:
            sample, peak = project(cache, count, 32)
            assert sample[:,:,0].max() > 0 and peak > 0
            print(f"MANTAFLOW SELFTEST PASS {count} VDBs, peak {peak:.3f} simulation temperature", flush=True)
            return
        grid = np.moveaxis(np.indices((RESOLUTION,)*3,dtype=np.float32),0,-1)
        # Match the physical solver clock. The stable, rising burn is sampled
        # at 60 Hz by tracing fields in 3-D before the optical line integral.
        cycle = []
        peak = 0.0
        peak_core = 0.0
        source_times = []
        for i in range(64):
            instant = 24 + i * SOLVER_FPS / ATLAS_FPS
            source_times.append(instant)
            a, temperature = project(cache,instant,RESOLUTION,grid)
            peak = max(peak,temperature)
            peak_core = max(peak_core,float(a[:,:,1].max()))
            if i >= 48:
                pre_time = instant - 64 * SOLVER_FPS / ATLAS_FPS
                b,_ = project(cache,pre_time,RESOLUTION,grid)
                a = interpolate_plumes(a,b,smooth(0,1,(i-48)/15))
            cycle.append(a)
        assert peak>1.05 and peak_core>.1 and np.isfinite(cycle).all()
        fire = np.zeros((2048,2048,3), np.uint8)
        steam = fire.copy()
        n = cycle[0].shape[0]
        axis = np.linspace(0,1,CELL)
        xx, yy = np.meshgrid(axis, axis)
        feather = smooth(0.025,0.16,np.minimum(xx,1-xx))*smooth(0.025,0.20,yy)*smooth(0.035,0.12,1-yy)
        continuity = []
        for i, field in enumerate(cycle):
            # Fire and non-luminous smoke have different framing inside the same chamber.
            f = resample(field, (.005+.99*axis)*(n-1), (.035+.94*axis)*(n-1))
            s = resample(field, (.005+.99*axis)*(n-1), (.015+.94*axis)*(n-1))
            optical, temperature, soot = f.transpose(2,0,1)
            # Smooth 2-D aperture when a plume exits the finite simulation box.
            # Multiplication cannot introduce density on an empty ray.
            aperture = np.maximum(0,1-((xx-.5)/.49)**2-((yy-.52)/.49)**2)
            density = (1-np.exp(-s[:,:,2]*3.7))*feather*smooth(0,.68,aperture)
            gy,gx = np.gradient(density)
            normal = 1/np.sqrt(1+np.square(34*gx)+np.square(34*gy))
            v = np.stack((np.power(optical,0.77)*feather, temperature*smooth(0.0,0.035,optical*feather), soot*(1-optical)*feather),axis=-1)
            w = np.stack((0.5-17*gx*normal,0.5+17*gy*normal,density),axis=-1)
            dest = np.s_[(i//8)*CELL:(i//8+1)*CELL,(i%8)*CELL:(i%8+1)*CELL]
            fire[dest] = np.rint(np.clip(v,0,1)*255)
            steam[dest] = np.rint(np.clip(w,0,1)*255)
            continuity.append(float(np.abs(field[:,:,0] - cycle[i-1][:,:,0]).mean()))
        assert np.ptp(continuity) > 1e-6 and max(continuity) > 0.0003
        assert np.all(fire[::CELL,:,0]==0) and np.all(steam[:,::CELL,2]==0)
        distinct = {hashlib.sha256(fire[(i//8)*CELL:(i//8+1)*CELL,(i%8)*CELL:(i%8+1)*CELL].tobytes()).digest()
                    for i in range(64)}
        assert len(distinct)==64
        hashes = {}
        for name, pixels in [("brazier_fire_8x8.png",fire),("steam_plume_8x8.png",steam)]:
            path = OUT / name
            png(path,pixels)
            hashes[name] = hashlib.sha256(path.read_bytes()).hexdigest()
        metadata = dict(blender=bpy.app.version_string, solver="Mantaflow FLUID/GAS", flow="BOTH",
                        resolution=n,vdb_frames=count,projection="OpenVDB reaction-weighted optical thickness and advected temperature",peak_solver_temperature=peak, ignition=1.05, max_solver_temperature=2.8, fps=ATLAS_FPS, solver_fps=SOLVER_FPS,
                        subframe_reconstruction="velocity-guided bidirectional 3D advection before projection",
                        source_frame_positions=source_times,
                        period=64, preroll=[17.6,23.6], steady_frames=[24,49.2], crossfade_frames=16, distinct_fire_tiles=len(distinct),
                        seam="per-row centroid alignment, opacity-weighted temperature",
                        wrap_mean_abs_optical_difference=continuity[0], adjacent_median=float(np.median(continuity)),
                        adjacent_max=max(continuity), sha256=hashes,
                        vdb_samples_sha256={str(frame):hashlib.sha256((cache/f"fluid_data_{frame:04}.vdb").read_bytes()).hexdigest()
                                            for frame in (1,18,24,49,50,115)})
        EVIDENCE.mkdir(parents=True, exist_ok=True)
        (EVIDENCE / "fluid_bake.json").write_text(json.dumps(metadata,indent=2)+"\n")
        print(json.dumps(metadata),flush=True)


if __name__ == "__main__":
    main()
