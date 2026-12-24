"""GarmentCode bridge. Only the external, locked Python environment imports these dependencies."""

import argparse
import hashlib
import json
import math
import sys
import zipfile
from pathlib import Path

LIB = Path(__file__).resolve().parent / "library"
REVISION = "d449629979028123a5c4dc9e732a2ec19b7fce31"
ARCHIVE = "73703c47b4659430375f0e43ca473013be899703fd3c1ccd16623d35994c79e4"


def sha(blob):
    return hashlib.sha256(blob).hexdigest()


def pack(source, out):
    """Pin only the MIT pattern and construction library, not its datasets, GUI, DLLs or solvers."""
    if sha(source.read_bytes()) != ARCHIVE:
        raise ValueError("Use the pinned GarmentCode source archive")
    out.mkdir(parents=True, exist_ok=True)
    prefix = f"GarmentCode-{REVISION}/"
    manifest = {
        "revision": REVISION,
        "source": ARCHIVE,
        "license": "MIT",
        "upstream": {},
        "changes": "Defer CairoSVG and matplotlib imports in wrappers.py until PNG/PDF export.",
    }
    with zipfile.ZipFile(source) as src, zipfile.ZipFile(out / "garmentcode.zip", "x") as result:
        for full in sorted(src.namelist()):
            name = full.removeprefix(prefix)
            if not (
                name in ("LICENSE", "pygarment/__init__.py", "pygarment/data_config.py")
                or (
                    name.startswith(("pygarment/garmentcode/", "pygarment/pattern/"))
                    and name.endswith(".py")
                )
            ):
                continue
            data = src.read(full)
            manifest["upstream"][name] = sha(data)
            if name == "pygarment/pattern/wrappers.py":
                text = (
                    data.decode("utf8")
                    .replace("import cairosvg\n", "")
                    .replace("import matplotlib.pyplot as plt\n", "")
                )
                text = text.replace(
                    "        cairosvg.svg2", "        import cairosvg\n        cairosvg.svg2"
                )
                text = text.replace(
                    "        fig = plt.figure",
                    "        import matplotlib.pyplot as plt\n        fig = plt.figure",
                )
                data = text.encode()
            result.writestr(zipfile.ZipInfo(name), data, compress_type=zipfile.ZIP_DEFLATED)
    manifest["zip"] = sha((out / "garmentcode.zip").read_bytes())
    with (out / "garmentcode.json").open("x", encoding="utf8") as f:
        json.dump(manifest, f, indent=2)
        f.write("\n")


def library():
    from importlib.metadata import version

    manifest = json.loads((LIB / "garmentcode.json").read_text())
    archive = LIB / "garmentcode.zip"
    if manifest["revision"] != REVISION or sha(archive.read_bytes()) != manifest["zip"]:
        raise ValueError("GarmentCode 来源记录或库已改变")
    for line in (LIB / "paper-requirements.txt").read_text().splitlines():
        if "==" in line:
            name, want = line.split("==")
            if version(name) != want:
                raise ValueError("请按工作台清单安装 " + line)
    sys.path.insert(0, str(archive))
    import pygarment as gc

    return gc


def segment(gc, panel, edge):
    a, b = (panel["vertices"][i] for i in edge["endpoints"])
    bend = edge.get("curvature")
    if not bend:
        return gc.Edge(a, b)
    if isinstance(bend, list):
        return gc.CurveEdge(a, b, [bend])
    p = bend["params"]
    if bend["type"] in ("quadratic", "cubic"):
        if len(p) != {"quadratic": 1, "cubic": 2}[bend["type"]]:
            raise ValueError("贝塞尔控制点数不符")
        return gc.CurveEdge(a, b, p)
    if bend["type"] == "circle":
        if 2 * p[0] < math.dist(a, b) - 1e-7:
            raise ValueError("圆弧半径短于半弦")
        return gc.CircleEdgeFactory.from_points_radius(a, b, *p)
    raise ValueError("不支持的曲边类型")


def numbered(panels, stitches, counts):
    """An edge can be sewn once. Match by *normalised arc length*, including unequal ease."""
    seams = []
    taken = set()
    for pair in stitches:
        if len(pair) not in (2, 3) or len(pair) == 3 and pair[2] != "right_wrong":
            raise ValueError("只接受两边缝合及可选的 right_wrong 标识")
        keys = []
        for side in pair[:2]:
            key = (side["panel"], side["edge"])
            if type(key[1]) != int or key not in counts or key in taken:
                raise ValueError(f"缝边不存在或被重复缝合 · {key}")
            taken.add(key)
            keys.append(key)
        counts[keys[0]] = counts[keys[1]] = max(counts[k] for k in keys)
        seams.append({"ends": keys, "reverse": len(pair) == 2})
    return seams


def compile_pattern(path, step):
    """Return physical boundaries and edge correspondence without changing authored edge IDs."""
    gc = library()
    import numpy as np
    from pygarment.pattern.core import BasicPattern
    from pygarment.pattern.rotation import euler_xyz_to_R

    temp = BasicPattern()
    temp.spec = json.loads(path.read_text(encoding="utf8"))
    temp.pattern = temp.spec["pattern"]
    props = temp.properties = temp.spec["properties"]
    unit = props["units_in_meter"]
    if not math.isfinite(unit) or unit <= 0 or props.get("curvature_coords") != "relative":
        raise ValueError("需要正的 units_in_meter 和 relative 曲线坐标")
    if not 1 <= step <= 200:
        raise ValueError("裁片网距需在 1–200 mm 之间")
    panels = temp.pattern["panels"]
    if not panels:
        raise ValueError("纸样没有裁片")
    for name, panel in panels.items():
        if not name.strip():
            raise ValueError("无名裁片")
        pts = np.array(panel["vertices"], float)
        edges = panel["edges"]
        if (
            pts.shape != (len(edges), 2)
            or len(edges) < 2
            or not np.isfinite(pts).all()
            or len(np.unique(pts, axis=0)) != len(pts)
        ):
            raise ValueError(f"{name} · 需要互异的二维顶点和单闭环")
        if panel.get("holes") or panel.get("internal_lines"):
            raise ValueError(f"{name} · 请将孔与内部缝线展开为独立裁片")
        starts = []
        for i, e in enumerate(edges):
            a, b = e["endpoints"]
            if (
                type(a) != int
                or type(b) != int
                or not 0 <= a < len(edges)
                or a == b
                or b != edges[(i + 1) % len(edges)]["endpoints"][0]
            ):
                raise ValueError(f"{name} · 边 {i} 的方向或端点没有接到下一边")
            starts.append(a)
            # BasicPattern scales vertices, but a circle radius is also a physical length.
            bend = e.get("curvature")
            if isinstance(bend, dict) and bend["type"] == "circle":
                bend["params"][0] *= 100 / unit
        if len(set(starts)) != len(edges):
            raise ValueError(f"{name} · 边有重复起点")
        for key in ("translation", "rotation"):
            v = np.asarray(panel.setdefault(key, [0, 0, 0]), float)
            if v.shape != (3,) or not np.isfinite(v).all():
                raise ValueError(f"{name} · 无效 {key}")
    # Keep even a clockwise cut in authored order. Pins and stitches refer to these edge IDs.
    props["normalized_edge_loops"] = True
    props["normalize_panel_translation"] = False
    temp._normalize_template()
    curves = {}
    counts = {}
    for name, panel in panels.items():
        piece = gc.Panel(name)
        for i, e in enumerate(panel["edges"]):
            edge = segment(gc, panel, e)
            piece.edges.append(edge)
            c = edge.as_curve()
            length = c.length() * 10.0
            if not 0.05 < length < 20000:
                raise ValueError(f"{name} · 边 {i} 的单位或长度异常")
            curves[name, i] = c
            counts[name, i] = max(1 if not e.get("curvature") else 4, math.ceil(length / step))
        if piece.is_self_intersecting():
            raise ValueError(f"{name} · 纸样边界相交")
    seams = numbered(panels, temp.pattern.get("stitches", []), counts)
    output = {}
    for name, panel in panels.items():
        edges = []
        for i in range(len(panel["edges"])):
            c = curves[name, i]
            n = counts[name, i]
            length = c.length()
            arc = [c.point(c.ilength(length * j / n)) for j in range(n)]
            edges.append(
                {"mm": length * 10, "count": n, "xy": [[v.real * 10, v.imag * 10] for v in arc]}
            )
        xyz = np.asarray(euler_xyz_to_R(panel["rotation"]))[[0, 2, 1], :2]
        origin = (np.asarray(panel["translation"])[[0, 2, 1]] * 10).tolist()
        output[name] = {"edges": edges, "axes": xyz.tolist(), "origin": origin}
    return {"source": REVISION, "panels": output, "seams": seams}


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--pack", type=Path)
    ap.add_argument("--out", type=Path)
    ap.add_argument("--step", type=float, default=15)
    ap.add_argument("pattern", nargs="?", type=Path)
    args = ap.parse_args()
    if args.pack:
        pack(args.pack, args.out or LIB)
    elif args.pattern and args.out:
        try:
            data = compile_pattern(args.pattern, args.step)
            with args.out.open("x", encoding="utf8") as fp:
                json.dump(data, fp, allow_nan=False)
        except (
            ValueError,
            TypeError,
            KeyError,
            IndexError,
            ArithmeticError,
            AssertionError,
        ) as error:
            raise SystemExit("纸样 · " + str(error)) from error
    else:
        library()
        print("GarmentCode", REVISION, "· 纸样库已就绪")


if __name__ == "__main__":
    main()
