"""Independent dress forms. Same cutting, stitching and publication as the FormRig."""

import hashlib
import json
from pathlib import Path
from types import SimpleNamespace

import bpy
import numpy as np

from . import cutting, drafting, fitting, native, tailoring, wardrobe
from . import multires as mr
from .files import fresh, load_recipe
from .rig import dump, write
from .surface import MM, unit


def support(scene, s):
    """Closed lathed support or turned fastener. Same profile for fitting and playback."""
    c = np.array(s["centre"], float)
    axis = unit(np.array(s.get("axis", [0, 0, 1]), float))
    x = unit(np.cross([0, 1, 0] if abs(axis[1]) < 0.9 else [0, 0, 1], axis))
    y = np.cross(axis, x)
    n = 72
    t = np.arange(n) * 2 * np.pi / n
    rings = []
    for row in s["profile"]:
        z, a, b, *offset = row
        rings.append(
            c
            + axis * z
            + np.outer(a * np.cos(t), x)
            + np.outer(b * np.sin(t), y)
            + (offset or [0, 0, 0])
        )
    # Handedness changes when writing from forward-positive space.
    f = [list(range(n))]
    for k in range(1, len(rings)):
        for i in range(n):
            a, b = n * k + i, n * k + (i + 1) % n
            f.append([a - n, a, b, b - n])
    f.append(list(range(n * len(rings) - 1, n * (len(rings) - 1) - 1, -1)))
    mat = native.material("OS · " + s["name"], s["color"], s.get("roughness", 0.55))
    mat.node_tree.nodes.get("Principled BSDF").inputs["Metallic"].default_value = s.get("metal", 0)
    obj = native.mesh(scene, s["name"], np.vstack(rings), f, [mat])
    obj.data.polygons[0].use_smooth = obj.data.polygons[-1].use_smooth = False
    obj["os_support"] = s["name"]
    return obj


def lengths(paper, d):
    result = {}
    for label, panel in paper["panels"].items():
        for i, e in enumerate(panel["edges"]):
            result[f"{label}.{i}"] = [
                round(float(np.linalg.norm(np.diff(d[k][e["ids"]], axis=0), axis=1).sum()), 3)
                for k in ("flat", "wrap", "placed", "fitted")
            ]
    f = d["faces"]

    def size(key):
        return np.linalg.norm(d[key][f] - d[key][np.roll(f, 1, axis=1)], axis=2)

    rest = size("flat")
    return dict(
        mm=result,
        ratio={
            k: np.quantile(size(k) / rest, [0.01, 0.5, 0.99, 1]).round(5).tolist()
            for k in ("wrap", "placed", "fitted")
        },
    )


def fit(sc, recipe, out, prev, cloth):
    forms = {s["name"]: support(sc, s) for s in recipe["supports"]}
    pieces = {}
    records = []
    for index, p in enumerate(recipe["pieces"]):
        name = p["name"]
        if name in forms or name in pieces:
            raise ValueError("裁片与支撑名必须唯一")
        spec = drafting.draft(p["paper"], p.get("draft", []))
        preset = cloth or p["material"]
        cfg = dict(
            **fitting.preset(preset), quality=8, relax=200, air=5, self_mm=4, gap_mm=4, skin_mm=3
        )
        cfg.update(p.get("physics", {}))
        steps = p["steps"]
        inputs = [
            spec,
            p["on"],
            recipe["supports"],
            cfg,
            steps,
            [rec["signature"] for _, rec, _ in records],
        ]
        sig = hashlib.sha256(json.dumps(inputs, sort_keys=True).encode()).hexdigest()
        file = Path(f"fit-{index}.npz")
        if prev:
            with np.load(prev / file, allow_pickle=False) as archive:
                data = {k: archive[k] for k in archive.files}
            rec = load_recipe(prev / file.with_suffix(".json"))
            if rec["signature"] != sig:
                raise ValueError("试身、纸样、材料或支撑已变，请移除 --fit 重新落布")
        else:
            data, curves = cutting.cut(spec)
            print(name, preset, len(data["flat"]), flush=True)
            support_parts = [forms[k] if k in forms else pieces[k] for k in p["on"]]
            data["fitted"], sew = fitting.sew(sc, data, steps, support_parts, cfg)
            fitting.weld(data, True)
            data.setdefault("placed", data["wrap"])
            stats = lengths(curves, data)
            print(name, sew, stats["ratio"], flush=True)
            if (
                max(max(x[1:]) / x[0] for x in stats["mm"].values()) > 1.5
                or stats["ratio"]["fitted"][2] > 1.2
            ):
                raise ValueError("纸样拉伸过大，检查配边、固定线和支撑")
            rec = dict(
                folds=[],
                signature=sig,
                spec=spec,
                curves=curves,
                material=preset,
                physics=cfg,
                solve=sew,
                lengths=stats,
            )
        obj = fitting.make(SimpleNamespace(scene=sc, arm=None), name, rec, data)
        obj.name = "S1." + name
        pieces[name] = obj
        records.append((name, rec, data))
        np.savez_compressed(out / file, **data)
        dump(out / file.with_suffix(".json"), rec)
    (out / "paper.svg").write_text(cutting.diagram(records))
    return records, pieces, forms


def flat_export(out, records):
    """Flat pieces, preserved physical scale and UV correspondence. No sewn or thickened edges."""
    with (out / "S0.obj").open("x", encoding="utf-8") as fh:
        print(
            "# Thin panels in metres. For pins, seam direction and pairing see fit-*.json", file=fh
        )
        origin = 0.0
        start = 1
        for name, rec, d in records:
            xy = fitting.paper_layout(rec, d)
            uv = (xy + 5) / (xy.max() + 10.0)
            for x, y in (xy + [origin, 0]) / 1000.0:
                print(f"v {x:.8f} {y:.8f} 0", file=fh)
            for u, v in uv:
                print(f"vt {u:.8f} {v:.8f}", file=fh)
            for label, part in rec["curves"]["panels"].items():
                print(f"o {name}.{label}", file=fh)
                a, b = part["range"]
                tri = d["faces"]
                for f in tri[(tri[:, 0] >= a) & (tri[:, 0] < b)] + start:
                    print("f", *(f"{i}/{i}" for i in f), file=fh)
            start += len(xy)
            origin += xy[:, 0].max() + 40


def save(out, name):
    bpy.context.view_layer.update()
    bpy.ops.wm.save_as_mainfile(filepath=str(out / (name + ".blend")), compress=True, copy=True)


def build(opt):
    recipe = load_recipe(opt.recipe)
    out = fresh(opt.out.resolve())
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.fps = 30
    if opt.cloth:
        for p in recipe["pieces"]:
            p["material"] = opt.cloth
    dump(out / "source.json", recipe)
    records, pieces, forms = fit(sc, recipe, out, opt.fit, opt.cloth)
    flat_export(out, records)
    save(out, "S1")
    sculpt(recipe, out, records, pieces, opt.edit)
    save(out, "S4")
    from . import cloth_exchange

    cloth_exchange.bundle(sc, recipe, records, pieces, forms, out, save)


def fair(xyz, tri, weight, passes):
    """Fair the loose cloth only. Keep the boundary curve independent of the interior."""
    border = np.array(wardrobe.boundary(tri), int)
    e = np.vstack((tri[:, [0, 1]], tri[:, [1, 2]], tri[:, [2, 0]]))
    a, b = e[~np.isin(e[:, 0], border)].T
    a, b = np.r_[a, border[:, 0], border[:, 1]], np.r_[b, border[:, 1], border[:, 0]]
    num = np.bincount(a)[:, None]
    for _ in range(passes):
        target = np.column_stack([np.bincount(a, j) for j in xyz[b].T]) / num
        xyz = xyz + weight[:, None] * (target - xyz)
    return xyz


def sculpt(recipe, out, records, pieces, edit):
    for stage in ["S2", "S3", "S4"]:
        for p, (name, rec, d) in zip(recipe["pieces"], records):
            obj = pieces[name]
            obj.name = stage + "." + name
            if stage == "S2":
                xyz = fair(d["xyz"], d["tri"], (1 - d["pins"]) * 0.47, p.get("smooth", 4))
                write(obj.data.vertices, xyz)
                obj.data.update()
            if stage == "S3":
                for op in p.get("folds", []):
                    delta = tailoring.crease(obj, rec, d, op)
                    write(
                        obj.data.vertices,
                        mr.points(obj.data) * MM + delta * (1 - d["pins"])[:, None],
                    )
                    obj.data.update()
                    rec["folds"].append({"op": op})
            if stage != "S4":
                continue
            obj["pattern_signature"] = rec["signature"]
            if edit:
                with bpy.data.libraries.load(str(edit.resolve()), link=False) as (old, new):
                    if obj.name not in old.objects:
                        raise ValueError("未找到同名雕刻工作面 " + obj.name)
                    new.objects = [obj.name]
                item = new.objects[0]
                if (
                    item.get("pattern_signature") != rec["signature"]
                    or mr.topology(item.data) != mr.topology(obj.data)
                    or not mr.level(item)
                    or not np.allclose(item.matrix_world, obj.matrix_world)
                ):
                    raise ValueError("雕刻源、变换或网格对应已改变")
                mr.validate(item)
                grid = mr.grids(item)
                grid.levels = grid.render_levels = grid.total_levels
                grid.show_render = grid.show_viewport = True
                mr.discard(obj)
                bpy.context.scene.collection.objects.link(item)
                item.name = stage + "." + name
                pieces[name] = item
                continue
            mr.subdivide(obj, 2)
            with mr.evaluated(obj) as mesh:
                work = mr.WorkingSurface(mesh)
                verts = work.rest
                normal = work.normals
                # Perimeter relief follows the actual unsewn edges, including the slit.
                edge_count = np.bincount(mr.get(mesh.loops, "edge_index", "<i4"))
                boundary = np.unique(mr.get(mesh.edges, "vertices", "<i4", 2)[edge_count == 1])
                distance = work.distance(boundary, 22.0)
                lip = p.get("turn_mm", 8)
                lift = 0.85 * np.exp(-(((distance - 2.0) / 3.85) ** 2)) - 0.54 * np.exp(
                    -(((distance - lip) / 2.25) ** 2)
                )
                lift += 0.27 * np.exp(-(((distance - lip - 3.3) / 2.0) ** 2))
                for brush in p.get("detail", []):
                    lift += tailoring.stroke(verts, brush)[0]
                target = verts + normal * lift[:, None]
            mr.reshape(obj, target)
        if stage != "S4":
            save(out, stage)
    (out / "strokes.svg").write_text(cutting.diagram(records))
