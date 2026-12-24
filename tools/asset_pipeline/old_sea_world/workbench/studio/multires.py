"""Edit genuine Blender grids in rest space. Posed geometry is only ever a readout."""

from contextlib import contextmanager
from functools import cached_property

import bpy
import numpy as np

from .rig import write
from .surface import MM, Surface, hash_array, unit


def get(items, field, dtype, width=1):
    a = np.empty(len(items) * width, dtype=dtype)
    items.foreach_get(field, a)
    return a.reshape(-1, width) if width > 1 else a


def points(mesh):
    return get(mesh.vertices, "co", "<f4", 3)


def topology(mesh):
    # A flat array of corner indices alone does not distinguish mixed tri/quad layouts.
    sizes = get(mesh.polygons, "loop_total", "<i4")
    ids = get(mesh.loops, "vertex_index", "<i4")
    if not len(sizes) or not len(ids) or not np.all(np.isin(sizes, [3, 4])):
        raise ValueError("工作面只接受三角形或四边形")
    if len(np.unique(ids)) != len(mesh.vertices):
        raise ValueError("工作面存在孤点，先在源工程清理")
    return hash_array(ids if (sizes == 4).all() else np.concatenate((sizes, ids)))


def fingerprint(mesh):
    co = points(mesh)
    if not np.isfinite(co).all():
        raise ValueError("坐标异常")
    return {
        "points": len(co),
        "faces": len(mesh.polygons),
        "topology": topology(mesh),
        "coords": hash_array(co),
    }


def grids(obj):
    return next((m for m in obj.modifiers if m.type == "MULTIRES"), None)


def level(obj):
    mod = grids(obj)
    return mod.total_levels if mod else 0


def armature(obj):
    return next((m.object for m in obj.modifiers if m.type == "ARMATURE"), None)


def validate(obj):
    if obj.type != "MESH" or obj.data.shape_keys or obj.data.library or obj.library:
        raise ValueError("需要本地、无形态键的控制网。先在源件副本收定静止形")
    if not np.allclose(np.array(obj.matrix_world), np.eye(4), atol=1e-6, rtol=0):
        raise ValueError("身体需位于原点，比例 1、无旋转，动作位移留在骨架")
    types = tuple(
        m.type
        for m in obj.modifiers
        if not (m.type == "NODES" and m.name == "OS · 关节修形")
        and not (
            m.type == "SUBSURF"
            and m.name == "OS · 同级普通细分"
            and grids(obj)
            and not grids(obj).show_viewport
        )
    )
    if types not in ((), ("ARMATURE",), ("MULTIRES",), ("MULTIRES", "ARMATURE")):
        raise ValueError("身体只支持 Multires 在前、骨架在后，两者均可省略")
    multi = grids(obj)
    if multi and (multi.is_external or not multi.total_levels):
        raise ValueError("多分辨率位移要先打包在工程中，至少保留一级")
    if "ARMATURE" in types and not armature(obj):
        raise ValueError("骨架目标缺失")
    if len(obj.data.edges) == 0:
        raise ValueError("控制网没有边")
    return fingerprint(obj.data)


@contextmanager
def active(obj, *others):
    """Some multires operators require actual selection even with a context override."""
    layer = bpy.context.view_layer
    current, selected = layer.objects.active, list(bpy.context.selected_objects)
    if bpy.context.mode != "OBJECT":
        raise ValueError("请先切回物体模式")
    locks = []
    try:
        for ob in selected:
            ob.select_set(False)
        for ob in (obj, *others):
            locks.append((ob, ob.hide_select))
            ob.hide_select = False
            ob.select_set(True)
        layer.objects.active = obj
        layer.update()
        with bpy.context.temp_override(
            object=obj,
            active_object=obj,
            selected_objects=[obj, *others],
            selected_editable_objects=[obj, *others],
        ):
            yield
    finally:
        for ob, lock in locks:
            ob.select_set(False)
            ob.hide_select = lock
        for ob in selected:
            ob.select_set(True)
        layer.objects.active = current


def discard(obj):
    data = obj.data
    bpy.data.objects.remove(obj, do_unlink=True)
    if not data.users:
        bpy.data.meshes.remove(data)


@contextmanager
def rest_copy(obj, *, base=None, copy=True):
    """Unparented local scratch object. Never pose or sculpt the source during a read."""
    tmp = obj.copy()
    data = base if base is not None else obj.data
    tmp.data = data.copy() if copy else data
    tmp.parent = None
    tmp.animation_data_clear()
    tmp.constraints.clear()
    tmp.matrix_world.identity()
    tmp.hide_viewport = tmp.hide_render = False
    for mod in list(tmp.modifiers):
        if mod.type != "MULTIRES":
            tmp.modifiers.remove(mod)
    bpy.context.scene.collection.objects.link(tmp)
    try:
        tmp.hide_set(False)
        bpy.context.view_layer.update()
        yield tmp
    finally:
        discard(tmp)


def plain_options(source, mod):
    for k in ("quality", "uv_smooth", "boundary_smooth", "use_creases"):
        setattr(mod, k, getattr(source, k))


def subdivide(obj, depth, settings=None):
    if grids(obj) or not isinstance(depth, int) or not 1 <= depth <= 6:
        raise ValueError("只为尚无 Multires 的工作面建 1–6 级")
    mod = obj.modifiers.new("Multires", "MULTIRES")
    obj.modifiers.move(len(obj.modifiers) - 1, 0)
    if settings:
        plain_options(settings, mod)
    else:
        mod.quality = 4
    with active(obj):
        for _ in range(depth):
            if "FINISHED" not in bpy.ops.object.multires_subdivide(
                modifier=mod.name, mode="CATMULL_CLARK"
            ):
                raise RuntimeError("创建雕刻层失败")
    mod.sculpt_levels = mod.render_levels = depth
    mod.levels = min(2, depth)
    bpy.context.view_layer.update()
    return mod


def resolution(obj, requested=None):
    n = level(obj)
    if requested in (None, "top"):
        return n
    if not isinstance(requested, int) or not 0 <= requested <= n:
        raise ValueError(f"此网格只有 0–{n} 级")
    return requested


@contextmanager
def evaluated(obj, depth=None, *, plain=False):
    """Yield an evaluated mesh valid only inside this context. 'plain' keeps the same cage."""
    depth = resolution(obj, depth)
    mod = grids(obj)
    previous = (mod.levels, mod.show_viewport) if mod else None
    shown = obj.modifiers.get("OS · 同级普通细分")
    was_shown = shown.show_viewport if shown else False
    sub = None
    try:
        if shown:
            shown.show_viewport = False
        if mod:
            mod.show_viewport = bool(depth and not plain)
            mod.levels = depth
        if plain and depth:
            sub = obj.modifiers.new("同级普通细分", "SUBSURF")
            # Disabled Multires must remain first, even for ordinary Catmull–Clark.
            obj.modifiers.move(len(obj.modifiers) - 1, 1)
            plain_options(mod, sub)
            sub.levels = depth
        bpy.context.view_layer.update()
        dg = bpy.context.evaluated_depsgraph_get()
        yield obj.evaluated_get(dg).data
    finally:
        if sub:
            obj.modifiers.remove(sub)
        if mod:
            mod.levels, mod.show_viewport = previous
        if shown:
            shown.show_viewport = was_shown
        bpy.context.view_layer.update()


def real(obj, depth=None, **opts):
    with evaluated(obj, depth, **opts) as mesh:
        return points(mesh) * MM


def difference(obj, depth=None):
    with evaluated(obj, depth) as m:
        key, surface = topology(m), points(m) * MM
    with evaluated(obj, depth, plain=True) as m:
        if key != topology(m):
            raise ValueError("雕刻层与普通细分点序不同，不能逐点求差")
        plain = points(m) * MM
    return plain, surface - plain


def exact_mesh(obj):
    dg = bpy.context.evaluated_depsgraph_get()
    return bpy.data.meshes.new_from_object(
        obj.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg
    )


def reshape(obj, target, *, tolerance=0.006):
    """Write in top-level order. Return measured maximum error (mm); caller owns the scratch."""
    mod = grids(obj)
    before = mod.levels, mod.show_viewport
    helper = None
    try:
        mod.levels, mod.show_viewport = mod.total_levels, True
        bpy.context.view_layer.update()
        mesh = exact_mesh(obj)
        helper = bpy.data.objects.new("Multires · 同序源", mesh)
        bpy.context.scene.collection.objects.link(helper)
        if target.shape != (len(mesh.vertices), 3) or not np.isfinite(target).all():
            raise ValueError("高层位移与当前工作面不匹配")
        write(mesh.vertices, target)
        mesh.update()
        with active(obj, helper):
            if "FINISHED" not in bpy.ops.object.multires_reshape(modifier=mod.name):
                raise RuntimeError("Blender 未能写入多分辨率层")
        actual = real(obj)
        error = float(np.linalg.norm(actual - target, axis=1).max())
        if not np.isfinite(error) or error > tolerance:
            raise ValueError(f"写后重读最大误差 {error:.6f} mm，保留原表面")
        return error
    finally:
        if helper:
            discard(helper)
        mod.levels, mod.show_viewport = before
        bpy.context.view_layer.update()


def shape_id(obj, base=None):
    with rest_copy(obj, base=base, copy=False) as tmp:
        cage = validate(tmp)
        if level(tmp):
            with evaluated(tmp) as mesh:
                cage["upper"] = fingerprint(mesh)
        return cage


def groups(mesh, names):
    data = {name: np.zeros(len(mesh.vertices)) for name in names}
    for v in mesh.vertices:
        for g in v.groups:
            data[names[g.group]][v.index] = g.weight
    return data


class WorkingSurface(Surface):
    """Reuse masks and brushes on mixed faces and large grids, without padding triangles."""

    def __init__(self, mesh, names=(), masks=None):
        self.rest = points(mesh) * MM
        self.n = len(self.rest)
        self.topology = topology(mesh)
        self.identity = hash_array(points(mesh))
        self.definitions = masks or {}
        self._cache = {}
        self._stack = set()
        self._mesh = mesh
        self._names = names

    @cached_property
    def normals(self):
        return unit(get(self._mesh.vertices, "normal", "<f4", 3) * np.sign(MM))

    @cached_property
    def links(self):
        e = get(self._mesh.edges, "vertices", "<i4", 2)
        return np.concatenate((e, e[:, ::-1])).T

    @property
    def dst(self):
        return self.links[0]

    @property
    def src(self):
        return self.links[1]

    @cached_property
    def degree(self):
        return np.maximum(np.bincount(self.dst, minlength=self.n), 1)

    @cached_property
    def groups(self):
        # A high mesh may have hundreds of bone groups. Read only those requested.
        return dict.fromkeys(self._names)

    def group(self, name):
        if name not in self.groups:
            raise ValueError("未找到顶点组 · " + str(name))
        if self.groups[name] is None:
            attr = self._mesh.attributes.get(name)
            if attr and attr.data_type == "FLOAT" and attr.domain == "POINT":
                self.groups[name] = get(attr.data, "value", "<f4").astype(float)
            else:
                idx = self._names.index(name)
                vals = np.zeros(self.n)
                for v in self._mesh.vertices:
                    for g in v.groups:
                        if g.group == idx:
                            vals[v.index] = g.weight
                            break
                self.groups[name] = vals
        return self.groups[name]

    def mask(self, spec):
        if isinstance(spec, dict) and "attribute" in spec:
            attr = self._mesh.attributes.get(spec["attribute"])
            if (
                not attr
                or attr.domain != "POINT"
                or attr.data_type != "FLOAT"
                or not spec["attribute"].startswith("OS.Fixed.")
            ):
                raise ValueError("固定分区缺失")
            w = get(attr.data, "value", "<f4")
            return (w > 1.0e-7).astype(float) if spec["hard"] else w.clip(0, 1)
        return super().mask(spec)

    def distance(self, ids, radius):
        # Walk only reachable vertices, without constructing a million Python lists.
        import heapq

        starts = np.argsort(self.dst, kind="stable")
        bounds = np.r_[0, np.cumsum(np.bincount(self.dst, minlength=self.n))]
        nbrs = self.src[starts]
        dist = np.full(self.n, np.inf)
        if (ids < 0).any() or (ids >= self.n).any():
            raise ValueError("表面起点不在当前层")
        queue = [(0.0, int(i)) for i in ids]
        dist[ids] = 0.0
        heapq.heapify(queue)
        while queue:
            d, i = heapq.heappop(queue)
            if d > dist[i]:
                continue
            js = nbrs[bounds[i] : bounds[i + 1]]
            spans = np.linalg.norm(self.rest[js] - self.rest[i], axis=1) + d
            for j, new in zip(js, spans):
                if new < dist[j] and new < radius:
                    dist[j] = new
                    heapq.heappush(queue, (new, int(j)))
        return dist
