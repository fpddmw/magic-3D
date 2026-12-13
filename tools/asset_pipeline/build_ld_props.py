"""Build and audit hall masonry in Blender 4.5. Coordinates here are metres, Blender Z-up.

uv run --python 3.11 --with bpy==4.5.3 --with manifold3d --with scipy python tools/asset_pipeline/build_ld_props.py
Append --verify-only to audit the shipped GLBs without rebuilding or importing in Godot.
Shared 2K maps are the unmodified CC0 Rock Face 03 scan by Dario Barresi / Rico Cilliers:
https://polyhaven.com/a/rock_face_03. R/G/B in the ARM map are occlusion/roughness/metallic.
"""

import argparse
import hashlib
import json
import math
import struct
from pathlib import Path

import bpy
import bmesh
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

from build_b1_chunks import GLB, edge_uses, moments, solid, weld

# This exporter depends on the retired build_b1_chunks and the old material layout.
OUT = Path(__file__).resolve().parents[2] / ".local/legacy_art/game/art_kit/A_carriers/props"
MAPS = {
    "diff": "657add9e8a8dffaeed19bdfc58078b59",
    "nor_gl": "279b33e71ae6275cafa24e6597024c98",
    "arm": "f7999b2d14ebbea91e1a5adfb7beabc3",
}
TEXTURES = [f"textures/rock_face_03_{kind}_2k.jpg" for kind in MAPS]
BEVEL = 0.025
JOINT = 0.012


def clipped_rectangle(width, depth, clip):
    x, y = width / 2, depth / 2
    return [(-x + clip, -y), (x - clip, -y), (x, -y + clip), (x, y - clip),
            (x - clip, y), (-x + clip, y), (-x, y - clip), (-x, -y + clip)]


def shell(rings, fan_caps=False):
    count = len(rings[0])
    points = [p for ring in rings for p in ring]
    faces = [(r * count + i, r * count + (i + 1) % count,
              (r + 1) * count + (i + 1) % count, (r + 1) * count + i)
             for r in range(len(rings) - 1) for i in range(count)]
    for r in (0, len(rings) - 1):
        cap = [r * count + i for i in range(count)]
        if r == 0:
            cap.reverse()
        if fan_caps:
            center = len(points)
            points.append(np.mean(rings[r], axis=0))
            faces.extend((a, b, center) for a, b in zip(cap, cap[1:] + cap[:1]))
        else:
            faces.append(cap)
    return points, faces


def gltf_xyz(p):
    return (p[0], p[2], -p[1])


class Masonry:
    def __init__(self, name):
        self.name = name
        self.points = []
        self.tris = []
        self.phases = []
        self.sockets = {}
        self.colliders = []
        self.blocks = 0

    def piece(self, rings, bevel=BEVEL, chip=False, fan_caps=False):
        points, faces = shell(rings, fan_caps)
        bm = bmesh.new()
        verts = [bm.verts.new(p) for p in points]
        for face in faces:
            bm.faces.new([verts[i] for i in face])
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        if chip:
            # Slice off a local high corner before rounding the exposed fracture.
            angle = 1.13 + self.blocks * 2.4
            n = Vector((math.cos(angle), math.sin(angle), 0.92)).normalized()
            distance = max(v.co.dot(n) for v in bm.verts) - 0.051
            cut = bmesh.ops.bisect_plane(
                bm, geom=list(bm.verts) + list(bm.edges) + list(bm.faces),
                plane_co=n * distance, plane_no=n, clear_outer=True, dist=1e-7)
            rim = [e for e in cut["geom_cut"] if isinstance(e, bmesh.types.BMEdge) and e.is_boundary]
            bmesh.ops.holes_fill(bm, edges=rim)
            bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        if bevel:
            edges = [e for e in bm.edges if e.calc_face_angle() > math.radians(23)]
            bmesh.ops.bevel(bm, geom=edges, offset=bevel, segments=3, affect="EDGES",
                            clamp_overlap=True, profile=0.53, loop_slide=True)
        # Miters where an old chip crosses a moulding can coincide at float32 precision.
        bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=.00005)
        bmesh.ops.triangulate(bm, faces=list(bm.faces))
        assert all(e.is_manifold and e.is_contiguous for e in bm.edges), self.name
        assert bm.calc_volume(signed=True) > 0
        bm.verts.index_update()
        first = len(self.points)
        self.points.extend(tuple(v.co) for v in bm.verts)
        self.tris.extend(tuple(first + v.index for v in f.verts) for f in bm.faces)
        self.phases.extend([((self.blocks * .371) % 1, (self.blocks * .618) % 1)] * len(bm.faces))
        self.blocks += 1
        bm.free()

    def prism(self, polygon, bottom, top, **kwargs):
        self.piece([[(x, y, z) for x, y in polygon] for z in (bottom, top)], **kwargs)

    def brick(self, x, y, w, d, z0, z1, clip=.048, **kwargs):
        self.prism([(x + a, y + b) for a, b in clipped_rectangle(w, d, clip)], z0, z1, **kwargs)

    def socket(self, name, p, angle=0.0):
        self.sockets[name] = (p, angle)

    def box(self, center, size):
        self.colliders.append(("BoxShape3D", gltf_xyz(center), (size[0], size[2], size[1])))

    def hull(self, footprint, bottom, top):
        pts = [gltf_xyz((x, y, z)) for z in (bottom, top) for x, y in footprint]
        self.colliders.append(("ConvexPolygonShape3D", (0, 0, 0), pts))


def wall_run(m, length, center, across, along, count):
    # A staggered footing and stretchers carry individually dished coping stones.
    for course, (low, high, width) in enumerate(((.005, .22, .47), (.224, .48, .39), (.484, .70, .46))):
        boundaries = [0.0, *[(i + (.5 if course == 1 else 0)) * length / count
                              for i in range(0 if course == 1 else 1, count)], length]
        for i, (start, end) in enumerate(zip(boundaries, boundaries[1:])):
            if course == 2:
                # From outer drip edge across the concave, water-worn gutter to inner lip.
                profile = [(-width/2 + .026, low), (width/2 - .025, low), (width/2, low+.034),
                           (width/2, high-.022), (width/2-.031, high), (.097, high),
                           (.055, high-.019), (.012, high-.050), (-.039, high-.057),
                           (-.083, high-.039), (-.122, high-.009), (-width/2+.025, high),
                           (-width/2, high-.023), (-width/2, low+.046)]
            else:
                profile = [(-width/2, low), (width/2, low), (width/2, high), (-width/2, high)]
            rings = []
            for s in (start + JOINT/2, end - JOINT/2):
                pos = center + along * (s - length/2)
                rings.append([(pos.x + across.x*t, pos.y + across.y*t, z) for t, z in profile])
            m.piece(rings, bevel=.012 if course == 2 else .023, chip=(i + course) % 2 == 0)


def cistern_wall():
    m = Masonry("cistern_wall")
    wall_run(m, 1.24, Vector((0, 0)), Vector((1, 0)), Vector((0, 1)), 1)
    m.socket("WallIn", (0, -.62, 0))
    m.socket("WallOut", (0, .62, 0))
    m.box((0, 0, .35), (.45, 1.24, .70))
    return m


def cistern():
    m = Masonry("cistern")
    for i in range(4):
        m.brick(0, (i-1.5)*.805, 1.52, .796, .004, .155, clip=.034, bevel=.022, chip=i == 1)
    for side in (-1, 1):
        wall_run(m, 4.16, Vector((side*.995, 0)), Vector((side, 0)), Vector((0, 1)), 4)
        m.box((side*.995, 0, .35), (.45, 4.16, .70))
        wall_run(m, 1.52, Vector((0, side*1.845)), Vector((0, side)), Vector((1, 0)), 2)
        m.box((0, side*1.845, .35), (1.54, .45, .70))
    m.box((0, 0, .08), (1.56, 3.25, .15))
    m.socket("Bed", (0, 0, .155))
    m.socket("Waterline", (0, 0, .56))
    return m


def plinth():
    m = Masonry("plinth")
    m.brick(0, 0, 2.10, 2.10, 0, .192, .19, bevel=.030, chip=True)
    m.brick(0, 0, 1.97, 1.97, .196, .29, .22)
    # Carve pointed arches and a small lozenge into the face of the frieze.
    polygon = np.array(clipped_rectangle(1.84, 1.84, .195))
    rings = []
    for row in range(13):
        h = row / 12
        ring = []
        for a, b in zip(polygon, np.roll(polygon, -1, axis=0)):
            edge = b - a
            length = np.linalg.norm(edge)
            outward = np.array([edge[1], -edge[0]]) / length
            long_face = length > 1
            count = 72 if long_face else 6
            for i in range(count):
                t = i / count
                u = abs(2 * ((t * (4 if long_face else 1)) % 1) - 1)
                arch = .88 - .49*u - .12*u*u
                cut = max(0, 1-abs(h-arch)/.105) if u < .92 else 0
                jewel = max(0, 1 - abs(u/.42 + abs(h-.39)/.22 - 1)/.45)
                depth = .039 * max(cut, jewel) * math.sin(math.pi*h)
                x, y = a + edge*t - outward*depth
                ring.append((x, y, .294 + .257*h))
        rings.append(ring)
    m.piece(rings, bevel=0, fan_caps=True)
    m.brick(0, 0, 1.92, 1.92, .555, .64, .195, bevel=.022)
    m.brick(0, 0, 1.76, 1.76, .644, .795, .22, chip=True)
    m.hull(clipped_rectangle(2.10, 2.10, .19), 0, .192)
    m.hull(clipped_rectangle(1.84, 1.84, .195), .192, .640)
    m.hull(clipped_rectangle(1.76, 1.76, .22), .640, .795)
    m.socket("Foot", (0, 0, 0))
    m.socket("Seat", (0, 0, .795))
    return m


RADIUS = 5.2
ANGLE = math.pi / 16


def polar(r, a):
    return (r * math.cos(a) - RADIUS, r * math.sin(a))


def sector(inner, outer, a, b, subdivisions):
    angles = np.linspace(a, b, subdivisions + 1)
    return [polar(outer, t) for t in angles] + [polar(inner, t) for t in reversed(angles)]


def bridge_panel():
    m = Masonry("j09_bridge_panel")
    # Radial head joints are staggered across the deck and through its thickness.
    for low, high, bands in [(0, .232, [(4, 5.2, 1), (5.2, 6.4, 2)]),
                             (.236, .435, [(4, 4.25, 2), (4.25, 5.18, 3),
                                           (5.18, 6.15, 2), (6.15, 6.4, 2)])]:
        for inner, outer, count in bands:
            for i in range(count):
                lo = -ANGLE + 2*ANGLE*i/count + JOINT/(inner+outer)
                hi = -ANGLE + 2*ANGLE*(i+1)/count - JOINT/(inner+outer)
                tile = sector(inner+.004, outer-.004, lo, hi, max(2, 6//count))
                m.prism(tile, low, high, chip=i == 0)
    for i in range(4):
        lo = -ANGLE + i*ANGLE/2
        m.hull(sector(4, 6.4, lo, lo+ANGLE/2, 1), 0, .435)
    for name, a in [("DeckIn", -ANGLE), ("DeckOut", ANGLE)]:
        m.socket(name, (*polar(RADIUS, a), .435), a)
    m.socket("Bearing", (0, 0, 0))
    return m


def bridge_pier():
    m = Masonry("j09_bridge_pier")
    # Cutwaters break the current. The impost spans both wythes and seats the deck.
    for row, (w, d, low, high) in enumerate([(1.54, 1.64, 0, .24), (1.33, 1.48, .244, .58),
                                              (1.28, 1.42, .584, .93), (1.31, 1.45, .934, 1.22),
                                              (1.51, 1.57, 1.224, 1.36), (1.75, 1.66, 1.364, 1.55)]):
        footprint = [(-w/2, -d*.30), (0, -d/2), (w/2, -d*.30),
                     (w/2, d*.30), (0, d/2), (-w/2, d*.30)]
        if row in (1, 3):
            for half in (-1, 1):
                stone = [(half*x, y) for x, y in [(JOINT/2, -d/2), (w/2, -d*.30),
                                                   (w/2, d*.30), (JOINT/2, d/2)]]
                m.prism(stone, low, high, chip=half == 1)
        else:
            m.prism(footprint, low, high, chip=row % 2 == 0)
        m.hull(footprint, low, high)
    m.socket("Foot", (0, 0, 0))
    m.socket("Bearing", (0, 0, 1.55))
    return m


def unwrap_and_shade(obj, layout):
    mesh = obj.data
    stone_uv = mesh.uv_layers.new(name="StoneMetres")
    for face, phase in zip(mesh.polygons, layout.phases):
        axis = max(range(3), key=lambda i: abs(face.normal[i]))
        axis_u, axis_v = ((1, 2), (2, 0), (0, 1))[axis]
        sign = 1 if face.normal[axis] > 0 else -1
        for loop in face.loop_indices:
            p = mesh.vertices[mesh.loops[loop].vertex_index].co
            stone_uv.data[loop].uv = (sign*p[axis_u]/2.7 + phase[0], p[axis_v]/2.7 + phase[1])

    # Keep the tiled scan at its physical scale; pack a separate unique lightmap UV.
    mesh.uv_layers.new(name="Lightmap")
    mesh.uv_layers.active_index = 1
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(65), island_margin=.003)
    bpy.ops.object.mode_set(mode="OBJECT")
    mesh.uv_layers.active_index = 0
    mesh.uv_layers[0].active_render = True

    # Short cosine-weighted rays see the adjacent stones, the carved channels and
    # the underside of a lip. Bake once per vertex, independent of sky/key direction.
    tree = BVHTree.FromPolygons(layout.points, layout.tris, all_triangles=True)
    directions = []
    for i in range(32):
        r = math.sqrt((i + .5) / 32)
        azimuth = i * math.pi * (3 - math.sqrt(5))
        directions.append((r*math.cos(azimuth), r*math.sin(azimuth), math.sqrt(1-r*r)))
    cavity = mesh.color_attributes.new(name="CavityAO", type="FLOAT_COLOR", domain="POINT")
    for vert, value in zip(mesh.vertices, cavity.data):
        n = vert.normal
        u = n.orthogonal().normalized()
        v = n.cross(u)
        start = vert.co + n * .0007
        occlusion = 0.0
        for x, y, z in directions:
            hit = tree.ray_cast(start, u*x + v*y + n*z, .22)[3]
            if hit is not None:
                occlusion += 1.0 - hit / .22
        ao = 1.0 - .68 * occlusion / len(directions)
        value.color = (ao, ao, ao, 1.0)


def bind_shared_maps(path):
    # Blender embeds GLB images. Use ordinary glTF relative URIs so all five props
    # and the hall share the same three source maps, including when opened alone.
    glb = GLB(path)
    doc = glb.doc
    doc["images"] = [{"uri": uri} for uri in TEXTURES]
    doc["samplers"] = [{"magFilter": 9729, "minFilter": 9987, "wrapS": 10497, "wrapT": 10497}]
    doc["textures"] = [{"source": i, "sampler": 0} for i in range(3)]
    mat = doc["materials"][0]
    mat["pbrMetallicRoughness"] = {
        "baseColorTexture": {"index": 0}, "baseColorFactor": [.67, .85, 1, 1],
        "metallicRoughnessTexture": {"index": 2}, "metallicFactor": 0, "roughnessFactor": .92}
    mat["normalTexture"] = {"index": 1, "scale": .44}
    mat["occlusionTexture"] = {"index": 2, "strength": .85}
    header = json.dumps(doc, separators=(",", ":")).encode()
    header += b" " * (-len(header) % 4)
    path.write_bytes(struct.pack("<4sII", b"glTF", 2, 28+len(header)+len(glb.blob))
                     + struct.pack("<I4s", len(header), b"JSON") + header
                     + struct.pack("<I4s", len(glb.blob), b"BIN\0") + glb.blob)


def numbers(values):
    return ", ".join(format(float(x), ".7g") for x in values)


def scene(layout):
    name = layout.name
    lines = [f'[gd_scene load_steps={2+len(layout.colliders)} format=3]', '',
             f'[ext_resource type="PackedScene" path="res://art_kit/A_carriers/props/{name}.glb" id="art"]', '']
    for idx, (kind, _, data) in enumerate(layout.colliders):
        lines.append(f'[sub_resource type="{kind}" id="shape{idx}"]')
        if kind == "BoxShape3D":
            lines.append(f'size = Vector3({numbers(data)})')
        else:
            lines.extend(['margin = 0.002', f'points = PackedVector3Array({numbers(np.ravel(data))})'])
        lines.append('')
    lines += [f'[node name="{name}" type="Node3D"]', '',
              '[node name="Visual" parent="." instance=ExtResource("art")]', '',
              '[node name="MasonryBody" type="StaticBody3D" parent="."]', '']
    for idx, (_, center, _) in enumerate(layout.colliders):
        lines += [f'[node name="Stone{idx}" type="CollisionShape3D" parent="MasonryBody"]',
                  f'position = Vector3({numbers(center)})', f'shape = SubResource("shape{idx}")', '']
    return "\n".join(lines)


def build(layout):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    name = layout.name
    mesh_name = "".join(s.title() for s in name.split("_")) + "Stonework"
    mesh = bpy.data.meshes.new(mesh_name)
    mesh.from_pydata(layout.points, [], layout.tris)
    mesh.update()
    assert not mesh.validate(), name
    obj = bpy.data.objects.new(mesh_name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    mesh.materials.append(bpy.data.materials.new("HewnStone"))
    unwrap_and_shade(obj, layout)
    root = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(root)
    obj.parent = root
    for label, (p, angle) in layout.sockets.items():
        socket = bpy.data.objects.new(label, None)
        bpy.context.collection.objects.link(socket)
        socket.parent = root
        socket.location = p
        socket.rotation_euler.z = angle

    path = OUT / (name+".glb")
    result = bpy.ops.export_scene.gltf(
        filepath=str(path), export_format="GLB", export_yup=True, export_animations=False,
        export_texcoords=True, export_normals=True, export_tangents=True, export_vertex_color="ACTIVE")
    assert result == {"FINISHED"}
    bind_shared_maps(path)
    (OUT / (name+".tscn")).write_text(scene(layout))


def verify(layout):
    name = layout.name
    glb = GLB(OUT / (name+".glb"))
    nodes = {n["name"]: n for n in glb.doc["nodes"]}
    assert [i["uri"] for i in glb.doc["images"]] == TEXTURES
    mat = glb.doc["materials"][0]
    assert mat["pbrMetallicRoughness"]["baseColorTexture"]["index"] == 0
    assert mat["normalTexture"]["index"] == 1 and mat["occlusionTexture"]["index"] == 2
    assert len(glb.doc["meshes"]) == 1 and len(glb.doc["meshes"][0]["primitives"]) == 1
    prim = glb.doc["meshes"][0]["primitives"][0]
    attr = {k: glb.array(v) for k, v in prim["attributes"].items()}
    indices = glb.array(prim["indices"]).ravel().astype(int).reshape(-1, 3)
    xyz = attr["POSITION"].astype(float)
    assert max(indices.flat) < len(xyz)
    assert all(np.isfinite(a).all() and len(a) == len(xyz) for a in attr.values())
    for key in ("TEXCOORD_0", "TEXCOORD_1"):
        uv = attr[key].astype(float)[indices]
        a, b = uv[:, 1]-uv[:, 0], uv[:, 2]-uv[:, 0]
        areas = abs(a[:, 0]*b[:, 1] - a[:, 1]*b[:, 0])
        assert areas.min() > 1e-14, (name, key, areas.min())
    assert np.all((attr["TEXCOORD_1"] >= -1e-6) & (attr["TEXCOORD_1"] <= 1.000001))
    for key in ("NORMAL", "TANGENT"):
        assert np.allclose(np.linalg.norm(attr[key][:, :3], axis=1), 1, atol=2e-4), (name, key)
    ao = attr["COLOR_0"][:, :3].astype(float)
    if np.issubdtype(attr["COLOR_0"].dtype, np.integer):
        ao /= np.iinfo(attr["COLOR_0"].dtype).max
    assert np.allclose(ao, ao[:, :1])
    assert .30 < ao.min() < .85 and .99 < ao.max() <= 1.0
    # Weld only UV/normal splits in the file, never gaps between adjacent stones.
    pts, tris = weld(xyz, indices)
    edges = edge_uses(tris)
    assert all(len(v) == 2 and v[0][1] != v[1][1] for v in edges.values()), name
    a, b, c = pts[tris].transpose(1, 0, 2)
    assert np.min(np.linalg.norm(np.cross(b-a, c-a), axis=1)) > 1e-13, name
    volume, _ = moments(pts, tris)
    parts = solid(pts, tris).decompose()
    assert len(parts) == layout.blocks and all(p.genus() == 0 and p.volume() > 0 for p in parts)
    for label, (p, angle) in layout.sockets.items():
        socket = nodes[label]
        assert np.allclose(socket.get("translation", [0]*3), gltf_xyz(p))
        assert np.allclose(socket.get("rotation", [0, 0, 0, 1]), [0, math.sin(angle/2), 0, math.cos(angle/2)])
    assert (OUT / (name+".tscn")).read_text() == scene(layout)
    print(f"{name}: {len(parts)} closed stones, {len(tris)} triangles, {volume:.3f} m³, "
          f"2 UV sets, vertex AO {ao.min():.2f}–{ao.max():.2f}, {len(layout.colliders)} collision shapes",
          flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--verify-only", action="store_true")
    args = parser.parse_args()
    assert bpy.app.version[:2] == (4, 5), bpy.app.version
    for uri, checksum in zip(TEXTURES, MAPS.values()):
        assert hashlib.md5((OUT / uri).read_bytes()).hexdigest() == checksum, uri
    for design in (cistern, cistern_wall, plinth, bridge_panel, bridge_pier):
        asset = design()
        if not args.verify_only:
            build(asset)
        verify(asset)
