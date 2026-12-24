"""Compile portable, data-only body inputs. Run in Blender 4.5, with auto-execution disabled."""

import argparse
import json
import sys
from collections import defaultdict
from pathlib import Path
from tempfile import TemporaryDirectory
from zipfile import ZipFile

import bpy
import numpy as np

sys.dont_write_bytecode = True
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

from sources import MPFB, digest, target

# Control names are stable in study.json. Both signs are upstream displacements.
CHANNELS = {
    "shoulder": ("肩距", "measure-shoulder-dist"),
    "torso": ("躯干纵长", "measure-napetowaist-dist"),
    "chest": ("胸廓宽", "measure-frontchest-dist"),
    "depth": ("躯干厚度", "torso-scale-depth"),
    "waist": ("腰围", "measure-waist-circ"),
    "hips": ("胯围", "measure-hips-circ"),
    "neck": ("颈围", "measure-neck-circ"),
    "thigh": ("大腿长", "measure-upperleg-height"),
    "shin": ("小腿长", "measure-lowerleg-height"),
    "girth": ("大腿围", "measure-thigh-circ"),
    "calf": ("小腿围", "measure-calf-circ"),
    "ankle": ("踝围", "measure-ankle-circ"),
    "arm": ("上臂长", "measure-upperarm-length"),
    "forearm": ("前臂长", "measure-lowerarm-length"),
    "elbow": ("上臂围", "measure-upperarm-circ"),
    "wrist": ("腕围", "measure-wrist-circ"),
    "palm": ("手掌", "*hand-scale"),
    "digit": ("指长", "*hand-fingers-length"),
    "foot": ("足长", "*foot-scale-depth"),
}
BUNDLE = "3c121505651140ceb4d69fd1d8923f7788ffadd81672f5be14845a5f2c75c137"
UAL = "e24c23cf2a1323488a3faa226ea7ea21f644b73e"


def compile_human(src, pack, meta, read):
    read(src, "LICENSE.md")
    m = src / "src/mpfb/data"
    faces = defaultdict(list)
    coords, uvs, corners = [], [], []
    for line in read(src, m / "3dobjs/base.obj").decode().splitlines():
        if line.startswith("v "):
            coords.append(line.split()[1:4])
        elif line.startswith("vt "):
            uvs.append(line.split()[1:3])
        elif line.startswith("g "):
            group = line.split()[1]
        elif line.startswith("f ") and (
            group in ("body", "helper-tights") or group.startswith("joint-")
        ):
            words = [w.split("/") for w in line.split()[1:]]
            faces[group].append([int(w[0]) - 1 for w in words])
            if group == "body":
                corners.extend(int(w[1]) - 1 for w in words)
    q = np.array(faces["body"], "<i4")
    ids = np.unique(q)
    if q.shape != (13378, 4) or not np.array_equal(ids, np.arange(13380)):
        raise ValueError("hm08 skin point order changed")
    pack["xyz"] = (np.array(coords, float)[:, [0, 2, 1]] * 100).astype("<f4")
    pack["quads"] = q
    pack["uv"] = np.array(uvs, "<f4")[corners]
    tight = np.array(faces["helper-tights"], "<i4")
    pack["shell"], reverse = np.unique(tight, return_inverse=True)
    pack["shell_faces"] = reverse.reshape(-1, 4).astype("<i4")
    # The head crop is a point correspondence, not a reference to a saved character.
    with np.load(HERE / "library/head.npz", allow_pickle=False) as h:
        head_ids = h["ids"]
        mask = np.isin(q, head_ids).all(axis=1)
        cropped = head_ids[h["quads"]]
        if not np.array_equal(q[mask], cropped):
            raise ValueError("head and skin no longer share their original face order")
        pack["crop"] = head_ids
        pack["collar"] = np.intersect1d(cropped, q[~mask])
        if len(pack["collar"]) != 46:
            raise ValueError("unexpected crop boundary")
    meta["head_library"] = digest((HERE / "library/sources.json").read_bytes())
    rig = json.loads(read(src, m / "rigs/standard/rig.mixamo.json"))
    weights = json.loads(read(src, m / "rigs/standard/weights.mixamo.json"))["weights"]
    bones = meta["bones"] = {}
    w = np.zeros((len(ids), len(weights)), "<f4")
    for j, (full, spec) in enumerate(sorted(rig["bones"].items())):
        name = full.split(":")[-1]
        b = bones[name] = {"parent": spec["parent"].split(":")[-1], "roll": spec["roll"]}
        for key in ("head", "tail"):
            p = spec[key]
            if p["strategy"] == "MEAN":
                b[key] = p["vertex_indices"]
            elif p["strategy"] == "CUBE":
                b[key] = np.unique(faces[p["cube_name"]]).tolist()
                if len(b[key]) != 8:
                    raise ValueError(p)
            else:
                raise ValueError(p)
        for i, amount in weights[full]:
            if i < len(ids):
                w[i, j] = amount
    if len(bones) != 52 or not (w.sum(1) > 0).all():
        raise ValueError("incomplete skin weights")
    pack["skin"] = w
    meta["channels"] = {}
    for key, (title, stem) in CHANNELS.items():
        meta["channels"][key] = {"label": title, "source": stem}
        for sign in ("incr", "decr"):
            v = np.zeros_like(pack["xyz"])
            for side in ("l-", "r-") if "*" in stem else ("",):
                name = stem.replace("*", side) + "-" + sign + ".target.gz"
                (file,) = (m / "targets").glob("*/" + name)
                ix, shift = target(read(src, file))
                v[ix] += shift
            pack[key + "_" + sign] = v


def compile_studio(path, pack, meta):
    """Extract original unmodified control geometry, never drivers, scripts or linked assets."""
    if digest(path.read_bytes()) != BUNDLE:
        raise ValueError("Use the pinned Blender Studio 1.4.1 bundle")
    select = {
        "hand": "Hand  - Realistic",
        "foot": "Foot - Realistic",
        "figure": "Body Male - Stylized",
    }
    with bpy.data.libraries.load(str(path), link=False) as (_src, dest):
        dest.collections = [select["figure"]]
        dest.objects = [select["hand"], select["foot"]]
    items = [*dest.objects, *dest.collections]
    meta["studio"] = {}
    for (key, title), source in zip(select.items(), items, strict=True):
        if not source or not source.asset_data or source.asset_data.license != "CC0":
            raise ValueError("missing CC0 metadata for " + title)
        obj = (
            max((o for o in source.objects if o.type == "MESH"), key=lambda o: len(o.data.vertices))
            if key == "figure"
            else source
        )
        data = obj.data
        points = np.asarray([list(v.co) for v in data.vertices], dtype="<f4")
        sizes = np.asarray([p.loop_total for p in data.polygons], dtype="<i4")
        loops = np.asarray([l.vertex_index for l in data.loops], dtype="<i4")
        pack["ref_" + key] = points
        pack["counts_" + key], pack["loops_" + key] = sizes, loops
        meta["studio"][key] = {
            "asset": source.name,
            "mesh": obj.name,
            "license": source.asset_data.license,
            "rotation": list(obj.rotation_euler),
            "modifiers": [md.type for md in obj.modifiers],
            "scale": list(obj.scale),
            "vertices": len(points),
            "faces": len(sizes),
        }
    meta["bundle_file"] = BUNDLE
    meta["bundle_package"] = "811f43accbb31a88266d932f8f5563b2d13586fca0ba2693aad1f5fe582b3515"


def compile_clips(folder, pack, meta, read):
    """Quaternius UAL1 Standard. Keep animation samplers, bind transforms and hierarchy only."""
    read(folder, "LICENSE")
    file = "glTF/AnimationLibrary_Godot_Standard"
    doc = json.loads(read(folder, file + ".gltf"))
    raw = read(folder, file + ".bin")
    names = [node["name"] for node in doc["nodes"][:53]]
    parents = [-1] * len(names)
    for i, node in enumerate(doc["nodes"][:53]):
        for j in node.get("children", ()):
            parents[j] = i
    meta["ual"] = {"revision": UAL, "names": names, "parents": parents, "clips": {}}
    pack["bind_t"] = np.array([n.get("translation", (0, 0, 0)) for n in doc["nodes"][:53]], "<f4")
    pack["bind_q"] = np.array([n.get("rotation", (0, 0, 0, 1)) for n in doc["nodes"][:53]], "<f4")

    def values(i):
        a = doc["accessors"][i]
        view = doc["bufferViews"][a["bufferView"]]
        if a["componentType"] != 5126 or "byteStride" in view:
            raise ValueError("expected tightly packed floating point sampler")
        k = {"VEC4": 4, "VEC3": 3, "SCALAR": 1}[a["type"]]
        offset = view.get("byteOffset", 0) + a.get("byteOffset", 0)
        return np.frombuffer(raw, "<f4", a["count"] * k, offset).reshape(-1, k)

    # No character meshes or root motion baked into bone curves. Keep original time knots.
    knots, rows = [], []
    start = 0
    for n, anim in enumerate(doc["animations"]):
        duration = 0.0
        for ch in anim["channels"]:
            t = ch["target"]
            bone = t["node"]
            if t["path"] != "rotation" and not (bone in (51, 52) and t["path"] == "translation"):
                continue
            sampler = anim["samplers"][ch["sampler"]]
            if sampler["interpolation"] not in ("LINEAR", "STEP"):
                raise ValueError("unexpected interpolation")
            times, data = (values(sampler[k]) for k in ("input", "output"))
            rows.append(
                (
                    n,
                    bone,
                    int(t["path"] == "translation"),
                    int(sampler["interpolation"] == "STEP"),
                    start,
                    len(data),
                )
            )
            knots.append(
                np.column_stack((times, data))
                if data.shape[1] == 4
                else np.column_stack((times, data, times * 0))
            )
            start += len(data)
            duration = max(duration, float(times[-1, 0]))
        meta["ual"]["clips"][anim["name"]] = [n, duration]
    pack["tracks"] = np.array(rows, "<i4")
    pack["knots"] = np.vstack(knots).astype("<f4")
    if len(meta["ual"]["clips"]) != 46 or len(rows) != 55 * 46:
        raise ValueError("unexpected animation library")


def compile_sculptors(path, out):
    """Keep native multires grids. A display cage or an evaluated mesh cannot restore them."""
    if digest(path.read_bytes()) != BUNDLE:
        raise ValueError("Use the pinned Blender Studio 1.4.1 bundle")
    labels = ["Body Female - Realistic", "Body Male - Realistic"]
    with bpy.data.libraries.load(str(path), link=False) as (_, dest):
        dest.collections = labels.copy()
    manifest = {"bundle": BUNDLE, "license": "CC0-1.0", "bodies": {}}
    for name, collection in zip(labels, dest.collections, strict=True):
        if not collection or not collection.asset_data or collection.asset_data.license != "CC0":
            raise ValueError("Missing CC0 asset: " + name)
        objects = list(collection.all_objects)
        if len(objects) != 3 or any(
            o.type != "MESH" or o.animation_data or o.data.animation_data for o in objects
        ):
            raise ValueError("Unexpected objects in " + name)
        body = max(objects, key=lambda o: len(o.data.vertices))
        (multi,) = body.modifiers
        if multi.type != "MULTIRES" or multi.total_levels != 3 or multi.is_external:
            raise ValueError("Incomplete Multires grids")
        bpy.context.scene.collection.children.link(collection)
        levels = []
        for level in range(multi.total_levels + 1):
            multi.levels = level
            bpy.context.view_layer.update()
            data = body.evaluated_get(bpy.context.evaluated_depsgraph_get()).data
            p = np.empty(len(data.vertices) * 3, dtype="<f4")
            data.vertices.foreach_get("co", p)
            levels.append({"points": len(data.vertices), "coords": digest(p.tobytes())})
        manifest["bodies"][name.split()[1].lower()] = {
            "collection": name,
            "object": body.name,
            "levels": levels,
        }
    out.mkdir(parents=True, exist_ok=True)
    with TemporaryDirectory() as td:
        local = Path(td) / "realistic.blend"
        bpy.data.libraries.write(str(local), set(dest.collections), compress=True)
        manifest["blend"] = digest(local.read_bytes())
        with ZipFile(out / "realistic.zip", "x") as archive:
            archive.write(local, local.name)
            archive.write(HERE / "library/CC0-1.0.txt", "CC0-1.0.txt")
    with (out / "realistic.json").open("x", encoding="utf8") as destfile:
        json.dump(manifest, destfile, indent=2)
        destfile.write("\n")


def build(args):
    pack = {}
    meta = {"format": "old-sea-body/1", "mpfb": MPFB, "files": {}, "license": "CC0-1.0"}

    def read(folder, path):
        filename = folder / path
        data = filename.read_bytes()
        key = ("mpfb/" if folder == args.mpfb else "ual1/") + str(filename.relative_to(folder))
        meta["files"][key] = digest(data)
        return data

    compile_human(args.mpfb, pack, meta, read)
    compile_studio(args.studio, pack, meta)
    compile_clips(args.ual, pack, meta, read)
    meta["arrays"] = {k: digest(np.ascontiguousarray(v).tobytes()) for k, v in pack.items()}
    manifest = HERE / "library/body.json"
    if manifest.exists() and meta != json.loads(manifest.read_text()):
        raise ValueError("Data differs from the source lock. Existing library untouched.")
    args.out.mkdir(parents=True, exist_ok=True)
    with (args.out / "body.npz").open("xb") as dest:
        np.savez_compressed(dest, **pack)
    with (args.out / "body.json").open("x") as dest:
        json.dump(meta, dest, ensure_ascii=False, indent=2)
        dest.write("\n")
    print(meta["studio"], len(pack), len(meta["files"]))


if __name__ == "__main__":
    ap = argparse.ArgumentParser(description=__doc__)
    argv = sys.argv[sys.argv.index("--") + 1 :]
    if argv and argv[0] == "--sculpt":
        ap.add_argument("--sculpt", type=Path)
        ap.add_argument("out", type=Path)
        opt = ap.parse_args(argv)
        compile_sculptors(opt.sculpt.resolve(), opt.out.resolve())
        raise SystemExit(0)
    for key in ("mpfb", "studio", "ual", "out"):
        ap.add_argument(key, type=lambda p: Path(p).resolve())
    build(ap.parse_args(argv))
