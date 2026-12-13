extends Node3D
## Disturbances originate at downstream impact positions, in world space.
@export var pool_id := ""
var pool := ShaderMaterial.new()
var _sites: Dictionary = {}
var _waves: Array[Vector4] = []
var _wave_idx := 0
var _jets: Array[Vector4] = []


func _ready() -> void:
	_waves.resize(8)
	pool.shader = preload("res://art_kit/B_media/water/receiving_pool.gdshader")
	pool.set_shader_parameter("noise_tex", preload("res://art_kit/B_media/water/textures/wave_normal.png"))
	var surface := find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	surface.material_override = pool
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func read_wind(kind: StringName, packet: Dictionary) -> void:
	if kind == &"realized_extent" and packet.has("wind_path_m"):
		pool.set_shader_parameter("wind_m_s", packet.wind.x)
		pool.set_shader_parameter("wind_path_m", packet.wind_path_m)


func read_flow(kind: StringName, packet: Dictionary) -> void:
	if kind != &"flow_transfer":
		return
	if packet.has("sections") and packet.get("catchment_id", "") == pool_id:
		global_position.y = packet.receiving_level_m
		_impact_sites(packet.surface_impacts, packet.dt_s)
		return
	if packet.get("catchment_id", "") == pool_id:
		for hit in packet.get("surface_impacts", []):
			var p: Vector3 = hit.position
			var impulse := float(hit.get("mass_mg", 0)) * 1.0e-6 * float(hit.speed_m_s)
			_waves[_wave_idx] = Vector4(p.x, p.z, minf(1.2, sqrt(impulse / 500.0)), 0)
			_wave_idx = (_wave_idx + 1) % _waves.size()
	if packet.get("target_id", "") != pool_id or not packet.has("flux_mg_s"):
		return
	if packet.has("receiving_level_m"):
		global_position.y = packet.receiving_level_m
	var key: String = packet.stream_id
	if not _sites.has(key):
		if _sites.size() == 4:
			return
		_sites[key] = _sites.size()
	var pt: Vector3 = packet.target_point
	var hit: Vector3 = packet.launch_m_s + packet.acceleration_m_s2 * packet.travel_s
	var q := clampf(float(packet.rate_mg_s) * maxf(0.0, -hit.y) / 6.0e9, 0, 1)
	pool.set_shader_parameter(
		"impact_" + str(_sites[key]), Vector4(pt.x, pt.z, sqrt(q), packet.flow_time_s)
	)


# Nearby contacts share a persistent footprint. Short-lived sheets
# that break all at once generate additional outward ripples.
func _impact_sites(hits: Array, dt: float) -> void:
	if _jets.is_empty():
		_jets.resize(4)
	var forces := PackedFloat32Array([0., 0., 0., 0.])
	for hit in hits:
		if hit.receiver_id != pool_id:
			continue
		var pt := Vector2(hit.position.x, hit.position.z)
		var best := -1
		var empty := -1
		for k in _jets.size():
			var it := _jets[k]
			if it.z < .015 and forces[k] == 0.:
				empty = k
			elif pt.distance_to(Vector2(it.x, it.y)) < .73:
				best = k
		if best == -1:
			best = empty
		var impulse: float = hit.get("impulse_Ns", hit.speed_m_s * hit.mass_mg * 1.e-6)
		if best >= 0:
			var jet := _jets[best]
			var move := 1. if jet.z < .015 else .21
			jet.x = lerpf(jet.x, pt.x, move)
			jet.y = lerpf(jet.y, pt.y, move)
			_jets[best] = jet
			forces[best] += impulse / dt
		if (hits.size() > 2 and impulse > 50.) or hit.has("impulse_Ns"):
			_waves[_wave_idx] = Vector4(
				pt.x, pt.y, minf(1.35, sqrt(impulse / (8. if hit.has("impulse_Ns") else 260.))), 0.
			)
			_wave_idx = (_wave_idx + 1) % _waves.size()
	for k in _jets.size():
		var jet := _jets[k]
		jet.z = maxf(jet.z * exp(-dt * 3.6), sqrt(minf(1.4, forces[k] / 4800.)))
		jet.w += dt if jet.z > .001 else 0.
		_jets[k] = jet
		pool.set_shader_parameter("impact_" + str(k), jet)


func _process(dt: float) -> void:
	var active := false
	for i in _waves.size():
		if _waves[i].z > 0:
			_waves[i].w += dt
			_waves[i].z = maxf(0, _waves[i].z - dt * 0.62)
			active = true
	if active:
		pool.set_shader_parameter("waves", _waves)
