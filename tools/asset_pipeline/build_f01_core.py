"""Build the F01 carrier in Blender. Author in Godot metres, then convert axes."""
import math
from pathlib import Path

import bpy
from mathutils import Vector, Matrix

DEST = Path(__file__).resolve().parents[2] / "game/art_kit/families/F01_core/F01_core.glb"
KEYS = ("gather_inward", "hover_breathe", "compress_saturation", "launch_stretch",
        "implode_close", "fracture_burst")
TAU = math.tau


def coord(p):
    return (p.x, -p.z, p.y)


class Layer:
    def __init__(self, name):
        self.name = name
        self.points, self.faces, self.uv, self.domain, self.targets = [], [], [], [], []

    def vertex(self, p, uv, domain, center=None):
        burst = p * .24
        if center is not None:
            # Each vaulted basalt tile separates along its own surface normal.
            turn = Matrix.Rotation(.64 + .33 * center.x, 3, center.cross(Vector((.2, 1., .3))))
            burst = center * (1.63 + .41 * center.y) + turn @ (p - center)
        poses = [p*.045, p*1.027, p*.84, Vector((p.x*.95, p.y*.95, p.z*1.09)), p*.012, burst]
        self.points.append(coord(p))
        self.targets.append([coord(q) for q in poses])
        self.uv.append(uv)
        self.domain.append(domain)
        return len(self.points)-1

    def sphere(self, radius, channel=0):
        nu, nv = 96, 48
        rows = []
        for j in range(nv+1):
            lat = math.pi*(j/nv-.5)
            row = []
            for i in range(nu+1):
                a = TAU*i/nu
                p = Vector((math.cos(lat)*math.cos(a), math.sin(lat), math.cos(lat)*math.sin(a)))
                row.append(self.vertex(p*radius, (i/nu, j/nv), (channel, j/nv)))
            rows.append(row)
        for j in range(nv):
            for i in range(nu):
                a,b = rows[j][i:i+2]
                d,c = rows[j+1][i:i+2]
                if j: self.faces.append((a,d,b))
                if j+1<nv: self.faces.append((b,d,c))

    def export(self):
        mesh = bpy.data.meshes.new(self.name)
        mesh.from_pydata(self.points, [], self.faces)
        mesh.update()
        for name, coords in [("Flow", self.uv), ("LayerEdge", self.domain)]:
            layer = mesh.uv_layers.new(name=name)
            for loop in mesh.loops:
                layer.data[loop.index].uv = coords[loop.vertex_index]
        for face in mesh.polygons:
            face.use_smooth = True
        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.collection.objects.link(obj)
        obj.shape_key_add(name="Basis")
        for i, name in enumerate(KEYS):
            key = obj.shape_key_add(name=name)
            key.data.foreach_set("co", [v for row in self.targets for v in row[i]])


def pressure_shell():
    # Clip spherical Voronoi cells in the tangent plane of each site. Nested
    # rounded rings vault the tile; the lowest bevel lies inside the silhouette.
    shell = Layer("PressureShell")
    count = 34
    sites = []
    for i in range(count):
        y = 1-2*(i+.5)/count
        a = i*2.399963 + .13*math.sin(i*5)
        r = math.sqrt(1-y*y)
        sites.append(Vector((r*math.cos(a), y, r*math.sin(a))))
    for site in sites:
        right = site.cross(Vector((0,1,0))).normalized()
        up = site.cross(right)
        poly = [site + right*x + up*y for x,y in [(-2,-2),(2,-2),(2,2),(-2,2)]]
        for other in sites:
            if other == site: continue
            normal = site-other
            clipped = []
            for a,b in zip(poly, poly[1:]+poly[:1]):
                da,db = a.dot(normal),b.dot(normal)
                if da>=0: clipped.append(a)
                if (da>=0)!=(db>=0): clipped.append(a.lerp(b, da/(da-db)))
            poly = clipped
        rounded = []
        for i,corner in enumerate(poly):
            rounded.extend([corner.lerp(poly[i-1],.055), corner, corner.lerp(poly[(i+1)%len(poly)],.055)])
        perimeter = []
        for a,b in zip(rounded,rounded[1:]+rounded[:1]):
            perimeter.extend(a.lerp(b,j/7) for j in range(7))
        rows = []
        for inset,radius,edge in [(.05,1.,1),(.45,1.,1),(.77,1.,1),(.926,1.,.92),(.964,.992,.48),(.985,.976,0)]:
            row = []
            for q in perimeter:
                diff = (q-site)*inset
                n = (site+diff).normalized()
                # A shared spherical warp meanders across both sides of every joint.
                # Normalization keeps all undisturbed faces on the same round envelope.
                warp = Vector((math.sin(8*n.y+3*n.z)+.28*math.sin(19*n.z-9*n.x),
                               math.cos(7*n.z-5*n.x)+.31*math.sin(23*n.x+4*n.y),
                               math.sin(6*n.x+7*n.y)+.35*math.cos(18*n.y+5*n.z)))
                p = (n+.061*warp).normalized()*radius
                row.append(shell.vertex(p,(.5+diff.dot(right),.5+diff.dot(up)),(edge,(site.y+1)/2),site))
            rows.append(row)
        shell.faces.append(tuple(rows[0]))
        for inner,outer in zip(rows,rows[1:]):
            for i in range(len(inner)):
                k=(i+1)%len(inner)
                shell.faces.append((inner[i],outer[i],outer[k],inner[k]))
    shell.export()


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for name, radii in [("Core",[.953]),("SoftCorona",[1.008,1.065,1.13]),("Lens",[1.21])]:
        layer = Layer(name)
        for i,r in enumerate(radii):
            layer.sphere(r,i/2)
        layer.export()
    pressure_shell()
    bpy.ops.export_scene.gltf(filepath=str(DEST), export_format="GLB", export_yup=True,
                              export_morph=True, export_morph_normal=True, export_texcoords=True,
                              export_animations=False, export_materials="EXPORT")


if __name__ == "__main__":
    main()
