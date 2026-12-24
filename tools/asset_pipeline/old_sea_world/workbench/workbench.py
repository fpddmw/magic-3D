"""Open an editable head or full figure or produce variants. Run with studio.command or Blender 4.5 --python."""

import argparse
import json
import sys
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))


from studio import bases, body_cli, form_cli, history, revisions, views
from studio.files import (
    export_mesh,
    external_layer,
    fresh,
    import_layer,
    load_recipe,
    surface_info,
    unique,
    write_study,
)
from studio.rig import TEMP, WORK, Rig, open_source
from studio.transfer import Library


def arguments(argv):
    ap = argparse.ArgumentParser(prog="studio.command", description=__doc__)
    sub = ap.add_subparsers(dest="command", required=True)
    p = sub.add_parser("drape", help="cut and fit independent cloth on workshop supports")
    p.add_argument("recipe",type=Path)
    p.add_argument("--out",type=Path,required=True)
    p.add_argument("--fit",type=Path,help="reopen an unchanged solve to rework the surface")
    p.add_argument("--cloth",help="named fabric preset")
    p.add_argument("--edit",type=Path,help="republish from the edited Multires garment")
    p = sub.add_parser("finish-open", help="reopen an editable finish or add a mesh to the bench")
    p.add_argument("folder", type=Path)
    p = sub.add_parser("finish-forge", help="evaluate the finishing sources in a fresh Blender")
    p.add_argument("folder", type=Path)
    p.add_argument("--source", type=Path)
    p = sub.add_parser("dynamics-open", help="edit material and attachments on a compiled F4 surface")
    p.add_argument("folder", type=Path)
    p = sub.add_parser("drape-open", help="open a copy of the fitted garment for sculpting")
    p.add_argument("folder", type=Path)
    sub.add_parser("home", help="open the independent Blender start screen")
    p = sub.add_parser("history", help="rebuild the offline comparison page from recorded versions")
    p.add_argument("project", type=Path)
    p.add_argument("--focus", help="initial version in the offline page")
    p.add_argument("--view", choices=list(views.VIEWS | views.BODY), help="initial comparison view")
    p.add_argument("--out", type=Path, help="new portable HTML instead of refreshing history.html")
    p = sub.add_parser("render", help="fill missing views of a saved version")
    p.add_argument("version", type=Path)
    p.add_argument("--profile", type=Path)
    p.add_argument("--views", nargs="+", choices=list(views.VIEWS | views.BODY))
    p = sub.add_parser(
        "review", help="record observations and request review, never approve a design"
    )
    p.add_argument("version", type=Path)
    p.add_argument("--seen", action="append", default=[], metavar="VIEW=OBSERVATION")
    p.add_argument("--weak", choices=list(views.VIEWS | views.BODY))
    p.add_argument("--manual", type=Path, help="add a pending manual reference PNG")
    p.add_argument("--decision", choices=["draft", "keep", "rework", "submit"], default="draft")
    for field, title in history.NOTES.items():
        p.add_argument("--" + field, help=title)
    for cmd, summary in [
        ("list", "browse the offline reference library"),
        ("open", "edit in Blender"),
        ("make", "produce one or several editable studies"),
        (
            "inspect",
            "measure a study, compare a parent, optionally export light plates and sections",
        ),
        ("points", "locate nearby control points in millimetres"),
    ]:
        p = sub.add_parser(cmd, help=summary)
        p.add_argument("--profile", type=Path, help="external profile with matching source")
        p.add_argument(
            "--base", choices=list(bases.CATALOG), help="native template or explicit legacy sample"
        )
        if cmd == "list":
            p.add_argument("filter", nargs="?", default="")
            continue
        p.add_argument(
            "--source",
            type=Path,
            help="source or saved work .blend (appended into a new file)",
        )
        p.add_argument(
            "recipe",
            type=Path,
            nargs="*" if cmd == "make" else "?",
            help="saved or minimal recipe JSON",
        )
        body_cli.arguments(p)
        form_cli.arguments(p)
        p.add_argument("--set", action="append", default=[], metavar="CONTROL=WEIGHT")
        p.add_argument(
            "--layer",
            type=Path,
            action="append",
            default=[],
            help="append a single editing operation from JSON, repeatable",
        )
        p.add_argument(
            "--lock",
            action="append",
            default=[],
            help="protect a named area, repeatable",
        )
        p.add_argument("--name", help="study title")
        p.add_argument("--target", type=Path, help="extra MakeHuman .target or .target.gz")
        p.add_argument(
            "--peak",
            type=float,
            default=2.0,
            help="maximum offset for the extra target, mm",
        )
        p.add_argument("--mask", default="all", help="region for the extra target")
        p.add_argument(
            "--card", type=Path, help="external reference card JSON, image remains unmodified"
        )
        p.add_argument("--mark", action="append", default=[], metavar="POINT=INDEX")
        p.add_argument("--projection", choices=["ortho", "persp"])
        p.add_argument("--light", choices=list(views.LIGHTS))
        if cmd == "points":
            p.set_defaults(style=None, soft=None)
            p.add_argument("--at", type=float, nargs=3, required=True, metavar=("X", "Y", "Z"))
            p.add_argument("--count", type=int, default=3, choices=range(1, 65), metavar="N")
            continue
        p.add_argument("--out", type=Path, help="new directory only")
        p.add_argument("--style", choices=["full", "eyes", "clay"])
        p.add_argument(
            "--soft",
            action=argparse.BooleanOptionalAction,
            default=None,
            help="soften reference light",
        )
        if cmd == "inspect":
            p.add_argument("--view", choices=list(views.VIEWS | views.BODY))
            p.add_argument(
                "--against",
                type=Path,
                help="version or study.json for A, defaults to recorded parent",
            )
            p.add_argument("--views", nargs="+", choices=list(views.VIEWS | views.BODY), default=[])
            p.add_argument("--lights", nargs="+", choices=list(views.LIGHTS), default=[])
            sequence = p.add_mutually_exclusive_group()
            sequence.add_argument("--angles", nargs="+", type=float, default=[])
            sequence.add_argument(
                "--turntable",
                type=int,
                metavar="N",
                help="N equal rotations under fixed lamps",
            )
            p.add_argument("--section", action="append", default=[], metavar="X=0")
            p.add_argument("--size", type=int, default=768)
            p.add_argument("--samples", type=int, default=16)
        elif cmd == "make":
            group = p.add_mutually_exclusive_group()
            p.add_argument("--wardrobe", type=Path, help="finish fitted garments on an independent motion export")
            group.add_argument("--motion-package", type=Path, help="publish visible skin, GLB, events and editable motion layers into a new folder")
            p.add_argument("--motion-volume", type=int, default=0, help="fit up to N volume-preserving morphs for the selected motions (0 = linear)")
            group.add_argument("--motion-fit", type=Path, help="write the active clip's frame-by-frame surface report to a new JSON file")
            p.add_argument("--motion-self", action="append", default=[], metavar="PART", help="also test self-intersections for this part, e.g. skin, repeatable")
            group.add_argument("--project", type=Path, help="start a version history at this path")
            group.add_argument("--parent", type=Path, help="save a child of this version")
            p.add_argument("--id", help="unique version label, default timestamp")
            p.add_argument(
                "--require",
                nargs="+",
                choices=list(views.VIEWS | views.BODY),
                default=[],
                help="extra required views in addition to front and side",
            )
            for field in ("aim", "reference", "protect"):
                p.add_argument("--" + field, help=history.NOTES[field])
            p.add_argument("--views", nargs="+", choices=list(views.VIEWS | views.BODY), default=[])
            p.add_argument("--size", type=int)
            p.add_argument("--samples", type=int)
            p.add_argument(
                "--glb",
                action="store_true",
                help="export GLB (head static, body skinned + detached rod)",
            )
            p.add_argument(
                "--desk",
                action="store_true",
                help="write a portable interactive review HTML",
            )
        else:
            p.add_argument("--view", choices=list(views.VIEWS | views.BODY))
            p.add_argument(
                "--project", type=Path, help="new external project, separate from tool studies"
            )
    return ap.parse_args(argv)


def catalog(opt):
    if opt.base == "studio" and (opt.filter == "motion" or opt.filter.startswith("motion ")):
        from studio import motion_sources

        for kind in ("accad", "ual"):
            for name in motion_sources.clips(kind):
                if opt.filter[6:].strip().lower() in name.lower():
                    print("MOTION", kind, name)
        return
    if opt.base == "studio":
        return form_cli.catalog(opt.filter)
    if opt.base == "body":
        return body_cli.catalog(opt.filter)
    cfg = bases.profile(opt.profile or bases.path_for(opt.base or "mpfb"))
    library = Library()

    def show(*things):
        line = "  ".join(str(s) for s in things)
        if opt.filter.lower() in line.lower():
            print(line)

    for c in cfg["channels"]:
        show("CONTROL", c["id"], c["label"], " ↔ ".join(c["ends"]), c.get("source", ""))
    for k in cfg["regions"]:
        show("MASK", k)
    for name, (a, b) in library.channels.items():
        if cfg.get("native") == "gnm":
            from studio.transfer import Rails

            if name not in Rails.available:
                continue
        show("TARGET", name, "+", *a, *(["-", *b] if b else []))
    if cfg.get("native") == "gnm":
        return
    for family, name in zip(library.meta["families"], library.meta["names"]):
        show("RAW", family, "raw:" + name)


def archived_input(opt):
    """Drag a recorded file to resume it, or provide an explicit parent for batch editing."""
    paths = opt.recipe if isinstance(opt.recipe, list) else [opt.recipe]
    parent = getattr(opt, "parent", None)
    if parent and opt.source:
        raise ValueError("指定父版后不再另选 --source")
    if not parent:
        for path in [opt.source, *paths]:
            if not path:
                continue
            if (
                path.name == history.RECORD
                or path.is_dir()
                or (
                    path.name in ("edit.blend", "study.json")
                    and (path.parent / history.RECORD).exists()
                )
            ):
                if parent or len(paths) > 1:
                    raise ValueError("一次仅可恢复一个版本")
                parent = path
                if path in paths:
                    paths = [None]
    if not parent:
        return None, None, paths
    folder, rec = history.checked(parent)
    replay = (
        parent.name == "study.json" and rec["source"]["identity"]["profile"] != "old_sea_studio"
    )
    if opt.source and parent != opt.source and not replay:
        raise ValueError("恢复存档时不能另选工程")
    opt.source = opt.source if replay else folder / "edit.blend"
    return folder, rec, paths


def resolve_profile(opt, paths, rec, scene):
    if opt.profile and opt.base:
        raise ValueError("请选择内置底网或外部配置之一")
    if opt.profile:
        return opt.profile.resolve()
    key = opt.base
    saved = rec["source"]["identity"]["profile"] if rec else None
    if not saved and paths and paths[0]:
        path = paths[0].resolve()
        saved = load_recipe(path).get("profile")
        if not saved and not key and path.is_relative_to(bases.ROOT / "recipes"):
            key = "c1"
    if saved:
        recorded = bases.identify(saved)
        if key and key != recorded:
            raise ValueError("方案与所选底网不符")
        key = recorded
    if scene:
        detected = scene.get("os_base", "c1")
        if key and key != detected:
            raise ValueError("工程与所选底网不符")
        key = detected
    return bases.path_for(key or "mpfb")


def provenance(opt):
    if opt.source:
        return revisions.origin(opt.source)
    if opt.profile == bases.path_for("studio"):
        if opt.base == "body":
            return revisions.origin(bases.path_for("body"))
        return {
            "file": "Blender Studio · Human Base Meshes 1.4.1",
            "variant": opt.variant or "female",
            "sha256": load_recipe(opt.profile)["bundle"],
        }
    if opt.profile == bases.path_for("body"):
        return {
            "file": "MPFB hm08 · 整身 / Blender Studio / UAL1",
            "sha256": history.checksum(opt.profile),
        }
    data = bases.profile(opt.profile)
    if not data.get("native"):
        from studio.legacy import SAMPLE

        return revisions.origin(SAMPLE)
    return {
        "file": bases.NATIVE[data["native"]],
        "revision": data["source_info"]["revision"],
        "sha256": history.checksum(opt.profile),
    }


def prepare(opt):
    folder, rec, paths = archived_input(opt)
    opt.resumed = folder
    scene = (
        open_source(
            opt.source,
            preserve=bool(
                opt.editable
                or opt.skin
                or (rec and rec["source"]["identity"]["profile"] == "old_sea_studio")
            ),
        )
        if opt.source
        else None
    )
    if (
        form_cli.requested(opt)
        or (scene and "os_form" in scene)
        or (rec and rec["source"]["identity"]["profile"] == "old_sea_studio")
    ):
        yield form_cli.prepare(opt, scene, paths, folder, rec)
        return
    opt.profile = resolve_profile(opt, paths, rec, scene)
    if opt.profile == bases.path_for("body"):
        yield from body_cli.prepare(opt, scene, paths, folder, rec)
        return
    if (
        body_cli.explicit(opt)
        or set(getattr(opt, "views", []) + getattr(opt, "require", [])) - views.VIEWS.keys()
        or getattr(opt, "view", None) not in [None, *views.VIEWS]
    ):
        raise ValueError("当前工程为头部，无法使用全身选项")
    if not scene:
        if bases.profile(opt.profile).get("native"):
            from studio.native import new

            scene = new(opt.profile)
        else:
            from studio.legacy import open_sample

            scene = open_sample()
    if scene.objects.get(TEMP) and (
        opt.command != "open"
        or opt.recipe
        or opt.set
        or opt.target
        or opt.layer
        or opt.lock
        or opt.name
    ):
        raise ValueError(
            "Unfinished sculpt. Reopen with studio.command open --source edit.blend first."
        )
    rig = Rig(scene, opt.profile.resolve())
    if rec:
        revisions.restore(rig, folder, rec)
    saved = "recipe" in rig.controller
    base = rig.state() if saved else {"name": "原始基准"}
    if not saved:
        views.initialize(scene)
    if not rec or opt.style:
        views.set_layers(scene, opt.style or scene.get("os_style", "full"))
    if opt.soft is not None or (not rec and not saved):
        views.light(scene, opt.soft if opt.soft is not None else scene.get("os_soft", False))
    if not rec or getattr(opt, "view", None):
        views.view(scene, getattr(opt, "view", None) or scene.get("os_view", "portrait"))
    scene["os_profile"] = str(opt.profile.resolve())
    if opt.light:
        if opt.soft:
            raise ValueError("请单选固定光或柔光")
        views.illumination(scene, opt.light)
    if opt.projection:
        views.projection(scene, opt.projection.upper())
    from studio import measure

    if opt.card:
        measure.install_card(scene, opt.card)
    for item in opt.mark:
        k, i = item.split("=", 1)
        measure.remark(rig, k, int(i))
    for path in paths or [None]:
        study = load_recipe(path) if path else base
        if "tool" in study or "layer" in study:
            study = {"name": path.stem, "layers": [import_layer(rig.model, study)]}
        for layer in opt.layer:
            study.setdefault("layers", []).append(import_layer(rig.model, load_recipe(layer)))
        for mask in opt.lock:
            if mask not in study.setdefault("locks", []):
                study["locks"].append(mask)
        if opt.name:
            study["name"] = opt.name
        elif not path and not saved and (opt.set or opt.target or opt.layer):
            study["name"] = "造型试验"
        if opt.target:
            op = external_layer(rig.model, opt.target, opt.peak, opt.mask)
            study.setdefault("layers", []).append(op)
        for item in opt.set:
            key, value = item.split("=", 1)
            if key.startswith("edit_") and key[5:].isdigit():
                study["layers"][int(key[5:])]["weight"] = float(value)
            else:
                study.setdefault("controls", {})[key] = float(value)
        rig.update(study)
        yield rig


def refresh(project, focus=None, out=None, view=None):
    from studio.review import publish_history

    path = publish_history(project, focus, out, view)
    print("HISTORY", path, flush=True)


def managed(opt):
    if opt.command == "history":
        return refresh(opt.project, opt.focus, opt.out, opt.view)
    folder = history.locate(opt.version)
    try:
        if opt.command == "render":
            folder, rec = history.checked(folder)
            profile = opt.profile or bases.path_for(
                bases.identify(rec["source"]["identity"]["profile"])
            )
            scene = open_source(folder / "edit.blend")
            if "os_form" in scene:
                from studio.form import FormRig

                rig = FormRig(scene)
            elif profile == bases.path_for("body"):
                from studio.body import BodyRig

                rig = BodyRig(scene)
            else:
                rig = Rig(scene, profile.resolve())
            revisions.restore(rig, folder, rec)
            revisions.illustrate(rig, folder, opt.views)
        else:
            fields = {
                k: getattr(opt, k) for k in (*history.NOTES, "weak") if getattr(opt, k) is not None
            }
            if opt.seen:
                fields["seen"] = dict(s.split("=", 1) for s in opt.seen)
            errors = history.note(folder, fields, opt.decision, opt.manual)
            if errors:
                raise ValueError("未送出，记录已保留 · " + " / ".join(errors))
        print("VERSION", folder, history.STATUS[history.read(folder)["state"]], flush=True)
    finally:
        refresh(folder.parent.parent, folder.name)


def main(argv):
    opt = arguments(argv)
    if opt.command == "finish-open":
        from studio import finish_panel
        return finish_panel.install(opt.folder.resolve())
    if opt.command == "finish-forge":
        from finishing import forge
        return forge.build(opt.folder.resolve(), opt.source.resolve() if opt.source else None)
    if opt.command == "dynamics-open":
        from studio import cloth_dynamics
        return cloth_dynamics.install(opt.folder.resolve())
    if opt.command == "drape-open":
        from studio import drape_panel
        return drape_panel.install(opt.folder.resolve())
    if opt.command == "drape":
        from studio import drape
        return drape.build(opt)
    if opt.command == "home" or argv == ["open"]:
        from studio import home

        return home.install(main)
    if opt.command == "list":
        return catalog(opt)
    if opt.command in ("history", "render", "review"):
        return managed(opt)
    jobs = prepare(opt)
    rig = next(jobs)
    if opt.command == "points":
        query = form_cli.points if getattr(rig, "is_form", False) else surface_info
        print(json.dumps(query(rig, opt.at, opt.count), ensure_ascii=False, indent=2))
        return
    from studio import home

    recipe = next(iter(opt.recipe), None) if isinstance(opt.recipe, list) else opt.recipe
    owned = home.character_project(opt.resumed or opt.source or recipe)
    if opt.command == "inspect":
        from studio import inspection

        if opt.turntable is not None:
            if opt.turntable < 2:
                raise ValueError("转台至少需要两个角度")
            opt.angles = [i * 360.0 / opt.turntable for i in range(opt.turntable)]
        if not opt.views and (opt.lights or opt.angles):
            opt.views = [rig.scene["os_view"]]
        comparison = (
            inspection.alternate(opt.against, rig)
            if opt.against
            else inspection.previous(opt.resumed, rig)
        )
        dest, source_key = inspection.destination(
            rig,
            opt.resumed,
            (owned or WORK) / "inspections",
            opt.out.expanduser().resolve() if opt.out else None,
        )
        folder = fresh(dest)
        inspection.write(
            rig,
            folder,
            comparison,
            opt.views,
            opt.lights,
            opt.angles,
            opt.section,
            opt.size,
            opt.samples,
            source_key,
        )
        print("DESK", folder / "desk.html", flush=True)
        return
    if opt.command == "make":
        if opt.motion_self and not opt.motion_fit:
            raise ValueError("--motion-self 仅用于 --motion-fit")
        if opt.wardrobe and not opt.motion_package:
            raise ValueError("--wardrobe 仅用于 --motion-package")
        if opt.motion_volume and not opt.motion_package:
            raise ValueError("--motion-volume 仅用于 --motion-package")
        if opt.motion_package or opt.motion_fit:
            from studio import motion_fit, motion_panel

            if not getattr(rig, "is_form", False) or not rig.state().get("motion"):
                raise ValueError("请选择有动作库的分层工程")
            if opt.out or opt.views or opt.id or opt.glb or opt.desk or len(opt.recipe)>1:
                raise ValueError("动作交接使用单一输入、独立目录")
            if opt.motion_package:
                motion_panel.export(rig, opt.motion_package.expanduser().resolve(), volume=opt.motion_volume, outfit=opt.wardrobe)
                print("MOTION", opt.motion_package)
            else:
                dest = opt.motion_fit.expanduser().resolve()
                if dest.exists():
                    raise FileExistsError("请用新的检查文件 · " + str(dest))
                frames = rig.samples if opt.sample_frames else range(
                    rig.scene.frame_start, rig.scene.frame_end + 1
                )
                report = motion_fit.inspect(
                    rig, frames, allow_self=tuple(dict.fromkeys(opt.motion_self))
                )
                with dest.open("x",encoding="utf8") as fp:
                    json.dump(report,fp,ensure_ascii=False,indent=1)
                print("CONTACT",dest)
            return
        if opt.resumed or opt.project:
            if (
                len(opt.recipe) > 1
                or opt.out
                or opt.glb
                or opt.desk
                or (opt.resumed and opt.project)
            ):
                raise ValueError("一次仅存一个版本。独立导出请用 open 或未登记的 make")
            project = (
                opt.resumed.parent.parent if opt.resumed else opt.project.expanduser().resolve()
            )
            fields = {
                k: getattr(opt, k) for k in ("aim", "reference", "protect") if getattr(opt, k)
            }
            folder = revisions.save(
                rig,
                project,
                opt.resumed,
                ref=opt.id,
                required=opt.require,
                size=opt.size,
                samples=opt.samples,
                notes=fields,
                origin=None if opt.resumed else provenance(opt),
            )
            print("VERSION", folder, flush=True)
            try:
                if opt.views:
                    revisions.illustrate(rig, folder, opt.views)
            finally:
                refresh(project, folder.name)
            return
        if any((opt.require, opt.id, opt.aim, opt.reference, opt.protect)):
            raise ValueError("版本信息需要 --project 或 --parent")
        if opt.size is None:
            opt.size = 768
        if opt.samples is None:
            opt.samples = 16
    dest = (
        opt.out.expanduser().resolve()
        if opt.out
        else unique(owned / "exports" if owned else WORK / "studies")
    )
    project = None
    if opt.command == "open":
        if opt.project:
            if opt.out or opt.resumed:
                raise ValueError("新工程不可同时指定父版或另存位置")
            dest = opt.project.expanduser().resolve()
        elif opt.resumed and not opt.out:
            dest = unique(opt.resumed.parent.parent / "working")
        elif opt.source and not opt.out:
            project, opt.resumed = home.continuation(opt.source, rig.scene)
            if project:
                dest = unique(project / "working")
            elif owned:
                dest = unique(owned / "branches")
        elif owned and not opt.out:
            dest = unique(owned / "branches")
    folder = fresh(dest)
    if opt.command == "open":
        from studio import panel

        panel.install(rig, folder, opt.resumed, provenance(opt), project)
        write_study(rig, folder, current=True)
        panel.start_undo_history()
        home.remember(rig.scene, folder)
        print("Editing", folder / "edit.blend", flush=True)
        return

    initial_view = rig.scene.get("os_view", "portrait")

    def produce(rig, index):
        views.view(rig.scene, initial_view)
        rig.scene.render.filepath = "//"
        dest = fresh(folder / f"{index:02d}") if len(opt.recipe) > 1 else folder
        write_study(rig, dest)
        if opt.glb:
            if getattr(rig, "is_body", False):
                from studio.body_export import package

                package(rig, dest)
            else:
                export_mesh(rig, dest / "clay.glb")
        if opt.desk:
            from studio.review import publish

            if getattr(rig, "is_body", False):
                from studio import inspection

                inspection.write(
                    rig,
                    dest,
                    views_to_render=opt.views,
                    lights=[rig.scene["os_light"]],
                    size=opt.size,
                    samples=opt.samples,
                )
                print("STUDY", rig.state()["name"], dest, flush=True)
                return
            else:
                publish(rig, dest / "desk.html")
        for v in dict.fromkeys(opt.views):
            views.view(rig.scene, v)
            views.render(rig.scene, dest / (v + ".png"), opt.size, opt.samples)
        print("STUDY", rig.state()["name"], dest, flush=True)

    produce(rig, 1)
    for i, job in enumerate(jobs, 2):
        produce(job, i)


if __name__ == "__main__":
    main(sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else ["home"])
