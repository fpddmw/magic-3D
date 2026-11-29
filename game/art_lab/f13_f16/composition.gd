extends RefCounted

# The bench, keeper and hall instantiate the same recipe resources.
var paths: Dictionary
var birth_curve: Curve
var exit_curve: Curve

func _init(resources: Dictionary) -> void:
	paths = resources
	birth_curve = load(paths.birth_curve)
	exit_curve = load(paths.exit_curve)

func mount(role: String, parent: Node, attach_pulse := true):
	var carrier = load(paths[role]).instantiate()
	carrier.birth_curve = birth_curve
	carrier.exit_curve = exit_curve
	if attach_pulse:
		carrier.add_child(load(paths.pulse).instantiate())
	parent.add_child(carrier)
	return carrier

func net_snapshot(net) -> Dictionary:
	var frame: Dictionary = net.snapshot()
	var effect = net.get_node("PathPulse")
	for id in frame.edges:
		frame.edges[id].heads = effect.rendered_heads(id)
	frame.packets = effect.packets.duplicate(true)
	return frame
