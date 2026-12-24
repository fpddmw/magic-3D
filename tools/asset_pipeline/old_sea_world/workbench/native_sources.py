"""Package two independent head sources. Inputs are local data, never imported plug-ins."""

import argparse
import json
from pathlib import Path

import numpy as np

from sources import HERE, MACRO, MPFB, digest, target

GNM = "e79c193317f634d9d608118cd15035fe7ed69a03"
WEIGHTS = "89bfb586614cf9baf7afbbe552877d6e96ea9d1877117fb8d01ebca0b0a2fc44"
CODE = "90ba15b0d4ab97c32414a363463f66e8e9215b18"


def sockets(root):
    """Read helper positions on exactly the same macro as the preserved skin."""
    meta = json.loads((HERE / "library/sources.json").read_text())

    def read(path):
        data = (root / path).read_bytes()
        if digest(data) != meta["files"]["mpfb/" + path]:
            raise ValueError("MPFB version mismatch: " + path)
        return data

    vertices, indices = [], {"helper-l-eye": set(), "helper-r-eye": set()}
    group = None
    for line in read("src/mpfb/data/3dobjs/base.obj").decode().splitlines():
        if line.startswith("v "):
            vertices.append(line.split()[1:4])
        if line.startswith("g "):
            group = line.split()[1]
        if line.startswith("f ") and group in indices:
            indices[group].update(int(v.split("/")[0]) - 1 for v in line.split()[1:])
    p = np.array(vertices, float)[:, [0, 2, 1]] * 100
    ids, d = target(read("src/mpfb/data/targets/macrodetails/" + MACRO + ".target.gz"))
    p[ids] += d
    p -= [0, 50, 678]
    eyes = []
    for group, idx in indices.items():
        cloud = p[sorted(idx)]
        center = cloud.mean(0)
        radius = np.linalg.norm(cloud - center, axis=1).mean()
        eyes.append(
            {
                "group": group,
                "count": len(idx),
                "center": center.round(6).tolist(),
                "radius": round(float(radius), 6),
            }
        )
    return {"revision": MPFB, "license": "CC0-1.0", "macro": MACRO, "eye_helpers_mm": eyes}


def neutral(path):
    """GNM Head 4.0. Zero pose, zero expression. Preserve every quad and the component IDs."""
    if digest(path.read_bytes()) != WEIGHTS:
        raise ValueError("Expected pinned Google GNM v4_0/gnm_head.npz")
    with np.load(path, allow_pickle=False) as raw:
        if str(raw["version"]) != "4.0" or str(raw["variant"]) != "head":
            raise ValueError("Unexpected model variant")
        # Fixed origin across both perturbations. No fitting, resampling or mirroring.
        joints = raw["template_joint_positions"].astype(float)[:, [0, 2, 1]] * 1000
        origin = joints[2:4].mean(0) - [0, 66, 0]
        p = raw["template_vertex_positions"].astype(float)[:, [0, 2, 1]] * 1000 - origin
        basis = raw["vertex_identity_basis"][:2].astype(float)[:, :, [0, 2, 1]] * 1000
        groups = dict(zip(raw["vertex_group_names"], raw["vertex_groups"]))
        pack = {
            "positions": p.astype("<f4"),
            "axes": basis.astype("<f4"),
            "quads": raw["quads"].astype("<i4"),
        }
        for name in [*raw["mesh_component_names"], "eye_exteriors", "irises", "pupils"]:
            pack[str(name)] = np.flatnonzero(groups[name] > 0.5).astype("<i4")
        ids = np.concatenate([pack[s] for s in raw["mesh_component_names"]])
        if not np.array_equal(np.sort(ids), np.arange(len(p))):
            raise ValueError("GNM component partition changed")
        meta = {
            "source": "google/gnm-v4/v4_0/gnm_head.npz",
            "revision": GNM,
            "sha256": WEIGHTS,
            "implementation": CODE,
            "license": "Apache-2.0",
            "attribution": "Copyright 2026 Google LLC",
            "changes": "Derived static rest surface in mm, XYZ -> XZY, translated once. Two identity directions and component indices only. UV, expressions and rig omitted.",
            "origin_mm": origin.round(8).tolist(),
            "joint_centers_mm": (joints[2:4] - origin).round(8).tolist(),
            "identity_axes": raw["identity_names"][:2].tolist(),
        }
    meta["arrays"] = {k: digest(np.ascontiguousarray(v).tobytes()) for k, v in pack.items()}
    return meta, pack


def build():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--mpfb", type=Path, required=True)
    ap.add_argument("--gnm", type=Path, required=True)
    ap.add_argument("--out", type=Path, required=True, help="a new directory")
    opt = ap.parse_args()
    meta, pack = neutral(opt.gnm)
    data = {"gnm": meta, "mpfb": sockets(opt.mpfb)}
    opt.out.mkdir(parents=True, exist_ok=False)
    np.savez_compressed(opt.out / "gnm.npz", **pack)
    (opt.out / "native.json").write_text(json.dumps(data, indent=2) + "\n")
    print(opt.out)


if __name__ == "__main__":
    build()
