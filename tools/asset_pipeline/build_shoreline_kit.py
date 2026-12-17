"""Blender 4.5 | Core ShoreSculpture Library + L1 Modular kit_waterworks (6 parts).

Shared architectural/geological solid builder calibrated strictly to Astra's
belfry/paint.gdshader + flagstone/trim atlases. Zero vegetation is baked here.

Exports 6 L1 kit_waterworks modules into game/art_kit/architecture/shoreline/kit_waterworks/:
  1. paver_flagstone_tile_3m    (3.00 x 3.00 m, z = -0.30 .. 0.00 m)
  2. canal_runnel_straight_3m   (1.50 x 3.00 m, z = -0.34 .. +0.05 m, 0.88 m sunken channel)
  3. canal_junction_hub_3m      (3.00 x 3.00 m, z = -0.36 .. +0.06 m, 4-way astrolabe basin)
  4. canal_spout_lip            (1.50 x 1.10 m, z = -0.56 .. +0.06 m, cantilevered weir)
  5. stair_flight_3m            (3.00 x 3.00 m, climbs y=+1.50 (z=0.00) -> y=-1.50 (z=+1.80))
  6. stair_cheek_parapet        (0.44 x 3.24 m, raked parapet + lower newel post)

Coordinate convention matching build_belfry.py + glTF export_yup=True:
  Blender +X -> Godot +X (lateral)
  Blender +Z -> Godot +Y (vertical; z=0.0 is walkable pavement datum)
  Blender -Y -> Godot +Z (forward)
"""
from collections import deque
from math import atan2, cos, pi, sin, sqrt, tau
from pathlib import Path
from random import Random
import sys

import bpy
import bmesh
from mathutils import Vector

OUT = Path(__file__).resolve().parents[2] / "game/art_kit/architecture/shoreline"
OUT_WATERWORKS = OUT / "kit_waterworks"

# Calibrated to paint.gdshader (metal = smoothstep(0.16, 0.26, r - b)).
# All masonry/rock pigments maintain r - b < 0.10 so METALLIC remains 0.
SLATE = (0.145, 0.177, 0.218)
LIME = (0.310, 0.336, 0.355)
CALCITE = (0.385, 0.408, 0.422)
TRAV_FLANK = (0.255, 0.278, 0.298)
BASALT = (0.086, 0.106, 0.140)
STONEBLUE = (0.134, 0.165, 0.223)
ROOF = (0.057, 0.100, 0.156)
POOL_BED = (0.056, 0.108, 0.146)
SHADE = (0.048, 0.068, 0.100)
MOSS = (0.090, 0.142, 0.109)
PATINA = (0.070, 0.196, 0.184)
LEAD = (0.060, 0.047, 0.039)
BRASS = (0.620, 0.281, 0.074)
AGED_BRONZE = (0.460, 0.215, 0.068)

rng = Random(42)


def _tri_wrap(t):
    return abs((t % 2.0) - 1.0)


def _map_box(s, t, u0, u1, v0, v1):
    # glTF Y-up flips V cleanly relative to PNG top-down coordinates: uv_blender = (u, 1 - v_img)
    u = u0 + (u1 - u0) * _tri_wrap(s)
    v_img = v0 + (v1 - v0) * _tri_wrap(t)
    return (u, 1.0 - v_img)


def _dedup_points(pts, tol=1e-4):
    kept = []
    for p in pts:
        if all((p - q).length > tol for q in kept):
            kept.append(p)
    return kept


def _clip_poly_plane(poly, normal, dist, tol=1e-6):
    out = []
    m = len(poly)
    for i in range(m):
        a = poly[i]
        b = poly[(i + 1) % m]
        da = a.dot(normal) - dist
        db = b.dot(normal) - dist
        if da <= tol:
            out.append(a)
        if (da < -tol and db > tol) or (db < -tol and da > tol):
            t = da / (da - db)
            out.append(a + (b - a) * t)
    return _dedup_points(out, tol=1e-5)


class ShoreSculpture:
    def __init__(self):
        self.v = []
        self.faces = []
        self.face_colors = []
        self.face_comps = []
        self.bevel = []
        self.comp_specs = []  # (uv_role, sx, sy, cx, cy)

    def solid(self, verts, faces, color, chamfer=0.0, uv_role="coursed", vary=True, uv_center=(0.0, 0.0)):
        if not verts or not faces:
            return
        idx = len(self.v)
        self.v.extend([(float(p[0]), float(p[1]), float(p[2])) for p in verts])
        k = rng.uniform(0.80, 1.06) if (vary and color[0] < 0.90) else 1.0
        col = tuple(max(0.0, min(1.0, c * k)) for c in color)
        comp_id = len(self.comp_specs) + 1
        self.comp_specs.append((uv_role, rng.uniform(0.0, 1.7), rng.uniform(0.0, 1.7), uv_center[0], uv_center[1]))
        for face in faces:
            self.faces.append([idx + int(i) for i in face])
            self.face_colors.append(col)
            self.face_comps.append(comp_id)
        self.bevel.extend([float(chamfer)] * len(verts))

    def sweep(self, rings, color, bevel=0.0, uv_role="coursed", closed_path=False, vary=True, uv_center=(0.0, 0.0)):
        n = len(rings[0])
        m = len(rings)
        if m < 2 or n < 3:
            return
        faces = []
        end_j = m if closed_path else (m - 1)
        for j in range(end_j):
            j_next = (j + 1) % m
            base0 = j * n
            base1 = j_next * n
            for i in range(n):
                i_next = (i + 1) % n
                faces.append((base0 + i, base0 + i_next, base1 + i_next, base1 + i))
        if not closed_path:
            last = (m - 1) * n
            faces.append(tuple(reversed(range(n))))
            faces.append(tuple(range(last, last + n)))
        self.solid([p for ring in rings for p in ring], faces, color, bevel, uv_role=uv_role, vary=vary, uv_center=uv_center)

    def prism(self, pts, y, depth, col, bevel=0.0, uv_role="coursed", vary=True):
        self.sweep([[(x, b, z) for x, z in pts] for b in (y - depth * 0.5, y + depth * 0.5)], col, bevel, uv_role=uv_role, vary=vary)

    def prism_yz(self, pts, x, width, col, bevel=0.0, uv_role="coursed", vary=True):
        self.sweep([[(b, y, z) for y, z in pts] for b in (x - width * 0.5, x + width * 0.5)], col, bevel, uv_role=uv_role, vary=vary)

    def prism_xy(self, pts_xy, z0, z1, col, bevel=0.0, uv_role="coursed", vary=True):
        self.sweep([[(x, y, z0) for x, y in pts_xy], [(x, y, z1) for x, y in pts_xy]], col, bevel, uv_role=uv_role, vary=vary)

    def ashlar(self, x, y, z, w, d, h, col=SLATE, bevel=0.015, weather=0.0, uv_role="coursed", vary=True):
        pts = [
            (x + i * w * 0.5 + rng.uniform(-weather, weather), z + j * h * 0.5 + rng.uniform(-weather, weather))
            for i, j in ((-1, -1), (1, -1), (1, 1), (-1, 1))
        ]
        self.prism(pts, y, d, col, bevel, uv_role=uv_role, vary=vary)

    def turn(self, x, y, profile, col, n=10, oval=1.0, rot=0.0, bevel=0.0, uv_role="fine_trim", vary=True):
        self.sweep(
            [[(x + r * cos(tau * i / n + rot), y + oval * r * sin(tau * i / n + rot), z) for i in range(n)] for z, r in profile],
            col,
            bevel=bevel,
            uv_role=uv_role,
            vary=vary,
        )

    def stem(self, a, b, r, col, taper=1.0, n=6, bevel=0.0, uv_role="fine_trim", vary=True):
        va, vb = Vector(a), Vector(b)
        diff = vb - va
        if diff.length < 1e-6:
            return
        d = diff.normalized()
        ax = d.orthogonal().normalized()
        ay = d.cross(ax).normalized()
        rings = [
            [tuple(va + r * (ax * cos(i * tau / n) + ay * sin(i * tau / n))) for i in range(n)],
            [tuple(vb + max(1e-4, taper) * r * (ax * cos(i * tau / n) + ay * sin(i * tau / n))) for i in range(n)],
        ]
        self.sweep(rings, col, bevel=bevel, uv_role=uv_role, vary=vary)

    def fillet(self, path, y, width, depth, color, uv_role="fine_trim", vary=True):
        rings = []
        m = len(path)
        for i, p in enumerate(path):
            p0 = path[max(i - 1, 0)]
            p1 = path[min(i + 1, m - 1)]
            a = atan2(p1[1] - p0[1], p1[0] - p0[0])
            rings.append(
                [
                    (p[0] + s * width * sin(a), y + t * depth, p[1] - s * width * cos(a))
                    for s, t in ((0.5, -0.3), (0.27, -0.5), (-0.27, -0.5), (-0.5, -0.3), (-0.5, 0.5), (0.5, 0.5))
                ]
            )
        self.sweep(rings, color, uv_role=uv_role, vary=vary)

    def fillet_yz(self, path, x, width, depth, color, uv_role="fine_trim", vary=True):
        rings = []
        m = len(path)
        for i, p in enumerate(path):
            p0 = path[max(i - 1, 0)]
            p1 = path[min(i + 1, m - 1)]
            a = atan2(p1[1] - p0[1], p1[0] - p0[0])
            rings.append(
                [
                    (x + t * depth, p[0] + s * width * sin(a), p[1] - s * width * cos(a))
                    for s, t in ((0.5, -0.3), (0.27, -0.5), (-0.27, -0.5), (-0.5, -0.3), (-0.5, 0.5), (0.5, 0.5))
                ]
            )
        self.sweep(rings, color, uv_role=uv_role, vary=vary)

    def ring_xz(self, x, y, z, r, t, col, n=28, uv_role="fine_trim", vary=True):
        self.fillet([(x + r * cos(i * tau / n), z + r * sin(i * tau / n)) for i in range(n + 1)], y, t, t, col, uv_role=uv_role, vary=vary)

    def arc(self, x, y, z, r, side, h, f, col, w, depth, n_seg=16, uv_role="fine_trim", vary=True):
        path = [(x + side * r * (1.0 - (i * f / n_seg) ** 2), z + h * r * i * f / n_seg) for i in range(n_seg + 1)]
        self.fillet(path, y, w, depth, col, uv_role=uv_role, vary=vary)

    def arc_yz(self, x, y, z, r, side, h, f, col, w, depth, n_seg=16, uv_role="fine_trim", vary=True):
        path = [(y + side * r * (1.0 - (i * f / n_seg) ** 2), z + h * r * i * f / n_seg) for i in range(n_seg + 1)]
        self.fillet_yz(path, x, w, depth, col, uv_role=uv_role, vary=vary)

    def polyhedron_rock(self, center, radii, planes, color=BASALT, chamfer=0.014, uv_role="cleaved_rock", vary=True):
        rx, ry, rz = radii
        verts_box = [
            Vector((-rx, -ry, -rz)),
            Vector((rx, -ry, -rz)),
            Vector((rx, ry, -rz)),
            Vector((-rx, ry, -rz)),
            Vector((-rx, -ry, rz)),
            Vector((rx, -ry, rz)),
            Vector((rx, ry, rz)),
            Vector((-rx, ry, rz)),
        ]
        polys = [
            [verts_box[0], verts_box[4], verts_box[7], verts_box[3]],
            [verts_box[1], verts_box[2], verts_box[6], verts_box[5]],
            [verts_box[0], verts_box[1], verts_box[5], verts_box[4]],
            [verts_box[3], verts_box[7], verts_box[6], verts_box[2]],
            [verts_box[0], verts_box[3], verts_box[2], verts_box[1]],
            [verts_box[4], verts_box[5], verts_box[6], verts_box[7]],
        ]
        for raw_n, dist in planes:
            n = Vector(raw_n)
            if n.length < 1e-6:
                continue
            n.normalize()
            new_polys = []
            cap_pts = []
            for poly in polys:
                cp = _clip_poly_plane(poly, n, dist)
                if len(cp) >= 3:
                    new_polys.append(cp)
                    for p in cp:
                        if abs(p.dot(n) - dist) < 2e-4:
                            cap_pts.append(p)
            cap_pts = _dedup_points(cap_pts, tol=1e-4)
            if len(cap_pts) >= 3:
                c = sum(cap_pts, Vector((0.0, 0.0, 0.0))) / len(cap_pts)
                t1 = n.orthogonal().normalized()
                t2 = n.cross(t1).normalized()
                cap_pts.sort(key=lambda p: atan2((p - c).dot(t2), (p - c).dot(t1)))
                new_polys.append(cap_pts)
            polys = new_polys
            if len(polys) < 4:
                return

        c_vec = Vector(center)
        out_verts = []
        out_faces = []
        for poly in polys:
            if len(poly) < 3:
                continue
            face_idx = []
            for p in poly:
                found = -1
                for k, existing in enumerate(out_verts):
                    if (existing - p).length < 5e-3:
                        found = k
                        break
                if found < 0:
                    found = len(out_verts)
                    out_verts.append(p)
                if not face_idx or face_idx[-1] != found:
                    face_idx.append(found)
            if len(face_idx) >= 3 and face_idx[0] == face_idx[-1]:
                face_idx.pop()
            if len(set(face_idx)) >= 3:
                out_faces.append(face_idx)
        if len(out_faces) < 4 or len(out_verts) < 4:
            return
        shifted = [tuple(v + c_vec) for v in out_verts]
        self.solid(shifted, out_faces, color, chamfer=chamfer, uv_role=uv_role, vary=vary)

    def export(self, name, atlas="flagstone", out_dir=OUT):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.v, [], self.faces)
        mesh.update()

        bm = bmesh.new()
        bm.from_mesh(mesh)
        bm.verts.ensure_lookup_table()
        bm.faces.ensure_lookup_table()

        comp_layer = bm.faces.layers.int.new("shore_comp")
        pigment_layer = bm.loops.layers.color.new("Pigment")
        bev_v_layer = bm.verts.layers.float.new("shore_bevel")

        for i, v in enumerate(bm.verts):
            v[bev_v_layer] = self.bevel[i] if i < len(self.bevel) else 0.0
        for f, col, cid in zip(bm.faces, self.face_colors, self.face_comps):
            f[comp_layer] = cid
            for loop in f.loops:
                loop[pigment_layer] = (*col, 1.0)

        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))

        bm.edges.ensure_lookup_table()
        groups = {}
        for edge in bm.edges:
            k = min(edge.verts[0][bev_v_layer], edge.verts[1][bev_v_layer])
            if k > 1e-4 and all(le.calc_length() > max(0.045, k * 4.0) for v in edge.verts for le in v.link_edges):
                groups.setdefault(round(k, 4), []).append(edge)
        for k, edges in groups.items():
            valid_edges = [e for e in edges if e.is_valid]
            if valid_edges:
                bmesh.ops.bevel(
                    bm,
                    geom=valid_edges,
                    affect="EDGES",
                    offset=k,
                    offset_type="OFFSET",
                    segments=1,
                    profile=0.5,
                    clamp_overlap=True,
                )

        bmesh.ops.triangulate(bm, faces=list(bm.faces))
        bm.verts.ensure_lookup_table()
        bm.faces.ensure_lookup_table()

        visited = set()
        for start_f in bm.faces:
            if start_f in visited:
                continue
            island = []
            q = deque([start_f])
            visited.add(start_f)
            cid = 0
            while q:
                cur = q.popleft()
                island.append(cur)
                if cid == 0 and cur[comp_layer] > 0:
                    cid = cur[comp_layer]
                for edge in cur.edges:
                    for nf in edge.link_faces:
                        if nf not in visited:
                            visited.add(nf)
                            q.append(nf)
            if cid == 0:
                cid = 1
            for f in island:
                f[comp_layer] = cid

        final_cids = [f[comp_layer] for f in bm.faces]
        final_loop_cols = [tuple(l[pigment_layer]) for f in bm.faces for l in f.loops]

        degen = sum(1 for f in bm.faces if f.calc_area() < 1e-9)
        total_vol = 0.0
        for f in bm.faces:
            v0, v1, v2 = f.verts[0].co, f.verts[1].co, f.verts[2].co
            total_vol += v0.dot(v1.cross(v2)) / 6.0

        bm.to_mesh(mesh)
        bm.free()
        mesh.update()

        assert degen == 0, f"{name}: found {degen} degenerate triangles"
        assert total_vol > 0.0, f"{name}: non-positive volume {total_vol:.4f}"

        while len(mesh.color_attributes) > 0:
            mesh.color_attributes.remove(mesh.color_attributes[0])
        paint = mesh.color_attributes.new(name="Pigment", type="FLOAT_COLOR", domain="CORNER")
        for i, rgba in enumerate(final_loop_cols):
            paint.data[i].color = rgba
        mesh.color_attributes.active_color = paint

        uv = mesh.uv_layers.new(name="Stone")
        for p, cid in zip(mesh.polygons, final_cids):
            role, sx, sy, cx, cy = self.comp_specs[cid - 1]
            axis = max(range(3), key=lambda i: abs(p.normal[i]))
            for li in p.loop_indices:
                v = mesh.vertices[mesh.loops[li].vertex_index].co
                a = v[(axis + 1) % 3]
                b = v[(axis + 2) % 3]
                if atlas == "flagstone":
                    if role == "fine_trim":
                        uv.data[li].uv = _map_box(a * 0.85 + sx, b * 0.85 + sy, 0.07, 0.43, 0.54, 0.72)
                    else:
                        uv.data[li].uv = (a * 0.37 + sx * 0.19, b * 0.37 + sy * 0.19)
                else:
                    if role == "flute_curtain":
                        h_coord = atan2(v.y - cy, v.x - cx) * 1.15 if axis != 2 else a * 0.48
                        uv.data[li].uv = _map_box(h_coord + sx, v.z * 0.58, 0.025, 0.485, 0.518, 0.732)
                    elif role == "calcite_slab":
                        uv.data[li].uv = _map_box(v.x * 0.42 + sx, v.y * 0.42 + sy, 0.525, 0.970, 0.518, 0.732)
                    elif role == "cleaved_rock":
                        uv.data[li].uv = _map_box(a * 0.36 + sx, b * 0.36 + sy, 0.025, 0.535, 0.770, 0.968)
                    elif role == "cobble_rock":
                        uv.data[li].uv = _map_box(a * 0.48 + sx, b * 0.48 + sy, 0.565, 0.970, 0.770, 0.968)
                    else:
                        uv.data[li].uv = _map_box(a * 0.55 + sx, b * 0.85, 0.035, 0.965, 0.275, 0.475)

        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj

        out_dir = Path(out_dir)
        out_dir.mkdir(parents=True, exist_ok=True)
        bpy.ops.export_scene.gltf(
            filepath=str(out_dir / f"{name}.glb"),
            use_selection=True,
            export_format="GLB",
            export_vertex_color="ACTIVE",
            export_materials="NONE",
            export_all_vertex_colors=True,
            export_tangents=True,
            export_normals=True,
            export_yup=True,
        )
        print(f"EXPORTED {name}: verts={len(mesh.vertices)} tris={len(mesh.polygons)} vol={total_vol:.2f} degen={degen}")
        bpy.data.objects.remove(obj, do_unlink=True)
        bpy.data.meshes.remove(mesh)


# ---------------------------------------------------------------------------
# L1 kit_waterworks (6 parts, ZERO plants)
# ---------------------------------------------------------------------------
def build_paver_flagstone_tile_3m(b):
    # Walkable top z = 0.00 m, footprint 3.00 x 3.00 m
    b.ashlar(0.0, 0.0, -0.16, 2.96, 2.96, 0.28, SHADE, 0.0)
    b.ashlar(0.0, 0.0, -0.24, 2.98, 2.98, 0.12, BASALT, 0.012)
    y_rows = [(-1.49, -0.76), (-0.74, -0.01), (0.01, 0.74), (0.76, 1.49)]
    for r_i, (y0, y1) in enumerate(y_rows):
        yc = 0.5 * (y0 + y1)
        dy = y1 - y0
        x_cur = -1.49
        c_i = 0
        while x_cur < 1.46:
            rem = 1.49 - x_cur
            w_s = rem if rem < 0.78 else min(rem - 0.014, rng.uniform(0.56, 0.92))
            col = LIME if (r_i + c_i) % 4 == 0 else (STONEBLUE if (r_i + c_i) % 3 == 1 else SLATE)
            dz = rng.uniform(-0.005, 0.005)
            b.ashlar(x_cur + w_s * 0.5, yc, -0.075 + dz, w_s, dy, 0.15, col, 0.014, 0.006)
            x_cur += w_s + 0.014
            c_i += 1


def build_canal_runnel_straight_3m(b):
    # 1.50 m wide (x in [-0.75, +0.75]) x 3.00 m long (y in [-1.50, +1.50]), walkable curbs z=+0.05, bed z=-0.24
    b.ashlar(0.0, 0.0, -0.29, 1.48, 2.98, 0.10, BASALT, 0.012)
    # Recessed POOL_BED canal floor (4 longitudinal flagstones)
    for k in range(4):
        yc = -1.125 + k * 0.75
        b.ashlar(0.0, yc, -0.26, 0.92, 0.736, 0.04, POOL_BED, 0.006)
    # Inner AGED_BRONZE channel cheeks & top curbs (4 dressed blocks/side)
    for sx in (-1, 1):
        b.ashlar(sx * 0.45, 0.0, -0.11, 0.036, 2.98, 0.28, AGED_BRONZE, 0.004, uv_role="fine_trim", vary=False)
        for k in range(4):
            yc = -1.125 + k * 0.75
            b.ashlar(sx * 0.605, yc, -0.10, 0.275, 0.736, 0.28, SLATE if k % 2 else LIME, 0.014)
            b.ashlar(sx * 0.605, yc, 0.035, 0.29, 0.736, 0.05, LIME, 0.012)
        b.ashlar(sx * 0.46, 0.0, 0.042, 0.055, 2.98, 0.038, BRASS, 0.004, uv_role="fine_trim", vary=False)


def build_canal_junction_hub_3m(b):
    # 3.00 x 3.00 m 4-way astrolabe diversion basin (matching 0.88 m cardinal throats at z=-0.24 m)
    b.ashlar(0.0, 0.0, -0.31, 2.98, 2.98, 0.10, BASALT, 0.012)
    b.ashlar(0.0, 0.0, -0.26, 2.96, 2.96, 0.04, POOL_BED, 0.006)
    # Recessed octagonal brass + patina astrolabe floor compass ring (r=0.62 m)
    b.turn(0.0, 0.0, [(-0.245, 0.64), (-0.232, 0.64)], PATINA, n=16, uv_role="fine_trim", vary=False)
    for ri, r_out, r_in, col in [(0, 0.68, 0.56, BRASS), (1, 0.36, 0.26, BRASS)]:
        pts_ring = [(r_out * cos(i * tau / 16), r_out * sin(i * tau / 16)) for i in range(16)]
        # Build flat sector blocks around compass ring so normals stay manifold & clean
        for sk in range(16):
            a0 = sk * tau / 16 + 0.004
            a1 = (sk + 1) * tau / 16 - 0.004
            xy = [(r_out * cos(a0), r_out * sin(a0)), (r_out * cos(a1), r_out * sin(a1)), (r_in * cos(a1), r_in * sin(a1)), (r_in * cos(a0), r_in * sin(a0))]
            b.prism_xy(xy, -0.242, -0.222, col, bevel=0.0, uv_role="fine_trim", vary=False)
    for sp in range(8):
        ang = sp * tau / 8.0
        b.stem((0.26 * cos(ang), 0.26 * sin(ang), -0.232), (0.58 * cos(ang), 0.58 * sin(ang), -0.232), 0.018, AGED_BRONZE, n=5, vary=False)

    # 4 Corner octagonal pier curbs framing open 0.88 m cardinal throats on +/-X and +/-Y
    for sx in (-1, 1):
        for sy in (-1, 1):
            # 5-gon corner pier chamfered toward center octagon (corner at (sx*1.50, sy*1.50))
            pts_c = [
                (sx * 1.49, sy * 0.46),
                (sx * 1.49, sy * 1.49),
                (sx * 0.46, sy * 1.49),
                (sx * 0.46, sy * 1.06),
                (sx * 1.06, sy * 0.46),
            ]
            if sx * sy < 0:
                pts_c = list(reversed(pts_c))
            b.prism_xy(pts_c, -0.24, 0.02, SLATE, bevel=0.014)
            b.prism_xy(pts_c, 0.02, 0.06, LIME, bevel=0.010)
            # Inner AGED_BRONZE cheek strips lining cardinal throats & chamfered octagon faces
            b.ashlar(sx * 0.45, sy * 1.275, -0.10, 0.034, 0.43, 0.28, AGED_BRONZE, 0.004, uv_role="fine_trim", vary=False)
            b.ashlar(sx * 1.275, sy * 0.45, -0.10, 0.43, 0.034, 0.28, AGED_BRONZE, 0.004, uv_role="fine_trim", vary=False)
            # Brass bevelled bollard cap on each corner hub
            b.turn(sx * 1.18, sy * 1.18, [(0.06, 0.14), (0.14, 0.12), (0.18, 0.16), (0.24, 0.05)], BRASS, n=8, uv_role="fine_trim", vary=False)


def build_canal_spout_lip(b):
    # 1.50 m wide x 1.10 m long cantilevered seaward/cliff discharge spout (projects toward -Y_blender)
    b.ashlar(0.0, 0.10, -0.30, 1.46, 0.88, 0.24, BASALT, 0.014)
    # Stepped stone corbel brackets beneath lip
    for sx in (-0.54, 0.54):
        b.prism_yz([(0.52, -0.54), (-0.42, -0.22), (-0.42, -0.06), (0.52, -0.06)], sx, 0.28, LIME, 0.012)
        b.ashlar(sx, -0.18, -0.26, 0.24, 0.48, 0.14, SLATE, 0.012)
    # Cantilevered POOL_BED apron & AGED_BRONZE chute walls
    b.ashlar(0.0, -0.08, -0.25, 0.94, 0.96, 0.06, POOL_BED, 0.006)
    b.ashlar(0.0, -0.52, -0.24, 0.92, 0.14, 0.045, AGED_BRONZE, 0.004, uv_role="fine_trim", vary=False)
    for sx in (-1, 1):
        b.ashlar(sx * 0.45, -0.02, -0.10, 0.038, 1.06, 0.28, AGED_BRONZE, 0.004, uv_role="fine_trim", vary=False)
        b.ashlar(sx * 0.605, 0.04, -0.09, 0.275, 0.94, 0.28, SLATE, 0.014)
        b.ashlar(sx * 0.605, 0.04, 0.035, 0.29, 0.96, 0.05, LIME, 0.012)
        b.ashlar(sx * 0.46, -0.02, 0.042, 0.055, 1.06, 0.038, BRASS, 0.004, uv_role="fine_trim", vary=False)
    # Notched BRASS weir teeth at lip edge y = -0.54 m
    for wx in (-0.30, -0.10, 0.10, 0.30):
        b.ashlar(wx, -0.54, -0.20, 0.09, 0.05, 0.08, BRASS, 0.004, uv_role="fine_trim", vary=False)


def build_stair_flight_3m(b):
    # 3.00 m wide x 3.00 m run: bottom y=+1.50 (z=0.00) climbing toward top y=-1.50 (z=+1.80)
    b.prism_yz([(1.50, -0.28), (-1.50, -0.28), (-1.50, 1.62), (1.50, 0.02)], 0.0, 2.94, SHADE, 0.0)
    # Solid coursed STONEBLUE stepped side carriages
    n_steps = 9
    rise = 1.80 / n_steps
    run = 3.00 / n_steps
    for i in range(n_steps):
        y_front = 1.50 - i * run
        yc = y_front - run * 0.5
        z_top = (i + 1) * rise
        # Stepped outer cheek support beneath each tread edge
        b.ashlar(0.0, yc, z_top * 0.5 - 0.14, 2.96, run - 0.01, z_top + 0.22, STONEBLUE, 0.012)
        # Split bullnose stone tread blocks (3 staggered blocks per step)
        splits = [(-1.49, -0.45), (-0.43, 0.55), (0.57, 1.49)] if i % 2 == 0 else [(-1.49, -0.60), (-0.58, 0.38), (0.40, 1.49)]
        for k, (x0, x1) in enumerate(splits):
            col = LIME if (i + k) % 3 == 0 else SLATE
            b.ashlar(0.5 * (x0 + x1), yc - 0.01, z_top - 0.045, x1 - x0 - 0.01, run + 0.03, 0.09, col, 0.014, 0.004)


def build_stair_cheek_parapet(b):
    # 0.44 m wide raked stone balustrade matching exact stair_flight_3m slope (y=+1.50 z=0 -> y=-1.50 z=+1.80)
    b.ashlar(0.0, 0.0, -0.14, 0.44, 3.04, 0.28, BASALT, 0.012)
    # Coursed raked body
    b.prism_yz([(1.50, 0.0), (-1.50, 1.72), (-1.50, 2.52), (1.50, 0.80)], 0.0, 0.38, STONEBLUE, 0.012)
    b.prism_yz([(1.50, 0.78), (-1.50, 2.50), (-1.50, 2.56), (1.50, 0.84)], 0.0, 0.40, BRASS, 0.0, uv_role="fine_trim", vary=False)
    b.prism_yz([(1.50, 0.82), (-1.50, 2.54), (-1.50, 2.68), (1.50, 0.96)], 0.0, 0.44, LIME, 0.012)
    # Raked coursed stone segments parallel to the stair slope (1.72 / 3.00 = 0.573333)
    slope = 1.72 / 3.00
    for k in range(4):
        y0 = 1.48 - k * 0.74
        y1 = y0 - 0.70
        z_bot0 = 0.06 + slope * (1.50 - y0)
        z_bot1 = 0.06 + slope * (1.50 - y1)
        z_top0 = 0.74 + slope * (1.50 - y0)
        z_top1 = 0.74 + slope * (1.50 - y1)
        b.prism_yz([(y0, z_bot0), (y1, z_bot1), (y1, z_top1), (y0, z_top0)], 0.0, 0.405, SLATE if k % 2 else LIME, 0.010)
    # Lower square newel post at stair foot (y = +1.48) + pyramidal cap
    b.ashlar(0.0, 1.48, 0.46, 0.50, 0.50, 0.92, STONEBLUE, 0.014)
    b.ashlar(0.0, 1.48, 0.96, 0.54, 0.54, 0.06, BRASS, 0.004, uv_role="fine_trim", vary=False)
    b.ashlar(0.0, 1.48, 1.05, 0.56, 0.56, 0.14, LIME, 0.012)
    b.turn(0.0, 1.48, [(1.12, 0.24), (1.28, 0.02)], LIME, n=4, rot=pi / 4.0)


def build_and_export_water_spout_plume(out_dir=OUT_WATERWORKS):
    """Export 7th L1 waterworks part: smooth parabolic waterfall discharge sheet + WaterSpoutPlume.tscn."""
    m_rows = 15
    n_cols = 11
    verts = []
    uvs = []
    for i in range(m_rows):
        t = i / (m_rows - 1)
        w = 0.62 + (0.78 - 0.62) * (t * t)
        # Parabolic drop along Godot +Z (Blender -Y) and -Y_godot (Blender -Z)
        z_g = 0.48 * t
        y_g = -0.38 * (0.14 * t + 0.86 * t * t)
        arch_z = 0.016 * t * (1.0 - t)
        for j in range(n_cols):
            s = j / (n_cols - 1)
            x_g = (s - 0.5) * w
            # Gentle crowned center thickness across width
            crown = (1.0 - (2.0 * (s - 0.5)) ** 2) * (0.022 * (1.0 - 0.5 * t))
            # Blender coordinates: (X, Y=-Z_godot, Z=Y_godot)
            verts.append((x_g, -(z_g + crown), y_g + arch_z + crown * 0.45))
            uvs.append((s, 1.0 - t))

    faces = []
    for i in range(m_rows - 1):
        for j in range(n_cols - 1):
            a = i * n_cols + j
            b = a + 1
            c = (i + 1) * n_cols + j + 1
            d = (i + 1) * n_cols + j
            faces.append((a, b, d))
            faces.append((b, c, d))

    mesh = bpy.data.meshes.new("water_spout_plume")
    mesh.from_pydata(verts, [], faces)
    mesh.update()

    bm = bmesh.new()
    bm.from_mesh(mesh)
    bm.faces.ensure_lookup_table()
    degen = sum(1 for f in bm.faces if f.calc_area() < 1e-9)
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()
    assert degen == 0, f"water_spout_plume: found {degen} degenerate triangles"

    for p in mesh.polygons:
        p.use_smooth = True

    uv1 = mesh.uv_layers.new(name="UVMap")
    uv2 = mesh.uv_layers.new(name="UV2")
    for p in mesh.polygons:
        for li in p.loop_indices:
            vi = mesh.loops[li].vertex_index
            uv1.data[li].uv = uvs[vi]
            uv2.data[li].uv = uvs[vi]

    obj = bpy.data.objects.new("water_spout_plume", mesh)
    bpy.context.collection.objects.link(obj)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj

    out_dir = Path(out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=str(out_dir / "water_spout_plume.glb"),
        use_selection=True,
        export_format="GLB",
        export_materials="NONE",
        export_tangents=True,
        export_normals=True,
        export_yup=True,
    )
    print(f"EXPORTED water_spout_plume: verts={len(mesh.vertices)} tris={len(mesh.polygons)} degen={degen}")
    bpy.data.objects.remove(obj, do_unlink=True)
    bpy.data.meshes.remove(mesh)

    tscn_clean = '''[gd_scene load_steps=4 format=3]

[ext_resource type="Script" path="res://art_kit/architecture/belfry/painted_module.gd" id="1"]
[ext_resource type="PackedScene" path="res://art_kit/architecture/shoreline/kit_waterworks/water_spout_plume.glb" id="2"]
[ext_resource type="Material" path="res://art_kit/architecture/shoreline/materials/waterfall_plume.tres" id="3"]

[node name="WaterSpoutPlume" type="Node3D"]

[node name="PlumeRig" type="Node3D" parent="."]
script = ExtResource("1")
finish = ExtResource("3")

[node name="Plume" parent="PlumeRig" instance=ExtResource("2")]
'''
    (out_dir / "WaterSpoutPlume.tscn").write_text(tscn_clean, encoding="utf-8")


if __name__ == "__main__":
    bpy.ops.wm.read_factory_settings(use_empty=True)
    wanted = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    specs = [
        ("paver_flagstone_tile_3m", build_paver_flagstone_tile_3m, "flagstone"),
        ("canal_runnel_straight_3m", build_canal_runnel_straight_3m, "flagstone"),
        ("canal_junction_hub_3m", build_canal_junction_hub_3m, "flagstone"),
        ("canal_spout_lip", build_canal_spout_lip, "flagstone"),
        ("stair_flight_3m", build_stair_flight_3m, "flagstone"),
        ("stair_cheek_parapet", build_stair_cheek_parapet, "flagstone"),
    ]
    for name, fn, atlas in specs:
        if wanted and name not in wanted:
            continue
        rng.seed(name)
        sc = ShoreSculpture()
        fn(sc)
        sc.export(name, atlas=atlas, out_dir=OUT_WATERWORKS)
    if not wanted or "water_spout_plume" in wanted:
        build_and_export_water_spout_plume(OUT_WATERWORKS)
