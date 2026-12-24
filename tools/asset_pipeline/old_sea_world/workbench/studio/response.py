"""Native pose-space corrections, interpolated through Multires *before* the armature.

A vector on each control point is propagated by Blender onto the actual grid. A transform
variable on the local bone sets the mask strength. No frame numbers, handlers or script drivers.
"""

import math

import bpy
import numpy as np

from . import multires as mr
from .surface import MM, bounded, hash_array, reject_extra

MODIFIER = "OS · 关节修形"


def check(rig, driver):
    reject_extra(driver, "bone axis range")
    if not rig.arm or driver["bone"] not in rig.arm.pose.bones:
        raise ValueError("需要当前骨架上一根有效的骨")
    if driver["axis"] not in ("X", "Y", "Z"):
        raise ValueError("关节修形需要局部 XYZ 中的一个轴")
    a, b = [bounded(angle, -180, 180, "关节角度") for angle in driver["range"]]
    if abs(a - b) < 0.01:
        raise ValueError("起止角不能相同")


def generate(rig, tmp, layers):
    active = list(layers)
    if not active:
        return None
    group = bpy.data.node_groups.new(MODIFIER, "GeometryNodeTree")
    try:
        group.interface.new_socket(
            name="Geometry", in_out="INPUT", socket_type="NodeSocketGeometry"
        )
        group.interface.new_socket(
            name="Geometry", in_out="OUTPUT", socket_type="NodeSocketGeometry"
        )

        def add(kind, x, y=0):
            node = group.nodes.new(kind)
            node.location = (x, y)
            return node

        connect = group.links.new
        current = add("NodeGroupInput", -260)
        for i, (edit, table) in enumerate(active):
            key = f"OS.Amend.{i}"
            driver = edit["operation"]["trigger"]
            check(rig, driver)
            if key in tmp.data.attributes:
                raise ValueError("已有同名修形属性 · " + key)
            attr = tmp.data.attributes.new(key, "FLOAT_VECTOR", "POINT")
            vec = np.zeros((len(tmp.data.vertices), 3), dtype="<f4")
            vec[table["indices"]] = table["mm"] * edit["weight"] / MM
            attr.data.foreach_set("vector", vec.ravel())
            node = add("GeometryNodeInputNamedAttribute", i * 600 - 225, -195)
            node.data_type = "FLOAT_VECTOR"
            node.inputs["Name"].default_value = key
            scale = add("ShaderNodeMapRange", i * 600 - 225, -380)
            scale.interpolation_type = "SMOOTHSTEP"
            scale.clamp = True
            a, b = [math.radians(v) for v in driver["range"]]
            scale.inputs["From Min"].default_value = min(a, b)
            scale.inputs["From Max"].default_value = max(a, b)
            scale.inputs["To Min"].default_value = float(b < a)
            scale.inputs["To Max"].default_value = float(b > a)
            d = scale.inputs[0].driver_add("default_value").driver
            d.type = "AVERAGE"
            var = d.variables.new()
            var.name = "angle"
            var.type = "TRANSFORMS"
            target = var.targets[0]
            target.id = rig.arm
            target.bone_target = driver["bone"]
            target.transform_type = "ROT_" + driver["axis"]
            target.rotation_mode = "XYZ"
            target.transform_space = "LOCAL_SPACE"
            amount = add("ShaderNodeVectorMath", i * 600, -200)
            amount.operation = "SCALE"
            connect(node.outputs["Attribute"], amount.inputs[0])
            connect(scale.outputs[0], amount.inputs["Scale"])
            move = add("GeometryNodeSetPosition", i * 600 + 190)
            move.label = edit["name"]
            connect(current.outputs["Geometry"], move.inputs["Geometry"])
            connect(amount.outputs["Vector"], move.inputs["Offset"])
            current = move
        sink = add("NodeGroupOutput", len(active) * 600)
        connect(current.outputs["Geometry"], sink.inputs["Geometry"])
        tmp.data.update()
        return group
    except Exception:
        bpy.data.node_groups.remove(group)
        raise


def signature(mesh, group, arm):
    from .form import digest

    if not group or not group.animation_data:
        raise ValueError("缺少角度驱动")
    curves = []
    for f in group.animation_data.drivers:
        drv = f.driver
        t = drv.variables[0].targets[0]
        if t.id != arm or f.mute or drv.type != "AVERAGE":
            raise ValueError("关节驱动已改变")
        curves.append(
            (f.data_path, t.bone_target, t.transform_type, t.rotation_mode, t.transform_space)
        )
    structure = []
    for n in group.nodes:
        values = []
        if n.type == "INPUT_NAMED_ATTRIBUTE":
            name = n.inputs["Name"].default_value
            attr = mesh.attributes.get(name)
            if not attr or attr.data_type != "FLOAT_VECTOR" or attr.domain != "POINT":
                raise ValueError("控制网修形向量已丢失")
            values = [name, hash_array(mr.get(attr.data, "vector", "<f4", 3))]
        elif n.type == "MAP_RANGE":
            values = [n.interpolation_type, *[v.default_value for v in list(n.inputs)[1:5]]]
        elif n.type == "VECT_MATH":
            values = [n.operation]
        structure.append((n.name, n.type, n.mute, values))
    links = sorted(
        (e.from_node.name, e.from_socket.identifier, e.to_node.name, e.to_socket.identifier)
        for e in group.links
    )
    return digest([curves, structure, links])


def validate(rig, state):
    obj = rig.face
    mod = obj.modifiers.get(MODIFIER)
    if "response" in state:
        if (
            not mod
            or mod.type != "NODES"
            or not mod.show_render
            or not mod.show_viewport
            or obj.modifiers[-2] != mod
            or obj.modifiers[-1].type != "ARMATURE"
            or signature(obj.data, mod.node_group, rig.arm) != state["response"]
        ):
            raise ValueError("关节修形不在蒙皮前或已在图层外修改")
    elif mod:
        raise ValueError("未知的关节修形修改器")


def apply(rig, tmp, layers, state):
    group = generate(rig, tmp, layers)
    obj = rig.face
    mod = obj.modifiers.get(MODIFIER)
    previous = mod.node_group if mod else None
    if group:
        state["response"] = signature(tmp.data, group, rig.arm)
        if not mod:
            mod = obj.modifiers.new(MODIFIER, "NODES")
            obj.modifiers.move(len(obj.modifiers) - 1, len(obj.modifiers) - 2)
        mod.node_group = group
    elif mod:
        obj.modifiers.remove(mod)
        state.pop("response", None)
    if previous and not previous.users:
        bpy.data.node_groups.remove(previous)
