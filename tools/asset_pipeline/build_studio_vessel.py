"""An empty inspection vessel. Run with Blender -b --factory-startup -P <path>.
The bed datum is 0.144 m. No stock, controller, emission or heat source.
"""
from pathlib import Path
from math import cos, sin, tau, pi
import bpy
import bmesh
from mathutils import Vector

OUT = Path(__file__).resolve().parents[2]/"game/art_lab/atomic_studio/hydric/solids"
bpy.ops.wm.read_factory_settings(use_empty=True)


def finish(label, color, metal, rough):
    m = bpy.data.materials.new(label)
    m.diffuse_color = (*color, 1.)
    m.metallic, m.roughness = metal, rough
    return m


iron = finish("Blued iron", (.073, .092, .122), .72, .41)
pewter = finish("Edge wear", (.235, .205, .16), .84, .32)
bronze = finish("Chased brass", (.43, .195, .053), .72, .33)
charcoal = finish("Dark fireclay", (.029, .027, .034), .05, .74)
silver = finish("Pale gilding", (.68, .42, .175), .81, .24)
verdigris = finish("Oxide recess", (.029, .085, .081), .51, .54)


def part(name, loops, material, bevel=0, cycle=False):
    n = len(loops[0])
    verts = [tuple(point) for row in loops for point in row]
    faces = []
    for j in range(len(loops) if cycle else len(loops)-1):
        for k in range(n):
            a, b = j*n, (j+1)*n % len(verts)
            faces.append((a+k, a+(k+1) % n, b+(k+1) % n, b+k))
    if not cycle:
        faces.extend((tuple(reversed(range(n))), tuple(range(len(verts)-n, len(verts)))))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.materials.append(material)
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    if bevel:
        bmesh.ops.bevel(bm, geom=[edge for edge in bm.edges if edge.calc_face_angle() > .26],
                        offset=bevel, segments=2, affect='EDGES', clamp_overlap=True)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    return obj


def profile(name, data, mat, bevel=.0006, loop=False):
    def points(x, y, h, c):
        return [(x-c, y, h), (-x+c, y, h), (-x, y-c, h), (-x, -y+c, h),
                (-x+c, -y, h), (x-c, -y, h), (x, -y+c, h), (x, y-c, h)]
    return part(name, [points(*row) for row in data], mat, bevel, loop)


def rim(label, x, y, z, c, w, h, mat):
    profile(label, [(x-w, y-w, z, c), (x, y, z, c), (x, y, z+h, c),
                    (x-w, y-w, z+h, c)], mat, min(.0008, h*.18), True)


profile("Shoe", [(.288, .181, 0, .037), (.303, .194, .008, .044),
                  (.303, .194, .024, .044), (.264, .154, .044, .032),
                  (.254, .149, .068, .029), (.277, .165, .084, .033)], iron, .0025)
rim("Heel", .305, .196, .013, .045, .007, .006, bronze)
rim("Base fillet", .274, .163, .041, .032, .013, .006, pewter)
profile("Seat", [(.279, .173, .072, .036), (.324, .215, .11, .04),
                 (.347, .233, .126, .043), (.347, .233, .133, .043)], bronze, .002)
profile("Hollow", [(.346, .234, .119, .044), (.36, .249, .136, .044),
                   (.366, .255, .201, .042), (.377, .266, .22, .048),
                   (.377, .266, .235, .048), (.33, .22, .235, .033),
                   (.324, .214, .202, .029), (.321, .211, .144, .029)], iron, .0017)
profile("Liner", [(.318, .209, .14, .029), (.319, .21, .1444, .029)], charcoal)
rim("Foot crown", .291, .184, .079, .038, .014, .007, bronze)
rim("Beading", .341, .228, .112, .044, .011, .005, pewter)
rim("Chase", .363, .252, .137, .045, .01, .006, bronze)
rim("Tie", .365, .254, .151, .043, .007, .0025, silver)
rim("Oxide band", .367, .256, .202, .042, .006, .008, verdigris)
rim("Lip", .38, .269, .223, .048, .009, .013, bronze)
rim("Crest", .367, .256, .234, .048, .033, .004, pewter)
rim("Bright edge", .376, .265, .235, .048, .006, .005, silver)


def thread(name, points, width, mat, cycle=False, sides=6):
    rings = []
    for i, p in enumerate(points):
        start = points[(i-1) % len(points)] if i or cycle else p
        end = points[(i+1) % len(points)] if i+1 < len(points) or cycle else p
        t = (Vector(end)-Vector(start)).normalized()
        e = t.cross(Vector((0, 1, 0)) if abs(t.y) < .94 else Vector((1, 0, 0))).normalized()
        f = t.cross(e)
        rings.append([Vector(p)+width*(cos(tau*k/sides)*e + sin(tau*k/sides)*f) for k in range(sides)])
    part(name, rings, mat, cycle=cycle)


def stud(x, y, z, r, mat, scale=(1, 1, 1)):
    rings = []
    for dy, s in [(-1, .28), (-.5, .92), (.22, 1), (.78, .64), (1, .24)]:
        rings.append([(x+r*s*cos(tau*i/10)*scale[0], y+r*dy*scale[1],
                       z+r*s*sin(tau*i/10)*scale[2]) for i in range(10)])
    part("Rivet", rings, mat)


for side in (-1, 1):
    # Recessed arcades with a raised central rib and fluted springers.
    for i in range(-8, 9):
        x = i*.036
        p = [(x+.016*t, side*(.258+.001*cos(t*pi/2)), .161+.035*cos(t*pi/2))
             for t in [k*.25 for k in range(-4, 5)]]
        thread("Chasing", p, .0026, bronze)
        stud(x, side*.254, .173, .0042, pewter, (.76, 1.12, 1.72))
        if i % 4 == 0:
            thread("Strap", [(x, side*y, h) for y, h in
                              [(.181, .084), (.228, .118), (.255, .147), (.262, .201), (.27, .224)]],
                   .008, bronze, sides=8)
            for v in [.151, .202]:
                stud(x, side*(.258+(v-.151)*.135), v, .0068, silver)
    stud(0, side*.264, .164, .056, verdigris, (1, .23, 1))
    for r, mat in [(.057, bronze), (.046, verdigris), (.037, silver)]:
        thread("Boss", [(r*cos(tau*j/28), side*.274, .164+r*sin(tau*j/28)) for j in range(28)],
               .004, mat, True)
    stud(0, side*.275, .164, .026, bronze, (1, .64, 1))
    for j in range(8):
        u, v = cos(tau*j/8), sin(tau*j/8)
        thread("Rosette", [(.024*u, side*.284, .164+.024*v), (.051*u, side*.274, .164+.051*v)], .0026, silver)
    # Cast loop handles do not bridge the opening.
    for y in (-.089, .089):
        stud(side*.365, y, .191, .024, bronze)
    thread("Grip", [(side*(.372+.068*cos(t*pi/2)), .089*sin(t*pi/2), .191-.031*cos(t*pi/2))
                    for t in [k/14 for k in range(-14, 15)]], .011, pewter, sides=10)
    for s in (-1, 1):
        thread("Quoin", [(side*x, s*y, h) for x, y, h in
                        [(.26, .154, .074), (.33, .217, .13), (.35, .239, .211), (.358, .246, .226)]],
               .012, bronze, sides=8)

# Consolidate by finish. Physical proxies are independent and never
# derived by filling the convex hull across the mouth.
for mat in (iron, pewter, bronze, charcoal, silver, verdigris):
    bpy.ops.object.select_all(action="DESELECT")
    parts = [o for o in bpy.context.scene.objects if o.data.materials[0] == mat]
    for obj in parts:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    if len(parts)>1:
        bpy.ops.object.join()
    parts[0].name = mat.name
bpy.ops.export_scene.gltf(filepath=str(OUT/"cast_vessel.glb"), export_format="GLB",
                          export_cameras=False, export_lights=False, export_animations=False,
                          export_yup=True, export_extras=False)
