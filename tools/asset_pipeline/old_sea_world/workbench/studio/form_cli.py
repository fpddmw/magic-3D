"""Command-line input to the same operations exposed by the full-body sidebar."""

from copy import copy
from pathlib import Path

import numpy as np

from . import body_cli, files, form, revisions, views
from . import multires as mr
from .rig import TARGET, TEMP
from .surface import MM


def arguments(p):
    p.add_argument(
        "--editable",
        action="store_true",
        help="continue from the actual body, preserving its rig and native layers",
    )
    p.add_argument("--skin", help="body mesh object, when adopting an external single-scene .blend")
    p.add_argument("--variant", choices=["female", "male"], help="Blender Studio Human Base Meshes")
    p.add_argument(
        "--levels", type=int, help="add Multires to a new editable cage without existing grids"
    )
    p.add_argument(
        "--display", help="0, 1, …, top (actual sculpture) or plain (same level, no displacement)"
    )
    p.add_argument(
        "--operations",
        type=Path,
        action="append",
        default=[],
        help="ordered JSON edits, relative inputs beside the file",
    )
    p.add_argument("--sample-frames", help="frames to inspect, e.g. 1,10:30:2,41")


def requested(opt):
    return (
        opt.base == "studio"
        or opt.editable
        or opt.skin
        or opt.variant
        or opt.levels is not None
        or opt.display is not None
        or opt.operations
        or opt.sample_frames
    )


def catalog(keyword):
    for name, src in files.load_recipe(form.LIBRARY)["bodies"].items():
        print("NATIVE", name, src["object"], "CC0", [row["points"] for row in src["levels"]])
    for tool in [
        "mask",
        "lock",
        "unlock",
        "move",
        "inflate",
        "plane",
        "rotate",
        "scale",
        "relax",
        "delta",
        "weight",
        "display",
        "centre",
        "parts",
        "pose",
        "joint",
        "weights",
        "graft",
        "cut",
        "sew",
        "fit",
        "fold",
        "release",
        "recut",
        "refit",
        "pin",
        "unpin",
        "adjust",
        "stitch",
        "unpick",
        "tailor",
        "cloth_weight",
        "mhclo",
        "remove_proxy",
        "allowance",
        "detach",
        "restore_piece",
        "visible",
        "motion_import",
        "motion_library",
        "motion_grip",
        "motion_split",
        "motion_use",
        "motion_copy",
        "motion_edit",
        "motion_events",
        "motion_mix",
        "motion_time",
        "motion_stride",
        "motion_ground",
        "motion_surface",
    ]:
        if keyword in tool:
            print("TOOL", tool)


def load_ops(path):
    path = path.expanduser().resolve()
    recipe = files.load_recipe(path)
    if "format" in recipe:
        from . import motion

        if recipe["format"] == motion.FORMAT:
            yield {"tool": "motion_library", "source": str(path)}
            return
    for entry in recipe.get("operations", [recipe]):
        op = dict(entry)
        for key in ("source", "paper", "attachment"):
            if key in op and isinstance(op[key], str):
                op[key] = str((path.parent / op[key]).resolve())
        yield op


def apply_file(rig, path):
    for i, op in enumerate(load_ops(path), 1):
        try:
            rig.edit(op)
        except (ValueError, KeyError, RuntimeError, OSError, TypeError, IndexError) as err:
            raise ValueError(f"{path.name} · 第 {i} 项 {op.get('tool', '')} · {err}") from err


def prepare(opt, sc, paths, folder, rec):
    if (
        opt.profile
        or opt.target
        or opt.card
        or len(paths) > 1
        or opt.base not in (None, "studio", "body")
    ):
        raise ValueError("分层整身需要一个身体工程")
    if getattr(opt, "glb", False):
        raise ValueError("分层源件不直接作游戏导出。hm08 原试件可用 --glb")
    if opt.sample_frames is not None and (
        not opt.sample_frames.strip()
        or (opt.command != "inspect" and not getattr(opt, "motion_fit", None))
    ):
        raise ValueError("--sample-frames 用于 inspect 或 --motion-fit，请指定帧号或区间")
    if set(getattr(opt, "views", []) + getattr(opt, "require", [])) - views.BODY.keys() or getattr(
        opt, "view", None
    ) not in [None, *views.BODY]:
        raise ValueError("需要整身机位")
    if sc and opt.variant:
        raise ValueError("新建 Studio 底网时才可指定 variant")
    hm = (not sc and opt.base == "body") or (
        sc
        and "os_form" not in sc
        and sc.get("os_profile") == "old_sea_body"
        and TARGET in sc
        and sc.objects.get("OS.Body")
        and not opt.skin
    )
    if any(paths) and not hm:
        raise ValueError("分层工程请读 edit.blend，修改可用 --operations")
    if rec and not sc:
        raise ValueError("此版需要原工程")
    cut = opt.paper and (not hm or "panels" in files.load_recipe(opt.paper).get("pattern", {}))
    if hm:
        if rec:
            raise ValueError("请从 hm08 的独立工作副本另建分层起点，原参数版本树保持不变")
        if opt.variant or opt.skin or opt.base == "studio":
            raise ValueError("hm08 请保留原身体来源")
        initial = copy(opt)
        if cut:
            initial.paper = None
        initial.layer = []
        initial.set = [v for v in opt.set if not v.startswith("edit_")]
        initial.mark = []
        initial.lock = initial.unlock = []
        rig = form.promote(next(body_cli.prepare(initial, sc, paths, None, None)), opt.levels or 0)
    else:
        if any(
            (
                opt.pose,
                opt.show,
                opt.sample,
                opt.ground_grip,
                opt.recut,
                opt.release,
                opt.drape,
                opt.steps != 32,
            )
        ) or any(not v.startswith("edit_") for v in opt.set):
            raise ValueError("原比例滑杆与试姿要在进入分层编辑前应用")
        if opt.base == "body":
            raise ValueError("分层整身不再使用 --base body")
        if opt.skin and (not sc or "os_form" in sc):
            raise ValueError("--skin 只在首次读入外部 .blend 时使用")
        if sc and "os_form" in sc:
            if opt.levels is not None:
                raise ValueError("不能重复创建 Multires")
            rig = form.FormRig(sc)
        elif sc:
            if opt.levels is not None:
                mr.subdivide(form.choose_skin(sc, opt.skin), opt.levels)
            rig = form.external(sc, opt.source, opt.skin)
        else:
            if opt.base != "studio" or opt.levels is not None:
                raise ValueError("新起点请用 --base studio 或 --base body --editable")
            rig = form.studio_body(opt.variant or "female")
    sc = rig.scene
    opt.profile = form.LIBRARY
    if sc.objects.get(TEMP):
        if (
            opt.command != "open"
            or opt.operations
            or opt.layer
            or opt.name
            or opt.set
            or opt.display
            or opt.mark
            or opt.lock
            or body_cli.explicit(opt)
        ):
            raise ValueError("请先在工作副本收回手雕")
        return rig
    if rec:
        revisions.restore(rig, folder, rec)
        rig.saved_frame = sc.frame_current
    else:
        rig.guard()
    if opt.name:
        rig.update({**rig.state(), "name": opt.name})
    if opt.frame is not None:
        if not sc.frame_start <= opt.frame <= sc.frame_end:
            raise ValueError("帧超出原动作范围")
        sc.frame_set(opt.frame)
        rig.chosen_frame = opt.frame
    for name in opt.lock:
        rig.edit({"tool": "lock", "name": name})
    for name in opt.unlock:
        rig.edit({"tool": "unlock", "name": name})
    for item in opt.mark:
        name, i = item.split("=", 1)
        rig.mark(name, int(i))
    for item in opt.set:
        if item.startswith("edit_"):
            index, weight = item[5:].split("=", 1)
            rig.edit({"tool": "weight", "index": int(index), "weight": float(weight)})
    if cut:
        rig.edit({"tool": "cut", "paper": str(opt.paper.resolve())})
    for path in opt.layer + opt.operations:
        apply_file(rig, path)
    if opt.display is not None:
        rig.set_view(int(opt.display) if opt.display.isdigit() else opt.display)
    if opt.style:
        views.set_layers(sc, opt.style)
    if opt.projection:
        views.projection(sc, opt.projection.upper())
    if opt.soft is not None:
        views.light(sc, opt.soft)
    if opt.light:
        if opt.soft:
            raise ValueError("只选固定光或柔光之一")
        views.illumination(sc, opt.light)
    if getattr(opt, "view", None):
        views.view(sc, opt.view)
    if opt.sample_frames:
        rig.samples = parse_frames(opt.sample_frames, sc)
    return rig


def parse_frames(text, sc):
    result = set()
    for part in text.split(","):
        args = [int(v) for v in part.split(":")]
        if len(args) == 1:
            args.append(args[0])
        a, b = args[:2]
        step = args[2] if len(args) == 3 else 1
        if len(args) > 3 or not sc.frame_start <= a <= b <= sc.frame_end or step <= 0:
            raise ValueError("检查范围需要 起:止:正步长，且在原动作内")
        result.update(range(a, b + 1, step))
    return sorted(result)


def points(rig, at, count):
    with mr.rest_copy(rig.face, copy=False) as obj:
        nd = rig.state()["display"]
        with mr.evaluated(obj, None if nd == "plain" else nd, plain=nd == "plain") as mesh:
            co = mr.points(mesh) * MM
            normals = mr.get(mesh.vertices, "normal", "<f4", 3) * np.sign(MM)
            ids = np.argsort(np.linalg.norm(co - np.array(at), axis=1))[:count]
            return {
                "level": nd,
                "topology": mr.topology(mesh),
                "points": [
                    {
                        "id": int(i),
                        "rest": co[i].round(5).tolist(),
                        "normal": normals[i].round(5).tolist(),
                    }
                    for i in ids
                ],
            }
