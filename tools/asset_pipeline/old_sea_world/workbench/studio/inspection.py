"""Author a portable desk and optional Cycles light/contact plates for the current project."""

from base64 import b64encode
from pathlib import Path

from . import history, measure, revisions, views
from .files import load_recipe, unique
from .rig import dump
from .surface import bounded


def alternate(source, rig):
    path = Path(source).expanduser().resolve()
    if getattr(rig, "is_form", False):
        return history.locate(path)
    if path.is_dir() or path.name == history.RECORD:
        folder, record = history.checked(path)
        if record["source"]["identity"] != rig.model.stamp:
            raise ValueError("对照 A 需要相同的底网与规则")
        path = folder / "study.json"
    return rig.model.recipe(load_recipe(path))


def previous(folder, rig):
    if not folder:
        return None
    record = history.read(folder)
    parent = record["source"]["parent"]
    if parent:
        return alternate(folder.parent / parent["id"], rig)
    return None


def destination(rig, version, fallback, out=None):
    """Only exact B matches can be linked from history. Unstored edits still get a desk."""
    if version:
        folder, record = history.checked(version)
        try:
            revisions.compare(rig, folder, record, camera=False)
        except ValueError:
            pass
        else:
            root = folder.parent.parent / "inspections" / folder.name
            dest = out or unique(root)
            if dest.parent == root and not root.is_symlink() and not root.parent.is_symlink():
                return dest, record["key"]
    return out or unique(fallback), None


def write(
    rig,
    dest,
    comparison=None,
    views_to_render=(),
    lights=(),
    angles=(),
    sections=(),
    size=768,
    samples=16,
    source_key=None,
):
    """Non-destructive print set. Model, pose and light state always return to the editor."""
    revisions.guard(rig)
    if getattr(rig, "is_form", False):
        from . import form_inspect

        with form_inspect.alternate(rig, comparison) as other:
            return _write(
                rig,
                dest,
                other,
                views_to_render,
                lights,
                angles,
                sections,
                size,
                samples,
                source_key,
            )
    return _write(
        rig, dest, comparison, views_to_render, lights, angles, sections, size, samples, source_key
    )


def _write(
    rig, dest, comparison, views_to_render, lights, angles, sections, size, samples, source_key
):
    from . import form_inspect
    from .review import publish

    layered = getattr(rig, "is_form", False)
    views.check_render(size, samples)
    sc = rig.scene
    body = getattr(rig, "is_body", False)
    if body:
        from . import pattern
        from .review import body_samples, publish_body

        if layered:
            report, meta, binary = form_inspect.pack(rig, comparison)
            if rig.state()["pattern"]:
                from . import tailoring

                tailoring.write(rig, dest)
                meta["hasPaper"] = True
        else:
            report, meta, binary = body_samples(rig, comparison)
            pattern.write(rig, dest)
    else:
        report = measure.report(rig, size)
    report["sections"] = []
    for spec in sections:
        axis, value = spec.split("=", 1)
        if axis not in ("X", "Y", "Z"):
            raise ValueError("剖切位置使用 X=0、Y=75 或 Z=-5 等毫米坐标")
        offset = bounded(value, -2200, 2700, "mm") if body else bounded(value, -500, 500, "mm")
        lines = measure.surface_slice(rig, "XYZ".index(axis), offset)
        report["sections"].append({"axis": axis, "mm": offset, "segments": lines.round(5).tolist()})
    # The same registered landmarks and original plate are available offline.
    measure.write_card(sc, dest)
    plates = []
    state = rig.state()
    jobs = [("B", None)]
    if comparison is not None:
        jobs.insert(0, ("A", comparison))
    steps = list(dict.fromkeys(bounded(a, -360, 360, "angle") for a in angles)) or [0.0]
    setups = {}
    if views_to_render:
        with revisions.temporary_views(sc):
            for v in dict.fromkeys(views_to_render):
                for mode in dict.fromkeys(lights or ["reference"]):
                    views.view(sc, v)
                    views.illumination(sc, mode)
                    # The perspective, active crop, and all area lamps are identical within a pair.
                    key = v + "-" + mode
                    setups[key] = revisions.setup(sc)
                    try:
                        # Recompile the editable stack once per side, independent of frame count.
                        for slot, study in jobs:
                            if layered and study is not None:
                                form_inspect.light_pair(rig, study)
                            if comparison is not None and not layered:
                                rig.update(study or state)
                            target = study.scene if layered and study is not None else sc
                            for degree in steps:
                                name = f"{key}-{len(plates):03d}-{slot}.png"
                                out = dest / name
                                with form_inspect.use_scene(target), views.turn(target, degree):
                                    views.render(target, out, size, samples)
                                plates.append(
                                    {
                                        **({"frame": target.frame_current} if layered else {}),
                                        "slot": slot,
                                        "file": name,
                                        "view": v,
                                        "light": mode,
                                        "angle": degree,
                                        "sha256": history.checksum(out),
                                        "image": b64encode(out.read_bytes()).decode(),
                                    }
                                )
                    finally:
                        if comparison is not None and not layered:
                            rig.update(state)
    report.update(
        plates=[{k: v for k, v in p.items() if k != "image"} for p in plates],
        setups=setups,
        identity=rig.model.stamp,
        study=state,
        **({"comparison_saved_frame": comparison.saved_frame} if layered and comparison else {}),
        comparison=comparison.state() if layered and comparison else comparison,
        samples=samples if plates else None,
    )
    if body:
        publish_body(dest / "desk.html", meta, binary, report, plates)
    else:
        publish(rig, dest / "desk.html", comparison, plates)
    report.update(source_key=source_key, desk_sha256=history.checksum(dest / "desk.html"))
    dump(dest / "measure.json", report)
    if source_key:
        from .review import publish_history

        publish_history(dest.parents[2], dest.parent.name)
