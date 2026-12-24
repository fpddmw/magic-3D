"""Keep the fitted shirt on the volume-corrected arm when exporting the motion copy."""

import json
from pathlib import Path
import shutil
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
from draft import np
from mathutils.kdtree import KDTree
from studio import history, motion_exchange as glb


def vectors(doc, data, key):
    acc = doc["accessors"][key]
    assert acc["componentType"] == 5126 and acc["type"] == "VEC3"

    def read(view, cols, dtype, count):
        block = doc["bufferViews"][view["bufferView"]]
        row = np.dtype(dtype).itemsize
        return np.ndarray(
            (count, cols),
            dtype=dtype,
            buffer=data,
            offset=block.get("byteOffset", 0) + view.get("byteOffset", 0),
            strides=(block.get("byteStride", row * cols), row),
        ).copy()

    result = np.zeros((acc["count"], 3), dtype="<f4")
    if "bufferView" in acc:
        result[:] = read(acc, 3, "<f4", len(result))
    if "sparse" in acc:
        patch = acc["sparse"]
        indices = patch["indices"]
        fmt = {5125: "<u4", 5123: "<u2", 5121: "u1"}[indices["componentType"]]
        result[read(indices, 1, fmt, patch["count"]).ravel()] = read(
            patch["values"], 3, "<f4", patch["count"]
        )
    return result


def transfer(source, output):
    if output.exists():
        raise FileExistsError(output)
    manifest = json.loads((source / "motion.json").read_text())
    rec = {part["key"]: part for part in manifest["parts"].values()}
    src = rec["skin"]
    dest = rec["attached.G10_短衫与贴袖"]
    doc, buf = glb.read_glb(source / manifest["file"])
    body = doc["meshes"][src["mesh"]]
    shirt = doc["meshes"][dest["mesh"]]
    if "weights" in shirt:
        raise ValueError("此副本已附着修形")
    # Only the covered suit and cuff sections can support the lining.
    parents = body["primitives"][1:]

    def collect(keys):
        return np.vstack([vectors(doc, buf, key["POSITION"]) for key in keys])

    xyz = collect([p["attributes"] for p in parents])
    tree = KDTree(len(xyz))
    for i, p in enumerate(xyz):
        tree.insert(p, i)
    tree.balance()
    shirt["weights"] = body["weights"][:]
    shirt["extras"] = dict(targetNames=body["extras"]["targetNames"])
    for primitive in shirt["primitives"]:
        coords = vectors(doc, buf, primitive["attributes"]["POSITION"])
        ids = np.asarray([[i for _, i, _ in tree.find_n(q, 5)] for q in coords])
        ds = np.sum((coords[:, None, :] - xyz[ids]) ** 2, axis=-1)
        areas = 1.0 / (ds + 0.000002)
        factors = areas / areas.sum(1, keepdims=True)
        primitive["targets"] = []
        for j in range(len(body["weights"])):
            raw = collect([p["targets"][j] for p in parents])
            delta = (raw[ids] * factors[:, :, None]).sum(1)
            key = glb.append(doc, buf, delta)
            doc["accessors"][key].update(min=delta.min(0).tolist(), max=delta.max(0).tolist())
            primitive["targets"].append(dict(POSITION=key))
    for clip in doc["animations"]:
        (match,) = [
            c for c in clip["channels"] if c["target"] == dict(node=src["node"], path="weights")
        ]
        clip["channels"].append(
            dict(sampler=match["sampler"], target=dict(node=dest["node"], path="weights"))
        )
    output.mkdir(parents=True)
    for file in source.iterdir():
        if file.name not in (manifest["file"], "motion.json"):
            shutil.copyfile(file, output / file.name)
    path = output / manifest["file"]
    glb.save_glb(path, doc, buf)
    manifest["sha256"] = history.checksum(path)
    manifest["extra"]["lining"] = dict(key=dest["key"], targets=shirt["extras"]["targetNames"])
    (output / "motion.json").write_text(
        json.dumps(manifest, ensure_ascii=False, indent=1, allow_nan=False) + "\n"
    )


if __name__ == "__main__":
    transfer(*map(Path, sys.argv[sys.argv.index("--") + 1 :]))
