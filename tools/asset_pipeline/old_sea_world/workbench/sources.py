"""Compile the offline CC0 head library. Read local, pinned checkouts; never import third-party plug-ins."""

import argparse
import ast
import gzip
import hashlib
import io
import json
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
MPFB = "232321450cb8f1090efb30dd70465c6749dc94d6"
HUMANS = "62b2485b6a968e4a21708d18a79c7c43fd59e80f"
MER = "c53e0a14dbc5deef680c0c38378fdf23250cfe1c"
FOLDERS = ("eyes", "eyebrows", "cheek", "chin", "nose", "mouth", "ears", "head", "forehead")
MACRO = "caucasian-female-young"
PAIRS = (("incr", "decr"), ("up", "down"), ("out", "in"), ("forward", "backward"), ("convex", "concave"))


def digest(data):
    return hashlib.sha256(data).hexdigest()


def target(data):
    text = gzip.decompress(data).decode("utf-8") if data[:2] == b"\x1f\x8b" else data.decode("utf-8")
    rows = [line.partition("#")[0] for line in text.splitlines() if line.partition("#")[0].strip()]
    if not rows:
        return np.empty(0, np.int32), np.empty((0, 3))
    table = np.loadtxt(io.StringIO("\n".join(rows)), ndmin=2)
    if table.shape[1] != 4 or not np.isfinite(table).all():
        raise ValueError("Expected four finite columns in MakeHuman .target")
    ids = table[:, 0].astype(np.int32)
    if not np.array_equal(ids, table[:, 0]) or np.any(ids < 0) or len(np.unique(ids)) != len(ids):
        raise ValueError("Invalid or repeated MakeHuman vertex")
    return ids, table[:, [1, 3, 2]] * 100.0  # decimetres to mm, x / anterior / superior


def head_shape(obj, macro):
    points, body, group, polygons = [], [], None, 0
    for line in obj.decode("utf-8").splitlines():
        if line.startswith("v "):
            points.append(line.split()[1:4])
        elif line.startswith("g "):
            group = line.split()[1]
        elif line.startswith("f "):
            polygons += 1
            if group == "body":
                body.append([int(w.split("/")[0]) - 1 for w in line.split()[1:]])
    p = np.array(points, dtype=np.float64)[:, [0, 2, 1]] * 100.0
    body = np.array(body, np.int32)
    indices, delta = target(macro)
    p[indices] += delta
    # Crop only the skin above the neck. Retain original point IDs for MER files.
    quads = body[(p[body, 2] > 525.0).all(axis=1)]
    keep, local = np.unique(quads.ravel(), return_inverse=True)
    p -= [0, 50, 678]
    return (
        {
            "rest": p[keep].astype("<f4"),
            "ids": keep.astype("<i4"),
            "quads": local.reshape(-1, 4).astype("<i4"),
        },
        len(p),
        polygons,
    )


def catalog(names, code):
    # Read literals from Humans. No bpy import, evaluation of scripts or Unity rig.
    tree = ast.parse(code)
    block = next(
        n.value
        for n in tree.body
        if isinstance(n, ast.Assign)
        and any(isinstance(v, ast.Name) and v.id == "SLIDERS" for v in n.targets)
    )
    catalog = {}

    def resolve(spec):
        if spec is None:
            return []
        if not isinstance(spec, str):
            return ["?"]
        return ["l-" + spec[1:], "r-" + spec[1:]] if spec.startswith("*") else [spec]

    for node in block.elts:
        key, pos, neg = ast.literal_eval(node)
        a, b = resolve(pos), resolve(neg)
        if a and set(a + b) <= names:
            catalog[key] = [a, b]

    used = {item for pair in catalog.values() for half in pair for item in half}
    derived = {}
    for name in sorted(names - used):
        if name in used:
            continue
        stub = name[2:] if name.startswith("l-") and "r-" + name[2:] in names else name

        def sides(word, paired=stub != name):
            return ["l-" + word, "r-" + word] if paired else [word]

        pos, neg = sides(stub), []
        for a, b in PAIRS:
            root, _, suffix = stub.rpartition("-")
            if suffix in (a, b) and set(sides(root + "-" + a) + sides(root + "-" + b)) <= (names - used):
                pos, neg = sides(root + "-" + a), sides(root + "-" + b)
                stub = root + "-" + a
                break
        derived[stub] = [pos, neg]
        used.update(pos + neg)
    return catalog, derived


def compile_pack(mpfb, humans, dest, expected):
    hashes = {}

    def read(root, key, filename):
        data = (root / filename).read_bytes()
        hashes[key + "/" + str(filename)] = digest(data)
        return data

    read(mpfb, "mpfb", "LICENSE.md")
    read(humans, "humans", "LICENSE")
    code = read(humans, "humans", "src/hum_faces.py")
    root = Path("src/mpfb/data")
    obj = read(mpfb, "mpfb", root / "3dobjs/base.obj")
    macro = read(mpfb, "mpfb", root / "targets/macrodetails" / (MACRO + ".target.gz"))
    pack, count, polys = head_shape(obj, macro)
    back = np.full(count, -1, np.int32)
    back[pack["ids"]] = np.arange(len(pack["ids"]))
    names, families = [], []
    starts, ids, values = [0], [], []
    for folder in FOLDERS:
        for path in sorted((mpfb / root / "targets" / folder).glob("*.target.gz")):
            idx, v = target(read(mpfb, "mpfb", path.relative_to(mpfb)))
            local = back[idx]
            include = (local >= 0) & np.any(v != 0.0, axis=1)
            if not include.any():
                continue
            names.append(path.name.removesuffix(".target.gz"))
            families.append(folder)
            ids.append(local[include])
            values.append(v[include].astype("<f4"))
            starts.append(starts[-1] + len(values[-1]))
    if len(set(names)) != len(names):
        raise ValueError("Duplicate target base names")
    imported, derived = catalog(set(names), code)
    pack.update(
        starts=np.asarray(starts, dtype="<i4"), index=np.concatenate(ids), delta=np.concatenate(values)
    )
    manifest = {
        "version": 1,
        "sources": {
            "makehumancommunity/mpfb2": MPFB,
            "danielgruginski/Humans": HUMANS,
            "Vidyut/mesh-expression-retargeter": MER,
        },
        "license": "CC0-1.0 (head data and paired names only)",
        "macro": MACRO,
        "source_vertices": count,
        "source_polygons": polys,
        "files": hashes,
        "names": names,
        "families": families,
        "humans": imported,
        "extra": derived,
        "arrays": {k: digest(np.ascontiguousarray(v).tobytes()) for k, v in pack.items()},
    }
    if expected is not None and expected != manifest:
        raise ValueError(
            "Input or result differs from the pinned sources.json. Use another output directory to inspect."
        )
    dest.mkdir(parents=True, exist_ok=True)
    (dest / "sources.json").write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n")
    np.savez_compressed(dest / "head.npz", **pack)
    print(
        len(pack["ids"]),
        "skin vertices;",
        len(names),
        "targets;",
        len(imported),
        "Humans channels;",
        len(derived),
        "derived channels",
    )


if __name__ == "__main__":
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("mpfb", type=Path)
    ap.add_argument("humans", type=Path)
    ap.add_argument("out", type=Path)
    args = ap.parse_args()
    lock = HERE / "library/sources.json"
    compile_pack(
        args.mpfb, args.humans, args.out, json.loads(lock.read_text()) if lock.exists() else None
    )
