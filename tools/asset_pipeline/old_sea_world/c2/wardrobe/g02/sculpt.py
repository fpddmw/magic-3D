"""Studio layers for the clasp gathers and the unsupported sleeve edge."""

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from garment import (
    SimpleNamespace,
    clearance,
    drape,
    dump,
    files,
    fitting,
    mr,
    np,
    rows,
    source,
    start,
    support_tree,
    tailoring,
)
from studio import cloth_exchange
from studio.rig import write


def strokes(panel, cfg, i):
    y, u = rows(panel, cfg, i)

    def stroke(label, width, height, points, pinch=0.09, valley=0.235):
        xy = []
        for f, q in points:
            v = q * y[-1]
            a, b = [np.interp(v, y, l) for l in u.T]
            xy.append([a + (b - a) * f, v])
        return dict(
            name=label,
            panel=panel["label"],
            path=xy,
            width=width,
            height=height,
            curved=True,
            pinch=pinch,
            valley=valley,
            taper=0.15,
            smooth=2,
        )

    if not i:
        return [
            stroke(
                "扣向锁边",
                19,
                6,
                [(0.8, 0.05), (0.826, 0.32), (0.897, 0.54), (0.899, 0.85), (0.85, 1.0)],
            ),
            stroke("上沿反折", 19, 6, [(0.02, 0.29), (0.035, 0.52), (0.041, 0.79), (0.065, 0.97)]),
            stroke(
                "扣下第一道",
                27,
                15,
                [(0.05, 0.33), (0.135, 0.5), (0.156, 0.65), (0.20, 0.84), (0.18, 1)],
            ),
            stroke(
                "中段宽褶",
                49,
                21,
                [
                    (0.045, 0.06),
                    (0.226, 0.26),
                    (0.30, 0.49),
                    (0.39, 0.69),
                    (0.47, 0.91),
                    (0.46, 0.998),
                ],
                0.09,
                0.12,
            ),
            stroke(
                "下沿斜收",
                37,
                17,
                [(0.46, 0), (0.635, 0.22), (0.724, 0.44), (0.79, 0.64), (0.797, 0.86), (0.74, 1.0)],
            ),
            stroke("腰侧折回", 27, 9, [(0.25, 0.01), (0.52, 0.09), (0.64, 0.23), (0.635, 0.35)]),
            stroke(
                "扣下侧谷",
                25,
                -9,
                [(0.51, 0.585), (0.582, 0.74), (0.615, 0.83), (0.61, 0.987)],
                0.09,
                0.12,
            ),
            stroke(
                "上沿入扣",
                25,
                12,
                [(0.166, 0.57), (0.20, 0.736), (0.196, 0.86), (0.153, 0.998)],
                0.12,
                0.26,
            ),
            stroke(
                "扣下中棱",
                26,
                9,
                [(0.379, 0.715), (0.439, 0.81), (0.477, 0.924), (0.456, 1.0)],
                0.17,
                0.19,
            ),
            stroke(
                "近扣折根", 21, 12, [(0.785, 0.687), (0.767, 0.832), (0.749, 0.95), (0.77, 0.996)]
            ),
            stroke(
                "上沿暗褶", 21, -8, [(0.264, 0.596), (0.303, 0.711), (0.312, 0.882), (0.31, 0.974)]
            ),
            stroke(
                "内缘窄卷",
                24,
                6,
                [(0.945, 0.08), (0.965, 0.31), (0.961, 0.58), (0.927, 0.8), (0.917, 0.94)],
            ),
        ]
    return [
        stroke(
            "下角抽褶",
            32,
            12,
            [(0.54, 0.01), (0.39, 0.181), (0.365, 0.298), (0.47, 0.419), (0.714, 0.545)],
        ),
        stroke("肩缝收折", 26, 10, [(0.25, 0.81), (0.34, 0.902), (0.205, 0.993)]),
        stroke("后缘卷", 28, 7, [(0.05, 0.04), (0.04, 0.44), (0.06, 0.64), (0.07, 0.9)]),
        stroke(
            "袖山至外肘",
            45,
            20,
            [(0.018, 0.52), (0.325, 0.62), (0.53, 0.73), (0.681, 0.88), (0.722, 1.0)],
        ),
        stroke("肩后长褶", 40, 19, [(0.04, 0.68), (0.263, 0.78), (0.412, 0.885), (0.389, 0.995)]),
        stroke(
            "下垂折根",
            41,
            18,
            [(0.13, 0.07), (0.254, 0.25), (0.38, 0.418), (0.657, 0.566), (0.94, 0.652)],
        ),
        stroke(
            "肘下回褶",
            54,
            21,
            [(0.55, 0.011), (0.654, 0.25), (0.682, 0.41), (0.881, 0.53), (0.994, 0.58)],
        ),
        stroke("内袢上折", 34, 14, [(0.45, 0.546), (0.724, 0.617), (0.961, 0.722), (0.974, 0.824)]),
        stroke(
            "肘弯折回",
            32,
            -11,
            [(0.346, 0.478), (0.523, 0.58), (0.648, 0.617), (0.782, 0.64)],
            0.09,
            0.145,
        ),
        stroke("前边反卷", 26, 6, [(0.817, 0.04), (0.943, 0.15), (0.941, 0.33), (0.945, 0.524)]),
    ]


def assemble(r, src, dest, variant):
    dest.mkdir(parents=True, exist_ok=False)
    design = files.load_recipe(src / "cut.json")
    records = source(src, design)
    cfg = design["variants"][variant]
    pieces = {}
    for i, (name, rec, d) in enumerate(records):
        rec["spec"]["studio"]["binding"] = {}
        ob = fitting.make(SimpleNamespace(scene=r.scene, arm=None), name, rec, d)
        pieces[name] = ob
    from supports import comb, fittings

    fittings(r)
    comb(r)
    tree = support_tree(r)
    for phase in ["S2", "S3", "S4"]:
        for i, (name, rec, d) in enumerate(records):
            obj = pieces[name]
            obj.name = phase + "." + name

            def set_xyz(x, ob=obj):
                write(ob.data.vertices, x)
                ob.data.update()

            panel = design["panels"][i]
            if phase == "S2":
                v = d["xyz"].copy()
                for step in range(4):
                    v = drape.fair(v, d["tri"], (1 - d["pins"]) * 0.48, 7 if i == 0 else 9)
                    v = clearance(tree, v, 7.5)
                t = d["flat"][:, 1] / d["flat"][:, 1].max()
                yy, uu = rows(panel, cfg, i)
                a, b = [np.interp(d["flat"][:, 1], yy, l) for l in uu.T]
                f = (d["flat"][:, 0] - a) / (b - a)
                if i:
                    # Open the long corner below the elbow. Shift the unsupported edge only.
                    t = d["flat"][:, 1] / d["flat"][:, 1].max()
                    k = np.clip(1.0 - t / 0.50, 0, 1)
                    v[:, 2] -= 42 * k**2
                    v[:, 0] -= 14 * k
                    v[:, 1] -= 65 * k**2
                    v[:, 2] += k * (f - 0.55) * 74
                    v[:, 0] -= k * 16
                    v[:, 1] += 20 * (f - 0.5) * np.sin(t * np.pi)
                    # Fold over the front of the bicep. The elbow eyelet stays fixed.
                    cap = (
                        np.exp(-(((t - 0.791) / 0.125) ** 2))
                        * np.clip((f - 0.60) / 0.4, 0, 1) ** 1.3
                    )
                    v[:, 0] += 32 * cap
                    v[:, 1] += 19 * cap
                    v = clearance(tree, v, 7.5)
                else:
                    # Take in the lower hem where it turns under the short side keeper.
                    turn = np.sin(np.minimum(1, t / 0.555) * np.pi) * np.clip(
                        (f - 0.22) / 0.78, 0, 1
                    )
                    v[:, 1] -= turn * np.maximum(0, v[:, 1] - 95) * 0.84
                    v[:, 2] += turn * 8
                    v = clearance(tree, v, 8.0)
                set_xyz(v)
                d["silhouette"] = v
            elif phase == "S3":
                v = d["silhouette"]
                ops = strokes(panel, cfg, i)
                for j, op in enumerate(ops):
                    f = tailoring.crease(obj, rec, d, op)
                    d["stroke" + str(j)] = f * (1.0 - d["pins"])[:, None]
                    rec["folds"].append(dict(op=op, weight=1))
                v = v + sum(d["stroke" + str(j)] for j in range(len(ops)))
                v = clearance(tree, drape.fair(v, d["tri"], (1 - d["pins"]) * 0.42, 2), 7.5)
                d["ridge"] = v
                set_xyz(v)
            else:
                # Sculpt in posed space. The divided grid stays in a separate source scene.
                mr.subdivide(obj, 2)
                with mr.evaluated(obj) as mesh:
                    grid = mr.WorkingSurface(mesh)
                    coords = grid.rest
                    cnt = np.bincount(mr.get(mesh.loops, "edge_index", "<i4"))
                    boundary = np.unique(mr.get(mesh.edges, "vertices", "<i4", 2)[cnt == 1])
                    dist = grid.distance(boundary, 24.0)
                    lift = 1.45 * np.exp(-(((dist - 2.0) / 3.8) ** 2)) - 0.63 * np.exp(
                        -(((dist - 7.0) / 2.45) ** 2)
                    )
                    lift += 0.49 * np.exp(-(((dist - 11.0) / 1.9) ** 2))
                    for index, layer in enumerate(rec["folds"]):
                        op = layer["op"]
                        control = []
                        for q in op["path"]:
                            index0 = np.argmin(np.linalg.norm(d["flat"] - q, axis=1))
                            control.append(d["ridge"][index0])
                        if index in [1, 2, 3, 4, 5]:
                            lift += tailoring.stroke(
                                coords,
                                dict(
                                    path=control,
                                    width=op["width"] * 0.51,
                                    height=1.98,
                                    curved=True,
                                    pinch=0,
                                    taper=0.21,
                                ),
                            )[0]
                    target = coords + lift[:, None] * grid.normals
                mr.reshape(obj, target)
                delta = cloth_exchange.sculpt_delta(obj, d["pins"], 0.85)
                d["finish"] = d["ridge"] + delta
                np.savez_compressed(
                    dest / f"{i}.npz",
                    **{
                        key: v
                        for key, v in d.items()
                        if key in ("silhouette", "ridge", "finish") or key.startswith("stroke")
                    },
                )
                dump(dest / f"{i}.json", rec["folds"])
        drape.save(dest, phase)
    (dest / "strokes.svg").write_text(
        __import__("studio.cutting", fromlist=["diagram"]).diagram(records)
    )


if __name__ == "__main__":
    src, dest, variant = sys.argv[sys.argv.index("--") + 1 :]
    assemble(start(), Path(src), Path(dest), variant)
