"""Compile local drafting operations to ordinary GarmentCode panels and sewn sub-edges.

All lengths are mm. Edge IDs on sequential operations refer to the updated drawing.
"""

from copy import deepcopy

import numpy as np

from .surface import bounded, reject_extra


def _address(ref, panels):
    panel, edge = ref["panel"], ref["edge"]
    if panel not in panels or type(edge) is not int or not 0 <= edge < len(panels[panel]["edges"]):
        raise ValueError("找不到放样边")
    return panel, edge


def _trace(panel, index):
    """Arc-length address on a straight, quadratic or cubic seam (paper units)."""
    edge = panel["edges"][index]
    a, b = np.array([panel["vertices"][k] for k in edge["endpoints"]], float)
    bend = edge.get("curvature")
    if not bend:
        return np.array([a, b]), np.array([0.0, np.linalg.norm(b - a)])
    if isinstance(bend, dict) and bend["type"] not in ("quadratic", "cubic"):
        raise ValueError("圆弧放省前请先转换为贝塞尔边")
    d = b - a
    frame = np.array([d, [-d[1], d[0]]])
    params = [bend] if isinstance(bend, list) else bend["params"]
    cp = np.vstack((a, a + np.asarray(params) @ frame, b))
    p = cp[None]
    t = np.linspace(0, 1, 1025)[:, None, None]
    while p.shape[1] > 1:
        p = p[:, :-1] * (1 - t) + p[:, 1:] * t
    return cp, np.r_[0, np.cumsum(np.linalg.norm(np.diff(p[:, 0], axis=0), axis=1))]


def _split(cp, t):
    left, right = [cp[0]], [cp[-1]]
    while len(cp) > 1:
        cp = (1 - t) * cp[:-1] + t * cp[1:]
        left.append(cp[0])
        right.insert(0, cp[-1])
    return np.array(left), np.array(right)


def _cut_edge(spec, k, i, at, opening=0.0, depth=0.0):
    """Truncate the original Béziers exactly. Do not flatten a curved waist to its chord."""
    panel = spec["pattern"]["panels"][k]
    cp, s = _trace(panel, i)
    if min(at, 1 - at) * s[-1] <= opening / 2:
        raise ValueError("省口越过边界")
    a, b = at - opening / (2 * s[-1]), at + opening / (2 * s[-1])
    u, v = np.interp(np.array([a, b]) * s[-1], s, np.linspace(0, 1, len(s)))
    left = _split(cp, u)[0]
    right = _split(cp, v)[1]
    points = [left[-1]]
    cuts = [0, a, 1]
    if opening:
        delta = right[0] - left[-1]
        loop = np.array([panel["vertices"][e["endpoints"][0]] for e in panel["edges"]])
        area = sum(x[0] * y[1] - x[1] * y[0] for x, y in zip(loop, np.roll(loop, -1, axis=0)))
        normal = np.array([-delta[1], delta[0]]) * np.sign(area) / np.linalg.norm(delta)
        points.extend([(right[0] + left[-1]) / 2 + normal * depth, right[0]])
        cuts = [0, a, at, b, 1]
    _replace(spec, k, i, points, cuts, bool(opening))
    for j, part in ((i, left), (i + len(points), right)):
        if len(part) == 2:
            continue
        dx, dy = part[-1] - part[0]
        rel = (part[1:-1] - part[0]) @ np.array([[dx, -dy], [dy, dx]]) / (dx * dx + dy * dy)
        panel["edges"][j]["curvature"] = {
            "type": "quadratic" if len(part) == 3 else "cubic",
            "params": rel.tolist(),
        }


def _replace(spec, key, at, points, dots, sewn=False):
    pattern = spec["pattern"]
    panel = pattern["panels"][key]
    edge = panel["edges"][at]
    edge = {k: v for k, v in edge.items() if k != "curvature"}
    a, b = edge["endpoints"]
    first = len(panel["vertices"])
    ids = [a, *range(first, first + len(points)), b]
    panel["vertices"].extend(p.tolist() for p in points)
    edge_list = [{**edge, "endpoints": [u, v]} for u, v in zip(ids, ids[1:])]
    panel["edges"][at : at + 1] = edge_list
    for stitch in pattern["stitches"]:
        for ref in stitch[:2]:
            if ref["panel"] == key:
                if ref["edge"] == at:
                    raise ValueError("请先解缝或直接在已有缝线上开衩")
                ref["edge"] += len(points) if ref["edge"] > at else 0
    pins = spec["studio"].get("pins", [])
    for pin in list(pins):
        if pin["panel"] != key:
            continue
        if pin["edge"] > at:
            pin["edge"] += len(points)
        elif pin["edge"] == at:
            lo, hi = pin.get("interval", [0, 1])
            pins.remove(pin)
            for i, (u, v) in enumerate(zip(dots, dots[1:])):
                if (sewn and i in (1, 2)) or v <= lo or u >= hi:
                    continue
                pins.append(
                    {
                        **pin,
                        "edge": at + i,
                        "interval": [
                            max(0, (lo - u) / (v - u)),
                            min(1, (hi - u) / (v - u)),
                        ],
                    }
                )


def draft(source, operations):
    spec = deepcopy(source)
    spec.setdefault("studio", {})
    pattern = spec["pattern"]
    panels = pattern["panels"]
    seams = pattern.setdefault("stitches", [])
    scale = spec["properties"]["units_in_meter"] / 1000
    if not np.isfinite(scale) or scale <= 0:
        raise ValueError("纸样单位无效")

    for op in operations:
        kind = op["kind"]
        if kind == "vent":
            # Keep the seam numbering stable, even when both edges belong to one sleeve.
            reject_extra(op, "kind seam from_start length_mm")
            at = op["seam"]
            if type(at) is not int or not 0 <= at < len(seams):
                raise ValueError("开衩缝线不存在")
            pair = seams.pop(at)
            start = op.get("from_start", True)
            if type(start) is not bool:
                raise ValueError("开衩方向需为布尔值")
            refs = []
            for j, ref in enumerate(pair[:2]):
                k, i = _address(ref, panels)
                length = _trace(panels[k], i)[1][-1]
                d = (
                    bounded(
                        op["length_mm"],
                        0.1,
                        float(length / scale) - 0.1,
                        "开衩 mm",
                    )
                    * scale
                )
                at_start = start if j == 0 or len(pair) == 3 else not start
                t = d / length
                refs.append((ref, t if at_start else 1 - t, at_start))
            for ref, point, at_start in sorted(refs, key=lambda x: x[0]["edge"], reverse=True):
                k, i = _address(ref, panels)
                _cut_edge(spec, k, i, point)
                for peer in pair[:2]:
                    if peer["panel"] == k and peer["edge"] > i:
                        peer["edge"] += 1
                ref["edge"] += int(at_start)
            seams.insert(at, pair)
            continue
        k, i = _address(op, panels)
        centre = bounded(op["at"], 0.001, 0.999, "沿边比例")
        if kind == "split":
            reject_extra(op, "kind panel edge at")
            _cut_edge(spec, k, i, centre)
        elif kind == "dart":
            reject_extra(op, "kind panel edge at intake_mm depth_mm")
            width = scale * bounded(op["intake_mm"], 0.1, 2000, "省量 mm")
            depth = scale * bounded(op["depth_mm"], 0.1, 2000, "省长 mm")
            _cut_edge(spec, k, i, centre, width, depth)
            seams.append([{"panel": k, "edge": i + 1}, {"panel": k, "edge": i + 2}])
        else:
            raise ValueError("放样只接受 split、vent 或 dart")
    return spec
