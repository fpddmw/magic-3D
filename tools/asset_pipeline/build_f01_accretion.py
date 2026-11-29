"""Build the folded outer inflow and crossing disk for the F01 eclipse skin in Blender."""
import math
from pathlib import Path

import bpy
from mathutils import Vector

DEST = Path(__file__).resolve().parents[2] / "game/art_kit/families/F01_core/accretion/streams.glb"
TAU = math.tau
# A fixed world orientation. The cut and reverse sides are actual geometry.
EAST = Vector((.968, 0, .25)).normalized()
NORMAL = Vector((-.248, -.13, .960)).normalized()
UP = NORMAL.cross(EAST).normalized()
def point(x, y, z):
    p = x * EAST + y * UP + z * NORMAL
    return (p.x, -p.z, p.y)

def sheets(name, patches, sample, nu, nv):
    verts, faces, coords, ids = [], [], [], []
    for k, patch in enumerate(patches):
        start = len(verts)
        for i in range(nu + 1):
            u = i / nu
            for j in range(nv + 1):
                v = j / nv
                verts.append(point(*sample(patch, u, v)))
                coords.append((u, 1-v))
                ids.append(((k+.5)/len(patches), .5))
                a = start + i*(nv+1)+j
                if i < nu and j < nv:
                    faces.append((a, a+nv+1, a+nv+2, a+1))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    for label, values in [("Flow", coords), ("Stream", ids)]:
        uv = mesh.uv_layers.new(name=label)
        for loop in mesh.loops:
            uv.data[loop.index].uv = values[loop.vertex_index]
    for face in mesh.polygons: face.use_smooth = True
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)

def mantle(p, u, v):
    start, reach, curl, breadth, depth = p
    t = v-.5
    flare = math.sin(math.pi*u)**.69
    a = start-curl*(u**.82) + t*breadth*(.12+1.18*flare)*(1-.72*u)
    r = .965 + reach*u**1.22 + t*.16*flare + .019*math.sin(13*u+start)*flare
    z = depth+.18*math.sin(4*u+start) + .19*math.sin(t*5+u*5+start)*flare
    return r*math.cos(a), r*math.sin(a), z

def belt(p, u, v):
    start, sweep, radius, breadth, tilt, depth = p
    if radius == 1.16:
        x = 1.78 - 3.68*u
        shoulder = min(1., abs(x))
        width = (.045+.17*shoulder**1.7) * (.11+.89*math.sin(math.pi*u)**.61)
        y = .326*x + .035*x*x + .047*math.sin(2.1*x) + (v-.5)*width
        z = 1.16 - .31*x*x + .036*math.sin(6*u+v*1.7)
        return x, y, z
    a = start+u*sweep
    spread = math.sin(math.pi*u)**.66
    r = radius + (v-.5)*breadth*(.09+.91*spread) + .027*math.sin(3*a+radius)
    # Near arc cuts across the void; the far arc passes behind the opaque nucleus.
    x, y, z = r*math.cos(a), r*math.sin(a)*tilt, r*math.sin(a)*.98
    y += .12*math.cos(2*a+.6) + .022*math.sin(6*a) + (v-.5)*.032*spread
    slant = .32
    return x*math.cos(slant)-y*math.sin(slant), x*math.sin(slant)+y*math.cos(slant), z+depth

bpy.ops.wm.read_factory_settings(use_empty=True)
sheets("Mantles", [
    (1.70,1.76,1.12,.70,-.21), (2.32,1.25,1.23,.83,-.18),
    (2.76,1.08,1.36,.25,.04), (3.48,1.62,.95,.54,-.10),
    (4.17,1.71,1.13,.89,-.08), (4.88,1.06,1.26,.42,.10),
    (5.29,1.87,1.17,.81,-.15), (6.02,1.50,.80,.26,.03),
    (.53,1.36,1.44,.38,-.12)], mantle, 88, 12)
sheets("Crossing", [
    (-.10,3.35,1.16,.28,.035,.05), (.24,2.49,1.33,.23,.11,-.045),
    (1.19,2.08,1.55,.16,.09,-.08), (-.58,1.93,1.59,.11,.12,-.16),
    (2.48,2.77,1.71,.18,.16,-.20), (4.42,2.87,1.36,.19,.15,-.10)
], belt, 110, 9)
bpy.ops.export_scene.gltf(filepath=str(DEST), export_format="GLB", export_yup=True,
                          export_texcoords=True, export_animations=False)
