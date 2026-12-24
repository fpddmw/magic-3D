"""Curved paper patterns for studio.pattern. Workbench distances are in mm."""

import json
import math
import subprocess
from html import escape
from pathlib import Path
from tempfile import TemporaryDirectory

import numpy as np
from mathutils import Vector
from mathutils.geometry import delaunay_2d_cdt

from .model import stable
from .rig import WORK
from .surface import bounded, reject_extra, triple, unit
from .transfer import ROOT


def boundaries(spec, step):
    python = WORK / "paper/bin/python"
    if not python.is_file():
        raise ValueError("未安装纸样环境。请先运行 studio.command paper-setup")
    with TemporaryDirectory() as temp:
        src = Path(temp) / "specification.json"
        dst = Path(temp) / "boundary.json"
        src.write_text(stable(spec))
        proc = subprocess.run(
            [
                str(python),
                "-I",
                str(ROOT / "paper.py"),
                str(src),
                "--out",
                str(dst),
                "--step",
                str(step),
            ],
            capture_output=True,
            text=True,
            check=False,
        )
        if proc.returncode or not dst.exists():
            raise ValueError(
                (proc.stderr.strip() or proc.stdout.strip() or "无法读取纸样").splitlines()[-1]
            )
        return json.loads(dst.read_text())


def surface(edges, step):
    """Constrain every authored seam sample. Preserve CDT's source indices, never weld by proximity."""
    loop = np.asarray([v for e in edges for v in e["xy"]], float)
    n = len(loop)
    if n < 3:
        raise ValueError("纸样点不足")
    area = 0.5 * np.sum(loop[:, 0] * np.roll(loop[:, 1], -1) - loop[:, 1] * np.roll(loop[:, 0], -1))
    if abs(area) < 1:
        raise ValueError("纸样面积过小")
    lo, hi = loop.min(0), loop.max(0)
    if np.prod((hi - lo) / step) > 600000:
        raise ValueError("单片顶点过多，请核对单位或增大网距")
    # Staggered interior samples. Leave space for boundary triangles, including along concave cuts.
    x, y = np.meshgrid(
        np.arange(lo[0], hi[0], step), np.arange(lo[1], hi[1], step * math.sqrt(0.75))
    )
    x[1::2] += step * 0.5
    grid = np.column_stack([x.ravel(), y.ravel()])
    inside = np.zeros(len(grid), bool)
    clear = np.ones(len(grid), bool)
    for a, b in zip(loop, np.roll(loop, -1, axis=0)):
        d = b - a
        if d @ d < 0.001:
            raise ValueError("相邻纸样点重叠")
        h = grid - a
        if d[1]:
            inside ^= ((grid[:, 1] > a[1]) != (grid[:, 1] > b[1])) & (
                h[:, 0] < h[:, 1] * d[0] / d[1]
            )
        p = h - np.clip(np.sum(h * d, axis=1) / (d @ d), 0, 1)[:, None] * d
        clear &= np.sum(p * p, axis=1) > (step * 0.595) ** 2
    xy = np.vstack([loop, grid[inside & clear]])
    vertices, _, tri, ids, _, _ = delaunay_2d_cdt(
        [Vector(v) for v in xy], [], [list(range(n))], 1, 1.0e-5, True
    )
    if len(vertices) != len(xy) or any(len(row) != 1 for row in ids):
        raise ValueError("裁片边界折返、交叉或有重合顶点")
    order = np.array(ids, dtype=int).ravel()
    faces = order[np.asarray(tri, int)]
    if len(faces) != 2 * len(xy) - n - 2 or not np.array_equal(
        np.unique(faces), np.arange(len(xy))
    ):
        raise ValueError("没有形成完整的单层裁片")
    a, b, c = xy[faces].transpose(1, 0, 2)
    areas = (b[:, 0] - a[:, 0]) * (c[:, 1] - a[:, 1]) - (b[:, 1] - a[:, 1]) * (c[:, 0] - a[:, 0])
    if np.min(areas) < 1.0e-5 or abs(areas.sum() - 2 * abs(area)) > 0.001:
        raise ValueError("展开时出现退化三角形或丢片")
    return xy, faces


def placement(xy, panel, wrap):
    if not wrap:
        return np.einsum("ij,kj->ik", xy, np.asarray(panel["axes"])) + panel["origin"]
    reject_extra(wrap, "center up out angles rows")
    center = triple(wrap["center"])
    up = unit(triple(wrap.get("up", [0, 0, 1])))
    side = unit(np.cross(triple(wrap.get("out", [0, 1, 0])), up))
    if np.linalg.norm(side) < 0.99:
        raise ValueError("包覆的朝向与轴线不能平行")
    normal = np.cross(up, side)
    start, end = np.radians(wrap["angles"])
    rows = np.asarray(wrap["rows"], float)
    if not (
        0 < end - start <= np.pi * 2
        and rows.ndim == 2
        and rows.shape[1] in (5, 7)
        and len(rows) >= 1
        and np.all(np.diff(rows[:, 0]) > 0)
        and np.all(rows[:, 1] < rows[:, 2])
        and np.all(rows[:, 3:5] > 0)
        and np.isfinite(rows).all()
    ):
        raise ValueError("包覆需要由低至高的 [高度, 左, 右, 横半径, 纵半径, 可选横移, 可选纵移]")
    u, v = xy.T
    data = [np.interp(v, rows[:, 0], values) for values in rows.T[1:]]
    a, b, rx, ry = data[:4]
    sx, sy = data[4:] or (0.0, 0.0)
    t = start + (end - start) * (u - a) / (b - a)
    return (
        center
        + np.outer(sx + rx * np.sin(t), side)
        + np.outer(sy + ry * np.cos(t), normal)
        + np.outer(v, up)
    )


def lines(mapping, pair):
    a, b = [mapping[name]["edges"][edge]["ids"] for name, edge in pair["ends"]]
    if len(a) != len(b):
        raise ValueError("缝边采样配对失败")
    return [(i, j) for i, j in zip(a, b[::-1] if pair["reverse"] else b) if i != j]


def pleat(xy, panel, wrap, folds):
    """Press a succession of folds before sewing. Distances are measured along
    the paper, not across the shortened, pressed edge. No post-solve warp."""
    if not folds:
        return placement(xy, panel, wrap)
    reject_extra(folds, "rows angles takeup press")
    rows = np.array(folds["rows"], float)
    knots = np.array(folds["angles"], float)
    if (
        rows.ndim != 2
        or rows.shape[1] != 4
        or not np.all(np.diff(rows[:, 0]) > 0)
        or not np.all(rows[:, 1] < rows[:, 2])
    ):
        raise ValueError("折量行需要高度、左右纸边、折角倍率")
    if (
        knots.ndim != 2
        or knots.shape[1] != 2
        or not np.all(np.diff(knots[:, 0]) > 0)
        or not 0 <= knots[0, 0] < knots[-1, 0] <= 1
        or not np.isfinite(knots).all()
    ):
        raise ValueError("折位和角度无效")
    x, y = xy.T
    left, right = [np.interp(y, rows[:, 0], v) for v in rows.T[1:3]]
    span = right - left
    u = (x - left) / span

    # Tabulate the section, including edge tangents, for a continuous range of intensities.
    def section(level):
        t = np.linspace(0, 1, 1025)
        a = np.radians(np.interp((t[1:] + t[:-1]) * 0.5, *knots.T)) * level
        X, Z = [np.r_[0, np.cumsum(d) / len(d)] for d in (np.cos(a), np.sin(a))]
        return (
            np.interp(u, t, X) - X[-1] * 0.5 + u - np.clip(u, 0, 1),
            np.interp(u, t, Z) - Z[-1] * np.clip(u, 0, 1),
            X[-1],
        )

    base = np.zeros_like(u)
    depth = base.copy()
    length = base.copy()
    for level in np.unique(rows[:, 3]):
        if level < 0 or np.max(np.abs(knots[:, 1])) * level > 140:
            raise ValueError("预折角超过安全范围")
        a, b, c = section(level)
        w = np.interp(y, rows[:, 0], (rows[:, 3] == level).astype(float))
        base += a * w
        depth += b * w
        length += c * w
    projected = base / length if wrap else base
    placed = placement(np.stack([(left + right) * 0.5 + span * projected, y], axis=1), panel, wrap)
    if wrap:
        up = unit(triple(wrap.get("up", [0, 0, 1])))
        v = placed - triple(wrap["center"])
        normal = unit(v - np.outer(np.einsum("ij,j->i", v, up), up))
    else:
        normal = unit(-np.cross(*np.array(panel["axes"]).T))
    return placed + (depth * span)[:, None] * normal


def sector(xy, cfg):
    """Conical layout for a flared panel. A curve of unit directions lays out the paper
    sector isometrically: |dP/dr|=1 and |dP/dtheta|=r. Vary fold depth, not edge length."""
    reject_extra(cfg, "apex centre sweep start tilt spread crest heading")
    p = xy - np.asarray(cfg["apex"], float)
    r = np.linalg.norm(p, axis=1)
    theta = np.arctan2(p[:, 0], -p[:, 1])
    sweep = np.radians(bounded(cfg["sweep"], 1, 359, "扇形圆心角"))
    if np.max(np.abs(theta)) > sweep / 2 + 0.002:
        raise ValueError("扇形裁片超出布幅")
    t = np.linspace(0, 1, 4097)
    az = np.radians(cfg.get("start", 0) + t * cfg.get("spread", 360))
    tilt = np.radians(bounded(cfg["tilt"], 1, 85, "垂角"))
    knots = np.array(cfg.get("crest", [[0, 0], [1, 0]]), float)
    if not np.all(np.diff(knots[:, 0]) > 0) or knots[0, 0] != 0 or knots[-1, 0] != 1:
        raise ValueError("预折沿扇面由 0 到 1 排列")
    i = np.minimum(np.searchsorted(knots[1:, 0], t), len(knots) - 2)
    u = (t - knots[i, 0]) / (knots[i + 1, 0] - knots[i, 0])
    profile = knots[i, 1] + u * u * (3 - 2 * u) * (knots[i + 1, 1] - knots[i, 1])
    lo, hi = 0.0, tilt * 0.78 / max(1e-5, np.max(np.abs(profile)))
    for _ in range(24):
        strength = (lo + hi) * 0.5
        v = tilt + strength * profile
        q = np.stack([np.sin(v) * np.sin(az), np.sin(v) * np.cos(az), -np.cos(v)], axis=1)
        arc = np.r_[0, np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))]
        if arc[-1] < sweep:
            lo = strength
        else:
            hi = strength
    if abs(arc[-1] - sweep) > 0.001:
        raise ValueError("裁片弧长与展开角、折量不符")
    direction = np.column_stack([np.interp(theta + sweep * 0.5, arc, d) for d in q.T])
    return triple(cfg["centre"]) + r[:, None] * unit(direction)


def cut(spec):
    cfg = spec.get("studio", {})
    reject_extra(cfg, "step_mm pins wrap sector pleats ease tint binding flip")
    step = bounded(cfg.get("step_mm", 16), 1, 200, "网距 mm")
    curves = boundaries(spec, step)
    panels = curves["panels"]
    for group in ("wrap", "ease", "pleats", "sector"):
        if set(cfg.get(group, {})) - set(panels):
            raise ValueError(f"{group} 指向不存在的裁片")
    if set(cfg.get("flip", [])) - set(panels):
        raise ValueError("翻面需要已有裁片")
    flat = []
    placed = []
    mounting = []
    tri = []
    base = 0
    for name, panel in panels.items():
        xy, faces = surface(panel["edges"], step)
        ease = np.broadcast_to(np.asarray(cfg.get("ease", {}).get(name, [1, 1]), float), (2,))
        if not ((ease >= 0.4) & (ease <= 3)).all():
            raise ValueError("松量倍率需在 0.4–3 之间")
        fan = cfg.get("sector", {}).get(name)
        if fan and any(name in cfg.get(k, {}) for k in ("wrap", "pleats")):
            raise ValueError("同一片只能选一种摆片方式")
        placed.append(
            sector(xy, fan)
            if fan
            else pleat(xy, panel, cfg.get("wrap", {}).get(name), cfg.get("pleats", {}).get(name))
        )
        # Bring the anchors together over time instead of compressing every triangle.
        ratio = bounded(cfg.get("pleats", {}).get(name, {}).get("takeup", 1), 0.4, 1.05, "支点跨度")
        if ratio != 1 and name in cfg.get("wrap", {}):
            raise ValueError("收拢只适用平置悬挂片")
        # Unstrained sheet first. At the end of gathering only the pins reach the folded pose.
        if ratio != 1:
            goal = placed[-1] + np.outer(xy[:, 1] * (ratio - 1), np.array(panel["axes"])[:, 1])
            initial = placement(xy, panel, None)
            placed[-1] = initial + (placed[-1] - initial) * bounded(
                cfg["pleats"][name].get("press", 0), 0, 1, "预折"
            )
            mounting.append(goal - placed[-1])
        else:
            mounting.append(np.zeros_like(placed[-1]))
        xy *= ease
        flat.append(xy)
        tri.append((faces[:, ::-1] if name in cfg.get("flip", []) else faces) + base)
        panel["range"] = [base, base + len(xy)]
        cursor = base
        for i, e in enumerate(panel["edges"]):
            end = cursor + e["count"]
            e["ids"] = [*range(cursor, end), end if i != len(panel["edges"]) - 1 else base]
            e.pop("xy")
            e["cut_mm"] = float(
                np.linalg.norm(np.diff(xy[np.asarray(e["ids"]) - base], axis=0), axis=1).sum()
            )
            cursor = end
        base += len(xy)
    pins = np.zeros(base)
    for p in cfg.get("pins", []):
        reject_extra(p, "panel edge interval value")
        try:
            edges = panels[p["panel"]]["edges"]
            if type(p["edge"]) != int or p["edge"] < 0:
                raise IndexError
            edge = edges[p["edge"]]
        except (KeyError, IndexError):
            raise ValueError("固定点所指的边不存在") from None
        a, b = p.get("interval", [0, 1])
        if not 0 <= a <= b <= 1:
            raise ValueError("别针范围在该边起点 0 到终点 1 之间")
        ids = np.asarray(edge["ids"])[round(a * edge["count"]) : round(b * edge["count"]) + 1]
        pins[ids] = np.maximum(pins[ids], bounded(p.get("value", 1), 0, 1, "固定权"))
    pairs = sorted({tuple(sorted(ab)) for s in curves["seams"] for ab in lines(panels, s)})
    faces = np.vstack(tri)
    border = {tuple(sorted(ab)) for f in faces.tolist() for ab in zip(f, f[1:] + f[:1])}
    if border.intersection(pairs):
        raise ValueError("缝合会压扁边界三角形。检查省道尖端或边的正反向")
    data = {
        "flat": np.vstack(flat),
        "wrap": np.vstack(placed),
        "faces": faces.astype("<i4"),
        "pin": pins,
        "seams": np.asarray(pairs, dtype="<i4").reshape(-1, 2),
    }
    if np.any(mounting_delta := np.vstack(mounting)):
        data["mounting"] = mounting_delta
    return data, curves


def diagram(records):
    """Matching labels at seam origins and half lengths. SVG user units equal millimetres."""
    body = []
    colours = ("#25796b", "#a85524", "#5662a0", "#ae5264", "#3a7595", "#887330")
    x = 28
    height = 0.0
    for name, rec, data in records:
        tag = {}
        for i, s in enumerate(rec["curves"]["seams"]):
            for j, (k, e) in enumerate(s["ends"]):
                tag[k, e] = (i, s["reverse"] and j == 1)
        pins, flat = data["pin"], data["flat"]
        for k, p in rec["curves"]["panels"].items():
            a, b = p["range"]
            lo = flat[a:b].min(0)
            hi = flat[a:b].max(0)
            w, h = hi - lo
            pos = (flat - [lo[0], hi[1]]) * [1, -1] + [x, 102]

            def points(ids, pos=pos):
                return " ".join(f"{xx:.3f},{yy:.3f}" for xx, yy in pos[ids])

            edges = p["edges"]
            label = escape(name + "  /  " + k)
            body.append(f'<text x="{x}" y="84" font-size="14" font-weight="bold">{label}</text>')
            body.append(
                '<polygon points="'
                + points([j for e in edges for j in e["ids"][:-1]])
                + '" fill="#ede9da"/>'
            )
            for i, e in enumerate(edges):
                ids = e["ids"]
                code = ""
                col = "#59666c"
                if (k, i) in tag:
                    seam, rev = tag[k, i]
                    if rev:
                        ids = ids[::-1]
                    code = "S" + str(seam + 1) + " · "
                    col = colours[seam % len(colours)]
                    xx, yy = pos[ids[0]]
                    body.append(f'<circle cx="{xx}" cy="{yy}" r="4.5" fill="{col}"/>')
                body.append(
                    f'<polyline fill="none" stroke="{col}" stroke-width="1.8" points="{points(ids)}"/>'
                )
                xx, yy = pos[ids[len(ids) // 2]]
                if e["cut_mm"] >= 32:
                    body.append(
                        f'<text x="{xx}" y="{yy + 3.2}" text-anchor="middle" font-size="10.2" '
                        f'fill="{col}" paint-order="stroke" stroke="#fffdf6" stroke-width="4.3">'
                        f"{code}E{i}  {e['cut_mm']:.1f}</text>"
                    )
            for i in np.flatnonzero(pins[a:b]) + a:
                xx, yy = pos[i]
                body.append(
                    f'<circle cx="{xx}" cy="{yy}" opacity="{0.35 + 0.65 * pins[i]}" '
                    f'r="2.7" fill="#b84d22" stroke="#fffef9" stroke-width=".8"/>'
                )
            for f in rec["folds"]:
                op = f["op"]
                if op.get("panel") == k and "path" in op:
                    line = (np.asarray(op["path"]) - [lo[0], hi[1]]) * [1, -1] + [x, 102]
                    body.append(
                        '<polyline stroke="#946621" stroke-width="2" fill="none" stroke-dasharray="4 4" points="'
                        + " ".join(f"{xx:.2f},{yy:.2f}" for xx, yy in line)
                        + '"/>'
                    )
            x += max(w, 155) + 72
            height = max(h, height)
    w = max(610, x - 28)
    h = height + 147
    return f"""<svg xmlns="http://www.w3.org/2000/svg" width="{w}mm" height="{h}mm" viewBox="0 0 {w} {h}">
<rect width="100%" height="100%" fill="#fbfaf5"/>
<g font-family="PingFang SC, sans-serif" fill="#20333b">
<text x="28" y="29" font-weight="bold" font-size="16">旧海之下   /   展开纸样</text>
<text x="28" y="51" font-size="10">片组内同 S 号缝合  ·  彩色端点对齐  ·  E 为边号与长度 mm  ·  朱点为别针  ·  虚线为收褶方向</text>
<path d="M{w - 132} 28v6h100v-6" stroke="#20333b" stroke-width="1.4" fill="none"/>
<text x="{w - 82}" y="23" font-size="10" text-anchor="middle">100 mm</text>
{"".join(body)}
</g></svg>"""
