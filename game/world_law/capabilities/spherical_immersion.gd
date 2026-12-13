extends RefCounted
## Spherical hull, partial immersion between two horizontal planes.
## Buoyancy and dissipative drag act on Jolt. Streamwise drag has an
## equal and opposite impulse in the water. No water is issued to splash.
const G := 9.81
const DENSITY := 998.
var body: RigidBody3D
var radius: float
var _wet := 0.
var _last_receiver := ""


func _init(rigid: RigidBody3D, r: float) -> void:
	body = rigid
	radius = r


func _cap(h: float) -> float:
	var depth := clampf(h, 0., radius * 2.)
	return PI * depth * depth * (radius - depth / 3.)


func interact(water: Object, dt: float) -> void:
	if not is_instance_valid(body) or body.freeze:
		return
	var p := body.global_position
	var u := body.linear_velocity
	var bottom := p.y - radius
	var top: float = water.level()
	var immersed := _cap(top - bottom)
	var velocity := Vector3.ZERO
	var axis := Vector3.ZERO
	var cell: Variant = null
	var receiver: String = water.downstream.world_id
	# The pool occupies its world footprint, not the entire universe.
	var pool: Object = water.downstream
	var footprint: Vector2 = pool.geometry.footprint_m
	var local: Vector3 = p - pool.engine_binding.global_position
	if absf(local.x) > .5 * footprint.x or absf(local.z) > .5 * footprint.y:
		immersed = 0.
	for section in water.bed:
		if not section.supported or section.wet <= 0:
			continue
		var d: Vector3 = p - section.floor_at
		if absf(section.direction.dot(d)) > .5 * section.length:
			continue
		var lateral := absf(d.dot(section.lateral))
		var cover := 1. - smoothstep(.5 * water.width - radius, .5 * water.width + radius, lateral)
		var hi: float = section.floor_at.y + section.depth
		var volume := cover * (_cap(hi - bottom) - _cap(section.floor_at.y - bottom))
		if volume <= immersed:
			continue
		immersed = volume
		top = hi
		cell = section
		axis = section.direction
		velocity = axis * section.speed
		receiver = water.holder.world_id
	if immersed <= 0.:
		_wet = 0.
		return
	var displaced := DENSITY * immersed
	var fraction := immersed / _cap(2. * radius)
	var relative := velocity - u
	var area := PI * radius * radius * pow(fraction, 2. / 3.)
	var inv_mass := 1. / body.mass
	if cell != null:
		inv_mass += 1. / maxf(.01, cell.wet * 1.e-6)
	var drag := relative * minf(.5 * DENSITY * .71 * area * relative.length() * dt, .84 / inv_mass)
	var impulse := drag + Vector3.UP * G * displaced * dt
	body.apply_central_impulse(impulse)
	if cell != null:
		cell.momentum -= drag.dot(axis) * 1.e6
		cell.foam = maxf(cell.foam, minf(1., drag.length() * .8))
	var entry := maxf(0., displaced - (_wet if _last_receiver == receiver else 0.))
	if entry > 0. and relative.length() > .43:
		water.impacts.append(
			{
				"position": Vector3(p.x, top, p.z),
				"receiver_id": receiver,
				"speed_m_s": relative.length(),
				"velocity": u,
				"mass_mg": 0,
				"impulse_Ns": minf(entry * relative.length(), impulse.length())
			}
		)
	_wet = displaced
	_last_receiver = receiver
