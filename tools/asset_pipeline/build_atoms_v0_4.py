"""Build closed basalt plates by cleaving one irregular block along bedding planes."""
from itertools import combinations
from math import atan2, cos, pi, sin
from pathlib import Path

import bpy
from mathutils import Matrix, Vector, noise

KIT = Path(__file__).resolve().parents[2] / "game/art_kit"
OUT = KIT / "A_carriers/atoms_v0_4/compressed_matter_core/basalt.glb"
bpy.ops.wm.read_factory_settings(use_empty=True)


def plane(axis, offset):
    return Vector(axis).normalized(), offset


def solid(label, planes, bevel):
    points = []
    for triple in combinations(planes, 3):
        axes, offsets = zip(*triple)
        matrix = Matrix(axes)
        if abs(matrix.determinant()) < 1e-5:
            continue
        p = matrix.inverted() @ Vector(offsets)
        if all(n.dot(p) <= d + .00001 for n, d in planes) and all((v-p).length > .0001 for v in points):
            points.append(p)
    if len(points) < 4:
        return
    centre = sum(points, Vector()) / len(points)
    faces = []
    for n, d in planes:
        ring = [i for i, p in enumerate(points) if abs(n.dot(p) - d) < .0001]
        if len(ring) < 3:
            continue
        face_centre = sum((points[i] for i in ring), Vector()) / len(ring)
        u = n.orthogonal().normalized()
        v = n.cross(u)
        faces.append(sorted(ring, key=lambda i: atan2(v.dot(points[i]-face_centre), u.dot(points[i]-face_centre))))
    mesh = bpy.data.meshes.new(label)
    mesh.from_pydata([p-centre for p in points], [], faces)
    mesh.update()
    ob = bpy.data.objects.new(label, mesh)
    bpy.context.collection.objects.link(ob)
    ob.location = centre
    bpy.context.view_layer.objects.active = ob
    mod = ob.modifiers.new("Rolled and chipped arrises", "BEVEL")
    mod.width = bevel
    mod.segments = 3
    mod.material = -1
    bpy.ops.object.modifier_apply(modifier=mod.name)
    colors = mesh.color_attributes.new(name="Mineral abrasion", type="FLOAT_COLOR", domain="CORNER")
    uv = mesh.uv_layers.new(name="Slate strata")
    for face in mesh.polygons:
        n = face.normal
        u = Vector((1., .22, .16))
        if abs(n.dot(u.normalized())) > .84:
            u = Vector((.13, 1., .17))
        u = (u - n * u.dot(n)).normalized()
        v = n.cross(u)
        original = max(n.dot(axis) for axis, _ in planes)
        for li in face.loop_indices:
            p = mesh.vertices[mesh.loops[li].vertex_index].co + centre
            uv.data[li].uv = (u.dot(p)*.83, v.dot(p)*.75)
            wear = min(1., 14.*(1.-original))*(.65+.30*noise.noise(p*4.3))
            colors.data[li].color = (wear, .5+.45*noise.noise(p*3.), .5+.45*noise.noise(p*1.9), 1.)
    mod = ob.modifiers.new("Export triangles", "TRIANGULATE")
    bpy.ops.object.modifier_apply(modifier=mod.name)


# Two offset crowns and fractured shoulders form a flattened, asymmetric block.
wall = [plane((-.18, .10, 1), .73), plane((.08, -.21, -1), .68)]
for k in range(7):
    a = k*2*pi/7 + .17*sin(k*5.)
    wall.append(plane((cos(a), sin(a), .42+.26*cos(3*a)), .79+.13*cos(2*a)))
    b = a+.25
    wall.append(plane((cos(b), sin(b), -.55+.14*sin(4*b)), .81+.10*sin(3*b)))
for j, p in enumerate([((.8,-.2,.8),.89), ((-.43,.9,.82),.86), ((-.67,-.62,-.9),.83)]):
    wall.append(plane(*p))

def cleave(regions, axis, d, subset=None):
    n = Vector(axis).normalized()
    output = []
    for i, region in enumerate(regions):
        if subset is None or i in subset:
            output.extend([region+[(n, d-.004)], region+[(-n, -d-.004)]])
        else:
            output.append(region)
    return output

regions = cleave([wall], (.29,-.34,1.), .10)
regions = cleave(regions, (1.,.42,.1), -.21)
regions = cleave(regions, (-.32,1.,.25), .16, {0,1,3})
regions = cleave(regions, (.2,-.22,1.), -.34, {2,3})
for k, region in enumerate(regions):
    solid(f"Plate_{k:02d}", region, .046)
solid("Mantle", [(n,d*.86) for n,d in wall], .071)
bpy.ops.export_scene.gltf(filepath=str(OUT), export_format="GLB", export_vertex_color="ACTIVE", export_tangents=True)

# Sixteen closed, bevelled parent fragments. Runtime cuts two additional
# seeded half spaces into each parent and caps both fresh fracture surfaces.
from random import Random
bpy.ops.wm.read_factory_settings(use_empty=True)
for index in range(16):
    rng = Random(37289 + 137 * index)
    # Platy bedding, long split fibres and lozenge cleavage have different
    # aspect ratios before beveling, including on fresh back faces.
    kind = "Stone" if index < 8 else "Timber" if index < 12 else "Ice"
    sides = 5 + index % 4 if kind == "Stone" else 4 + index % 2
    skin = [plane((rng.uniform(-.4,.4),.18,1),rng.uniform(.24,.47)),
            plane((.15,rng.uniform(-.5,.4),-1),rng.uniform(.23,.45))]
    for j in range(sides):
        a = 2*pi*(j+rng.uniform(-.18,.18))/sides
        skin.append(plane((cos(a),sin(a)*1.24,rng.uniform(-.6,.35)),rng.uniform(.48,.90)))
        skin.append(plane((cos(a+.23),sin(a+.23),rng.uniform(.65,1.3)),rng.uniform(.51,.80)))
    stretch = {"Stone": (1., 1., 1.), "Timber": (1.65, .38, .48), "Ice": (1.23, .62, .59)}[kind]
    scaled = []
    for n, d in skin:
        axis = Vector(tuple(n[i]/stretch[i] for i in range(3)))
        scaled.append((axis.normalized(), d/axis.length))
    solid(f"{kind}_{index:02d}",scaled,(.035+.015*rng.random()) * min(stretch))
dest = KIT / "C_dynamics/atoms_v0_4/procedural_clipped_shards/cleavage_library.glb"
bpy.ops.export_scene.gltf(filepath=str(dest), export_format="GLB", export_vertex_color="ACTIVE", export_tangents=True)


def bake_cleavage_field(path):
    """Sample the static, warped 3-D Voronoi F2-F1 field in rest metres.

    RGB stores unsigned distance to the two nearest sites. Alpha stores the
    two-octave bedding noise. Temperature and the advancing front stay live.
    Each slice has a replicated two-texel border for independent sampling.
    """
    import struct
    import zlib
    import numpy as np

    size, border = 128, 2
    tile = size + 2 * border
    atlas = np.empty((8 * tile, 16 * tile, 4), np.uint8)
    coordinates = np.indices((48, 48, 48), dtype=np.float32).transpose(1, 2, 3, 0) - 24
    h = np.mod(coordinates * np.array([.1031, .11369, .13787], np.float32), 1)
    h += np.sum(h * (h[..., [1, 0, 2]] + 19.19), axis=-1, keepdims=True)
    sites = np.mod((h[..., [0, 0, 1]] + h[..., [1, 2, 2]]) * h[..., [2, 1, 0]], 1)

    def site(cell):
        return sites[cell[..., 0]+24, cell[..., 1]+24, cell[..., 2]+24]

    def fbm_octave(pos):
        cell = np.floor(pos).astype(np.int32)
        f = pos-cell
        f = f*f*(3-2*f)
        out = np.zeros(f.shape[:2])
        for corner in np.ndindex(2, 2, 2):
            weight = np.prod(np.where(corner, f, 1-f), axis=-1)
            out += site(cell+corner)[..., 0]*weight
        return out

    axes = np.linspace(-1.25, 1.25, size, dtype=np.float32)
    xy = np.stack(np.meshgrid(axes, axes), axis=-1)
    for z, depth in enumerate(axes):
        pos = np.dstack((xy, np.full((size, size), depth, np.float32)))
        strata = fbm_octave(pos*3.1) + .39*fbm_octave(pos*8.3)
        q = pos*2.35 + strata[..., None]*[.93, -.85, .41] + [3.275, 3.365, 3.275]
        cell = np.floor(q).astype(np.int32)
        first = np.full((size, size), np.inf)
        second = first.copy()
        for dx, dy, dz in np.ndindex(3, 3, 3):
            neighbor = cell + (dx-1, dy-1, dz-1)
            delta = neighbor + .14 + .72*site(neighbor) - q
            squared = np.sum(delta*delta, axis=-1)
            second = np.minimum(second, np.maximum(squared, first))
            first = np.minimum(first, squared)
        distance = np.rint(255*np.clip(np.sqrt(second)-np.sqrt(first), 0, 1)).astype(np.uint8)
        bed = np.rint(strata*(255/1.39)).astype(np.uint8)
        section = np.pad(np.stack((distance, distance, distance, bed), axis=-1),
                         ((border,border), (border,border), (0,0)), mode="edge")
        x, y = (z%16)*tile, (z//16)*tile
        atlas[y:y+tile, x:x+tile] = section

    def chunk(kind, payload):
        return struct.pack(">I", len(payload))+kind+payload+struct.pack(">I", zlib.crc32(kind+payload))

    header = struct.pack(">IIBBBBB", atlas.shape[1], atlas.shape[0], 8, 6, 0, 0, 0)
    scanlines = b"".join(b"\0"+row.tobytes() for row in atlas)
    path.write_bytes(b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR", header)
                     +chunk(b"IDAT",zlib.compress(scanlines))+chunk(b"IEND", b""))


bake_cleavage_field(OUT.with_name("cleavage_field.png"))
