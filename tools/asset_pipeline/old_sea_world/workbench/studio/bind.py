"""Bindings for untransformed meshes in the same object space as the control cage."""

import numpy as np

from .surface import fade
from .transfer import Binding


def islands(geometry):
    """Indices of disconnected hair guides. Roots are at the start of each swept strand."""
    neighbors = [[] for _ in geometry.vertices]
    for edge in geometry.edges:
        i, j = edge.vertices
        neighbors[i].append(j)
        neighbors[j].append(i)
    seen = set()
    for index in range(len(neighbors)):
        if index in seen:
            continue
        fringe = [index]
        seen.add(index)
        for i in fringe:
            for j in neighbors[i]:
                if j not in seen:
                    fringe.append(j)
                    seen.add(j)
        yield np.sort(fringe)


class Lashes:
    """Short hairs translate with the actual root. The long lash line deforms continuously."""

    def __init__(self, mesh, points, surface, rows):
        self.ids = np.zeros((len(points), 2), int)
        self.t = np.zeros(len(points))
        anchor = points.copy()
        for piece in islands(mesh):
            if len(piece) < 80:
                anchor[piece] = points[piece[:5]].mean(axis=0)
        lines = np.asarray([row for side in rows.values() for row in side], dtype=int)
        ij = np.stack([lines[:, :-1], lines[:, 1:]], axis=2).reshape(-1, 2)
        a, b = surface.rest[ij].transpose(1, 0, 2)
        ab = b - a
        diff = anchor[:, None, :] - a[None, :, :]
        t = np.clip(np.einsum("ijk,jk->ij", diff, ab) / (ab * ab).sum(1), 0.0, 1.0)
        segment = ((diff - t[:, :, None] * ab) ** 2).sum(axis=2).argmin(axis=1)
        self.ids = ij[segment]
        self.t = t[np.arange(len(t)), segment, None]

    def project(self, delta):
        a, b = delta[self.ids].transpose(1, 0, 2)
        return a + (b - a) * self.t


class Skin:
    def __init__(self, mesh, points, surface, mode):
        self.root = mode == "root"
        if mode == "skin":
            points = points.copy()
            for piece in islands(mesh):
                points[piece] = points[piece[:5]].mean(axis=0)
        self.binding = Binding(surface.rest, surface.faces, points, 29.0 if self.root else 11.0)
        if self.root:
            # Hair anchors fade below the temples. No motion is borrowed from the cheek or nose.
            self.binding.weights *= fade((points[:, 2] + 26.0) / 36.0)[:, None]
            x, y, z = surface.rest.T
            self.allowed = np.maximum(fade((z - 17.0) / 15.0), fade((np.abs(x) - 48.0) / 13.0))
            self.allowed = np.maximum(self.allowed, fade((48.0 - y) / 35.0))

    def project(self, delta):
        if self.root:
            delta = delta * self.allowed[:, None]
        return self.binding.project(delta)


def attach(obj, rest, mode, model):
    if mode in ("rigid", "oral"):
        return Component(obj, rest, model)
    if model.profile.get("native") and mode in ("brow", "lash"):
        return Trace(obj, model)
    if mode == "lash":
        return Lashes(obj.data, rest, model.surface, model.profile["lid_edges"])
    if mode not in ("skin", "root", "fold"):
        raise ValueError("Unknown binding type: " + mode)
    return Skin(obj.data, rest, model.surface, mode)


class Trace:
    """Skin indexed contact strips. No spatial search across upper/lower lids."""

    def __init__(self, obj, model):
        row = np.array(obj["os_row"], int)
        count = obj["os_ring"]
        steps = obj["os_steps"]
        samples = np.arange((len(row) - 1) * steps + 1) / steps
        i = np.minimum(samples.astype(int), len(row) - 2)
        self.a, self.b = row[i], row[i + 1]
        self.t = (samples - i)[:, None]
        self.ring = count
        if len(obj.data.vertices) != len(samples) * count:
            raise ValueError("Attachment point order changed")
        tags = obj.name.split(".")
        side = int(tags[1] == "R")
        cfg = model.profile
        match = cfg["brow_edges"][side] if tags[0] == "Brows" else cfg["lid_edges"][tags[2]][side]
        if not np.array_equal(match, row):
            raise ValueError("Attachment on the wrong rim")

    def project(self, delta):
        pts = delta[self.a] * (1 - self.t) + delta[self.b] * self.t
        return np.repeat(pts, self.ring, axis=0)


class Component:
    """Identity uses original GNM deltas. Other edits preserve rigid eye shape."""

    def __init__(self, obj, points, model):
        self.model = model
        self.name = obj.name
        self.shape = points.shape
        self.side = int(obj.name.endswith(".R"))
        self.oral = self.name.startswith("Oral.")
        self.ids = np.unique(
            [i for edge in model.profile["lid_edges"].values() for i in edge[self.side]]
        )
        self.packed = None
        if model.profile["native"] == "gnm":
            from .bases import gnm, component

            pack = gnm()
            ids = component(pack, obj.name)
            if not np.allclose(pack["positions"][ids], points, atol=2e-5, rtol=0):
                raise ValueError("Mismatched native attachment: " + self.name)
            self.packed = pack["axes"][:, ids]

    def for_key(self, key):
        name, sign = key.factors[0]
        spec = self.model.spec.get(name, {})
        if "axis" in spec:
            axis = spec["axis"]
            original = self.model.endpoints[name, sign]
            pinned = self.model.profile["lip_edges"] if self.oral else self.model.profile["lid_edges"]
            subset = [
                i
                for halves in pinned.values()
                for row in (halves if self.oral else [halves[self.side]])
                for i in row
            ]
            if np.allclose(key.delta[subset], original[subset], atol=1e-6):
                return self.packed[axis].astype(float) * sign
        if not self.oral:
            d = key.delta[self.ids]
            # A translated socket moves the entire globe. A lash, single rim
            # or brow edit never silently redirects the gaze.
            if np.max(np.ptp(d, axis=0)) < 1e-5:
                return np.broadcast_to(d.mean(0), self.shape)
        return np.zeros(self.shape)
