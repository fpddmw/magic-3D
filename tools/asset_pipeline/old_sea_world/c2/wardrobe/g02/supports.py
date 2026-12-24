"""Local pin bed, right side keeper and forearm loop. No full belt or back panel."""

import numpy as np
from studio import body, drape, fitting, native
from studio import multires as mr
from studio.surface import MM


def mount(rig, ob, bone, bind):
    body.part(ob, "attached")
    ob["G02"] = bone
    if bind:
        co = mr.points(ob.data) * MM
        fitting.bind(ob, rig, [bone], np.ones((len(co), 1)))
        fitting.inverse(ob, co)
    return ob


def fittings(rig, bind=False):
    sc = rig.scene
    brass = native.material("G02 · 针扣", [0.56, 0.293, 0.090], 0.38)
    linen = native.material("G02 · 针床", [0.729, 0.642, 0.50], 0.75)

    def ribbon(name, bone, x, y, z, edge=False):
        xyz = np.stack([x, y, z], -1)
        along, across = x.shape
        n = along * across
        nrm = np.cross(np.gradient(xyz, axis=0), np.gradient(xyz, axis=1))
        nrm /= np.maximum(1.0e-9, np.linalg.norm(nrm, axis=2)[:, :, None])
        pts = np.concatenate([xyz + nrm, xyz - nrm]).reshape(-1, 3)
        f = []
        slots = []
        for i in range(along - 1):
            for j in range(across - 1):
                a = i * across + j
                q = [a, a + across, a + across + 1, a + 1]
                f.extend([q, [k + n for k in q[::-1]]])
                slots.extend([int(edge and j in (2, across - 4)), 0])
        g = np.arange(n).reshape(along, across)
        rim = np.r_[g[:-1, 0], g[-1, :-1], g[:0:-1, -1], g[0, :0:-1]]
        for a, b in zip(rim, np.roll(rim, -1)):
            f.append([a, a + n, b + n, b])
            slots.append(0)
        ob = native.mesh(sc, name, pts, np.asarray(f), [linen, brass])
        for face, i in zip(ob.data.polygons, slots):
            face.material_index = i
        return mount(rig, ob, bone, bind)

    def grid(n, m):
        return np.meshgrid(np.linspace(0.0, 1.0, n), np.linspace(-1.0, 1.0, m), indexing="ij")

    def hump(u, c, w):
        return np.exp(-(((u - c) / w) ** 2))

    t, u = grid(51, 41)
    a = t * 2.23 + 0.12
    width = 20 + 21 * np.sin(t * np.pi) ** 0.74
    pleat = 4 * hump(u, -0.82, 0.12) + 6 * hump(u, -0.19, 0.23) + 10 * hump(u, 0.63, 0.24)
    r = 82 + pleat * 0.73
    x = 130 + u * width + 13 * np.sin(t * np.pi)
    y = -54 + r * np.cos(a)
    z = 1329 + (58 + pleat * 0.78) * np.sin(a) - 0.398 * (x - 130) - 5 * hump(t, 0.17, 0.19)
    z -= 8 * np.maximum(u, 0) * hump(t, 0.29, 0.27)
    ribbon("G02_肩针床", "LeftShoulder", x, y, z, True)
    t, u = grid(49, 25)
    a = -2.25 + t * 1.93
    r = 1 + (0.014 * np.cos(u * 4) + 0.029 * hump(u, 0.72, 0.18))
    x = 29 + 126 * r * np.sin(a)
    y = -2 + 96 * r * np.cos(a) + 7 * hump(t, 0.55, 0.10)
    z = 1069 - 50 * (t - 0.36) + u * 16 + 5 * hump(t, 0.49, 0.24)
    ribbon("G02_腰侧暗袢", "Spine", x, y, z)
    t, u = grid(73, 17)
    a = t * 2 * np.pi
    r = 36.6 + 1.8 * hump(u, 0.65, 0.17) + 2 * hump(u, -0.79, 0.2)
    x = -209 + r * np.cos(a) - u * 2.5
    y = -4 + u * 11 + 9 * np.cos(a) - 8 * np.sin(a)
    z = 1106 + r * np.sin(a) + u * 2.0
    ribbon("G02_前臂内袢", "RightForeArm", x, y, z, True)
    clasp = dict(
        name="G02_左肩针扣",
        centre=[130, 59, 1347],
        axis=[0.21, 0.93, 0.32],
        profile=[
            [-34, 15, 15],
            [-11, 17, 17],
            [-8, 27, 27],
            [-6, 29, 29],
            [-3, 29, 29],
            [-2, 28, 28],
            [-1, 25, 25],
            [-1.7, 24, 24],
            [-1, 21, 21],
            [0.5, 20, 20],
            [0.15, 18, 18],
            [1.5, 9, 9],
            [2, 8, 8],
            [4.5, 7, 7],
            [6, 4, 4],
            [6.4, 2, 2],
        ],
        metal=0.46,
        roughness=0.38,
        color=[0.59, 0.348, 0.114],
    )
    ob = drape.support(sc, clasp)
    axis = np.array(clasp["axis"])
    axis /= np.linalg.norm(axis)
    co = mr.points(ob.data) * MM
    for j in range(72):
        angle = j * 2 * np.pi / 72
        co[72 * 10 + j] += axis * (1.18 * np.cos(12 * angle))
        co[72 * 11 + j] += axis * (0.94 * np.cos(12 * angle))
    from studio.rig import write

    write(ob.data.vertices, co)
    ob.data.update()
    mount(rig, ob, "LeftShoulder", bind)


def comb(rig):
    """Reversible stand-off on the long front locks, using the 781 draped envelope."""
    from studio.surface import fade

    for ob in rig.scene.objects:
        if ob.type != "MESH" or not ob.name.startswith("Flow_") or ob.name == "Flow_Cap":
            continue
        v = mr.points(ob.data) * MM
        x, y, z = v.T
        taper = fade((1448 - z) / 139) * fade((y - 9) / 65) * fade((-x + 20) / 60)
        fall = np.interp(z, [1160, 1200, 1250, 1310, 1400], [12, 27, 43, 40, 22])
        if np.max(taper) < 0.002:
            continue
        q = v.copy()
        q[:, 1] += taper * fall
        ob.shape_key_add(name="R14b", from_mix=False)
        key = ob.shape_key_add(name="G02 · 披片净空", from_mix=False)
        key.data.foreach_set("co", np.ascontiguousarray(q / MM, np.float32).ravel())
        key.value = 1
        ob.data.update()
    import bpy

    bpy.context.view_layer.update()
