extends "res://art_kit/A_carriers/hydric/part.gd"
## Optical surface only. No particle, light, gameplay or emitter dependency.
const SignalState = preload("res://art_kit/stage/outlet_signal.gd")
var _pulse := SignalState.new()


func read_flow(kind: StringName, packet: Dictionary) -> void:
	_pulse.read(kind, packet, subject)


func advance(dt: float) -> void:
	visible = _pulse.advance(dt)
	if not visible: return
	global_transform = Transform3D(_pulse.frame().scaled_local(_pulse.size()), _pulse.pose.origin)
	paint.set_shader_parameter("strength", _pulse.strength)
	paint.set_shader_parameter("flow_phase", _pulse.phase)


func reset_source() -> void:
	_pulse = SignalState.new()
	hide()
