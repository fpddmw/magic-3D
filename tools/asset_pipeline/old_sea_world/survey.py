"""W0 → temporary W1 blockout. Internal vectors follow the survey's X, Z, Y order."""
from __future__ import annotations

import csv
import json
import math
import struct
import subprocess
import tempfile
from collections import defaultdict
from pathlib import Path

import numpy as np
import shapely as sh
from contourpy import contour_generator
from PIL import Image
from scipy.ndimage import map_coordinates
from scipy.spatial import cKDTree


BASE = Path(__file__).resolve().parents[3]
SOURCE = BASE / "docs/art_assets/evidence/old_sea/world"
LAB = BASE / "game/art_lab/old_sea"
BLOCKS = LAB / "blocks"
UP = np.array([0., 0., 1.])


def unit(vector):
    return vector / np.maximum(np.linalg.norm(vector, axis=-1, keepdims=True), 1.e-10)


def cross2(v):
    return np.array([-v[1], v[0]])


def smooth(u):
    q = np.clip(u, 0., 1.)
    return q * q * (3 - 2 * q)


class Line:
    def __init__(self, rows):
        self.s = np.array([float(r["s_m"]) for r in rows])
        self.points = np.array([[float(r[k] or 0) for k in ("x_m", "z_m", "y_m")] for r in rows])
        self.widths = np.array([float(r["width_m"] or 0) for r in rows])
        self.steps = np.array([int(r["risers_next"] or 0) for r in rows])
        self.marks = {r["mark"]: i for i, r in enumerate(rows) if r["mark"]}
        self.length = self.s[-1]

    def station(self, name):
        return self.s[self.marks[name]]

    def at(self, s):
        return np.stack([np.interp(s, self.s, v) for v in self.points.T], axis=-1)

    def side(self, s):
        return cross2(unit((self.at(s + .24) - self.at(s - .24))[:2]))

    def segment(self, start, stop, spacing):
        s = self.s[(self.s > start + .01) & (self.s < stop - .01)]
        ends = np.r_[start, s, stop]
        return np.concatenate([
            np.linspace(a, b, max(1, math.ceil((b-a)/spacing)), endpoint=False)
            for a, b in zip(ends, ends[1:])
        ] + [[stop]])


class Survey:
    def __init__(self):
        with (SOURCE / "alignments.csv").open() as file:
            rows = defaultdict(list)
            for row in csv.DictReader(file):
                rows[row["line"]].append(row)
        self.lines = {name: Line(entry) for name, entry in rows.items()}
        self.dem = np.asarray(Image.open(SOURCE / "elevation-cm.png"), dtype=np.float32) * .01 - 50.
        self.trails = []
        for n in ("WEST", "EAST"):
            line = self.lines[n]
            xy = line.at(np.arange(0, line.length, .35))[:, :2]
            self.trails.append(cKDTree(xy))

    def __getitem__(self, key):
        return self.lines[key]

    def natural(self, x, z):
        x, z = np.broadcast_arrays(x, z)
        p = np.stack([1250 + z / .6, 1300 + x / .6]).reshape(2, -1)
        h = map_coordinates(self.dem, p, order=1, mode="nearest").reshape(x.shape)
        return h.astype(float)

    def road_distance(self, xy):
        return np.minimum(*(t.query(xy, distance_upper_bound=12.)[0] for t in self.trails))

    def chart(self):
        lines = {}
        for key in ("WEST", "EAST", "DIKE", "ARC-S", "ARC-N", "TOP", "UNDER", "CREEK"):
            line = self[key]
            stride = 4 if key in ("WEST", "EAST", "DIKE", "CREEK") else 1
            idx = sorted(set([*range(0, len(line.s), stride), len(line.s) - 1, *line.marks.values()]))
            lines[key] = line.points[idx, :2].round(2).tolist()
        contours = contour_generator(x=np.linspace(-780,780,2601),
                                     y=np.linspace(-750,750,2501),z=self.dem)
        for h in (0,16):
            coast = max(contours.lines(h), key=len)
            path = np.asarray(sh.LineString(coast).simplify(1.4).coords)
            lines[f"Y{h}"] = path.round(1).tolist()
        return lines


class Part:
    """A removable unit. All its physical surfaces go into the same indexed mesh."""
    def __init__(self, name, pivot, finish="stone", solid=True, *, forward=None):
        self.name, self.finish, self.solid = name, finish, solid
        self.origin = np.array(pivot, dtype=float)
        self.forward = forward
        self.faces = []
        self.tones = []
        self.data = None

    def surface(self, pts, ids, normals, uv):
        self.data = (pts, ids, normals, uv)

    def face(self, corners, normal=None, tone=1.):
        coords = np.asarray(corners, dtype=float)
        if normal is not None:
            if np.dot(np.cross(coords[1]-coords[0], coords[-1]-coords[0]), normal) < 0:
                coords = coords[::-1]
        for i in range(1, len(coords) - 1):
            self.faces.append((coords[0], coords[i], coords[i+1]))
            self.tones.append(tone)

    def loft(self, base, top, tone=1., *, caps=True):
        """Join convex horizontal profiles. Either profile may have a grade."""
        a, b = np.array(base, dtype=float), np.array(top, dtype=float)
        q = a[:, :2]
        if np.sum(q[:, 0] * np.roll(q[:, 1], -1) - q[:, 1] * np.roll(q[:, 0], -1)) < 0:
            a, b = a[::-1], b[::-1]
        if caps:
            self.face(a[::-1], tone=tone)
            self.face(b, tone=tone)
        for j in range(len(a)):
            self.face([a[j-1], a[j], b[j], b[j-1]], tone=tone)

    def prism(self, outline, bottom, top, tone=1.):
        rim = np.array(outline)
        self.loft(np.column_stack([rim, np.broadcast_to(bottom, len(rim))]),
                  np.column_stack([rim, np.broadcast_to(top, len(rim))]), tone)

    def box(self, x0, x1, z0, z1, y0, y1, tone=1.):
        self.prism([(x0,z0),(x1,z0),(x1,z1),(x0,z1)], y0, y1, tone)

    def post(self, center, tangent, width, depth, bottom, top, tone=1., bevel=0.):
        a, b = width / 2, depth / 2
        if bevel:
            c = min(a*.7, b*.7, bevel)
            rim = [(-a,-b+c),(-a+c,-b),(a-c,-b),(a,-b+c),
                   (a,b-c),(a-c,b),(-a+c,b),(-a,b-c)]
        else:
            rim = [(-a,-b),(a,-b),(a,b),(-a,b)]
        self.prism([center + tangent*u + cross2(tangent)*v for u, v in rim],bottom,top,tone)

    def arrays(self):
        if self.data is not None:
            return self.data
        triangles = np.array(self.faces)
        n = np.cross(triangles[:,1]-triangles[:,0], triangles[:,2]-triangles[:,0])
        good = np.linalg.norm(n,axis=1) > 1e-7
        verts = triangles[good].reshape(-1,3)
        normals = np.repeat(unit(n[good]), 3, axis=0)
        tones = np.repeat(np.array(self.tones)[good], 3)
        uv = np.column_stack([tones, np.zeros_like(tones)])
        return verts, np.arange(len(verts)), normals, uv

    def write(self, handle):
        verts, indices, normals, uv = self.arrays()
        # X,Z,Y -> X,Y,Z reverses winding. Godot fronts are clockwise.
        origin = self.origin[[0,2,1]]
        local = verts-self.origin
        yaw = 0.
        if self.forward is not None:
            # Local -Z points into the run. A replacement can use the same node transform.
            u,v = unit(np.array(self.forward)[:2])
            yaw = math.atan2(-u,-v)
            axes = np.array([[-v,-u,0.],[u,-v,0.],[0.,0.,1.]])
            local = local @ axes
            normals = normals @ axes
        desc = json.dumps([self.name, self.finish, self.solid, *origin.tolist(),yaw]).encode()
        handle.write(struct.pack("<III",len(desc),len(verts),indices.size))
        handle.write(desc)
        handle.write(local[:,[0,2,1]].astype("<f4").tobytes())
        handle.write(normals[:,[0,2,1]].astype("<f4").tobytes())
        handle.write(uv.astype("<f4").tobytes())
        handle.write(indices.astype("<i4").tobytes())
        return indices.size // 3


def pack(godot, name, parts):
    """Stream arrays to the editor-free packer. No generated source files in game/."""
    with tempfile.TemporaryDirectory(prefix="old-sea-bake-") as scratch:
        path = Path(scratch) / "array.stream"
        total = 0
        with path.open("wb") as f:
            for part in parts:
                total += part.write(f)
        print(f"{name}: {total:,} triangles", flush=True)
        subprocess.run([godot, "--headless", "--path", str(BASE / "game"), "--script",
                        str(Path(__file__).with_name("pack.gd")), "--", str(path), name],
                       check=True, timeout=240)
