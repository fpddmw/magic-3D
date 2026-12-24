"""F6–F10. Edit the copy in the same 旧海 sidebar used for the other workshop stages."""

import json
import subprocess
import time

import bpy
import numpy as np

from . import multires as mr
from .rig import open_source
from finishing import forge, surface as api


def source(scene):
    return json.loads(scene["finish_recipe"])


def instruments(obj, part):
    if "window" in part.get("trace", {}):
        obj["edge_lift"] = float(part["trace"]["lift"])
    elif "trace" in part:
        trace = part["trace"]
        for name in ("inset", "lift", "period", "wave"):
            obj["edge_" + name] = float(trace.get(name, 0.2 * trace["radii"][1] if name == "lift" else 0.0))
        obj["edge_width"] = float(trace["radii"][0]) * 2.0
        obj["edge_trim"] = list(map(float, trace.get("trim", [0.0, 0.0])))
    else:
        for i, stroke in enumerate(part.get("strokes", [])):
            obj[f"height_{i}"] = float(stroke["height"])
            obj[f"width_{i}"] = float(stroke["width"])
            obj[f"enabled_{i}"] = stroke.get("enabled", True)
        obj["automatic_uv"] = bool(part.get("unwrap", False))
    obj["finish_use"] = True
    obj["finish_material"] = part["material"]


def properties(scene):
    spec = source(scene)
    by_key = {o["finish_id"]: o for o in scene.objects if "finish_id" in o}
    keep = []
    for part in spec["parts"]:
        obj = by_key[part["id"]]
        if not obj["finish_use"]:
            continue
        part["material"] = obj["finish_material"]
        if "window" in part.get("trace", {}):
            part["trace"]["lift"] = obj["edge_lift"]
        elif "trace" in part:
            trace = part["trace"]
            for k in ("inset", "lift", "period", "wave"):
                trace[k] = obj["edge_" + k]
            trace["radii"][0] = obj["edge_width"] * 0.5
            trace["trim"] = list(obj["edge_trim"])
        else:
            part["unwrap"] = obj["automatic_uv"]
            for i, stroke in enumerate(part.get("strokes", [])):
                for k in ("height", "width", "enabled"):
                    stroke[k] = obj[f"{k}_{i}"]
        keep.append(part)
    spec["parts"] = keep
    for key, paint in spec["materials"].items():
        for name in ("base", "rough", "metal", "sheen", "grain", "hair"):
            val = scene["finish_" + key + "_" + name]
            paint[name] = val if isinstance(val, str) else round(float(val), 5)
    return spec


def add_mesh(scene, obj):
    if not obj or obj.type != "MESH" or "finish_id" in obj:
        raise ValueError("选择一件尚未纳入的网格")
    spec = source(scene)
    dims = np.sort(np.array(obj.dimensions) * 1000.0)
    if dims[1] < 0.001:
        raise ValueError("需要实际表面")
    name = f"patch{len(spec['parts']) + 1:03d}"
    while any(p["id"] == name for p in spec["parts"]):
        name += "b"
    part = dict(
        id=name,
        object=obj.name,
        role="body",
        mm=[float(dims[2]), float(dims[1])],
        material=next(iter(spec["materials"])),
        unwrap=not obj.data.uv_layers.active,
    )
    spec["parts"].append(part)
    scene["finish_recipe"] = json.dumps(spec, ensure_ascii=False)
    instruments(obj, part)
    forge.paint(obj, part, spec["materials"])


def edition(scene):
    spec = properties(scene)
    if not spec["parts"]:
        raise ValueError("请至少保留一件源网格")
    dest = api.WORK / "edits" / time.strftime("%Y%m%d-%H%M%S")
    dest.mkdir(parents=True, exist_ok=False)
    api.dump(dest / "recipe.json", spec)
    blend = dest / "edit.blend"
    bpy.ops.wm.save_as_mainfile(filepath=str(blend), compress=True, copy=True)
    with (dest / "build.log").open("x") as out:
        status = subprocess.run(
            [
                str(api.WB / "studio.command"),
                "finish",
                "build",
                str(dest / "recipe.json"),
                str(dest / "edition"),
                "--edit",
                str(blend),
            ],
            stdout=out,
            stderr=subprocess.STDOUT,
        )
    if status.returncode:
        raise ValueError("未发布。保留副本 " + str(dest / "build.log"))
    scene["finish_last"] = str(dest / "edition")
    return scene["finish_last"]


class OS_OT_finish(bpy.types.Operator):
    bl_idname = "os.finish"
    bl_label = "整装工艺"
    action: bpy.props.StringProperty()
    key: bpy.props.StringProperty()

    def execute(self, context):
        sc, ob = context.scene, context.object
        try:
            if self.action == "select":
                bpy.ops.object.select_all(action="DESELECT")
                obj = sc.objects[self.key]
                obj.hide_set(False)
                obj.select_set(True)
                context.view_layer.objects.active = obj
            elif self.action == "view":
                subprocess.Popen([str(api.WB / "studio.command"), "finish", "view", sc["finish_last"]])
            elif self.action == "add":
                add_mesh(sc, ob)
            elif self.action == "subdivide":
                mr.subdivide(ob, 2).uv_smooth = "NONE"
            elif self.action == "publish":
                self.report({"INFO"}, edition(sc))
            elif self.action == "apply":
                spec = properties(sc)
                for item in spec["parts"]:
                    obj = next(x for x in sc.objects if x.get("finish_id") == item["id"])
                    forge.paint(obj, item, spec["materials"])
                    if obj == ob and "trace" not in item:
                        forge.press(ob, item)
            elif self.action == "material":
                ob["finish_material"] = self.key
                spec = properties(sc)
                part = next(p for p in spec["parts"] if p["id"] == ob["finish_id"])
                forge.paint(ob, part, spec["materials"])
            elif self.action == "toggle":
                ob.hide_set(True)
        except Exception as exc:
            self.report({"ERROR"}, str(exc))
            return {"CANCELLED"}
        return {"FINISHED"}


def control(ui, label, action, key=""):
    op = ui.operator("os.finish", text=label)
    op.action = action
    op.key = key


class OS_PT_finish(bpy.types.Panel):
    bl_space_type = "VIEW_3D"
    bl_region_type = "UI"
    bl_category = "旧海"
    bl_label = "F6–F10  ·  整装工艺"

    @classmethod
    def poll(cls, context):
        return "finish_recipe" in context.scene

    def draw(self, context):
        sc, ob = context.scene, context.object
        ui = self.layout
        spec = source(sc)
        ui.label(text=spec["title"])
        if context.mode != "OBJECT":
            ui.label(text="保留手雕，返回物体模式再发布")
            return
        grid = ui.grid_flow(columns=2, align=True)
        for entry in sc.objects:
            if "finish_id" in entry:
                control(grid, entry["finish_id"], "select", entry.name)
        if ob and ob.type == "MESH":
            if "finish_id" not in ob:
                control(ui, "加入当前网格", "add")
            else:
                part = next(p for p in spec["parts"] if p["id"] == ob["finish_id"])
                ui.prop(ob, '["finish_use"]', text="随此次版本发布")
                if ob["finish_use"]:
                    if "window" in part.get("trace", {}):
                        ui.prop(ob, '["edge_lift"]', text="贴边厚度与面向 mm")
                    elif "trace" in part:
                        ui.label(text="随原片重新定位 · 发布时重算")
                        for k, title in zip(
                            ("inset", "lift", "width", "period", "wave", "trim"),
                            ("进深", "抬高", "线宽", "节距", "起伏", "两端收针"),
                        ):
                            ui.prop(ob, '["edge_' + k + '"]', text=title + " mm")
                    else:
                        mod = mr.grids(ob)
                        if mod:
                            ui.prop(mod, "levels", text="雕刻显示级")
                        else:
                            control(ui, "加两级 Multires", "subdivide")
                        ui.prop(ob, '["automatic_uv"]', text="按网格重新展 UV")
                        for i in range(len(part.get("strokes", []))):
                            row = ui.row(align=True)
                            row.prop(ob, f'["enabled_{i}"]', text=str(i + 1))
                            row.prop(ob, f'["height_{i}"]', text="深")
                            row.prop(ob, f'["width_{i}"]', text="宽")
                    k = ob["finish_material"]
                    ui.label(text="材料 · " + spec["materials"][k]["label"])
                    grid = ui.grid_flow(columns=2, align=True)
                    for name, p in spec["materials"].items():
                        control(grid, p["label"], "material", name)
                    for name, title in zip(
                        ("base", "rough", "metal", "sheen", "grain", "hair"),
                        ("sRGB", "粗糙", "金属", "绒光", "织理", "方向性"),
                    ):
                        ui.prop(sc, '["finish_' + k + "_" + name + '"]', text=title)
                    control(ui, "更新雕刻与色样", "apply")
                control(ui, "暂时隐去", "toggle")
        control(ui, "另存源件并发布", "publish")
        if sc.get("finish_last"):
            control(ui, "Godot 打开已发布版", "view")


def install(folder):
    if folder.is_dir():
        folder = folder / "source.blend"
    scene = open_source(folder, preserve=True)
    if "finish_recipe" not in scene:
        scene["finish_recipe"] = json.dumps(
            dict(
                schema=1,
                parts=[],
                title="源件另存",
                materials=api.read(api.HERE / "library.json"),
                size=2048,
                padding=16,
                ratios=[0.25, 0.07],
                alternates=list(api.read(api.HERE / "library.json")),
            )
        )
    spec = source(scene)
    records = {p["id"]: p for p in spec["parts"]}
    for o in scene.objects:
        if o.get("finish_id") in records:
            instruments(o, records[o["finish_id"]])
    for key, paint in spec["materials"].items():
        for name in ("base", "rough", "metal", "sheen", "grain", "hair"):
            k = "finish_" + key + "_" + name
            scene[k] = paint[name] if name == "base" else float(paint[name])
            if name != "base":
                scene.id_properties_ui(k).update(min=0.0, max=1.0, precision=3)
    scene["finish_last"] = str(folder.parent) if (folder.parent / "edition.json").is_file() else ""
    for cls in (OS_OT_finish, OS_PT_finish):
        if not getattr(bpy.types, cls.__name__, None):
            bpy.utils.register_class(cls)
    for area in bpy.context.screen.areas:
        if area.type == "VIEW_3D":
            space = area.spaces.active
            space.show_region_ui = True
            space.shading.color_type = "OBJECT"
            space.clip_start = 0.0001
    return scene
