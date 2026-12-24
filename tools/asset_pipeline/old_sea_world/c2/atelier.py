"""Construction points use the same coordinates as C1, with the floor at z=0.
Coordinates are millimetres, with positive depth towards the toes.
"""
import math
from math import sin, cos, pi
import bpy
from sculpt import Cage, V, MM, mix, path, satin, bell, grad, sweep, material

TAU = pi * 2
X, Y, Z = V((1,0,0)), V((0,1,0)), V((0,0,1))
SIDES = [(-1, '.R'), (1, '.L')]
EYES = 1615
HIP = 935
GRIP = V((-287, 295, 1186))
SHOULDER = {s: V((s*165, -15, 1403)) for s, _ in SIDES}
ELBOW = {-1: V((-224, -6, 1108)), 1: V((213, -46, 1106))}
WRIST = {-1: V((-275, 222, 1161)), 1: V((239, 21, 873))}
ANKLE = {s: V((s*67, 0, 83)) for s, _ in SIDES}
KNEE = {s: V((s*76, 19, 497)) for s, _ in SIDES}
PELVIS = {s: V((s*91, 0, HIP)) for s, _ in SIDES}
# Preview swatches in linear light. Painterly surface work belongs to C4.
PALETTE = {
    'Ivory': ((.815, .697, .553), .81),
    'Fold': ((.744, .596, .46), .8),
    'Flax': ((.642, .508, .394), .81),
    'Pearl': ((.976, .858, .71), .22, .13),
    'Thread': ((.597, .346, .112), .49, .31),
    'Gilt': ((.85, .5, .141), .29, .66),
    'Bronze': ((.366, .184, .06), .38, .59),
    'Seal': ((.083, .048, .024), .49, .42),
    'Sash': ((.048, .058, .08), .86),
    'Bias': ((.077, .087, .114), .81),
    'Sea': ((.123, .173, .244), .79),
    'Hem': ((.19, .233, .297), .73),
    'Hide': ((.18, .105, .063), .59),
    'Saddle': ((.243, .144, .085), .6),
    'Stitch': ((.399, .249, .122), .61),
    'Welt': ((.087, .049, .03), .68),
    'Wood': ((.058, .029, .02), .41),
    'Grain': ((.115, .056, .025), .42),
    'Sea glass': ((.035, .185, .329), .19, .32),
    'Lapis': ((.045, .094, .214), .18, .23),
    'Indigo': ((.026, .047, .115), .215, .2),
    'Cyan': ((.066, .332, .461), .216, .25),
    'Skin': ((.72, .413, .278), .59),
    'Lip': ((.523, .211, .161), .57),
    'Nail': ((.732, .379, .282), .4),
    'Honey': ((.35, .158, .069), .57),
    'Ochre': ((.425, .202, .085), .54),
    'Amber': ((.251, .111, .045), .59),
    'Brow': ((.144, .066, .034), .68),
    'Lash': ((.073, .034, .018), .63),
    'Sclera': ((.691, .626, .54), .33),
    'Iris': ((.095, .195, .258), .19),
    'Edge': ((.025, .049, .061), .21),
    'Pupil': ((.009, .015, .022), .122),
}

def dye(key):
    name = 'C2 | '+key
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    color, rough, *metal = PALETTE[key]
    m = material(name, color, rough, .41)
    if metal:
        m.metallic = metal[0]
        m.node_tree.nodes['Principled BSDF'].inputs['Metallic'].default_value = metal[0]
    return m

def bpos(p):
    return V((p[0], -p[1], p[2])) * MM

def point(p):
    return V((p[0], -p[1], p[2])) / MM

def ring(n=32):
    return (i*TAU/n for i in range(n))

def line(n):
    return [i/n for i in range(n+1)]

def shape(z, sections):
    """Hermite loft through profiles (height first, ordered low to high)."""
    if z <= sections[0][0]:
        return sections[0][1:]
    if z >= sections[-1][0]:
        return sections[-1][1:]
    for i in range(len(sections)-1):
        b,c = sections[i:i+2]
        if c[0] >= z:
            a = sections[max(i-1,0)]
            d = sections[min(i+2,len(sections)-1)]
            t = (z-b[0])/(c[0]-b[0])
            def span(u,j,k,v):
                m = (k-u)/(c[0]-a[0])*(c[0]-b[0])
                n = (v-j)/(d[0]-b[0])*(c[0]-b[0])
                return mix(j,k,satin(t)) + t*(1-t)*((1-t)*m-t*n)
            return [span(*q) for q in list(zip(a,b,c,d))[1:]]

def close(cage, loops):
    cage.strip(loops, True)
    cage.face(loops[0])
    cage.face(loops[-1])

def orb(cage, p, radii, axes=(X,Y,Z), n=16, m=10):
    p=V(p)
    a,b,c = [u*r for u,r in zip(axes,radii)]
    close(cage, [[p+(a*cos(t)+b*sin(t))*sin(pi*j/m)-c*cos(pi*j/m)
                  for t in ring(n)] for j in range(m+1)])

def cord(cage, points, width, n=8, axis=Z, depth=1., taper=False):
    """Swept edging. Parallel transport the first cross section."""
    pts=[V(v) for v in points]
    wide=axis
    axes=[]
    radii=[]
    for j,p in enumerate(pts):
        t=j/(len(pts)-1)
        d=(pts[min(j+1,len(pts)-1)]-pts[max(j-1,0)]).normalized()
        wide=wide-d.dot(wide)*d
        if wide.length<.02:
            wide=d.orthogonal()
        wide.normalize()
        axes.append(wide)
        w=width(t) if callable(width) else width
        if taper:
            w*=.06+.94*sin(t*pi)**.55
        radii.append((w,w*depth))
    sweep(cage,pts,axes,radii,n)

def finish(cage,name,mat,group,bind=None,sub=0):
    obj=cage.finish(name,dye(mat),group,subdiv=sub)
    if bind:
        obj['deform']=bind
    return obj

def shell(obj, thickness):
    m=obj.modifiers.new('Returned edge','SOLIDIFY')
    m.thickness=MM*thickness
    m.offset=0
    m.use_rim=True
    return obj

def cloth(name, group, bind, f, nu, vs, mat='Ivory', loop=False,
          thickness=2.3, stripes=(), sub=0, us=None):
    """Continuous square panel or closed tube. Stripes are woven across the
    original quads, so they stay on the fabric as the silhouette deforms."""
    if us is None:
        us=line(nu)[:nu if loop else nu+1]
    if isinstance(vs,int):
        vs=line(vs)
    cage=Cage()
    for_edges=set(vs)
    for a,b,_ in stripes:
        for_edges.update((a,b))
    rows=sorted(for_edges)
    rings=[[f(u,v) for u in us] for v in rows]
    swatches=[mat]
    groups=[]
    for a,b,first,last in zip(rows,rows[1:],rings,rings[1:]):
        cage.connect(first,last,loop)
        for low,high,tag in stripes:
            if low<=(a+b)/2<high:
                if tag not in swatches:
                    swatches.append(tag)
                groups.append((len(cage.quads)-nu,len(cage.quads),swatches.index(tag)))
    o=finish(cage,name,mat,group,bind,sub)
    for tag in swatches[1:]:
        o.data.materials.append(dye(tag))
    for beg,end,k in groups:
        for index in range(beg,end):
            o.data.polygons[index].material_index=k
    if thickness:
        shell(o,thickness)
    return o

def banded(name,group,bind,loops,mat,sub=1):
    c=Cage()
    close(c,loops)
    return finish(c,name,mat,group,bind,sub)

