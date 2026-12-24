"""G03–05. Posed-space pressure, directed ridges and sub-cage hems. Preserve the solve."""

from draft import col, cores, g, np, smooth, drape, mr
from studio import cloth_exchange
from studio.rig import write


def fade(x, a, b):
    return smooth((x - a) / (b - a))


def hump(x, c, w):
    return g(x, c, w) - 0.26 * g(x, c + w * 1.17, w * 0.68)


def separation(v, k):
    # Distributed pressure between hip and heel of hand. Use a smooth
    # minimum to keep the side fold continuous at the two ends of the palm.
    p = v.copy()
    x, y, z = p.T
    hand = fade(z, 632, 773) * fade(z, 1090, 996)
    aim = np.interp(z, [725, 787, 875, 918, 965, 1040], [45, 45, 22, -12, -40, -51])
    boundary = (
        np.interp(z, [700, 794, 840, 910, 952, 1040], [211, 208, 216, 212, 201, 190])
        + ((y - aim) / 11) ** 2 * 0.54
    )
    clear = 16 if k == "blue" else 2.7
    x -= hand * fade(abs(y - aim), 142, 45) * np.logaddexp(0, (x - boundary + clear) / 7) * 7
    return p


def polar(v):
    x, y, z = v.T
    cx, cy, rx, ry = cores(z)
    a = np.arctan2((x - cx) / rx, (y - cy) / ry)
    n = col(np.sin(a), np.cos(a), z * 0.0)
    return a, z, n


def assembled(k, d):
    v = d["xyz"].copy()
    free = 1.0 - d["pins"]
    p = drape.fair(v, d["tri"], free * 0.46, 7 if k == "blue" else 17)
    x, y, z = p.T
    if k in ("blue", "fold", "lap"):
        a, h, n = polar(p)
        if k == "fold":
            # Reopen the compressed corner below the relaxed hand.
            z -= fade(z, 625, 354) * fade(x, 80, 268) * 79
            x -= fade(x, 215, 315) * 47
            y -= fade(x, 190, 270) * fade(z, 593, 306) * 41
        if k == "lap":
            back = fade(y, -110, -210)
            z -= back * fade(z, 748, 334) * fade(x, -144, 45) * 90
            x += back * fade(z, 887, 456) * fade(x, -54, 93) * 96
            z -= fade(z, 720, 346) * fade(x, -75, -213) * 21
        if k == "lap":
            # Reclaim the balloon above the diagonal return. Ease decays before the knee.
            x, y, z = p.T
            draw = fade(z, 423, 801) * fade(z, 1063, 943)
            y -= draw * fade(y, 25, 157) * 54
            x += draw * fade(x, -26, -165) * 22
            y += fade(y, -97, -210) * fade(z, 300, 745) * fade(z, 1051, 914) * 19
        elif k == "fold":
            y += fade(y, -97, -210) * fade(z, 300, 745) * fade(z, 1051, 914) * 21
        if k != "blue":
            # Flatten and tuck the pressed waist only.
            amount = fade(z, 965, 1081)
            cx, cy, rx, ry = cores(z)
            x -= amount * (x - cx) * 0.06
            y -= amount * (y - cy) * 0.066
            p = separation(p, k)
        else:
            p = separation(p, k)
    if k == "wing":
        q = fade(z, 1110, 727)
        x -= q * 45
        y -= q * 79
        z -= q * (44 + 26 * fade(y, 0, -140))
        y += fade(y, -87, 11) * g(z, 1004, 131) * 23
    if k == "shawl":
        y -= fade(z, 1050, 1190) * 10
        x -= fade(z, 1177, 1320) * fade(x, -70, -125) * 31
    return p


def pleat(k, p, d):
    # Each line carries its own width, start, direction, valley and taper.
    v = p.copy()
    x, y, z = p.T
    h = np.zeros(len(v))
    if k in ("blue", "lap", "fold"):
        a, z, n = polar(p)
        if k == "blue":
            # Bottom box pleats in clusters. Keep broad, quiet flats between each pair.
            anchors = [
                -3.09,
                -2.71,
                -2.46,
                -2.04,
                -1.75,
                -1.41,
                -1.09,
                -0.88,
                -0.52,
                -0.27,
                0.048,
                0.43,
                0.68,
                0.92,
                1.32,
                1.64,
                1.93,
                2.18,
                2.55,
                2.8,
            ]
            for i, c in enumerate(anchors):
                sweep = a - c - 0.021 * np.sin(3.2 * c) * fade(z, 697, 133)
                delta = np.arctan2(np.sin(sweep), np.cos(sweep))
                w = [0.089, 0.107, 0.092, 0.072, 0.119][i % 5]
                h += (
                    hump(delta, 0.0, w)
                    * [12, 8, 13, 9, 11, 14][i % 6]
                    * fade(z, 928 - i % 4 * 75, 249 + i % 3 * 54)
                )
            v[:, 2] += (0.47 * h + 9 * np.sin(a * 3.2 + 0.34) + 4 * np.sin(a * 7)) * fade(
                z, 407, 173
            )
        else:
            arcs = []
            if k == "lap":
                a = np.where(a > 1.4, a - 2 * np.pi, a)
                arcs = [
                    (0.80, -1.69, 1065, 822, 50, 18, 32),
                    (0.71, -1.56, 1043, 733, 61, 31, 69),
                    (0.79, -2.03, 1026, 550, 54, 23, 83),
                    (0.51, -1.62, 948, 516, 30, 13, 42),
                    (0.52, -2.33, 830, 383, 71, 20, 64),
                    (0.22, -2.35, 644, 341, 43, 14, 36),
                    (-3.42, -1.51, 855, 531, 49, 14, 57),
                    (-3.43, -1.27, 1002, 760, 39, 13, 113),
                ]
            else:
                a = np.where(a < -0.79, a + 2 * np.pi, a)
                arcs = [
                    (0.55, 1.81, 1005, 724, 53, 16, 47),
                    (0.59, 1.62, 892, 482, 56, 24, 30),
                    (0.43, 1.67, 731, 391, 43, 16, 19),
                    (0.53, 1.48, 569, 296, 28, 12, 44),
                    (3.54, 1.72, 1052, 787, 62, 27, 45),
                    (3.47, 1.28, 937, 520, 55, 22, 96),
                    (3.61, 1.34, 753, 427, 65, 21, 48),
                    (3.51, 1.50, 635, 373, 34, 15, 39),
                ]
            for u, w, h0, h1, width, amp, sag in arcs:
                t = np.clip((a - u) / (w - u), 0, 1)
                line = (1 - t) * h0 + t * h1 - sag * np.sin(np.pi * t)
                h += 1.16 * amp * hump(z, line, width * 0.54) * fade(t, 0, 0.14) * fade(t, 1, 0.76)
            if k == "lap":
                # Narrow tucks die away on the wider plane between the two main folds.
                h += (
                    13
                    * hump(z, 867 + 152 * a + 60 * a**2, 21)
                    * fade(a, -1.08, -0.44)
                    * fade(a, 0.82, 0.54)
                )
                h += (
                    12
                    * hump(z, 744 + 152 * a + 53 * a**2, 17)
                    * fade(a, -1.36, -0.75)
                    * fade(a, 0.48, 0.26)
                )
                h += (
                    13
                    * hump(z, 756 - 118 * (a + 3.4) + 64 * (a + 3.4) ** 2, 28)
                    * fade(a, -2.12, -2.92)
                )
            else:
                h += 9 * hump(z, 1221 - 361 * a, 24) * fade(a, 0.68, 1.11) * fade(a, 2.3, 1.6)
            if k == "lap":
                for pitch, base, sag, w, amp in [
                    (1.1, 998, 135, 0.094, 12),
                    (0.87, 996, 61, 0.14, 17),
                    (0.62, 1001, 80, 0.065, 10),
                ]:
                    t = (base - z) / 343
                    h += (
                        amp
                        * hump(
                            a, 0.61 - t * pitch - 0.15 * np.sin(t * 2.6), w + 0.09 * t.clip(0, 1)
                        )
                        * fade(t, 0, 0.35)
                        * fade(t, 1, 0.61)
                    )
                h += 14 * hump(a, -2.89 - 0.23 * fade(z, 274, 782), 0.17) * fade(z, 1023, 703)
                h += 9 * hump(a, -2.47 - 0.32 * fade(z, 269, 825), 0.095) * fade(z, 895, 580)
            else:
                h += 12 * hump(a, 2.72 + 0.38 * fade(z, 340, 906), 0.14) * fade(z, 1015, 736)
                h += 9 * hump(a, 1.75 + 0.42 * fade(z, 320, 910), 0.10) * fade(z, 989, 602)
            h += 4 * fade(z, 1070, 957)
            v[:, 2] += h * 0.21
        v += n * h[:, None]
        v = separation(v, k)
    if k == "shawl":
        for intercept, slope, w, amp in [
            (1341, 0.26, 22, 13),
            (1284, 0.48, 42, 21),
            (1198, 0.59, 36, 22),
            (1143, 0.42, 24, 15),
        ]:
            line = intercept + slope * x + 0.00115 * x * x
            h += amp * hump(z, line, w) * fade(x, -143, -48) * fade(x, 173, 99)
        v[:, 1] -= h
        v[:, 2] -= 0.19 * h
    if k == "wing":
        for z0, m, w, amp in [
            (1260, 0.61, 39, 16),
            (1168, 0.93, 37, 19),
            (1080, 0.34, 32, 13),
            (1000, 0.45, 29, 12),
        ]:
            h += (
                amp
                * 0.61
                * hump(z, z0 + m * (y + 52) + 0.0015 * (y + 33) ** 2, w * 0.68)
                * fade(z, 853, 1055)
                * fade(z, 1380, 1311)
            )
        for line, w, amp in [(-147, 29, 16), (-61, 28, 19), (-11, 17, 12)]:
            h += amp * hump(y, line + 0.29 * (z - 1030), w) * fade(z, 1150, 957)
        h += 12 * hump(y, -65 + 0.1 * (z - 1050), 21) * fade(z, 884, 1112)
        h += 9 * hump(y, -22 + 0.17 * (z - 1240), 16) * fade(z, 921, 1233)
        v[:, 0] += h
    return v


def raise_edges(ob, d):
    mr.subdivide(ob, 2)
    with mr.evaluated(ob) as mesh:
        surface = mr.WorkingSurface(mesh)
        edge = mr.get(mesh.edges, "vertices", "<i4", 2)
        boundary = np.unique(edge[np.bincount(mr.get(mesh.loops, "edge_index", "<i4")) == 1])
        dist = surface.distance(boundary, 35)
        lift = (
            1.94 * g(dist, 4, 4)
            - 0.51 * g(dist, 10, 3.8)
            + 1.12 * g(dist, 16, 3.3)
            + 0.4 * g(dist, 23, 3)
        )
        target = surface.rest + surface.normals * lift[:, None]
    mr.reshape(ob, target)
    return cloth_exchange.sculpt_delta(ob, d["pins"], 0.55)


def leg_tree(r):
    from garment import mesh_at
    from mathutils.bvhtree import BVHTree

    m = mesh_at(r.face)
    m.calc_loop_triangles()
    ids = mr.get(m.loop_triangles, "vertices", "<i4", 3)
    names = [q.name for q in r.face.vertex_groups]
    body = np.array(
        [
            bool(v.groups)
            and names[max(v.groups, key=lambda a: a.weight).group]
            in ("Hips", "Spine", "Spine1", "RightUpLeg", "LeftUpLeg", "RightLeg", "LeftLeg")
            for v in m.vertices
        ]
    )
    return BVHTree.FromPolygons(mr.points(m) * 1000, ids[body[ids].all(1)], all_triangles=True)


def sculpt(r, base, items, out):
    from garment import support_tree, clearance

    legs = leg_tree(r)
    body = support_tree(r)
    for stage in ("S2", "S3", "S4"):
        for k, (name, rec, d, ob) in items.items():
            print(stage, k, flush=True)
            if stage == "S4":
                fine = raise_edges(ob, d)
                np.savez_compressed(out / (k + ".npz"), S2=d["S2"], S3=d["S3"], S4=d["S3"] + fine)
                continue
            if stage == "S2":
                v = assembled(k, d)
            else:
                v = pleat(k, d["S2"], d)
            v = drape.fair(v, d["tri"], (1 - d["pins"]) * 0.36, 2)
            v = press(k, v, items, stage, d)
            if k == "blue":
                u = clearance(legs, v, 8)
                v += fade(v[:, 2], 1001, 947)[:, None] * (u - v)
            elif k == "wing":
                amt = fade(v[:, 2], 1198, 1301)[:, None]
                v += amt * (clearance(body, v, 19) - v)
            elif k == "shawl":
                v = clearance(body, v, 11)
            d[stage] = v
            write(ob.data.vertices, v)
            ob.data.update()
        drape.save(out, stage)


def press(k, v, stock, stage, d):
    from draft import cover

    if k == "wing":
        x, y, z = v.T
        shoulder = fade(z, 1280, 1376)
        v[:, 1] += shoulder * 19
        v[:, 0] -= shoulder * 9
        return v
    if k not in ("blue", "lap", "fold"):
        return v
    if k != "blue":
        inner = ["blue"] if k == "fold" else ["blue", "fold"]
        prior = [stock[n][2][stage] for n in inner]
        v = cover(v, prior, 8)
        v = drape.fair(v, d["tri"], (1 - d["pins"]) * 0.47, 4)
        v = cover(v, prior, 6)
    # Compress the three seam allowances inside the wound belt.
    x, y, z = v.T
    a, _, _ = polar(v)
    cx, cy, rx, ry = cores(z)
    b = {"blue": 3, "fold": 8, "lap": 13}[k]
    tuck = fade(z, 920, 1021)
    x += tuck * (cx + (rx + b) * np.sin(a) - x)
    y += tuck * (cy + (ry + b) * np.cos(a) - y)
    return v
