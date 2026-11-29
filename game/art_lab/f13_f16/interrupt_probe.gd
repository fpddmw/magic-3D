extends Node

# Fault injection at the hall's normal input boundary. The movie scene has no probe.
@onready var hall = $Hall
var fraction := 0.55
var output := ""
var trials := {}

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--fraction="):
			fraction = arg.trim_prefix("--fraction=").to_float()
		if arg.begins_with("--probe="):
			output = arg.trim_prefix("--probe=")

func _physics_process(_delta: float) -> void:
	var seal = hall.seal
	if not trials.has("stroke") and seal.phase == "F16-01" and seal.elapsed / seal.duration >= fraction:
		inject("stroke", seal.elapsed / seal.duration)
	var stem: Dictionary = hall.net.edges.stem
	if not trials.has("stem") and stem.birth_time >= fraction:
		inject("stem", stem.birth_time)
	for id in trials:
		trials[id].frames.append(measure(id, trials[id].at))

func inject(id: String, clock_fraction: float) -> void:
	var carrier = hall.seal if id == "stroke" else hall.net
	var pulse = carrier.get_node("PathPulse")
	var front: float = carrier.path_sample(id).front
	var at := front * .5
	if id == "stem":
		pulse.launch([id], .75)
	var before := measure(id, at)
	if id == "stroke":
		carrier.observe("H08-02", Transform3D.IDENTITY, .8, at)
	else:
		hall.command({"op": "cut", "kind": "H06-03", "edge": id, "at": at, "duration": .8})
	trials[id] = {"at": at, "t": hall.t, "clock_fraction": clock_fraction, "before": before,
		"handoff": measure(id, at), "relaunch": pulse.launch([id], .75), "frames": []}

# Read the carrier and overlay materials actually feeding the shader.
# A closed gap can be represented at any coordinate; normalize it to the test cut.
func measure(id: String, at: float) -> Array:
	var carrier = hall.seal if id == "stroke" else hall.net
	var pulse = carrier.get_node("PathPulse")
	var material: ShaderMaterial = carrier.path_sample(id).mesh.material_override
	var front := float(material.get_shader_parameter("front"))
	var left := at
	var right := at
	if id == "stroke":
		var gap: Vector2 = material.get_shader_parameter("gap")
		if gap.x != gap.y or carrier.phase == "F16-04":
			left = gap.x
			right = gap.y
	else:
		var retreat := float(material.get_shader_parameter("retreat"))
		var split := float(material.get_shader_parameter("fracture")) if material.get_shader_parameter("severed") else at
		left = split * (1.0 - retreat)
		right = lerpf(split, front, retreat)
	var extent := front if id != "stroke" else float(carrier.front)
	var visible_length := left + extent - right if front > 0.0 else 0.0
	return [left, right, visible_length, pulse.rendered_heads(id).max()]

func _exit_tree() -> void:
	if not output.is_empty():
		var file := FileAccess.open(output, FileAccess.WRITE)
		file.store_string(JSON.stringify({"fraction": fraction, "trials": trials}, "", false, 10))
