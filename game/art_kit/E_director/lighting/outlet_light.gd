extends OmniLight3D
## Explicit stage light. Neither the liquid nor its optical finish creates it.
const SignalState = preload("res://art_kit/stage/outlet_signal.gd")
@export var subject := ""
@export_range(0., 5.) var ceiling := 1.6
var _pulse := SignalState.new()


func read_flow(kind: StringName, packet: Dictionary) -> void:
	_pulse.read(kind, packet, subject)


func reset_source() -> void:
	_pulse = SignalState.new()
	light_energy = 0.
	hide()


func advance(dt: float) -> void:
	visible = _pulse.advance(dt)
	if visible:
		global_position = _pulse.pose.origin
		light_size = .04 + 1.24*_pulse.radius
	light_energy = ceiling * _pulse.strength * _pulse.strength
