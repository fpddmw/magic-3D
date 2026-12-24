"""A copy-only sculpt / republish page in the existing studio."""

import subprocess
from pathlib import Path

import bpy
from mathutils import Vector

from . import multires as mr
from .files import fresh, load_recipe, unique
from .rig import WORK, open_source

HERE = Path(__file__).resolve().parents[1]
STAGES = (("S1", "原解"), ("S2", "轮廓"), ("S3", "主褶"), ("S4", "细修"))


def show(sc, code, active=None):
    if bpy.context.mode != "OBJECT":
        bpy.ops.object.mode_set(mode="OBJECT")
    chosen = None
    for ob in sc.objects:
        if not ob.get("os_fabric"):
            continue
        match = ob.name.startswith(code + ".")
        ob.hide_set(not match)
        ob.hide_render = not match
        ob.hide_select = code != "S4" or not match
        ob.select_set(False)
        if match and (chosen is None or ob.name == active):
            chosen = ob
    sc["drape_stage"] = code
    bpy.context.view_layer.objects.active = chosen
    if code == "S4":
        chosen.select_set(True)


def preserve(sc):
    show(sc, "S4", bpy.context.object.name if bpy.context.object else None)
    for ob in sc.objects:
        if ob.name.startswith("S4."):
            mr.validate(ob)
    dst = fresh(unique(WORK / "drape" / "edits"))
    file = dst / "edit.blend"
    if "FINISHED" not in bpy.ops.wm.save_as_mainfile(filepath=str(file), copy=True, compress=True):
        raise OSError("无法另存雕刻面")
    return file


def publish(folder, file):
    out = file.parent / "result"
    log = file.parent / "publish.log"
    with log.open("x") as fh:
        rc = subprocess.run(
            [
                str(HERE / "studio.command"),
                "drape",
                str(folder / "source.json"),
                "--fit",
                str(folder),
                "--edit",
                str(file),
                "--out",
                str(out),
            ],
            stdout=fh,
            stderr=subprocess.STDOUT,
            check=False,
        )
    if rc.returncode:
        raise ValueError("发布失败，副本已留存。详见 " + str(log))
    return out


class OS_OT_drape(bpy.types.Operator):
    bl_idname = "os.drape"
    bl_label = "独立试身"
    action: bpy.props.StringProperty()

    def execute(self, context):
        sc = context.scene
        folder = Path(sc["drape_origin"])
        cmd = self.action
        try:
            if cmd in dict(STAGES):
                show(sc, cmd)
            elif cmd.startswith("S4."):
                show(sc, "S4", cmd)
                bpy.ops.object.mode_set(mode="SCULPT")
            elif cmd == "paper":
                bpy.ops.wm.url_open(url=(folder / "strokes.svg").as_uri())
            elif cmd == "base":
                for ob in sc.objects:
                    if ob.get("os_support"):
                        ob.hide_set(not ob.hide_get())
            elif cmd == "replay":
                subprocess.Popen(
                    [str(HERE / "Motion.command"), sc.get("drape_result", str(folder)), str(folder)]
                )
            else:
                file = preserve(sc)
                if cmd == "publish":
                    result = publish(folder, file)
                    sc["drape_result"] = str(result)
                    self.report({"INFO"}, "已更新回放副本 " + str(result))
                else:
                    self.report({"INFO"}, "已另存 " + str(file))
        except (ValueError, RuntimeError, OSError, KeyError, TypeError) as error:
            self.report({"ERROR"}, str(error))
            return {"CANCELLED"}
        return {"FINISHED"}


class OS_PT_drape(bpy.types.Panel):
    bl_space_type = "VIEW_3D"
    bl_region_type = "UI"
    bl_category = "旧海"
    bl_label = "制衣 · 独立试身"

    def draw(self, context):
        sc = context.scene
        layout = self.layout
        layout.operator("os.drape", text="展开纸样和褶线").action = "paper"
        grid = layout.grid_flow(columns=2, align=True)
        for code, label in STAGES:
            grid.operator(
                "os.drape", text=code + "  " + label, depress=sc["drape_stage"] == code
            ).action = code
        layout.operator("os.drape", text="支架与硬件显隐").action = "base"
        layout.separator()
        layout.label(text="编辑副本 · 保留控制网")
        for ob in sc.objects:
            if ob.name.startswith("S4."):
                layout.operator("os.drape", text="雕刻   " + ob.name[3:]).action = ob.name
                if ob == context.object:
                    mod = mr.grids(ob)
                    if mod:
                        layout.prop(
                            mod,
                            "sculpt_levels" if context.mode == "SCULPT" else "levels",
                            text="细分级别",
                        )
        layout.separator()
        layout.operator("os.drape", text="另存雕刻副本").action = "save"
        layout.operator("os.drape", text="另存并重建游戏面").action = "publish"
        layout.operator(
            "os.drape",
            text="Godot · 原版与重建版" if "drape_result" in sc else "Godot · 原解与成品",
        ).action = "replay"
        if "drape_result" in sc:
            layout.label(text=Path(sc["drape_result"]).parent.name)


def install(folder):
    recipe = load_recipe(folder / "source.json")
    sc = open_source(folder / "S4.blend")
    sc["drape_origin"] = str(folder)
    for code, label in STAGES[:-1]:
        with bpy.data.libraries.load(str(folder / (code + ".blend")), link=False) as (src, dst):
            dst.objects = [n for n in src.objects if n.startswith(code + ".")]
        for ob in dst.objects:
            sc.collection.objects.link(ob)
    bpy.context.view_layer.update()
    for ob in sc.objects:
        if ob.get("os_support"):
            ob.hide_select = True
        for mat in ob.data.materials:
            if mat and mat.node_tree:
                node = mat.node_tree.nodes.get("Principled BSDF")
                if node:
                    mat.diffuse_color = node.inputs["Base Color"].default_value
    from . import cloth_dynamics
    cloth_dynamics.register()
    for cls in (OS_OT_drape, OS_PT_drape):
        bpy.utils.register_class(cls)
    show(sc, "S4")
    c = recipe["centre"]
    for area in bpy.context.screen.areas:
        if area.type != "VIEW_3D":
            continue
        space = area.spaces.active
        space.show_region_ui = True
        space.overlay.show_overlays = False
        space.shading.color_type = "MATERIAL"
        space.shading.show_cavity = True
        v = space.region_3d
        v.view_perspective = "ORTHO"
        v.view_rotation = Vector((0, 1, -0.08)).to_track_quat("-Z", "Y")
        v.view_location = Vector((c[0], -c[1], c[2])) * 0.001
        v.view_distance = recipe["size"] * 0.0011
    if not bpy.app.background:

        def activate():
            for area in bpy.context.screen.areas:
                if area.type == "VIEW_3D":
                    for region in area.regions:
                        if region.type == "UI":
                            with bpy.context.temp_override(area=area, region=region):
                                region.active_panel_category = "旧海"

        bpy.app.timers.register(activate, first_interval=0.45)
