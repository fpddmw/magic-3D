"""The Blender side of versioning. UI and CLI share the same snapshot and replay operations."""

import json
from contextlib import contextmanager
from pathlib import Path
from tempfile import TemporaryDirectory
from uuid import uuid4

import bpy
import numpy as np
from mathutils import Matrix

from . import history as h
from . import measure, views
from .files import load_recipe, unique, write_study
from .model import stable
from .rig import TARGET, TEMP, cage, dump

CAMERA = (
    "lens",
    "sensor_fit",
    "sensor_width",
    "sensor_height",
    "shift_x",
    "shift_y",
    "clip_start",
    "clip_end",
    "type",
    "ortho_scale",
)
LIGHT = ("energy", "size", "size_y", "shape", "spread")
DISPLAY = ("view_transform", "look", "exposure", "gamma")
RENDER = (
    "filepath",
    "engine",
    "resolution_x",
    "resolution_y",
    "resolution_percentage",
    "use_persistent_data",
)


def props(obj, fields):
    return {key: getattr(obj, key) for key in fields}


def put(obj, fields):
    for key, value in fields.items():
        if getattr(obj, key) != value:
            setattr(obj, key, value)


def matrix(obj):
    return [list(row) for row in obj.matrix_world]


def place(obj, saved):
    # Avoid decomposing an already correct matrix every time we reopen a .blend.
    if matrix(obj) != saved:
        obj.matrix_world = Matrix(saved)


def same_setup(actual, saved):
    """Only transform decomposition gets a tolerance. Other capture settings are exact."""
    if actual["lamps"].keys() != saved["lamps"].keys():
        return False
    pairs = [(actual["camera"], saved["camera"])]
    pairs.extend((v, saved["lamps"][k]) for k, v in actual["lamps"].items())
    for a, b in pairs:
        if not np.allclose(a["matrix"], b["matrix"], rtol=0, atol=1e-6):
            return False
        a["matrix"] = b["matrix"]
    return actual == saved


def body_setup(scene):
    data = json.loads(scene[TARGET])
    return {
        "unit": "metre",
        "scale": scene.unit_settings.scale_length,
        "forward": "-Y",
        "up": "+Z",
        "right": "-X",
        "pose": data["pose"],
        "fps": scene.render.fps,
        "frame": scene.frame_current,
        "centres": {k: list(v) for k, v in scene["os_centres"].items()},
        "reference": data["reference"],
        "show": data["show"],
    }


def setup(scene):
    """Perspective or orthographic film gate, area lights and a constant world."""
    bpy.context.view_layer.update()
    cam = scene.camera
    lamps = {}
    for ob in scene.objects:
        if ob.type != "LIGHT":
            continue
        if ob.data.type != "AREA":
            raise ValueError("当前版本视图仅适配工作台面光源")
        lamps[ob.name] = {
            "matrix": matrix(ob),
            "color": list(ob.data.color),
            "data": props(ob.data, LIGHT),
            "hidden": ob.hide_render,
            "rest": list(ob["os_matrix"]),
            "energy": ob.data["os_energy"],
            "size": ob.data["os_size"],
        }
    bg = scene.world.node_tree.nodes.get("Background")
    return {
        "view": scene["os_view"],
        **({"body": body_setup(scene)} if views.table(scene) is views.BODY else {}),
        **({"lighting": scene["os_light"]} if "os_light" in scene else {}),
        "style": scene["os_style"],
        "soft": bool(scene["os_soft"]),
        "camera": {
            "name": cam.name,
            "matrix": matrix(cam),
            "data": props(cam.data, CAMERA),
        },
        "lamps": lamps,
        "world": [list(bg.inputs[0].default_value), bg.inputs[1].default_value],
        "display": props(scene.view_settings, DISPLAY),
        "hidden": sorted(o.name for o in scene.objects if o.type == "MESH" and o.hide_render),
    }


def apply_setup(scene, saved):
    if set(saved["lamps"]) != {o.name for o in scene.objects if o.type == "LIGHT"}:
        raise ValueError("灯具不一致，需要原工程")
    if "body" in saved:
        scene["os_centres"] = saved["body"]["centres"]
    views.set_layers(scene, saved["style"])
    scene["os_view"], scene["os_soft"] = saved["view"], saved["soft"]
    if "lighting" in saved:
        scene["os_light"] = saved["lighting"]
    elif "os_light" in scene:
        del scene["os_light"]
    cam = scene.objects[saved["camera"]["name"]]
    scene.camera = cam
    put(cam.data, saved["camera"]["data"])
    place(cam, saved["camera"]["matrix"])
    for name, settings in saved["lamps"].items():
        ob = scene.objects[name]
        place(ob, settings["matrix"])
        ob.hide_render = settings["hidden"]
        ob["os_matrix"] = settings["rest"]
        ob.data["os_energy"], ob.data["os_size"] = settings["energy"], settings["size"]
        ob.data.color = settings["color"]
        put(ob.data, settings["data"])
    bg = scene.world.node_tree.nodes["Background"]
    bg.inputs[0].default_value, bg.inputs[1].default_value = saved["world"]
    put(scene.view_settings, saved["display"])
    for obj in scene.objects:
        if obj.type == "MESH" and "body" not in saved:
            obj.hide_render = obj.name in saved["hidden"]
            obj.hide_set(obj.hide_render)
    bpy.context.view_layer.update()


def precision(obj):
    """Allow matrix decomposition at Blender's float precision."""
    if isinstance(obj, float):
        return round(obj, 5)
    if isinstance(obj, dict):
        return {k: precision(v) for k, v in obj.items()}
    if isinstance(obj, list):
        return [precision(v) for v in obj]
    return obj


def meshes(scene):
    """Include hidden attachments, their transforms and actual evaluated coordinates."""
    bpy.context.view_layer.update()
    if views.table(scene) is views.BODY:
        from .body_inspect import evaluate_all

        with evaluate_all(scene):
            return evaluated_meshes(scene)
    return evaluated_meshes(scene)


def evaluated_meshes(scene):
    graph = bpy.context.evaluated_depsgraph_get()
    results = {}
    for obj in scene.objects:
        if obj.type != "MESH":
            continue
        mesh = obj.evaluated_get(graph).data
        co = np.empty(3 * len(mesh.vertices), dtype="<f4")
        mesh.vertices.foreach_get("co", co)
        ids = np.empty(len(mesh.loops), dtype="<i4")
        mesh.loops.foreach_get("vertex_index", ids)
        results[obj.name] = [
            len(mesh.vertices),
            h.digest(co.tobytes()),
            h.digest(ids.tobytes()),
            precision(matrix(obj)),
        ]
    return results


def guard(rig):
    if getattr(rig, "is_body", False):
        return rig.guard()
    if bpy.context.mode != "OBJECT" or rig.scene.objects.get(TEMP):
        raise ValueError("先收回手雕并切回物体模式。未完手雕仍可用 Blender 原生保存")
    live = cage(rig.face, rig.model.profile)
    if live.topology != rig.model.stamp["topology"] or live.identity != rig.model.stamp["basis"]:
        raise ValueError("当前网格点序或基准已变，未写入版本")


def compare(rig, folder, rec, *, camera=True):
    guard(rig)
    src = rec["source"]
    if rig.model.stamp != src["identity"] or stable(rig.state()) != stable(
        load_recipe(folder / "study.json")
    ):
        raise ValueError("当前造型未存或选错版本，请先另存草稿")
    if meshes(rig.scene) != src["meshes"]:
        raise ValueError("网格或附件与该版不一致，请检查源工程")
    if json.loads(rig.scene.get("os_marks", "{}")) != src.get("marks", {}) or measure.reference(
        rig.scene
    ) != src.get("reference_card"):
        raise ValueError("标点或参照改动尚未另存")
    if camera and not same_setup(setup(rig.scene), src["setup"]):
        raise ValueError("相机或灯光与存档不同，请先恢复或另存")


def restore(rig, folder, rec):
    """Replay a verified study on the same baseline. Never apply offsets to an unknown cage."""
    if getattr(rig, "is_form", False):
        # A native grid, rig or graft may not be reconstructed from a JSON slider list.
        if rig.state() != load_recipe(folder / "study.json"):
            raise ValueError("分层整身版本须从这一版的 edit.blend 打开")
        apply_setup(rig.scene, rec["source"]["setup"])
        compare(rig, folder, rec)
        return
    guard(rig)
    if rig.model.stamp != rec["source"]["identity"]:
        raise ValueError("版本点序、基准或规则不符，请打开原工程")
    study = rig.model.recipe(load_recipe(folder / "study.json"))
    if "os_style" not in rig.scene:
        views.initialize(rig.scene)
    rig.scene["os_marks"] = json.dumps(rec["source"].get("marks", {}))
    if rec["source"].get("reference_card"):
        measure.install_card(rig.scene, folder / "reference.json")
    else:
        for key in ("os_reference", "os_plate"):
            if key in rig.scene:
                del rig.scene[key]
    rig.update(study)
    apply_setup(rig.scene, rec["source"]["setup"])
    compare(rig, folder, rec)


def origin(path):
    path = Path(path).expanduser().resolve()
    if not path.is_file():
        return {"file": "内置 r02 现场复作"}
    return {"file": path.name, "sha256": h.checksum(path)}


def save(
    rig,
    project,
    parent=None,
    *,
    ref=None,
    required=(),
    notes=None,
    origin=None,
    size=None,
    samples=None,
):
    guard(rig)
    project = Path(project).resolve()
    ref = h.valid_id(ref or unique().name)
    table = views.table(rig.scene)
    required = list(dict.fromkeys([*h.required(table), *required]))
    if not set(required) <= set(table):
        raise ValueError("未登记的必要视角")
    link = None
    if parent:
        p, record = h.checked(parent)
        if p.parent.parent != project or record["source"]["identity"] != rig.model.stamp:
            raise ValueError("父版工程、点序或基准不符")
        link = {"id": p.name, "key": record["key"]}
        project_id = record["source"]["project"]
        settings = record["source"]["render"]
        if (size is not None and size != settings["size"]) or (
            samples is not None and samples != settings["samples"]
        ):
            raise ValueError("父子版须沿用相同出图尺寸与采样")
    else:
        if h.folders(project):
            raise ValueError("此工程已有版本，请明确选择父版")
        project_id = uuid4().hex
        settings = {
            "size": 768 if size is None else size,
            "samples": 16 if samples is None else samples,
        }
        views.check_render(**settings)
    versions = project / "versions"
    if versions.is_symlink():
        raise ValueError("版本目录不能是链接")
    dest = versions / ref
    if dest.exists():
        raise FileExistsError("已有同名版本 · " + ref)
    notes = {**dict.fromkeys(h.NOTES, ""), "seen": {}, "weak": "", **(notes or {})}
    src = {
        "id": ref,
        "project": project_id,
        "parent": link,
        "at": h.now(),
        "name": rig.state()["name"],
        "origin": origin if not parent else None,
        "identity": rig.model.stamp,
        "required": required,
        "labels": {k: v["label"] for k, v in rig.model.spec.items()},
        "setup": setup(rig.scene),
        "meshes": meshes(rig.scene),
        "render": settings,
        "blender": bpy.app.version_string,
        "marks": json.loads(rig.scene.get("os_marks", "{}")),
        "reference_card": measure.reference(rig.scene),
    }
    versions.mkdir(parents=True, exist_ok=True)
    with TemporaryDirectory(prefix=".saving-", dir=versions) as td:
        stage = Path(td)
        write_study(rig, stage)
        src["files"] = {p.name: h.checksum(p) for p in stage.iterdir() if p.is_file()}
        record = {
            "format": h.FORMAT,
            "source": src,
            "key": h.digest(stable(src).encode()),
            "notes": notes,
            "images": {},
            "manual": [],
            "events": [],
            "state": "draft" if link else "base",
        }
        dump(stage / h.RECORD, record)
        if dest.exists() or (not parent and h.folders(project)):
            raise ValueError("目标已有版本，未覆盖")
        stage.rename(dest)
    return dest


@contextmanager
def temporary_views(scene):
    original = setup(scene)
    render = props(scene.render, RENDER)
    cycles = props(scene.cycles, ("samples", "max_bounces", "use_denoising", "device"))
    image = props(scene.render.image_settings, ("file_format", "color_mode"))
    try:
        yield
    finally:
        put(scene.render, render)
        put(scene.render.image_settings, image)
        put(scene.cycles, cycles)
        apply_setup(scene, original)


def illustrate(rig, folder, keys=()):
    """Fill missing or damaged slots only. Each new render has a new path."""
    scene = rig.scene
    with h.editing(folder) as (rec, stage):
        chain = list(h.lineage(folder, rec))
        if set(keys) - views.table(scene).keys():
            raise ValueError("机位与当前工程类型不符")
        compare(rig, folder, rec, camera=False)
        if rec["state"] not in ("base", "draft"):
            raise ValueError("已决定的版本只读，请另存草稿")
        with temporary_views(scene):
            # Editing poses remain per-version. Comparison frames use the origin's
            # lights and visibility, even when the sculptor worked under soft light.
            apply_setup(scene, chain[-1][1]["source"]["setup"])
            params = rec["source"]["render"]
            for key in dict.fromkeys(keys or rec["source"]["required"]):
                good, _ = h.shots(folder, rec, [key])
                if good:
                    continue
                views.view(scene, key)
                out = stage / (key + "-" + uuid4().hex[:12] + ".png")
                views.render(scene, out, **params)
                pose = precision(setup(scene))
                pose.update(params, engine=scene.render.engine)
                rec["images"][key] = h.stamp(out, rec, key, pose)
                rec["notes"]["seen"].pop(key, None)
                if rec["notes"]["weak"] == key:
                    rec["notes"]["weak"] = ""
                rec["events"].append({"at": h.now(), "action": "render", "view": key})
    return rec
