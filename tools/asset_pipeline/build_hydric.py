"""Blender 4.5 · independent water, solid and mechanical carriers for AtomicStudio.
Run from the repo with blender -b -t 4 --factory-startup -P tools/asset_pipeline/build_hydric.py
Y up in authored coordinates. Transfer surfaces are parameter domains. Crystal
volumes are normalised to 1 m³ of solid stock (sum of the individual blades).
"""
from pathlib import Path
from math import sin, cos, tau, pi, exp
from random import Random
import bpy
import bmesh

OUT = Path(__file__).resolve().parents[2] / "game/art_kit/A_carriers/hydric"
OUT.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)


class Surface:
    def __init__(self):
        self.points, self.uv, self.faces = [], [], []

    def point(self, x, y, z, u, v):
        self.points.append((x, -z, y))
        self.uv.append((u, 1 - v))
        return len(self.points) - 1

    def join(self, a, b, wrap=True):
        for j in range(len(a) if wrap else len(a) - 1):
            k = (j + 1) % len(a)
            self.faces.append((a[j], a[k], b[k], b[j]))

    def save(self, name, bevel=0., smooth=True, closed=True, normalise=False):
        me = bpy.data.meshes.new(name)
        me.from_pydata(self.points, [], self.faces)
        me.update()
        layer = me.uv_layers.new(name="Domain")
        for loop in me.loops:
            layer.data[loop.index].uv = self.uv[loop.vertex_index]
        ob = bpy.data.objects.new(name, me)
        bpy.context.collection.objects.link(ob)
        bpy.context.view_layer.objects.active = ob
        ob.select_set(True)
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        if closed:
            assert all(e.is_manifold for e in bm.edges)
        bm.to_mesh(me)
        if bevel:
            mod = ob.modifiers.new("Honed arris", "BEVEL")
            mod.width, mod.segments, mod.angle_limit = bevel, 1, .22
            bpy.ops.object.modifier_apply(modifier=mod.name)
        bm.clear()
        bm.from_mesh(me)
        bmesh.ops.triangulate(bm, faces=list(bm.faces), quad_method="BEAUTY")
        if normalise:
            scale = bm.calc_volume() ** (-1/3)
            for v in bm.verts:
                v.co *= scale
            if bevel:
                # Flat per-island root coordinates remain invariant during axial growth.
                uv = bm.loops.layers.uv.active
                for f in bm.faces:
                    for loop in f.loops:
                        coord = loop[uv].uv
                        coord.x = .5 + coord.x * .25 * scale
                        coord.y = .5 + (coord.y - 1.) * .25 * scale
        bm.to_mesh(me)
        bm.free()
        for p in me.polygons:
            p.use_smooth = smooth
        me.update()
        print(name, len(me.polygons), "triangles", tuple(round(x, 3) for x in ob.dimensions))
        bpy.ops.export_scene.gltf(filepath=str(OUT / (name + ".glb")), use_selection=True,
                                  export_materials="NONE", export_yup=True, export_extras=False)
        bpy.data.objects.remove(ob, do_unlink=True)


def jet():
    s = Surface()
    for i in range(161):
        u = i / 160
        rim = []
        for j in range(32):
            a = tau * j / 32
            r = 1 + .054*sin(3*a + 9*u) + .032*cos(5*a - 14*u) + .019*cos(9*a + 19*u)
            rim.append(s.point(u, r*cos(a), r*sin(a), u, j/32))
        if i:
            s.join(prev, rim)
        else:
            s.faces.append(tuple(rim))
        prev = rim
    s.faces.append(tuple(rim))
    s.save("rill")
    s = Surface()
    for j in range(13):
        for i in range(145):
            u = i / 144
            edge = []
            for k in [-1, 1]:
                a = tau*j/13 + .19*sin(6*u + j*4.5) + .072*sin(17*u + j)
                a += k*(.014 + .041*(.5+.5*sin(j*4.2+9*u))**2)
                r = 1.024 + .054*sin(3*a+9*u) + .032*cos(5*a-14*u) + .019*cos(9*a+19*u)
                edge.append(s.point(u, r*cos(a), r*sin(a), u, j/13))
            if i:
                s.join(prev, edge, False)
            prev = edge
    s.save("advection", closed=False)


def volume():
    s = Surface()
    for i in range(1, 64):
        b = pi*(i/64 - .5)
        row = []
        for j in range(96):
            a = tau * j/96
            r = 1 + cos(b)**2*(.051*sin(3*a+3*b) + .019*cos(6*a-5*b) + .012*sin(11*a+9*b))
            r += .044*sin(4*b) + .015*cos(9*b)
            row.append(s.point(r*cos(a)*cos(b), r*sin(b), r*sin(a)*cos(b), j/96, i/64))
        if i == 1:
            bottom = row
        else:
            s.join(prev, row)
        prev = row
    for ring, sign in [(bottom, -1), (row, 1)]:
        pole = s.point(0, sign, 0, .5, .5 + sign*.5)
        for i in range(len(ring)):
            s.faces.append((pole, ring[i-1], ring[i]))
    s.save("drop", normalise=True)


def terrace():
    s = Surface()
    nx, nz = 96, 56
    def grid(y, shrink):
        r = []
        for j in range(nz + 1):
            row = []
            for i in range(nx + 1):
                x, z = i/nx - .5, j/nz - .5
                # Relief at the external corners, leaving the sampling grid rectangular.
                cx = x*(1 - shrink - .044*abs(2*z)**20*abs(2*x)**10)
                cz = z*(1 - shrink - .069*abs(2*x)**20*abs(2*z)**10)
                row.append(s.point(cx, y, cz, x+.5, z+.5))
            if j:
                s.join(r[-1], row, False)
            r.append(row)
        return r[0][:-1] + [p[-1] for p in r[:-1]] + r[-1][:0:-1] + [p[0] for p in r[:0:-1]]
    lo = grid(0, .014)
    hi = grid(1, .009)
    for y, shrink in [(.054, .001), (.27, .0), (.73, .0), (.942, .001)]:
        ring = []
        for index in lo:
            x, z, _ = s.points[index]
            ring.append(s.point(x*(1-shrink)/.986, y, -z*(1-shrink)/.986, *s.uv[index]))
        s.join(lo if y == .054 else prev, ring)
        prev = ring
    s.join(prev, hi)
    s.save("shelf")


def crystals(cluster):
    s, rng = Surface(), Random(167)
    def blade(x, z, height, width, dx, dz, turn):
        # Unequal prism faces, long kinked shoulder, offset cleavage planes.
        n = rng.choice((5, 6, 6, 7))
        off = [turn + tau*(j+rng.uniform(-.105, .105))/n for j in range(n)]
        radii = [width*rng.uniform(.78, 1.18) for _ in range(n)]
        lean = rng.uniform(.45, 1.)
        for level, size, twist in [(0, .72, 0), (.12, 1.06, .02), (.49, .89, .13),
                                   (.76, .65, .18), (.89, .41, .20), (.998, .021, .23)]:
            ring = []
            for j, ang in enumerate(off):
                v = level
                if .7 < level < .95:
                    v += .091*sin(ang*2+turn) + .027*cos(ang+1)
                elif 0 < level < .7:
                    v += .059*cos(ang*2.1 + .71)
                u = v*(1-lean) + v*v*lean
                a = ang+twist
                xx = x + dx*u + radii[j]*size*cos(a)
                zz = z + dz*u + radii[j]*size*.78*sin(a)
                ring.append(s.point(xx, v*height, zz, x, z))
            if level == 0:
                s.faces.append(tuple(ring))
            else:
                s.join(prev, ring)
            prev = ring
        s.faces.append(tuple(ring))
    blade(0, 0, 2.62, .38, .21, -.11, -.15)
    if cluster:
        for p in [(-.43, -.03, 1.95, .28, -.53, -.09), (.42, -.11, 1.66, .29, .65, .12),
                  (-.29, .28, 1.11, .21, -.16, .24), (.19, .32, 1.46, .22, .22, .26),
                  (-.11, -.39, 2.12, .24, -.09, -.42), (.66, .12, .84, .19, .56, .08),
                  (-.71, .15, .66, .18, -.42, .23), (-.66, -.31, 1.33, .12, -.67, -.27)]:
            blade(*p, rng.random()*3)
        for j in range(15):
            a = tau*j/15
            h = rng.uniform(.32, .88)
            blade(.82*cos(a), .56*sin(a), h, rng.uniform(.071, .135), .46*h*cos(a),
                  .44*h*sin(a), a)
    s.save("spray_crystal" if cluster else "needle", .011, False, normalise=True)


def hold():
    # Open tapered traces follow the reaction normal. The open centre is deliberate.
    s = Surface()
    for j in range(9):
        a = j*tau/9
        for i in range(53):
            t = i/52
            ang = a + .75*t*t + .13*sin(t*pi)
            r = .09 + 1.09*sin(t*1.92)
            h = -.25 + (1-cos(t*1.92)) * (.75 + .13*sin(j*4.2))
            w = .006 + .043*sin(t*pi)**1.7 + .025*exp(-((t-.78)*30)**2)
            row = [s.point(r*cos(ang) - sign*w*sin(ang), h, r*sin(ang)+sign*w*cos(ang),
                           t, j/9) for sign in [-1, 1]]
            if i:
                s.join(prev, row, False)
            prev = row
    s.save("counterforce", closed=False)


jet()
volume()
terrace()
crystals(False)
crystals(True)
hold()
