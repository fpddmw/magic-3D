"""Map surface displacements to a fixed cage. Blender supplies the triangle BVH."""

import json
from pathlib import Path

import numpy as np
from mathutils.bvhtree import BVHTree

from sources import target as read_target

from .surface import bounded, fade, hash_array

ROOT = Path(__file__).resolve().parents[1]


def read_pairs(path, library, mesh):
    doc = json.loads(Path(path).read_text())
    if doc["format"] != "mesh_expression_retargeter_mapping" or doc["version"] != 1:
        raise ValueError("Expected Mesh Expression Retargeter mapping v1")
    src = doc["source"]
    if (
        src["vertex_count"] != library.meta["source_vertices"]
        or src["polygon_count"] != library.meta["source_polygons"]
        or doc["target"]["vertex_count"] != mesh.n
        or doc["target"]["polygon_count"] != len(mesh.faces)
    ):
        raise ValueError("Landmark map and mesh counts differ")
    pairs = doc["pairs"]
    s = [p["source_vertex"] for p in pairs]
    t = [p["target_vertex"] for p in pairs]
    if (
        len(s) < 4
        or any(type(i) != int for i in s + t)
        or min(t) < 0
        or max(t) >= mesh.n
        or len(set(s)) != len(s)
        or len(set(t)) != len(s)
    ):
        raise ValueError("Expected distinct, valid landmark pairs")
    try:
        return np.array([library.local[i] for i in s]), np.array(t)
    except KeyError as err:
        raise ValueError(f"Source point {err} outside the retained MPFB head") from err


def warp(points, source, dest, stiffness=0.004):
    """3D polyharmonic interpolation with affine tail, fitted to landmark offsets."""
    origin = source.mean(axis=0)
    scale = np.sqrt(np.mean((source - origin) ** 2))
    a = (source - origin) / scale

    def basis(p):
        phi = -np.linalg.norm(p[:, None, :] - a[None, :, :], axis=2)
        return np.column_stack([phi, np.ones(len(p)), p])

    h = basis(a)
    n = len(a)
    if np.linalg.matrix_rank(h[:, n:]) < 4:
        raise ValueError("Need noncoplanar landmarks")
    matrix = np.zeros((n + 4, n + 4))
    matrix[:n] = h
    matrix[:n, :n] += stiffness * np.eye(n)
    matrix[n:, :n] = h[:, n:].T
    coeff = np.linalg.solve(matrix, np.vstack([dest - source, np.zeros((4, 3))]))
    result = points + np.einsum("ij,jk->ik", basis((points - origin) / scale), coeff)
    if not np.isfinite(result).all():
        raise ValueError("Non-finite fitted landmark map")
    return result


class Binding:
    """Continuous triangle coordinates for a source surface at rest."""

    def __init__(self, vertices, faces, points, max_distance=1.0e6):
        if len(faces) == 0:
            raise ValueError("No source faces in transfer region")
        tris = (
            faces
            if faces.shape[1] == 3
            else np.concatenate([faces[:, [0, 1, 2]], faces[:, [0, 2, 3]]])
        )
        tree = BVHTree.FromPolygons(vertices.tolist(), tris.tolist(), all_triangles=True)
        hit = [tree.find_nearest(p) for p in points.tolist()]
        if any(i[0] is None for i in hit):
            raise ValueError("No valid closest triangle")
        near = np.array([tuple(h[0]) for h in hit])
        self.ids = tris[[h[2] for h in hit]]
        self.gap = np.linalg.norm(near - points, axis=1)
        a, b, c = vertices[self.ids].transpose(1, 0, 2)
        e, f, g = b - a, c - a, near - a
        dot = lambda u, v: np.einsum("ij,ij->i", u, v)
        aa, bb, cc, dd, ee = dot(e, e), dot(e, f), dot(f, f), dot(e, g), dot(f, g)
        det = np.maximum(aa * cc - bb * bb, 1.0e-15)
        u = (dd * cc - bb * ee) / det
        v = (ee * aa - bb * dd) / det
        w = np.clip(np.column_stack([1.0 - u - v, u, v]), 0.0, 1.0)
        self.weights = w / w.sum(axis=1, keepdims=True)
        self.weights *= fade((max_distance - self.gap) / (0.42 * max_distance))[:, None]

    def project(self, values):
        return np.einsum("ij,ijk->ik", self.weights, values[self.ids])


class Library:
    def __init__(self, root=ROOT / "library"):
        self.meta = json.loads((root / "sources.json").read_text())
        with np.load(root / "head.npz", allow_pickle=False) as z:
            self.data = dict(z)
        if self.meta["arrays"] != {k: hash_array(v) for k, v in self.data.items()}:
            raise ValueError("Corrupt shape library or manifest mismatch")
        self.local = {int(raw): i for i, raw in enumerate(self.data["ids"])}
        self.names = {k: i for i, k in enumerate(self.meta["names"])}
        self.channels = {**self.meta["humans"], **self.meta["extra"]}
        self.rest = self.data["rest"].astype(float)

    def external(self, file):
        ids, data = read_target(Path(file).read_bytes())
        if np.any(ids >= self.meta["source_vertices"]):
            raise ValueError("Out-of-range MPFB target")
        d = np.zeros_like(self.rest)
        for i, v in zip(ids, data):
            if int(i) in self.local:
                d[self.local[int(i)]] = v
        return d

    def delta(self, key, sign=1):
        a = self.data
        if key.startswith("raw:"):
            if sign < 0:
                raise ValueError(
                    "Raw targets have a single endpoint. Reverse with negative layer weight."
                )
            if key[4:] not in self.names:
                raise ValueError("Unknown raw target: " + key)
            names = [key[4:]]
        elif key in self.channels:
            names = self.channels[key][int(sign < 0)]
        else:
            raise ValueError("Unknown control: " + key)
        if not names:
            raise ValueError("No negative endpoint for " + key)
        result = np.zeros_like(self.rest)
        for name in names:
            k = self.names[name]
            s = slice(*a["starts"][k : k + 2])
            result[a["index"][s]] += a["delta"][s]
        return result


class Transfer:
    def __init__(self, library, surface, path, partitions):
        self.library, self.surface = library, surface
        a, b = read_pairs(path, library, surface)
        self.fitted = warp(library.rest, library.rest[a], surface.rest[b])
        self.residuals = np.linalg.norm(self.fitted[a] - surface.rest[b], axis=1)
        self.map = Binding(self.fitted, library.data["quads"], surface.rest, 24.0)
        self.parts = []
        for spec in partitions:
            selection = surface.mask(spec["to"])
            idx = np.flatnonzero(selection > 0.0)
            low, high = spec["from"]
            xyz = library.rest.copy()
            xyz[:, 0] = abs(xyz[:, 0])
            ok = np.all((xyz >= low) & (xyz <= high), axis=1)
            q = library.data["quads"]
            faces = q[ok[q].all(axis=1)]
            part = Binding(self.fitted, faces, surface.rest[idx], spec.get("max_gap", 9.0))
            self.parts.append((idx, selection[idx, None], part))

    def project(self, raw, blur=3):
        values = self.map.project(raw)
        for idx, w, piece in self.parts:
            values[idx] += w * (piece.project(raw) - values[idx])
        return self.surface.blur(values, int(bounded(blur, 0, 32, "blur")))

    def channel(self, name, sign=1, blur=3):
        return self.project(self.library.delta(name, sign), blur)


class Direct:
    """Unmodified MPFB row order, with optional *explicit* graph smoothing."""

    def __init__(self, library, surface):
        self.library, self.surface = library, surface
        if surface.topology != hash_array(library.data["quads"]) or len(library.rest) != surface.n:
            raise ValueError("Expected the pinned MPFB skin")
        if not np.allclose(library.rest, surface.rest, rtol=0, atol=2e-5):
            raise ValueError("MPFB basis differs from the pinned macro")

    def project(self, raw, blur=0):
        return self.surface.blur(raw, int(bounded(blur, 0, 32, "blur")))

    def channel(self, name, sign=1, blur=0):
        return self.project(self.library.delta(name, sign), blur)


def _arc(xyz, row):
    lengths = np.linalg.norm(np.diff(xyz[row], axis=0), axis=1)
    if not np.all(lengths > 0):
        raise ValueError("Degenerate correspondence rail")
    return np.r_[0.0, lengths.cumsum()] / lengths.sum()


def check_rows(rows, surface):
    """Each row follows consecutive mesh edges, from inside to outside, on its own side."""
    for name in ("lid_edges", "lip_edges"):
        half = rows[name]
        if any(len(half[k]) != 2 for k in ("upper", "lower")):
            raise ValueError("Expected both sides of each rim")
        for side, (upper, lower) in enumerate(zip(half["upper"], half["lower"])):
            common = {upper[-1]}
            if name == "lid_edges":
                common.add(upper[0])
            if set(upper) & set(lower) != common or upper[-1] != lower[-1]:
                raise ValueError("Upper and lower rims share unexpected vertices")
            for row in (upper, lower):
                if len(set(row)) != len(row) or len(row) < 5 or min(row) < 0 or max(row) >= surface.n:
                    raise ValueError("Invalid rim indices")
                if not all(any(k == b for k, _ in surface.adj[a]) for a, b in zip(row, row[1:])):
                    raise ValueError("Rim skips an edge")
                x = surface.rest[row, 0] * (1 if side == 0 else -1)
                if min(x) < -0.5 or x[-1] - x[0] < 10:
                    raise ValueError("Rim side or direction is reversed")
            if surface.rest[upper[len(upper) // 2], 2] <= surface.rest[lower[len(lower) // 2], 2]:
                raise ValueError("Upper and lower rims are reversed")


class Rails:
    """Limited cross-cage transfer. There is deliberately no automatic nearest-sheet fallback."""

    available = {"EyeOpen": "lid_edges", "LipUpper": "lip_edges", "LipLower": "lip_edges"}

    def __init__(self, library, surface, path, cfg):
        from .surface import Surface

        self.library, self.surface = library, surface
        a, b = read_pairs(path, library, surface)
        reference = cfg["source_rows"]
        mapping = dict(zip(a, b))
        for key, src in reference["landmarks"].items():
            if mapping.get(src) != cfg["landmarks"][key]:
                raise ValueError("Mapped landmark differs: " + key)
        check_rows(reference, Surface(library.rest, library.data["quads"], {}, {}))
        self.rows = {}
        for family in ("lid_edges", "lip_edges"):
            parts = self.rows[family] = []
            for label in ("upper", "lower"):
                for src, dst in zip(reference[family][label], cfg[family][label]):
                    # The v1 pairs fix the arc correspondence between corners. Never
                    # borrow the spatially nearer polygon from the opposite sheet.
                    indices = [
                        (i, dst.index(mapping[s]))
                        for i, s in enumerate(src)
                        if s in mapping and mapping[s] in dst
                    ]
                    if (
                        len(indices) < 4
                        or indices[0] != (0, 0)
                        or indices[-1] != (len(src) - 1, len(dst) - 1)
                        or any(mapping[s] not in dst for s in src if s in mapping)
                        or (np.diff(indices, axis=0) <= 0).any()
                    ):
                        raise ValueError("Missing, crossed or reversed v1 rim pairs")
                    u, v = _arc(library.rest, src), _arc(surface.rest, dst)
                    anchors = np.array(indices)
                    arc = np.interp(v, v[anchors[:, 1]], u[anchors[:, 0]])
                    parts.append((label, src, dst, u, arc))
        fitted = warp(library.rest[a], library.rest[a], surface.rest[b])
        self.residuals = np.linalg.norm(fitted - surface.rest[b], axis=1)

    def transport(self, raw, family, only=None, blur=0):
        s = self.surface
        result = np.zeros_like(s.rest)
        pinned = np.zeros(s.n, bool)
        for label, src, dst, u, arc in self.rows[family]:
            pinned[dst] = True
            if only and label != only:
                continue
            result[dst] = np.column_stack([np.interp(arc, u, c) for c in raw[src].T])
        # Shared corners are protected when a single sheet is being edited.
        if only:
            for label, _, dst, _, _ in self.rows[family]:
                if label != only:
                    result[dst] = 0
        region = s.mask("orbit" if family == "lid_edges" else "mouth")
        for _ in range(int(bounded(blur, 0, 12, "blur"))):
            smoothed = s.mean(result) * region[:, None]
            result[~pinned] = smoothed[~pinned]
        return result

    def project(self, raw, blur=0):
        raise ValueError("GNM 仅开放已对应的睑线和唇缘。外部 MPFB 位移请在 MPFB 上编辑")

    def channel(self, name, sign=1, blur=3):
        if name not in self.available:
            raise ValueError("GNM 不支持该 MPFB 控制。可用 EyeOpen、LipUpper、LipLower")
        only = {"LipUpper": "upper", "LipLower": "lower"}.get(name)
        return self.transport(self.library.delta(name, sign), self.available[name], only, blur)
