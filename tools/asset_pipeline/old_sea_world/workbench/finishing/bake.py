"""Bake only through the shared material domain. No nearest 3-D projection across a fold."""

import json
import struct

import cv2
import numpy as np
from scipy.ndimage import distance_transform_edt

from . import surface as api


def unit(a):
    return a / np.maximum(np.float32(1.0e-12), np.linalg.norm(a, axis=-1, keepdims=True))


def pack(path, items):
    """Each glTF node is independently removable. Coordinates are metres, +Y up."""
    gl = dict(
        asset=dict(version="2.0", generator="Old Sea · finishing"),
        scene=0,
        scenes=[dict(nodes=list(range(len(items))))],
        nodes=[],
        meshes=[],
        accessors=[],
        bufferViews=[],
    )
    buf = bytearray()

    def attribute(array, accessor, dtype=5126):
        idx = len(gl["accessors"])
        raw = np.ascontiguousarray(array).tobytes()
        gl["bufferViews"].append(dict(buffer=0, byteOffset=len(buf), byteLength=len(raw)))
        row = dict(bufferView=idx, componentType=dtype, count=len(array), type=accessor)
        if accessor == "VEC3":
            row.update(min=array.min(0).tolist(), max=array.max(0).tolist())
        gl["accessors"].append(row)
        buf.extend(raw)
        return idx

    def gltf(vector):
        q = vector[:, [0, 2, 1]]
        q[:, 2] *= -1
        return q

    for name, mesh in items:
        p, n, uv, st, tri, t = (mesh[k] for k in ("p", "n", "uv", "st", "tri", "t"))
        # Preserve the Mikk sign explicitly across engine tangent packing.
        domain = np.column_stack(((st[:, 0] + 1.0) * t[:, 3], st[:, 1])).astype("f")
        attrs = dict(
            POSITION=attribute(gltf(p), "VEC3"),
            NORMAL=attribute(gltf(n), "VEC3"),
            TANGENT=attribute(np.column_stack((gltf(t), t[:, 3])), "VEC4"),
            TEXCOORD_0=attribute(uv, "VEC2"),
            TEXCOORD_1=attribute(domain, "VEC2"),
        )
        gl["nodes"].append(dict(name=name, mesh=len(gl["meshes"])))
        gl["meshes"].append(
            dict(
                name=name,
                primitives=[dict(attributes=attrs, indices=attribute(tri.ravel(), "SCALAR", 5125))],
            )
        )
    gl["buffers"] = [dict(byteLength=len(buf))]
    meta = json.dumps(gl, separators=(",", ":"), ensure_ascii=False).encode()
    meta += b" " * (-len(meta) % 4)
    path.write_bytes(
        struct.pack("<4sIII4s", b"glTF", 2, 28 + len(buf) + len(meta), len(meta), b"JSON")
        + meta
        + struct.pack("<I4s", len(buf), b"BIN\0")
        + buf
    )


def layer(topo, frame, level, part):
    ids = np.ascontiguousarray(topo[level], "u4")
    st = topo["st"]
    uv = np.ascontiguousarray(
        frame[0] + st[:, :1] * (frame[1] - frame[0]) + st[:, 1:] * (frame[3] - frame[0]), "f"
    )
    t = api.mikk(topo["p"], topo["n"], uv, ids)
    # No averaging over tangent splits. The fast path covers a continuous chart.
    row = np.empty((len(st), 4), "f")
    row[ids.ravel()] = t
    if np.max(abs(row[ids.ravel()] - t)) < 1.0e-5:
        pick, remap = np.unique(ids.ravel(), return_inverse=True)
        tg = row[pick]
    else:
        code = np.column_stack((ids.ravel(), np.rint(t * 1.0e6))).astype("i8")
        _, sel, remap = np.unique(code, axis=0, return_index=True, return_inverse=True)
        pick = ids.ravel()[sel]
        tg = t[sel]
    if "grain_plane" in part:
        plane = part["grain_plane"]
        a, b = plane["axes"]
        if sorted([a, b]) not in [[0, 1], [0, 2], [1, 2]]:
            raise ValueError("笔触平面须指定两个不同轴")
        coords = topo["p"][:, [a, b]]
        st = (coords - coords.min(0)) / np.ptp(coords, axis=0)
    return dict(
        p=topo["p"][pick],
        n=topo["n"][pick],
        uv=uv[pick],
        st=st[pick],
        tri=remap.reshape(-1, 3).astype("u4"),
        t=tg,
        source=pick.astype("u4"),
    )


def interpolate(field, mesh, owner, weights):
    return np.einsum("ij,ijk->ik", weights, field[mesh["tri"][owner]])


def curvature(mesh):
    # Signed integral of edge slope. Only a reserve for paint, never a baked key light.
    tri = mesh["tri"]
    a = np.r_[tri.ravel(), np.roll(tri, 1, axis=1).ravel()]
    b = np.r_[a[len(a) // 2 :], a[: len(a) // 2]]
    slope = np.einsum("ij,ij->i", unit(mesh["p"][b] - mesh["p"][a]), mesh["n"][a])
    return (np.bincount(a, weights=slope) / np.maximum(1, np.bincount(a))).astype("f")[:, None]


def to_byte(plate):
    return np.rint(np.clip(plate, 0.0, 1.0) * 255.0).astype("u1")


def png(path, plate):
    # Data planes are linear. Keep all four channels even for opaque pixels.
    if not cv2.imwrite(str(path), to_byte(plate)[:, :, [2, 1, 0, 3]]):
        raise IOError(path)


def transfers(sets, size):
    # The same texel can never take its owner from another surface.
    off = np.cumsum([0] + [len(item[1]["p"]) for item in sets[:-1]])
    tri = np.concatenate([mesh["tri"] + np.uint32(offset) for (_, mesh), offset in zip(sets, off)])
    uv = np.concatenate([m["uv"] for _, m in sets])
    owner, w = api.lookup(tri, uv, size)
    masks = [len(m["tri"]) for _, m in sets]
    return owner, w, np.cumsum([0] + masks)


def plates(folder, sets, res, parts):
    maps = folder / "maps"
    maps.mkdir(exist_ok=True)
    stats = {}
    hi, hw, hi_idx = transfers(sets["hi"], res)
    cover = hi >= 0
    labels = np.zeros((*hi.shape, 4), "f")
    grow = distance_transform_edt(~cover, return_indices=True, return_distances=False)
    # Build one texture per display density. The source normal is never applied twice.
    for key in ("near", "far"):
        lo, lw, lo_idx = transfers(sets[key], res)
        normal = np.zeros((*hi.shape, 4), "f")
        valid = np.zeros(hi.shape, bool)
        stats[key] = []
        for j, (name, mesh) in enumerate(sets["hi"]):
            target = sets[key][j][1]
            cavity = curvature(mesh)
            y, x = np.nonzero((hi >= hi_idx[j]) & (hi < hi_idx[j + 1]))
            if len(y) < 16:
                raise ValueError(f"{name} 像素不足，需放大该材料域")
            good = (lo[y, x] >= lo_idx[j]) & (lo[y, x] < lo_idx[j + 1])
            if good.mean() < 0.997:
                raise ValueError(f"{name} 开口与源面对应不足，回看 UV")
            valid[y[good], x[good]] = True
            error = []
            for i in range(0, len(y), 131072):
                a, b = y[i : i + 131072], x[i : i + 131072]
                q = good[i : i + 131072]
                src = (mesh, hi[a, b] - hi_idx[j], hw[a, b])
                if key == "near":
                    slope = interpolate(cavity, *src)[:, 0]
                    st = interpolate(mesh["st"], *src)
                    # Retain an edge-distance band and a physically oriented paint coordinate.
                    edge = np.minimum(st, 1.0 - st) * parts[j]["mm"]
                    labels[a, b] = np.column_stack(
                        (
                            0.5 - slope * 4.0,
                            np.minimum(1.0, edge.min(1) * 0.33),
                            np.full(len(a), (j + 1) / 255.0),
                            np.ones(len(a)),
                        )
                    )
                dst = (target, lo[a[q], b[q]] - lo_idx[j], lw[a[q], b[q]])
                high = unit(interpolate(mesh["n"], *src)[q])
                low = unit(interpolate(target["n"], *dst))
                basis = interpolate(target["t"], *dst)

                def dot(u, v):
                    return np.einsum("ij,ij->i", u, v)

                tx = unit(basis[:, :3] - low * dot(basis[:, :3], low)[:, None])
                ty = np.cross(low, tx) * np.sign(basis[:, 3:])
                ts = np.column_stack((dot(high, tx), dot(high, ty), dot(high, low)))
                gap = np.linalg.norm(
                    interpolate(mesh["p"], *src)[q] - interpolate(target["p"], *dst), axis=1
                )
                error.append(gap)
                normal[a[q], b[q], :3] = ts * 0.5 + 0.5
                normal[a[q], b[q], 3] = 1.0
            gap = np.concatenate(error) * 1000.0
            stats[key].append(
                dict(
                    id=name,
                    pixels=len(y),
                    coverage=float(good.mean()),
                    p95_mm=float(np.percentile(gap, 95)),
                    max_mm=float(gap.max()),
                )
            )
        if not np.array_equal(valid, cover):
            dilation = distance_transform_edt(~valid, return_indices=True, return_distances=False)
        else:
            dilation = grow
        png(maps / (key + ".png"), normal[tuple(dilation)])
    png(maps / "reserve.png", labels[tuple(grow)])
    return dict(pixels=int(cover.sum()), **stats)


def generate(folder):
    spec = api.read(folder / "recipe.json")
    parts = spec["parts"]
    sizes = [np.array(p["mm"]) * p.get("density", 1.0) for p in parts]
    res = spec["size"]
    frames, extent = api.frame_uv(sizes, res, spec["padding"])
    # The packer estimates its own size. Guarantee the authored gutter after fitting.
    if extent > res * 1.05:
        new_pad = int(np.ceil(spec["padding"] * extent / res * 1.19))
        frames, extent = api.frame_uv(sizes, res, new_pad)
    levels = {name: [] for name in ("hi", "near", "far")}
    link = {}
    for part, frame in zip(parts, frames):
        name = part["id"]
        with np.load(folder / "forms" / (name + ".npz")) as f:
            topo = dict(f)
        for k in levels:
            mesh = layer(topo, frame, k, part)
            levels[k].append((name, mesh))
            link[name + "_" + k] = mesh["source"]
    np.savez_compressed(folder / "source_map.npz", **link)
    for k, group in levels.items():
        pack(folder / (k + ".glb"), group)
    data = plates(folder, levels, res, parts)
    data.update(frames=frames.tolist(), edge=extent, resolution=res)
    api.dump(folder / "bake.json", data)
    return data
