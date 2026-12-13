extends AudioStreamPlayer3D
## Sound the onset of actual shell growth. A cold request over dry air is silent.
var _last_wall := 0.0
var _growing := false


func read_flow(kind: StringName, packet: Dictionary) -> void:
	if kind != &"flow_transfer" or not packet.has("bin_core_r_m") or packet.bin_core_r_m.is_empty():
		return
	var wall := 0.0
	var count: int = packet.bin_core_r_m.size()
	for i in count:
		wall += maxf(0., packet.bin_r_m[i] - packet.bin_core_r_m[i])
	var grows := wall > _last_wall + 1.e-6
	if grows and not _growing:
		global_position = packet.arch_point
		pitch_scale = 1.0 + .5 * minf(1., wall / (count * .15))
		play()
	_growing = grows
	_last_wall = wall


func _exit_tree() -> void:
	stop()
