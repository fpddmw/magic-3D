"""Body-specific switches for the existing studio entry. UI and CLI use the same operations."""

from pathlib import Path

from . import body, body_inspect, body_shape, files, pattern, revisions, views
from .rig import TARGET, TEMP


def arguments(parser):
    parser.add_argument("--pose", help="rest, grasp, probe or an exact UAL clip name")
    parser.add_argument("--frame", type=int)
    parser.add_argument("--show", nargs="+", choices=[*body_shape.PARTS, "none"])
    parser.add_argument(
        "--sample", choices=list(body_shape.REFS), help="read-only Blender Studio geometry"
    )
    parser.add_argument("--unlock", action="append", default=[], choices=list(body_shape.REGIONS))
    parser.add_argument(
        "--ground-grip", action="store_true", help="measure socket once at this frame"
    )
    parser.add_argument("--paper", type=Path, help="load a matching cut sheet")
    parser.add_argument(
        "--recut", action="store_true", help="release fitted copies and custom sheet"
    )
    parser.add_argument("--release", nargs="+", choices=list(pattern.PIECES))
    parser.add_argument("--drape", nargs="+", choices=list(pattern.PIECES))
    parser.add_argument("--steps", type=int, default=32)


def explicit(o):
    return (
        any(
            getattr(o, k, None) is not None
            for k in ("pose", "frame", "show", "sample", "paper", "release", "drape")
        )
        or o.unlock
        or o.ground_grip
        or o.recut
        or o.steps != 32
    )


def catalog(keyword):
    model = body_shape.BodyModel()
    items = [
        ("CONTROL", key, v["label"], v["limits"], v["default"]) for key, v in model.spec.items()
    ]
    items.extend(("MASK", name, value) for name, value in body_shape.REGIONS.items())
    items.extend(("REFERENCE", name, value) for name, value in body_shape.REFS.items())
    items.extend(
        ("ACTION", key, label, body_shape.last_frame(key))
        for key, label in body_shape.describe().items()
    )
    for entry in items:
        if keyword.casefold() in str(entry).casefold():
            print(*entry)


def prepare(opt, scene, paths, folder, rec):
    if opt.target or opt.card:
        raise ValueError("头部外部投影和正脸图版不能用于整身试件。使用原点号图层或 --sample")
    if opt.show and "none" in opt.show and len(opt.show) > 1:
        raise ValueError("none 不能与其他层同时指定")
    if set(getattr(opt, "views", []) + getattr(opt, "require", [])) - views.BODY.keys() or getattr(
        opt, "view", None
    ) not in [None, *views.BODY]:
        raise ValueError("全身机位未登记")
    sc = scene or body.new()
    rig = body.BodyRig(sc)
    if sc.objects.get(TEMP):
        if (
            opt.command != "open"
            or opt.recipe
            or opt.set
            or opt.layer
            or opt.lock
            or opt.name
            or explicit(opt)
        ):
            raise ValueError("请先从工作副本收回手雕")
        yield rig
        return
    if rec:
        if TARGET not in sc:
            rig.update(files.load_recipe(folder / "study.json"))
        revisions.restore(rig, folder, rec)
    if TARGET in sc:
        rig.guard()
    base = rig.state() if TARGET in sc else {}
    for path in paths or [None]:
        study = rig.model.recipe(files.load_recipe(path) if path else base)
        if opt.name:
            study["name"] = opt.name
        study["locks"] = list((set(study["locks"]) | set(opt.lock)) - set(opt.unlock))
        if opt.pose:
            study["pose"], study["frame"] = opt.pose, 1
        if opt.frame is not None:
            study["frame"] = opt.frame
        if opt.show:
            study["show"] = [] if opt.show == ["none"] else opt.show
        if opt.sample:
            study["reference"] = opt.sample
        for item in opt.set:
            key, value = item.split("=", 1)
            if key.startswith("edit_") and key[5:].isdigit():
                study["layers"][int(key[5:])]["weight"] = float(value)
            else:
                study["controls"][key] = float(value)
        if opt.recut:
            study["pattern"] = {}
        for key in opt.release or []:
            study["pattern"].get("drape", {}).pop(key, None)
        if opt.paper:
            if study["pattern"].get("drape"):
                raise ValueError("已有落布，请显式撤层后导入")
            study["pattern"] = {"paper": files.load_recipe(opt.paper)}
        study = rig.model.recipe(study)
        for path2 in opt.layer:
            op = files.import_layer(rig.model, files.load_recipe(path2))
            study = rig.model.brush(study, op)
        for item in opt.mark:
            key, value = item.split("=", 1)
            study["marks"][key] = int(value)
        rig.update(study)
        if opt.ground_grip:
            rig.update(body_inspect.floor_grip(rig))
        # Solve inner panels before draping a cape over their frozen surfaces.
        for piece in sorted(set(opt.drape or []), key=("sleeve", "skirt", "cape").index):
            rig.update(pattern.settle(rig, piece, opt.steps))
        if opt.style:
            views.set_layers(sc, opt.style)
        if opt.projection:
            views.projection(sc, opt.projection.upper())
        if opt.soft is not None:
            views.light(sc, opt.soft)
        if opt.light:
            if opt.soft:
                raise ValueError("请单选固定光或柔光")
            views.illumination(sc, opt.light)
        if getattr(opt, "view", None):
            views.view(sc, opt.view)
        rig.guard()
        yield rig
