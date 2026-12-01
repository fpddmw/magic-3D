extends OmniLight3D

# Only emitting, visible sources occupy a slot. A queued source retries at 4 Hz.
const GROUP := &"thermal_main_lights"
const LIMIT := 4

@export var output := 2.0
## Physical burners retain a short-range per-pixel light when the four
## room-scale slots are occupied. Legacy transient spell lights keep queuing.
@export var keep_local_fill := false
@export_range(0.5, 2.0) var local_fill_range := 1.45
var room_range := 4.2
var retry := 0.0
var phase := 0.0


func _enter_tree() -> void:
	room_range = omni_range
	if keep_local_fill and output > 0.001:
		omni_range = minf(room_range,local_fill_range)
		light_energy = output
		show()
	else:
		hide()
	light_color = Color("#ff7a2a")
	shadow_enabled = false
	phase = fmod(float(get_instance_id()), 59.0)


func _exit_tree() -> void:
	omni_range = room_range
	if is_in_group(GROUP):
		remove_from_group(GROUP)


func set_output(value: float) -> void:
	output = maxf(0.0, value)
	if output <= 0.001:
		_release()
	elif is_in_group(GROUP):
		_flicker()


func _release() -> void:
	if is_in_group(GROUP):
		remove_from_group(GROUP)
	hide()


func _process(delta: float) -> void:
	var host := get_parent_node_3d()
	if output <= 0.001 or (host and not host.is_visible_in_tree()):
		_release()
		return
	phase += delta
	if not is_in_group(GROUP):
		retry -= delta
		if retry > 0.0:
			if keep_local_fill and visible:
				_flicker()
			return
		retry = 0.25
		var occupied := 0
		var world := get_world_3d()
		for other: OmniLight3D in get_tree().get_nodes_in_group(GROUP):
			if other.get_world_3d() == world:
				occupied += 1
		if occupied >= LIMIT:
			if keep_local_fill:
				omni_range = minf(room_range, local_fill_range)
				show()
				_flicker()
			return
		omni_range = room_range
		add_to_group(GROUP)
		show()
	_flicker()


func _flicker() -> void:
	light_energy = output * (0.94 + 0.067 * sin(phase * 9.7) + 0.043 * sin(phase * 17.3 + 1.8))
