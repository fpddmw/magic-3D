"""Bone animation exchange for FormRig. Native edit history remains authoritative.

Blender handles mesh topology, split normals, skin and inverse binds. Export the
rest shell once. Attach sampled native transforms, motion metadata and optional
corrective shape weights to that same skeleton, without opening or muting NLA.
"""

from contextlib import contextmanager
import json
from math import radians
from pathlib import Path
import struct
import tempfile

import bpy
import numpy as np
from mathutils import Vector as V, Matrix, Quaternion as Q

from . import body_export, history, motion, motion_fit as fit, motion_contact as contact
from . import multires as mr, response, form
from .kinematics import ROOT, SOCKET, Skeleton, smooth

FORMAT = "old-sea/movement-1"
YUP = Q((1.0, 0.0, 0.0), -np.pi * 0.5)


def read_glb(path):
    blob = path.read_bytes()
    magic, ver, length, glen, kind = struct.unpack_from("<4sIII4s", blob)
    if (magic, ver, length, kind) != (b"glTF", 2, len(blob), b"JSON"):
        raise ValueError("需要 glTF 2.0 二进制")
    g = json.loads(blob[20 : 20 + glen])
    start = 20 + glen
    size, kind = struct.unpack_from("<I4s", blob, start)
    if kind != b"BIN\0" or start + 8 + size != length or len(g["buffers"]) != 1:
        raise ValueError("仅支持单缓冲区嵌入模型")
    return g, bytearray(blob[start + 8 :])


def compact_normals(g, buf, target):
    """Discard glTF exporter roundoff in sparse normal deltas only.

    The Blender exporter compares regenerated unit normals bit for bit.  Even
    vertices which have never moved may differ at the seventh decimal place.
    Leave all positions, skin data, and the original normal accessor intact.
    """
    views = g["bufferViews"]
    changes = {}
    seen = set()

    def read(part, dt, width):
        i = part["bufferView"]
        block = views[i]
        if (
            "byteStride" in block
            or part.get("byteOffset", 0)
            or block["byteLength"] != np.dtype(dt).itemsize * width
        ):
            return None
        return np.frombuffer(buf, dt, count=width, offset=block.get("byteOffset", 0))

    for piece in g["meshes"][g["nodes"][target]["mesh"]]["primitives"]:
        for morph in piece.get("targets", []):
            i = morph.get("NORMAL")
            if i is None or i in seen:
                continue
            seen.add(i)
            a = g["accessors"][i]
            if (
                "sparse" not in a
                or "bufferView" in a
                or a["componentType"] != 5126
                or a["type"] != "VEC3"
            ):
                continue
            sparse = a["sparse"]
            n = sparse["count"]
            dt = {5121: "u1", 5123: "<u2", 5125: "<u4"}[sparse["indices"]["componentType"]]
            ids = read(sparse["indices"], dt, n)
            vec = read(sparse["values"], "<f4", 3 * n)
            if vec is None or ids is None:
                continue
            vec = vec.reshape(n, 3)
            if not np.isfinite(vec).all():
                raise ValueError("模型法线无效")
            keep = np.einsum("ij,ij->i", vec, vec) > 1.0e-12
            if not keep.any():
                keep[0] = True
            if keep.all():
                continue
            sparse["count"] = int(keep.sum())
            changes[sparse["indices"]["bufferView"]] = ids[keep].tobytes()
            changes[sparse["values"]["bufferView"]] = vec[keep].tobytes()
    if not changes:
        return buf
    packed = bytearray()
    for i, view in enumerate(views):
        start = view.get("byteOffset", 0)
        data = changes[i] if i in changes else buf[start : start + view["byteLength"]]
        packed.extend(b"\0" * (-len(packed) % 4))
        view.update(byteOffset=len(packed), byteLength=len(data))
        packed.extend(data)
    return packed


def separate_skin_roots(g):
    """The rig moves the skin via inverse binds. Never apply a second parent transform."""
    roots = g["scenes"][g.get("scene", 0)]["nodes"]
    for idx in list(roots):
        obj = g["nodes"][idx]
        children = obj.get("children", [])
        bodies = [i for i in children if "skin" in g["nodes"][i]]
        if not bodies:
            continue
        if any(k in obj for k in ("matrix", "rotation", "translation", "scale")):
            raise ValueError("导出骨架容器带变换，请先核对静止姿势")
        obj["children"] = [i for i in children if i not in bodies]
        if not obj["children"]:
            del obj["children"]
        roots.extend(bodies)
    if any("skin" in node and i not in roots for i, node in enumerate(g["nodes"])):
        raise ValueError("导出蒙皮仍有父级变换，请核对骨架和网格层级")


def save_glb(path, g, buf):
    g["buffers"][0]["byteLength"] = len(buf)
    buf += b"\0" * (-len(buf) % 4)
    txt = json.dumps(g, ensure_ascii=False, separators=(",", ":"), allow_nan=False).encode()
    txt += b" " * (-len(txt) % 4)
    path.write_bytes(
        struct.pack("<4sIII4s", b"glTF", 2, 28 + len(txt) + len(buf), len(txt), b"JSON")
        + txt
        + struct.pack("<I4s", len(buf), b"BIN\0")
        + bytes(buf)
    )


def append(g, buf, data, bounds=False):
    f = np.ascontiguousarray(data, dtype="<f4")
    if not np.isfinite(f).all():
        raise ValueError("导出含无效采样")
    kind = "SCALAR" if f.ndim == 1 else {3: "VEC3", 4: "VEC4"}[f.shape[1]]
    acc = dict(componentType=5126, count=len(f), type=kind, bufferView=len(g["bufferViews"]))
    if bounds:
        acc.update(min=[float(f.min())], max=[float(f.max())])
    buf.extend(b"\0" * (-len(buf) % 4))
    g["bufferViews"].append(dict(buffer=0, byteOffset=len(buf), byteLength=f.nbytes))
    buf.extend(f.tobytes())
    g["accessors"].append(acc)
    return len(g["accessors"]) - 1


def corrective_keys(obj, state):
    triggers = []
    for info in state["layers"]:
        trigger = info.get("operation", {}).get("trigger")
        if not trigger or not info["weight"]:
            continue
        key = f"OS.Amend.{len(triggers)}"
        attr = obj.data.attributes.get(key)
        if not attr:
            raise ValueError("细分后未找到修形向量 · " + key)
        dest = mr.points(obj.data) + mr.get(attr.data, "vector", "<f4", 3)
        if not triggers:
            obj.shape_key_add(name="Basis", from_mix=False)
        name = "Bend_%02d" % (len(triggers) + 1)
        ob = obj.shape_key_add(name=name, from_mix=False)
        ob.data.foreach_set("co", dest.astype("<f4").ravel())
        ob.value = 0
        triggers.append(dict(name=name, layer=info["name"], **trigger))
    return triggers


def blends(sk, keys, triggers):
    seq = []
    for t in triggers:
        i = sk.i[t["bone"]]
        a, b = map(radians, t["range"])
        j = "XYZ".index(t["axis"])
        seq.append([smooth(a, b, Q(k[i, :4]).to_euler("XYZ")[j]) for k in keys])
    return np.array(seq, dtype="<f4").T


def bake_inspection(obj, materials):
    """Carry a linear float-attribute inspection ramp through glTF as vertex colour.

    Only a common point ramp is handled. Other material graphs are left to
    Blender's standard exporter. The original material data blocks never change.
    """

    def source(slot):
        mat = slot.material
        if not mat or not mat.use_nodes:
            return

        def input_node(node, socket):
            links = node.inputs[socket].links
            return links[0].from_node if links else None

        bs = next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
        ramp = input_node(bs, "Base Color") if bs else None
        if not ramp or ramp.type != "VALTORGB" or ramp.color_ramp.interpolation != "LINEAR":
            return
        rm = input_node(ramp, 0)
        if not rm or rm.type != "MATH" or rm.operation != "MULTIPLY_ADD":
            return
        node = input_node(rm, 0)
        if not node or node.type != "ATTRIBUTE":
            return
        points = [(x.position, tuple(x.color)) for x in ramp.color_ramp.elements]
        return node.attribute_name, rm.inputs[1].default_value, rm.inputs[2].default_value, points

    specs = [source(slot) for slot in obj.material_slots]
    if not specs or not specs[0] or any(x != specs[0] for x in specs):
        return None
    key, scale, bias, stops = specs[0]
    mesh = obj.data
    attr = mesh.attributes.get(key)
    if not attr or attr.domain != "POINT" or attr.data_type != "FLOAT":
        raise ValueError("检视用点属性缺失 · " + key)
    x = mr.get(attr.data, "value", "<f4") * scale + bias
    xs, colors = zip(*stops)
    full = np.column_stack([np.interp(x, xs, col) for col in zip(*colors)]).astype("<f4")
    for col in list(mesh.color_attributes):
        mesh.color_attributes.remove(col)
    out = mesh.color_attributes.new(name="Inspection", type="FLOAT_COLOR", domain="POINT")
    out.data.foreach_set("color", full.ravel())
    mesh.color_attributes.active_color = out
    mesh.color_attributes.render_color_index = 0
    for slot in obj.material_slots:
        mat = slot.material.copy()
        materials.append(mat)
        slot.material = mat
        bs = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        assign = mat.node_tree.nodes.new("ShaderNodeVertexColor")
        assign.layer_name = out.name
        mat.node_tree.links.new(assign.outputs["Color"], bs.inputs["Base Color"])
    result = dict(
        attribute=key,
        mode="linear ramp",
        vertices=len(full),
        min=full.min(0).tolist(),
        max=full.max(0).tolist(),
    )
    # Preserve the scalar before the ramp as well as the interoperable colour
    # fallback. Interpolating the ramp output would turn a fine seam into a
    # zigzag on coarse edges. Never replace an existing UV channel.
    if (
        len(mesh.uv_layers) == 1
        and 2 <= len(stops) <= 16
        and all(col[3] == 1.0 for _, col in stops)
    ):
        idx = np.empty(len(mesh.loops), dtype="<i4")
        mesh.loops.foreach_get("vertex_index", idx)
        uv = mesh.uv_layers.new(name="Inspection field", do_init=False)
        uv.data.foreach_set(
            "uv", np.column_stack((x[idx], np.full(len(idx), 0.5))).astype("<f4").ravel()
        )
        result.update(uv=1, stops=[[c[0], c[1], c[2], u] for u, c in stops])
    mesh.update()
    return result


@contextmanager
def shell(rig, parts=None, clothes=None, record=None):
    """Evaluate the selected subdivision and cloth; duplicate only in a disposable collection."""
    layer = bpy.context.view_layer
    sc = rig.scene
    active = layer.objects.active
    sel = list(bpy.context.selected_objects)
    objects = fit.visible(rig)
    if parts is not None:
        if set(parts) - set(objects):
            raise ValueError("导出件隐藏或不存在，请先显示")
        objects = {k: v for k, v in objects.items() if k in parts}
    else:
        objects = {
            k: v
            for k, v in objects.items()
            if not k.startswith("attached.")
            or v.parent_type == "BONE"
            or any(m.type == "ARMATURE" for m in v.modifiers)
        }
    if clothes is not None:
        from . import wardrobe
        wardrobe.resolve(clothes, rig, objects)
    if "skin" not in objects:
        raise ValueError("请显示皮肤层")
    prop = contact.prop_info(rig)
    if "rod" in objects and not prop:
        raise ValueError("请先将试杆绑定到 StaffSocket 或隐藏")
    rest = rig.arm.data.pose_position
    correct = rig.face.modifiers.get(response.MODIFIER)
    show = bool(correct and correct.show_viewport)
    emitted = []
    materials = []
    entries = []
    meshes = []
    mapping = {}
    triggers = []
    arm = rig.arm.copy()
    arm.data = rig.arm.data.copy()
    arm_data = arm.data
    try:
        arm.name = "MotionRig"
        arm.animation_data_clear()
        arm.data.pose_position = "POSE"
        arm.hide_viewport = False
        sc.collection.objects.link(arm)
        for bone in arm.pose.bones:
            bone.matrix_basis = Matrix.Identity(4)
        if correct:
            correct.show_viewport = False
        rig.arm.data.pose_position = "REST"
        layer.update()
        graph = bpy.context.evaluated_depsgraph_get()
        for key, src in objects.items():
            ev = src.evaluated_get(graph)
            mesh = bpy.data.meshes.new_from_object(
                ev, preserve_all_data_layers=True, depsgraph=graph
            )
            meshes.append(mesh)
            # Separate evaluation from linking to keep the dependency graph valid.
            entries.append((key, src, mesh, ev.matrix_world.copy()))
        for idx, (key, src, mesh, world) in enumerate(entries):
            obj = src.copy()
            emitted.append(obj)
            obj.name = "MotionPart_%03d" % idx
            obj.data = mesh
            obj.animation_data_clear()
            obj.constraints.clear()
            obj.modifiers.clear()
            obj.parent = None
            obj.parent_type = "OBJECT"
            obj.matrix_parent_inverse = Matrix.Identity(4)
            obj.matrix_world = Matrix.Identity(4)
            obj.hide_viewport = False
            sc.collection.objects.link(obj)
            obj.hide_set(False)
            if key == "rod":
                world = arm.data.bones[SOCKET].matrix_local @ Matrix(prop["matrix"])
                obj.vertex_groups.clear()
                obj.vertex_groups.new(name=SOCKET).add(
                    list(range(len(mesh.vertices))), 1.0, "REPLACE"
                )
            elif src.parent_type == "BONE" and src.parent == rig.arm:
                obj.vertex_groups.clear()
                obj.vertex_groups.new(name=src.parent_bone).add(
                    list(range(len(mesh.vertices))), 1.0, "REPLACE"
                )
            elif not any(m.type == "ARMATURE" and m.object == rig.arm for m in src.modifiers):
                raise ValueError("试穿件尚未蒙皮 · " + key)
            mesh.transform(world)
            mesh.update()
            if clothes and key in clothes["items"]:
                record[key] = wardrobe.finish(obj, src, clothes["items"][key], materials)
                wardrobe.corrective_layers(obj,rig,key,clothes["items"][key],record[key],world)
            if key == "skin" and show:
                triggers = corrective_keys(obj, rig.state())
            obj.modifiers.new("Armature", "ARMATURE").object = arm
            obj.parent = arm
            mapping[obj.name] = dict(
                key=key,
                source=src.name,
                vertices=len(mesh.vertices),
                color=bake_inspection(obj, materials) if key == "skin" else None,
                preserve_volume=any(
                    m.type == "ARMATURE" and m.use_deform_preserve_volume for m in src.modifiers
                ),
            )
        layer.update()
        yield [arm, *emitted], mapping, triggers
    finally:
        rig.arm.data.pose_position = rest
        if correct:
            correct.show_viewport = show
        for obj in [*emitted, arm]:
            bpy.data.objects.remove(obj, do_unlink=True)
        for mesh in meshes:
            if not mesh.users:
                bpy.data.meshes.remove(mesh)
        for mat in materials:
            if mat.users == 0:
                bpy.data.materials.remove(mat)
        if not arm_data.users:
            bpy.data.armatures.remove(arm_data)
        layer.objects.active = active
        for ob in sel:
            ob.select_set(True)
        layer.update()


def nodes(g, buf, sk, mapping):
    joints = {i for s in g["skins"] for i in s["joints"]}
    bone = {g["nodes"][i]["name"]: i for i in joints}
    shape_target = None
    if set(bone) != set(sk.names):
        raise ValueError("导出骨架与编辑骨架不一致")
    for name, i in bone.items():
        node = g["nodes"][i]
        vec = V(node.get("translation", (0, 0, 0)))
        x, y, z, w = node.get("rotation", (0, 0, 0, 1))
        if (
            "matrix" in node
            or (vec - (sk.dt[name] if sk.parent[name] else YUP @ sk.dt[name])).length > 1.0e-5
        ):
            raise ValueError("请检查 glTF 静止轴与父节点 · " + name)
        r = sk.dr[name] if sk.parent[name] else YUP @ sk.dr[name]
        if abs(Q((w, x, y, z)).dot(r)) < 0.999999:
            raise ValueError("静止骨轴不一致 · " + name)
        # Nearly vertical rest bones created from a roll can have a little
        # shear in Blender's single-precision rest axes. Preserve a rigid
        # frame for both the animated channels and the inverse binds.
        if max(abs(v - 1) for v in node.get("scale", [1])) > 1.0e-4:
            raise ValueError("静止骨含缩放 · " + name)
        node.pop("scale", None)
        node["rotation"] = [r.x, r.y, r.z, r.w]
        node["translation"] = list(sk.dt[name] if sk.parent[name] else YUP @ sk.dt[name])
    rest = sk.frame()
    for skin in g["skins"]:
        a = g["accessors"][skin["inverseBindMatrices"]]
        block = g["bufferViews"][a["bufferView"]]
        if a["type"] != "MAT4" or a["componentType"] != 5126 or block.get("byteStride", 64) != 64:
            raise ValueError("未知的 glTF 逆绑定矩阵布局")
        values = np.ndarray(
            (a["count"], 4, 4),
            dtype="<f4",
            buffer=buf,
            offset=block.get("byteOffset", 0) + a.get("byteOffset", 0),
        )
        for i, j in enumerate(skin["joints"]):
            name = g["nodes"][j]["name"]
            bind = Matrix.LocRotScale(YUP @ rest.pos[name], YUP @ rest.q[name], None)
            target = np.asarray(bind.inverted()).T
            if np.max(np.abs(values[i] - target)) > 0.00025:
                raise ValueError("静止逆绑定改变 · " + name)
            values[i] = target
    for idx, node in enumerate(g["nodes"]):
        if "mesh" not in node:
            continue
        code = node.get("name")
        if code not in mapping or "skin" not in node:
            raise ValueError("未识别蒙皮网格 · " + code)
        rec = mapping[code]
        rec.update(node=idx, mesh=node["mesh"])
        if rec["key"] == "skin":
            shape_target = idx
        for prim in g["meshes"][node["mesh"]]["primitives"]:
            if "JOINTS_2" in prim["attributes"]:
                raise ValueError("单点超过 8 骨，请在副本整理权重 · " + rec["key"])
    if shape_target is None or any("node" not in v for v in mapping.values()):
        raise ValueError("网格导出不全")
    return bone, shape_target


def animation(g, buf, bones, shape_target, weights, sk, keys, name, fps, stepped):
    """glTF local transforms use Y-up only above the root. No second trajectory track."""
    acc = append(g, buf, np.arange(len(keys)) / fps, True)
    ani = dict(name=name, channels=[], samplers=[])

    def channel(node, path, vec):
        samplers = ani["samplers"]
        ani["channels"].append(dict(sampler=len(samplers), target=dict(node=node, path=path)))
        samplers.append(
            dict(
                input=acc, output=append(g, buf, vec), interpolation="STEP" if stepped else "LINEAR"
            )
        )

    for n in sk.names:
        i = sk.i[n]
        r = sk.dr[n] if sk.parent[n] else YUP @ sk.dr[n]
        t = sk.dt[n] if sk.parent[n] else YUP @ sk.dt[n]
        q = np.array([r @ Q(k[:4]) for k in keys[:, i]])
        q /= np.linalg.norm(q, axis=1, keepdims=True)
        channel(bones[n], "rotation", q[:, [1, 2, 3, 0]])
        if n in (ROOT, "Hips") or np.max(np.abs(keys[:, i, 4:])) > 1.0e-7:
            channel(bones[n], "translation", [t + r @ V(p) for p in keys[:, i, 4:]])
    if weights.size:
        channel(shape_target, "weights", weights.ravel())
    g.setdefault("animations", []).append(ani)


def emit(rig, dest, parts=None, clips=None, *, title="", extra=None, volume=0, clothes=None):
    rig.guard()
    state = rig.state()
    bank = state.get("motion")
    if not bank:
        raise ValueError("请先登记动作")
    names = list(clips or bank["clips"].keys())
    if not set(names) <= set(bank["clips"]) or len(set(names)) != len(names):
        raise ValueError("请检查导出动作的名称")
    sk = Skeleton(rig.arm)
    probes = contact.markers(sk, rig.face)
    prop = contact.prop_info(rig)
    path = dest / "body.glb"
    tracks = {name: motion.evaluate(rig, bank["clips"][name], sk, in_place=False) for name in names}
    factors = np.empty((sum(len(k) for k in tracks.values()), 0), dtype="<f4")
    restoration = None
    origin = {}
    if clothes is not None:
        extra = {**(extra or {}), "wardrobe": clothes}
    with shell(rig, parts, clothes, origin) as (selection, mapping, triggers):
        full = np.concatenate(list(tracks.values()))
        if triggers:
            factors = blends(sk, full, triggers)
        if volume:
            from . import motion_volume

            body = next(o for o in selection if mapping.get(o.name, {}).get("key") == "skin")
            if not mapping[body.name]["preserve_volume"]:
                raise ValueError("源件已是线性蒙皮，保持体积通道设为 0 即可")
            more, values, restoration = motion_volume.fit(body, sk, full, factors, volume)
            triggers.extend(more)
            factors = np.column_stack((factors, values))
        folds=clothes and any(c.get("correctives") for c in clothes["items"].values())
        body_export.write_glb(path, selection, True, sample=False, morph=bool(triggers or folds))
    rig.guard()
    if origin:
        (dest / "tailoring.json").write_text(json.dumps(origin, ensure_ascii=False))
    g, buf = read_glb(path)
    bones, target = nodes(g, buf, sk, mapping)
    separate_skin_roots(g)
    for part in mapping.values():
        if (part.get("color") or {}).get("uv") == 1 and any(
            "TEXCOORD_1" not in p["attributes"] for p in g["meshes"][part["mesh"]]["primitives"]
        ):
            raise ValueError("交换片缺少检视分区")
    if triggers:
        if volume:
            buf = compact_normals(g, buf, target)
        obj = g["meshes"][g["nodes"][target]["mesh"]]
        if obj.get("extras", {}).get("targetNames") != [tr["name"] for tr in triggers]:
            raise ValueError("修形次序在导出时改变")
    if not any(rec["key"] == "rod" for rec in mapping.values()):
        prop = None
    index = dict(
        format=FORMAT,
        title=title or state["name"],
        binding=bank["binding"],
        fps=bank["fps"],
        display=state["display"],
        active=bank["active"] if bank["active"] in names else names[0],
        space="m • marker and trajectory XYZ in Blender (Z up, -Y forward). glTF = X, Z, -Y",
        parts=mapping,
        bones=sk.names,
        prop=prop,
        correctives=triggers,
        clips=[],
        probes={k: dict(bone=n, local=list(v)) for k, (n, v) in probes.items()},
        skin="glTF linear skinning. Compare against native Preserve Volume where enabled.",
        extra=extra or {},
    )
    if restoration:
        index["volume"] = restoration
        index["skin"] = (
            "glTF linear skinning with signed corrective targets fitted to this package only."
        )
    cursor = 0
    authors = set()
    for j, name in enumerate(names):
        info = bank["clips"][name]
        track = "Take_%03d" % j
        # A unique, punctuation-free animation id survives Godot import verbatim.
        keys = tracks[name]
        weights = factors[cursor : cursor + len(keys)]
        cursor += len(keys)
        animation(g, buf, bones, target, weights, sk, keys, track, bank["fps"], info["stepped"])
        tab = contact.values(sk, keys, probes, prop)
        events, contacts = motion.cue(info)
        record = dict(
            name=name,
            track=track,
            loop=info["loop"],
            step=info["stepped"],
            frames=len(keys),
            source=info["source"],
            events=events,
            contacts=contacts,
            note=info["note"],
            group=info["group"],
            speed=info["speed"],
            stride=info["stride"],
            distance=tab["distance"].round(6).tolist(),
            root=tab[ROOT].round(6).tolist(),
            yaw=tab["yaw"].round(7).tolist(),
            layers=[dict(name=r["name"], weight=r["weight"]) for r in info["layers"]],
        )
        if info.get("prop") is not None:
            record["prop"] = info["prop"]
        index["clips"].append(record)
        for cred in [info["source"], *info["source"].get("credits", [])]:
            if cred.get("author"):
                authors.add(
                    " · ".join(str(cred[k]) for k in ("author", "license", "url") if k in cred)
                )
    g["asset"]["copyright"] = " | ".join(sorted(authors))
    save_glb(path, g, buf)
    index.update(file=path.name, sha256=history.checksum(path))
    (dest / "motion.json").write_text(
        json.dumps(index, ensure_ascii=False, indent=1, allow_nan=False) + "\n"
    )
    (dest / "CREDITS.txt").write_text(
        "Sources of movement\n\n"
        + "\n".join(sorted(authors))
        + "\n\nAdapted for the target rig. See motion.json for source frames, timing, layers and changes.\n"
        + "This study is a skeletal preview. Source licences apply to the respective contributions only.\n"
    )
    return index


def package(rig, folder, *args, **kw):
    """Publish atomically to a new folder. Never overwrite the selected revision."""
    folder = Path(folder).expanduser().absolute()
    if folder.exists():
        raise ValueError("交接目录已存在，请换新目录")
    folder.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=folder.parent) as tmp:
        sub = Path(tmp) / "deliver"
        sub.mkdir()
        manifest = emit(rig, sub, *args, **kw)
        sub.rename(folder)
        return manifest


def write_library(rig, path):
    """Portable motion layers, without geometry. Restore only onto the exact rest skeleton."""
    rig.guard()
    bank = rig.state().get("motion")
    if not bank:
        raise ValueError("没有可导出的动作")
    blobs = {}
    for info in bank["clips"].values():
        for layer in [info, *info["layers"]]:
            code = layer["data"]
            blobs[code] = rig.controller[form.LAYER + code[:32]]
    data = dict(
        format=motion.FORMAT,
        binding=bank["binding"],
        fps=bank["fps"],
        clips=bank["clips"],
        names=list(bank["clips"]),
        active=bank["active"],
        blocks=blobs,
        attachment=contact.prop_info(rig),
    )
    with Path(path).open("x", encoding="utf8") as fp:
        json.dump(data, fp, ensure_ascii=False, indent=1, allow_nan=False)


def read_library(rig, path, frame=1, select=None):
    """Append unique clips; validate payloads before changing the visible take."""
    data = json.loads(Path(path).read_text())
    state = rig.state()
    sk, bank = motion.init(rig, state)
    if (
        data["format"] != motion.FORMAT
        or data["binding"] != sk.stamp
        or abs(bank["fps"] - data["fps"]) > 0.00001
    ):
        raise ValueError("请使用同一骨架与帧率，外部来源需先适配")
    provided = data.get("attachment")
    if provided:
        actual = contact.prop_info(rig)
        if not actual or not np.allclose(actual["matrix"], provided["matrix"], atol=1.0e-5):
            raise ValueError("握点或挂杆副本不同，请先按同帧、同握高挂杆")
    names = select or data["names"]
    new = {}
    for key in names:
        info = data["clips"][key]
        name = motion.valid(key)
        if name in bank["clips"] or name in new or info["name"] != name:
            raise ValueError("片段名冲突 · " + name)
        motion.timing(info["frames"], info["events"], info["contacts"])
        for layer in [info, *info["layers"]]:
            code = layer["data"]
            if history.digest(data["blocks"][code].encode()) != code:
                raise ValueError("损坏的修订层")
        new[name] = info
    inserted = []
    try:
        for info in new.values():
            for layer in [info, *info["layers"]]:
                code = layer["data"]
                k = form.LAYER + code[:32]
                if k not in rig.controller:
                    inserted.append(k)
                    rig.controller[k] = data["blocks"][code]
            keys = motion.evaluate(rig, info, sk)
            if keys.shape[1] != len(sk.names):
                raise ValueError("骨架数量不匹配")
        bank["clips"].update(new)
        return motion.activate(
            rig, state, sk, data["active"] if data["active"] in new else names[0], frame
        )
    except Exception:
        for k in inserted:
            del rig.controller[k]
        raise
