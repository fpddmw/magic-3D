"""Small mesh-editing vocabulary for the Old Sea bust. Local drawing coordinates
are mm, X viewer's right, depth positive forwards, Z height above the eye line.
Only conversion to Blender's right-handed frame happens in finish()."""
from math import cos, pi, sin, exp
import bpy
import bmesh
from mathutils import Vector

MM = .001
V = Vector


def mix(a, b, t):
    return a + (b - a) * t


def path(pts, t):
    """Catmull-Rom on equal intervals, preserving end tangent."""
    p = [V(v) for v in pts]
    u = min(1, max(0, t)) * (len(p) - 1)
    i = min(len(p)-2, int(u))
    s = u - i
    b, c = p[i:i+2]
    a = p[i-1] if i else b * 2 - c
    d = p[i+2] if i+2 < len(p) else c * 2 - b
    return b + .5*s*(c-a + s*(2*a - 5*b + 4*c - d + s*(3*(b-c) + d-a)))


def grad(x, keys):
    for (a,y),(b,z) in zip(keys, keys[1:]):
        if x <= b:
            return mix(y, z, max(0, (x-a)/(b-a)))
    return keys[-1][1]


def satin(x):
    t = max(0, min(1, x))
    return t*t*(3-2*t)


def bell(x, size=1):
    return exp(-(x/size)**2)


def material(label, color, rough=.62, spec=.28):
    mat = bpy.data.materials.new(label)
    mat.use_nodes = True
    mat.diffuse_color = (*color, 1.)
    mat.roughness = rough
    node = mat.node_tree.nodes.get('Principled BSDF')
    node.inputs['Base Color'].default_value = mat.diffuse_color
    node.inputs['Roughness'].default_value = rough
    node.inputs['Specular IOR Level'].default_value = spec
    return mat


class Cage:
    def __init__(self):
        self.pts = []
        self.quads = []
        self.indices = {}
        self.tags = {}

    def vertex(self, p):
        key = tuple(round(x, 4) for x in p)
        if key not in self.indices:
            self.indices[key] = len(self.pts)
            self.pts.append(V(p))
        return self.indices[key]

    def face(self, points):
        q = tuple(dict.fromkeys(self.vertex(p) for p in points))
        if len(q) > 2:
            self.quads.append(q)

    def connect(self, a, b, loop=False, skip=()):
        assert len(a) == len(b), (len(a),len(b))
        for i in range(0 if loop else 1, len(a)):
            if i-1 not in skip:
                self.face((a[i-1], a[i], b[i], b[i-1]))

    def strip(self, rings, loop=False):
        for a,b in zip(rings, rings[1:]):
            self.connect(a, b, loop)
        return rings[-1]

    def tag(self, name, points):
        self.tags.setdefault(name, set()).update(self.vertex(p) for p in points)

    def reflect(self):
        orig = len(self.pts)
        ids = [self.vertex((-x,y,z)) for x,y,z in self.pts[:orig]]
        self.quads.extend([tuple(ids[i] for i in reversed(q)) for q in self.quads])
        for name,ind in list(self.tags.items()):
            self.tags[name[:-2]+'.L' if name.endswith('.R') else name] = (
                (set() if name.endswith('.R') else ind) | {ids[i] for i in ind})

    def finish(self, name, mat, collection, subdiv=2, warp=None):
        coords = []
        for p in self.pts:
            x,y,z = p if warp is None else warp(p.copy())
            coords.append((x*MM, -y*MM, z*MM))
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(coords, [], self.quads)
        mesh.update()
        obj = bpy.data.objects.new(name, mesh)
        collection.objects.link(obj)
        for label,ids in self.tags.items():
            obj.vertex_groups.new(name=label).add(list(ids), 1, 'REPLACE')
        bm=bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        bm.to_mesh(mesh)
        bm.free()
        mesh.materials.append(mat)
        for p in mesh.polygons:
            p.use_smooth = True
        if subdiv:
            mod=obj.modifiers.new('Sculpt | limit surface','SUBSURF')
            mod.levels=mod.render_levels=subdiv
            mod.show_only_control_edges=True
        return obj


def sweep(cage, centers, axes, radii, slices=8, flute=None):
    """Closed, tapering section along a guide. axes supply the wide direction,
    projected into the local normal plane. radii are semi-axes in mm."""
    prev_axis=None
    rings=[]
    for j,(p,axis,(w,h)) in enumerate(zip(centers,axes,radii)):
        tangent=(centers[min(j+1,len(centers)-1)]-centers[max(0,j-1)]).normalized()
        wide=(axis-tangent*axis.dot(tangent)).normalized()
        if prev_axis is not None and prev_axis.dot(wide)<0:
            wide=-wide
        narrow=tangent.cross(wide)
        prev_axis=wide
        def surface(i):
            u=i/slices
            profile=flute(u,j) if flute else 1.
            return p + (wide*(w*cos(u*2*pi))+narrow*(h*sin(u*2*pi)))*profile
        rings.append([surface(i) for i in range(slices)])
    cage.strip(rings,True)
    cage.face(rings[0])
    cage.face(rings[-1])
    return rings

