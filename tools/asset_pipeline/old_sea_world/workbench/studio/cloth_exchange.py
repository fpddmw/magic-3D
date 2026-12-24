"""Fabric high / game / free surface handoff for the studio movement-1 bundle.

Fixed barycentric weights transfer the displacement of the thin proxy. The
reference point keeps its sculpted offset, even on facings and piping.
"""

import hashlib
import json
import struct

import bpy
import numpy as np
from mathutils import Quaternion, Vector
from mathutils.bvhtree import BVHTree
from mathutils.geometry import barycentric_transform

from . import multires as mr
from . import native, tailoring, wardrobe
from .rig import dump, write
from .surface import MM


def proxy(scene, src, d, p, index):
    # Preserve endpoints and the two sides of a slit. An open mesh must not
    # acquire a fictitious edge between the two lips in the reduced surface.
    mesh = src.data
    pos = np.ascontiguousarray(mr.points(mesh), dtype="f")
    ns = np.ascontiguousarray(mr.get(mesh.vertices, "normal", "<f4", 3))
    locks = np.where(d["pins"] > 0, 1, 0).astype(np.uint8)
    border = np.array(wardrobe.boundary(d["tri"]))
    locks[border.ravel()] = 1
    # Lock distributed interior samples too. Locking only the perimeter can
    # leave an entire hanging sheet spanned by long, unsupported triangles.
    grid = np.floor(pos / (float(p.get("support_mm", 72)) * 0.001))
    locks[np.unique(grid, axis=0, return_index=True)[1]] = 1
    ratio = p.get("proxy_ratio", 0.029)
    original = wardrobe.boundary(d["tri"])
    while True:
        tri = wardrobe.reduce_patch(pos, ns, d["tri"], locks, ratio)
        # Simplification can return a pair of opposed triangles. Protect
        # the offending vertices and increase density, never just delete one.
        groups, count = np.unique(np.sort(tri, axis=1), axis=0, return_counts=True)
        if count.max() == 1:
            try:
                if wardrobe.boundary(tri) == original:
                    break
            except ValueError:
                pass
        else:
            locks[groups[count > 1].ravel()] = 1
        ratio *= 1.55
        if ratio > 0.25:
            raise ValueError("代理拓扑不稳，请调整原裁片和支撑网距")
    keep, inv = np.unique(tri, return_inverse=True)
    tri = inv.reshape(-1, 3)
    points = pos[keep]
    tree = BVHTree.FromPolygons(points, tri, all_triangles=True)
    indices = np.empty((len(pos), 3), dtype=int)
    weights = np.empty((len(pos), 3))
    basis = list(map(Vector, np.eye(3)))
    for j, point in enumerate(pos):
        hit, _, k, _ = tree.find_nearest(point)
        f = tri[k]
        indices[j] = f
        weights[j] = barycentric_transform(hit, *map(Vector, points[f]), *basis)
    weights = np.maximum(weights, 0)
    weights /= weights.sum(axis=1, keepdims=True)
    indices[keep] = np.arange(len(keep))[:, None]
    weights[keep] = [1, 0, 0]
    if not np.isfinite(weights).all():
        raise ValueError("代理退化，请调整分辨率")
    proxy = native.mesh(scene, "Proxy." + p["name"], points * MM, tri, [])
    proxy.hide_render = True
    proxy.hide_set(True)
    proxy.display_type = "WIRE"
    edges = mr.get(proxy.data.edges, "vertices", "<i4", 2)
    # Bone rest axes coincide with Blender world axes. JSON is glTF metres.
    xyz = points[:, [0, 2, 1]] * [1, 1, -1]
    prefix = f"Sheet{index}_"
    group = dict(
        prefix=prefix,
        anchor=p["owner"],
        points=xyz.round(7).tolist(),
        edges=edges.tolist(),
        pins=d["pins"][keep].tolist(),
        dynamic=p["dynamic"],
        key="fabric." + p["name"],
    )
    return group, indices, weights, keep, tri


def bake(scene, src, dst, count, file):
    """Real tangent bake onto just the front island. Backs and trims have separate uses."""
    mesh = dst.data
    faces = [list(f.vertices) for f in list(mesh.polygons)[:count]]
    obj = native.mesh(scene, "Bake surface", mr.points(mesh) * MM, faces, [])
    mat = native.material("烘焙 · " + src.name, [0.45] * 3)
    obj.data.materials.append(mat)
    uv = obj.data.uv_layers.new(name="OS.Paper")
    coords = mr.get(mesh.uv_layers[0].data, "uv", "<f4", 2)[: len(uv.data)]
    uv.data.foreach_set("uv", coords.ravel())
    image = bpy.data.images.new(file.stem, 1024, 1024, alpha=False, is_data=True)
    image.colorspace_settings.name = "Non-Color"
    node = mat.node_tree.nodes.new("ShaderNodeTexImage")
    node.image = image
    mat.node_tree.nodes.active = node
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 1
    try:
        with mr.active(obj, src):
            bpy.ops.object.bake(
                type="NORMAL",
                normal_space="TANGENT",
                use_selected_to_active=True,
                cage_extrusion=0.004,
                max_ray_distance=0.011,
                margin=6,
                use_clear=True,
            )
        image.filepath_raw = str(file)
        image.file_format = "PNG"
        image.save()
    finally:
        mr.discard(obj)
        bpy.data.materials.remove(mat)
        bpy.data.images.remove(image)


def skeleton(scene, recipe, groups):
    arm = bpy.data.armatures.new("Studio")
    obj = bpy.data.objects.new("DressForm", arm)
    scene.collection.objects.link(obj)
    with mr.active(obj):
        bpy.ops.object.mode_set(mode="EDIT")

        def bone(name, pivot, parent):
            b = arm.edit_bones.new(name)
            b.head = Vector(np.asarray(pivot) / MM)
            b.tail = b.head + Vector((0, 0.032, 0))
            b.parent = parent
            return b

        root = bone("Root", [0, 0, 0], None)
        for key, cfg in recipe["tracks"].items():
            bone(key, cfg["pivot"], root)
        for g in groups:
            owner = arm.edit_bones[g["anchor"]]
            for k, pt in enumerate(g["points"]):
                bone(g["prefix"] + str(k), [pt[0] * 1000, pt[2] * 1000, pt[1] * 1000], owner)
        bpy.ops.object.mode_set(mode="OBJECT")
    scene.frame_start = 1
    scene.frame_end = max(t["samples"][-1][0] for t in recipe["tracks"].values())
    for key, track in recipe["tracks"].items():
        b = obj.pose.bones[key]
        x, y, z = track["axis"]
        for frame, degrees in track["samples"]:
            b.rotation_quaternion = Quaternion((x, -y, z), np.radians(degrees))
            b.keyframe_insert("rotation_quaternion", frame=frame, group=key)
    obj.animation_data.action.name = "Movement"
    scene.frame_set(1)
    return obj


def skin(obj, rig):
    obj.parent = rig
    mod = obj.modifiers.new("Studio · 蒙皮", "ARMATURE")
    mod.object = rig


def sculpt_delta(src, pins, normal_band):
    """Keep large edits on the low mesh. Leave sub-mm edge relief to the normal bake.
    Blender 4.5 puts the original vertices first in matching Catmull-Clark and
    Multires evaluations. Validate against the cage one-ring before transfer.
    """
    mesh = src.data
    base = mr.points(mesh) * MM
    plain = mr.real(src, plain=True)[: len(base)]
    detail = mr.real(src)[: len(base)]
    edges = mr.get(mesh.edges, "vertices", "<i4", 2)
    radii = np.zeros(len(base))
    np.maximum.at(
        radii,
        edges.ravel(),
        np.repeat(np.linalg.norm(base[edges[:, 0]] - base[edges[:, 1]], axis=1), 2),
    )
    if (
        np.any(np.linalg.norm(plain - base, axis=1) > radii + 0.001)
        or not np.isfinite(detail).all()
    ):
        raise ValueError("雕刻面与普通细分的控制点对应已变")
    delta = detail - plain
    length = np.linalg.norm(delta, axis=1)
    if not 0 <= normal_band <= 5:
        raise ValueError("法线保留量须在 0–5 毫米内")
    # Continuous dead zone. Large brush edits reach the game mesh without
    # duplicating the baked fine relief. Anchors retain their position.
    return (
        delta
        * (np.maximum(0.0, 1 - normal_band / np.maximum(length, 1e-8)) * (1.0 - pins))[:, None]
    )


def bundle(sc, recipe, records, pieces, forms, out, save):
    groups = []
    parts = {}
    objects = []
    maps = {}
    for index, (p, (name, rec, d)) in enumerate(zip(recipe["pieces"], records)):
        src = pieces[name]
        group, ids, weights, keep, tri = proxy(sc, src, d, p, index)
        dst = bpy.data.objects.new(f"Cloth{index}", src.data.copy())
        sc.collection.objects.link(dst)
        change = sculpt_delta(src, d["pins"], p.get("normal_band_mm", 1.0))
        if change.any():
            write(dst.data.vertices, mr.points(src.data) * MM + change)
            dst.data.update()
        # Pins protect the same original indices in both simplifications.
        pins = dst.vertex_groups.new(name="OS.Pin")
        pins.add(np.flatnonzero(d["pins"]).tolist(), 1.0, "REPLACE")
        source = wardrobe.finish(dst, src, p["finish"], [])
        base = np.asarray(source["source_index"])
        bake(sc, src, dst, source["outer_faces"], out / f"normal-{index}.png")
        obj_ids = ids[base]
        obj_w = weights[base]
        for i in range(len(keep)):
            vg = dst.vertex_groups.new(name=group["prefix"] + str(i))
            rows, cols = np.where(obj_ids == i)
            for row, col in zip(rows, cols):
                if obj_w[row, col] > 0.000001:
                    vg.add([int(row)], float(obj_w[row, col]), "REPLACE")
        key = group["key"]
        dst.shape_key_add(name="Basis", from_mix=False)

        def morph(label, delta, dst=dst, base=base):
            sk = dst.shape_key_add(name=label, from_mix=False)
            write(sk.data, mr.points(dst.data) * MM + delta[base])

        morph("Drape", d["xyz"] - mr.points(src.data) * MM - change)
        if p.get("correct"):
            c = p["correct"]
            morph("Release", tailoring.crease(src, rec, d, c["fold"]) * (1 - d["pins"])[:, None])
            group["correct"] = {a: c[a] for a in ("bone", "angle")}
        np.savez_compressed(
            out / f"map-{index}.npz",
            proxy_source=keep,
            proxy_tri=tri,
            game_source=base,
            proxy_ids=ids,
            weights=weights,
            offset=mr.points(src.data)
            + change / MM
            - np.einsum("ni,nij->nj", weights, mr.points(src.data)[keep[ids]]),
        )
        source.pop("source_index")
        maps[name] = dict(**source, proxy_vertices=len(keep), grids=mr.level(src))
        parts[dst.name] = dict(key=key)
        if "over" in p["dynamic"]:
            under = next(g for g in groups if g["key"] == "fabric." + p["dynamic"]["over"])
            ref = np.array(under["points"])
            links = []
            for pt in group["points"]:
                diff = ref - pt
                if "spine" in p["dynamic"]:
                    # Keep the neighbouring inner pleat peaks as well as valleys.
                    n = np.array([pt[0], 0.0, pt[2]])
                    n /= np.linalg.norm(n)
                    diff -= np.outer(np.einsum("ij,j->i", diff, n), n)
                    near = (diff * diff).sum(axis=1)
                    near[(ref * n).sum(axis=1) < 0] = np.inf
                else:
                    near = (diff * diff).sum(axis=1)
                links.append(np.argsort(near)[:10].tolist())
            group["links"] = links
        groups.append(group)
        objects.append(dst)
        src.hide_render = True
        src.hide_set(True)
    rig = skeleton(sc, recipe, groups)
    for obj in objects:
        skin(obj, rig)
    for index, s in enumerate(recipe["supports"]):
        obj = forms[s["name"]]
        obj.name = f"Tool{index}"
        obj.vertex_groups.new(name=s["owner"]).add(
            list(range(len(obj.data.vertices))), 1.0, "REPLACE"
        )
        skin(obj, rig)
        parts[obj.name] = dict(key="skin" if index == 0 else "support." + s["name"])
        objects.append(obj)
    sc.frame_set(1)
    save(out, "S5")
    file = out / "body.glb"
    with mr.active(rig, *objects):
        bpy.ops.export_scene.gltf(
            filepath=str(file),
            export_format="GLB",
            use_selection=True,
            export_animation_mode="ACTIVE_ACTIONS",
            export_animations=True,
            export_morph=True,
            export_force_sampling=True,
            export_optimize_animation_size=True,
            export_yup=True,
            export_frame_range=True,
            export_anim_single_armature=True,
        )
    raw = file.read_bytes()
    gltf = json.loads(raw[20 : 20 + struct.unpack_from("<I", raw, 12)[0]])
    track = gltf["animations"][0]["name"]
    for i, node in enumerate(gltf["nodes"]):
        if node.get("name") in parts:
            parts[node["name"]].update(node=i, mesh=node["mesh"])
    frames = sc.frame_end
    cfg = dict(
        format="old-sea/movement-1",
        fps=30,
        file=file.name,
        sha256=hashlib.sha256(raw).hexdigest(),
        active="试身",
        parts=parts,
        bones=[b.name for b in rig.data.bones],
        probes={},
        prop={},
        correctives=[],
        clips=[
            dict(
                name="试身",
                track=track,
                frames=frames,
                events=[dict(frame=a, name=b) for a, b in recipe["events"]],
                distance=[0] * frames,
                contacts=[],
                loop=True,
            )
        ],
        extra=dict(
            wardrobe=dict(items={}, surfaces=groups), focus=recipe["centre"], size=recipe["size"]
        ),
    )
    dump(out / "motion.json", cfg)
    dump(out / "tailoring.json", maps)
