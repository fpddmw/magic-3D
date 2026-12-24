"""The mage's D-series fitting. Measured in the 781 pose, millimetres, forward +Y."""

from pathlib import Path
import sys
import numpy as np
from numpy import sin, cos, pi
import bpy

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent.parent / "workbench"))
from studio import fitting, cutting, tailoring as tailor, multires as mr
from studio.surface import MM
from studio.rig import write

LINEN = [0.75, 0.599, 0.421]
PEARL = [0.887, 0.755, 0.555]
WARM = [0.827, 0.672, 0.482]
BLUE = [0.137, 0.194, 0.268]
INK = [0.067, 0.089, 0.125]
EDGE = [0.575, 0.316, 0.084]
HIDE = [0.34, 0.196, 0.104]
LACE = [0.488, 0.313, 0.165]
ROOT = ["Hips"]
CHEST = ["Spine", "Spine1", "Spine2", "Hips", "LeftShoulder", "RightShoulder"]


def mix(a, b, f):
    return a + (b - a) * f


def sat(t):
    return np.minimum(1, np.maximum(t, 0))


def sm(a, b, x):
    t = sat((x - a) / (b - a))
    return t * t * (3 - 2 * t)


def col(*q):
    return np.stack(np.broadcast_arrays(*q), axis=-1)


def inter(t, rows):
    r = np.array(rows)
    return [np.interp(t, r[:, 0], x) for x in r.T[1:]]


def spline(t, rows):
    r = np.array(rows, dtype=float)
    tx = np.clip(t, r[0, 0], r[-1, 0])
    i = np.clip(np.searchsorted(r[:, 0], tx) - 1, 0, len(r) - 2)
    h = r[i + 1, 0] - r[i, 0]
    s = (tx - r[i, 0]) / h
    out = []
    for y in r.T[1:]:
        d = np.diff(y) / np.diff(r[:, 0])
        m = np.r_[d[0], np.where(d[1:] * d[:-1] > 0, 0.5 * (d[1:] + d[:-1]), 0), d[-1]]
        out.append(
            mix(y[i], y[i + 1], s * s * (3 - 2 * s))
            + s * (1 - s) * h * ((1 - s) * m[i] - s * m[i + 1])
        )
    return out


def unit(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-9)


class Sheet:
    """GarmentCode panel with cross-grain and warp samples for repeatable fold editing."""

    def __init__(self, label, top, base, height, nu, nv, design, flip=False, lock=True):
        self.key = label
        self.nu = nu
        self.nv = nv
        self.design = design
        self.flip = flip
        self.lock = lock
        self.poly = [
            [-base / 2, -height],
            [base / 2, -height],
            [top / 2, 0],
            [-top / 2, 0],
        ]

    braid = False

    def warp(self):
        t = np.arange(self.nv + 1) / self.nv
        if self.braid:
            t[-5:] = [0.965, 0.970, 0.982, 0.99, 1.0]
        return t

    def sample(self, pattern, offset, fold):
        n, m = self.nu, self.nv
        u, v = np.meshgrid(np.arange(n + 1) / n, self.warp())
        u, v = u.ravel(), v.ravel()
        xyz = self.design(u, v, fold)
        if fold is not None and not np.isfinite(xyz).all():
            raise ValueError(self.key)
        a, b, c, d = np.array(self.poly)
        flat = mix(mix(d, c, u[:, None]), mix(a, b, u[:, None]), v[:, None])
        ix = np.arange(len(u)).reshape(m + 1, n + 1) + offset
        for e, ids in zip(
            pattern["edges"], [ix[-1, :], ix[::-1, -1], ix[0, ::-1], ix[:, 0]]
        ):
            e.pop("xy", None)
            e.update(ids=ids.tolist(), count=len(ids) - 1, cut_mm=e["mm"])
        pattern["range"] = [offset, offset + len(u)]
        i = ix[:-1, :-1].ravel()
        faces = np.vstack([col(i, i + n + 1, i + 1), col(i + 1, i + n + 1, i + n + 2)])
        pins = (v == 0).astype(float) if self.lock else v * 0
        return flat, xyz, pins, faces[:, ::-1] if self.flip else faces


class Dress:
    def __init__(self, rig):
        self.rig = rig
        self.sc = rig.scene
        self.sc.frame_set(781)
        self.rig.set_view(2)
        bpy.context.view_layer.update()
        rig.guard()
        self.bones = {
            b.name: np.array(rig.arm.matrix_world @ b.head) * MM
            for b in rig.arm.pose.bones
        }

    def cut(
        self,
        name,
        sheets,
        stitches,
        bones,
        color,
        steps=6,
        collide=(),
        blend=0.12,
        weights=None,
        kind="cloth",
        layer=0,
    ):
        print("FITTING", name, flush=True)
        state = self.rig.state()
        if name in state["pattern"]:
            raise ValueError("Use the parent fitting: " + name)
        panels = {
            p.key: dict(
                vertices=p.poly,
                edges=[dict(endpoints=[i, (i + 1) % 4]) for i in range(4)],
                translation=[0, 0, 0],
                rotation=[0, 0, 0],
            )
            for p in sheets
        }

        def end(e):
            return dict(panel=sheets[e[0]].key, edge=e[1])

        spec = dict(
            properties=dict(
                curvature_coords="relative",
                units_in_meter=1000,
                normalize_panel_translation=False,
                normalized_edge_loops=True,
            ),
            pattern=dict(
                panels=panels, stitches=[[end(a), end(b)] for a, b in stitches]
            ),
            studio=dict(
                step_mm=12,
                pins=[dict(panel=p.key, edge=2) for p in sheets if p.lock],
                binding=dict(bones=bones, smooth=4),
                tint=color,
                flip=[p.key for p in sheets if p.flip],
            ),
        )
        curves = cutting.boundaries(spec, 12)
        rows = []
        cursor = 0
        for p in sheets:
            p.braid = getattr(self, "border", False) and name in (
                "前襟",
                "侧襟",
                "右垂袖",
                "左垂袖",
            )
            r = p.sample(curves["panels"][p.key], cursor, layer)
            rows.append(r)
            cursor += len(r[0])
        flat, wrap, pin, tri = map(np.concatenate, zip(*rows))
        seams = [
            ij
            for pair in curves["seams"]
            for ij in cutting.lines(curves["panels"], pair)
        ]
        data = dict(
            flat=flat,
            wrap=wrap,
            pin=pin,
            faces=tri.astype("i"),
            seams=np.array(seams, dtype="i").reshape(-1, 2),
        )
        opts = dict(
            gap_mm=3,
            skin_mm=1.5,
            self_mm=2.2,
            bend=0.63,
            quality=5,
            tension=4.0,
            mass=0.18,
        )
        support = {k: state["pattern"][k]["signature"] for k in collide}
        measure = {}
        if steps:
            self.rig.set_view(1)
            colliders = (
                [self.rig.face]
                + [tailor.fabric(self.rig, k) for k in collide]
                + [
                    o
                    for o in self.sc.objects
                    if o.get("os_part") == "rod" and not o.hide_render
                ]
            )
            data["fitted"], measure = fitting.sew(self.sc, data, steps, colliders, opts)
            self.rig.set_view(2)
        else:
            data["fitted"] = wrap.copy()
        fitting.weld(data, True)
        rec = dict(
            spec=spec,
            curves=curves,
            body=tailor.source_key(state),
            frame=781,
            level=2,
            visible=True,
            support=support,
            folds=[],
            solve=dict(
                steps=steps,
                options=opts if steps else {},
                movement=measure,
                colliders=["skin", "rod", *collide] if steps else [],
                method=kind,
            ),
            drafting=dict(profiles=[[p.key, p.nu, p.nv] for p in sheets], drape=blend),
        )
        obj = fitting.make(self.rig, name, rec, data)
        if sheets[0].braid:
            from studio.native import material

            obj.data.materials.append(material("织金 · " + name, EDGE, 0.46))
            zones = np.zeros(len(tri), dtype="<i4")
            for p in sheets:
                start, stop = curves["panels"][p.key]["range"]
                section = (tri[:, 0] >= start) & (tri[:, 0] < stop)
                rows = (np.min(tri[section], axis=1) - start) // (p.nu + 1)
                zones[section] = np.isin(rows, [p.nv - 4, p.nv - 2])
            obj.data.polygons.foreach_set("material_index", zones)
            rec["drafting"]["braid"] = [0.965, 0.970, 0.982, 0.99]
        if weights:
            names, w = weights(data["xyz"], data)
            for g in list(obj.vertex_groups):
                if g.name != "OS.Pin":
                    obj.vertex_groups.remove(g)
            for mod in list(obj.modifiers):
                obj.modifiers.remove(mod)
            w = w / np.maximum(w.sum(axis=1, keepdims=True), 0.0001)
            fitting.bind(obj, self.rig, names, w)
            rec["bones"] = names
            data["weights"] = w
            rec["bind_error_mm"] = fitting.inverse(obj, data["xyz"])
            data["rest"] = mr.points(obj.data) * MM
        tailor.publish(self.rig, self.rig.state(), name, obj, rec, data)
        if steps:
            target = mix(fitting.average(wrap, data["mapping"]), data["xyz"], blend)
            self.shape(name, target, "复位经向与固定线")

            if getattr(self, "sculpt", False) and name in (
                "蓝裙",
                "前襟",
                "侧襟",
                "前披",
                "背披",
                "右垂袖",
                "左垂袖",
            ):
                self.revise(name, sheets, 0, 1, "主褶转折和窄褶回锋")

    def shape(self, name, target, label):
        obj = tailor.fabric(self.rig, name)
        rec = self.rig.state()["pattern"][name]
        data = tailor.data_for(self.rig, rec)
        old = mr.points(obj.data) * MM
        fitting.inverse(obj, target)
        delta = mr.points(obj.data) * MM - old
        write(obj.data.vertices, old)
        obj.data.update()
        if np.linalg.norm(delta * (1 - data["pins"])[:, None], axis=1).max() > 0.0001:
            tailor.alter(
                self.rig,
                self.rig.state(),
                dict(tool="tailor", piece=name, label=label),
                name,
                obj,
                manual=delta,
            )

    def revise(self, name, panels, old, new, label):
        rec = self.rig.state()["pattern"][name]
        data = tailor.data_for(self.rig, rec)

        def calc(layer):
            grids = []
            for p in panels:
                u, v = np.meshgrid(np.arange(p.nu + 1) / p.nu, p.warp())
                grids.append(p.design(u.ravel(), v.ravel(), layer))
            return fitting.average(np.vstack(grids), data["mapping"])

        curr = (
            mr.points(
                tailor.fabric(self.rig, name)
                .evaluated_get(bpy.context.evaluated_depsgraph_get())
                .data
            )
            * MM
        )
        self.shape(name, curr + calc(new) - calc(old), label)


def closed(i=0):
    return [((i, 1), (i, 3))]


def arm_axis(d, side, v):
    a, b, c = [d.bones[side + x] for x in ("Arm", "ForeArm", "Hand")]
    a = a + np.array([0, -3, 27])

    def limb(t):
        return (
            a
            + col(t, t, t) * (b - a)
            + col(
                *(
                    [
                        np.clip((t - 0.79) / 0.42, 0, 1) ** 2 * 0.21
                        + np.maximum(0, t - 1.21)
                    ]
                    * 3
                )
            )
            * (c - b - (b - a))
        )

    centre = limb(v)
    axis = unit(limb(v + 0.001) - limb(v - 0.001))
    north = unit(np.cross([1.0, 0, 0], axis))
    east = unit(np.cross(axis, north))
    return centre, east, north


def simple_sleeve(d, side):
    def sleeve(u, v, k):
        t = v * 2.07 - 0.11
        c, x, y = arm_axis(d, side, t)
        c[:, 0] += (8 if side == "Right" else -8) * (1 - sm(0.05, 0.39, t))
        a = u * 2 * pi - pi
        r = spline(
            t,
            [
                [-0.05, 25],
                [0.08, 58],
                [0.23, 61],
                [0.45, 54],
                [0.8, 46],
                [1, 56],
                [1.18, 47],
                [1.4, 41],
                [1.7, 32],
                [1.89, 30],
                [1.94, 29],
            ],
        )[0]
        r += inter(
            t,
            [
                [-0.11, 19],
                [0, 20],
                [0.18, 9],
                [0.39, 7],
                [0.66, 5],
                [0.92, 10],
                [1.1, 11],
                [1.38, 10],
                [1.75, 7],
                [1.96, 5],
            ],
        )[0]
        r += (
            1.65 * sin(59 * t + 2 * sin(a - 0.3) + 4 * sin(t * 9)) * sm(0.1, 0.65, t)
            + sm(1.85, 1.91, t) * 2
        )
        return c + x * (sin(a) * r)[:, None] + y * (cos(a) * r)[:, None]

    return [Sheet("inside", 352, 202, 489, 40, 62, sleeve)]


def torso(z):
    return spline(
        z,
        [
            [885, 45, -35, 190, 146],
            [950, 42, -20, 171, 129],
            [1010, 38, -5, 146, 111],
            [1060, 34, 0, 129, 93],
            [1095, 31, 0, 126, 93],
            [1160, 27, -6, 139, 105],
            [1228, 28, -9, 156, 143],
            [1270, 28, -20, 158, 133],
            [1320, 31, -37, 170, 114],
            [1350, 30, -48, 178, 98],
            [1376, 30, -54, 157, 80],
            [1410, 35, -60, 80, 69],
        ],
    )


def base_sheet(u, v, k):
    a = 2 * pi * (u - 0.5)
    z = mix(1394 - 10 * cos(a) - 6 * sin(a) - 2 * sin(a) ** 6, 948, v)
    x, y, rx, ry = torso(z)
    e = 1 - sm(0.0, 0.145, v)
    rx += 10 + 12 * sm(1290, 1364, z)
    ry += 12 + 9 * sm(1040, 945, z)
    rx = mix(rx, 102, e)
    ry = mix(ry, 84, e)
    y = mix(y, -62, e)
    fold = (3 * sin(12 * a - 3 * v) + 1.6 * sin(19 * a + 5 * v)) * (
        0.38 + sm(0, 0.9, v)
    )
    return col(x + sin(a) * (rx + fold), y + cos(a) * (ry + fold), z)


def boot_style(d, side):
    sign = -1 if side == "Right" else 1
    centre = d.bones[side + "Foot"]

    def last(a, z, lift=0):
        # Cross sections of heel, vamp and cuff. Front of the last follows the toe fan.
        rear, front, width = inter(
            z,
            [
                [-6, -52, 200, 46],
                [1, -57, 207, 50],
                [13, -56, 207, 50],
                [17, -54, 201, 48],
                [27, -55, 198, 48],
                [34, -55, 187, 46],
                [42, -54, 166, 45],
                [57, -51, 125, 40],
                [73, -49, 96, 38],
                [95, -47, 61, 37],
                [115, -45, 40, 36],
                [148, -44, 41, 39],
                [183, -48, 44, 43],
                [201, -48, 44, 43],
            ],
        )
        rear -= 8
        front += 6
        width += 5 + 4 * sm(79, 44, z)
        f = (cos(a) + 1) * 0.5
        y = mix(rear, front, f)
        width *= 1 - 0.196 * (1 - sm(0.03, 0.57, f)) * sm(110, 10, z)
        x = sign * (3 + y * 0.13) + width * np.sign(sin(a)) * np.abs(sin(a)) ** 0.52
        if np.isscalar(lift) and lift == 0:
            pass
        else:
            x += sin(a) * lift
            y += cos(a) * lift
        return col(centre[0] + x, centre[1] + y, z)

    def upper(u, v, k):
        a = (u - 0.5) * pi * 2
        z = mix(182 + 7 * cos(a - 0.3), 9, v)
        return last(
            a,
            z,
            1.7 * sin(41 * v + sin(2 * a)) * sm(45, 110, z) + sm(0.07, 0.02, v) * 3,
        )

    def sole(u, v, k):
        a = (u - 0.5) * pi * 2
        z = inter(v, [[0, 13], [0.14, 11], [0.34, 7], [0.54, 1], [0.69, -2], [1, -2]])[
            0
        ]
        p = last(a, z, 1.5 + 2 * sin(2 * pi * v))
        p[:, :2] = mix(
            p[:, :2],
            np.array([centre[0], centre[1] + 55]),
            sm(0.68, 1, v)[:, None] * 0.995,
        )
        return p

    def lace(u, v, k):
        a = 2 * pi * (u * 3.18 - 0.42)
        z = 161 - 72 * u - 16 * v + 11 * sin(a + 9 * u + 0.8)
        return last(a, z, 4.1 + 1.8 * sin(v * pi) + 1.2 * sin(4 * pi * v))

    return [
        Sheet("calf", 282, 561, 174, 66, 45, upper),
        Sheet("sole", 575, 450, 62, 66, 12, sole, lock=False),
        Sheet("ties", 900, 900, 18, 173, 6, lace, lock=False),
    ]


def boots(d):
    for side, cn in [("Right", "右"), ("Left", "左")]:
        sh = boot_style(d, side)

        def feet(x, data):
            leg, foot, toe = [side + k for k in ("Leg", "Foot", "ToeBase")]
            ball = sm(70, 160, x[:, 1] - d.bones[foot][1]) * 0.94
            calf = sm(63, 133, x[:, 2])
            return [leg, foot, toe], col(calf, 1 - calf - ball, ball).clip(0, 1)

        d.cut(
            cn + "短靴",
            sh,
            closed() + closed(1),
            [side + "Foot"],
            HIDE,
            0,
            weights=feet,
            kind="last",
        )
        obj = tailor.fabric(d.rig, cn + "短靴")
        from studio.native import material

        obj.data.materials.append(material("皮底", [0.15, 0.089, 0.049]))
        obj.data.materials.append(material("皮条", LACE))
        for f, a in zip(obj.data.polygons, obj.data.attributes["OS.Panel"].data):
            f.material_index = a.value


def inner(d):
    d.cut(
        "亚麻底衣",
        [Sheet("tunic", 564, 1056, 446, 82, 50, base_sheet)],
        closed(),
        CHEST,
        LINEN,
    )
    for side, cn in [("Right", "右"), ("Left", "左")]:
        d.cut(
            cn + "窄袖",
            simple_sleeve(d, side),
            closed(),
            [side + k for k in ["Arm", "ForeArm", "UpperRoll", "ForeRoll", "Shoulder"]],
            LINEN,
        )


def D01(d):
    boots(d)
    inner(d)


def lower(a, z, level=0):
    x, y, rx, ry = spline(
        z,
        [
            [60, 0, -15, 222, 215],
            [150, 0, -23, 212, 193],
            [340, 6, -15, 201, 183],
            [530, 15, -18, 195, 168],
            [720, 31, -20, 193, 158],
            [825, 41, -20, 191, 160],
            [887, 44, -32, 188, 161],
            [970, 40, -20, 190, 144],
            [1020, 37, -8, 164, 125],
            [1080, 33, -3, 147, 112],
            [1140, 31, -2, 147, 117],
        ],
    )
    return x, y, rx, ry


def fall(a, z, extra):
    x, y, rx, ry = lower(a, z)
    press = (
        sm(620, 740, z)
        * sm(1010, 888, z)
        * np.exp(-(((cos(a) - 0.38) / 0.43) ** 2))
        * sm(0.54, 0.87, sin(a))
    )
    return col(
        x + sin(a) * (rx + extra * (1 - 0.77 * press) - 14 * press),
        y + cos(a) * (ry + extra),
        z,
    )


def pleated(a, v, k):
    # Broad uneven gores and alternating cutbacks. Keep a quieter hip.
    ph = (
        a
        + 0.037 * sin(5 * a + 0.8)
        + 0.014 * sin(3 * a - 3 * v)
        + 0.029 * sin(a * 2) * sin(v * 4)
    )
    q = 22 * ph + 0.27 * sin(11 * ph + 2 * v)
    lip = cos(q) - 0.30 * cos(q * 2 - 0.4) + 0.15 * cos(q * 3 - 0.25)
    z = 1084 - v * (944 + 4 * cos(4 * a) + 3 * sin(7 * a) - 4 * lip + 5 * sin(a))
    wave = (
        lip * (5 + k * 3) + 6 * cos(9 * a + 0.9 - v * 0.9) + 3 * sin(6 * a + 2 * v)
    ) * sm(0.01, 0.74, v) + 2.7 * sin(28 * ph) * sm(0, 0.14, v)
    return fall(a, z, wave)


def blue_sheets():
    return [
        Sheet(
            label,
            458,
            886,
            950,
            100,
            73,
            lambda u, v, k, s=s: pleated(pi * (u + s), v, k),
        )
        for label, s in [("front", -0.5), ("back", 0.5)]
    ]


def D02(d):
    d.cut(
        "蓝裙",
        blue_sheets(),
        [((0, 1), (1, 3)), ((0, 3), (1, 1))],
        ROOT,
        BLUE,
        9,
        ["亚麻底衣"],
        0.26,
    )


def D02b(d):
    name = "亚麻底衣"
    o = tailor.fabric(d.rig, name)
    x = mr.points(o.evaluated_get(bpy.context.evaluated_depsgraph_get()).data) * MM
    t = sat((1148 - x[:, 2]) / 200)
    x[:, 2] += t * 108
    x[:, :2] = mix(x[:, :2], np.array([34.0, -4]), (0.30 * t)[:, None])
    d.shape(name, x, "底衣收至裙腰内")
    D02(d)


def belt_layers():
    def body(u, v, k):
        a = (u - 0.5) * pi * 2
        z = 1124 - 99 * v + 6 * sin(2 * a - 0.3) - 8 * sin(a + 0.8) * (v - 0.2)
        r = (
            5 * cos(v * 5 * pi + 0.96 * sin(a * 2 + 0.5))
            + 1.3 * sin(14 * a + 3 * v)
            + 2 * cos(v * 10 * pi)
        )
        return fall(a, z, 19 + r * 0.8)

    def turn(u, v, k):
        a = (u - 0.5) * pi * 2 + 0.27
        z = 1097 - 47 * v + 27 * sin(a - 0.62) + 7 * cos(2 * a + 0.1)
        r = 24 + 4 * sin(pi * v) - 1.8 * cos(5 * pi * v + sin(4 * a)) + 1.4 * sin(7 * a)
        return fall(a, z, r)

    def sweep(u, v, k):
        a = (u - 0.5) * pi * 2 - 0.61
        z = 1097 - 43 * v - 25 * sin(a + 0.23) - 3 * cos(a * 2)
        r = (
            31
            + 4 * sin(pi * v)
            + 2 * cos(4 * pi * v + sin(3 * a))
            + 1.5 * cos(13 * a + v)
        )
        return fall(a, z, r)

    return [
        Sheet("foundation", 851, 946, 104, 130, 18, body),
        Sheet("inside", 958, 950, 49, 130, 10, turn),
        Sheet("outside", 965, 950, 49, 130, 10, sweep),
    ]


def D03(d):
    name = "蓝裙"
    obj = tailor.fabric(d.rig, name)
    p = mr.points(obj.evaluated_get(bpy.context.evaluated_depsgraph_get()).data) * MM
    p[:, 1] -= 13 * sm(980, 1055, p[:, 2]) * sm(-35, -87, p[:, 1])
    d.shape(name, p, "后腰收口余量")
    d.cut(
        "束带",
        belt_layers(),
        closed() + closed(1) + closed(2),
        ROOT,
        INK,
        5,
        ["蓝裙"],
        0.056,
    )


def laps():
    # The opening is along the centre front. Split the back at a shared seam instead.
    def half(u, v, k, left):
        w = u if left else u - 1.0
        m = 1 - abs(w)
        a = 0.158 + 0.12 * (1 - v) + pi * w
        keys = (
            [[0, 494], [0.25, 337], [0.47, 222], [0.64, 282], [0.84, 189], [1, 247]]
            if left
            else [
                [-1, 247],
                [-0.89, 285],
                [-0.69, 315],
                [-0.48, 183],
                [-0.32, 248],
                [-0.14, 356],
                [0, 437],
            ]
        )
        end = spline(w, keys)[0]
        z = mix(1065 - 5 * sin(3 * a), end, v)
        a += (1 if left else -1) * m**2 * (
            0.209 * sm(730, 345, z) - 0.025 * sm(590, 979, z)
        ) - 0.11 * v * sin(pi * w)
        fold = a + 0.41 * v * m + 0.046 * sin(5 * a + v)
        scallop = (
            sin(12 * fold + 0.67)
            + 0.49 * cos(17 * fold + 0.42 * v)
            + 0.28 * sin(31 * fold)
        )
        z += scallop * v * 9 + v * 6 * sin(a * 7)
        r = mix(4, 26, sm(0, 0.58, v)) + scallop * (7 + k * 3) * sm(0, 0.57, v)
        r += 2 * cos(19 * a + 3 * v) * sm(0, 0.31, v)
        if not left:
            r += 5 * sm(0.8, 1.0, u) * sm(0, 0.22, v)
        return fall(a, z, r * (1 - 0.55 * sm(1004, 1049, z)))

    return [
        Sheet("wearer_R", 467, 870, 787, 76, 67, lambda u, v, k: half(u, v, k, False)),
        Sheet("wearer_L", 467, 870, 790, 76, 67, lambda u, v, k: half(u, v, k, True)),
    ]


def overpanels():
    def face(u, v, k):
        x = -4.04 + u * 4.895
        end = spline(
            x,
            [
                [-4.04, 935],
                [-3.5, 730],
                [-2.63, 502],
                [-2.14, 406],
                [-1.69, 368],
                [-1.22, 462],
                [-0.52, 576],
                [0.2, 761],
                [0.73, 976],
                [0.855, 1019],
            ],
        )[0]
        z = mix(1072, end, v)
        a = x + 0.28 * (1 - v) * sin(2 * x + 0.1) - 0.10 * v
        # Two long sweeps break into steeper troughs towards the free corner.
        s = 1.2 * x - 15.5 * v + 0.78 * sin(x * 1.7 + 1.6 * v)
        f = sin(s) + 0.33 * sin(2 * s + 0.7) + 0.41 * sin(9 * x - v * 3 + 0.7)
        z += v * (13 * f + 12 * cos(3 * x))
        extra = mix(9, 50, sm(1070, 777, z)) + sm(1055, 891, z) * (
            (6 + k * 3) * f + 4 * sin(3 * x - 3 * v)
        )
        # Pull the pleats to the left hip. The small turns die at the waist.
        length = sm(-3.85, -2.0, x) * sm(0.86, 0.33, x)
        q = 2 * pi * (3.35 * v + 0.55 * x + 0.14 * sin(2.5 * x + 6 * v))
        rib = sin(q) + 0.44 * sin(2 * q + 0.5) + 0.14 * sin(3 * q + 0.2)
        extra += (
            k
            * sm(0, 0.27, v)
            * (length * (9 * rib + 3 * cos(11 * x + 6 * v)) + 5 * cos(6 * x - 9 * v))
        )
        return fall(a, z, extra * (1 - 0.8 * sm(1004, 1049, z)))

    return [Sheet("overlap", 731, 1410, 681, 125, 58, face)]


def D04(d):
    d.cut("侧襟", laps(), [((0, 3), (1, 1))], ROOT, WARM, 6, ["蓝裙"], 0.102)
    d.cut("前襟", overpanels(), [], ROOT, PEARL, 5, ["侧襟"], 0.056)


def D04b(d):
    D02b(d)
    D03(d)
    D04(d)


def stole(back=False):
    def drape(u, v, k):
        h = u - 0.5
        fan = sin(pi * v)
        a = 0.748 - 2.13 * v + h * (0.33 + 1.58 * fan + 0.29 * v)
        z = 1347 - 287 * v - h * (40 + 109 * fan + 18 * v) + 4 * fan - 20 * v**5
        if back:
            z += 29 * cos(v * 3) + 6 - 27 * v**4
            a += 0.13 - 0.2 * v
        x, y, rx, ry = torso(z)
        # Turn two wide flutes and a narrow lip out of a single bias grain.
        q = 2 * pi * (3.42 * u + 0.12 * sin(v * 5 + u * 3) + 0.065 * sin(2 * pi * u))
        cord = sin(q) + 0.33 * cos(2 * q + 0.41) + 0.23 * sin(1.45 * q + 5 * v)
        depth = 28 + sm(0.06, 0.32, v) * (8 + k * 3) * cord + 4 * sin(18 * u + v * 4)
        depth += sm(1200, 1102, z) * 52 + 6 * sm(0.84, 1, u)
        depth += sm(1325, 1355, z) * 3
        depth -= sm(1080, 1019, z) * 9
        if back:
            depth += 7
        r = col(
            x + (rx + depth) * sin(a),
            y + (-1 if back else 1) * (ry + depth) * cos(a),
            z,
        )
        cap = col(
            151 + 32 * h, -106 if back else 70, 1383 - 35 * h if back else 1340 - 30 * h
        )
        return mix(cap, r, sm(-0.04, 0.196, v)[:, None])

    return [
        Sheet("bias_back" if back else "bias_front", 89, 174, 516, 50, 72, drape, back)
    ]


def pin_face(u, v, k):
    a = u * 2 * pi
    # A turned blank before the chasing pass.
    r, depth = inter(
        v, [[0, 23, 0], [0.16, 25, 3], [0.38, 25, 7], [0.5, 23, 9], [1, 0.15, 10]]
    )
    return col(151 + r * sin(a), 81 + depth - 4 * cos(a), 1340 + r * cos(a))


def D05(d):
    for key, b in [("前披", False), ("背披", True)]:
        d.cut(key, stole(b), [], CHEST, PEARL, 6, ["亚麻底衣", "束带"], 0.085)
    disc = Sheet("sun", 154, 42, 38, 56, 12, pin_face)
    if getattr(d, "border", False):
        disc = Sheet("sun", 160, 41, 39, 108, 36, chased_sun)
    d.cut("左肩扣", [disc], closed(), ["Spine2"], EDGE, 0, kind="metal")


def allowance(d):
    # Only the hanging lengths float off the now clothed torso.
    for ob in d.sc.objects:
        if (
            ob.type != "MESH"
            or not ob.name.startswith("Flow_")
            or ob.name == "Flow_Cap"
        ):
            continue
        p = mr.points(ob.data) * MM
        x, y, z = p.T
        front = sm(-14, 54, y)
        falloff = sm(1472, 1314, z)
        q = p.copy()
        q[:, 1] += falloff * mix(-68.0, 54.0, front)
        q[:, 0] -= 4 * falloff * front
        if np.max(abs(q - p)) < 0.01:
            continue
        ob.shape_key_add(name="R14b", from_mix=False)
        key = ob.shape_key_add(name="衣外余量", from_mix=False)
        key.data.foreach_set("co", np.ascontiguousarray(q / MM, np.float32).ravel())
        key.value = 1.0
        ob.data.update()
    bpy.context.view_layer.update()


def D05b(d):
    allowance(d)
    D05(d)


# Shoulder, crown, upper arm, elbow slit and falling corners, fitted on 05.
def patch(u, v, rows):
    spans = np.array([q[0] for q in rows])
    out = np.zeros((len(u), 3))
    for j in range(len(rows)):
        z = np.zeros(len(rows))
        z[j] = 1
        # Cardinal basis along the sleeve, smooth silhouette around its cut edge.
        from_i = np.clip(np.searchsorted(spans, v) - 1, 0, len(rows) - 2)
        t = (v - spans[from_i]) / (spans[from_i + 1] - spans[from_i])
        slope = np.gradient(z, spans)
        l = spans[from_i + 1] - spans[from_i]
        a = mix(z[from_i], z[from_i + 1], t * t * (3 - 2 * t)) + t * (1 - t) * l * (
            (1 - t) * slope[from_i] - t * slope[from_i + 1]
        )
        out += col(*spline(u, rows[j][1])) * a[:, None]
    return out


def mantle(right):
    # Coordinates are in the shared fitting, not camera facing.
    if right:
        rows = [
            (
                0,
                [
                    (0, -71, 38, 1360),
                    (0.22, -64, -6, 1392),
                    (0.48, -68, -63, 1405),
                    (0.73, -67, -120, 1387),
                    (1, -73, -152, 1356),
                ],
            ),
            (
                0.19,
                [
                    (0, -109, 49, 1325),
                    (0.23, -166, 21, 1352),
                    (0.47, -201, -54, 1350),
                    (0.76, -163, -146, 1356),
                    (1, -97, -159, 1307),
                ],
            ),
            (
                0.41,
                [
                    (0, -149, 57, 1230),
                    (0.21, -192, 16, 1247),
                    (0.49, -241, -69, 1210),
                    (0.78, -215, -171, 1211),
                    (1, -142, -197, 1175),
                ],
            ),
            (
                0.62,
                [
                    (0, -202, 50, 1169),
                    (0.24, -240, 27, 1133),
                    (0.43, -278, -34, 1084),
                    (0.62, -281, -134, 1020),
                    (0.79, -234, -203, 1042),
                    (1, -153, -195, 1048),
                ],
            ),
            (
                1,
                [
                    (0, -211, 52, 1156),
                    (0.12, -266, 55, 1050),
                    (0.26, -309, 76, 846),
                    (0.4, -316, 0, 938),
                    (0.55, -310, -78, 708),
                    (0.67, -274, -144, 789),
                    (0.84, -245, -230, 721),
                    (1, -121, -264, 922),
                ],
            ),
        ]
    else:
        rows = [
            (
                0,
                [
                    (0, 150, 65, 1347),
                    (0.24, 141, 18, 1380),
                    (0.5, 135, -47, 1391),
                    (0.78, 132, -113, 1377),
                    (1, 130, -141, 1364),
                ],
            ),
            (
                0.18,
                [
                    (0, 162, 65, 1329),
                    (0.24, 213, 32, 1348),
                    (0.5, 250, -47, 1348),
                    (0.77, 213, -121, 1348),
                    (1, 163, -153, 1328),
                ],
            ),
            (
                0.4,
                [
                    (0, 175, 44, 1249),
                    (0.26, 254, 19, 1226),
                    (0.49, 289, -62, 1229),
                    (0.72, 244, -142, 1234),
                    (1, 156, -180, 1193),
                ],
            ),
            (
                0.67,
                [
                    (0, 202, 43, 1104),
                    (0.2, 272, 14, 1084),
                    (0.46, 310, -46, 1072),
                    (0.78, 269, -148, 1032),
                    (1, 192, -169, 1036),
                ],
            ),
            (
                1,
                [
                    (0, 211, 72, 913),
                    (0.16, 263, 57, 955),
                    (0.26, 298, 28, 939),
                    (0.45, 330, -5, 766),
                    (0.54, 318, -43, 846),
                    (0.7, 315, -123, 653),
                    (0.84, 243, -200, 749),
                    (1, 147, -228, 854),
                ],
            ),
        ]

    def fall_sleeve(u, v, k):
        r = patch(u, v, rows)
        q = 2 * pi * (4.7 * u + 0.26 * sin(u * 5 + 4 * v) + 0.34 * v)
        c = (
            (6 + 3 * k + v * 6) * sin(q)
            + 2.6 * cos(2 * q + 0.5)
            + 3 * sin(7 * u + 11 * v)
        )
        c *= sm(0.015, 0.32, v)
        dr = col((-1 if right else 1) * sin(u * pi), cos(u * pi), 0.33 * sin(3 * u))
        return r + dr * c[:, None]

    return [Sheet("open", 216, 569, 570, 62, 74, fall_sleeve, right, True)]


def sleeve_weights(side):
    def weights(x, data):
        u, v = np.meshgrid(np.linspace(0, 1, 63), np.linspace(0, 1, 75))
        u, v = u.ravel(), v.ravel()
        opening = (1 - sm(0.04, 0.49, u)) * sm(0.31, 0.77, v)
        arm = sm(0.08, 0.47, v)
        wrist = 0.80 * opening
        shoulder = (1 - arm) * sm(0.0, 0.29, v) * 0.68
        return ["Spine2", side + "Shoulder", side + "Arm", side + "ForeArm"], col(
            1 - arm - shoulder, shoulder, arm * (1 - wrist), arm * wrist
        )

    return weights


def D06(d):
    for side, key in [("Right", "右垂袖"), ("Left", "左垂袖")]:
        d.cut(
            key,
            mantle(side == "Right"),
            [],
            [side + "Arm"],
            WARM,
            6,
            [key[0] + "窄袖", "前披", "背披"],
            0.079,
            weights=sleeve_weights(side),
        )


def D07(d):
    d.sculpt = True
    D04b(d)
    D05b(d)
    D06(d)


def D07b(d):
    # Estimate the outer radius of the worn support in a local polar window.
    from mathutils.kdtree import KDTree

    def surface(name):
        return (
            mr.points(
                tailor.fabric(d.rig, name)
                .evaluated_get(bpy.context.evaluated_depsgraph_get())
                .data
            )
            * MM
        )

    def polar(p):
        x, y, rx, ry = lower(0, p[:, 2])
        delta = p[:, :2] - col(x, y)
        uv = unit(delta)
        return (
            col(uv[:, 0] * 190, uv[:, 1] * 190, p[:, 2]),
            np.linalg.norm(delta, axis=1),
            uv,
        )

    q, dist, _ = polar(surface("侧襟"))
    tree = KDTree(len(q))
    for j, r in enumerate(q):
        tree.insert(r, j)
    tree.balance()
    p = surface("前襟")
    q, r, uv = polar(p)
    limit = np.array(
        [max(dist[j] - 0.32 * h for _, j, h in tree.find_n(row, 10)) for row in q]
    )
    ease = sm(1032, 975, p[:, 2])
    gap = limit + 12 - r
    push = 0.5 * (gap + np.sqrt(gap**2 + 49))
    p[:, :2] += uv * (ease * np.minimum(push, 33))[:, None]
    d.shape("前襟", p, "沿内层实测峰线调整斜襟")


def chased_sun(u, v, k):
    a = u * 2 * pi
    # Concentric shoulder setting, raised flutes and a rounded centre.
    r, z = inter(
        v,
        [
            [0, 21.7, 0],
            [0.09, 26, 4],
            [0.19, 27, 7],
            [0.25, 25, 11],
            [0.31, 23, 11.8],
            [0.35, 22, 10],
            [0.41, 21, 11],
            [0.48, 20, 12],
            [0.77, 10, 12.5],
            [0.80, 9, 14.5],
            [0.86, 8, 13],
            [0.94, 4, 15.5],
            [1, 0.05, 16],
        ],
    )
    z += (
        sm(0.45, 0.53, v)
        * sm(0.82, 0.73, v)
        * (1.2 * cos(16 * a + 4 * v) + 0.56 * cos(32 * a + 8 * v))
    )
    return col(151 + r * sin(a), 81 + z - 4 * cos(a), 1340 + r * cos(a))


def D08(d):
    d.border = True
    D07(d)
    D07b(d)


def D09g(d):
    def surface(name):
        o = tailor.fabric(d.rig, name)
        return (
            mr.points(o.evaluated_get(bpy.context.evaluated_depsgraph_get()).data) * MM
        )

    for side, sign in [("右", -1), ("左", 1)]:
        key = side + "垂袖"
        p = surface(key)
        u, v = np.meshgrid(np.linspace(0, 1, 63), np.linspace(0, 1, 75))
        # Cover the opening behind the deltoid as the upper arm swings back.
        overlap = (
            sm(0.64, 1.0, u.ravel())
            * sm(0, 0.13, v.ravel())
            * sm(0.58, 0.28, v.ravel())
        )
        p[:, 0] -= sign * overlap * 43.0
        p[:, 1] -= overlap * 19.0
        d.shape(key, p, "肩胛后侧掩量")
        key = side + "短靴"
        p = surface(key)
        foot = d.bones[("Left" if sign > 0 else "Right") + "Foot"]
        t = p[:, 1] - foot[1]
        edge = sm(13, 1, p[:, 2]) * sm(32, 84, t) * sm(199, 164, t)
        p[:, 2] -= edge * 4.0
        d.shape(key, p, "趾球滚动区的外底余厚")


def build(folder):
    """Recut the approved stack on a clean R14b. Save the fitted master separately."""
    from studio import form, files

    rig = form.FormRig(bpy.context.scene)
    if rig.state()["pattern"] or "OldSea_Locks" not in rig.scene.objects:
        raise ValueError("请从未制衣的 R14b 副本开始")
    folder.mkdir(parents=True, exist_ok=False)
    d = Dress(rig)
    D01(d)
    D08(d)
    D09g(d)
    rig.guard()
    rig.update({**rig.state(), "name": "女法师 · C2.5 重裁"})
    files.save_copy(rig, folder / "edit.blend")
    paper = folder / "papers"
    paper.mkdir()
    tailor.write(rig, paper)


if __name__ == "__main__":
    build(Path(sys.argv[sys.argv.index("--") + 1]).resolve())
