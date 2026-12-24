"""The R14 fitting of 33b. Run in a Blender working copy through assemble.py."""

import json
import bpy
import numpy as np
from mathutils import Vector
from studio import multires as mr, body_export
from studio.surface import MM

# Each strand shares its guide with its underside and highlights. Coordinates
# are in the original fitting rest space, +Y toward the face, millimetres.
GUIDES = {
    "WakeR": [
        (-49, -94, 1440),
        (-61, -102, 1360),
        (-50, -103, 1275),
        (-72, -90, 1195),
        (-56, -89, 1100),
    ],
    "WakeM": [(6, -115, 1440), (-6, -120, 1340), (12, -120, 1240), (-14, -106, 1150), (7, -100, 1045)],
    "WakeL": [(46, -91, 1440), (56, -112, 1355), (41, -105, 1270), (60, -95, 1180), (44, -88, 1100)],
    "LiftR": [
        (-56, -111, 1440),
        (-35, -142, 1355),
        (-53, -131, 1270),
        (-18, -124, 1170),
        (-40, -114, 1085),
    ],
    "LiftL": [(41, -126, 1440), (20, -144, 1355), (41, -128, 1260), (21, -118, 1170), (35, -111, 1080)],
    "Fall": [(-94, 99, 1360), (-85, 166, 1300), (-85, 196, 1242), (-60, 186, 1180)],
    "Edge": [(-127, 99, 1358), (-114, 149, 1315), (-121, 163, 1260), (-103, 169, 1205)],
}


def ease(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def lay(point):
    """Carry the shoulder turn through a longer, asymmetrically tapered fall."""
    x, y, z = point.T
    back = ease(-25, -63, y)
    fore = ease(50, 124, y) * ease(-21, -68, x)
    b = ease(1448, 1275, z) * back
    h = ease(1362, 1275, z) * fore
    d = np.clip((1450 - z) / 175, 0, 1.16)
    lower = back * d**1.55
    reach = (214 - 0.88 * abs(x) + 16 * np.sin(0.047 * x - 0.3)) * lower
    swing = 19 * np.sin(d * 10.2 - 2.1 + 0.027 * x) + 9 * np.sin(d * 16.3 + 0.03 * x)
    px = x + (x * 0.20 + swing) * b + (13 * np.sin((1350 - z) * 0.078) + 1) * h
    py = (
        y
        + back * (17 * d * d + 10 * b * np.sin(d * 10.6 + 0.041 * x) - 10 * b)
        + (21 + 5 * ease(-120, -65, x)) * h
        - 10 * ease(1295, 1275, z) * h
    )
    pz = z - reach - (60 + 40 * ease(-118, -64, x)) * h
    return np.column_stack((px, py, pz))


def chain_for(path):
    low = path[path[:, 2].argmin()]
    x, y, z = low
    if z >= 1430:
        return None
    if y > 10:
        return "Edge" if x < -104 else "Fall"
    if y < -114:
        return "LiftR" if x < 0 else "LiftL"
    return "WakeM" if abs(x) < 25 else ("WakeL" if x > 0 else "WakeR")


def mesh_from_rings(source, points):
    guides = json.loads(source["guides_mm"])
    rgb = mr.get(source.data.color_attributes["Value"].data, "color", "<f4", 4)
    index = cursor = 0
    sections = []
    colors = []
    faces = []
    groups = []
    for g in guides:
        n, m = g["sections"], g["sides"]
        raw = points[cursor : cursor + n * m].reshape(n, m, 3)
        color = rgb[cursor : cursor + n * m].reshape(n, m, 4)
        cursor += n * m
        path = raw.mean(1)
        chain = chain_for(path)
        # Thin ridges share the main silhouette. Retain more rings on knots,
        # the low curls and thin strands whose ends change direction sharply.
        tiny = m < 16
        stride = 3.1 if chain else 4.1
        if source.name in ("Hair_Braid", "Hair_Knot", "Hair_Silk"):
            stride = 2.05
        count = max(5, round(n / stride))
        sides = 3 if tiny else min(13, max(5, round(m * 0.25)))
        u = np.linspace(0, n - 1, count).round().astype(int)
        v = np.linspace(0, m, sides, endpoint=False).round().astype(int)
        picked = raw[u][:, v]
        centres = path[u]
        # Keep each cross section intact around its transformed centreline.
        # Use central differences to rotate each ring along the extended lock.
        if chain:
            moved = lay(centres)
            delta = picked - centres[:, None, :]
            tangent = np.gradient(centres, axis=0)
            along = np.gradient(moved, axis=0)
            rot = np.array(
                [
                    np.array(Vector(a).rotation_difference(Vector(b)).to_matrix())
                    for a, b in zip(tangent, along)
                ]
            )
            delta = np.einsum("ijk,ilk->ilj", rot, delta)
            picked = moved[:, None, :] + delta
        sections.append(picked.reshape(-1, 3))
        colors.append(color[u][:, v].reshape(-1, 4))
        idx = np.arange(count * sides).reshape(count, sides) + index
        adj = np.roll(idx, -1, axis=1)
        faces.extend(np.stack([idx[:-1], idx[1:], adj[1:], adj[:-1]], axis=2).reshape(-1, 4).tolist())
        faces.extend([idx[0].tolist(), idx[-1, ::-1].tolist()])
        groups.append((chain, index, index + count * sides, g["name"]))
        index += count * sides
    if cursor != len(points):
        raise ValueError("Guide order has changed on " + source.name)
    # Let a few lifted, tapering ribbons leave the silhouette of the shoulder
    # and return to the lower locks. All are rooted in the original volumes.
    if source.name in ("Hair_Rapids", "Hair_Cascade"):
        rear = source.name == "Hair_Rapids"
        flowing = (
            [
                (
                    "WakeL",
                    [
                        (60, -99, 1446),
                        (91, -103, 1384),
                        (76, -117, 1310),
                        (92, -109, 1248),
                        (70, -92, 1178),
                        (79, -73, 1145),
                    ],
                ),
                (
                    "WakeR",
                    [
                        (-52, -98, 1436),
                        (-82, -113, 1381),
                        (-71, -135, 1318),
                        (-102, -112, 1253),
                        (-81, -79, 1196),
                        (-88, -78, 1157),
                    ],
                ),
                (
                    "LiftL",
                    [
                        (26, -131, 1450),
                        (54, -129, 1394),
                        (32, -157, 1336),
                        (61, -146, 1278),
                        (44, -141, 1209),
                        (53, -119, 1162),
                        (25, -97, 1117),
                    ],
                ),
                (
                    "LiftR",
                    [
                        (-19, -121, 1409),
                        (-64, -150, 1344),
                        (-37, -148, 1277),
                        (-53, -144, 1227),
                        (-29, -134, 1177),
                        (-52, -116, 1104),
                        (-41, -109, 1075),
                    ],
                ),
                (
                    "WakeM",
                    [
                        (19, -108, 1360),
                        (-24, -101, 1308),
                        (-13, -99, 1230),
                        (14, -117, 1168),
                        (-17, -92, 1090),
                        (-6, -84, 1055),
                    ],
                ),
            ]
            if rear
            else [
                (
                    "Fall",
                    [
                        (-79, 143, 1352),
                        (-48, 169, 1320),
                        (-54, 195, 1273),
                        (-90, 198, 1236),
                        (-80, 192, 1197),
                        (-48, 172, 1177),
                    ],
                ),
                (
                    "Edge",
                    [
                        (-131, 93, 1354),
                        (-147, 125, 1308),
                        (-131, 157, 1264),
                        (-126, 160, 1236),
                        (-105, 167, 1210),
                    ],
                ),
            ]
        )
        for k, (chain, nodes) in enumerate(flowing):
            centres = []
            p = np.array([nodes[0], *nodes, nodes[-1]], float)
            for j in range(len(nodes) - 1):
                a, b, c, d = p[j : j + 4]
                for s in np.arange(8) / 8:
                    centres.append(
                        b
                        + 0.5
                        * s
                        * (c - a + s * (2 * a - 5 * b + 4 * c - d + s * (3 * b - a - 3 * c + d)))
                    )
            centres = np.array(centres + [nodes[-1]])
            count = len(centres)
            v = np.linspace(0, 1, count)
            for strand in range(2):
                width = (
                    (2.65 if strand == 0 else 0.78)
                    * (0.4 + 0.76 * np.sin(v * 3.7 + 0.2).clip(0))
                    * (1 - 0.91 * v**4)
                )
                middle = centres.copy()
                middle[:, 0] += strand * (3.8 + 4.8 * np.sin(10 * v + k))
                middle[:, 1] += strand * (1.2 + 3.1 * np.cos(6 * v))
                normal = np.gradient(middle, axis=0)
                normal /= np.linalg.norm(normal, axis=1, keepdims=True)
                lateral = np.cross(normal, (0, 1, 0))
                lateral /= np.linalg.norm(lateral, axis=1, keepdims=True)
                radial = np.cross(normal, lateral)
                m = 6 if strand == 0 else 4
                a = np.arange(m) * 2 * np.pi / m
                ring = middle[:, None] + width[:, None, None] * (
                    lateral[:, None] * np.cos(a)[None, :, None]
                    + 0.54 * radial[:, None] * np.sin(a)[None, :, None]
                )
                sections.append(ring.reshape(-1, 3))
                colors.append(np.tile([0.348, 0.331, 0.306, 1], (count * m, 1)))
                idx = np.arange(count * m).reshape(count, m) + index
                adj = np.roll(idx, -1, axis=1)
                faces.extend(
                    np.stack([idx[:-1], idx[1:], adj[1:], adj[:-1]], axis=2).reshape(-1, 4).tolist()
                )
                faces.extend([idx[0].tolist(), idx[-1, ::-1].tolist()])
                groups.append((chain, index, index + count * m, "loose"))
                index += count * m
    xyz = np.vstack(sections)
    mesh = bpy.data.meshes.new("Flow_" + source.name[5:])
    mesh.from_pydata((xyz / MM).tolist(), [], faces)
    mesh.update()
    mesh.polygons.foreach_set("use_smooth", np.ones(len(mesh.polygons), np.bool_))
    a = mesh.color_attributes.new(name="Value", type="FLOAT_COLOR", domain="POINT")
    a.data.foreach_set("color", np.ascontiguousarray(np.vstack(colors), "f").ravel())
    mesh.color_attributes.active_color = a
    mesh.materials.append(source.data.materials[0])
    return mesh, xyz, groups


def make_carrier(scene, arm):
    obj = bpy.data.objects.new("OldSea_Locks", bpy.data.armatures.new("Locks"))
    scene.collection.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bones = obj.data.edit_bones
    root = bones.new("Anchor")
    root.head = (0, 0, 0)
    root.tail = (0, 0, 0.08)
    for key in ["Spine2", "Head"]:
        src = arm.data.bones[key]
        b = bones.new("On" + key)
        b.parent = root
        b.head = src.head_local
        b.tail = src.tail_local
        b.matrix = src.matrix_local
    for label, curve in GUIDES.items():
        parent = bones["OnSpine2"]
        for i, (a, c) in enumerate(zip(curve, curve[1:])):
            b = bones.new(label + str(i))
            b.parent = parent
            b.head = np.array(a) / MM
            b.tail = np.array(c) / MM
            b.use_connect = i > 0
            parent = b
    bpy.ops.object.mode_set(mode="OBJECT")
    obj.hide_render = False
    obj.show_in_front = False
    for key in ["Spine2", "Head"]:
        c = obj.pose.bones["On" + key].constraints.new("COPY_TRANSFORMS")
        c.target = arm
        c.subtarget = key
    return obj


def skin(obj, xyz, groups, carrier):
    def paint(name, ids, weights):
        v = obj.vertex_groups.new(name=name)
        levels = np.rint(weights * 512).astype(int)
        for t in np.unique(levels):
            if t > 0:
                v.add(ids[levels == t].tolist(), float(t) / 512, "REPLACE")

    ids = np.arange(len(xyz))
    weights = {"OnHead": np.ones(len(ids)), "OnSpine2": np.zeros(len(ids))}
    for chain, i, j, tag in groups:
        if not chain:
            continue
        z = xyz[i:j, 2]
        rear = chain not in ("Fall", "Edge")
        head = ease(1320 if rear else 1355, 1492 if rear else 1465, z)
        weights["OnHead"][i:j] = head
        motion = ease(1440 if rear else 1365, 1330 if rear else 1290, z)
        weights["OnSpine2"][i:j] = (1 - head) * (1 - motion)
        heights = np.array([p[2] for p in GUIDES[chain][:-1]])
        t = np.interp(-z, -heights, np.arange(len(heights)))
        for k in range(len(heights)):
            key = chain + str(k)
            if key not in weights:
                weights[key] = np.zeros(len(ids))
            weights[key][i:j] = (1 - head) * motion * np.maximum(0, 1 - abs(t - k))
    for key, values in weights.items():
        if values.max() > 0:
            paint(key, ids, values)
    obj["os_part"] = "hair"
    obj.parent = carrier
    obj.modifiers.new("Follow locks", "ARMATURE").object = carrier


def fit_head(rig):
    scene = rig.scene
    arm = rig.arm
    sources = [o for o in scene.objects if o.get("os_part") == "hair" and not o.hide_render]
    if len(sources) != 22 or not scene.objects.get("Hair_Cascade"):
        raise ValueError("Start from 33b fitted to the R09 character")
    carrier = make_carrier(scene, arm)
    pose = arm.data.pose_position
    arm.data.pose_position = "REST"
    bpy.context.view_layer.update()
    archive = bpy.data.collections.new("33b · R09 source locks")
    archive.use_fake_user = True
    locks = []
    for src in sources:
        ev = src.evaluated_get(bpy.context.evaluated_depsgraph_get())
        mx = np.array(ev.matrix_world)
        points = (np.einsum("ij,kj->ik", mr.points(ev.data), mx[:3, :3]) + mx[:3, 3]) * MM
        if "guides_mm" in src:
            mesh, xyz, groups = mesh_from_rings(src, points)
        else:
            # A single fitted scalp cap sits under the locks.
            mesh = bpy.data.meshes.new_from_object(ev)
            mesh.transform(ev.matrix_world)
            xyz = points
            groups = []
        ob = bpy.data.objects.new(mesh.name, mesh)
        scene.collection.objects.link(ob)
        if not groups:
            ob.name = "Flow_Cap"
            mod = ob.modifiers.new("Cap", "DECIMATE")
            mod.ratio = 0.20
            bpy.context.view_layer.objects.active = ob
            bpy.ops.object.modifier_apply(modifier=mod.name)
            xyz = mr.points(ob.data) * MM
        skin(ob, xyz, groups, carrier)
        ob["source_lock"] = src.name
        locks.append(ob)
        # The workbench switches the entire hair group. Keep the 33b guides
        # editable in this file, outside the set of active scene objects.
        owners = list(src.users_collection)
        archive.objects.link(src)
        for collection in owners:
            collection.objects.unlink(src)
    arm.data.pose_position = pose
    bpy.context.view_layer.update()
    return carrier, locks


def publish(carrier, locks, path):
    body_export.write_glb(path, [carrier] + locks, True, sample=False)
