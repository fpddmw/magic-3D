extends "res://art_kit/D_events/D02_water_spray/water_spray_atom.gd"
## D02 mist inherits the soft, lit atlas and ramp. Positions are supplied
## once, on receipt. Particles in flight never follow a new point of impact.
@export var receiver_id: String
@export var impulse_per_wisp := 53.
var _amount := 0.
var drift := 0.
var _random := RandomNumberGenerator.new()


func _ready() -> void:
	spray_mode = 1
	droplet_scale = 1.13
	intensity = .66
	tangent_velocity = Vector3.UP
	super()
	_random.seed = hash(receiver_id)
	particles.emitting = false
	particles.local_coords = false
	particles.preprocess = 0.
	particles.amount = 188
	particles.lifetime = 1.08
	particles.visibility_aabb = AABB(Vector3(-10, -5, -6), Vector3(20, 10, 12))
	particles.use_fixed_seed = true
	particles.seed = hash(receiver_id)
	particles.draw_order = GPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	_proc_mat.initial_velocity_min = 0.
	_proc_mat.initial_velocity_max = 0.
	_proc_mat.gravity = Vector3(0, -.58, 0)


func read_wind(kind: StringName, packet: Dictionary) -> void:
	if kind == &"realized_extent" and packet.has("wind_path_m"):
		drift = packet.wind.x * .18


func read_flow(kind: StringName, packet: Dictionary) -> void:
	if kind != &"flow_transfer" or not packet.has("sections"):
		return
	for hit in packet.surface_impacts:
		if hit.receiver_id != receiver_id:
			continue
		_amount += float(hit.get("impulse_Ns", hit.mass_mg * 1.e-6 * hit.speed_m_s)) / impulse_per_wisp
		var n := mini(32, floori(_amount))
		_amount = fmod(_amount, 1.)
		for j in n:
			var height: float = hit.speed_m_s * _random.randf_range(.066, .18)
			var dir := Vector3(_random.randf_range(-.74, .74) + drift, height, _random.randf_range(-.4, .4))
			var at: Vector3 = (
				hit.position + Vector3(_random.randf_range(-.32, .32), .036, _random.randf_range(-.23, .3))
			)
			particles.emit_particle(
				Transform3D(Basis(), at),
				dir,
				Color.WHITE,
				Color.TRANSPARENT,
				GPUParticles3D.EMIT_FLAG_POSITION | GPUParticles3D.EMIT_FLAG_VELOCITY
			)
