"""Profile registry. The native catalog needs no character files or external checkouts."""

import json
from functools import lru_cache
from pathlib import Path

import numpy as np

from .surface import hash_array
from .transfer import ROOT

PROFILES = ROOT / "profiles"
NATIVE = {"mpfb": "MPFB 2", "gnm": "GNM Head 4.0"}
LEGACY = PROFILES / "c1.json"
CATALOG = {**NATIVE, "body": "整身 · MPFB", "studio": "整身 · 分层编辑", "c1": "C1 · 历史试件"}


def read_json(path):
    return Path(path).read_text(encoding="utf8")


@lru_cache(maxsize=2)
def notice(code):
    """Portable source notice for derivative meshes and review pages."""
    meta = json.loads(read_json(ROOT / "library/native.json"))
    if code == "gnm":
        source = meta["gnm"]
        summary = (
            f"{source['attribution']}. Google GNM Head 4.0. Apache-2.0.\n"
            f"https://huggingface.co/google/gnm-v4/tree/{source['revision']}/v4_0\n"
            f"{source['changes']} Components split for static inspection, with editable shape offsets, "
            "diagnostic trim and materials in Old Sea Studio.\n\n"
        )
        return summary + read_json(ROOT / "library/GNM-LICENSE.txt")
    if code == "mpfb":
        summary = (
            "MakeHuman / MPFB 2, hm08 assets (CC0-1.0). Data Collection AB, Joel Palmius, Jonas Hauquier.\n"
            f"https://github.com/makehumancommunity/mpfb2/tree/{meta['mpfb']['revision']}/src/mpfb/data\n"
            "Head subset, translated to head space, with local shape offsets and fitted eye probes.\n\n"
        )
        return summary + read_json(ROOT / "library/CC0-1.0.txt")
    return ""


def path_for(key):
    if key not in CATALOG:
        raise ValueError("未知底网，外部配置请指定 --profile")
    if key == "body":
        return ROOT / "library/body.json"
    if key == "studio":
        return ROOT / "library/realistic.json"
    return PROFILES / (key + ".json")


def identify(profile_id):
    for key in CATALOG:
        if profile_id == "old_sea_" + key:
            return key
    raise ValueError("外部工程须附 --profile")


def profile(path):
    path = Path(path)
    data = json.loads(read_json(path))
    code = data.get("native")
    if not code:
        return data
    if code not in NATIVE:
        raise ValueError("Unknown native source")
    common = json.loads(read_json(PROFILES / "native.json"))
    data["attachments"] = common["attachments"]
    data["channels"] = common["channels"] + common[code + "_channels"]
    data["source_info"] = json.loads(read_json(ROOT / "library/native.json"))[code]
    regions = data["regions"] = common["regions"]

    def rail(lines):
        return {"surface": sorted({i for row in lines for i in row}), "radius": 0.05}

    lids, lips = data["lid_edges"], data["lip_edges"]
    regions["upper"] = rail(lids["upper"])
    regions["lower"] = rail(lids["lower"])
    regions["lid"] = ["upper", "lower"]
    regions["seam"] = rail(lips["upper"] + lips["lower"])
    regions["brow_line"] = rail(data["brow_edges"])
    regions["subnasal"] = {"surface": [data["landmarks"]["base"]], "radius": 13, "soft": 0.72}
    if code == "gnm":
        # Mapping also depends on the MPFB rail definitions. Include them in the rule stamp.
        ref = json.loads(read_json(PROFILES / "mpfb.json"))
        data["source_rows"] = {k: ref[k] for k in ("lid_edges", "lip_edges", "landmarks")}
    return data


def markers(data):
    if "landmarks" in data:
        return data["landmarks"]
    legacy = json.loads(read_json(PROFILES / "c1-marks.json"))
    if legacy["topology"] != data["topology"]:
        raise ValueError("此点序没有标点配置")
    return legacy["landmarks"]


@lru_cache(maxsize=1)
def gnm():
    manifest = json.loads(read_json(ROOT / "library/native.json"))["gnm"]
    with np.load(ROOT / "library/gnm.npz", allow_pickle=False) as z:
        packed = dict(z)
    if manifest["arrays"] != {k: hash_array(a) for k, a in packed.items()}:
        raise ValueError("GNM 数据与来源清单不符")
    for a in packed.values():
        a.flags.writeable = False
    return packed


def component(packed, name):
    primary, _, side = name.partition(".")
    if primary == "Face":
        return packed["skin"]
    if primary == "Oral":
        return packed[side]
    if primary in ("Eye", "Gaze"):
        table = packed["left_eye" if side == "L" else "right_eye"]
        outer = np.isin(table, packed["eye_exteriors"])
        return table[outer if primary == "Eye" else ~outer]
    raise ValueError("Unknown component: " + name)


def subset(faces, indices):
    ref = np.full(int(faces.max()) + 1, -1, dtype=np.int32)
    ref[indices] = np.arange(len(indices))
    q = ref[faces]
    inside = (q >= 0).all(axis=1)
    if not inside.any() or np.any((q >= 0).any(axis=1) & ~inside):
        raise ValueError("Component boundary splits a polygon")
    return q[inside]
