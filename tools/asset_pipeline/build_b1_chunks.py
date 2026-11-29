"""Cut the rest carriers, export with Blender 4.5 and audit the files on disk.

uv run --python 3.11 --with bpy==4.5.3 --with manifold3d --with scipy python tools/asset_pipeline/build_b1_chunks.py
Append --verify-only to audit an existing export. Coordinates on disk are Godot Y-up metres.
"""

import argparse
import json
import re
import struct
from collections import defaultdict, deque
from pathlib import Path

import bpy
import manifold3d as mf
import numpy as np
from scipy.spatial import ConvexHull

GAME = Path(__file__).resolve().parents[2] / "game"
OUT = GAME / "art_kit/chunks"
FAMILY = GAME / "art_kit/families"
SLOTS = ["exterior", "fracture"]
# Bisectors are shared closed half-spaces. Each collision hull stays in its own cell.
SEEDS = {
    "F03_arc_chunks": [
        (-0.89, 0, 0.02),
        (-0.65, 0, 0.10),
        (-0.34, 0, 0.06),
        (-0.06, 0, 0.12),
        (0.27, 0, 0.09),
        (0.60, 0, 0.13),
        (0.87, 0, 0.04),
    ],
    "F08_panel_chunks": [
        (-2.56, 0.63, 0),
        (-1.30, 0.48, 0),
        (-0.08, 0.63, 0),
        (1.18, 0.51, 0),
        (2.48, 0.65, 0),
        (-2.20, 2.03, 0),
        (-0.79, 1.72, 0),
        (0.76, 2.10, 0),
        (2.29, 2.26, 0),
    ],
    "H01_block_chunks": [
        (-0.32, -0.23, -0.21),
        (0.22, -0.29, 0.10),
        (-0.25, 0.20, 0.29),
        (0.33, 0.23, 0.14),
        (-0.02, 0.22, -0.31),
    ],
}


class GLB:
    """Read indexed triangle data directly, including attribute strides and material splits."""

    def __init__(self, path):
        data = path.read_bytes()
        magic, version, length, size, kind = struct.unpack_from("<4sIII4s", data)
        assert (magic, version, length, kind) == (b"glTF", 2, len(data), b"JSON")
        self.doc = json.loads(data[20 : 20 + size])
        self.blob = data[28 + size :]

    def array(self, index):
        acc = self.doc["accessors"][index]
        view = self.doc["bufferViews"][acc["bufferView"]]
        dtype = np.dtype(
            {5121: "u1", 5123: "<u2", 5125: "<u4", 5126: "<f4"}[acc["componentType"]]
        )
        cols = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[acc["type"]]
        offset = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
        return np.ndarray(
            (acc["count"], cols),
            dtype,
            self.blob,
            offset,
            (view.get("byteStride", cols * dtype.itemsize), dtype.itemsize),
        )

    def mesh(self, name):
        node = next(n for n in self.doc["nodes"] if n["name"] == name)
        assert not {"rotation", "scale", "matrix"}.intersection(node)
        return self.doc["meshes"][node["mesh"]]["primitives"], np.array(
            node.get("translation", [0, 0, 0])
        )


def weld(vertices, triangles):
    pts, inverse = np.unique(vertices, axis=0, return_inverse=True)
    return pts, inverse[triangles]


def moments(pts, faces):
    a, b, c = pts[faces].transpose(1, 0, 2)
    six_volumes = np.einsum("ij,ij->i", a, np.cross(b, c))
    volume = six_volumes.sum() / 6
    assert volume > 0
    return volume, (six_volumes @ (a + b + c)) / (24 * volume)


def edge_uses(tris):
    uses = defaultdict(list)
    for i, tri in enumerate(tris):
        for a, b in zip(tri, np.roll(tri, -1)):
            uses[min(a, b), max(a, b)].append((i, a < b))
    return uses


def orient_solid(pts, tris):
    # F03's two skins have the same winding in the source. Orient the sewn shell.
    neighbours = [[] for _ in tris]
    for (i, a), (j, b) in edge_uses(tris).values():
        neighbours[i].append((j, a == b))
        neighbours[j].append((i, a == b))
    flips = {0: False}
    queue = deque([0])
    while queue:
        i = queue.popleft()
        for j, opposite in neighbours[i]:
            flip = flips[i] ^ opposite
            if j not in flips:
                flips[j] = flip
                queue.append(j)
            assert flips[j] == flip
    assert len(flips) == len(tris)
    tris = np.array([tri[::-1] if flips[i] else tri for i, tri in enumerate(tris)])
    a, b, c = pts[tris].transpose(1, 0, 2)
    if np.einsum("ij,ij->", a, np.cross(b, c)) < 0:
        tris = tris[:, ::-1]
    return solid(pts, tris)


def solid(pts, tris):
    mesh = mf.Mesh64(
        np.ascontiguousarray(pts, dtype=np.float64),
        np.ascontiguousarray(tris, dtype=np.uint64),
    )
    shape = mf.Manifold(mesh)
    assert shape.status() == mf.Error.NoError and shape.volume() > 0
    return shape


def carrier(template):
    if template.startswith("H01"):
        return mf.Manifold.cube((1, 1, 1), center=True), {
            "primitive": "unit_box",
            "size_m": [1, 1, 1],
        }
    arc = template.startswith("F03")
    name, variant = (
        ("F03_arc_blade", "wide_crescent") if arc else ("F08_open_veil", "FlatVeil")
    )
    path = FAMILY / name / (name + ".glb")
    glb = GLB(path)
    [p], origin = glb.mesh(variant)
    assert not np.any(origin)
    attrs = p["attributes"]
    pts = glb.array(attrs["POSITION"]).astype(float)
    tris = glb.array(p["indices"]).reshape(-1, 3)
    uv = glb.array(attrs["TEXCOORD_1"])
    if arc:
        # Boundary rails on both sheets meet at each tip. Close only the trailing lip.
        front = glb.array(attrs["COLOR_0"])[:, 0] > 0.5
        rails = []
        for side in (front, ~front):
            ids = np.where(
                side & ((uv[:, 1] == 0) | (uv[:, 0] == 0) | (uv[:, 0] == 1))
            )[0]
            rails.append(ids[np.argsort(uv[ids, 0])])
        assert len(rails[0]) == len(rails[1]) == 97
        extra = []
        for a, b, c, d in zip(rails[0][:-1], rails[0][1:], rails[1][1:], rails[1][:-1]):
            if not np.array_equal(pts[b], pts[c]):
                extra.append([a, b, c])
            if not np.array_equal(pts[a], pts[d]):
                extra.append([a, c, d])
        tris = np.vstack((tris, extra))
    else:
        # FlatVeil has three joined panels, each originally capped at its two selvages.
        # Remove paired internal caps before welding, retaining both full exterior skins.
        u, counts = np.unique(uv[:, 0], return_counts=True)
        shared = u[counts == 4 * len(np.unique(uv[:, 1]))]
        assert len(shared) == 2
        face_u = uv[tris, 0]
        tris = tris[
            ~(
                (face_u.max(axis=1) == face_u.min(axis=1))
                & np.isin(face_u[:, 0], shared)
            )
        ]
    shape = orient_solid(*weld(pts, tris))
    return shape, {
        "scene": "res://" + path.relative_to(GAME).as_posix(),
        "mesh_node": variant,
        "pose": "rest",
        "morph_weights": 0,
    }


def cell_planes(seeds, i):
    for j, other in enumerate(seeds):
        if i == j:
            continue
        direction = other - seeds[i]
        direction /= np.linalg.norm(direction)
        yield j, direction, direction @ ((other + seeds[i]) / 2)


def cut(shape, seeds, i):
    for _, n, d in cell_planes(seeds, i):
        shape = shape.trim_by_plane(-n, -d)
    assert len(shape.decompose()) == 1 and shape.genus() == 0
    mesh = shape.to_mesh64()
    pts = np.asarray(mesh.vert_properties)[:, :3]
    return pts, np.asarray(mesh.tri_verts, dtype=int)


def seam_labels(pts, faces, seeds, i):
    labels = np.full(len(faces), -1)
    for j, n, d in cell_planes(seeds, i):
        on_plane = np.abs(pts @ n - d) < 2e-7
        labels[on_plane[faces].all(axis=1)] = j
    return labels


def collision_hull(pts):
    # Keep support extrema, then refine the most distant remaining hull vertex.
    # All retained points belong to the true hull and satisfy every bounding seam.
    boundary = pts[ConvexHull(pts).vertices]
    dirs = np.array([v for v in np.ndindex(3, 3, 3) if v != (1, 1, 1)]) - 1
    chosen = list(np.unique(np.argmax(boundary @ dirs.T, axis=0)))
    while len(chosen) < 56:
        hull = ConvexHull(boundary[chosen])
        distances = (boundary @ hull.equations[:, :3].T + hull.equations[:, 3]).max(
            axis=1
        )
        if distances.max() < 0.0007:
            break
        chosen.append(int(distances.argmax()))
    return boundary[chosen]


def blender_xyz(p):
    return (p[0], -p[2], p[1])


def blender_piece(name, pts, faces, center, slots, materials):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([blender_xyz(v - center) for v in pts], [], faces.tolist())
    for material in materials:
        mesh.materials.append(material)
    uv = mesh.uv_layers.new(name="metres")
    # Project in template coordinates so texture phase survives separating a shard.
    for poly, slot in zip(mesh.polygons, slots):
        poly.material_index = int(slot)
        tri = pts[faces[poly.index]]
        normal = np.cross(tri[1] - tri[0], tri[2] - tri[0])
        u, v = [(2, 1), (0, 2), (0, 1)][np.argmax(abs(normal))]
        for loop in poly.loop_indices:
            point = pts[mesh.loops[loop].vertex_index]
            uv.data[loop].uv = (point[u], -point[v])
    assert not mesh.validate()
    obj = bpy.data.objects.new(name, mesh)
    obj.location = blender_xyz(center)
    bpy.context.collection.objects.link(obj)


def measure_seams(pts, tris, labels):
    result = {}
    for j in np.unique(labels[labels >= 0]):
        tri = pts[tris[labels == j]]
        area = (
            np.linalg.norm(
                np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]), axis=1
            )
            / 2
        )
        result[int(j)] = (
            area.sum(),
            np.average(tri.mean(axis=1), axis=0, weights=area),
        )
    return result


def write_shape(path, points):
    values = ", ".join(format(v, ".9g") for v in points.ravel())
    path.write_text(
        '[gd_resource type="ConvexPolygonShape3D" format=3]\n\n[resource]\n'
        "margin = 0.0005\npoints = PackedVector3Array(" + values + ")\n"
    )


def build(name, shape, source, seeds):
    assert bpy.app.version[:2] == (4, 5)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    materials = [bpy.data.materials.new(slot) for slot in SLOTS]
    materials[0].diffuse_color = (0.32, 0.32, 0.32, 1)
    materials[1].diffuse_color = (0.48, 0.48, 0.48, 1)
    dest = OUT / name
    (dest / "collision").mkdir(parents=True, exist_ok=True)
    pieces, edges = [], []
    for i in range(len(seeds)):
        pts, tris = cut(shape, seeds, i)
        labels = seam_labels(pts, tris, seeds, i)
        volume, center = moments(pts, tris)
        node = f"chunk_{i:02d}"
        blender_piece(node, pts, tris, center, labels >= 0, materials)
        collision = "collision/" + node + ".tres"
        write_shape(dest / collision, collision_hull(pts) - center)
        pieces.append(
            {
                "id": node,
                "mesh_node": node,
                "mass_ratio": volume / shape.volume(),
                "volume_m3": volume,
                "center_of_mass": center.tolist(),
                "collision_shape": "res://"
                + (dest / collision).relative_to(GAME).as_posix(),
            }
        )
        for j, (area, pos) in measure_seams(pts, tris, labels).items():
            if j > i:
                edges.append(
                    {
                        "a": node,
                        "b": f"chunk_{j:02d}",
                        "area_m2": area,
                        "center": pos.tolist(),
                    }
                )
    pieces[-1]["mass_ratio"] = 1.0 - sum(p["mass_ratio"] for p in pieces[:-1])
    result = bpy.ops.export_scene.gltf(
        filepath=str(dest / (name + ".glb")),
        export_format="GLB",
        export_yup=True,
        export_animations=False,
        export_texcoords=True,
        export_normals=True,
        export_tangents=True,
    )
    assert result == {"FINISHED"}
    data = {
        "id": name,
        "source": source,
        "frame": "Godot Y-up, metres, carrier-local",
        "geometry_origin": "mesh node and collision origin at chunk center_of_mass",
        "mesh": "res://" + (dest / (name + ".glb")).relative_to(GAME).as_posix(),
        "material_slots": SLOTS,
        "volume_m3": shape.volume(),
        "chunks": pieces,
        "edges": edges,
    }
    (dest / "manifest.json").write_text(json.dumps(data, indent=2) + "\n")


def audit(name, shape, source, seeds):
    dest = OUT / name
    manifest = json.loads((dest / "manifest.json").read_text())
    glb = GLB(dest / (name + ".glb"))
    pieces = manifest["chunks"]
    assert manifest["source"] == source and manifest["id"] == name
    assert len(pieces) == len(glb.doc["nodes"]) == len(seeds)
    assert sum(p["mass_ratio"] for p in pieces) == 1.0
    seams, solids = {}, []
    for i, piece in enumerate(pieces):
        prims, center = glb.mesh(piece["mesh_node"])
        assert np.allclose(center, piece["center_of_mass"], atol=2e-7, rtol=0)
        vertices, triangles, slots = [], [], []
        assert [glb.doc["materials"][p["material"]]["name"] for p in prims] == SLOTS
        for slot, p in enumerate(prims):
            local = glb.array(p["attributes"]["POSITION"]).astype(float)
            tris = glb.array(p["indices"]).reshape(-1, 3).astype(int)
            triangles.extend(tris + len(vertices))
            vertices.extend(local + center)
            slots.extend([slot] * len(tris))
            for attribute in ("TEXCOORD_0", "NORMAL", "TANGENT"):
                assert np.isfinite(glb.array(p["attributes"][attribute])).all()
        pts, tris = weld(vertices, triangles)
        # Test the actual triangles, after welding glTF's normal/UV/material splits.
        for uses in edge_uses(tris).values():
            assert len(uses) == 2 and uses[0][1] != uses[1][1]
        a, b, c = pts[tris].transpose(1, 0, 2)
        assert np.min(np.linalg.norm(np.cross(b - a, c - a), axis=1)) > 1e-13
        volume, com = moments(pts, tris)
        assert np.allclose(com, center, atol=3e-7, rtol=0)
        assert np.isclose(volume, piece["volume_m3"], rtol=2e-6)
        assert np.isclose(volume / shape.volume(), piece["mass_ratio"], rtol=2e-6)
        shard = solid(pts, tris)
        assert len(shard.decompose()) == 1 and shard.genus() == 0
        solids.append(shard)
        labels = seam_labels(pts, tris, seeds, i)
        assert np.array_equal(labels >= 0, slots)
        for j, seam in measure_seams(pts, tris, labels).items():
            seams[i, j] = seam
        path = GAME / piece["collision_shape"].removeprefix("res://")
        packed = re.search(r"points = PackedVector3Array\(([^)]+)\)", path.read_text())[
            1
        ]
        hp = np.fromstring(packed, sep=",").reshape(-1, 3) + center
        hull = ConvexHull(hp)
        assert len(hull.vertices) == len(hp) <= 56 and hull.volume > 0
        for _, n, d in cell_planes(seeds, i):
            assert np.max(hp @ n - d) < 3e-7
        # A displaced proxy can have the correct volume while missing the mesh.
        full = ConvexHull(pts)
        assert (hp @ full.equations[:, :3].T + full.equations[:, 3]).max() < 3e-7
        assert hull.volume / full.volume > 0.975
    edges = {(p["a"], p["b"]) for p in manifest["edges"]}
    assert len(edges) == len(manifest["edges"]) and len(seams) == len(edges) * 2
    for edge in manifest["edges"]:
        i, j = (int(edge[k].split("_")[1]) for k in ("a", "b"))
        assert i < j
        for a, b in [(i, j), (j, i)]:
            area, pos = seams[a, b]
            assert np.isclose(edge["area_m2"], area, rtol=3e-5)
            assert np.allclose(pos, edge["center"], atol=5e-6)
    # Disjoint Voronoi interiors let us sum intersections without a fragile coplanar union.
    overlap = sum((s ^ shape).volume() for s in solids)
    error = (
        shape.volume() + sum(s.volume() for s in solids) - 2 * overlap
    ) / shape.volume()
    assert abs(error) < 2e-6, error
    print(
        f"{name}: {len(solids)} closed solids, {len(edges)} seams, sum=1.0, "
        f"relative symmetric difference {error:.2g}",
        flush=True,
    )


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--verify-only", action="store_true")
    args = parser.parse_args()
    for template, locations in SEEDS.items():
        parent, reference = carrier(template)
        seeds = np.array(locations, dtype=float)
        if not args.verify_only:
            build(template, parent, reference, seeds)
        audit(template, parent, reference, seeds)
