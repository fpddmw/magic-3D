extends AudioStreamPlayer3D
## Independent impact loop. Silent while water is still in flight.
@export var stream_id := ""
@export var receiver_id := ""
@export var trim_db := -7.0
var _energy := 0.0


func _ready() -> void:
	volume_db = -80.0
	play()


func read_flow(kind: StringName, packet: Dictionary) -> void:
	if kind == &"flow_transfer" and packet.has("sections") and packet.stream_id == stream_id:
		var sum := 0.
		var center := Vector3.ZERO
		for hit in packet.get("surface_impacts", []):
			if hit.receiver_id == receiver_id:
				var impulse: float = hit.get("impulse_Ns", hit.speed_m_s * hit.mass_mg * 1e-6)
				sum += impulse
				center += hit.position * impulse
		if sum > 0.:
			global_position = center / sum
		_energy = clampf(sum / (5000. * packet.dt_s), 0., 1.)
		return
	if kind != &"flow_transfer" or packet.get("stream_id", "") != stream_id or not packet.has("flux_mg_s"):
		return
	global_position = packet.target_point
	var v: Vector3 = packet.launch_m_s + packet.acceleration_m_s2 * packet.travel_s
	_energy = minf(1., maxf(0., -v.y) * float(packet.rate_mg_s) / 5.9e9)


func _process(dt: float) -> void:
	var target := sqrt(_energy) * db_to_linear(trim_db)
	volume_db = linear_to_db(maxf(.0001, lerpf(db_to_linear(volume_db), target, 1. - exp(-12. * dt))))


func _exit_tree() -> void:
	stop()
