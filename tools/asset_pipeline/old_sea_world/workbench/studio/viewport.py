"""Display-only guides for the native Blender views. Never move the head to align a view."""

import json
from math import cos, radians, sin
from pathlib import Path

import blf
import bpy
import gpu
import numpy as np
from bpy_extras import view3d_utils
from gpu_extras.batch import batch_for_shader
from gpu_extras.presets import draw_texture_2d
from mathutils import Vector
from mathutils.bvhtree import BVHTree

from . import bases, measure, views
from .surface import MM

_cache = None
_plate = None
_font = 0


def secondary(context):
    return [
        a
        for a in context.screen.areas
        if a.type == "VIEW_3D" and not a.spaces.active.show_region_ui
    ]


def pin(context, name):
    items = secondary(context)
    if not items:
        raise ValueError("请先保留一个旁视口")
    _, angle, pitch, _mid, span, roll = views.table(context.scene)[name]
    a, b = radians(-angle), radians(pitch)
    backward = Vector((sin(a) * cos(b), -cos(a) * cos(b), sin(b)))
    rot = (-backward).to_track_quat("-Z", "Y")
    rot = rot.to_euler()
    rot.rotate_axis("Z", radians(roll))
    for area in items:
        space = area.spaces.active
        rv = space.region_3d
        space.lens = (
            context.scene.camera.data.lens if context.scene.get("os_base") == "body" else 91.66
        )
        rv.view_perspective = "ORTHO" if context.scene.os_edit.aux_ortho else "PERSP"
        rv.view_rotation = rot.to_quaternion()
        rv.view_location = views.centre(context.scene, name)
        proportion = max(1.0, area.height / max(1.0, area.width))
        if context.scene.get("os_base") == "body" and name in ("palm", "inner", "neck", "detail"):
            proportion = max(1.0, proportion * 0.48)
        rv.view_distance = span * space.lens / 72.0 * proportion
        area.tag_redraw()


def prepare_plate(rig):
    """Decode the packed original once per card, outside any draw callback."""
    global _plate
    from base64 import b64decode
    from tempfile import TemporaryDirectory

    sc = rig.scene
    card = measure.reference(sc)
    if _plate:
        img = bpy.data.images.get(_plate[0])
        if img and not img.users:
            bpy.data.images.remove(img)
        _plate = None
    if not card or bpy.app.background:
        return
    with TemporaryDirectory(prefix="old-sea-plate-") as d:
        p = Path(d) / Path(card["image"]).name
        p.write_bytes(b64decode(sc["os_plate"]))
        image = bpy.data.images.load(str(p), check_existing=False)
        image.pack()
        _plate = (image.name, card["source_sha256"])


def summary(rig, ui):
    """Use driver values, never labels or the screen bounds of the head."""
    global _cache
    sc = rig.scene
    key = (
        id(rig),
        tuple(rig.values().items()),
        rig.last_signature,
        sc.get("os_marks"),
        ui.section_on,
        ui.cut_axis,
        ui.cut_mm,
        ui.guide_on,
    )
    if _cache and _cache[0] == key:
        return _cache[1]
    xyz = rig.evaluate()
    ids = measure.index(rig)
    p = {k: xyz[i] for k, i in ids.items()}
    result = {"points": p, "values": measure.values(p), "ids": ids}
    if ui.guide_on:
        result["tree"] = BVHTree.FromPolygons((xyz / MM).tolist(), rig.model.surface.faces.tolist())
    if ui.section_on:
        q = rig.model.surface.faces
        tris = np.concatenate([q[:, [0, 1, 2]], q[:, [0, 2, 3]]])
        result["lines"] = measure.section(xyz, tris, "XYZ".index(ui.cut_axis), ui.cut_mm) / MM
    _cache = key, result
    return result


def label(x, y, text, size=13, tint=(0.96, 0.89, 0.71, 1)):
    blf.size(_font, size)
    blf.color(_font, *tint)
    blf.position(_font, x, y, 0)
    blf.enable(_font, blf.SHADOW)
    blf.shadow(_font, 3, 0.03, 0.05, 0.06, 0.97)
    blf.shadow_offset(_font, 1, -1)
    blf.draw(_font, text)
    blf.disable(_font, blf.SHADOW)


def primitive(positions, tint, kind="LINES"):
    if not positions:
        return
    shader = gpu.shader.from_builtin("UNIFORM_COLOR")
    batch = batch_for_shader(shader, kind, {"pos": positions})
    shader.bind()
    shader.uniform_float("color", tint)
    batch.draw(shader)


def draw():
    from . import panel

    ctx = bpy.context
    rig = panel._cache
    if (
        not rig
        or ctx.scene != rig.scene
        or not ctx.region_data
        or not hasattr(ctx.scene, "os_edit")
    ):
        return
    sc = ctx.scene
    ui = sc.os_edit
    rv, reg = ctx.region_data, ctx.region
    main = ctx.space_data.show_region_ui
    ratio = ctx.preferences.system.ui_scale
    fs = max(11, round(13 * ratio))
    width = reg.width - (
        next((r.width for r in ctx.area.regions if r.type == "UI"), 0) if main else 0
    )
    gpu.state.blend_set("ALPHA")
    try:
        y = reg.height - int(89 * ratio)
        if main:
            base = bases.CATALOG.get(sc.get("os_base", "c1"), "外部")
            if "os_form" in sc:
                base = sc["os_form"]
            info = json.loads(sc["os_review"])
            status = info.get("state", "")
            project = Path(sc["os_project"]).name
            revision = sc.get("os_revision") or "未登记"
            label(
                18,
                y,
                f"{base}    /    {project[:26]}    /    {revision}    {panel.h.STATUS.get(status, '工作副本')}",
                fs,
            )
            if ui.next_aim.strip():
                y -= 1.8 * fs
                label(
                    18,
                    y,
                    "下版 · " + ui.next_aim[: max(8, int(width * 0.65 / fs) - 5)],
                    fs,
                    (0.55, 0.9, 0.86, 1),
                )
            if _plate and ui.show_image:
                img = bpy.data.images.get(_plate[0])
                if img and img.size[0]:
                    size = min(0.28 * width / img.size[0], 0.46 * reg.height / img.size[1])
                    a, b = [round(n * size) for n in img.size]
                    draw_texture_2d(gpu.texture.from_image(img), (18, y - b - 20), a, b)
                    label(18, y - b - 40, "原图 · " + measure.reference(sc)["label"][:22], fs)
        else:
            label(10, reg.height - 27, "旁视口   /   " + ("独立" if ui.pin_aux else "跟随"), fs)
        if getattr(rig, "is_form", False):
            from .form_panel import overlay

            return overlay(ctx, rig, main, fs, width, y)
        if getattr(rig, "is_body", False):
            from .body_panel import overlay

            return overlay(ctx, rig, main, fs, width, y)
        if not (ui.guide_on or ui.section_on) or ctx.mode != "OBJECT":
            return
        d = summary(rig, ui)

        def screen(p):
            return view3d_utils.location_3d_to_region_2d(reg, rv, rig.face.matrix_world @ Vector(p))

        if ui.section_on:
            lines = []
            for a, b in d["lines"]:
                x, y = screen(a), screen(b)
                if x is not None and y is not None:
                    lines.extend((x, y))
            primitive(lines, (0.30, 0.95, 0.91, 0.95))
        if ui.guide_on:
            dots, lines = [], []
            last = [reg.height - 100 * ratio] * 2
            offset = max(10, round(0.09 * width))
            axis = rig.face.matrix_world.inverted()
            for k, p in sorted(d["points"].items(), key=lambda kv: -kv[1][2]):
                v = Vector(p / MM)
                xy = screen(v)
                if xy is None or not 0 < xy.x < width or not 0 < xy.y < reg.height:
                    continue
                direction = axis.to_3x3() @ view3d_utils.region_2d_to_vector_3d(reg, rv, xy)
                origin = v - direction * 0.75
                hit = d["tree"].ray_cast(origin, direction)[3]
                if hit is not None and hit < 0.747:
                    continue
                dots.append(xy)
                if main:
                    right = k.endswith("_l") or k in ("tip", "lower", "crown")
                    end = width - offset if right else offset
                    ty = min(xy.y, last[int(right)] - 1.5 * fs)
                    last[int(right)] = ty
                    if ty < 10:
                        continue
                    mid = (xy.x * 0.55 + end * 0.45, ty)
                    lines.extend((xy, mid, mid, (end, ty)))
                    label(
                        end + 5 if right else end - 4 - 3 * fs,
                        ty - fs * 0.37,
                        measure.POINTS[k],
                        fs,
                    )
            primitive(lines, (0.96, 0.79, 0.47, 0.58))
            gpu.state.point_size_set(6 * ratio)
            primitive(dots, (1, 0.72, 0.32, 1), "POINTS")
            gpu.state.point_size_set(1)
    finally:
        gpu.state.blend_set("NONE")


def install(rig):
    global _font
    for path in ("/System/Library/Fonts/STHeiti Light.ttc", "/System/Library/Fonts/PingFang.ttc"):
        if Path(path).is_file():
            _font = max(blf.load(path), 0)
            break
    prepare_plate(rig)
    bpy.types.SpaceView3D.draw_handler_add(draw, (), "WINDOW", "POST_PIXEL")
