"""Sew, bind and refit arbitrary paper using the same physical fitting step as the body probes."""

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.geometry import barycentric_transform

from . import body, native, pattern
from . import multires as mr
from .rig import write
from .surface import MM, bounded, reject_extra


def relax(data, passes):
    """Project the layout onto the *paper* metric before Cloth. Some modifier stacks
    can use the placed mesh as rest state. Do not trust rest_shape_key alone.
    Weld only the constraint DOFs of corresponding seam endpoints, never UVs."""
    trial = dict(data, fitted=data["wrap"])
    weld(trial, True)
    ids = trial["mapping"]
    xyz = trial["xyz"]
    free = 1 - trial["pins"]
    f = data["faces"]
    e = np.unique(
        np.sort(np.stack((f.ravel(), np.roll(f, 1, axis=1).ravel()), axis=1), axis=1), axis=0
    )
    a, b = ids[e].T
    lengths = np.linalg.norm(np.diff(data["flat"][e], axis=1)[:, 0], axis=1)
    w = free / np.maximum(1, np.bincount(np.r_[a, b]))
    # Simultaneous projections avoid privileging either grain direction.
    for _ in range(passes):
        v = xyz[b] - xyz[a]
        delta = v * (1 - lengths / np.maximum(1e-7, np.linalg.norm(v, axis=1)))[:, None]
        xyz += (
            1.15
            * w[:, None]
            * np.stack(
                [np.bincount(a, x, len(w)) - np.bincount(b, x, len(w)) for x in delta.T], axis=1
            )
        )
    data["placed"] = xyz[ids]
    return data["placed"]


def sew(sc, data, steps, colliders, options):
    reject_extra(
        options,
        "gap_mm skin_mm self_mm bend tension mass quality air tension_stiffness compression_stiffness shear_stiffness bending_damping friction relax",
    )
    for k, a, b in (
        ("gap_mm", 1, 50),
        ("skin_mm", 0.1, 50),
        ("self_mm", 1, 30),
        ("bend", 0.001, 100),
        ("tension", 0.001, 200),
        ("mass", 0.001, 5),
        ("quality", 2, 60),
        ("air", 0, 10),
        ("tension_stiffness", 0.01, 10000),
        ("compression_stiffness", 0.01, 10000),
        ("shear_stiffness", 0.01, 10000),
        ("bending_damping", 0, 1000),
        ("friction", 0, 80),
    ):
        if k in options:
            options[k] = bounded(options[k], a, b, k)
    if "quality" in options:
        options["quality"] = int(options["quality"])
    if type(steps) != int or not 4 <= steps <= 200:
        raise ValueError("落布需要 4–200 步")
    placed = (
        relax(data, int(bounded(options["relax"], 1, 2000, "纸面整形")))
        if options.get("relax")
        else data["wrap"]
    )
    i, j = data["seams"].T
    mesh = bpy.data.meshes.new("OS · 暂存布面")
    sample = bpy.data.objects.new(mesh.name, mesh)
    sc.collection.objects.link(sample)
    try:
        mesh.from_pydata((placed / MM).tolist(), data["seams"].tolist(), data["faces"].tolist())
        mesh.update(calc_edges=True)
        p = {k: data[k].tolist() for k in ("flat", "seams", "pin")}
        if "mounting" in data:
            p["mounting"] = data["mounting"]
        fitted = pattern.cloth_fit(sc, sample, p, colliders, steps, options) * MM
    finally:
        mr.discard(sample)
    disp = np.linalg.norm(fitted - data["wrap"], axis=1)
    space = np.linalg.norm(fitted[i] - fitted[j], axis=1)
    if not np.isfinite(fitted).all() or disp.max() > 900 or disp.max() < 0.001:
        raise ValueError("落布发散或未移动，保留原始纸样")
    threshold = options.get("self_mm", 4)
    if len(space) and space.max() > max(2 * threshold + 3, 16):
        idx = int(space.argmax())
        raise ValueError(
            f"缝线仍相距 {space[idx]:.1f} mm · 点 {i[idx]} 和 {j[idx]}，检查方向、初始位置、别针或增加步数"
        )
    return fitted, {
        "max_mm": float(disp.max()),
        "gap_mm": float(space.max(initial=0)),
        "mean_gap_mm": float(space.mean()) if len(i) else 0.0,
    }


def weld(data, solved):
    """Resolve chains at corners. Retain the cut-to-base map for UV and subsequent fold strokes."""
    flat, faces, pins = data["flat"], data["faces"], data["pin"]
    root = np.arange(len(flat))

    def find(i):
        while root[i] != i:
            root[i] = root[root[i]]
            i = root[i]
        return i

    if solved:
        for a, b in data["seams"]:
            root[find(b)] = find(a)
    mapping = np.unique([find(i) for i in root], return_inverse=True)[1].ravel()
    xyz = average(data["fitted"] if solved else data["wrap"], mapping)
    tri = mapping[faces]
    ordered = np.sort(tri, axis=1)
    if np.any(np.diff(ordered, axis=1) == 0) or len(np.unique(ordered, axis=0)) != len(faces):
        raise ValueError("缝合会形成零面积面或叠面")
    edges = np.vstack([tri[:, i] for i in ((0, 1), (1, 2), (2, 0))])
    if (np.unique(np.sort(edges, axis=1), axis=0, return_counts=True)[1] > 2).any():
        raise ValueError("同一条边上缝了三层或更多面")
    w = np.zeros(len(xyz))
    np.maximum.at(w, mapping, pins)
    data.update(mapping=mapping.astype("<i4"), tri=tri.astype("<i4"), pins=w, xyz=xyz)


def average(v, mapping):
    n = np.bincount(mapping)
    sums = np.zeros((len(n), v.shape[1]))
    np.add.at(sums, mapping, v)
    return sums / n[:, None]


def transfer(rig, xyz, config, edges, *, rest_mesh=None):
    """Sample the closest allowed triangle in the *posed* mesh, then interpolate its actual skin."""
    reject_extra(config, "bones smooth")
    if not rig.arm:
        if config.get("bones"):
            raise ValueError("这具身体没有可绑定的骨架")
        return [], np.zeros((len(xyz), 0))
    allowed = [
        b.name for b in rig.arm.data.bones if b.use_deform and b.name in rig.face.vertex_groups
    ]
    names = config.get("bones", allowed)
    if not names or len(set(names)) != len(names) or set(names) - set(allowed):
        raise ValueError("绑定需要已有的可变形骨名")
    if len(names) == 1:
        return names, np.ones((len(xyz), 1))
    mesh = rest_mesh or rig.face.evaluated_get(bpy.context.evaluated_depsgraph_get()).data
    mesh.calc_loop_triangles()
    tri = mr.get(mesh.loop_triangles, "vertices", "<i4", 3)
    co = mr.points(mesh)
    groups = {rig.face.vertex_groups[name].index: j for j, name in enumerate(names)}
    weights = np.zeros((len(co), len(names)), dtype="<f4")
    for v in mesh.vertices:
        for g in v.groups:
            if g.group in groups:
                weights[v.index, groups[g.group]] = g.weight
    tri = tri[(np.sum(weights, axis=1)[tri] > 0.001).all(1)]
    if not len(tri):
        raise ValueError("找不到允许的蒙皮分区")
    tree = BVHTree.FromPolygons(co, tri, all_triangles=True)
    basis = list(map(Vector, np.eye(3)))
    w = np.zeros((len(xyz), len(names)))
    for i, x in enumerate(xyz / MM):
        p, _, idx, _ = tree.find_nearest(x)
        f = tri[idx]
        bary = barycentric_transform(p, *map(Vector, co[f]), *basis)
        w[i] = np.maximum(np.asarray(bary) @ weights[f], 0)
    w /= np.maximum(w.sum(1, keepdims=True), 1.0e-12)
    a, b = np.concatenate([edges, edges[:, ::-1]]).T
    for _ in range(int(bounded(config.get("smooth", 3), 0, 64, "平顺次数"))):
        avg = np.zeros_like(w)
        np.add.at(avg, a, w[b])
        w = 0.5 * (w + avg / np.bincount(a)[:, None])
    w[w < 1.0e-5] = 0.0
    if (w.sum(1) < 0.001).any():
        raise ValueError("有未绑定顶点")
    return names, w / w.sum(1, keepdims=True)


def inverse(obj, target):
    """Measure each vertex's affine transform from Blender, including preserve-volume skinning."""
    if mr.armature(obj):

        def sample(mm):
            write(obj.data.vertices, mm)
            obj.data.update()
            bpy.context.view_layer.update()
            return pattern.evaluated(obj) * MM

        origin = sample(target)
        cols = np.stack([(sample(target + d) - origin) * 0.01 for d in np.eye(3) * 100.0], axis=2)
        if np.min(np.abs(np.linalg.det(cols))) < 1.0e-6:
            raise ValueError("局部蒙皮不可逆，调整姿势或绑定范围")
        rest = target + np.linalg.solve(cols, (target - origin)[:, :, None])[:, :, 0]
        err = np.max(np.linalg.norm(sample(rest) - target, axis=1))
        if not np.isfinite(err) or err > 0.02:
            raise ValueError(f"蒙皮回写误差 {err:.4f} mm，保留原片")
    else:
        write(obj.data.vertices, target)
        obj.data.update()
        err = 0.0
    return float(err)


def paper_layout(rec, data):
    paper = data["flat"].copy()
    cursor = 0.0
    for panel in rec["curves"]["panels"].values():
        island = paper[slice(*panel["range"])]
        island += np.array([cursor, 0]) - island.min(0)
        cursor = island[:, 0].max() + 15.0
    return paper


def make(rig, name, rec, data):
    mesh = bpy.data.meshes.new("OS · " + name)
    obj = bpy.data.objects.new(mesh.name, mesh)
    rig.scene.collection.objects.link(obj)
    try:
        cfg = rec["spec"].get("studio", {})
        xyz = data["xyz"]
        mesh.from_pydata((xyz / MM).tolist(), [], data["tri"].tolist())
        mesh.update()
        if mesh.validate(verbose=False):
            raise ValueError("布面网格退化")
        mesh.polygons.foreach_set("use_smooth", np.ones(len(mesh.polygons), bool))
        # Each panel gets an independent UV island in a common, undistorted physical scale.
        paper = paper_layout(rec, data)
        layer = mesh.uv_layers.new(name="OS.Paper")
        uv = (paper + 5) / (paper.max() + 10.0)
        layer.uv.foreach_set("vector", np.ascontiguousarray(uv[data["faces"]], "<f4").ravel())
        attr = mesh.attributes.new("OS.Panel", "INT", "FACE")
        facet = np.zeros(len(mesh.polygons), dtype="<i4")
        for i, p in enumerate(rec["curves"]["panels"].values()):
            a, b = p["range"]
            facet[(data["faces"][:, 0] >= a) & (data["faces"][:, 0] < b)] = i
        attr.data.foreach_set("value", facet)
        edges = mr.get(mesh.edges, "vertices", "<i4", 2)
        names, weights = transfer(rig, xyz, cfg.get("binding", {}), edges)
        bind(obj, rig, names, weights)
        pin = obj.vertex_groups.new(name=pattern.PIN)
        for i, v in enumerate(data["pins"]):
            if v > 0:
                pin.add([i], float(v), "REPLACE")
        tint = np.asarray(cfg.get("tint", [0.67, 0.39, 0.16]))
        if tint.shape != (3,) or not ((0 <= tint) & (tint <= 1)).all():
            raise ValueError("检视色需要三项 0–1 数值")
        mat = "OS · 纸样 " + " ".join(str(v) for v in tint)
        mesh.materials.append(bpy.data.materials.get(mat) or native.material(mat, tuple(tint)))
        body.part(obj, "fabric." + name)
        obj["os_fabric"] = name
        rec["bones"] = names
        rec["bind_error_mm"] = inverse(obj, xyz)
        data["rest"] = mr.points(mesh) * MM
        data["weights"] = weights
        return obj
    except Exception:
        mr.discard(obj)
        raise


def bind(obj, rig, names, weights):
    for j, n in enumerate(names):
        group = obj.vertex_groups.new(name=n)
        for i in np.flatnonzero(weights[:, j]):
            group.add([int(i)], float(weights[i, j]), "REPLACE")
    if names:
        arm = obj.modifiers.new("随动", "ARMATURE")
        arm.object = rig.arm
        arm.use_bone_envelopes = False
        driver = next(m for m in rig.face.modifiers if m.type == "ARMATURE")
        arm.use_deform_preserve_volume = driver.use_deform_preserve_volume


# Relative presets for the atelier gauge, not measured textile constants.
FABRICS = {
    "voile": (0.004, 0.009, 50, 2, 1.0),
    "linen": (0.010, 0.32, 116, 12, 2.2),
    "felt": (0.022, 6.4, 210, 45, 3.6),
}


def preset(material):
    mass, bend, stretch, shear, friction = FABRICS[material]
    return dict(
        mass=mass,
        bend=bend,
        tension_stiffness=stretch,
        compression_stiffness=stretch,
        shear_stiffness=shear,
        friction=friction,
    )
