"""Blender 4.5 | Overlook mid-distance (5) & far-distance (3) 3D assets.

Run with:
  .local/blender/Blender.app/Contents/MacOS/Blender --background --factory-startup --python tools/asset_pipeline/build_overlook_mid_far.py

Coordinate convention:
  Blender: X right/along-span, Y depth (-Y faces camera/overlook), Z up.
  glTF export (export_yup=True): Blender (x, y, z) -> Godot (x, z, -y).

Color contract (for distance_layered.gdshader / distance.gdshader):
  - GLASS = (1.0, 0.53, 0.18) ONLY on tiny warm lit window panes (R = 1.0 >= 0.956).
  - All stone/roof/cliff/mountain/cloud vertex colors stay strictly < 0.5 on Red.

Asset origins & vertical (Blender Z -> Godot Y) anchors:
  Mid (`game/art_kit/architecture/overlook/mid/`):
    1. viaduct_broken_end.glb    : Matches viaduct.glb at x=-2.5 (pier bottom z=-7.8, cap z=0, deck z=+4.16, y=±0.61).
    2. sunken_ward_a.glb         : z=0 lower terrace baseline; deep plinth skirt z=-8..+18 m (~26x20 m).
    3. sunken_ward_b.glb         : z=0 lower terrace baseline; deep plinth skirt z=-8..+22 m (~24x22 m).
    4. basalt_cliff_wall.glb     : z=0 near upper cliff shoulder; vertical z=-24..+10 m (~36x16 m).
    5. canyon_buttress.glb       : z=0 top plateau for overlook platforms; vertical z=-26..+2 m (~24x24 m).
  Far (`game/art_kit/architecture/overlook/far/`):
    6. collapsed_cathedral_spire.glb : z=0 nave floor terrace; cliff skirt z=-18..+76 m (~48x36 m).
    7. horizon_mountain_ring.glb     : Centered (0,0,0), inner R~330-360m, outer R~440-480m, base z=-80m,
                                       broad canyon opening around vista azimuth atan2(0.94, 0.32)=+1.24 rad.
    8. valley_cloud_sea.glb          : Centered (0,0,0), radius ~420 m, waves z=±2.2 m, +Z (+Y Godot) normals.
"""

from math import atan2, cos, exp, pi, sin, sqrt, tau
from pathlib import Path
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector, noise

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_belfry as kit
from build_belfry import Sculpture, rng

ROOT = Path(__file__).resolve().parents[2] / "game/art_kit/architecture/overlook"
MID_DIR = ROOT / "mid"
FAR_DIR = ROOT / "far"

# Strictly < 0.5 on Red (even after Sculpture.solid's max 1.07 random multiplier)
INK = (0.045, 0.065, 0.105)
SHADE = (0.048, 0.068, 0.100)
ROOF = (0.075, 0.110, 0.165)
SLATE_DARK = (0.095, 0.132, 0.185)
STONEBLUE = (0.145, 0.180, 0.235)
LIME_MID = (0.280, 0.310, 0.340)
CREST_MIST = (0.135, 0.168, 0.222)

# Only for tiny recessed amber windows (triggers step(0.956, COLOR.r))
GLASS = (1.0, 0.53, 0.18)


def _clamp(val, lo, hi):
    return max(lo, min(hi, val))


def _lerp_col(a, b, t):
    t = _clamp(t, 0.0, 1.0)
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t)


class OverlookSculpture(Sculpture):
    """Extends kit.Sculpture with rotated blocks, hollow arches, smooth vertex colors, and export checks."""

    def __init__(self):
        super().__init__()
        self.vert_colors = {}

    def broken_crown_arc(self, x, y, z, r, side, h, t_end, col, w, depth, steps=10):
        """Two-centered lancet arch starting from the CROWN (t=1) down to t_end."""
        path = []
        for i in range(steps + 1):
            t = 1.0 - (1.0 - t_end) * (i / steps)
            path.append((x + side * r * (1.0 - t * t), z + h * r * t))
        self.fillet(path, y, w, depth, col)

    def crag_wedge(self, cx, cy, z_bot, z_top, rx, ry, yaw=0.0, col=SLATE_DARK, taper=0.55, n=6):
        """Multi-faceted rock spur/wedge (bevel=0) instead of rectangular bricks."""
        rot = Matrix.Rotation(yaw, 3, "Z")
        rings = []
        for z_lvl, sc in [(z_bot, 1.0), ((z_bot + z_top) * 0.55, 0.85), (z_top, taper)]:
            ring = []
            for i in range(n):
                a = tau * i / n
                jitter = 1.0 + 0.18 * sin(a * 3.0 + cx * 0.7) + 0.12 * cos(a * 5.0 + cy * 0.5)
                lx = rx * sc * jitter * cos(a)
                ly = ry * sc * jitter * sin(a)
                pz = z_lvl + (0.25 * (z_top - z_bot) * sin(a * 2.0 + yaw) if z_lvl == z_top else 0.0)
                p = Vector((cx, cy, 0.0)) + rot @ Vector((lx, ly, pz))
                ring.append(tuple(p))
            rings.append(ring)
        self.sweep(rings, col, bevel=0)

    def box_rot(self, cx, cy, cz, w, d, h, rx=0.0, ry=0.0, rz=0.0, col=STONEBLUE, chamfer=0):
        """Add an oriented box centered at (cx, cy, cz) with Euler XYZ rotations in radians."""
        hx, hy, hz = w * 0.5, d * 0.5, h * 0.5
        local_verts = [
            Vector((-hx, -hy, -hz)),
            Vector((hx, -hy, -hz)),
            Vector((hx, hy, -hz)),
            Vector((-hx, hy, -hz)),
            Vector((-hx, -hy, hz)),
            Vector((hx, -hy, hz)),
            Vector((hx, hy, hz)),
            Vector((-hx, hy, hz)),
        ]
        rot = Euler((rx, ry, rz), "XYZ").to_matrix()
        center = Vector((cx, cy, cz))
        verts = [tuple(center + rot @ v) for v in local_verts]
        faces = [
            (0, 3, 2, 1),
            (4, 5, 6, 7),
            (0, 1, 5, 4),
            (1, 2, 6, 5),
            (2, 3, 7, 6),
            (3, 0, 4, 7),
        ]
        self.solid(verts, faces, col, chamfer)

    def tapered_column(self, cx, cy, z0, z1, r0, r1, n=6, rot=0.0, col=INK, tilt_x=0.0, tilt_y=0.0, top_tilt=(0.0, 0.0)):
        """Add a polygonal column (bevel=0) from z0 to z1 with optional shaft tilt and cleaved top."""
        ring0 = []
        ring1 = []
        dx_bot = (z1 - z0) * tilt_x
        dy_bot = (z1 - z0) * tilt_y
        for i in range(n):
            a = tau * i / n + rot
            ca, sa = cos(a), sin(a)
            ring0.append((cx + r0 * ca, cy + r0 * sa, z0))
            dz_top = top_tilt[0] * (r1 * ca) + top_tilt[1] * (r1 * sa)
            ring1.append((cx + dx_bot + r1 * ca, cy + dy_bot + r1 * sa, z1 + dz_top))
        self.sweep([ring0, ring1], col, bevel=0)

    def closed_ring_wall(self, stations, vert_cols_per_ring_pt):
        """Connect a 360-degree closed loop of cross-section rings into a true closed 2-manifold."""
        m = len(stations)
        k = len(stations[0])
        base_idx = len(self.v)
        verts = []
        for j in range(m):
            for i in range(k):
                idx = base_idx + j * k + i
                verts.append(stations[j][i])
                self.vert_colors[idx] = vert_cols_per_ring_pt(j, i, stations[j][i])
        faces = []
        for j in range(m):
            j_next = (j + 1) % m
            for i in range(k):
                i_next = (i + 1) % k
                v00 = j * k + i
                v10 = j_next * k + i
                v11 = j_next * k + i_next
                v01 = j * k + i_next
                faces.append((v00, v10, v11, v01))
        self.solid(verts, faces, INK, chamfer=0)

    def export(self, name, force_up_normals=False):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.v, [], self.faces)
        mesh.update()

        paint = mesh.color_attributes.new(name="Pigment", type="FLOAT_COLOR", domain="POINT")
        for poly, color in zip(mesh.polygons, self.colors):
            for i in poly.vertices:
                paint.data[i].color = (*color, 1.0)
        for i, c in self.vert_colors.items():
            paint.data[i].color = (*c, 1.0)

        bm = bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))

        if force_up_normals and bm.faces:
            bm.normal_update()
            avg_nz = sum(f.normal.z for f in bm.faces) / len(bm.faces)
            if avg_nz < 0.0:
                bmesh.ops.reverse_faces(bm, faces=list(bm.faces))
                bm.normal_update()

        bm.verts.index_update()
        groups = {}
        for edge in bm.edges:
            k0 = self.bevel[edge.verts[0].index]
            k1 = self.bevel[edge.verts[1].index]
            k = min(k0, k1) if (k0 and k1) else 0
            if k:
                groups.setdefault(k, []).append(edge)
        for k, edges in groups.items():
            bmesh.ops.bevel(bm, geom=edges, affect="EDGES", offset=k, segments=1, clamp_overlap=True)

        bmesh.ops.triangulate(bm, faces=list(bm.faces))
        bm.to_mesh(mesh)
        bm.free()

        uv = mesh.uv_layers.new(name="Stone")
        for p in mesh.polygons:
            axis = max(range(3), key=lambda i: abs(p.normal[i]))
            for li in p.loop_indices:
                v = mesh.vertices[mesh.loops[li].vertex_index].co
                uv.data[li].uv = (v[(axis + 1) % 3] * 0.37, v[(axis + 2) % 3] * 0.37)

        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        mesh.color_attributes.active_color = mesh.color_attributes["Pigment"]

        out_path = kit.OUT / f"{name}.glb"
        bpy.ops.export_scene.gltf(
            filepath=str(out_path),
            use_selection=True,
            export_format="GLB",
            export_vertex_color="ACTIVE",
            export_materials="NONE",
            export_all_vertex_colors=True,
            export_tangents=True,
            export_normals=True,
            export_yup=True,
        )

        xs = [v.co.x for v in mesh.vertices]
        ys = [v.co.y for v in mesh.vertices]
        zs = [v.co.z for v in mesh.vertices]
        col_layer = mesh.color_attributes["Pigment"].data
        rs = [col_layer[i].color[0] for i in range(len(mesh.vertices))]
        stone_max_r = max((r for r in rs if r < 0.9), default=0.0)
        glass_count = sum(1 for r in rs if r >= 0.956)
        size_kb = out_path.stat().st_size / 1024.0
        polys = len(mesh.polygons)

        print(
            f"[EXPORT] {out_path.relative_to(ROOT.parents[2])} | polys={polys} | size={size_kb:.1f} KB | "
            f"Blender BBox X[{min(xs):.2f},{max(xs):.2f}] Y[{min(ys):.2f},{max(ys):.2f}] Z[{min(zs):.2f},{max(zs):.2f}] | "
            f"Godot BBox X[{min(xs):.2f},{max(xs):.2f}] Y[{min(zs):.2f},{max(zs):.2f}] Z[{-max(ys):.2f},{-min(ys):.2f}] | "
            f"stone_max_R={stone_max_r:.3f}, glass_verts={glass_count}"
        )

        bpy.data.objects.remove(obj, do_unlink=True)
        bpy.data.meshes.remove(mesh)


# ---------------------------------------------------------------------------
# Shared architectural helpers (bevel=0 for mid/far clusters)
# ---------------------------------------------------------------------------

def _gable_building(b, cx, cy, z_base, w, d, wall_h, roof_h, yaw=0.0,
                    wall_col=STONEBLUE, roof_col=ROOF, trim_col=LIME_MID,
                    buttresses=True, collapse_side=0, n_glass=1, chimney=False):
    """Gothic ruined building with deep skirt, optional buttresses, gable roof, and sparse GLASS slits."""
    rot = Matrix.Rotation(yaw, 3, "Z")

    def place_box(lx, ly, lz, bw, bd, bh, col, rx=0.0, ry=0.0, rz=0.0):
        p = Vector((cx, cy, 0.0)) + rot @ Vector((lx, ly, lz))
        b.box_rot(p.x, p.y, p.z, bw, bd, bh, rx=rx, ry=ry, rz=yaw + rz, col=col, chamfer=0)

    def place_prism(pts_xz, ly, depth, col):
        v0 = []
        v1 = []
        for lx, lz in pts_xz:
            p0 = Vector((cx, cy, 0.0)) + rot @ Vector((lx, ly - depth * 0.5, lz))
            p1 = Vector((cx, cy, 0.0)) + rot @ Vector((lx, ly + depth * 0.5, lz))
            v0.append(tuple(p0))
            v1.append(tuple(p1))
        b.sweep([v0, v1], col, bevel=0)

    # Core wall block
    place_box(0.0, 0.0, z_base + wall_h * 0.5, w, d, wall_h, wall_col)
    # Cornice band
    place_box(0.0, 0.0, z_base + wall_h - 0.15, w + 0.25, d + 0.25, 0.35, trim_col)

    # Steep gable roof (partially collapsed if collapse_side != 0)
    if collapse_side == 0:
        place_prism([(-w * 0.54, z_base + wall_h), (w * 0.54, z_base + wall_h), (0.0, z_base + wall_h + roof_h)],
                    0.0, d + 0.35, roof_col)
        # Gable end trim on -Y front
        place_prism([(-w * 0.52, z_base + wall_h), (0.0, z_base + wall_h + roof_h + 0.18),
                     (w * 0.52, z_base + wall_h), (0.0, z_base + wall_h + roof_h - 0.35)],
                    -d * 0.5 - 0.08, 0.26, trim_col)
    else:
        # Intact half-roof + broken jagged end
        intact_d = d * 0.58
        shift_y = -collapse_side * (d * 0.21)
        place_prism([(-w * 0.54, z_base + wall_h), (w * 0.54, z_base + wall_h), (0.0, z_base + wall_h + roof_h)],
                    shift_y, intact_d, roof_col)
        # Exposed broken gable wall/rafter ribs on the collapsed end
        for k in (-0.28, 0.0, 0.28):
            place_box(k * w, collapse_side * d * 0.25, z_base + wall_h + roof_h * 0.35,
                      0.24, d * 0.42, 0.32, trim_col, rx=collapse_side * 0.35)
        place_prism([(-w * 0.5, z_base + wall_h), (w * 0.5, z_base + wall_h),
                     (w * 0.15, z_base + wall_h + roof_h * 0.72), (-w * 0.25, z_base + wall_h + roof_h * 0.55)],
                    collapse_side * (d * 0.48), 0.38, wall_col)

    # Stepped buttresses on flanks
    if buttresses:
        nb = max(2, int(d / 3.2))
        for j in range(nb):
            by = -d * 0.4 + (j / max(1, nb - 1)) * (d * 0.8) if nb > 1 else 0.0
            for sx in (-1, 1):
                bx = sx * (w * 0.5 + 0.32)
                place_box(bx, by, z_base + wall_h * 0.36, 0.75, 0.68, wall_h * 0.72, wall_col)
                place_box(bx * 0.96, by, z_base + wall_h * 0.78, 0.52, 0.56, wall_h * 0.26, trim_col)
                place_box(bx * 0.94, by, z_base + wall_h + 0.45, 0.36, 0.36, 0.9, trim_col)

    # Lancet blind recesses & sparse warm GLASS slits on -Y and +X/-X faces
    slots = [
        (-w * 0.22, -d * 0.5 - 0.05, z_base + wall_h * 0.62, 0.34, 0.14, 1.45),
        (w * 0.22, -d * 0.5 - 0.05, z_base + wall_h * 0.62, 0.34, 0.14, 1.45),
        (0.0, -d * 0.5 - 0.05, z_base + wall_h + roof_h * 0.36, 0.38, 0.14, 1.25),
    ]
    rng.shuffle(slots)
    for idx, (sx, sy, sz, sw, sd, sh) in enumerate(slots):
        col = GLASS if idx < n_glass else INK
        place_box(sx, sy, sz, sw, sd, sh, col)

    # Slender chimney spire
    if chimney:
        cx_l = rng.choice([-1, 1]) * w * 0.28
        cy_l = rng.uniform(-d * 0.25, d * 0.25)
        ch_h = roof_h + rng.uniform(1.6, 3.4)
        place_box(cx_l, cy_l, z_base + wall_h + ch_h * 0.5, 0.65, 0.65, ch_h, wall_col)
        place_box(cx_l, cy_l, z_base + wall_h + ch_h + 0.15, 0.85, 0.85, 0.32, trim_col)


def _pointed_arcade_row(b, x0, x1, y, z_bot, z_top, depth, n_bays, pier_col=STONEBLUE, trim_col=LIME_MID, recess_col=INK):
    """Row of pointed gothic retaining arches along X."""
    span = (x1 - x0) / n_bays
    pier_w = span * 0.28
    arch_h = (z_top - z_bot) * 0.52
    spring_z = z_top - arch_h - 0.55
    # Back retaining wall inside the recesses
    b.ashlar((x0 + x1) * 0.5, y + depth * 0.25, (z_bot + z_top) * 0.5, x1 - x0, depth * 0.5, z_top - z_bot, recess_col, 0)
    # Continuous lintel/cornice above arches
    b.ashlar((x0 + x1) * 0.5, y, z_top - 0.25, x1 - x0 + 0.4, depth + 0.25, 0.5, trim_col, 0)
    for i in range(n_bays + 1):
        px = x0 + i * span
        b.ashlar(px, y, (z_bot + spring_z) * 0.5, pier_w, depth, spring_z - z_bot, pier_col, 0)
        b.ashlar(px, y, spring_z + 0.12, pier_w * 1.22, depth + 0.18, 0.24, trim_col, 0)
    for i in range(n_bays):
        cx = x0 + (i + 0.5) * span
        r = (span - pier_w) * 0.5
        for s in (-1, 1):
            for k in range(5):
                t0, t1 = k / 5.0, (k + 1) / 5.0
                ax0 = cx + s * r * (1.0 - t0 * t0)
                ax1 = cx + s * r * (1.0 - t1 * t1)
                az0 = spring_z + arch_h * t0
                az1 = spring_z + arch_h * t1
                b.prism([(ax0, az0), (ax1, az1), (ax1, z_top - 0.5), (ax0, z_top - 0.5)], y - depth * 0.12, depth * 0.76, pier_col)


# ---------------------------------------------------------------------------
# MID ASSET 1: viaduct_broken_end.glb
# ---------------------------------------------------------------------------

def viaduct_broken_end(b):
    """Matches viaduct.glb at x=-2.5 (pier bottom -7.8, cap z=0, deck z=+4.16) and collapses raggedly toward +X."""
    # 1. Left intact pier matching viaduct.glb (x in [-2.50, -2.03], z in [-7.80, 0.00])
    b.ashlar(-2.265, 0.0, -3.9, 0.47, 1.01, 7.8, STONEBLUE, 0.02)
    b.ashlar(-2.28, 0.0, -0.11, 0.50, 1.22, 0.23, LIME_MID, 0.015)

    # 2. Left pointed half-arch & spandrel (matching viaduct.glb)
    for j in range(12):
        t = j / 12.0
        u = (j + 1) / 12.0
        a = -2.03 * (1.0 - t * t)
        c = -2.03 * (1.0 - u * u)
        b.prism([(a, 2.93 * t), (c, 2.93 * u), (c, 3.28), (a, 3.28)], 0.0, 0.84, STONEBLUE, 0.012)
    for y_rib in (-0.46, 0.46):
        b.arc(0.0, y_rib, 0.0, 2.03, -1, 2.93 / 2.03, 1.0, LIME_MID, 0.154, 0.15)

    # 3. Intact stringcourse from x=-2.50 to x=+0.15, then fractured end
    b.ashlar(-1.175, 0.0, 3.41, 2.65, 1.08, 0.30, LIME_MID, 0.015)
    b.box_rot(0.36, -0.02, 3.33, 0.48, 0.98, 0.28, rx=0.05, ry=0.22, rz=0.04, col=LIME_MID, chamfer=0.015)
    b.box_rot(0.68, 0.05, 3.16, 0.34, 0.82, 0.24, rx=-0.08, ry=0.41, rz=-0.06, col=STONEBLUE, chamfer=0.012)

    # 4. Spandrel arcade pillars (first 9 intact matching viaduct.glb, then sheared/tilted)
    for j in range(9):
        b.ashlar(-2.4 + j * 0.316, 0.0, 3.84, 0.19, 0.83, 0.58, STONEBLUE, 0.01)
    b.box_rot(-2.4 + 9 * 0.316 + 0.05, -0.02, 3.74, 0.18, 0.78, 0.44, rx=0.06, ry=0.26, rz=0.05, col=STONEBLUE, chamfer=0.01)

    # 5. Roadway deck (z=4.16, h=0.12, d=0.96) intact to x=+0.05, then sheared slabs over abyss
    b.ashlar(-1.225, 0.0, 4.16, 2.55, 0.96, 0.12, STONEBLUE, 0.012)
    # Broken parapet curb stones along left intact deck
    for j in range(6):
        if j != 4:
            for sy in (-0.41, 0.41):
                b.ashlar(-2.35 + j * 0.42, sy, 4.29, 0.36, 0.13, 0.14, LIME_MID, 0.01)

    # Sheared cantilevered & collapsing deck slabs (x=+0.05..+1.35)
    b.box_rot(0.28, 0.0, 4.07, 0.52, 0.92, 0.13, rx=0.04, ry=0.24, rz=0.03, col=STONEBLUE, chamfer=0.015)
    b.box_rot(0.72, -0.04, 3.85, 0.46, 0.80, 0.12, rx=-0.07, ry=0.48, rz=-0.05, col=LIME_MID, chamfer=0.012)
    b.box_rot(1.12, 0.06, 3.48, 0.38, 0.62, 0.12, rx=0.12, ry=0.72, rz=0.09, col=STONEBLUE, chamfer=0.012)

    # 6. Exposed broken right-side arch ribs & hanging voussoirs over the abyss
    # Start directly at the CROWN (t=1.0: x=0, z=2.93) and shear off downward to t=0.60..0.72
    for y_rib, t_end in [(-0.46, 0.64), (0.0, 0.56), (0.46, 0.70)]:
        b.broken_crown_arc(0.0, y_rib, 0.0, 2.03, 1, 2.93 / 2.03, t_end, LIME_MID, 0.15, 0.15)
    # Fractured hanging voussoir blocks from the broken right arch
    for k in range(5):
        t = 1.0 - k * 0.055
        u = t - 0.052
        vx0 = 2.03 * (1.0 - t * t)
        vx1 = 2.03 * (1.0 - u * u)
        vz0 = 2.93 * t
        vz1 = 2.93 * u
        depth_v = 0.82 - k * 0.08
        b.prism([(vx0, vz0), (vx1, vz1), (vx1, vz1 + 0.34), (vx0, vz0 + 0.36)], 0.0, depth_v, STONEBLUE, 0.015)
    # Jutting reinforcement stone tie-blocks along fractured cross-section
    for z_j, y_j, x_j, w_j in [(3.1, -0.25, 0.35, 0.55), (3.55, 0.22, 0.48, 0.48), (2.75, 0.0, 0.82, 0.42)]:
        b.box_rot(x_j, y_j, z_j, w_j, 0.24, 0.20, rx=0.03, ry=0.14, rz=0.05, col=ROOF, chamfer=0.012)

    # 7. Toppled stump pier below on right side (x ~ +2.265, z=-7.80..-3.55)
    b.ashlar(2.265, 0.0, -5.95, 0.48, 1.02, 3.70, STONEBLUE, 0.02)
    # Jagged stepped top courses of stump pier
    b.ashlar(2.18, -0.14, -3.95, 0.30, 0.68, 0.38, STONEBLUE, 0.015)
    b.ashlar(2.36, 0.18, -3.72, 0.24, 0.52, 0.42, LIME_MID, 0.015)
    # Toppled upper pier segment resting diagonally beside/atop the stump
    b.box_rot(1.78, 0.08, -5.65, 0.46, 0.94, 2.35, rx=0.14, ry=-0.88, rz=0.18, col=STONEBLUE, chamfer=0.02)
    b.box_rot(1.22, -0.22, -6.95, 0.50, 1.10, 0.95, rx=-0.22, ry=1.12, rz=-0.35, col=LIME_MID, chamfer=0.02)
    # Fallen masonry rubble blocks at stump foot
    for rx_p, ry_p, rz_p, rw in [(1.55, 0.32, -7.45, 0.42), (2.36, -0.24, -7.48, 0.34), (1.92, -0.34, -7.40, 0.34)]:
        b.box_rot(rx_p, ry_p, rz_p, rw, rw * 0.9, rw * 0.7,
                  rx=rng.uniform(-0.4, 0.4), ry=rng.uniform(-0.4, 0.4), rz=rng.uniform(0, tau),
                  col=INK if rng.random() < 0.4 else STONEBLUE, chamfer=0.015)


# ---------------------------------------------------------------------------
# MID ASSET 2: sunken_ward_a.glb
# ---------------------------------------------------------------------------

def sunken_ward_a(b):
    """~26x20 m ruined gothic ward, z=-8..+18 m (z=0 terrace baseline, 6-8 sparse GLASS slits)."""
    # 1. Deep stepped foundation plinth & retaining bastion skirt (z = -8.0 .. +1.5)
    b.ashlar(0.0, 0.5, -4.0, 25.0, 18.5, 8.0, INK, 0)
    b.ashlar(-0.5, -0.5, -2.5, 22.5, 16.0, 5.4, STONEBLUE, 0)
    b.ashlar(0.0, 1.2, 0.2, 18.5, 13.0, 3.6, STONEBLUE, 0)
    # Retaining buttress ribs dipping into fog sea
    for bx in (-11.0, -7.2, -3.5, 0.5, 4.5, 8.5, 11.5):
        b.ashlar(bx, -8.5, -3.5, 1.35, 2.6, 9.0, SLATE_DARK, 0)
        b.ashlar(bx, -8.1, 1.1, 1.45, 2.2, 0.35, LIME_MID, 0)
    _pointed_arcade_row(b, -10.5, 9.5, -7.6, -7.8, 0.2, 1.6, 5, STONEBLUE, LIME_MID, INK)

    # 2. Hero Ruined Chapel Hall (center-back, peak z ~ +18 m)
    _gable_building(b, -0.8, 2.4, 1.8, w=6.8, d=11.5, wall_h=8.2, roof_h=4.8, yaw=0.05,
                    wall_col=STONEBLUE, roof_col=ROOF, trim_col=LIME_MID,
                    buttresses=True, collapse_side=1, n_glass=2, chimney=False)
    # Chapel narrow bellcote / chimney spire reaching z = +18.0 m
    b.ashlar(-0.8, -1.8, 14.2, 2.2, 2.0, 4.4, STONEBLUE, 0)
    b.ashlar(-0.8, -2.82, 14.5, 0.42, 0.16, 1.6, GLASS, 0)
    b.prism([(-1.95, 16.4), (0.35, 16.4), (-0.8, 18.05)], -1.8, 2.1, ROOF)

    # 3. Tall Narrow Gable Townhouse (west terrace, z=0..+14.8 m)
    _gable_building(b, -8.4, -1.8, 0.0, w=4.8, d=7.8, wall_h=8.8, roof_h=4.6, yaw=-0.08,
                    wall_col=SLATE_DARK, roof_col=ROOF, trim_col=LIME_MID,
                    buttresses=False, collapse_side=0, n_glass=1, chimney=True)

    # 4. Polygonal Apse / Watch Wing (east terrace, z=-1..+13.8 m)
    b.turn(8.2, 1.2, [(-8.0, 3.6), (0.0, 3.2), (8.2, 2.9), (8.6, 3.15), (9.0, 2.9)], STONEBLUE, 8)
    b.turn(8.2, 1.2, [(9.0, 3.25), (11.2, 1.8), (13.8, 0.05)], ROOF, 8)
    b.ashlar(8.2, -1.72, 6.2, 0.36, 0.18, 1.35, GLASS, 0)
    b.ashlar(10.6, 0.5, 5.4, 0.18, 0.36, 1.2, GLASS, 0)

    # 5. Companion Ruined Row Houses & Broken Cloister Wall (front/flanks)
    _gable_building(b, -5.6, -4.6, 0.0, w=4.4, d=5.6, wall_h=6.2, roof_h=3.6, yaw=0.12,
                    wall_col=STONEBLUE, roof_col=ROOF, trim_col=LIME_MID,
                    buttresses=False, collapse_side=-1, n_glass=1, chimney=True)
    _gable_building(b, 4.2, -4.2, 0.0, w=4.8, d=6.2, wall_h=6.8, roof_h=3.9, yaw=-0.10,
                    wall_col=SLATE_DARK, roof_col=ROOF, trim_col=LIME_MID,
                    buttresses=True, collapse_side=0, n_glass=1, chimney=True)
    _gable_building(b, 8.8, -4.5, -0.5, w=4.0, d=5.2, wall_h=5.6, roof_h=3.2, yaw=0.18,
                    wall_col=STONEBLUE, roof_col=ROOF, trim_col=LIME_MID,
                    buttresses=False, collapse_side=1, n_glass=1, chimney=False)
    # Rear ruined wing for depth silhouette
    _gable_building(b, -6.5, 5.4, 1.2, w=5.2, d=6.4, wall_h=7.0, roof_h=4.1, yaw=0.06,
                    wall_col=INK, roof_col=ROOF, trim_col=STONEBLUE,
                    buttresses=False, collapse_side=1, n_glass=0, chimney=True)


# ---------------------------------------------------------------------------
# MID ASSET 3: sunken_ward_b.glb
# ---------------------------------------------------------------------------

def sunken_ward_b(b):
    """~24x22 m companion district, z=-8..+22 m (gatehouse/belfry tower, retaining arches, cloister)."""
    # 1. Deep Terraced Foundation & Retaining Arches (z = -8.0 .. +2.5)
    b.ashlar(0.0, 0.8, -4.0, 23.5, 20.5, 8.0, INK, 0)
    b.ashlar(-1.0, 1.2, 0.8, 19.5, 16.5, 3.4, STONEBLUE, 0)
    _pointed_arcade_row(b, -10.2, 10.2, -9.0, -8.0, 2.2, 2.2, 5, STONEBLUE, LIME_MID, INK)
    # Stepped side terrace bastion on east
    _pointed_arcade_row(b, 1.5, 10.5, -4.5, 1.8, 5.2, 1.8, 3, SLATE_DARK, LIME_MID, INK)

    # 2. Ruined Gatehouse / Belfry Tower (dominant tower reaching z = +22.0 m)
    tx, ty = -4.2, 0.5
    b.ashlar(tx, ty, 3.0, 5.4, 5.4, 16.0, STONEBLUE, 0)
    # Corner pilaster buttresses
    for sx in (-1, 1):
        for sy in (-1, 1):
            b.ashlar(tx + sx * 2.55, ty + sy * 2.55, 4.2, 0.95, 0.95, 18.0, SLATE_DARK, 0)
            b.ashlar(tx + sx * 2.45, ty + sy * 2.45, 14.5, 0.72, 0.72, 3.2, LIME_MID, 0)
    # Belfry chamber & tall louvre arches
    b.ashlar(tx, ty, 13.8, 4.9, 4.9, 4.6, STONEBLUE, 0)
    b.ashlar(tx, ty, 16.2, 5.5, 5.5, 0.48, LIME_MID, 0)
    for sx in (-1.1, 1.1):
        b.ashlar(tx + sx, ty - 2.48, 13.6, 0.65, 0.24, 2.4, INK, 0)
        b.ashlar(tx + sx, ty - 2.52, 10.2, 0.34, 0.16, 1.35, GLASS if sx > 0 else INK, 0)
    b.ashlar(tx - 2.48, ty, 13.6, 0.24, 0.85, 2.4, INK, 0)
    b.ashlar(tx + 2.48, ty, 12.2, 0.24, 0.42, 1.4, GLASS, 0)
    # Broken upper belfry parapet & tall partially-sheared slate spire to z=+22.0 m
    b.ashlar(tx - 1.4, ty - 2.2, 16.8, 2.2, 0.65, 1.1, STONEBLUE, 0)
    b.ashlar(tx + 1.5, ty + 2.1, 16.9, 2.0, 0.65, 1.3, STONEBLUE, 0)
    b.turn(tx, ty, [(16.3, 3.1), (18.8, 1.6), (22.0, 0.06)], ROOF, 4, rot=pi * 0.25)
    # Exposed shattered spire framing timbers/ribs on +X side
    b.box_rot(tx + 1.2, ty - 0.8, 18.2, 0.28, 0.28, 3.6, rx=0.18, ry=-0.35, col=LIME_MID, chamfer=0)

    # 3. Cloister Arcade Wing (east-front, z=+2..+12.5 m)
    _gable_building(b, 5.4, -1.6, 2.4, w=9.2, d=5.0, wall_h=6.2, roof_h=3.6, yaw=-0.04,
                    wall_col=STONEBLUE, roof_col=ROOF, trim_col=LIME_MID,
                    buttresses=True, collapse_side=1, n_glass=2, chimney=False)
    # Cloister arcade openings along -Y face
    for i in range(4):
        ax = 2.4 + i * 2.0
        b.ashlar(ax, -4.15, 4.8, 1.15, 0.32, 3.2, INK, 0)
    # Ruined octagonal stair turret attached to cloister (z = +14.2 m)
    b.turn(1.2, -3.6, [(-4.0, 1.75), (9.5, 1.45), (10.0, 1.65), (11.2, 1.45)], SLATE_DARK, 8)
    b.turn(1.2, -3.6, [(11.2, 1.65), (14.2, 0.05)], ROOF, 8)
    b.ashlar(1.2, -5.08, 7.6, 0.28, 0.16, 1.05, GLASS, 0)

    # 4. Companion Guildhall & Ruined Houses (west & rear)
    _gable_building(b, 4.8, 5.2, 2.2, w=7.6, d=6.8, wall_h=8.4, roof_h=4.9, yaw=0.09,
                    wall_col=SLATE_DARK, roof_col=ROOF, trim_col=LIME_MID,
                    buttresses=True, collapse_side=0, n_glass=2, chimney=True)
    _gable_building(b, -6.8, -5.6, 0.0, w=4.6, d=5.8, wall_h=6.8, roof_h=3.8, yaw=-0.12,
                    wall_col=STONEBLUE, roof_col=ROOF, trim_col=LIME_MID,
                    buttresses=False, collapse_side=-1, n_glass=1, chimney=True)
    _gable_building(b, -4.5, 6.8, 2.0, w=5.6, d=5.4, wall_h=7.2, roof_h=4.0, yaw=0.05,
                    wall_col=INK, roof_col=ROOF, trim_col=STONEBLUE,
                    buttresses=False, collapse_side=1, n_glass=0, chimney=True)


# ---------------------------------------------------------------------------
# MID ASSET 4: basalt_cliff_wall.glb
# ---------------------------------------------------------------------------

def basalt_cliff_wall(b):
    """~36x16 m monumental stepped & fractured dark basalt cliff wall (z=-24..+9 m, bevel=0, no skinny spikes)."""
    # 1. Broad organic stepped cliff massifs forming undulating rocky crest (no boxy horizon rectangles!)
    massif_count = 11
    for m in range(massif_count):
        u = m / (massif_count - 1)
        mx = -15.5 + u * 31.0 + rng.uniform(-0.8, 0.8)
        my = rng.uniform(-0.6, 2.6)
        peak = 2.8 + 4.4 * sin(u * pi) + 1.8 * cos(u * tau * 1.2) + rng.uniform(-1.5, 1.6)
        rx = rng.uniform(3.2, 4.8)
        ry = rng.uniform(3.4, 5.2)
        col = INK if m % 3 == 0 else (SLATE_DARK if m % 2 == 0 else ROOF)
        b.crag_wedge(mx, my, -24.0, peak, rx=rx, ry=ry, yaw=rng.uniform(0.0, tau),
                     col=col, taper=rng.uniform(0.58, 0.78), n=7)

    # 2. Broad interlocking columnar basalt buttress ribs (wide sturdy prisms, stepping organically down the face)
    n_cols = 42
    for i in range(n_cols):
        u = i / (n_cols - 1)
        x = -16.8 + u * 33.6 + rng.uniform(-0.55, 0.55)
        tier = i % 3
        y = -3.8 + tier * 1.9 + rng.uniform(-0.7, 0.7)
        arch_prof = 3.8 * sin(u * pi) + 1.6 * cos(u * tau * 1.4)
        z_top = 0.8 + arch_prof - tier * 1.8 + rng.uniform(-2.2, 1.6)
        if tier == 0:
            z_top -= rng.uniform(2.8, 6.2)
        z_top = _clamp(z_top, -10.0, 7.6)

        r_base = rng.uniform(1.55, 2.65)
        r_top = r_base * rng.uniform(0.76, 0.94)
        sides = 6 if (i % 3 != 0) else 7
        col = INK if (i % 4 == 0) else (SLATE_DARK if tier == 0 else (ROOF if i % 2 == 0 else STONEBLUE))
        b.tapered_column(x, y, -24.0, z_top, r_base, r_top, n=sides,
                         rot=rng.uniform(0.0, tau), col=col,
                         tilt_x=rng.uniform(-0.02, 0.02), tilt_y=rng.uniform(-0.02, 0.02),
                         top_tilt=(rng.uniform(-0.18, 0.18), rng.uniform(-0.18, 0.18)))

    # 3. Bold projecting stratified basalt ledges & shoulder crags
    for j in range(24):
        lx = rng.uniform(-15.5, 15.5)
        ly = rng.uniform(-5.2, 1.6)
        lz = rng.uniform(-18.0, 3.8)
        lh = rng.uniform(2.4, 5.2)
        col = STONEBLUE if lz > 1.2 else (ROOF if j % 2 == 0 else SLATE_DARK)
        b.crag_wedge(lx, ly, lz - lh * 0.5, lz + lh * 0.5,
                     rx=rng.uniform(2.2, 4.2), ry=rng.uniform(1.8, 3.4),
                     yaw=rng.uniform(0, tau), col=col, taper=rng.uniform(0.55, 0.82), n=6)


# ---------------------------------------------------------------------------
# MID ASSET 5: canyon_buttress.glb
# ---------------------------------------------------------------------------

def canyon_buttress(b):
    """~24x24 m tapering rocky promontory spur (z=-26..+2 m, z=0 top plateau, bevel=0)."""
    # 1. Level-topped central plateau cap at z = 0.0 (so overlook platforms sit firmly atop it)
    # Tapering stepped octagonal/polygonal strata descending to z = -26.0 m
    strata = [
        (-26.0, 5.2, 5.8, INK),
        (-21.0, 6.8, 7.4, INK),
        (-16.0, 8.4, 8.8, SLATE_DARK),
        (-11.0, 9.6, 9.8, ROOF),
        (-6.0, 10.6, 10.4, SLATE_DARK),
        (-2.2, 11.2, 10.8, STONEBLUE),
        (0.0, 10.2, 9.8, STONEBLUE),
    ]
    rings = []
    for z_lvl, rx, ry, _col in strata:
        ring = []
        n_seg = 12
        for i in range(n_seg):
            a = tau * i / n_seg
            # Elongate slightly toward -Y (promontory jutting into valley)
            jut = 1.18 if sin(a) < -0.2 else 1.0
            noise_r = 1.0 + 0.14 * sin(a * 3.0 + z_lvl * 0.2) + 0.08 * cos(a * 5.0)
            px = rx * noise_r * cos(a)
            py = ry * jut * noise_r * sin(a)
            pz = z_lvl if z_lvl == 0.0 else z_lvl + rng.uniform(-0.45, 0.45)
            ring.append((px, py, pz))
        rings.append(ring)
    # Build banded sweeps so each strata tier has rich chiaroscuro color contrast
    for idx in range(len(rings) - 1):
        b.sweep([rings[idx], rings[idx + 1]], strata[idx + 1][3], bevel=0)

    # Firm flat central stone platform crown at z = 0.0 (max z = 0.0 inside central 14x14 m footprint)
    b.turn(0.0, -0.4, [(-2.2, 9.2), (-0.4, 8.8), (0.0, 8.2)], STONEBLUE, 10, oval=0.95)

    # 2. Bold multi-tiered vertical rock ribs hugging the promontory & rim shoulder crags
    n_ribs = 32
    for i in range(n_ribs):
        a = tau * i / n_ribs + rng.uniform(-0.06, 0.06)
        rad = rng.uniform(7.8, 10.6)
        jut = 1.16 if sin(a) < 0 else 0.96
        rx = rad * cos(a)
        ry = rad * jut * sin(a)
        z_top = rng.uniform(-2.6, -0.05)
        r0 = rng.uniform(1.2, 2.4)
        r1 = r0 * rng.uniform(0.65, 0.92)
        col = INK if i % 4 == 0 else (ROOF if i % 2 == 0 else STONEBLUE)
        b.tapered_column(rx, ry, -26.0, z_top, r0 * 1.25, r1, n=6, rot=a, col=col,
                         tilt_x=-0.03 * cos(a), tilt_y=-0.03 * sin(a),
                         top_tilt=(0.18 * cos(a), 0.18 * sin(a)))

    # Broad stepped slate shoulder crags along back/side rim (z = -2..+2.0 m), leaving front & center plateau open
    for k in range(7):
        a = pi * 0.1 + (k / 6.0) * (pi * 0.8)  # +Y / side rim arc
        rad = rng.uniform(9.2, 10.6)
        b.crag_wedge(rad * cos(a), rad * sin(a), -2.5, rng.uniform(0.2, 1.05),
                     rx=rng.uniform(2.2, 3.4), ry=rng.uniform(1.6, 2.4),
                     yaw=a + pi * 0.5, col=SLATE_DARK if k % 2 == 0 else STONEBLUE, taper=0.72, n=6)

    # 3. Bold cantilevered polygonal slate crag spurs sticking out from the cliff prow
    for k in range(12):
        a = -pi * 0.88 + (k / 11.0) * (pi * 0.76)  # arc facing -Y valley
        r_sp = rng.uniform(6.8, 9.6)
        sx, sy = r_sp * cos(a), r_sp * 1.15 * sin(a)
        sz = rng.uniform(-17.0, -3.8)
        b.crag_wedge(sx, sy, sz - 2.4, sz + 1.8,
                     rx=rng.uniform(1.8, 3.2), ry=rng.uniform(2.2, 3.8),
                     yaw=a, col=SLATE_DARK if k % 2 == 0 else INK, taper=0.45, n=6)


# ---------------------------------------------------------------------------
# FAR ASSET 6: collapsed_cathedral_spire.glb
# ---------------------------------------------------------------------------

def _hollow_rose_facade(b, cx, y_front, y_back, z_bot, z_gable, half_w,
                        rose_z, rose_r, wall_col, trim_col):
    """Build front nave facade wall with a true hollow circular Gothic rose window opening + radial tracery."""
    n_seg = 24
    # Map angle theta around rose center to outer wall boundary (rectangular below, pitched gable above)
    def outer_pt(theta):
        dx, dz = cos(theta), sin(theta)
        # Intersect ray from (0, rose_z) with box [-half_w, +half_w] x [z_bot, ...] and pitched gable top
        # Gable roof lines: z = z_gable - slope * |x|
        slope = (z_gable - (rose_z + rose_r * 1.18)) / half_w
        candidates = []
        if abs(dx) > 1e-5:
            t_side = half_w / abs(dx)
            if t_side > 0:
                candidates.append(t_side)
        if dz < -1e-5:
            t_bot = (z_bot - rose_z) / dz
            if t_bot > 0:
                candidates.append(t_bot)
        # Gable slopes: rose_z + t*dz = z_gable - slope * |t*dx| => t*(dz + slope*|dx|) = z_gable - rose_z
        denom = dz + slope * abs(dx)
        if denom > 1e-5:
            t_top = (z_gable - rose_z) / denom
            if t_top > 0:
                candidates.append(t_top)
        t_hit = min(candidates) if candidates else rose_r * 1.4
        return (cx + t_hit * dx, rose_z + t_hit * dz)

    # Radial wall sectors leaving the circle (r < rose_r) completely hollow!
    for i in range(n_seg):
        a0 = tau * i / n_seg
        a1 = tau * (i + 1) / n_seg
        in0 = (cx + rose_r * cos(a0), rose_z + rose_r * sin(a0))
        in1 = (cx + rose_r * cos(a1), rose_z + rose_r * sin(a1))
        out0 = outer_pt(a0)
        out1 = outer_pt(a1)
        b.prism([in0, out0, out1, in1], (y_front + y_back) * 0.5, abs(y_back - y_front), wall_col)

    # Heavy molded stone ring framing the hollow rose opening
    b.ring(cx, y_front - 0.15, rose_z, rose_r + 0.35, 0.55, trim_col)
    b.ring(cx, y_front - 0.25, rose_z, rose_r * 0.28, 0.32, trim_col)
    # 12 radial tracery spokes inside the hollow rose window
    for i in range(12):
        a = tau * i / 12.0
        p0 = (cx + rose_r * 0.26 * cos(a), y_front - 0.15, rose_z + rose_r * 0.26 * sin(a))
        p1 = (cx + rose_r * 0.98 * cos(a), y_front - 0.15, rose_z + rose_r * 0.98 * sin(a))
        b.stem(p0, p1, 0.18, trim_col, taper=0.85, n=5)


def collapsed_cathedral_spire(b):
    """Hero mega-cathedral landmark (~48x36 m, z=-18..+76 m), giant hollow rose window & shattered spire."""
    # 1. Massive Cliff-Hugging Plinth & Stepped Foundation Bastions (z = -18.0 .. +2.0)
    b.ashlar(0.0, 0.0, -9.0, 44.0, 32.0, 18.0, INK, 0)
    b.ashlar(0.0, -1.0, -3.5, 38.0, 29.0, 9.0, SLATE_DARK, 0)
    b.ashlar(0.0, 0.0, 0.5, 34.0, 27.0, 3.0, STONEBLUE, 0)
    # Front grand foundation retaining piers plunging to -18 m
    for fx in (-18.0, -11.5, -5.8, 5.8, 11.5, 18.0):
        b.ashlar(fx, -14.8, -8.0, 2.8, 4.2, 20.0, STONEBLUE, 0)
        b.ashlar(fx, -15.2, 1.8, 3.1, 4.6, 0.8, LIME_MID, 0)

    # 2. Main Nave, Side Aisles & Wide Transept Arms (width ~48 m along X, depth ~36 m along Y)
    # Main nave lower walls + apse rear
    b.ashlar(0.0, 2.5, 12.0, 18.0, 24.0, 22.0, STONEBLUE, 0)
    # Broken nave pitched roof (collapsed over central bay)
    b.prism([(-9.4, 23.0), (9.4, 23.0), (0.0, 32.5)], -4.5, 11.0, ROOF)
    b.prism([(-9.4, 23.0), (9.4, 23.0), (0.0, 32.5)], 9.5, 8.5, ROOF)
    # Exposed stone vault ribs across the collapsed mid-nave bay
    for ry in (0.5, 2.8, 5.0):
        for sx in (-1, 1):
            b.arc(0.0, ry, 21.5, 8.6, sx, 1.05, 0.78 if sx > 0 else 0.96, LIME_MID, 0.45, 0.45)

    # Side aisles (x = ±12 m)
    for sx in (-1, 1):
        b.ashlar(sx * 12.5, 1.5, 7.5, 6.2, 26.0, 14.0, SLATE_DARK, 0)
        b.prism([(sx * 9.2, 14.5), (sx * 15.6, 14.5), (sx * 9.2, 19.2)], 1.5, 26.2, ROOF)

    # Wide Transept arms extending to x = ±23.5 m!
    for sx in (-1, 1):
        b.ashlar(sx * 16.5, 3.0, 12.0, 13.5, 11.5, 23.0, STONEBLUE, 0)
        b.prism([(sx * 9.5, 23.5), (sx * 23.6, 23.5), (sx * 22.8 if sx > 0 else sx * 17.0, 31.8)],
                3.0, 11.8, ROOF)
        # Transept end stepped gable buttresses
        for ty_off in (-4.8, 0.0, 4.8):
            b.ashlar(sx * 23.4, 3.0 + ty_off, 10.5, 1.6, 1.8, 22.0, SLATE_DARK, 0)
            b.ashlar(sx * 23.4, 3.0 + ty_off, 23.5, 1.2, 1.2, 4.5, LIME_MID, 0)
            b.turn(sx * 23.4, 3.0 + ty_off, [(25.7, 0.7), (28.8, 0.05)], LIME_MID, 4)

    # Rear polygonal sanctuary apse (y = +14..+18 m)
    b.turn(0.0, 14.5, [(-10.0, 7.2), (18.0, 6.4), (19.0, 6.8)], STONEBLUE, 8)
    b.turn(0.0, 14.5, [(19.0, 7.0), (26.5, 0.1)], ROOF, 8)

    # 3. Main Front Facade with GIANT HOLLOW ROSE WINDOW (facing -Y toward overlook camera!)
    _hollow_rose_facade(
        b, cx=0.0, y_front=-13.2, y_back=-11.2,
        z_bot=2.0, z_gable=34.5, half_w=9.2,
        rose_z=17.5, rose_r=5.1,
        wall_col=STONEBLUE, trim_col=LIME_MID,
    )
    # Jagged broken gable crown above the rose facade
    b.prism([(-4.5, 29.0), (0.0, 35.8), (3.4, 31.2), (5.8, 27.5), (-6.2, 27.5)], -12.2, 1.8, STONEBLUE)
    # Grand recessed dark gothic portal beneath the rose window
    b.ashlar(0.0, -13.1, 6.2, 5.4, 1.4, 8.4, INK, 0)
    for sx in (-1, 1):
        b.arc(0.0, -13.5, 6.4, 2.8, sx, 1.45, 1.0, LIME_MID, 0.42, 0.48)
    # Framing front buttress piers
    for sx in (-1, 1):
        b.ashlar(sx * 9.5, -13.0, 13.0, 2.4, 3.2, 26.0, STONEBLUE, 0)
        b.ashlar(sx * 9.5, -13.0, 27.5, 1.6, 2.0, 4.0, LIME_MID, 0)
        b.turn(sx * 9.5, -13.0, [(29.5, 1.15), (34.2, 0.08)], ROOF, 4, rot=pi * 0.25)

    # 4. Asymmetric Double Rows of Monumental Flying Buttresses & Pinnacles
    for sx in (-1, 1):
        for bay_idx, by in enumerate([-9.0, -4.5, 0.0, 8.5, 12.5]):
            # Outer & inner pier stacks
            b.ashlar(sx * 18.8, by, 7.5, 2.1, 2.0, 20.0, SLATE_DARK, 0)
            b.ashlar(sx * 18.8, by, 19.5, 1.4, 1.4, 4.2, LIME_MID, 0)
            b.turn(sx * 18.8, by, [(21.6, 0.92), (26.2, 0.08)], LIME_MID, 4, rot=pi * 0.25)

            b.ashlar(sx * 14.0, by, 11.5, 1.8, 1.8, 22.0, STONEBLUE, 0)
            b.ashlar(sx * 14.0, by, 24.5, 1.2, 1.2, 3.8, LIME_MID, 0)
            b.turn(sx * 14.0, by, [(26.4, 0.8), (30.5, 0.08)], LIME_MID, 4, rot=pi * 0.25)

            # Double-tier flying buttress arches (collapse two on +X side for ruin asymmetry)
            broken = (sx > 0 and bay_idx in (1, 3))
            b.arc(sx * 18.4, by, 13.2, 4.6, -sx, 1.1, 0.45 if broken else 0.92, LIME_MID, 0.48, 0.68)
            if not broken:
                b.arc(sx * 13.8, by, 18.5, 4.8, -sx, 1.1, 0.94, STONEBLUE, 0.46, 0.65)
            else:
                b.arc(sx * 13.8, by, 18.5, 4.8, -sx, 1.1, 0.38, STONEBLUE, 0.46, 0.65)

    # 5. Sky-Piercing Central Crossing Main Spire (z = +26..+76 m, partially shattered on +X/-Y side)
    cx, cy = 0.0, 2.5
    # Crossing tower base (z = 24..43 m)
    b.ashlar(cx, cy, 33.5, 11.6, 11.6, 19.0, STONEBLUE, 0)
    b.ashlar(cx, cy, 43.2, 12.6, 12.6, 1.0, LIME_MID, 0)
    # 4 corner crossing turrets & spires
    for sx in (-1, 1):
        for sy in (-1, 1):
            tx, ty = cx + sx * 5.6, cy + sy * 5.6
            b.ashlar(tx, ty, 35.0, 2.4, 2.4, 22.0, SLATE_DARK, 0)
            turret_h = 52.0 if not (sx > 0 and sy < 0) else 45.5  # shattered front-right corner turret
            b.turn(tx, ty, [(43.5, 1.5), (turret_h, 0.1)], ROOF, 4, rot=pi * 0.25)

    # Main Octagonal Spire (z = 43.5 .. 76.0 m) built as 8 faceted ribs with +X/-Y sector shattered!
    n_spire = 8
    tiers = [(43.5, 5.2), (51.0, 3.85), (59.5, 2.55), (67.5, 1.35), (76.0, 0.14)]
    for i in range(n_spire):
        a0 = tau * i / n_spire
        a1 = tau * (i + 1) / n_spire
        # Shatter sectors facing +X/-Y (angles roughly -1.3 .. +0.3 rad) above z=51..64 m
        mid_a = (a0 + a1) * 0.5
        shattered = (-1.45 < atan2(sin(mid_a), cos(mid_a)) < 0.25)
        max_tier = 2 if shattered else len(tiers) - 1
        for t_idx in range(max_tier):
            z0, r0 = tiers[t_idx]
            z1, r1 = tiers[t_idx + 1]
            # Thickness shell for each spire facet so interior gap is visibly solid/thick
            ri0, ri1 = max(0.05, r0 * 0.72), max(0.03, r1 * 0.72)
            v_ring0 = [
                (cx + r0 * cos(a0), cy + r0 * sin(a0), z0),
                (cx + r0 * cos(a1), cy + r0 * sin(a1), z0),
                (cx + ri0 * cos(a1), cy + ri0 * sin(a1), z0),
                (cx + ri0 * cos(a0), cy + ri0 * sin(a0), z0),
            ]
            v_ring1 = [
                (cx + r1 * cos(a0), cy + r1 * sin(a0), z1),
                (cx + r1 * cos(a1), cy + r1 * sin(a1), z1),
                (cx + ri1 * cos(a1), cy + ri1 * sin(a1), z1),
                (cx + ri1 * cos(a0), cy + ri1 * sin(a0), z1),
            ]
            b.sweep([v_ring0, v_ring1], ROOF if t_idx < 3 else LIME_MID, bevel=0)
        # Exposed spire corner ribs surviving higher
        if not shattered or i % 2 == 0:
            rib_top = 75.6 if not shattered else 63.5
            b.stem((cx + 5.1 * cos(a0), cy + 5.1 * sin(a0), 43.5),
                   (cx + 0.15 * cos(a0), cy + 0.15 * sin(a0), rib_top), 0.28, LIME_MID, taper=0.25, n=5)

    # 6. Companion Ruined Bell Towers Flanking the Facade
    # Tall North-West ruined bell tower (x = -13.5, y = -11.5, z = 0..+49 m)
    ntx, nty = -13.5, -11.5
    b.ashlar(ntx, nty, 19.5, 6.8, 6.8, 39.0, STONEBLUE, 0)
    for sx in (-1, 1):
        for sy in (-1, 1):
            b.ashlar(ntx + sx * 3.1, nty + sy * 3.1, 21.0, 1.3, 1.3, 42.0, SLATE_DARK, 0)
    # Jagged collapsed tower top & partial spirelet up to +49 m
    b.ashlar(ntx - 1.5, nty + 1.2, 41.8, 3.4, 3.6, 5.6, STONEBLUE, 0)
    b.turn(ntx - 0.8, nty + 0.6, [(40.0, 2.8), (49.0, 0.12)], ROOF, 4, rot=pi * 0.25)
    b.ashlar(ntx, nty - 3.45, 32.5, 1.5, 0.4, 4.8, INK, 0)
    b.ashlar(ntx, nty - 3.45, 25.5, 1.4, 0.4, 4.4, INK, 0)

    # Lower South-West ruined companion stump tower (x = +13.5, y = -11.5, z = 0..+34 m)
    stx, sty = 13.5, -11.5
    b.ashlar(stx, sty, 14.5, 6.6, 6.6, 29.0, SLATE_DARK, 0)
    b.ashlar(stx + 1.2, sty - 1.1, 30.8, 3.6, 3.6, 4.8, STONEBLUE, 0)
    b.ashlar(stx, sty - 3.35, 23.0, 1.5, 0.4, 4.2, INK, 0)

    # 7. Sparse High GLASS Amber Sanctuary Lights (10 crisp panes cleanly centered in frames)
    glass_panes = [
        # Crossing tower high lancets (backed by INK recesses)
        (-2.0, cy - 5.84, 36.5, 0.95, 0.20, 4.0, INK),
        (-2.0, cy - 5.90, 36.5, 0.56, 0.18, 3.2, GLASS),
        (2.0, cy - 5.84, 36.5, 0.95, 0.20, 4.0, INK),
        (2.0, cy - 5.90, 36.5, 0.56, 0.18, 3.2, GLASS),
        (-5.84, cy - 1.4, 35.0, 0.20, 0.95, 3.6, INK),
        (-5.90, cy - 1.4, 35.0, 0.18, 0.56, 2.8, GLASS),
        (5.84, cy + 1.4, 34.5, 0.20, 0.95, 3.4, INK),
        (5.90, cy + 1.4, 34.5, 0.18, 0.54, 2.6, GLASS),
        # Companion bell towers (centered inside existing INK lancet recesses)
        (ntx, nty - 3.55, 25.5, 0.52, 0.20, 2.6, GLASS),
        (ntx, nty - 3.55, 32.5, 0.52, 0.20, 2.6, GLASS),
        (stx, sty - 3.45, 23.0, 0.52, 0.20, 2.4, GLASS),
        # Nave & transept sanctuary slits
        (-16.5, -2.80, 15.5, 0.90, 0.20, 3.2, INK),
        (-16.5, -2.86, 15.5, 0.52, 0.18, 2.4, GLASS),
        (16.5, -2.80, 14.5, 0.90, 0.20, 3.2, INK),
        (16.5, -2.86, 14.5, 0.52, 0.18, 2.4, GLASS),
        (0.0, -13.86, 7.2, 0.58, 0.22, 2.8, GLASS),
    ]
    for gx, gy, gz, gw, gd, gh, col in glass_panes:
        b.ashlar(gx, gy, gz, gw, gd, gh, col, 0)


# ---------------------------------------------------------------------------
# FAR ASSET 7: horizon_mountain_ring.glb
# ---------------------------------------------------------------------------

def _angular_diff(a, b):
    return abs((a - b + pi) % tau - pi)


def _mountain_ring_solid(b, r_inner, r_outer, n_ang, base_peak, max_peak, vista_az,
                         vista_half_rad, seed_off, cols):
    """Closed 2-manifold double-walled mountain ridge ring (8-pt cross-section, zero holes, bevel=0)."""
    stations = []
    for j in range(n_ang):
        theta = tau * j / n_ang
        d_vista = _angular_diff(theta, vista_az)

        # Smooth canyon valley dip centered at vista_az (±28° = ±0.489 rad)
        if d_vista < vista_half_rad * 1.65:
            t_dip = _clamp((d_vista - vista_half_rad * 0.22) / (vista_half_rad * 1.43), 0.0, 1.0)
            dip_smooth = t_dip * t_dip * (3.0 - 2.0 * t_dip)
        else:
            dip_smooth = 1.0

        # Sharp jagged gothic mountain peaks (triangular crag ridges + Perlin noise)
        n1 = noise.noise(Vector((cos(theta) * 2.8 + seed_off, sin(theta) * 2.8 + seed_off, 1.3)))
        n2 = noise.noise(Vector((cos(theta) * 8.5 + seed_off * 2.1, sin(theta) * 8.5, 4.7)))
        ridge_a = 1.0 - abs(sin(theta * 6.0 + seed_off))
        ridge_b = 1.0 - abs(cos(theta * 13.0 - seed_off * 0.7))
        crag = 0.45 * (ridge_a ** 1.4) + 0.35 * (ridge_b ** 1.6) + 0.38 * n1 + 0.24 * n2
        raw_h = base_peak + (max_peak - base_peak) * _clamp(0.32 + 0.68 * crag, 0.0, 1.05)

        # Lower peaks inside the vista canyon to z ~ +5..+22 m
        canyon_floor = 6.0 + 11.0 * (1.0 - abs(sin(theta * 10.0 + seed_off))) + 4.0 * n2
        peak_z = canyon_floor + (raw_h - canyon_floor) * dip_smooth

        r_mid_c = (r_inner + r_outer) * 0.5 + 9.0 * n1 + 5.0 * sin(theta * 7.0)
        r_in_b = r_inner - 14.0 + 6.0 * n2
        r_out_b = r_outer + 18.0 + 6.0 * n2

        z_sh1 = -80.0 + (peak_z + 80.0) * 0.48 + 4.5 * n2
        z_sh2 = -80.0 + (peak_z + 80.0) * 0.80 + 4.0 * n1
        pts = [
            (r_in_b * cos(theta), r_in_b * sin(theta), -80.0),
            ((r_in_b * 0.55 + r_mid_c * 0.45) * cos(theta), (r_in_b * 0.55 + r_mid_c * 0.45) * sin(theta), z_sh1),
            ((r_in_b * 0.22 + r_mid_c * 0.78) * cos(theta), (r_in_b * 0.22 + r_mid_c * 0.78) * sin(theta), z_sh2),
            ((r_mid_c - 3.5) * cos(theta), (r_mid_c - 3.5) * sin(theta), peak_z - 2.2),
            ((r_mid_c + 3.5) * cos(theta), (r_mid_c + 3.5) * sin(theta), peak_z),
            ((r_out_b * 0.25 + r_mid_c * 0.75) * cos(theta), (r_out_b * 0.25 + r_mid_c * 0.75) * sin(theta), z_sh2 - 4.0),
            ((r_out_b * 0.62 + r_mid_c * 0.38) * cos(theta), (r_out_b * 0.62 + r_mid_c * 0.38) * sin(theta), z_sh1 - 6.0),
            (r_out_b * cos(theta), r_out_b * sin(theta), -80.0),
        ]
        stations.append(pts)

    def col_fn(_j, i, _pt):
        return cols[i]

    b.closed_ring_wall(stations, col_fn)


def horizon_mountain_ring(b):
    """360° continuous double-ring mountain silhouette with broad vista canyon opening at atan2(0.94, 0.32)."""
    vista_az = atan2(0.94, 0.32)  # ~ +1.2426 rad
    vista_half = 28.0 * pi / 180.0

    # Inner ring (R ~ 330-365 m, peaks 65-110 m, vista canyon dip ~5-20 m)
    inner_cols = [INK, SLATE_DARK, ROOF, STONEBLUE, ROOF, SLATE_DARK, INK, INK]
    _mountain_ring_solid(
        b, r_inner=332.0, r_outer=364.0, n_ang=160,
        base_peak=58.0, max_peak=108.0,
        vista_az=vista_az, vista_half_rad=vista_half,
        seed_off=1.7, cols=inner_cols,
    )

    # Outer taller ring (R ~ 440-482 m, peaks 88-145 m, vista canyon dip ~10-22 m)
    outer_cols = [INK, INK, SLATE_DARK, ROOF, SLATE_DARK, INK, INK, INK]
    _mountain_ring_solid(
        b, r_inner=440.0, r_outer=482.0, n_ang=180,
        base_peak=84.0, max_peak=145.0,
        vista_az=vista_az, vista_half_rad=vista_half,
        seed_off=9.3, cols=outer_cols,
    )


# ---------------------------------------------------------------------------
# FAR ASSET 8: valley_cloud_sea.glb
# ---------------------------------------------------------------------------

def valley_cloud_sea(b):
    """Radius ~420 m single-sided undulating cloud-sea sheet (24x48 polar grid, z=±2.2 m, +Z up normals)."""
    n_rad = 24
    n_ang = 48
    radius = 420.0

    def wave_z(x, y, r):
        # Smooth multi-octave billows (±2.2 m), damped right at center pole to keep pole smooth
        damp = _clamp(r / 30.0, 0.0, 1.0)
        w1 = sin(x * 0.019 + 0.4) * cos(y * 0.017 - 0.3) * 1.15
        w2 = sin((x * 0.7 + y * 0.7) * 0.031 + 1.2) * 0.62
        w3 = noise.noise(Vector((x * 0.014, y * 0.014, 2.5))) * 0.85
        return _clamp((w1 + w2 + w3) * damp, -2.2, 2.2)

    def height_color(z):
        t = _clamp((z + 2.2) / 4.4, 0.0, 1.0)
        return _lerp_col(SHADE, CREST_MIST, t)

    verts = []
    v_cols = []
    # Center vertex (index 0)
    z0 = wave_z(0.0, 0.0, 0.0)
    verts.append((0.0, 0.0, z0))
    v_cols.append(height_color(z0))

    # Concentric polar rings (indices 1 .. n_rad * n_ang)
    for ir in range(1, n_rad + 1):
        r = radius * (ir / n_rad)
        for ia in range(n_ang):
            theta = tau * ia / n_ang
            x = r * cos(theta)
            y = r * sin(theta)
            z = wave_z(x, y, r)
            verts.append((x, y, z))
            v_cols.append(height_color(z))

    faces = []
    # Center fan (CCW viewed from +Z -> +Z upward normals)
    for ia in range(n_ang):
        ia_next = (ia + 1) % n_ang
        faces.append((0, 1 + ia, 1 + ia_next))

    # Polar quad bands
    for ir in range(1, n_rad):
        ring_a = 1 + (ir - 1) * n_ang
        ring_b = 1 + ir * n_ang
        for ia in range(n_ang):
            ia_next = (ia + 1) % n_ang
            faces.append((ring_a + ia, ring_b + ia, ring_b + ia_next, ring_a + ia_next))

    b.v = verts
    b.faces = faces
    b.colors = [SHADE] * len(faces)
    b.vert_colors = {i: c for i, c in enumerate(v_cols)}
    b.bevel = [0] * len(verts)


# ---------------------------------------------------------------------------
# Entrypoint
# ---------------------------------------------------------------------------

ASSETS = [
    (viaduct_broken_end, MID_DIR, False),
    (sunken_ward_a, MID_DIR, False),
    (sunken_ward_b, MID_DIR, False),
    (basalt_cliff_wall, MID_DIR, False),
    (canyon_buttress, MID_DIR, False),
    (collapsed_cathedral_spire, FAR_DIR, False),
    (horizon_mountain_ring, FAR_DIR, False),
    (valley_cloud_sea, FAR_DIR, True),
]


if __name__ == "__main__":
    bpy.ops.wm.read_factory_settings(use_empty=True)
    wanted = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []

    for fn, directory, force_up in ASSETS:
        if wanted and fn.__name__ not in wanted:
            continue
        kit.OUT = directory
        directory.mkdir(parents=True, exist_ok=True)
        rng.seed(fn.__name__)
        sculpture = OverlookSculpture()
        fn(sculpture)
        sculpture.export(fn.__name__, force_up_normals=force_up)
