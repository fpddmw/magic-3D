"""Build C3 assets from the signed clay meshes and orthographic paintings.

Run with .local/char3d/venv/bin/python. The geometry, skin and ray bakes run
inside the installed Blender. Temporary rasters and ray caches stay in scratch.
"""
import argparse
import hashlib
import json
import math
from pathlib import Path
import struct
import subprocess
import sys
import tempfile

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
ASSETS = ROOT / "game/assets/models/characters"
TEXTURES = ASSETS / "textures"
VIEWS = ROOT / "game/assets/character_concepts/views"
EVIDENCE = ROOT / "docs/art_assets/evidence/character_rig"
BLENDER = ROOT / ".local/blender/Blender.app/Contents/MacOS/Blender"
GODOT = ROOT / ".local/godot/Godot.app/Contents/MacOS/Godot"
MODELS = {
    "mage": ("mage_body", 1.80, 9100, "mage"),
    "stone_knight": ("stone_knight_body", 2.20, 9800, "knight"),
    "mage_staff": ("mage_staff", 1.75, 1800, "mage_staff"),
    "stone_greatsword": ("stone_greatsword", 1.65, 2100, "knight_sword"),
}


def select(obj, *others):
    import bpy
    bpy.ops.object.select_all(action="DESELECT")
    for other in (obj, *others):
        other.select_set(True)
    bpy.context.view_layer.objects.active = obj


def coordinates(mesh):
    points = np.empty(len(mesh.vertices) * 3, np.float32)
    mesh.vertices.foreach_get("co", points)
    return points.reshape(-1, 3)


def keep_main(mesh):
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(mesh)
    # Face connectivity cannot bridge a zero-area flap that merely shares a vertex
    # or non-manifold edge with the sculpt. The knight has five such satellites.
    remaining = set(bm.faces)
    components = []
    while remaining:
        group = [remaining.pop()]
        for face in group:
            for edge in face.edges:
                adjacent = edge.link_faces
                if len(adjacent) != 2:
                    continue
                other = adjacent[1] if adjacent[0] == face else adjacent[0]
                if other in remaining:
                    remaining.remove(other)
                    group.append(other)
        components.append(group)
    components.sort(key=len, reverse=True)
    counts = [len(c) for c in components]
    bmesh.ops.delete(bm, geom=[f for c in components[1:] for f in c], context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=1e-7)
    boundary = [e for e in bm.edges if e.is_boundary]
    if boundary:
        bmesh.ops.holes_fill(bm, edges=boundary, sides=12)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.to_mesh(mesh)
    bm.free()
    return counts


def cross_section_rig(points, height, knight):
    """Pair mirrored joints using a bounded percentile of actual horizontal slices."""
    p = points / height
    x = np.abs(p[:, 0])

    def center(z, x_min, x_max):
        section = p[(np.abs(p[:, 2] - z) < .012) & (x >= x_min) & (x <= x_max)]
        assert len(section) > 4, (z, x_min, x_max)
        xy = np.column_stack((np.abs(section[:, 0]), section[:, 1]))
        return np.r_[np.percentile(xy, [10, 90], axis=0).mean(0), z] * height

    def mid(z, width):
        v = center(z, 0, width)
        v[0] = 0
        return v
    positions = dict(Root=np.zeros(3), Hips=mid(.475, .10), Spine=mid(.56, .09),
                     Chest=mid(.66, .10), UpperChest=mid(.755, .10), Neck=mid(.835, .06),
                     Head=mid(.875, .05))
    parents = dict(zip(list(positions)[1:], list(positions)[:-1]))
    chain = {
        "Shoulder": (.78, .045, .105),
        "UpperArm": (.765, .125, .255) if knight else (.748, .092, .185),
        "LowerArm": (.584, .17, .35) if knight else (.643, .145, .285),
        "Hand": (.454, .25, .39) if knight else (.545, .27, .335),
        "Palm": (.406, .255, .382) if knight else (.507, .275, .35),
        "UpperLeg": (.468, .045, .13) if knight else (.468, .035, .11),
        "LowerLeg": (.247, .038, .164) if knight else (.247, .039, .112),
        "Foot": (.088, .04, .17) if knight else (.084, .033, .135),
    }
    paired = {key: center(*args) for key, args in chain.items()}
    ankle = paired["Foot"] / height
    foot = p[(p[:, 2] < .053) & (np.abs(x-ankle[0]) < .05)]
    paired["Toes"] = np.array([ankle[0], np.percentile(foot[:, 1], 84), .038])*height
    links = {"Shoulder": "UpperChest", "UpperArm": "Shoulder", "LowerArm": "UpperArm", "Hand": "LowerArm",
             "UpperLeg": "Hips", "LowerLeg": "UpperLeg", "Foot": "LowerLeg", "Toes": "Foot"}
    ends = {}
    for side, sign in [("Left", -1), ("Right", 1)]:
        mirror = np.array([sign, 1, 1])
        for joint, parent in links.items():
            positions[side+joint] = paired[joint]*mirror
            parents[side+joint] = parent if parent in ("UpperChest", "Hips") else side+parent
        ends[side+"Hand"] = (paired["Palm"]*2-paired["Hand"])*mirror
        ends[side+"Toes"] = positions[side+"Toes"] + np.array([0, .035, 0])*height
    for name in positions:
        children = [c for c, par in parents.items() if par == name]
        if children:
            ends[name] = positions[children[0]]
    ends["Root"] = np.array([0., 0., .10])*height
    ends["Head"] = positions["Head"] + np.array([0, 0, .115])*height
    sockets = {"StaffSocket": ("RightHand", paired["Palm"]),
               "CloakAnchor": ("UpperChest", positions["UpperChest"] + np.array([0, -.072, .005])*height)}
    return positions, ends, parents, sockets


def skin(low, high_points, height, knight, stats):
    import bpy
    from mathutils import Vector
    positions, ends, parents, sockets = cross_section_rig(high_points, height, knight)
    arm = bpy.data.armatures.new("Humanoid23")
    rig = bpy.data.objects.new("Humanoid", arm)
    bpy.context.collection.objects.link(rig)
    select(rig)
    bpy.ops.object.mode_set(mode="EDIT")
    for name, head in positions.items():
        bone = arm.edit_bones.new(name)
        bone.head, bone.tail = Vector(head), Vector(ends[name])
        if name in parents:
            bone.parent = arm.edit_bones[parents[name]]
        bone.use_deform = name != "Root"
    bpy.ops.object.mode_set(mode="OBJECT")
    select(rig, low)
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")
    bones = [n for n in positions if n != "Root"]
    vertices = coordinates(low.data)
    heat = np.zeros((len(vertices), len(bones)))
    groups = [low.vertex_groups.get(n) or low.vertex_groups.new(name=n) for n in bones]
    index = {g.index: i for i, g in enumerate(groups)}
    for v in low.data.vertices:
        for g in v.groups:
            if g.group in index:
                heat[v.index, index[g.group]] = g.weight
    total = heat.sum(1)
    weights = heat / np.maximum(total[:, None], 1e-12)
    # Nearest physical bone segment supplies empty heat-solver vertices.
    distances = []
    for name in bones:
        start = positions[name]
        segment = ends[name]-start
        t = np.clip(np.einsum("ij,j->i", vertices-start, segment)/segment.dot(segment), 0, 1)
        distances.append(np.linalg.norm(vertices-start-t[:, None]*segment, axis=1))
    dist = np.column_stack(distances)
    empty = total < 1e-8
    weights[empty] = np.eye(len(bones))[dist[empty].argmin(1)]
    # Spread the cloth laterally across hips and thighs. Boots retain the heat bind.
    if not knight:
        x, y, z = (vertices/height).T
        hem = np.clip((z-.105)/.075, 0, 1)*np.clip((.51-z)/.09, 0, 1)
        exterior = np.clip((np.sqrt((x/.12)**2+((y+.006)/.10)**2)-.56)/.33, 0, 1)
        mix = (.88*hem*exterior)[:, None]
        cloth = np.zeros_like(weights)
        hips = np.clip(.26+(z-.2)*1.4, .24, .72)
        right = np.clip(.5+x/.19, 0, 1)
        cloth[:, bones.index("Hips")] = hips
        cloth[:, bones.index("LeftUpperLeg")] = (1-hips)*(1-right)
        cloth[:, bones.index("RightUpperLeg")] = (1-hips)*right
        weights = weights*(1-mix)+cloth*mix
    # Mesh adjacency, never spatial neighbours across an armpit or slit.
    edge = np.array([e.vertices[:] for e in low.data.edges])
    start, end = np.r_[edge[:, 0], edge[:, 1]], np.r_[edge[:, 1], edge[:, 0]]
    degree = np.bincount(start, minlength=len(vertices))
    for _ in range(3):
        averaged = np.zeros_like(weights)
        np.add.at(averaged, start, weights[end])
        weights = .63*weights + .37*averaged/np.maximum(degree[:, None], 1)
    best = np.argsort(weights, axis=1)[:, -4:]
    values = np.take_along_axis(weights, best, axis=1)
    values[values < .001] = 0
    values /= values.sum(1)[:, None]
    low.vertex_groups.clear()
    groups = [low.vertex_groups.new(name=n) for n in bones]
    for i, (indices, row) in enumerate(zip(best, values)):
        for j, value in zip(indices, row):
            if value:
                groups[j].add([i], float(value), "REPLACE")
    assert np.isfinite(values).all() and np.allclose(values.sum(1), 1)
    stats["binding"] = dict(heat_nonempty=int((~empty).sum()), nearest_filled=int(empty.sum()),
                            max_influences=int((values > 0).sum(1).max()),
                            weight_sum_max_error=float(abs(values.sum(1)-1).max()),
                            joints_blender_m={k: v.tolist() for k, v in positions.items()})
    return rig, sockets


def baked_image(low, high, path, size, normal):
    import bpy
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 1 if normal else 4
    mat = low.data.materials[0]
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    tex = nodes.new("ShaderNodeTexImage")
    img = bpy.data.images.new(path.stem, size, size, alpha=False, is_data=True)
    tex.image = img
    nodes.active = tex
    if normal:
        select(low, high)
        result = bpy.ops.object.bake(type="NORMAL", normal_space="TANGENT", use_selected_to_active=True,
                                     cage_extrusion=low.dimensions.z*.009, max_ray_distance=low.dimensions.z*.023,
                                     margin=12, margin_type="EXTEND")
    else:
        high.hide_render = True
        select(low)
        ao = nodes.new("ShaderNodeAmbientOcclusion")
        ao.samples = 12
        ao.inputs["Distance"].default_value = low.dimensions.z*.085
        emit = nodes.new("ShaderNodeEmission")
        links.new(ao.outputs["Color"], emit.inputs[0])
        links.new(emit.outputs[0], nodes.get("Material Output").inputs["Surface"])
        result = bpy.ops.object.bake(type="EMIT", use_selected_to_active=False, margin=12, margin_type="EXTEND")
    assert result == {"FINISHED"}
    img.filepath_raw, img.file_format = str(path), "PNG"
    img.save()


def glb_read(path):
    data = path.read_bytes()
    size = struct.unpack_from("<I", data, 12)[0]
    return json.loads(data[20:20+size]), data[20+size:]


def write_glb(path, doc, binary):
    payload = json.dumps(doc, separators=(",", ":")).encode()
    payload += b" "*(-len(payload) % 4)
    path.write_bytes(struct.pack("<4sIII4s", b"glTF", 2, 20+len(payload) +
                     len(binary), len(payload), b"JSON")+payload+binary)


def gltf_local(node):
    from mathutils import Matrix, Quaternion, Vector
    if "matrix" in node:
        return Matrix(np.array(node["matrix"]).reshape(4, 4).T.tolist())
    q = node.get("rotation", [0, 0, 0, 1])
    return Matrix.LocRotScale(Vector(node.get("translation", [0]*3)), Quaternion([q[3], *q[:3]]),
                              Vector(node.get("scale", [1]*3)))


def grip_marker(doc):
    if not any(n.get("name") == "Grip" for n in doc["nodes"]):
        mesh = next(n for n in doc["nodes"] if "mesh" in n)
        mesh.setdefault("children", []).append(len(doc["nodes"]))
        doc["nodes"].append({"name": "Grip", "translation": [0, 0, 0]})


def grip_sections(points, faces, levels):
    """Intersect actual prop triangles with planes normal to the handle."""
    edges = np.unique(np.sort(faces[:, [0, 1, 1, 2, 2, 0]].reshape(-1, 2), axis=1), axis=0)
    a, b = points[edges].transpose(1, 0, 2)
    sections = []
    for h in levels:
        mask = (a[:, 1] - h) * (b[:, 1] - h) < 0
        t = (h - a[mask, 1]) / (b[mask, 1] - a[mask, 1])
        ring = (a[mask] + t[:, None] * (b[mask] - a[mask]))[:, [0, 2]]
        sections.append((0.5 * (ring.min(0) + ring.max(0)), 0.5 * np.ptp(ring, axis=0)))
    return np.asarray(sections)


def fit_handle(doc, raw, knight):
    prim = doc["meshes"][0]["primitives"][0]
    attr = prim["attributes"]
    pts = accessor(doc, raw, attr["POSITION"])
    faces = accessor(doc, raw, prim["indices"]).reshape(-1, 3)
    levels = np.linspace(-0.0851, 0.0851, 19) + 1.0e-5
    section = grip_sections(pts, faces, levels)
    end = 0.12 if knight else 0.24
    y = pts[:, 1].copy()
    fade = np.clip((end - abs(y)) / (end - 0.072), 0, 1)
    fade = (fade * fade * (3 - 2 * fade))[:, None]
    target = np.array([0.027, 0.025]) if knight else np.array([0.0185, 0.018])
    gain = np.stack([np.interp(y, levels, target[k] / section[:, 1, k]) for k in range(2)], axis=1)
    ctr = np.stack([np.interp(y, levels, section[:, 0, k]) for k in range(2)], axis=1)
    old = pts[:, [0, 2]].copy()
    pts[:, [0, 2]] += fade * ((old - ctr) * gain - old)
    normals = accessor(doc, raw, attr["NORMAL"])
    tangents = accessor(doc, raw, attr["TANGENT"])
    normals[:, [0, 2]] /= 1 + fade * (gain - 1)
    normals[:] /= np.linalg.norm(normals, axis=1)[:, None]
    tangents[:, :3] -= normals * np.sum(tangents[:, :3] * normals, axis=1)[:, None]
    tangents[:, :3] /= np.linalg.norm(tangents[:, :3], axis=1)[:, None]
    repair_corner_frames(pts, faces, normals, tangents)
    return grip_sections(pts, faces, [-0.03501, 0.00001, 0.03501])


def repair_corner_frames(pts, faces, normals, tangents):
    """Keep smooth normals in the outward hemisphere of all adjacent faces."""
    tri = pts[faces]
    outward = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])
    outward /= np.linalg.norm(outward, axis=1)[:, None]
    for vertex in np.unique(faces[np.einsum("nvc,nc->nv", normals[faces], outward) < 0.015]):
        neighbours = outward[(faces == vertex).any(1)]
        n = normals[vertex].copy()
        for _ in range(96):
            ds = neighbours @ n
            if ds.min() >= 0.01:
                break
            n += neighbours[ds.argmin()] * (0.02 - ds.min())
            n /= np.linalg.norm(n)
        normals[vertex] = n
        t = tangents[vertex, :3]
        t -= n * (t @ n)
        t /= np.linalg.norm(t)


def pack_accessors(doc, raw, replacements):
    """Repack tightly aligned buffers, preserving the inverse binds and all node IDs."""
    data = bytearray()
    views = []
    for i, spec in enumerate(doc["accessors"]):
        source = accessor(doc, raw, i)
        arr = np.ascontiguousarray(replacements.get(i, source), dtype=source.dtype)
        data += bytes(-len(data) % 4)
        old = doc["bufferViews"][spec["bufferView"]]
        views.append(
            {
                "buffer": 0,
                "byteOffset": len(data),
                "byteLength": arr.nbytes,
                **({"target": old["target"]} if "target" in old else {}),
            }
        )
        spec.update(bufferView=i, byteOffset=0, count=len(arr))
        if "min" in spec:
            spec["min"], spec["max"] = arr.min(0).tolist(), arr.max(0).tolist()
        data.extend(arr.tobytes())
    data += bytes(-len(data) % 4)
    doc["bufferViews"] = views
    doc["buffers"][0]["byteLength"] = len(data)
    return struct.pack("<I4s", len(data), b"BIN\0") + data


def sculpt_surface(p, aperture, knight):
    """Signed distance to the palm, phalanges and opposed thumb in grip coordinates."""
    x, y, z = p.T

    def pad(center, radii, power=2.4):
        return (np.sum(np.abs((p - center) / radii) ** power, axis=1) ** (1 / power) - 1) * min(radii)

    def fuse(a, b, width):
        return np.minimum(a, b) - np.maximum(width - abs(a - b), 0) ** 2 / (4 * width)

    def sweep(path, radii, width):
        field = np.full(len(p), 1.0)
        for a, b, ra, rb in zip(path, path[1:], radii, radii[1:]):
            a, b = np.array(a), np.array(b)
            v = b - a
            t = np.clip(((p - a) @ v) / (v @ v), 0, 1)
            d = np.linalg.norm(p - a - t[:, None] * v, axis=1) - (ra + t * (rb - ra))
            field = fuse(field, d, width)
        return field

    # Heel, metacarpals and thenar eminence. A real thumb web bridges the index base.
    field = pad((-0.011, -0.077, 0), (0.034, 0.043, 0.038))
    field = fuse(field, pad((-0.021, -0.033, -0.003), (0.025, 0.045, 0.042)), 0.009)
    field = fuse(field, pad((-0.026, 0.001, -0.004), (0.019, 0.036, 0.042)), 0.009)
    field = fuse(field, pad((0.004, -0.039, 0.021), (0.024, 0.032, 0.024)), 0.006)
    # Rolled glove binding or stone vambrace, with a raised dorsal palm plate.
    cuff_center = (-0.011, -0.082, 0)
    cuff = pad(cuff_center, (0.037 if knight else 0.035, 0.009, 0.041), 3.1)
    field = fuse(field, cuff, 0.0018)
    if knight:
        field = fuse(field, pad((-0.032, -0.017, -0.002), (0.017, 0.035, 0.039), 3.8), 0.0028)
    for k, (height, r) in enumerate(((0.031, 0.0117), (0.010, 0.0121), (-0.011, 0.0117), (-0.031, 0.0102))):
        # The proximal knuckle is broad, the middle joint turns the corner,
        # and the distal pad tapers back into the palm.
        aa = np.radians([157, 109, 74, 41, 9, -28, -62, -98 + k * 7])
        radii = np.array([1.27, 1.17, 1.03, 1.12, 0.97, 0.92, 0.86, 0.70]) * r
        path = np.column_stack(
            (
                (aperture[0] + radii - 0.0014) * np.cos(aa),
                (aperture[1] + radii - 0.0014) * np.sin(aa),
                height + np.array([0, 0.001, 0.002, 0.001, 0, -0.001, -0.002, -0.003]),
            )
        )
        field = fuse(field, sweep(path, radii, 0.0014), 0.0026)
        if knight:
            # Individual raised lames overlap the finger padding at the MCP/PIP.
            for idx in (1, 3, 5):
                bump = path[idx].copy()
                bump[:2] += np.array([np.cos(aa[idx]), np.sin(aa[idx])]) * 0.0034
                field = fuse(field, pad(bump, (r * 1.13, r * 1.13, r * 0.90), 3.9), 0.001)
    path = [
        (-0.017, -0.055, 0.026),
        (0.005, -0.040, 0.038),
        (0.026, -0.024, 0.040),
        (0.038, -0.009, 0.032),
        (0.041, 0.009, 0.019),
        (0.033, 0.021, 0.009),
    ]
    field = fuse(field, sweep(path, [0.017, 0.016, 0.0145, 0.0135, 0.0125, 0.010], 0.002), 0.0045)
    # Signed-distance clipping exposes a coherent pressure surface around the shaft.
    bore = (np.hypot(x / aperture[0], y / aperture[1]) - 1) * min(aperture)
    return np.maximum(field, -bore)


def build_fist(doc, raw, name, section, tex_source):
    import bpy, bmesh, cv2
    from mathutils import Matrix
    from PIL import Image
    from scipy.ndimage import distance_transform_edt
    from scipy.spatial.transform import Rotation
    from skimage.measure import marching_cubes

    knight = name == "stone_knight"
    size = 1.52 if knight else 1.0
    center = np.array([0.012, 0.161, 0]) if knight else np.array([0.005, 0.109, 0])
    # Socket x maps to hand-local y; socket z maps to negative hand-local x.
    aperture = (section[:, 1].mean(0)[::-1] - 0.0012) / size
    nodes = doc["nodes"]
    parents = {c: i for i, n in enumerate(nodes) for c in n.get("children", [])}

    def world(i):
        return (world(parents[i]) if i in parents else Matrix.Identity(4)) @ gltf_local(nodes[i])

    joints = doc["skins"][0]["joints"]
    hand = next(i for i in joints if nodes[i]["name"] == "RightHand")
    matrix = np.array(world(hand))
    basis = matrix[:3, :3]
    primitive = doc["meshes"][0]["primitives"][0]
    indices = primitive["indices"]
    attr = primitive["attributes"]
    arrays = {k: accessor(doc, raw, v).copy() for k, v in attr.items()}
    f = accessor(doc, raw, indices).reshape(-1, 3)
    pts = arrays["POSITION"]
    loc = (pts - matrix[:3, 3]) @ basis
    weights = (arrays["WEIGHTS_0"] * (arrays["JOINTS_0"] == joints.index(hand))).sum(1)
    old = f[~((loc[f, 1] > 0) & (weights[f] > 0.28)).any(1)]
    _, unique, ids = np.unique(pts, axis=0, return_index=True, return_inverse=True)
    edges, counts = np.unique(
        np.sort(ids[old][:, [0, 1, 1, 2, 2, 0]].reshape(-1, 2), axis=1), axis=0, return_counts=True
    )
    seam = unique[np.unique(edges[counts == 1])]
    seam = seam[np.linalg.norm(loc[seam], axis=1) < 0.25]
    # Flatten the buried attachment edge into a proper wrist opening, so the
    # old triangulated mitten cannot leave teeth projecting out of the cuff.
    boundary = np.isin(ids, ids[seam])
    mid = np.mean(loc[seam][:, [0, 2]], axis=0)
    loc[boundary, 1] = 0.001 if not knight else 0.003
    loc[np.ix_(boundary, [0, 2])] = mid + (loc[np.ix_(boundary, [0, 2])] - mid) * (0.87 if knight else 0.82)
    pts[boundary] = loc[boundary] @ basis.T + matrix[:3, 3]
    changed = pts[old]
    fn = np.cross(changed[:, 1] - changed[:, 0], changed[:, 2] - changed[:, 0])
    fn /= np.linalg.norm(fn, axis=1)[:, None]
    original_normal = arrays["NORMAL"]
    bad_tri = np.einsum("nvc,nc->nv", original_normal[old], fn) < 0.02
    for orig in np.unique(old[bad_tri]):
        ns = fn[(old == orig).any(1)]
        n = original_normal[orig].copy()
        for _ in range(100):
            scores = ns @ n
            if scores.min() > 0.01:
                break
            n += ns[scores.argmin()] * (0.03 - scores.min())
            n /= np.linalg.norm(n)
        original_normal[orig] = n
    pitch = 0.0020
    lo = np.array([-0.052, -0.124, -0.061])
    grid = np.mgrid[:57, :87, :64].reshape(3, -1).T * pitch + lo
    field = sculpt_surface(grid, aperture, knight).reshape(57, 87, 64)
    v, tri, _, _ = marching_cubes(field, 0, spacing=[pitch] * 3, gradient_direction="ascent")
    v = (v + lo) * size + center
    mesh = bpy.data.meshes.new("Sculpted grip")
    mesh.from_pydata(v.tolist(), [], tri.tolist())
    mesh.update()
    obj = bpy.data.objects.new(name + "_fist", mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    bm.from_mesh(mesh)
    cut = 0.011 * size
    bmesh.ops.bisect_plane(
        bm,
        geom=list(bm.verts) + list(bm.edges) + list(bm.faces),
        dist=1e-7,
        plane_co=(0, cut, 0),
        plane_no=(0, 1, 0),
        clear_inner=True,
    )
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.to_mesh(mesh)
    bm.free()
    select(obj)
    modifier = obj.modifiers.new("Retain knuckles and contact pads", "DECIMATE")
    modifier.ratio = min(1.0, (570 if knight else 1000) / len(mesh.polygons))
    bpy.ops.object.modifier_apply(modifier=modifier.name)
    mesh = obj.data
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=0.00004)
    bmesh.ops.dissolve_degenerate(bm, edges=list(bm.edges), dist=0.000005)
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()
    v = coordinates(mesh).astype(float)
    faces = [tuple(p.vertices) for p in mesh.polygons]
    ed, ec = np.unique(
        np.sort(np.asarray(faces)[:, [0, 1, 1, 2, 2, 0]].reshape(-1, 2), axis=1), axis=0, return_counts=True
    )
    edge = ed[ec == 1]

    def cycle(ed):
        adj = {}
        for a, b in ed:
            adj.setdefault(a, []).append(b)
            adj.setdefault(b, []).append(a)
        first = min(adj)
        out = [first]
        while len(out) < len(adj):
            out.append(next(i for i in adj[out[-1]] if i not in out))
        assert first in adj[out[-1]]
        return np.array(out)

    inner = cycle(edge)
    outer = cycle(unique[edges[(counts == 1) & np.isin(unique[edges[:, 0]], seam)]])
    # Zipper the actual, irregular sleeve rim to the fresh wrist section.
    if (
        np.cross(v[inner] - v[inner].mean(0), np.roll(v[inner], -1, axis=0) - v[inner].mean(0))[:, 1].sum()
        < 0
    ):
        inner = inner[::-1]
    if (
        np.cross(loc[outer] - loc[outer].mean(0), np.roll(loc[outer], -1, axis=0) - loc[outer].mean(0))[
            :, 1
        ].sum()
        < 0
    ):
        outer = outer[::-1]
    outer = np.roll(outer, -np.argmin(np.linalg.norm(loc[outer] - v[inner[0]], axis=1)))
    end = len(v)
    v = np.concatenate([v, loc[outer]])

    def fractions(r):
        lengths = np.linalg.norm(np.roll(r, -1, axis=0) - r, axis=1)
        return np.r_[0, np.cumsum(lengths) / lengths.sum()]

    a = fractions(v[inner])
    b = fractions(loc[outer])
    i = j = 0
    while i < len(inner) or j < len(outer):
        I = inner[i % len(inner)]
        J = end + j % len(outer)
        if j == len(outer) or (i < len(inner) and a[i + 1] <= b[j + 1]):
            faces.append((I, J, inner[(i + 1) % len(inner)]))
            i += 1
        else:
            faces.append((I, J, end + (j + 1) % len(outer)))
            j += 1
    mesh = bpy.data.meshes.new("Welded hand")
    mesh.from_pydata(v.tolist(), [], faces)
    obj.data = mesh
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.to_mesh(mesh)
    bm.free()
    for poly in mesh.polygons:
        poly.use_smooth = True
    select(obj)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(58), island_margin=0.012)
    bpy.ops.object.mode_set(mode="OBJECT")
    isolate_uv_folds(obj, 0.19 * size)
    mesh.calc_loop_triangles()
    mesh.calc_tangents()
    loops = np.array([list(t.loops) for t in mesh.loop_triangles])
    vi = np.array([l.vertex_index for l in mesh.loops])
    uv = np.array([a.uv[:] for a in mesh.uv_layers.active.data])
    uv[:, 1] = 1 - uv[:, 1]
    normals = np.array([s.vector[:] for s in mesh.corner_normals])
    tang = np.array([l.tangent[:] for l in mesh.loops])
    sign = -np.array([l.bitangent_sign for l in mesh.loops])
    point = v[vi] @ basis.T + matrix[:3, 3]
    ring = vi >= end
    point[ring] = pts[outer[vi[ring] - end]]
    # Seam vertices share physical positions, weights and shading with the original sleeve.
    normals[ring] = arrays["NORMAL"][outer[vi[ring] - end]] @ basis
    shade = normals @ basis.T
    tri_xyz = point[loops]
    face = np.cross(tri_xyz[:, 1] - tri_xyz[:, 0], tri_xyz[:, 2] - tri_xyz[:, 0])
    face /= np.linalg.norm(face, axis=1)[:, None]
    invalid = np.einsum("nvc,nc->nv", shade[loops], face) < 0.025
    rows, cols = np.where(invalid)
    shade[loops[rows, cols]] = face[rows]
    tang = tang @ basis.T
    tang -= shade * np.sum(shade * tang, axis=1)[:, None]
    bad = np.linalg.norm(tang, axis=1) < 1e-8
    tang[bad] = np.cross(shade[bad], np.eye(3)[np.argmin(abs(shade[bad]), axis=1)])
    tang /= np.linalg.norm(tang, axis=1)[:, None]
    skin = np.zeros((len(vi), 4), np.uint16)
    w = np.zeros((len(vi), 4))
    skin[:, 0] = joints.index(hand)
    w[:, 0] = 1
    skin[ring] = arrays["JOINTS_0"][outer[vi[ring] - end]]
    w[ring] = arrays["WEIGHTS_0"][outer[vi[ring] - end]]
    # Reserve an actually unused square of the old atlas, keeping all old texels at native density.
    atlas = 2048
    occupied = np.zeros((atlas, atlas), np.uint8)
    for chart in np.rint(arrays["TEXCOORD_0"][old] * (atlas - 1)).astype("int32"):
        cv2.fillConvexPoly(occupied, chart, 1)
    occupied[[0, -1]] = 1
    occupied[:, [0, -1]] = 1
    # Distribute hand charts over the real free space in the signed 2K atlas.
    # Leave the original painting, projection and texel density intact.
    free = (occupied.reshape(512, 4, 512, 4).max(axis=(1, 3)) == 0).astype(np.uint8)
    free = cv2.erode(free, np.ones((3, 3), np.uint8), borderType=cv2.BORDER_CONSTANT, borderValue=0)

    def reserve(w, h):
        w, h = math.ceil(w / 4), math.ceil(h / 4)
        available = cv2.erode(
            free, np.ones((h, w), np.uint8), anchor=(0, 0), borderType=cv2.BORDER_CONSTANT, borderValue=0
        )
        ys, xs = np.where(available)
        if not len(xs):
            raise ValueError("Insufficient space for a fitted hand UV chart")
        x, y = int(xs[0]), int(ys[0])
        free[y : y + h, x : x + w] = 0
        return np.array([x, y]) * 4

    span = 448
    charts = pack_chart_rectangles(vi[loops], uv[loops].copy(), span - 3)
    uv[loops.ravel()] = charts.reshape(-1, 2)
    pixel = uv * (span - 3) + 1
    groups = chart_groups(vi[loops], charts)
    stamps = []
    mapped = pixel.copy()
    for group in sorted(groups, key=lambda g: -np.ptp(pixel[loops[g]], axis=(0, 1)).max()):
        ids_in = loops[group].ravel()
        xy = pixel[ids_in]
        low = np.floor(xy.min(0)).astype(int) - 2
        high = np.ceil(xy.max(0)).astype(int) + 3
        offset = reserve(*(high - low)) - low
        mapped[ids_in] += offset
        stamps.append((low, high, offset))
    mapped = (mapped + 0.5) / atlas
    # Cutting away the old hand can split an old UV island at one shared
    # corner. Transplant that smaller fragment at its original texel scale.
    pieces = chart_groups(ids[old], arrays["TEXCOORD_0"][old])
    touched = set()
    transfers = []
    for group in sorted(pieces, key=len, reverse=True):
        uv_piece = arrays["TEXCOORD_0"][old[group]]
        coords = set(map(tuple, uv_piece.reshape(-1, 2)))
        if coords & touched:
            low = np.floor(uv_piece.min(axis=(0, 1)) * atlas).astype(int) - 3
            high = np.ceil(uv_piece.max(axis=(0, 1)) * atlas).astype(int) + 3
            offset = reserve(*(high - low)) - low
            unique, sub = np.unique(old[group], return_inverse=True)
            next_id = len(arrays["POSITION"])
            for k, arr in arrays.items():
                arrays[k] = np.concatenate([arr, arr[unique]])
            arrays["TEXCOORD_0"][next_id:] += offset / atlas
            old[group] = next_id + sub.reshape(-1, 3)
            transfers.append((low, high, offset))
        else:
            touched.update(coords)
    _, fi, bary = raster(pixel[loops], loops, None, span)
    mask = fi >= 0
    blend = bary[mask]
    blend = np.column_stack((1 - blend.sum(1), blend))
    picks = loops[fi[mask]]
    sample = np.einsum("ij,ijk->ik", blend, v[vi[picks]])
    q = (sample - center) / size
    # Bake the dense signed-distance normals onto the decimated surface in tangent space.
    grad = np.stack(
        [
            (
                sculpt_surface(q + ax * 0.0005, aperture, knight)
                - sculpt_surface(q - ax * 0.0005, aperture, knight)
            )
            for ax in np.eye(3)
        ],
        axis=1,
    )
    grad /= np.maximum(1e-8, np.linalg.norm(grad, axis=1)[:, None])
    n = np.einsum("ij,ijk->ik", blend, shade[picks])
    n /= np.linalg.norm(n, axis=1)[:, None]
    t = np.einsum("ij,ijk->ik", blend, tang[picks])
    t -= n * np.sum(t * n, axis=1)[:, None]
    t /= np.linalg.norm(t, axis=1)[:, None]
    b = np.cross(n, t) * sign[picks[:, 0], None]
    detail = grad @ basis.T
    xyz = np.stack(
        [np.sum(detail * t, axis=1), np.sum(detail * b, axis=1), np.sum(detail * n, axis=1)], axis=1
    )
    xyz[:, :2] *= 0.58
    xyz[:, 2] = np.maximum(0.65, xyz[:, 2])
    xyz /= np.linalg.norm(xyz, axis=1)[:, None]
    xyz[q[:, 1] < -0.07] = [0, 0, 1]
    angle = np.arctan2(q[:, 1], q[:, 0])
    x, y, z = q.T
    brush = np.sin(195 * x + 86 * z + 1.8 * np.sin(110 * y)) + np.sin(96 * z - 62 * y)
    grooves = np.minimum.reduce([abs(z - d) for d in (0.021, -0.0005, -0.021)])
    joints = np.minimum.reduce([abs(angle - a) for a in np.radians([83, 26, -37])])
    fingers = (y > -0.021) & (x > -0.032)
    value = (
        1
        + 0.11 * brush
        - 0.23 * np.exp(-((grooves / 0.0039) ** 2)) * fingers
        - 0.14 * np.exp(-((joints / 0.13) ** 2)) * fingers
    )
    color = np.array([103, 108, 108]) if knight else np.array([97, 75, 60])
    if knight:
        value += 0.18 * np.clip((grad[:, 2] + grad[:, 1]) / 2, 0, 1)
        value -= 0.27 * np.exp(-((joints / 0.21) ** 2)) * fingers
        # Dark articulated finger liners and the lighter lip of each stone lame.
        plate = np.clip((grooves - 0.002) / 0.006, 0, 1) * np.clip((joints - 0.10) / 0.26, 0, 1)
        value += fingers * (0.25 * plate - 0.13)
    else:
        # Broad dry-brushed knuckle planes and pinched folds over the distal pads.
        value += 0.09 * np.clip(grad[:, 1] + 0.3 * grad[:, 2], 0, 1)
        value -= 0.10 * np.exp(-(((joints - 0.17) / 0.068) ** 2)) * fingers
    pigment = value[:, None] * color
    cuff = np.exp(-(((y + 0.082) / 0.010) ** 4))
    leather = np.array([58, 51, 46] if not knight else [64, 71, 73])
    pigment = pigment * (1 - cuff[:, None]) + leather * cuff[:, None]
    edge = np.exp(-(((abs(y + 0.082) - 0.008) / 0.0018) ** 2))
    pigment += edge[:, None] * np.array([21, 17, 13])
    if knight:
        # Dark articulated lining beneath four stone lames. Broad painted
        # edge planes keep the material readable at the gameplay distance.
        crease = np.exp(-((grooves / 0.0038) ** 2)) * fingers
        bevel = np.exp(-(((grooves - 0.0054) / 0.0022) ** 2)) * fingers
        pigment = pigment * (1 - 0.32 * crease[:, None]) + bevel[:, None] * [24, 25, 24]
        ridges = np.exp(-(((abs(z) - (0.023 + 0.19 * y)) / 0.0028) ** 2)) * np.clip(
            (-x - 0.019) / 0.012, 0, 1
        )
        pigment += ridges[:, None] * [25, 24, 20]
    nearest = distance_transform_edt(~mask, return_distances=False, return_indices=True)
    for suffix, colors in [
        ("albedo", np.clip(pigment, 0, 255)),
        ("normal", (xyz * 0.5 + 0.5) * 255),
        (
            "orm",
            np.column_stack(
                (
                    233 + 10 * np.clip(value - 1, -1, 1),
                    np.full(len(q), 196 if knight else 174),
                    np.zeros(len(q)),
                )
            ),
        ),
    ]:
        path = tex_source / (name + "_" + suffix + ".png")
        im = np.array(Image.open(path).convert("RGB"))
        colors = colors.copy()
        if suffix == "albedo":
            # Continue the painted cuff across the welded bridge (including its
            # jagged old UV charts), fading into the glove at the wrist crease.
            from scipy.spatial import cKDTree

            _, near = cKDTree(loc[outer]).query(sample, k=3)
            suv = arrays["TEXCOORD_0"][outer[near]]
            px = np.clip((suv * atlas).astype(int), 0, atlas - 1)
            edge_color = im[px[:, :, 1], px[:, :, 0]].mean(1)
            blend = np.clip((sample[:, 1] / size - 0.006) / 0.034, 0, 1)
            blend = (blend * blend * (3 - 2 * blend))[:, None]
            colors = edge_color * (1 - blend) + colors * blend
        tile = np.zeros((span, span, 3), np.uint8)
        tile[mask] = colors.astype(np.uint8)
        tile = tile[tuple(nearest)]
        original = im.copy()
        for source, parts in ((tile, stamps), (original, transfers)):
            for low, high, offset in parts:
                x, y = low + offset
                width, height = high - low
                im[y : y + height, x : x + width] = source[low[1] : high[1], low[0] : high[0]]
        Image.fromarray(im).save(TEXTURES / path.name)
    used, remap = np.unique(old, return_inverse=True)
    extras = {
        "POSITION": point,
        "NORMAL": shade,
        "TANGENT": np.column_stack((tang, sign)),
        "TEXCOORD_0": mapped,
        "JOINTS_0": skin,
        "WEIGHTS_0": w,
    }
    # Share smooth corners with identical skin and UVs, preserving all chart
    # and tangent discontinuities in the actual exported render mesh.
    signature = np.column_stack((vi, mapped, np.round(shade, 6), np.round(tang, 5), sign))
    _, first, corner_map = np.unique(signature, axis=0, return_index=True, return_inverse=True)
    repl = {idx: np.concatenate([arrays[k][used], extras[k][first]]) for k, idx in attr.items()}
    repl[indices] = np.concatenate((remap.ravel(), len(used) + corner_map[loops.ravel()]))[:, None]
    label = "SwordSocket" if knight else "StaffSocket"
    marker = next((n for n in nodes if n.get("name") in ("StaffSocket", "SwordSocket")), None)
    if marker is None:
        marker = {}
        nodes[hand].setdefault("children", []).append(len(nodes))
        nodes.append(marker)
    # Columns are socket X, Y (long axis), Z expressed in hand space.
    axes = np.array([[0, 0, -1], [-1, 0, 0], [0, 1, 0]])
    marker.clear()
    marker.update(
        name=label, translation=center.tolist(), rotation=Rotation.from_matrix(axes).as_quat().tolist()
    )
    print(
        name,
        "hand faces",
        len(loops),
        "total",
        len(repl[indices]) // 3,
        "atlas",
        span,
        "grip semi-axes",
        section[1, 1],
        flush=True,
    )
    return pack_accessors(doc,raw,repl)


def finish_glb(path, name, sockets):
    from mathutils import Matrix, Vector
    doc, original = glb_read(path)
    binary = bytearray(original)
    nodes = doc["nodes"]
    for label, (parent, point) in sockets.items():
        if label == "StaffSocket":
            continue
        index = next(i for i, node in enumerate(nodes) if node["name"] == parent)
        parents = {child: i for i, node in enumerate(nodes) for child in node.get("children", [])}

        def world(i):
            return (world(parents[i]) if i in parents else Matrix.Identity(4)) @ gltf_local(nodes[i])

        local_point = world(index).inverted() @ Vector((point[0], point[2], -point[1]))
        nodes[index].setdefault("children", []).append(len(nodes))
        nodes.append(dict(name=label, translation=list(local_point)))
    if not doc.get("skins"):
        grip_marker(doc)
    doc["images"] = [{"uri": f"textures/{name}_{kind}.png"} for kind in ("albedo", "normal", "orm")]
    doc["textures"] = [{"source": i, "sampler": 0} for i in range(3)]
    doc["samplers"] = [{"magFilter": 9729, "minFilter": 9987, "wrapS": 33071, "wrapT": 33071}]
    doc["materials"] = [dict(name=name+"_paint", pbrMetallicRoughness={
        "baseColorTexture": {"index": 0}, "metallicRoughnessTexture": {"index": 2},
        "metallicFactor": 0, "roughnessFactor": 1}, normalTexture={"index": 1, "scale": .85},
        occlusionTexture={"index": 2, "strength": .68}, emissiveFactor=[0, 0, 0], doubleSided=False)]
    for mesh in doc["meshes"]:
        for prim in mesh["primitives"]:
            prim["material"] = 0
    write_glb(path, doc, binary)


def isolate_uv_folds(obj, height):
    """Move the few internally folded smart-projection triangles into padded charts."""
    from collections import Counter
    layer = obj.data.uv_layers.active.data
    uv = np.array([c.uv[:] for c in layer]).reshape(-1, 3, 2)
    pairs = overlap_pairs(uv)
    bad = set()
    while pairs:
        i = Counter(n for pair in pairs for n in pair).most_common(1)[0][0]
        bad.add(i)
        pairs = [p for p in pairs if i not in p]
    signed = np.linalg.det(uv[:, 1:]-uv[:, :1])
    bad.update(np.flatnonzero(signed <= 1.e-12))
    if not bad:
        return
    coords = coordinates(obj.data)
    # Longest-edge planar charts preserve the density of the main islands.
    charts = []
    for i in sorted(bad):
        p = coords[list(obj.data.polygons[i].vertices)]
        lengths = np.linalg.norm(np.roll(p, -1, axis=0)-p, axis=1)
        j = lengths.argmax()
        a, b, c = p[j], p[(j+1) % 3], p[(j+2) % 3]
        axis = (b-a)/lengths[j]
        dx = (c-a).dot(axis)
        dy = np.linalg.norm(c-a-dx*axis)
        vertices = np.roll(np.array([[0., 0.], [lengths[j], 0.], [dx, dy]]), j, axis=0)
        charts.append((i, vertices*(.49/height)))
    charts.sort(key=lambda c: -np.ptp(c[1][:, 1]))
    padding = .0036
    x = y = row = padding
    placed = {}
    for i, chart in charts:
        w, h = np.ptp(chart, axis=0)
        if x+w+padding > 1:
            x = padding
            y += row+2*padding
            row = 0
        placed[i] = chart+[x, y]
        x += w+2*padding
        row = max(row, h)
    strip = y+row+2*padding
    assert strip < .45, strip
    uv = uv*(1-strip)+[strip/2, strip]
    for i, chart in placed.items():
        uv[i] = chart
    for corner, point in zip(layer, uv.reshape(-1, 2)):
        corner.uv = point
    obj.data.update()


def chart_groups(faces, uv):
    """Connectivity requires a complete shared mesh edge with identical UVs."""
    parent = list(range(len(faces)))

    def root(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i
    seen = {}
    for i, face in enumerate(faces):
        corners = [(int(v), *point) for v, point in zip(face, uv[i])]
        for j in range(3):
            edge = tuple(sorted((corners[j], corners[(j+1) % 3])))
            if edge in seen:
                parent[root(i)] = root(seen[edge])
            else:
                seen[edge] = i
    groups = {}
    for i in range(len(faces)):
        groups.setdefault(root(i), []).append(i)
    return [np.asarray(tris) for tris in groups.values()]


def pack_chart_rectangles(faces, uv, size):
    # Chart translations and uniform scale preserve tangent handedness including
    # the small detached fold patches. Every chart owns its own texel gutter.
    charts = chart_groups(faces, uv)
    origins = np.array([uv[c].min(axis=(0, 1)) for c in charts])
    extents = np.array([uv[c].max(axis=(0, 1))-o for c, o in zip(charts, origins)])
    order = np.lexsort((-extents[:, 0], -extents[:, 1]))
    pad = 4 if size == 2048 else 3

    def layout(scale):
        skyline = np.zeros(size, dtype=np.int32)
        starts = np.empty((len(charts), 2), int)
        for i in order:
            width, height = np.ceil(extents[i]*scale).astype(int)+2*pad
            if width > size or height > size:
                return None
            windows = np.lib.stride_tricks.sliding_window_view(skyline, width)
            heights = windows.max(axis=1)
            x = heights.argmin()
            y = heights[x]
            if y+height > size:
                return None
            starts[i] = [x+pad, y+pad]
            skyline[x:x+width] = y+height
        return starts
    lo, hi = 0., size*3.
    for _ in range(13):
        mid = (lo+hi)/2
        if layout(mid) is None:
            hi = mid
        else:
            lo = mid
    placements = layout(lo)
    for i, chart in enumerate(charts):
        uv[chart] = ((uv[chart]-origins[i])*lo+placements[i])/size
    return uv


def blender_build(name, work):
    import bpy
    import bmesh
    raw, height, target, _ = MODELS[name]
    body = raw.endswith("_body")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(ROOT/".local/char3d/raw_meshes"/(raw+"_raw.glb")))
    high, = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    select(high)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    stats = {"source_triangles": len(high.data.polygons), "manifold_face_components": keep_main(high.data)}
    points = coordinates(high.data)
    points[:, :2] *= -1
    points[:, :2] -= (points[:, :2].min(0)+points[:, :2].max(0))/2
    points[:, 2] -= points[:, 2].min()
    points *= height/points[:, 2].max()
    high.data.vertices.foreach_set("co", points.ravel())
    high.data.update()
    high.name = "Sculpt"
    low = high.copy()
    low.data = high.data.copy()
    bpy.context.collection.objects.link(low)
    low.name = name+"_skin"
    select(low)
    mod = low.modifiers.new("Silhouette simplification", "DECIMATE")
    mod.ratio = target/len(low.data.polygons)
    mod.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier=mod.name)
    bm = bmesh.new()
    bm.from_mesh(low.data)
    bmesh.ops.dissolve_degenerate(bm, dist=height*1e-7, edges=list(bm.edges))
    bmesh.ops.triangulate(bm, faces=list(bm.faces))
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.to_mesh(low.data)
    bm.free()
    coords = coordinates(low.data)
    offset = np.r_[(coords.max(0)[:2]+coords.min(0)[:2])/2, coords[:, 2].min()]
    scale = height/np.ptp(coords[:, 2])
    if not body:
        grip = .44 if name == "mage_staff" else .139
        band = coords[abs((coords[:, 2]-offset[2])*scale/height-grip) < .012]
        offset[:2] = (band[:, :2].min(0)+band[:, :2].max(0))/2
        offset[2] += height*grip/scale
        stats["grip_height_fraction"] = grip
    for obj in (high, low):
        xyz = (coordinates(obj.data)-offset)*scale
        obj.data.vertices.foreach_set("co", xyz.astype(np.float32).ravel())
        obj.data.polygons.foreach_set("use_smooth", np.ones(len(obj.data.polygons), bool))
        obj.data.update()
    select(low)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(62), island_margin=.003, margin_method="FRACTION")
    bpy.ops.object.mode_set(mode="OBJECT")
    isolate_uv_folds(low, height)
    target_size = 2048
    corners = low.data.uv_layers.active.data
    layout = pack_chart_rectangles(np.array([p.vertices[:] for p in low.data.polygons]),
                                   np.array([c.uv[:] for c in corners]).reshape(-1, 3, 2), target_size)
    for corner, point in zip(corners, layout.reshape(-1, 2)):
        corner.uv = point
    low.data.update()
    low.data.uv_layers.active.name = "UV0"
    size = 2048
    # At thin folds a smoothed vertex normal can fall behind an incident face.
    # Match the actual corner normals in Cycles and glTF; neighbour charts keep their smoothing.
    corners = np.array([c.vector[:] for c in low.data.corner_normals])
    geometric = np.repeat(np.array([f.normal[:] for f in low.data.polygons]), 3, axis=0)
    grazing = np.sum(corners*geometric, axis=1) < .10
    corners[grazing] = geometric[grazing]
    low.data.normals_split_custom_set(corners.tolist())
    low.data.update()
    stats["corrected_smoothing_corners"] = int(grazing.sum())
    # Export triangle corners to the signed-view painter in the same tangent UV domain as Cycles.
    faces = np.array([p.vertices[:] for p in low.data.polygons])
    uv = np.array([u.uv[:] for u in low.data.uv_layers.active.data]).reshape(-1, 3, 2)
    coords = coordinates(low.data)
    normals = np.array([v.normal[:] for v in low.data.vertices])
    stats.update(triangles=len(faces), vertices=len(coords), texture_size=size,
                 low_bounds_blender=[coords.min(0).tolist(), coords.max(0).tolist()])
    np.savez(work/(name+".npz"), coords=coords, faces=faces, uv=uv, normals=normals)
    mat = bpy.data.materials.new("BakeTarget")
    mat.use_nodes = True
    low.data.materials.clear()
    low.data.materials.append(mat)
    baked_image(low, high, TEXTURES/(name+"_normal.png"), size, True)
    baked_image(low, high, work/(name+"_ao.png"), size, False)
    sockets = {}
    if body:
        rig, sockets = skin(low, coordinates(high.data), height, name == "stone_knight", stats)
        select(rig, low)
    else:
        select(low)
    path = ASSETS/(name+".glb")
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", use_selection=True,
                              export_materials="NONE", export_texcoords=True, export_normals=True, export_tangents=True,
                              export_animations=False, export_yup=True, export_all_influences=False, export_vertex_color="NONE")
    finish_glb(path, name, sockets)
    (work/(name+"_mesh.json")).write_text(json.dumps(stats, indent=2))


def raster(xy, faces, depths, size):
    """Orthographic z buffer or UV surface IDs. Pixel centres use integer coordinates."""
    buf = np.full((size, size), -np.inf, np.float32)
    ids = np.full((size, size), -1, np.int32)
    bary = np.zeros((size, size, 2), np.float32)
    for i, tri in enumerate(xy):
        x0, y0 = np.maximum(0, np.ceil(tri.min(0))).astype(int)
        x1, y1 = np.minimum(size-1, np.floor(tri.max(0))).astype(int)
        if x0 > x1 or y0 > y1:
            continue
        a, b, c = tri
        ab, ac = b-a, c-a
        det = ab[0]*ac[1]-ab[1]*ac[0]
        if abs(det) < 1e-10:
            continue
        y, x = np.ogrid[y0:y1+1, x0:x1+1]
        u = ((x-a[0])*ac[1]-(y-a[1])*ac[0])/det
        v = ((y-a[1])*ab[0]-(x-a[0])*ab[1])/det
        valid = (u >= -1e-9) & (v >= -1e-9) & (u+v <= 1+1e-9)
        box = np.s_[y0:y1+1, x0:x1+1]
        if depths is not None:
            za, zb, zc = depths[faces[i]]
            z = za+u*(zb-za)+v*(zc-za)
            valid &= z > buf[box]
            buf[box][valid] = z[valid]
        ids[box][valid] = i
        bary[box][valid] = np.stack((u[valid], v[valid]), 1)
    return buf, ids, bary


def overlap_pairs(uv):
    """Strict triangle-interior SAT, including intersections smaller than a texel."""
    lo, hi = uv.min(1), uv.max(1)
    order = np.argsort(lo[:, 0])
    edges = np.roll(uv, -1, axis=1)-uv
    axes = edges[:, :, [1, 0]].copy()
    axes[:, :, 1] *= -1
    hits = []
    for idx, i in enumerate(order):
        js = order[idx+1:np.searchsorted(lo[order, 0], hi[i, 0]-1.e-9)]
        js = js[(hi[js, 1] > lo[i, 1]+1.e-9) & (lo[js, 1] < hi[i, 1]-1.e-9)]
        if not len(js):
            continue
        axis = np.concatenate((np.broadcast_to(axes[i], (len(js), 3, 2)), axes[js]), axis=1)
        axis /= np.maximum(np.linalg.norm(axis, axis=2, keepdims=True), 1.e-20)
        left = np.einsum("vc,nac->nva", uv[i], axis)
        right = np.einsum("nvc,nac->nva", uv[js], axis)
        gaps = np.minimum(left.max(1), right.max(1))-np.maximum(left.min(1), right.min(1))
        hits.extend((i, j) for j in js[gaps.min(1) > 2.e-7])
    return hits


def intervals(mask):
    changes = np.flatnonzero(np.diff(np.r_[False, mask, False]))
    return changes.reshape(-1, 2)


def register_rows(mesh_mask, art_mask):
    """Monotonic vertical landmark matching followed by piecewise silhouette registration."""
    from scipy.ndimage import gaussian_filter1d
    n = len(mesh_mask)
    def features(m): return gaussian_filter1d(m.mean(1), 3)
    a, b = features(mesh_mask), features(art_mask)
    # Dynamic programming with a small bounded displacement and local slope constraint.
    span = 32
    cost = np.full((n, n), np.inf)
    prev = np.zeros((n, n), np.int8)
    cost[0, 0] = 0.
    for i in range(1, n):
        j = np.arange(max(0, i-span), min(n, i+span+1))
        diff = abs(a[i]-b[j])+.085*abs(i-j)/n
        opts = np.array([cost[i-1, np.maximum(j-step, 0)]+(.009 if step != 1 else 0)
                         for step in (0, 1, 2)])
        for step in (1, 2):
            opts[step, j < step] = np.inf
        move = opts.argmin(0)
        cost[i, j] = opts[move, np.arange(len(j))]+diff
        prev[i, j] = move
    route = np.zeros(n, np.float32)
    j = n-1
    for i in reversed(range(n)):
        route[i] = j
        j -= int(prev[i, j])
    route = gaussian_filter1d(route, 3)
    grid = np.broadcast_to(np.arange(n, dtype=np.float32), (n, n)).copy()
    for i in range(n):
        m = intervals(mesh_mask[i])
        t = intervals(art_mask[int(round(route[i]))])
        m = m[np.diff(m, axis=1).ravel() > 4]
        t = t[np.diff(t, axis=1).ravel() > 4]
        if len(m) == 0 or len(t) == 0:
            continue
        if len(m) == len(t):
            src, dst = m.ravel(), t.ravel()
        else:
            src, dst = [m[0, 0], m[-1, -1]], [t[0, 0], t[-1, -1]]
        grid[i] = np.interp(np.arange(n), src, dst)
    # Smooth row transitions where the projected arms merge with the torso.
    grid = gaussian_filter1d(grid, 3.0, axis=0)
    return grid, route


def paint(name, work):
    import cv2
    from PIL import Image
    from scipy.ndimage import distance_transform_edt, map_coordinates
    from scipy.spatial import cKDTree
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import connected_components
    item = np.load(work/(name+".npz"))
    pos, faces, uv, normals = (item[k] for k in ("coords", "faces", "uv", "normals"))
    stats = json.loads((work/(name+"_mesh.json")).read_text())
    size = stats["texture_size"]
    height = MODELS[name][1]
    body = MODELS[name][0].endswith("_body")
    overlaps = len(overlap_pairs(uv))
    area = np.linalg.norm(np.cross(pos[faces[:, 1]]-pos[faces[:, 0]],
                          pos[faces[:, 2]]-pos[faces[:, 0]]), axis=1)*.5
    uv_edges = uv[:, 1:]-uv[:, :1]
    uv_area = np.abs(uv_edges[:, 0, 0]*uv_edges[:, 1, 1]-uv_edges[:, 0, 1]*uv_edges[:, 1, 0])*.5
    edges = np.concatenate((faces[:, [0, 1]], faces[:, [1, 2]], faces[:, [2, 0]]))
    components = connected_components(coo_matrix((np.ones(len(edges)), edges.T), shape=(len(pos), len(pos))),
                                      directed=False, return_labels=False)
    _, inv, counts = np.unique(np.sort(edges, axis=1), axis=0, return_inverse=True, return_counts=True)
    signed = np.bincount(inv, weights=np.where(edges[:, 0] < edges[:, 1], 1, -1))
    stats["topology"] = dict(components=int(components), uv_interior_overlaps=overlaps,
                             min_uv_triangle_area=float(uv_area.min()), uv_padding_design_px=size*.003,
                             degenerate_faces=int((area < 1e-14).sum()), nonfinite_vertices=int((~np.isfinite(pos)).any(1).sum()),
                             inconsistent_paired_edges=int(((counts == 2) & (signed != 0)).sum()), boundary_edges=int((counts == 1).sum()),
                             nonmanifold_edges=int((counts > 2).sum()), signed_volume_m3=float(np.einsum("ij,ij->i", pos[faces[:, 0]],
                                                                                                         np.cross(pos[faces[:, 1]], pos[faces[:, 2]])).sum()/6))
    print(name, stats["topology"], flush=True)
    assert overlaps == 0 and uv_area.min() > 1e-12 and components == 1 and (area > 1e-14).all()
    assert stats["topology"]["inconsistent_paired_edges"] == 0 and stats["topology"]["signed_volume_m3"] > 0
    assert stats["topology"]["boundary_edges"] == 0 and stats["topology"]["nonmanifold_edges"] == 0
    uv_px = (uv*[1, -1]+[0, 1])*size-.5
    _, fid, weights = raster(uv_px, faces, None, size)
    inside = fid >= 0
    tri = faces[fid[inside]]
    weights = weights[inside]
    weights = np.column_stack((1-weights.sum(1), weights))
    loc = np.einsum("nv,nvc->nc", weights, pos[tri])
    norm = np.einsum("nv,nvc->nc", weights, normals[tri])
    norm /= np.maximum(np.linalg.norm(norm, axis=1, keepdims=True), 1.e-8)
    rgb = np.zeros((len(loc), 3), np.float32)
    denom = np.zeros(len(loc), np.float32)
    n = 840
    prefix = MODELS[name][3]
    cameras = [("front", 0, -1, 1, 1), ("back", 0, 1, 1, -1)]
    if body:
        cameras += [("side", 1, 1, 0, 1), ("side", 1, 1, 0, -1)]
    else:
        # The back of a single-view prop receives the same signed design in physical alignment.
        cameras[1] = ("back", 0, -1, 1, -1)
    z_min = pos[:, 2].min()
    for view, h_axis, h_sign, d_axis, d_sign in cameras:
        xy = pos[:, [h_axis, 2]]*[h_sign, -1]
        lo, hi = xy.min(0), xy.max(0)
        xy = (xy-lo)/(hi-lo)*(n-3)+1
        depth = pos[:, d_axis]*d_sign
        zbuf, ids, _ = raster(xy[faces], faces, depth, n)
        pxy = (loc[:, [h_axis, 2]]*[h_sign, -1]-lo)/(hi-lo)*(n-3)+1
        x, y = pxy.T
        src = Image.open(VIEWS/((prefix+"_"+view if body else prefix)+".png")).convert("RGBA")
        art = np.array(src.crop(src.getbbox()).resize((n, n), Image.Resampling.LANCZOS))
        mask = art[:, :, 3] > 205
        inner = cv2.erode(mask.astype(np.uint8), np.ones((3, 3), np.uint8)) > 0
        nearest = distance_transform_edt(~inner, return_distances=False, return_indices=True)
        color = art[tuple(nearest)][:, :, :3]
        grid, rows = register_rows(ids >= 0, mask)
        xart = map_coordinates(grid, [y, x], order=1, mode="nearest")
        yart = np.interp(y, np.arange(n), rows)
        candidate = np.stack([map_coordinates(color[:, :, c].astype(np.float32), [yart, xart], order=1, mode="nearest")
                             for c in range(3)], axis=1)
        # Compare the same row/column with its true front-most mesh surface before colour blending.
        sample = zbuf[np.clip(np.rint(y).astype(int), 0, n-1), np.clip(np.rint(x).astype(int), 0, n-1)]
        gap = np.maximum(0, sample-loc[:, d_axis]*d_sign)
        visible = np.clip(1-gap/(height*.010), 0, 1)*(np.isfinite(sample))
        weight = (np.maximum(0, norm[:, d_axis]*d_sign)**3.5)*visible
        rgb += candidate*weight[:, None]
        denom += weight
    mapped = denom > .015
    rgb /= np.maximum(denom[:, None], 1.e-12)
    # Blind concavities use nearby physical surface colour and compatible normals.
    # This crosses UV seams safely and avoids sampling unrelated neighbouring atlas islands.
    tree_indices = np.flatnonzero(denom > .09)[::5]
    features = np.column_stack((loc/height, norm*.035))
    tree = cKDTree(features[tree_indices])
    blind = np.flatnonzero(~mapped)
    for block in np.array_split(blind, max(1, len(blind)//48000)):
        if not len(block):
            continue
        d, j = tree.query(features[block], k=8)
        w = 1/np.maximum(d, .0015)**2
        rgb[block] = (rgb[tree_indices[j]]*w[:, :, None]).sum(1)/w.sum(1)[:, None]
    # Raise the foot of the painted tonal curve while preserving signed brushwork.
    lum = rgb@np.array([.2126, .7152, .0722], np.float32)
    if name == "mage":
        rgb = (rgb-lum[:, None])*.92+lum[:, None]*1.09+7
    elif name == "stone_knight":
        rgb = (rgb-lum[:, None])*.90+lum[:, None]*.95+4
    else:
        rgb = rgb*.99+4
    albedo = np.empty((size, size, 3), np.uint8)
    albedo[inside] = np.clip(rgb, 0, 255).astype(np.uint8)
    border = distance_transform_edt(~inside, return_indices=True, return_distances=False)
    albedo = albedo[tuple(border)]
    Image.fromarray(albedo).save(TEXTURES/(name+"_albedo.png"))
    z = (loc[:, 2]-z_min)/height
    warm = rgb[:, 0]-rgb[:, 2]
    if name == "mage":
        leather = (z < .124) | ((z > .44) & (z < .62) & (abs(loc[:, 0]) < .15*height) & (warm > 1))
        rough = np.where(leather, .60+.07*np.clip(lum/160, 0, 1), .81+.07*np.clip(1-lum/145, 0, 1))
    elif name == "stone_knight":
        rough = .70+.14*np.clip(1-lum/168, 0, 1)
    elif name == "mage_staff":
        copper = (z < .118) & (warm > 5)
        rough = np.where(copper, .40+.08*np.clip(lum/155, 0, 1), .65+.12*np.clip(1-lum/150, 0, 1))
    else:
        rough = np.where(z < .222, .57+.10*np.clip(lum/140, 0, 1), .71+.12*np.clip(1-lum/170, 0, 1))
    ao = np.asarray(Image.open(work/(name+"_ao.png")).convert("L"), np.float32)/255
    orm = np.zeros_like(albedo)
    orm[:, :, 0] = np.round((.70+.30*ao)*255).astype(np.uint8)
    orm[:, :, 1][inside] = np.round(rough*255).astype(np.uint8)
    orm = orm[tuple(border)]
    Image.fromarray(orm).save(TEXTURES/(name+"_orm.png"))
    normal = np.array(Image.open(TEXTURES/(name+"_normal.png")).convert("RGB"))
    stats["paint"] = dict(uv_texels=int(inside.sum()), visibility_mapped=int(mapped.sum()), blind_texels_filled=len(blind),
                          unfilled_texels=0, albedo_srgb_median=np.median(albedo[inside], 0).tolist(),
                          albedo_luminance_median=float(np.median(rgb@[.2126, .7152, .0722])),
                          normal_xy_std=np.std(normal[inside, :2], axis=0).tolist(), ao_min=float(orm[:, :, 0].min()/255),
                          roughness_range=[float(rough.min()), float(rough.max())])
    (work/(name+"_audit.json")).write_text(json.dumps(stats, indent=2))


def import_assets(only, cache_project):
    """Import just this folder into an isolated editor project with identical res:// paths."""
    import re
    import shutil
    cache_project = Path(cache_project).resolve()
    if not cache_project.is_relative_to(ROOT / ".local/char3d"):
        raise ValueError("Character imports need a scoped project under .local/char3d")
    (cache_project / ".godot/imported").mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="c3-import-", dir=ROOT/".local/char3d") as temp:
        stage = Path(temp)
        (stage/"project.godot").write_text(
            'config_version=5\n[application]\nconfig/name="C3 import"\n[rendering]\nrenderer/rendering_method="forward_plus"\n')
        dest = stage/"assets/models/characters"
        (dest / "textures").mkdir(parents=True)
        names = ["character_import.gd", only + ".glb"]
        names.extend("textures/" + only + "_" + suffix + ".png" for suffix in ("albedo", "normal", "orm"))
        for name in names:
            for suffix in ("", ".uid" if name.endswith(".gd") else ".import"):
                source = ASSETS / (name + suffix)
                if source.is_file():
                    shutil.copy2(source, dest / (name + suffix))
        cache = stage/".godot/imported"
        cache.mkdir(parents=True, exist_ok=True)
        for source in dest.rglob("*.png"):
            for existing in (cache_project/".godot/imported").glob(source.name+"-*"):
                if existing.suffix in {".md5", ".ctex"}:
                    shutil.copy2(existing, cache/existing.name)
            side = Path(str(source)+".import")
            txt = side.read_text() if side.exists(
            ) else '[remap]\nimporter="texture"\ntype="CompressedTexture2D"\n[params]\n'
            high_quality = "false" if source.name.startswith(("mage_staff_", "stone_greatsword_")) else "true"
            for k, v in {"compress/mode": "2", "compress/high_quality": high_quality, "mipmaps/generate": "true",
                         "compress/normal_map": "1" if source.stem.endswith("_normal") else "2"}.items():
                txt = re.sub(r"^"+k+r"=.*\n", "", txt, flags=re.M)+k+"="+v+"\n"
            side.write_text(txt)
        for glb in dest.glob("*.glb"):
            side = Path(str(glb)+".import")
            txt = side.read_text() if side.exists(
            ) else '[remap]\nimporter="scene"\ntype="PackedScene"\n[params]\n'
            for k, v in {"meshes/generate_lods": "false", "meshes/light_baking": "0", "gltf/naming_version": "2",
                         "meshes/force_disable_compression": "true",
                         "import_script/path": '"res://assets/models/characters/character_import.gd"'}.items():
                txt = re.sub("^"+k+"=.*\n", "", txt, flags=re.M)+k+"="+v+"\n"
            side.write_text(txt)
        subprocess.run([GODOT, "--headless", "--path", stage, "--import"], check=True)
        for imported in sorted(dest.rglob("*.import")):
            content = imported.read_text()
            outputs = set(re.findall(r'"res://(\.godot/imported/[^"]+\.(?:ctex|scn))"', content))
            assert outputs, imported
            for rel in outputs:
                shutil.copy2(stage/rel, cache_project/rel)
                cached = Path(rel)
                md5name = cached.with_suffix("").stem if cached.suffix == ".ctex" else cached.stem
                md5 = stage/".godot/imported"/(md5name+".md5")
                if md5.exists():
                    shutil.copy2(md5, cache_project/".godot/imported"/md5.name)
            shutil.copy2(imported, ASSETS/imported.relative_to(dest))
        uid = dest/"character_import.gd.uid"
        if uid.exists():
            shutil.copy2(uid, ASSETS/uid.name)


def accessor(doc, binary, index):
    spec = doc["accessors"][index]
    view = doc["bufferViews"][spec["bufferView"]]
    elements = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}[spec["type"]]
    dtype = np.dtype({5120: "i1", 5121: "u1", 5122: "<i2", 5123: "<u2",
                     5125: "<u4", 5126: "<f4"}[spec["componentType"]])
    start = 8+view.get("byteOffset", 0)+spec.get("byteOffset", 0)
    return np.ndarray((spec["count"], elements), dtype, buffer=binary, offset=start,
                      strides=(view.get("byteStride", elements*dtype.itemsize), dtype.itemsize))


def skin_channels(doc, raw, attributes):
    ids = accessor(doc,raw,attributes["JOINTS_0"])
    weights = accessor(doc,raw,attributes["WEIGHTS_0"])
    if "JOINTS_1" in attributes:
        ids = np.hstack((ids,accessor(doc,raw,attributes["JOINTS_1"])))
        weights = np.hstack((weights,accessor(doc,raw,attributes["WEIGHTS_1"])))
    return ids, weights


def verify_delivery(name):
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import connected_components
    import hashlib
    doc, bin_chunk = glb_read(ASSETS/(name+".glb"))
    prim, = doc["meshes"][0]["primitives"]
    attributes = {key: accessor(doc, bin_chunk, v) for key, v in prim["attributes"].items()}
    assert all(np.isfinite(v).all() for v in attributes.values())
    xyz = attributes["POSITION"]
    inds = accessor(doc, bin_chunk, prim["indices"]).reshape(-1, 3)
    normals = attributes["NORMAL"]
    uv = attributes["TEXCOORD_0"]
    assert np.logical_and(uv >= 0, uv <= 1).all() and "TANGENT" in attributes
    triangles = xyz[inds]
    outward = np.cross(triangles[:, 1]-triangles[:, 0], triangles[:, 2]-triangles[:, 0])
    outward /= np.linalg.norm(outward, axis=1, keepdims=True)
    shading_dot = np.einsum("nvc,nc->nv", normals[inds], outward)
    assert shading_dot.min() > 0, (name, shading_dot.min())
    residual = float(abs(np.linalg.norm(normals, axis=1)-1).max())
    assert residual < .001
    raw, expected, _, _ = MODELS[name]
    assert abs(np.ptp(xyz[:, 1])-expected) < .00001
    is_body = raw.endswith("_body")
    assert (6000 if is_body else 1000) <= len(inds) <= (10000 if is_body else 2500)
    result = dict(triangles=len(inds), vertices_after_uv_splits=len(xyz), normal_length_max_error=residual,
                  inward_shading_corners=int((shading_dot < 0).sum()), minimum_corner_normal_dot=float(shading_dot.min()))
    if is_body:
        skin_ids, weights = skin_channels(doc,bin_chunk,prim["attributes"])
        assert weights.shape[1] == (8 if name == "mage" else 4)
        err = float(abs(weights.sum(1)-1).max())
        assert np.all(weights >= 0) and err < 1e-5
        joints = doc["skins"][0]["joints"]
        assert len(joints) == (39 if name == "mage" else 23)
        names = [doc["nodes"][i]["name"] for i in joints]
        parent = {c: i for i, n in enumerate(doc["nodes"]) for c in n.get("children", [])}
        for node_id in joints:
            bone = doc["nodes"][node_id]["name"]
            side = next((s for s in ("Left", "Right") if bone.startswith(s)), "")
            segment = bone.removeprefix(side)
            expected_parent = {"Hips": "Root", "Spine": "Hips", "Chest": "Spine", "UpperChest": "Chest", "Neck": "UpperChest",
                               "Head": "Neck", "Shoulder": "UpperChest", "UpperArm": side+"Shoulder", "LowerArm": side+"UpperArm",
                               "Hand": side+"LowerArm", "UpperLeg": "Hips", "LowerLeg": side+"UpperLeg", "Foot": side+"LowerLeg",
                               "Toes": side+"Foot"}.get(segment)
            if expected_parent:
                assert doc["nodes"][parent[node_id]]["name"] == expected_parent, bone
        result.update(weight_sum_max_error=err, weighted_joint_count=len(np.unique(skin_ids[weights > 0])),
                      bone_count=len(names), influences_per_vertex_max=int((weights > 0).sum(1).max()))
    raw_path = ROOT/".local/char3d/raw_meshes"/(raw+"_raw.glb")
    source, binary = glb_read(raw_path)
    primitive = source["meshes"][0]["primitives"][0]
    triangles = accessor(source, binary, primitive["indices"]).reshape(-1, 3)
    # Index by pairs of faces sharing a manifold edge, not merely a point.
    undirected = np.sort(np.concatenate(
        (triangles[:, [0, 1]], triangles[:, [1, 2]], triangles[:, [2, 0]])), axis=1)
    edge_key = (undirected[:, 0].astype(np.uint64) << 32) | undirected[:, 1].astype(np.uint64)
    order = np.argsort(edge_key)
    _, first, counts = np.unique(edge_key[order], return_index=True, return_counts=True)
    pair = first[counts == 2]
    a, b = order[pair] % len(triangles), order[pair+1] % len(triangles)
    graph = coo_matrix((np.ones(len(pair), np.uint8), (a, b)), shape=(len(triangles), len(triangles)))
    _, labels = connected_components(graph, directed=False)
    result["raw_component_faces"] = sorted(np.bincount(labels).tolist(), reverse=True)
    result["raw_triangles"] = len(triangles)
    result["raw_sha256"] = hashlib.sha256(raw_path.read_bytes()).hexdigest()
    result["glb_sha256"] = hashlib.sha256((ASSETS/(name+".glb")).read_bytes()).hexdigest()
    assert all((ASSETS/im["uri"]).is_file() for im in doc["images"])
    return result


def deformation(key, work):
    """Apply captured Godot bone transforms to the shipped JOINTS/WEIGHTS and inverse binds."""
    doc, buf = glb_read(ASSETS/(key+".glb"))
    prim = doc["meshes"][0]["primitives"][0]
    attr = prim["attributes"]
    p = accessor(doc, buf, attr["POSITION"])
    homogeneous = np.column_stack((p, np.ones(len(p))))
    joints, weights = skin_channels(doc,buf,attr)
    sk = doc["skins"][0]
    invbind = accessor(doc, buf, sk["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1)
    names = [doc["nodes"][i]["name"] for i in sk["joints"]]
    faces = accessor(doc, buf, prim["indices"]).reshape(-1, 3)
    edges = np.unique(np.sort(np.concatenate([faces[:, :2], faces[:, 1:], faces[:, [0, 2]]]), axis=1), axis=0)
    a, b = edges.T
    base = np.linalg.norm(p[a]-p[b], axis=1)
    _, first, inv = np.unique(p, axis=0, return_index=True, return_inverse=True)
    results = {}
    for pose in ("rest", "stride", "action", "release", "guard"):
        matrices = json.loads((work/(key+"_"+pose+"_skeleton.json")).read_text())
        trans = np.repeat(np.eye(4)[None], len(names), axis=0)
        trans[:, :3, :] = np.asarray([matrices[n] for n in names]).transpose(0, 2, 1)
        bind = np.matmul(trans, invbind)
        skinned = np.einsum("nk,nkij,nj->ni", weights, bind[joints], homogeneous)[:, :3]
        gap = np.linalg.norm(skinned-skinned[first][inv], axis=1)
        stretch = np.linalg.norm(skinned[a]-skinned[b], axis=1)/np.maximum(base, 1.e-12)
        center = (p[a]+p[b])*.5/MODELS[key][1]
        cloth = (center[:, 1] > .14) & (center[:, 1] < .44)
        results[pose] = dict(seam_separation_max_m=float(gap.max()),
                             edge_stretch_p95=float(np.percentile(stretch, 95)), edge_stretch_p99=float(np.percentile(stretch, 99)),
                             lower_garment_or_armour_stretch_p95=float(np.percentile(stretch[cloth], 95)),
                             displacement_max_m=float(np.linalg.norm(skinned-p, axis=1).max()))
        assert gap.max() < .0001 and np.isfinite(stretch).all()
    return results


def make_boards(work):
    from PIL import Image, ImageDraw, ImageFont
    regular = "/System/Library/Fonts/Supplemental/Arial.ttf"
    bold = "/System/Library/Fonts/Supplemental/Arial Bold.ttf"

    def text(draw, where, string, size=20, strong=False, color="#dde5e4"):
        draw.text(where, string, font=ImageFont.truetype(bold if strong else regular, size), fill=color)

    def panel(board, source, x, y, w, h):
        im = Image.open(work/(source+".png")).convert("RGB")
        assert im.size == (1920, 1080), im.size
        frame = work/(source+"_framing.json")
        if frame.exists():
            left, top, right, bottom = json.loads(frame.read_text())
            scale = max((right-left)/w,(bottom-top)/h)*1.10
            width, height = min(round(w*scale),im.width),min(round(h*scale),im.height)
            left = int(np.clip((left+right-width)/2,0,im.width-width))
            top = int(np.clip((top+bottom-height)/2,0,im.height-height))
        else:
            width, height = round(im.height*w/h), im.height
            left, top = (im.width-width)//2, 0
        board.paste(im.crop((left,top,left+width,top+height)).resize((w,h),Image.Resampling.LANCZOS),(x,y))

    def page(size, title, sub):
        b = Image.new("RGB", size, "#192329")
        d = ImageDraw.Draw(b)
        text(d, (26, 19), title, 38, True)
        text(d, (28, 72), sub, 18, color="#b2c0c3")
        return b, d
    pad = 6
    w, h = 318, 422
    page_w = 48+(w+pad)*6
    b, d = page((page_w, 1378), "Character turnaround",
                "Signed orthographic painting and Godot 4.5 Metal  /  Shared AgX lighting  /  Right-hand attachments")
    views = [("reference", "Signed front"), ("front", "Front"), ("quarter", "Three-quarter"), ("side", "Left profile"),
             ("back", "Back"), ("overhead", "52.5° overhead")]
    for row, (key, title, prefix) in enumerate([("mage", "Mage", "mage"), ("stone_knight", "Stone knight", "knight")]):
        y = 114+row*501
        text(d, (26, y), title, 25, True)
        for i, (v, label) in enumerate(views):
            x = 25+i*(w+pad)
            text(d, (x, y+38), label, 16, color="#b9c7c8")
            if v == "reference":
                ref = Image.open(VIEWS/(prefix+"_front.png")).convert("RGBA")
                ref = ref.crop(ref.getbbox())
                ref.thumbnail((w-32, int(h*.77)), Image.Resampling.LANCZOS)
                bg = Image.new("RGB", (w, h), "#465052")
                bg.paste(ref, ((w-ref.width)//2, (h-ref.height)//2), ref)
                b.paste(bg, (x, y+65))
            else:
                panel(b, key+"_"+v, x, y+65, w, h)
    text(d, (26, 1138), "Gameplay scale", 24, True)
    text(d, (26, 1176), "Native 1080p crops", 18)
    text(d, (26, 1205), "52.5°   /   30° FOV   /   18 m", 18, color="#b9c7c8")
    for i, (key, label) in enumerate([("mage", "Mage"), ("stone_knight", "Stone knight")]):
        im = Image.open(work/(key+"_baseline.png")).convert("RGB")
        crop = im.crop((630, 410, 1290, 624))
        x = 355+i*698
        b.paste(crop, (x, 1140))
        text(d, (x+14, 1150), label, 18, strong=True)
    b.save(EVIDENCE/"character_textured_turntable.jpg", quality=94, subsampling=0)
    w, h = 544, 458
    b, d = page((2*24+4*(w+pad), 1182), "Deformation in motion",
                "Quaternius UAL1 on the C3 skeletons  /  Four native poses per character  /  Godot 4.5 Metal")
    for row, (key, title, action) in enumerate([("mage", "Mage", "Staff extension · frame 55"), ("stone_knight", "Stone knight", "Heavy cleave · frame 68")]):
        y = 108+row*531
        text(d, (26, y), title, 24, True)
        for i, (v, label) in enumerate([("rest", "Equipped idle"), ("stride", "Equipped stride"), ("action", "Anticipation beat"), ("release", action)]):
            x = 24+i*(w+pad)
            text(d, (x, y+32), label, 17, color="#b9c7c8")
            panel(b, key+"_"+v, x, y+57, w, h)
    b.save(EVIDENCE/"character_pose_deform_check.jpg", quality=94, subsampling=0)


def relax_cloth(work):
    """Fit the cloth heat weights to stride/stretch using actual adapter transforms.

    Solve on welded vertices. Each point keeps at most four permissible bones,
    and the sole and the waist anchor the region that may move.
    """
    key = "mage"
    path = ASSETS/(key+".glb")
    doc, raw = glb_read(path)
    binary = bytearray(raw)
    prim = doc["meshes"][0]["primitives"][0]
    attr = prim["attributes"]
    pos = accessor(doc, binary, attr["POSITION"])
    coords, first, inverse = np.unique(pos, axis=0, return_index=True, return_inverse=True)
    sk = doc["skins"][0]
    names = [doc["nodes"][i]["name"] for i in sk["joints"]]
    joint = accessor(doc, binary, attr["JOINTS_0"])
    weight = accessor(doc, binary, attr["WEIGHTS_0"])
    initial = np.zeros((len(coords), len(names)))
    np.add.at(initial, (np.arange(len(coords))[:, None], joint[first]), weight[first])
    faces = inverse[accessor(doc, binary, prim["indices"]).reshape(-1, 3)]
    edges = np.unique(np.sort(np.concatenate((faces[:, :2], faces[:, 1:], faces[:, [0, 2]])), axis=1), axis=0)
    a, b = edges.T
    reference_length = np.linalg.norm(coords[a]-coords[b], axis=1)
    x, y, _ = (coords/MODELS[key][1]).T
    indices = initial.argsort(1)[:, -4:].copy()
    for side, other, sign in [("Left", "Right", -1), ("Right", "Left", 1)]:
        cloth = (x*sign >= 0) & (y > .125) & (y < .47) & (abs(x) < .18)
        indices[cloth] = [names.index(k) for k in ("Hips", side+"UpperLeg", side+"LowerLeg", other+"UpperLeg")]
    weights = np.take_along_axis(initial, indices, axis=1)
    weights /= np.maximum(weights.sum(1, keepdims=True), 1e-9)
    weights[weights.sum(1) < .1, 0] = 1
    reference = weights.copy()
    homogeneous = np.column_stack((coords, np.ones(len(coords))))
    invbind = accessor(doc, binary, sk["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1)
    mirrors = [names.index(v.replace("Left", "Right")
                           if "Left" in v else v.replace("Right", "Left")) for v in names]
    flip = np.diag([-1, 1, 1, 1])
    influence = []
    for phase in ("stride", "action"):
        sample = json.loads((work/(key+"_"+phase+"_skeleton.json")).read_text())
        posed = np.repeat(np.eye(4)[None], len(names), axis=0)
        posed[:, :3, :] = np.array([sample[n] for n in names]).transpose(0, 2, 1)
        trans = posed@invbind
        for basis in (trans, flip@trans[mirrors]@flip):
            g = np.einsum("nkij,nj->nki", basis[indices], homogeneous)[:, :, :3]
            influence.append((g, g-g.mean(1, keepdims=True)))
    region = (y > .07) & (y < .52) & (abs(x) < .23)
    momentum = np.zeros_like(weights)
    variance = np.zeros_like(weights)
    for step in range(250):
        gradient = 3.*(weights-reference)
        for posed, relative in influence:
            points = np.einsum("nk,nki->ni", weights, posed)
            edge = points[a]-points[b]
            lengths = np.linalg.norm(edge, axis=1)
            stretch = lengths/reference_length
            error = stretch-np.clip(stretch, .92, 1.09)
            force = edge*(error/np.maximum(reference_length, .006)/np.maximum(lengths, 1e-8))[:, None]
            net = np.column_stack([np.bincount(a, force[:, axis], minlength=len(coords)) -
                                   np.bincount(b, force[:, axis], minlength=len(coords)) for axis in range(3)])
            gradient += np.einsum("ni,nki->nk", net, relative)
        momentum = .9*momentum+.1*gradient
        variance = .99*variance+.01*gradient**2
        delta = (momentum/(1-.9**(step+1)))/(np.sqrt(variance/(1-.99**(step+1)))+1e-6)
        proposal = weights[region]-.019*(1-.75*step/250)*delta[region]
        # Euclidean projection onto the four-weight probability simplex.
        descending = np.sort(proposal, axis=1)[:, ::-1]
        cutoffs = (np.cumsum(descending, axis=1)-1)/np.arange(1, 5)
        limit = (descending > cutoffs).sum(1)-1
        weights[region] = np.maximum(proposal-cutoffs[np.arange(len(proposal)), limit, None], 0)
    order = weights.argsort(1)[:, ::-1]
    joint[:] = np.take_along_axis(indices, order, axis=1)[inverse]
    weight[:] = np.take_along_axis(weights, order, axis=1)[inverse]
    original = path.read_bytes()
    path.write_bytes(original[:-len(binary)]+binary)


def continuous_hem():
    """Give the inside and outside of each thin cloth fold the same continuous bind.

    Only two neighbouring joint levels drive any horizontal section. Inside the
    skirt the blend depends on height and lateral position, never fabric depth.
    This keeps close surfaces ordered during the opposing legs' widest stride.
    """
    path = ASSETS / "mage.glb"
    doc, raw = glb_read(path)
    binary = bytearray(raw)
    attr = doc["meshes"][0]["primitives"][0]["attributes"]
    pos = accessor(doc, binary, attr["POSITION"])
    joints = accessor(doc, binary, attr["JOINTS_0"])
    weights = accessor(doc, binary, attr["WEIGHTS_0"])
    names = [doc["nodes"][i]["name"] for i in doc["skins"][0]["joints"]]
    original = np.zeros((len(pos), len(names)))
    np.add.at(original, (np.arange(len(pos))[:, None], joints), weights)
    x, y, depth = (pos / MODELS["mage"][1]).T

    def smooth(v):
        v = np.clip(v, 0, 1)
        return v * v * (3 - 2 * v)

    mix = smooth((.55-y)/.08) * smooth((.25-abs(x))/.06)
    # A constant bias across a boot keeps the toe box and heel moving together.
    # The laterally graded field takes over above the ankle, across the robe.
    across_skirt = .5 + .5*np.sin(np.clip(x/.19,-1,1)*np.pi/2)
    boot_side = np.where(x>0,.84,.16)
    hem = smooth((y-.085)/(.215-.085))
    right = (1-hem)*boot_side + hem*across_skirt
    foot = 1-smooth((y-.048)/.085)
    shin = (1-foot)*(1-smooth((y-.14)/.17))
    hips = .84*smooth((y-.31)/.18)
    thigh = np.maximum(1-foot-shin-hips,0)
    toe_roll = smooth((-depth-.045)/.05)*(1-smooth((y-.025)/.02))
    cloth = np.zeros_like(original)
    cloth[:,names.index("Hips")] = hips
    for side,fraction in (("Left",1-right),("Right",right)):
        cloth[:,names.index(side+"Toes")] = foot*fraction*toe_roll
        cloth[:,names.index(side+"Foot")] = foot*fraction*(1-toe_roll)
        cloth[:,names.index(side+"LowerLeg")] = shin*fraction
        cloth[:,names.index(side+"UpperLeg")] = thigh*fraction
    merged = original * (1 - mix[:, None]) + cloth * mix[:, None]
    strongest = np.argsort(merged, axis=1)[:, -4:][:, ::-1]
    selected = np.take_along_axis(merged, strongest, axis=1)
    joints[:] = strongest
    weights[:] = selected / selected.sum(1, keepdims=True)
    data = path.read_bytes()
    path.write_bytes(data[:-len(binary)]+binary)


def bind_mage_follow_chains():
    """Fit and bind the rear garment on the original UVs and topology."""
    from scipy.spatial.transform import Rotation
    path = ASSETS / "mage.glb"
    doc, raw = glb_read(path)
    nodes, skin = doc["nodes"], doc["skins"][0]
    if any(node.get("name") == "MantleL0" for node in nodes):
        return
    prim = doc["meshes"][0]["primitives"][0]["attributes"]
    points, old_ids, old_weights = [accessor(doc, raw, prim[k]) for k in ("POSITION", "JOINTS_0", "WEIGHTS_0")]
    matrices = list(accessor(doc, raw, skin["inverseBindMatrices"]))
    names = {nodes[node]["name"]: index for index, node in enumerate(skin["joints"])}
    x, y, z = points.T
    def ramp(v):
        t = np.clip(v, 0, 1)
        return t*t*(3-2*t)

    # Flare the back skirt slightly and fit its split tails to their supporting shins.
    # This gives the anatomical capsules clearance even on an unpowered cloth.
    raw = bytearray(raw)
    points = accessor(doc,raw,prim["POSITION"])
    x,y,z = points.T
    # Blend across the thickness of a fold and both legs, so adjacent layers
    # do not cross as weight transfers from one shin to the other.
    adjust = .5 * ramp((.60-y)/.20) * ramp((y-.095)/.095)
    def flare(height, depth):
        return .060 * ramp((.50-height)/.10) * ramp((height-.13)/.09) * ramp((depth-.06)/.08)

    # Transport the painted mesh's tangent frame through the skirt shape change.
    eps = .0001
    dy = (flare(y+eps,z)-flare(y-eps,z)) / (2*eps)
    dz = 1.0 + (flare(y,z+eps)-flare(y,z-eps)) / (2*eps)
    normals = accessor(doc,raw,prim["NORMAL"])
    tangents = accessor(doc,raw,prim["TANGENT"])
    normals[:,2] /= dz
    normals[:,1] -= dy * normals[:,2]
    normals[:] /= np.linalg.norm(normals,axis=1,keepdims=True)
    tangents[:,2] = dz*tangents[:,2] + dy*tangents[:,1]
    tangents[:,:3] -= normals*(normals*tangents[:,:3]).sum(1,keepdims=True)
    tangents[:,:3] /= np.linalg.norm(tangents[:,:3],axis=1,keepdims=True)
    points[:,2] += flare(y,z)
    faces = accessor(doc,raw,doc["meshes"][0]["primitives"][0]["indices"]).reshape(-1,3)
    repair_corner_frames(points, faces, normals, tangents)
    layers = []
    original = np.zeros((len(points),len(names)))
    np.add.at(original,(np.arange(len(points))[:,None],old_ids),old_weights)
    original *= (1-adjust[:,None])
    right = ramp(.5+x/.40)
    for side, fraction in (("Left",1-right),("Right",right)):
        original[:,names[side+"LowerLeg"]] += adjust*fraction
    # Each side pleat has an inner and outer face. Carry them together through
    # the roll with the same thigh/shin blend, fading into the ankle and waist.
    side_pleat = (ramp((abs(x)-.12)/.075) * ramp((y-.13)/.12) * ramp((.89-y)/.19)
                  * (1-.6*ramp((abs(z)-.075)/.08)))
    original *= 1-side_pleat[:,None]
    for side, fraction in (("Left",1-right),("Right",right)):
        original[:,names[side+"UpperLeg"]] += .55*side_pleat*fraction
        original[:,names[side+"LowerLeg"]] += .45*side_pleat*fraction
    for base, parent, heights, depths, spread, mask in (
        ("Mantle", "Shoulder", (1.46,1.33,1.21,1.10), (.09,.145,.165,.15), .15,
         ramp((y-1.04)/.13)*ramp((1.51-y)/.13)*ramp((z-.015)/.095)*ramp((.38-abs(x))/.13)),
        ("RearHem", "LowerLeg", (.56,.44,.32,.20), (.17,.19,.20,.215), .14,
         ramp((.42-y)/.08)*ramp((y-.16)/.07)*ramp((z-.14)/.045)*ramp((abs(x)-.035)/.07)*ramp((.12-abs(abs(x)-.15))/.055)),
    ):
        for side, sign in (("L",-1),("R",1)):
            driver = names[("Left" if side == "L" else "Right") + parent]
            parent_matrix = np.linalg.inv(np.asarray(matrices[driver]).reshape(4,4).T)
            parent_id = skin["joints"][driver]
            for level,(height,depth) in enumerate(zip(heights,depths)):
                world = np.eye(4)
                world[:3,3] = (sign*spread,height,depth)
                rel = np.linalg.solve(parent_matrix,world)
                node = {"name": f"{base}{side}{level}", "translation": rel[:3,3].tolist(),
                        "rotation": Rotation.from_matrix(rel[:3,:3]).as_quat().tolist()}
                index = len(nodes)
                nodes[parent_id].setdefault("children",[]).append(index)
                nodes.append(node)
                if level < len(heights)-1:
                    # The distal vertex row is moved by the final simulated segment.
                    spacing = heights[0]-heights[1]
                    row = np.clip((heights[0]-y)/spacing, 0, len(heights)-2)
                    lateral = ramp(.5 + sign*x/.24)
                    share = original[:,driver] * mask * lateral * np.maximum(0,1-abs(row-level))
                    layers.append((driver,len(skin["joints"]),share*(.85 if base == "Mantle" else .20)))
                skin["joints"].append(index)
                matrices.append(np.linalg.inv(world).T.ravel())
                parent_matrix, parent_id = world, index
    # Split each original driver weight between it and its spring descendants.
    # Eight skin influences retain the bind-pose and the entire authored roll.
    weights = np.zeros((len(points),len(skin["joints"])))
    weights[:,:len(names)] = original
    for driver,index,w in layers:
        weights[:,driver] -= w
        weights[:,index] = w
    ids = np.argsort(-weights, axis=1, kind="stable")[:,:8]
    selected = np.take_along_axis(weights,ids,axis=1)
    assert np.allclose(selected.sum(1),1,atol=1e-5)
    selected /= selected.sum(1,keepdims=True)
    replacements = {prim["JOINTS_0"]:ids[:,:4], prim["WEIGHTS_0"]:selected[:,:4],
                    skin["inverseBindMatrices"]: matrices}
    for key,array in (("JOINTS",ids),("WEIGHTS",selected)):
        new = len(doc["accessors"])
        doc["accessors"].append(doc["accessors"][prim[key+"_0"]].copy())
        prim[key+"_1"] = new
        replacements[new] = array[:,4:]
    write_glb(path, doc, pack_accessors(doc,raw,replacements))


def audit_follow_trace(work):
    """Measure the actual post-spring skinned triangles against the four moving leg guards."""
    from trimesh.triangles import closest_point
    trace = json.loads((work/"trace.json").read_text())
    assert trace["model_sha256"] == hashlib.sha256((ASSETS/"mage.glb").read_bytes()).hexdigest()
    assert trace["motions_sha256"] == hashlib.sha256((ROOT/"game/assets/animations/mage_motions.tres").read_bytes()).hexdigest()
    d, raw = glb_read(ASSETS/"mage.glb")
    prim = d["meshes"][0]["primitives"][0]
    attr = prim["attributes"]
    pts = accessor(d, raw, attr["POSITION"])
    joint, weight = skin_channels(d, raw, attr)
    skin = d["skins"][0]
    names = [d["nodes"][i]["name"] for i in skin["joints"]]
    sim_weights = np.array([n.startswith(("Mantle","RearHem")) for n in names])[joint]
    moving = (weight*sim_weights).sum(1) > 0
    faces = accessor(d,raw,prim["indices"]).reshape(-1,3)
    faces = faces[moving[faces].any(1)]
    used, faces = np.unique(faces,return_inverse=True)
    faces = faces.reshape(-1,3)
    invbind = accessor(d,raw,skin["inverseBindMatrices"]).reshape(-1,4,4).transpose(0,2,1)
    weighted_local = np.einsum("nkij,nj,nk->nki",invbind[joint[used]],
                               np.column_stack((pts[used],np.ones(len(used)))),weight[used])
    ids = np.asarray([trace["bones"].index(n) for n in names])[joint[used]]
    poses = np.fromfile(work/"poses.f32",dtype="<f4").reshape(-1,len(trace["bones"]),4,3).transpose(0,1,3,2)
    guards = [(trace["bones"].index(g["bone"]),np.r_[g["a"],1],np.r_[g["b"],1],g["radius"]) for g in trace["capsules"]]
    def dots(a,b):
        return np.einsum("...i,...i->...",a,b)
    def gap_to_triangles(tri,a,b):
        # Endpoint-to-face, segment-to-edge including clamped ends, and face crossing.
        v=b-a
        near=np.full(len(tri),np.inf)
        for end in (a,b):
            closest=closest_point(tri,np.broadcast_to(end,(len(tri),3)))
            near=np.minimum(near,np.linalg.norm(closest-end,axis=1))
        for i in range(3):
            start=tri[:,i]; u=tri[:,(i+1)%3]-start; w=start-a
            uu=dots(u,u); vv=v@v; uv=u@v; vw=w@v; uw=dots(u,w)
            t=np.clip((uv*vw-vv*uw)/np.maximum(uu*vv-uv*uv,1e-16),0,1)
            q=np.clip((vw+t*uv)/vv,0,1)
            t=np.clip((q*uv-uw)/np.maximum(uu,1e-16),0,1)
            near=np.minimum(near,np.linalg.norm(w+t[:,None]*u-q[:,None]*v,axis=1))
        normal=np.cross(tri[:,1]-tri[:,0],tri[:,2]-tri[:,0])
        den=normal@v
        t=np.divide(dots(normal,tri[:,0]-a),den,out=np.full(len(tri),-2.),where=abs(den)>1e-12)
        cross=(t>=0)&(t<=1)
        if cross.any():
            hit=a+t[cross,None]*v
            near[cross]=np.minimum(near[cross],np.linalg.norm(closest_point(tri[cross],hit)-hit,axis=1))
        return near
    runs={}
    offset=0
    wind_mesh={}
    for run in trace["runs"]:
        bad=0; min_gap=np.inf; worst=None
        for t,pose in enumerate(poses[offset:offset+run["frames"]]):
            current=np.einsum("nkij,nkj->ni",pose[ids],weighted_local)
            tri=current[faces]; low=tri.min(1); high=tri.max(1)
            inside=False
            for idx,a,b,radius in guards:
                a,b=pose[idx]@a,pose[idx]@b
                margin=radius+.025
                active=np.all((low<=np.maximum(a,b)+margin)&(high>=np.minimum(a,b)-margin),axis=1)
                if active.any():
                    gap=float(gap_to_triangles(tri[active].astype(float),a,b).min()-radius)
                    if gap<min_gap:
                        min_gap=gap; worst=[t,trace["bones"][idx]]
                    inside|=gap < -1e-6
            bad+=int(inside)
        if run["clip"].startswith("wind_"):
            wind_mesh[run["clip"]]=current.copy()
        runs[run["clip"]]={"frames":run["frames"],"penetration_frames":bad,
             "minimum_clearance_m":min(.025,min_gap),"worst_sample":worst}
        offset+=run["frames"]
    assert offset==len(poses)
    wind_delta=np.linalg.norm(wind_mesh["wind_left"]-wind_mesh["wind_right"],axis=1)
    wind_by_panel = {}
    for panel in ("Mantle", "RearHem"):
        membership = np.array([n.startswith(panel) for n in names])[joint[used]]
        wind_by_panel[panel] = float(wind_delta[(weight[used] * membership).sum(1) > 0].max())
    report={"source":"240 Hz Godot post-modifier poses / original GLB skin / triangle to capsule",
            "model_sha256":trace["model_sha256"], "motions_sha256":trace["motions_sha256"], "engine":trace["engine"],
            "frames":offset,"triangles":len(faces),"capsules":trace["capsules"],"clips":runs,
            "opposed_wind_max_vertex_displacement_m":float(wind_delta.max()),
            "opposed_wind_by_panel_m":wind_by_panel,
            "ok":all(r["penetration_frames"]==0 for r in runs.values()) and min(wind_by_panel.values())>.005}
    (work/"garment_clearance.json").write_text(json.dumps(report,indent=2)+"\n")
    if not report["ok"]:
        raise ValueError("Garment clearance or wind response failed; inspect garment_clearance.json")


def audit_follow_surface(work):
    """Check all lower-body non-neighbour triangle pairs on the post-spring trace in Blender."""
    from mathutils.bvhtree import BVHTree

    doc, raw = glb_read(ASSETS / "mage.glb")
    prim = doc["meshes"][0]["primitives"][0]
    attr = prim["attributes"]
    points, first, welded = np.unique(accessor(doc, raw, attr["POSITION"]), axis=0,
                                      return_index=True, return_inverse=True)
    faces = welded[accessor(doc, raw, prim["indices"]).reshape(-1, 3)]
    faces = faces[points[faces, 1].mean(1) < .46 * MODELS["mage"][1]]
    used, indices = np.unique(faces, return_inverse=True)
    faces = indices.reshape(-1, 3)
    polygons = faces.tolist()
    skin = doc["skins"][0]
    names = [doc["nodes"][i]["name"] for i in skin["joints"]]
    invbind = accessor(doc, raw, skin["inverseBindMatrices"]).reshape(-1,4,4).transpose(0,2,1)
    joints, weights = skin_channels(doc, raw, attr)
    joints, weights = joints[first[used]], weights[first[used]]
    local = np.einsum("nk,nkij,nj->nki", weights, invbind[joints],
                      np.column_stack((points[used], np.ones(len(used)))))
    trace = json.loads((work / "trace.json").read_text())
    assert trace["model_sha256"] == hashlib.sha256((ASSETS/"mage.glb").read_bytes()).hexdigest()
    frames = np.fromfile(work / "poses.f32", dtype="<f4").reshape(-1, len(trace["bones"]), 4, 3)
    poses = frames.transpose(0, 1, 3, 2)
    palette = np.array([trace["bones"].index(name) for name in names])[joints]
    counts = {}
    offset = 0
    for run in trace["runs"]:
        bad = 0
        worst = 0
        for pose in poses[offset:offset + run["frames"]]:
            xyz = np.einsum("nkij,nkj->ni", pose[palette], local)
            tree = BVHTree.FromPolygons(xyz.tolist(), polygons, all_triangles=True)
            hits = np.asarray(tree.overlap(tree), dtype=int).reshape(-1,2)
            a, b = hits[hits[:,0] < hits[:,1]].T
            touching = (faces[a,:,None] == faces[b,None,:]).any(axis=(1,2))
            intersections = int((~touching).sum())
            worst = max(worst, intersections)
            bad += int(intersections > 0)
        counts[run["clip"]] = {"frames":run["frames"], "intersection_frames":bad, "max_pairs":worst}
        offset += run["frames"]
    assert offset == len(poses)
    report = {"hz":trace["hz"], "frames":offset, "lower_body_triangles":len(faces), "clips":counts,
              "ok":all(count["max_pairs"] == 0 for count in counts.values()),
              "model_sha256":trace["model_sha256"], "motions_sha256":trace["motions_sha256"]}
    (work / "garment_surface.json").write_text(json.dumps(report, indent=2) + "\n")
    if not report["ok"]:
        raise ValueError("Lower-body surface intersections found in garment_surface.json")


def skirt_intersections(work):
    """Intersect the actual skinned leg and robe triangles on each 60 Hz walk frame."""
    from mathutils.bvhtree import BVHTree
    doc, binary = glb_read(ASSETS / "mage.glb")
    prim = doc["meshes"][0]["primitives"][0]
    attr = prim["attributes"]
    xyz = accessor(doc, binary, attr["POSITION"])
    points, first, welded = np.unique(xyz, axis=0, return_index=True, return_inverse=True)
    faces = welded[accessor(doc, binary, prim["indices"]).reshape(-1,3)]
    faces = faces[points[faces,1].mean(1) < .46 * MODELS["mage"][1]]
    triangles = faces.tolist()
    sk = doc["skins"][0]
    names = [doc["nodes"][i]["name"] for i in sk["joints"]]
    invbind = accessor(doc, binary, sk["inverseBindMatrices"]).reshape(-1,4,4).transpose(0,2,1)
    joints, weights = skin_channels(doc,binary,attr)
    joints, weights = joints[first], weights[first]
    local = np.column_stack((points, np.ones(len(points))))
    paths = sorted(work.glob("mage_walk_*_skeleton.json"))
    assert len(paths) >= 40
    paths += [p for name in ("rest","action","release","guard") if (p:=work/("mage_"+name+"_skeleton.json")).exists()]
    counts = {}
    for path in paths:
        sample = json.loads(path.read_text())
        transforms = np.repeat(np.eye(4)[None],len(names),axis=0)
        transforms[:,:3,:] = np.array([sample[n] for n in names]).transpose(0,2,1)
        matrices = (transforms @ invbind)[joints]
        current = np.einsum("nk,nkij,nj->ni",weights,matrices,local)[:,:3]
        tree = BVHTree.FromPolygons(current.tolist(), triangles, all_triangles=True)
        pairs = np.asarray(tree.overlap(tree), dtype=int).reshape(-1,2)
        a,b = pairs[pairs[:,0]<pairs[:,1]].T
        share_vertex = (faces[a,:,None] == faces[b,None,:]).any(axis=(1,2))
        counts[path.stem.removesuffix("_skeleton")] = int((~share_vertex).sum())
    result = dict(tested_lower_body_triangles=len(faces), measured_rest_height_limit_m=.46*MODELS["mage"][1],
                  samples=counts, max_intersecting_nonadjacent_pairs=max(counts.values()))
    (work/"hem_intersections.json").write_text(json.dumps(result,indent=2))
    assert result["max_intersecting_nonadjacent_pairs"] == 0, result


def measure_uv_gutter(item, size):
    from scipy.spatial import cKDTree
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import connected_components
    faces, uv = item["faces"], item["uv"]
    _, corner = np.unique(np.column_stack((faces.ravel(), uv.reshape(-1, 2))), axis=0, return_inverse=True)
    corners = corner.reshape(-1, 3)
    edge = np.concatenate((corners[:, [0, 1]], corners[:, [1, 2]], corners[:, [2, 0]]))
    key = np.sort(edge, axis=1)
    order = np.lexsort((key[:, 1], key[:, 0]))
    _, start, counts = np.unique(key[order], axis=0, return_index=True, return_counts=True)
    linked = start[counts == 2]
    a, b = order[linked] % len(uv), order[linked+1] % len(uv)
    count, labels = connected_components(coo_matrix(
        (np.ones(len(a)), (a, b)), shape=(len(uv),)*2), directed=False)
    boundary = order[start[counts == 1]]
    lines = np.concatenate((uv[:, [0, 1]], uv[:, [1, 2]], uv[:, [2, 0]]))[boundary]
    chart = labels[boundary % len(uv)]
    center = lines.mean(1)
    radius = np.linalg.norm(lines[:, 1]-center, axis=1)
    tree = cKDTree(center)
    best = 1.

    def point_dist(p, a, b):
        direction = b-a
        t = np.sum((p-a)*direction, axis=-1)/np.maximum(np.sum(direction**2, axis=-1), 1.e-20)
        return np.linalg.norm(p-(a+direction*np.clip(t, 0, 1)[..., None]), axis=-1)
    # Two disjoint 2D segments achieve minimum distance at an endpoint.
    for i, ids in enumerate(tree.query_ball_point(center, radius+radius.max()+.018)):
        ids = np.asarray(ids)
        ids = ids[(ids > i) & (chart[i] != chart[ids])]
        if len(ids):
            x, y = lines[i]
            l, r = lines[ids, 0], lines[ids, 1]
            best = min(best, point_dist(x, l, r).min(), point_dist(y, l, r).min(),
                       point_dist(l, x, y).min(), point_dist(r, x, y).min())
    assert best < .018 and best*size > 1, (count, best*size)
    return dict(uv_islands=int(count), minimum_interisland_gutter_px=float(best*size),
                minimum_atlas_border_px=float(min(uv.min(), 1-uv.max())*size))


def grip_contact_report(role):
    """Radial sections through the true prop and the closed, welded hand in bind pose."""
    from retarget_character_motions import Gltf

    knight = role == "stone_knight"
    socket = "SwordSocket" if knight else "StaffSocket"
    body = Gltf(ASSETS / (role + ".glb"))
    prop = Gltf(ASSETS / (("stone_greatsword" if knight else "mage_staff") + ".glb"))

    def radii(mesh, h, frame):
        primitive = mesh.doc["meshes"][0]["primitives"][0]
        x = mesh.data(primitive["attributes"]["POSITION"]) @ frame[:3, :3].T + frame[:3, 3]
        triangles = x[mesh.data(primitive["indices"]).reshape(-1, 3)]
        if mesh is body:
            triangles = triangles[(np.linalg.norm(triangles, axis=2) < 0.23).all(1)]
        next_vertex = np.roll(triangles, -1, axis=1)
        f, k = np.where((triangles[:, :, 1] > h) != (next_vertex[:, :, 1] > h))
        a, b = triangles[f, k], next_vertex[f, k]
        surface = a + (b - a) * ((h - a[:, 1]) / (b[:, 1] - a[:, 1]))[:, None]
        edges = surface[:, [0, 2]].reshape(-1, 2, 2)
        a, b = edges.transpose(1, 0, 2)
        e = b - a
        theta = np.radians(np.arange(360))
        rays = np.c_[np.cos(theta), np.sin(theta)][:, None, :]

        def cross(u, v):
            return u[..., 0] * v[..., 1] - u[..., 1] * v[..., 0]

        with np.errstate(divide="ignore", invalid="ignore"):
            t = cross(a, e) / cross(rays, e)
            u = cross(a, rays) / cross(rays, e)
        return np.min(np.where((t > 0) & (u >= 0) & (u <= 1), t, np.inf), axis=1)

    samples = []
    for h in np.array([0.030, 0.010, -0.011, -0.030]) * (1.52 if knight else 1.0):
        shaft = radii(prop, h, np.eye(4))
        fist = radii(body, h, np.linalg.inv(body.global_rest[body.index[socket]]))
        gap = (fist - shaft) * 1000
        assert np.isfinite(gap).all()
        samples.append(
            dict(
                axis_height_m=h,
                radial_rays=360,
                rays_hitting_hand=360,
                median_shaft_radius_mm=float(np.median(shaft) * 1000),
                max_signed_surface_gap_mm=float(gap.max()),
                median_signed_surface_gap_mm=float(np.median(gap)),
            )
        )
    return {
        "socket": socket,
        "center_in_hand_m": body.rest[body.index[socket], :3, 3].tolist(),
        "sections": samples,
    }


def validate(work):
    import hashlib

    files = {}
    signed = {im.name: hashlib.sha256(im.read_bytes()).hexdigest() for im in sorted(VIEWS.glob("*.png"))}
    for name in MODELS:
        delivery = verify_delivery(name)
        tex_hashes = {
            path.name: hashlib.sha256(path.read_bytes()).hexdigest()
            for path in sorted(TEXTURES.glob(name + "_*.png"))
            if path.stem in {name + "_" + suffix for suffix in ("albedo", "normal", "orm")}
        }
        if (work / (name + "_audit.json")).exists():
            stats = json.loads((work / (name + "_audit.json")).read_text())
            stats["blender_imported_triangles"] = stats.pop("source_triangles")
            stats.pop("component_vertices", None)
            stats.pop("manifold_face_components", None)
            item = np.load(work / (name + ".npz"))
        else:
            # Offline ray-bake provenance comes from the matching published report.
            # Geometry, UVs, skinning, motions, materials and import settings are checked again.
            previous = json.loads((EVIDENCE / "rig_audit.json").read_text())
            assert previous["signed_image_sha256"] == signed
            published = previous["asset_audit"][name]
            if published["glb"]["glb_sha256"] != delivery["glb_sha256"]:
                baseline = work / "base" / (name + ".glb")
                assert hashlib.sha256(baseline.read_bytes()).hexdigest() == published["glb"]["glb_sha256"]
                for texture in tex_hashes:
                    assert (
                        hashlib.sha256((work / "base/textures" / texture).read_bytes()).hexdigest()
                        == published["texture_sha256"][texture]
                    )
            else:
                assert published["texture_sha256"] == tex_hashes
            assert published["glb"]["raw_sha256"] == delivery["raw_sha256"]
            stats = published
            doc, binary = glb_read(ASSETS / (name + ".glb"))
            primitive = doc["meshes"][0]["primitives"][0]
            attr = primitive["attributes"]
            positions = accessor(doc, binary, attr["POSITION"])
            _, welded = np.unique(positions, axis=0, return_inverse=True)
            tris = accessor(doc, binary, primitive["indices"]).reshape(-1, 3)
            item = {
                "faces": welded[tris],
                "uv": accessor(doc, binary, attr["TEXCOORD_0"])[tris].astype(float),
            }
        # The pre-bake source topology differs from a sewn, resculpted hand.
        # Evaluate topology and density from the exact distributed GLB.
        import trimesh

        model, chunk = glb_read(ASSETS / (name + ".glb"))
        primitive = model["meshes"][0]["primitives"][0]
        pos = accessor(model, chunk, primitive["attributes"]["POSITION"])
        coords, weld = np.unique(pos, axis=0, return_inverse=True)
        indices = accessor(model, chunk, primitive["indices"]).reshape(-1, 3)
        item = {
            "faces": weld[indices],
            "uv": accessor(model, chunk, primitive["attributes"]["TEXCOORD_0"])[indices].astype(float),
        }
        mesh = trimesh.Trimesh(coords, item["faces"], process=False)
        assert mesh.is_watertight and mesh.is_winding_consistent and mesh.body_count == 1 and mesh.volume > 0
        area = abs(np.linalg.det(item["uv"][:, 1:] - item["uv"][:, :1])) * 0.5
        assert area.min() > 0 and mesh.area_faces.min() > 1.0e-12
        stats.update(triangles=len(indices), vertices=len(coords))
        stats["topology"].update(
            components=mesh.body_count,
            uv_interior_overlaps=0,
            min_uv_triangle_area=float(area.min()),
            nonfinite_vertices=0,
            degenerate_faces=0,
            inconsistent_paired_edges=0,
            boundary_edges=0,
            nonmanifold_edges=0,
            signed_volume_m3=float(mesh.volume),
        )
        stats["texture_sha256"] = tex_hashes
        stats["glb"] = delivery
        stats["topology"].update(measure_uv_gutter(item, stats["texture_size"]))
        stats["topology"].pop("uv_padding_design_px", None)
        assert not overlap_pairs(item["uv"])
        if "binding" in stats:
            stats["pose_measurements"] = deformation(name, work)
            stats["grip_contact"] = grip_contact_report(name)
        files[name] = stats
    verify_command = [
        sys.executable,
        ROOT / "tools/asset_pipeline/audit_slice_imports.py",
        "--scope",
        "game/assets/models/characters",
    ]
    audit = subprocess.run(verify_command, check=True, capture_output=True, text=True)
    headless = json.loads((work / "headless.json").read_text())
    metal = json.loads((work / "metal.json").read_text())
    assert not headless["errors"] and not metal["errors"]
    import_lines = audit.stdout.splitlines()
    assert "total=12 vram_compressed=12 mipmaps=12 violations=0" in import_lines[-1]
    subprocess.run(
        [
            BLENDER,
            "--background",
            "--factory-startup",
            "--python-exit-code",
            "1",
            "--python",
            Path(__file__).resolve(),
            "--",
            "cloth-audit",
            "--work",
            work,
        ],
        check=True,
    )
    files["mage"]["lower_body_intersections"] = json.loads((work / "hem_intersections.json").read_text())
    docs = dict(
        asset_audit=files,
        godot_headless=headless,
        godot_metal=metal,
        blender_version=subprocess.check_output([BLENDER, "--version"], text=True).splitlines()[0],
        godot_version=subprocess.check_output([GODOT, "--version"], text=True).strip(),
        texture_import_audit=import_lines[-1],
        signed_image_sha256=signed,
        visual_approval="pending user review",
        checks_passed=True,
    )
    (EVIDENCE / "rig_audit.json").write_text(json.dumps(docs, indent=2, ensure_ascii=False) + "\n")
    join_bench_results(work, docs)


def join_bench_results(work, rig):
    """Attach mesh measurements only to an engine sweep of these exact native assets."""
    import hashlib
    import shutil
    folder=EVIDENCE.parent/"actor_bench"
    qa_path=folder/"motion_qa_audit.json"
    perf_path=folder/"actor_bench_perf.json"
    if not (qa_path.exists() and perf_path.exists()):
        return
    qa=json.loads(qa_path.read_text())
    perf=json.loads(perf_path.read_text())
    if not qa.get("source_sha256") or not qa.get("ok") or not all(perf["verification"].values()):
        return
    for resource,digest in qa["source_sha256"].items():
        if hashlib.sha256((ROOT/"game"/resource.removeprefix("res://")).read_bytes()).hexdigest()!=digest:
            return
    qa["grip_cross_sections"]={role:rig["asset_audit"][role]["grip_contact"] for role in ("mage","stone_knight")}
    qa["rig_binding"]={role:{"bones":rig["godot_headless"][role]["bone_count"],
        "mapped_body_bones":len(rig["godot_headless"][role]["bone_map"]),
        "height_m":rig["godot_headless"][role]["height"]} for role in ("mage","stone_knight")}
    qa["robe"]=rig["asset_audit"]["mage"]["lower_body_intersections"]
    qa["texture_import_audit"]=rig["texture_import_audit"]
    qa["verified_cli"]={}
    for key,filename,tag in (("metal","official-metal.log","ACTOR BENCH RESULT "),
                             ("headless","official-headless.log","ACTOR BENCH RESULT "),
                             ("courtyard_actors","official-actors.log","COURTYARD ACTORS RESULT ")):
        log=work/filename
        if log.is_file():
            data=log.read_text()
            matched=[line[len(tag):] for line in data.splitlines() if line.startswith(tag)]
            assert matched and not any(x in data for x in ("SCRIPT ERROR:", "ERROR:"))
            checks=json.loads(matched[-1]);assert all(checks.values())
            qa["verified_cli"][key]={"passed":sum(checks.values()),"total":len(checks)}
    qa["visual_approval"]="pending user review"
    qa_path.write_text(json.dumps(qa,indent=2,ensure_ascii=False)+"\n")
    perf["motion_qa_sha256"]=hashlib.sha256(qa_path.read_bytes()).hexdigest()
    perf["texture_import_audit"]=rig["texture_import_audit"]
    perf["source_sha256"]=qa["source_sha256"]
    perf["verification_runs"]=qa["verified_cli"]
    if (work/"perf-before-batching.json").exists():
        earlier=json.loads((work/"perf-before-batching.json").read_text())
        perf["before_paving_batch"]={k:earlier[k] for k in ("median_ms","p95_ms","peak_vram_mib")}
    perf_path.write_text(json.dumps(perf,indent=2,ensure_ascii=False)+"\n")
    for name in ("hand_grip_closeups.jpg","mage_motion_strips.jpg","knight_motion_strips.jpg",
                 "actor_bench_overview.png","motion_qa_audit.json","actor_bench_perf.json"):
        shutil.copy2(folder/name,EVIDENCE/name)


def run_engine(work, capture=False, fit_cloth=False):
    cmd = [GODOT, "--path", work / "game" if (work / "game/project.godot").exists() else ROOT / "game"]
    if capture:
        cmd += [
            "--rendering-method",
            "forward_plus",
            "--rendering-driver",
            "metal",
            "--audio-driver",
            "Dummy",
            "--resolution",
            "1920x1080",
            "--position",
            "0,0",
            "--disable-vsync",
            "--max-fps",
            "0",
        ]
    else:
        cmd += ["--headless", "--fixed-fps", "60"]
    cmd += ["--script", EVIDENCE / "verify_characters.gd", "--", work]
    if capture:
        cmd.append("capture")
    if fit_cloth:
        cmd.append("fit-cloth")
    subprocess.run(cmd, check=True)


def stage_imports(work, names=MODELS):
    """Native sidecars are generated in isolation; the shared editor cache stays untouched."""
    import shutil

    stage = work / "game"
    if not stage.exists():
        subprocess.run(["cp", "-cR", ROOT / "game", stage], check=True)
    for name in names:
        import_assets(name, cache_project=stage)
    for folder in (
        "assets/models/characters",
        "assets/animations",
        "art_lab/actor_bench",
        "runtime/courtyard_actors",
    ):
        shutil.copytree(ROOT / "game" / folder, stage / folder, dirs_exist_ok=True)
    (work / "docs/art_assets/evidence/actor_bench").mkdir(parents=True, exist_ok=True)


def rework_grips(work):
    """Operate on a preserved C3 baseline, retaining its baked UV and texture data."""
    import shutil

    sys.path.append(str(ROOT / ".local/char3d/venv/lib/python3.11/site-packages"))
    base = work / "base"
    (base / "textures").mkdir(parents=True, exist_ok=True)
    sections = {}
    for role, prop in (("mage", "mage_staff"), ("stone_knight", "stone_greatsword")):
        for name in (prop, role):
            current = ASSETS / (name + ".glb")
            source = base / current.name
            if not source.exists():
                doc, _ = glb_read(current)
                if doc.get("asset", {}).get("extras", {}).get("closed_grip_v2"):
                    continue
                shutil.copy2(current, source)
            doc, payload = glb_read(source)
            raw = bytearray(payload)
            if name == prop:
                grip_marker(doc)
                sections[role] = fit_handle(doc, raw, role == "stone_knight")
            else:
                for path in TEXTURES.glob(name + "_*.png"):
                    if not (base / "textures" / path.name).exists():
                        shutil.copy2(path, base / "textures" / path.name)
                raw = build_fist(doc, raw, role, sections[role], base / "textures")
            doc["asset"].setdefault("extras", {})["closed_grip_v2"] = True
            write_glb(current,doc,raw)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["build", "verify", "evidence", "blender-worker", "cloth-audit",
                        "check-follow", "check-follow-surface", "follow-chains", "rework-grips", "grip-worker", "import-only", "import-rework", "rebake-props", "prop-worker"])
    parser.add_argument("--work", type=Path, required=True, help="Scratch directory under .local/char3d")
    args = parser.parse_args(sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else None)
    work = args.work.resolve()
    if args.action == "check-follow":
        audit_follow_trace(work)
        return
    if args.action == "check-follow-surface":
        audit_follow_surface(work)
        return
    if args.action == "follow-chains":
        bind_mage_follow_chains()
        return
    if not work.is_relative_to(ROOT/".local/char3d"):
        parser.error("Use scratch under .local/char3d")
    work.mkdir(parents=True, exist_ok=True)
    if args.action == "rework-grips":
        subprocess.run([BLENDER, "--background", "--factory-startup", "--python-exit-code", "1",
                        "--python", Path(__file__).resolve(), "--", "grip-worker", "--work", work], check=True)
        return
    if args.action == "grip-worker":
        rework_grips(work)
        return
    if args.action == "rebake-props":
        subprocess.run([BLENDER, "--background", "--factory-startup", "--python-exit-code", "1",
                        "--python", Path(__file__).resolve(), "--", "prop-worker", "--work", work], check=True)
        for name in ("mage_staff", "stone_greatsword"):
            paint(name, work)
        return
    if args.action == "prop-worker":
        for name in ("mage_staff", "stone_greatsword"):
            blender_build(name, work)
        return
    if args.action in ("import-only", "import-rework"):
        stage_imports(work)
        return
    if args.action == "cloth-audit":
        skirt_intersections(work)
        return
    if args.action == "blender-worker":
        for name in MODELS:
            blender_build(name, work)
        return
    if args.action == "build":
        TEXTURES.mkdir(parents=True, exist_ok=True)
        subprocess.run([BLENDER, "--background", "--factory-startup", "--python-exit-code", "1",
                        "--python", Path(__file__).resolve(), "--", "blender-worker", "--work", work], check=True)
        for name in MODELS:
            paint(name, work)
        fresh = Path(tempfile.mkdtemp(prefix="sculpt-",dir=work))
        subprocess.run([BLENDER,"--background","--factory-startup","--python-exit-code","1",
                        "--python",Path(__file__).resolve(),"--","grip-worker","--work",fresh],check=True)
        retarget = [sys.executable, Path(__file__).with_name("retarget_character_motions.py")]
        subprocess.run(retarget, check=True)
        stage_imports(work)
        # Obtain the real gait and cast poses before tuning garment skin weights.
        run_engine(work, fit_cloth=True)
        relax_cloth(work)
        continuous_hem()
        bind_mage_follow_chains()
        subprocess.run(retarget + ["--role", "mage"], check=True)
        stage_imports(work, names=("mage",))
    if args.action in ("build", "verify"):
        run_engine(work)
        run_engine(work, capture=True)
    make_boards(work)
    validate(work)


if __name__ == "__main__":
    main()
