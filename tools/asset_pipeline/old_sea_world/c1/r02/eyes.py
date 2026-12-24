"""Clay study. Eyelashes grow from the resculpted upper and lower rims."""
from math import cos, pi, sin
import random

import bpy
from mathutils.bvhtree import BVHTree

from head import cornea
from sculpt import Cage, MM, V, bell, material, mix, path, satin, sweep


def tears(rows):
    """Medial canthus. The fleshy fold continues behind the opening."""
    c = Cage()
    for k in range(2):
        upper, lower = (rows[key][k] for key in ('upper', 'lower'))
        loops = []
        for i in range(7):
            u = i / 6
            a, b = [path(r, (.01 + 3.48 * u) / 15) for r in (upper, lower)]
            p = mix(a, b, .46 + .36 * satin(u))
            p.y -= .75 + .26 * u
            w = .22 + 1.66 * sin(u * pi) ** .7
            h = .24 + .99 * sin(u * pi) ** .84 + .21 * u
            loops.append([p + V((0, w * cos(t*pi/7) - w*.57, h * sin(t*pi/7)))
                          for t in range(14)])
        c.strip(loops, True)
        c.face(loops[0])
        c.face(loops[-1])
    return c


def iris(sign, suffix, group, tones):
    # A shallow, domed relief with a darker limbus and recessed central pupil.
    c = Cage()
    count = 96
    bands = [(6.26, -.46), (6.26, .044), (6.19, .093), (5.93, .136), (5.65, .148),
             (5.47, .163), (5.17, .19), (4.86, .212), (4.58, .23), (4.31, .257),
             (3.96, .28), (3.54, .31), (3.12, .33), (2.82, .35), (2.36, .371),
             (2.17, .362), (1.62, .387), (.83, .405), (.27, .407)]
    rings = []
    for r, bump in bands:
        line = []
        for i in range(count):
            a = 2*pi*i/count
            x = 29.62 + .52 * sign + r * cos(a) * 1.039
            z = .94 + 1.049 * r * sin(a)
            flutes = (.029*sin(a*23 + r*.21) + .019*cos(42*a) + .018*sin(17*a - r*.45))
            y = cornea(x, z) + bump + flutes * satin((5.9-r)/.6) * satin((r-2.44)/.58)
            line.append(V((x*sign, y, z)))
        rings.append(line)
    c.strip(rings, True)
    c.face(rings[-1])
    c.face(rings[0])
    o = c.finish('Gaze'+suffix, tones[0], group, subdiv=0)
    for t in tones[1:]:
        o.data.materials.append(t)
    for f in o.data.polygons:
        j = f.index // count
        if j < 4:
            f.material_index = 1
        elif j >= 14:
            f.material_index = 2
        elif j in (4, 5, 12, 13):
            f.material_index = 3


def lashes(sign, upper, lower):
    rng = random.Random(134 + sign)
    c = Cage()
    # The ribbon follows the actual outer lip of the upper lid, with a tapered end.
    roots, sizes = [], []
    for j in range(41):
        t = j/40
        point = path(upper, .143 + .851*t)
        point.y -= .035
        point.z -= .115
        roots.append(point)
        s = sin(pi*t)**.44
        sizes.append((.04 + (.135 + .34*satin(t))*s, .05 + .37*s))
    sweep(c, roots, [V((0,0,1))]*len(roots), sizes, 8)
    for j in range(40):
        s = (j + rng.uniform(.04,.94)) / 40
        t = .207 + .759*s
        a = path(upper, t)
        direction = V((sign*(-.31+1.15*s), 1, -.22)).normalized()
        tangent = V((sign, .21-s*.75, .08))
        root = a - direction*.15 - V((0,0,.11))
        scale = (.3 + .69 * sin(s*pi*.86)**.5) * rng.uniform(.69, 1.21)
        for k in range(rng.choice((1,2,2,3))):
            size = scale * (1 if k == 0 else rng.uniform(.54,.91))
            rnd = tangent*rng.uniform(-.85,.89)
            tip = (direction*4.77 + V((sign*(.55+s),-.54,2.19+1.92*s)) + rnd) * size
            guide = [root, root + direction*.58*size, root + direction*2.26*size,
                     root + tip*.7 + direction*.66*size - V((0,0,.39*size)), root + tip]
            r = rng.uniform(.12,.182)*(.75+.34*size)
            sweep(c, guide, [tangent]*len(guide),
                  [(r,r), (1.3*r,r), (r,.75*r), (.66*r,.49*r), (.012,.011)], 5)
    for j in range(33):
        t = .29 + .63 * (j+rng.random())/33
        p = path(lower, t)
        d = V((sign*(t-.46)*1.37, 1.65, -1.48)) * rng.uniform(.58,1.42)
        sweep(c, [p-V((0,.18,0)), p+d*.35, p+d*.64, p+d], [V((1,0,0))]*4,
              [(.061,.077),(.091,.086),(.068,.049),(.008,.01)], 5)
    return c


def brow_hairs(sign, tree):
    """Each short stroke starts just inside the sculpt, then sweeps outwards."""
    c = Cage()
    rng = random.Random(9021 + sign)
    guide = [(10.4,15.74,2.47), (17.33,17.14,3.38), (24.1,18.31,3.10),
             (31.45,19.21,2.83), (38.16,18.84,2.10), (45.2,16.8,1.43),
             (51.8,12.64,.14)]

    def project(u, v, height):
        x, z, breadth = path(guide, u)
        z += breadth * v + sign * (.42 - .75 * bell(u-.59,.28))
        pos, n, _, _ = tree.ray_cast(V((sign*x*MM, -.16, z*MM)), V((0,1,0)), .14)
        pos += n * height * MM
        return V((pos.x, -pos.y, pos.z))/MM

    for i in range(292):
        u = .944 * ((i+rng.random())/292)**1.24
        root = rng.uniform(-.96, .28)
        drift = satin((u-.02)/.41)
        rise = mix(rng.uniform(.84,1.41), rng.uniform(.12,.78), drift)
        if i % 4 == 1 and u > .15:
            root = rng.uniform(.39,1.11)
            rise = -rng.uniform(.33,.97)
        end = min(1, u + mix(.103,.174,drift)*rng.uniform(.61,1.32))
        points, widths = [], []
        thickness = rng.uniform(.119,.204)*(.47+.53*satin(u/.16))
        lift = rng.uniform(.12,.41)
        for j in range(6):
            f = j/5
            t = mix(u,end,f)
            at = root+rise*f + sin(pi*f)*.145
            h = -.12 + .20*satin(5*f) + lift*sin(.89*pi*f)**.88
            w = thickness * (.86 + .33*sin(f*pi)) * (1-.9*satin((f-.48)/.52))
            widths.append((w,w*.87))
            points.append(project(t, at, h))
        sweep(c, points, [V((0,0,1))]*6, widths, 5)
    return c



def install(face, guide, skin, eyes, detail):
    rows = {}
    for key in ('upper', 'lower'):
        rows[key] = [[V((v.x,-v.y,v.z))/MM for v in
                     (face.data.vertices[int(i)].co for i in idx)] for idx in guide[key]]
    tears(rows).finish('Canthi', skin, eyes, subdiv=1)
    iris_tones = [
        material('Iris relief', (.167,.162,.152), .233, .34),
        material('Limbal edge', (.063,.061,.059), .25, .33),
        material('Pupil', (.034,.033,.032), .144, .34),
        material('Iris turn', (.142,.139,.129), .262, .365)]
    line = material('Lash roots', (.053,.045,.038), .63)
    brow = material('Brow relief', (.279,.253,.222), .67)
    tree = BVHTree.FromObject(face, bpy.context.evaluated_depsgraph_get())
    for k, (sign, suffix) in enumerate(((-1,'.R'),(1,'.L'))):
        iris(sign, suffix, detail, iris_tones)
        lashes(sign, rows['upper'][k], rows['lower'][k]).finish('Lids'+suffix,line,detail,subdiv=1)
        brow_hairs(sign, tree).finish('Brows'+suffix, brow, detail, subdiv=1)
