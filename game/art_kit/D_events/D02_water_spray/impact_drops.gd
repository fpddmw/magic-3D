extends MultiMeshInstance3D
## Spray is optical detail on measured impulse. Every bead has its own
## ballistic tail. It must not debit water or send impacts back to the pool.
@export var receiver_id := ""
@export var other_receivers := PackedStringArray()
@export var seed_mesh: PackedScene
@export var impulse_per_drop := 13.
@export var spread := 1.
@export var broad_return_kg_s := 5200.
@export var limit := 640
var _reserve := 0.
var _fine_reserve := 0.
var _random := RandomNumberGenerator.new()
var _live: Array[Dictionary] = []


func _ready() -> void:
	_random.seed = hash(receiver_id)
	var source := seed_mesh.instantiate()
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = source.find_children("*", "MeshInstance3D", true, false)[0].mesh
	source.free()
	multimesh.instance_count = limit
	multimesh.visible_instance_count = 0
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	material_override = preload("res://art_kit/D_events/D02_water_spray/spray_seed.tres")


func reset_source() -> void:
	_live.clear()
	_reserve = 0.
	_fine_reserve = 0.
	_random.seed = hash(receiver_id)
	multimesh.visible_instance_count = 0


func read_flow(kind: StringName, p: Dictionary) -> void:
	if kind != &"flow_transfer" or not p.has("surface_impacts"):
		return
	# Use received mass per second, not one numerical parcel's weight.
	# A smaller return breaks into smaller marks close to the true site.
	# Their optical volume budget follows the measured impulse as before.
	var bulk_scale := 1.
	if p.get("transferred_mg",0) > 0 and p.get("dt_s",0.) > 0.:
		var rate: float = p.transferred_mg / (1.e6*p.dt_s)
		bulk_scale = clampf(pow(rate / maxf(broad_return_kg_s, .01),1./3.),.285,1.)
	for hit in p.get("surface_impacts", []):
		var site: String = hit.get("receiver_id", "")
		if site != receiver_id and not other_receivers.has(site): continue
		if not hit.get("velocity") is Vector3 \
				or not hit.velocity.is_finite() or not hit.get("mass_mg") is int or hit.mass_mg <= 0:
			continue
		if hit.has("impulse_Ns") and (not (hit.impulse_Ns is float or hit.impulse_Ns is int) \
				or not is_finite(hit.impulse_Ns) or hit.impulse_Ns <= 0.):
			continue
		var v: Vector3 = hit.velocity
		var energy := minf(1.5, v.length() * .15)
		var strength: float = hit.get("impulse_Ns", hit.mass_mg * 1e-6 * hit.speed_m_s)
		# A spatially distributed hit leaves many small highlights. Keep
		# their fractional budget separate from the larger return spray.
		var width: float = hit.get("footprint_m", 0.)
		if not is_finite(width) or width < 0.: continue
		var fine := width > 0.
		var scale := clampf(.24 * pow(strength / .10,.18), .12,.50) if fine else bulk_scale
		var n: int
		if fine:
			_fine_reserve += strength / .031
			n = mini(floori(_fine_reserve), limit - _live.size())
			_fine_reserve = fmod(_fine_reserve, 1.)
		else:
			_reserve += strength / (impulse_per_drop * scale*scale*scale) * (3. if hit.has("impulse_Ns") else 1.)
			n = mini(floori(_reserve), limit - _live.size())
			_reserve = fmod(_reserve, 1.)
		# Larger coherent impacts can lift a short crown above the free
		# surface. A dispersed footprint limits the size of each kick.
		var size_scale := scale if fine else pow(scale,.72)
		var arc := sqrt(scale) if fine else pow(scale,.24)
		for j in n:
			var theta := _random.randf() * TAU
			var radial := Vector3(cos(theta), 0., sin(theta))
			var scatter := minf(.08, width * .36) * sqrt(_random.randf()) if fine else _random.randf_range(.04, .39) * spread * scale
			var origin: Vector3 = hit.position + radial * scatter
			var up := _random.randf_range(.49, 3.28) * sqrt(energy) * arc
			var vel := (
				Vector3.UP * up
				+ radial * _random.randf_range(.3, 2.37) * spread * sqrt(scale)
				+ Vector3(v.x, 0, v.z) * .29
			)
			_live.append(
				{
					"p": origin,
					"v": vel,
					"age": 0.,
					"ttl": 2. * up / 9.81 + .04,
					"size": _random.randf_range(.009, .041) * sqrt(energy) * size_scale,
					"scale": size_scale
				}
			)


func _physics_process(dt: float) -> void:
	advance(dt)


func advance(dt: float) -> void:
	for i in range(_live.size() - 1, -1, -1):
		var d := _live[i]
		d.age += dt
		if d.age > d.ttl:
			_live.remove_at(i)
			continue
		d.p += d.v * dt + Vector3.DOWN * 4.905 * dt * dt
		d.v.y -= 9.81 * dt
	multimesh.visible_instance_count = _live.size()
	for j in _live.size():
		var d := _live[j]
		var size: float = d.size * (1. - .88 * d.age / d.ttl)
		var y: Vector3 = d.v.normalized()
		var z := Vector3.RIGHT.cross(y).normalized()
		var basis := Basis(y.cross(z) * size, y * (size * 1.35 + .011 * d.v.length() * d.scale), z * size)
		multimesh.set_instance_transform(j, Transform3D(basis, to_local(d.p)))
