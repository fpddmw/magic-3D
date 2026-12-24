"""An independent Cycles reading of the four grids in a transferred OpenVDB frame."""

import argparse
import json
import sys
from pathlib import Path

import bpy
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from gallery import OUT, ROOT, start
from layout import CHANNELS


def print_frame(number, frame, width, samples):
    folder = OUT / "godot" / str(number)
    path = folder / f"{frame:04d}.vdb"
    cells = json.loads((ROOT / "game/art_lab/atomic_studio/hydric/phase_desks.json").read_text())
    air = cells[number - 1]["air"]
    scene = start(str(number), width, samples)
    scene.world.node_tree.nodes["Background"].inputs[1].default_value = 0.0
    scene.cycles.volume_step_rate = 0.52
    scene.cycles.volume_bounces = 0
    scene.cycles.max_bounces = 1
    scene.view_layers[0].use_pass_z = False
    scene.cycles.use_denoising = False
    scene.cycles.use_adaptive_sampling = False
    volume = bpy.data.volumes.new("Recorded quantities")
    volume.filepath = str(path)
    volume.grids.load()
    obj = bpy.data.objects.new("Survey", volume)
    scene.collection.objects.link(obj)
    material = bpy.data.materials.new("Unit response")
    volume.materials.append(material)
    material.use_nodes = True
    nodes = material.node_tree.nodes
    nodes.clear()
    wire = material.node_tree.links.new
    attr = nodes.new("ShaderNodeAttribute")
    attr.location = (-800, 420)
    scale = nodes.new("ShaderNodeMath")
    scale.operation = "MULTIPLY"
    scale.location = (-570, 420)
    wire(attr.outputs["Fac"], scale.inputs[0])
    curve = nodes.new("ShaderNodeMath")
    curve.operation = "EXPONENT"
    curve.location = (-342, 420)
    wire(scale.outputs[0], curve.inputs[0])
    complement = nodes.new("ShaderNodeMath")
    complement.operation = "SUBTRACT"
    complement.location = (-120, 420)
    complement.inputs[0].default_value = 1.0
    wire(curve.outputs[0], complement.inputs[1])
    gain = nodes.new("ShaderNodeMath")
    gain.operation = "MULTIPLY"
    gain.location = (110, 420)
    gain.inputs[1].default_value = 1.6 / air["pitch"]
    wire(complement.outputs[0], gain.inputs[0])
    shader = nodes.new("ShaderNodeVolumePrincipled")
    shader.location = (330, 420)
    shader.inputs["Density"].default_value = 0.0
    shader.inputs["Emission Color"].default_value = (1.0, 1.0, 1.0, 1.0)
    wire(gain.outputs[0], shader.inputs["Emission Strength"])
    output = nodes.new("ShaderNodeOutputMaterial")
    output.location = (730, 420)
    wire(shader.outputs[0], output.inputs["Volume"])
    save = folder / "cycles"
    save.mkdir(exist_ok=True)
    for name, white in zip(CHANNELS, np.load(folder / "scales.npy")):
        attr.attribute_name = name
        scale.inputs[1].default_value = -(air["pitch"] ** 3) / float(white)
        scene.render.filepath = str(save / f"{frame:04d}_{name}.exr")
        if name == "portions_J_m3":
            bpy.ops.wm.save_as_mainfile(filepath=str(save / f"{frame:04d}.blend"), compress=True)
        bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("number", type=int)
    parser.add_argument("frame", type=int)
    parser.add_argument("--width", type=int, default=960)
    parser.add_argument("--samples", type=int, default=12)
    a = parser.parse_args(sys.argv[sys.argv.index("--") + 1 :])
    print_frame(a.number, a.frame, a.width, a.samples)
