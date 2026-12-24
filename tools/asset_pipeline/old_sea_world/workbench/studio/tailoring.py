"""Editable clothing inside FormRig. The pattern, unstitched solve and skin are independent."""

from copy import deepcopy
from pathlib import Path

import bpy
import numpy as np

from . import body_inspect, cutting, fitting, form, history
from . import multires as mr
from .files import load_recipe
from .model import stable
from .rig import TARGET, TEMP, dump
from .rig import write as write_points
from .surface import MM, bounded, fade, hash_array, unit

PROJECT = "os_cloth_"


def curve(path, dist, width):
    """Hermite spans with a shared tangent and chord-length parameterisation."""
    direction = np.diff(path, axis=0) / dist[:, None]
    tangent = np.vstack((direction[0], (direction[:-1] + direction[1:]) * 0.5, direction[-1]))
    result = []
    for i, length in enumerate(dist):
        steps = int(np.clip(np.ceil(6 * length / width), 3, 48))
        t = (np.arange(steps) / steps)[:, None]
        result.append(
            path[i]
            + fade(t) * (path[i + 1] - path[i])
            + length * t * (1 - t) * ((1 - t) * tangent[i] - t * tangent[i + 1])
        )
    return np.vstack([*result, path[-1]])


def stroke(points, op):
    """A local ridge/valley along an arbitrary stroke. No repeating wave or view dependency."""
    path = np.asarray(op["path"], float)
    if (
        path.ndim != 2
        or path.shape[1] != points.shape[1]
        or len(path) < 2
        or not np.isfinite(path).all()
    ):
        raise ValueError("褶线至少要两个不同的点，单位 mm")
    width = bounded(op["width"], 0.01, 500, "褶半宽")
    height = bounded(op["height"], -120, 120, "褶高")
    pinch = bounded(op.get("pinch", 0.12), -0.7, 0.7, "收量")
    shoulder = bounded(op.get("valley", 0.25), 0.0, 1.0, "谷深")
    seg = np.diff(path, axis=0)
    dist = np.linalg.norm(seg, axis=1)
    if np.min(dist) < 0.001:
        raise ValueError("相邻的褶线点重复")
    if op.get("curved") and len(path) > 2:
        path = curve(path, dist, width)
        seg = np.diff(path, axis=0)
        dist = np.linalg.norm(seg, axis=1)
        if np.min(dist) < 1.0e-7:
            raise ValueError("褶线出现原路折返")
    near = np.full(len(points), np.inf)
    lateral = np.zeros_like(points)
    along = np.zeros(len(points))
    for i, d in enumerate(seg):
        off = points - path[i]
        t = np.clip(np.sum(off * d, axis=1) / (d @ d), 0.0, 1.0)
        delta = off - t[:, None] * d
        distance = np.linalg.norm(delta, axis=1)
        take = distance < near
        near[take] = distance[take]
        lateral[take] = delta[take]
        along[take] = dist[:i].sum() + t[take] * dist[i]
    x = near / width
    taper = bounded(op.get("taper", 0.16), 0.0, 0.5, "收尖")
    end = fade(np.minimum(along, dist.sum() - along) / (taper * dist.sum())) if taper else 1.0
    span = end * fade(1 - x)
    profile = height * span * (np.exp(-8.0 * x * x) - shoulder * np.exp(-25.0 * (x - 0.56) ** 2))
    return profile, -pinch * span[:, None] * lateral


def fold(surface, op):
    value, slide = stroke(surface.rest, op)
    normal = surface.normals
    tangent = slide - (slide * normal).sum(1, keepdims=True) * normal
    return (normal * value[:, None] + tangent) * surface.selection(op)[:, None]


def crease(obj, rec, data, op):
    """Translate a paper-space stroke through each triangle's local differential into rest space."""
    if "panel" not in op:
        return fold(mr.WorkingSurface(obj.data), op)
    name = op["panel"]
    interval = rec["curves"]["panels"][name]["range"]
    select = np.arange(*interval)
    points = data["flat"]
    v, slide = stroke(points[select], op)
    ids = data["mapping"]
    full = mr.points(obj.data) * MM
    normal = unit(mr.get(obj.data.vertices, "normal", "<f4", 3) * np.sign(MM))
    triplets = data["faces"]
    f = triplets[(triplets[:, 0] >= interval[0]) & (triplets[:, 0] < interval[1])]
    p = points[f]
    x = full[ids[f]]
    tangent = np.linalg.solve(p[:, 1:] - p[:, :1], x[:, 1:] - x[:, :1])
    basis = np.zeros((len(points), 2, 3))
    for j in range(3):
        np.add.at(basis, f[:, j], tangent)
    basis = basis[select] / np.bincount(f.ravel(), minlength=len(points))[select, None, None]
    # Fair the displacement alone in the edited pattern piece. Keep pins and seams independent.
    stroke_delta = normal[ids[select]] * v[:, None] + np.einsum("ni,nij->nj", slide, basis)
    passes = op.get("smooth", 0)
    if type(passes) is not int or not 0 <= passes <= 16:
        raise ValueError("褶面平滑次数需为 0–16 的整数")
    if passes:
        edges = f - interval[0]
        a, b = edges.ravel(), np.roll(edges, 1, axis=1).ravel()
        degree = np.bincount(a)[:, None]
        for _ in range(passes):
            neighbor = np.zeros_like(stroke_delta)
            np.add.at(neighbor, a, stroke_delta[b])
            stroke_delta = 0.45 * stroke_delta + 0.55 * neighbor / degree
    delta = np.zeros((len(ids), 3))
    delta[select] = stroke_delta
    return fitting.average(delta, ids)


def source_key(state, rec=None):
    # A fitted mesh follows the entire armature, but cutting again must still
    # use the exact Action and pose on which this piece was fitted.
    track = state["track"]
    if rec is not None and "motion" in state:
        track = rec.get("cut_action", state["motion"]["origin_track"])
    return form.digest([state["geometry"], state["weights"], track, state["identity"]])


def fabric(rig, name):
    pieces = [o for o in rig.scene.objects if o.get("os_fabric") == name]
    if len(pieces) != 1:
        raise ValueError("找不到唯一的衣层 · " + name)
    return pieces[0]


def stamp(obj):
    if (
        obj.data.shape_keys
        or obj.constraints
        or obj.parent
        or obj.hide_viewport
        or not np.allclose(obj.matrix_world, np.eye(4), atol=1.0e-6, rtol=0)
        or [m.type for m in obj.modifiers] != (["ARMATURE"] if mr.armature(obj) else [])
    ):
        raise ValueError("衣层变换、修改器或显示状态已变")
    uv = obj.data.uv_layers.get("OS.Paper")
    if not uv:
        raise ValueError("纸样 UV 已丢失")
    return form.digest(
        [
            mr.fingerprint(obj.data),
            form.weights_digest(obj.data),
            list(obj.vertex_groups.keys()),
            hash_array(mr.get(uv.uv, "vector", "<f4", 2)),
            [
                (
                    m.use_deform_preserve_volume,
                    m.show_render,
                    m.show_viewport,
                    m.use_bone_envelopes,
                    m.use_vertex_groups,
                    m.vertex_group,
                )
                for m in obj.modifiers
            ],
        ]
    )


def snapshot(rec):
    return form.digest({k: v for k, v in rec.items() if k not in ("visible", "signature")})


def data_for(rig, rec):
    blob = rig.controller.get(PROJECT + rec["data"][:32], "")
    if history.digest(blob.encode()) != rec["data"]:
        raise ValueError("裁片或落布原件丢失")
    return form.decode(blob)


def guard(rig):
    state = rig.state()
    for name, rec in state["pattern"].items():
        if rec["signature"] != snapshot(rec) or rec["body"] != source_key(state, rec):
            raise ValueError("纸样或对应身体已变 · " + name)
        obj = fabric(rig, name)
        if (
            rec["mesh"] != stamp(obj)
            or mr.armature(obj) != rig.arm
            or rec["visible"] == obj.hide_render
        ):
            raise ValueError("布面、UV、绑定或显隐在图层外改变 · " + name)
        for k, stamp_key in rec["support"].items():
            support = state["pattern"].get(k, {}).get("signature") or state.get("proxies", {}).get(
                k, {}
            ).get("mesh")
            if support != stamp_key:
                raise ValueError("下层已改变 · " + k + "，请重新落布")
        data_for(rig, rec)


def dependents(groups, name):
    children = [k for k, r in groups.items() if name in r["support"]]
    if children:
        raise ValueError("先另存并释放依赖这一层的 " + ", ".join(children))


def publish(rig, state, name, obj, rec, data, previous=None):
    old = state["pattern"].get(name)
    if obj:
        blob = form.encode(**data)
        rec["data"] = history.digest(blob.encode())
        rec["mesh"] = stamp(obj)
        rec["signature"] = snapshot(rec)
        rig.controller[PROJECT + rec["data"][:32]] = blob
        state["pattern"][name] = rec
    else:
        state["pattern"].pop(name)
    if previous and obj != previous:
        mr.discard(previous)
    if obj:
        obj.hide_render = not rec["visible"]
        obj.hide_set(obj.hide_render)
    if old and all(r["data"] != old["data"] for r in state["pattern"].values()):
        key = PROJECT + old["data"][:32]
        if key in rig.controller:
            del rig.controller[key]
    state["show"] = form.attachment_groups(rig.scene)
    rig.scene[TARGET] = stable(state)
    form.display(rig.scene, rig.scene["os_style"])
    rig.refresh()


def amend(op, spec):
    tool = op["tool"]
    cfg = spec.setdefault("studio", {})
    stitches = spec["pattern"].setdefault("stitches", [])
    if tool in ("pin", "unpin"):
        pins = cfg.setdefault("pins", [])
        target = (op["panel"], op["edge"])
        fresh = [p for p in pins if (p["panel"], p["edge"]) != target]
        if tool == "pin":
            fresh.append({k: op[k] for k in ("panel", "edge", "interval", "value") if k in op})
        elif len(fresh) == len(pins):
            raise ValueError("这条边没有别针")
        cfg["pins"] = fresh
    if tool == "unpick":
        if not 0 <= op["index"] < len(stitches):
            raise ValueError("没有这条缝线")
        stitches.pop(op["index"])
    if tool == "stitch":
        stitches.append(op["pair"])
    if tool == "adjust":
        name = op["panel"]
        panel = spec["pattern"]["panels"][name]
        if "vertex" in op:
            panel["vertices"][op["vertex"]] = op["xy"]
        if "curvature" in op:
            e = panel["edges"][op["edge"]]
            if op["curvature"] is None:
                e.pop("curvature", None)
            else:
                e["curvature"] = op["curvature"]
        for k in ("ease", "wrap"):
            if k in op:
                cfg.setdefault(k, {})[name] = op[k]
        for k in ("translation", "rotation"):
            if k in op:
                panel[k] = op[k]
        if "step_mm" in op:
            cfg["step_mm"] = op["step_mm"]


def alter(rig, state, op, name, obj, manual=None):
    rec = deepcopy(state["pattern"][name])
    data = data_for(rig, rec)
    if not rec["solve"]:
        raise ValueError("先落布后收褶，或直接调整原纸样")
    edits = rec["folds"]
    if op["tool"] == "cloth_weight":
        if not 0 <= op["index"] < len(edits):
            raise ValueError("褶层编号不存在")
        edits[op["index"]]["weight"] = bounded(op["weight"], -2, 2, "褶层")
    else:
        if manual is not None:
            delta = manual
        elif op["tool"] == "fold":
            delta = crease(obj, rec, data, op)
        else:
            surface = mr.WorkingSurface(obj.data)
            b = op["brush"]
            delta = surface.brush(b, surface.rest)
        if not np.isfinite(delta).all():
            raise ValueError("修形层有无效值")
        delta *= 1.0 - data["pins"][:, None]
        if np.linalg.norm(delta, axis=1).max() < 1.0e-5:
            raise ValueError("没有移动可编辑的布面点")
        data["fold_" + str(len(edits))] = delta.astype("<f4")
        edits.append({"op": op, "weight": bounded(op.get("weight", 1), -2, 2, "褶层")})
    rest = data["rest"].copy()
    for i, layer in enumerate(edits):
        rest += data["fold_" + str(i)] * layer["weight"]
    before = mr.points(obj.data) * MM
    try:
        write_points(obj.data.vertices, rest)
        obj.data.update()
        publish(rig, state, name, obj, rec, data)
    except Exception:
        write_points(obj.data.vertices, before)
        obj.data.update()
        raise


def edit(rig, op):
    state = rig.state()
    tool = op["tool"]
    if tool == "fold" and not op.get("piece"):
        return rig.write_surface(op)
    name = op.get("piece", "cloth")
    if not name.strip() or len(name) > 32:
        raise ValueError("片组名需 1–32 字")
    groups = state["pattern"]
    if name in state.get("proxies", {}):
        raise ValueError("同名 MHCLO 衣片正在使用")
    old = groups.get(name)
    obj = fabric(rig, name) if old else None
    if tool == "cut" and old:
        raise ValueError("片组重名 · 请另取名或明确选择重裁")
    if tool != "cut" and not old:
        raise ValueError("没有片组 · " + name)
    if tool == "visible":
        old["visible"] = bool(op["visible"])
        obj.hide_render = not old["visible"]
        obj.hide_set(obj.hide_render)
        state["show"] = form.attachment_groups(rig.scene)
        rig.scene[TARGET] = stable(state)
        rig.refresh()
        return
    dependents(groups, name)
    if tool == "release" and op.get("remove", False):
        return publish(rig, state, name, None, None, None, obj)
    if tool in ("tailor", "fold", "cloth_weight"):
        return alter(rig, state, op, name, obj)
    if tool in ("cut", "recut") and "paper" in op:
        incoming = op["paper"]
        spec = load_recipe(Path(incoming)) if isinstance(incoming, str) else deepcopy(incoming)
    elif old:
        spec = deepcopy(old["spec"])
    else:
        raise ValueError("请提供 GarmentCode 纸样")
    # Store the expanded, editable paper. Refit never applies the same dart twice.
    plan = op.get("draft", spec.pop("draft", []))
    if plan:
        from .drafting import draft

        spec = draft(spec, plan)
    amend(op, spec)
    sewing = tool in ("fit", "sew", "refit")
    if old and old["solve"] and tool not in ("release", "recut", "refit"):
        raise ValueError("已有落布层 · 先另存并释放，或明确选择重新落布")
    if old and not old["solve"] and tool == "release":
        raise ValueError("未落布。撤片组请使用 remove")
    if old and old["body"] != source_key(state) and tool not in ("recut", "refit"):
        raise ValueError("请切回裁剪时的动作或明确重裁。播放检查不改变原纸样")
    if old and old["frame"] != state["frame"] and tool not in ("recut", "refit"):
        raise ValueError(f"请回第 {old['frame']} 帧处理原裁片，或明确指定重裁")
    if old and tool in ("sew", "fit", "release"):
        data = data_for(rig, old)
        curves = old["curves"]
        if not sewing:
            data = {k: data[k] for k in ("flat", "seams", "wrap", "pin", "faces","mounting") if k in data}
    else:
        data, curves = cutting.cut(spec)
    rec = {
        "spec": spec,
        "curves": curves,
        "body": source_key(state),
        **({"cut_action":state["track"]} if "motion" in state else {}),
        "frame": state["frame"],
        "level": state["display"],
        "visible": True,
        "support": {},
        "folds": [],
        "solve": None,
    }
    with body_inspect.evaluate_all(rig.scene):
        if sewing:
            support = op.get("support", list(old["support"]))
            colliders = [rig.face] + [
                o for o in rig.scene.objects if o.get("os_part") == "rod" and not o.hide_render
            ]
            for k in support:
                proxy = state.get("proxies", {}).get(k)
                if (
                    k == name
                    or (not proxy and (k not in groups or not groups[k]["solve"]))
                    or k in rec["support"]
                ):
                    raise ValueError("请指定已经落布的独立下层 · " + k)
                rec["support"][k] = proxy["mesh"] if proxy else groups[k]["signature"]
                colliders.append(fabric(rig, k))
            cfg = op.get("options", {})
            steps = op.get("steps", 32)
            data["fitted"], measure = fitting.sew(rig.scene, data, steps, colliders, cfg)
            rec["solve"] = {
                "steps": steps,
                "options": cfg,
                "movement": measure,
                "colliders": [o["os_part"] for o in colliders],
            }
        fitting.weld(data, sewing)
        new = fitting.make(rig, name, rec, data)
    try:
        publish(rig, state, name, new, rec, data, obj)
    except Exception:
        mr.discard(new)
        raise


def sculpt(rig, name):
    rig.guard()
    state = rig.state()
    dependents(state["pattern"], name)
    rec = state["pattern"][name]
    if not rec["solve"] or not rec["visible"]:
        raise ValueError("请先显示并落布")
    obj = fabric(rig, name)
    mesh = obj.data.copy()
    scratch = bpy.data.objects.new(TEMP, mesh)
    rig.scene.collection.objects.link(scratch)
    scratch["os_fabric_edit"] = name
    scratch["os_base_key"] = form.digest(state)
    scratch["os_order"] = mr.topology(mesh)
    ids = mesh.attributes.new("os_edit_index", "INT", "POINT")
    ids.data.foreach_set("value", np.arange(len(mesh.vertices), dtype="<i4"))
    mask = mesh.attributes.new(".sculpt_mask", "FLOAT", "POINT")
    mask.data.foreach_set("value", data_for(rig, rec)["pins"].astype("<f4"))
    # Edit in a frozen *posed* copy, so drape can be judged against the skin and other layers.
    posed = mr.points(obj.evaluated_get(bpy.context.evaluated_depsgraph_get()).data) * MM
    write_points(mesh.vertices, posed)
    mesh.update()
    obj.hide_set(True)
    scratch.select_set(True)
    bpy.context.view_layer.objects.active = scratch
    return scratch


def finish(rig, scratch, cancel, label):
    name = scratch["os_fabric_edit"]
    obj = fabric(rig, name)
    if not cancel:
        guard(rig)
        if scratch["os_base_key"] != form.digest(rig.state()):
            raise ValueError("请回手雕前的姿势与设置再收回")
        mesh = scratch.data
        ids = mesh.attributes.get("os_edit_index")
        if (
            not ids
            or not np.array_equal(mr.get(ids.data, "value", "<i4"), np.arange(len(mesh.vertices)))
            or mr.topology(mesh) != scratch["os_order"]
            or scratch.modifiers
            or not np.allclose(scratch.matrix_world, np.eye(4), atol=1.0e-6, rtol=0)
        ):
            raise ValueError("只收布面点位，不接受改点序、修改器或对象变换")
        pose = mr.points(mesh) * MM
        work = obj.copy()
        work.data = obj.data.copy()
        rig.scene.collection.objects.link(work)
        try:
            work.hide_set(False)
            fitting.inverse(work, pose)
            delta = (mr.points(work.data) - mr.points(obj.data)) * MM
            delta[np.linalg.norm(delta, axis=1) < 0.002] = 0.0
        finally:
            mr.discard(work)
        op = {"tool": "sculpt", "piece": name, "name": label}
        alter(rig, rig.state(), op, name, obj, delta)
    obj.hide_set(False)
    mr.discard(scratch)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    rig.refresh()


def write(rig, folder):
    guard(rig)
    records = []
    index = {}
    for i, (name, rec) in enumerate(rig.state()["pattern"].items(), 1):
        data = data_for(rig, rec)
        records.append((name, rec, data))
        stem = f"paper-{i:02d}"
        dump(folder / (stem + ".json"), rec["spec"])
        with (folder / (stem + ".npz")).open("xb") as target:
            np.savez_compressed(target, **data)
        index[name] = {"file": stem, **{k: v for k, v in rec.items() if k != "spec"}}
    dump(folder / "paper.json", index)
    with (folder / "paper.svg").open("x", encoding="utf8") as target:
        target.write(cutting.diagram(records))


def properties(cls):
    from bpy import props as P

    cls.__annotations__.update(
        proxy_allowance=P.FloatProperty(name="另加 mm", min=-30, max=30, default=3.0),
        cloth_panel=P.StringProperty(name="片名", default="front"),
        cloth_edge=P.IntProperty(name="边号", min=0),
        cloth_next=P.StringProperty(name="另一片", default="back"),
        cloth_other=P.IntProperty(name="另一边", min=0),
        cloth_reverse=P.BoolProperty(name="反向配对", default=True),
        cloth_range=P.FloatVectorProperty(name="固定区间", size=2, min=0, max=1, default=(0, 1)),
        cloth_pin=P.FloatProperty(name="固定权", min=0, max=1, default=1),
        cloth_ease=P.FloatVectorProperty(name="松量倍率", size=2, min=0.4, max=3, default=(1, 1)),
        cloth_steps=P.IntProperty(name="步数", min=4, max=200, default=24),
        cloth_material=P.EnumProperty(name="材料",items=[("custom","原设置",""),("voile","薄纱",""),("linen","亚麻",""),("felt","厚呢","")]),
        cloth_relax=P.IntProperty(name="原长预整",min=0,max=2000,default=0),
        cloth_bend=P.FloatProperty(name="抗弯", min=0.001, max=100, default=0.9),
        cloth_below=P.StringProperty(name="下层", description="已落布的片组，以逗号分隔"),
        cloth_gap=P.FloatProperty(name="间隙 mm", min=1, max=50, default=4),
        cloth_line=P.StringProperty(
            name="折线 mm",
            default="-38,-12  -82,-170  -168,-393",
            description="纸样本片的二维坐标，空格分隔多个 x,y",
        ),
        cloth_height=P.FloatProperty(name="褶高 mm", min=-120, max=120, default=20),
        cloth_width=P.FloatProperty(name="半宽 mm", min=0.01, max=500, default=66),
        cloth_ctrl=P.FloatVectorProperty(name="相对控制点", size=2, default=(0.5, -0.06)),
    )


def command(rig, ui, cmd, arg):
    from . import files, panel

    name = ui.paper_op.strip()
    state = rig.state()
    if cmd == "fabric_select":
        ui.paper_op = arg
        ui.cloth_below = ", ".join(state["pattern"][arg]["support"])
        ui.cloth_panel = next(iter(state["pattern"][arg]["curves"]["panels"]))
        return
    if cmd == "fabric_swap":
        tool = "restore_piece" if arg in state.get("unmounted", {}) else "detach"
        rig.edit({"tool": tool, "piece": arg})
        ui.inspect_status = ""
        return
    if cmd == "fabric_allowance":
        rig.edit({"tool": "allowance", "piece": arg, "mm": ui.proxy_allowance})
        ui.inspect_status = ""
        return
    if cmd in ("fabric_mask", "fabric_remove", "fabric_mhclo"):
        if cmd == "fabric_mask":
            rig.edit(
                {"tool": "visible", "piece": arg, "visible": not state["proxies"][arg]["visible"]}
            )
        elif cmd == "fabric_remove":
            rig.edit({"tool": "remove_proxy", "piece": arg})
        else:
            path = Path(bpy.path.abspath(ui.paper_path))
            rig.edit({"tool": "mhclo", "piece": name or path.stem, "source": str(path)})
        ui.inspect_status = ""
        return
    if cmd == "fabric_panel":
        ui.cloth_panel = arg
        ui.cloth_ease = (
            state["pattern"][name]["spec"].get("studio", {}).get("ease", {}).get(arg, [1, 1])
        )
        return
    if cmd == "fabric_export":
        rig.guard()
        folder = files.fresh(files.unique(Path(rig.scene["os_project"]) / "paper"))
        write(rig, folder)
        ui.status = str(folder)
        if not bpy.app.background:
            bpy.ops.wm.url_open(url=(folder / "paper.svg").as_uri())
        return
    if cmd == "fabric_sculpt":
        target = sculpt(rig, name)
        panel.focus(bpy.context, target)
        bpy.ops.object.mode_set(mode="SCULPT")
        return
    op = {"piece": name, "tool": cmd.removeprefix("fabric_")}
    if cmd == "fabric_cut":
        path = Path(bpy.path.abspath(ui.paper_path))
        if not path.is_file():
            raise ValueError("先选一份 GarmentCode JSON")
        name = op["piece"] = name or path.stem
        op["paper"] = str(path)
    elif cmd == "fabric_visible":
        op["piece"] = arg
        op["visible"] = not state["pattern"][arg]["visible"]
    elif cmd == "fabric_release":
        op["remove"] = bool(arg)
    elif cmd == "fabric_sew":
        cfg={"bend":ui.cloth_bend,"gap_mm":ui.cloth_gap}
        if ui.cloth_material!="custom":
            cfg.update(fitting.preset(ui.cloth_material))
        if ui.cloth_relax:
            cfg["relax"]=ui.cloth_relax
        op.update(
            support=[k.strip() for k in ui.cloth_below.replace("，", ",").split(",") if k.strip()],
            steps=ui.cloth_steps,
            options=cfg,
        )
    elif cmd in ("fabric_pin", "fabric_unpin"):
        op.update(
            panel=ui.cloth_panel,
            edge=ui.cloth_edge,
            interval=list(ui.cloth_range),
            value=ui.cloth_pin,
        )
    elif cmd == "fabric_adjust":
        op["panel"] = ui.cloth_panel
        if arg == "ease":
            op["ease"] = list(ui.cloth_ease)
        else:
            op.update(
                edge=ui.cloth_edge,
                curvature=None
                if arg == "line"
                else {"type": "quadratic", "params": [list(ui.cloth_ctrl)]},
            )
    elif cmd == "fabric_stitch":
        op["pair"] = [
            {"panel": ui.cloth_panel, "edge": ui.cloth_edge},
            {"panel": ui.cloth_next, "edge": ui.cloth_other},
        ]
        if not ui.cloth_reverse:
            op["pair"].append("right_wrong")
    elif cmd == "fabric_unpick":
        op["index"] = int(arg)
    elif cmd == "fabric_fold":
        pts = [[float(n) for n in p.split(",")] for p in ui.cloth_line.strip().split()]
        op.update(
            panel=ui.cloth_panel,
            path=pts,
            width=ui.cloth_width,
            height=ui.cloth_height,
            curved=True,
            smooth=2,
            name=ui.label.strip() or "收褶",
        )
    elif cmd == "fabric_cloth_weight":
        idx, weight = arg.split(":")
        op.update(index=int(idx), weight=float(weight) if weight else ui.amount_layer)
    rig.edit(op)
    if cmd == "fabric_cut":
        command(rig, ui, "fabric_select", name)
    ui.inspect_status = ""


def draw(layout, ui, info):
    from .panel import button, section

    groups = info["pattern"]
    if info["source"].get("profile") == "old_sea_body":
        from .pattern import PIECES

        orig = section(layout, "production_old", "原试件衣片")
        if orig:
            row = orig.row(align=True)
            for k, (label, _) in PIECES.items():
                word = "重装" if k in info.get("unmounted", {}) else "撤下"
                button(row, word + label, "fabric_swap", k)
        for name, r in info.get("proxies", {}).items():
            row = layout.row(align=True)
            row.label(text="MHCLO  ·  " + name)
            button(row, "", "fabric_mask", name, icon="HIDE_OFF" if r["visible"] else "HIDE_ON")
            button(row, "撤下", "fabric_remove", name)
            row = layout.row(align=True)
            row.prop(ui, "proxy_allowance")
            button(row, f"改留隙   {r.get('offset_mm', 0):.1f}", "fabric_allowance", name)
    for name, r in groups.items():
        row = layout.row(align=True)
        caption = name + ("  ·  已落布" if r["solve"] else "  ·  包覆")
        button(row, caption, "fabric_select", name, ui.paper_op == name)
        button(row, "", "fabric_visible", name, icon="HIDE_OFF" if r["visible"] else "HIDE_ON")
    box = section(layout, "production_paper", "添加裁片组", bool(groups))
    if box:
        box.prop(ui, "paper_op", placeholder="新名称")
        box.prop(ui, "paper_path", text="", placeholder="GarmentCode JSON 或 MHCLO")
        row = box.row(align=True)
        button(row, "纸样包覆", "fabric_cut", icon="IMPORT")
        if info["source"].get("profile") == "old_sea_body":
            button(row, "贴合 MHCLO", "fabric_mhclo", icon="MOD_DATA_TRANSFER")
    if not groups:
        layout.label(text="可从下方读入 fixtures/sew.json")
        return
    button(layout, "展开平面 · 导出原纸样", "fabric_export", icon="UV")
    rec = groups.get(ui.paper_op)
    if not rec:
        return
    layout.label(text=f"{ui.paper_op}   /   包覆帧 {rec['frame']}    层级 {rec['level']}")
    row = layout.row(align=True)
    for k in rec["curves"]["panels"]:
        button(row, k, "fabric_panel", k, k == ui.cloth_panel)
    if rec["solve"]:
        if rec["support"]:
            layout.label(text="依托  " + ", ".join(rec["support"]))
        row = layout.row(align=True)
        button(row, "手雕布面", "fabric_sculpt", icon="SCULPTMODE_HLT")
        button(row, "退回包覆", "fabric_release", icon="LOOP_BACK")
        box = section(layout, "production_folds", "定向褶与手雕层", False)
        if box:
            box.prop(ui, "label")
            box.prop(ui, "cloth_line")
            row = box.row(align=True)
            row.prop(ui, "cloth_height")
            row.prop(ui, "cloth_width")
            button(box, "按本片纸面线收褶", "fabric_fold")
            if rec["folds"]:
                box.prop(ui, "amount_layer", text="权重")
            for i, f in enumerate(rec["folds"]):
                row = box.row(align=True)
                title = f"{f['op'].get('name', '修形')}  {f['weight']:.2f}"
                button(row, title, "fabric_cloth_weight", f"{i}:")
                button(row, "关", "fabric_cloth_weight", f"{i}:0")
                button(row, "开", "fabric_cloth_weight", f"{i}:1")
    else:
        box = section(layout, "production_seams", "裁边、固定和缝合", False)
        if box:
            box.prop(ui, "cloth_edge")
            row = box.row(align=True)
            row.prop(ui, "cloth_ease")
            button(row, "改松量", "fabric_adjust", "ease")
            box.prop(ui, "cloth_ctrl")
            row = box.row(align=True)
            button(row, "改二次曲边", "fabric_adjust", "curve")
            button(row, "直边", "fabric_adjust", "line")
            box.prop(ui, "cloth_range")
            row = box.row(align=True)
            row.prop(ui, "cloth_pin")
            button(row, "固定", "fabric_pin")
            button(row, "解开", "fabric_unpin")
            row = box.row(align=True)
            row.prop(ui, "cloth_next")
            row.prop(ui, "cloth_other")
            row = box.row(align=True)
            row.prop(ui, "cloth_reverse")
            button(row, "连缝", "fabric_stitch")
            for i, s in enumerate(rec["curves"]["seams"]):
                row = box.row(align=True)
                row.label(text=f"S{i + 1}    " + " / ".join(k + f" E{e}" for k, e in s["ends"]))
                button(row, "拆", "fabric_unpick", i)
        layout.prop(ui, "cloth_below", placeholder="片组名，逗号分隔")
        row = layout.row(align=True)
        row.prop(ui, "cloth_gap")
        row.prop(ui, "cloth_material")
        if ui.cloth_material=="custom":
            layout.prop(ui,"cloth_bend")
        layout.prop(ui,"cloth_relax")
        row = layout.row(align=True)
        row.prop(ui, "cloth_steps")
        button(row, "在本帧落布", "fabric_sew", icon="MOD_CLOTH")
    button(layout, "撤下本片组", "fabric_release", "remove", icon="REMOVE")
