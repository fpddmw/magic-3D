extends "res://art_lab/spell_bench/spell_bench_law.gd"
## Shared receipt consumers, with one pool and a distinct ledger namespace per cast.

var history: Array[Dictionary] = []
var serial := 0
var ice_visual: Node3D
var support_samples := 0
var support_height_min := INF
var support_height_max := -INF
var _baseline_audit: Dictionary
var _initial_ice_mg := 0
var _incoming: Dictionary


func bind(fixture) -> void:
	super.bind(fixture)
	_baseline_audit = audit.duplicate(true)
	pool.set_meta("mechanical_support", self)


func arm(next: Spec) -> void:
	if serial > 0:
		history.append(audit.duplicate(true))
	serial += 1
	spec = next
	audit = _baseline_audit.duplicate(true)
	audit.operation = spec.operation
	audit.family = String(spec.family)
	audit.serial = serial
	fired_at = -1.0
	_halted = false
	_omen_pending = false
	_release_pending = false
	_last_reception.clear()
	_incoming.clear()
	front = null
	_initial_ice_mg = ice_mass_mg()
	sequence_ice = 0
	if spec.operation == Spec.Operation.PHASE_CHANGE:
		audit.ice_frozen_mg = _initial_ice_mg
		if _initial_ice_mg == ground_mg:
			sequence_ice = int(spec.law.slices)
	for rock in bench.rocks:
		_rock_origins[rock.get_instance_id()] = rock.position


func _process_id(kind: String) -> String:
	return "courtyard/%d/%s" % [serial, kind]


func _begin_front() -> void:
	front = Segmented.new()
	front.configure(bench, spec.law, spec.law.range_m)
	var origin: Vector3 = bench.mage.global_position + Vector3.UP * 0.88 + bench.heading * 0.65
	front.attach(Transform3D(Basis.looking_at(bench.heading, Vector3.UP), origin))
	if front.begin(_process_id("front"), spec.law.impulse_Ns, receipts):
		bench.stage.front_started(front.pose, front.arc_mix)
		bench.stage.front_sample(front.pose, front.segment_states())


func _begin_guides() -> void:
	var account = bench.world.ledger.open_account(_process_id("guide_force"), "support_capacity",
		roundi(spec.law.force_N * bench.rocks.size() * 1000000.0))
	for i in bench.rocks.size():
		var body: RigidBody3D = bench.rocks[i]
		var grant := Grant.new()
		var anchor := Guide.new()
		add_child(grant)
		add_child(anchor)
		anchor.global_position = body.global_position
		var id: String = body.get_meta("world_id")
		if grant.grant_capability(bench.world.ledger, _process_id("guide/%d" % i),
				"caster", id, "guided_motion", spec.law.force_N, account, 0, receipts, id) \
				and anchor.attach(grant, spec.law.speed_m_s, 0.095):
			var target: Vector3 = bench.stage.center
			# The nearest pillar lane gives one rock a separate approach to the
			# same encounter, keeping the two heavy collision paths readable.
			if i == 0 and target.distance_to(bench.column.global_position) < 6.0:
				target = bench.column.global_position
			target.y = 0.95 if i == 0 else 1.15
			guide_jobs.append({"body": body, "anchor": anchor, "grant": grant, "start": body.global_position,
				"target": target, "launch_from": Vector3.ZERO})
		else:
			grant.queue_free()
			anchor.queue_free()
	bench.stage.guide_started(bench.mage.global_position + bench.heading * 0.80)
	guide_live = not guide_jobs.is_empty()


func advance(dt: float) -> void:
	if serial == 0:
		return
	if spec.operation == Spec.Operation.GUIDED_MOTION:
		for body in bench.rocks:
			_incoming[body.get_instance_id()] = body.linear_velocity
	super.advance(dt)


func _queue_rock_contact(other: Node, body: RigidBody3D) -> void:
	if spec.operation != Spec.Operation.GUIDED_MOTION or fired_at < 0.0 or _halted:
		return
	if other == bench.column or other == bench.knight:
		_resolve_impact.call_deferred(other, body, _incoming.get(body.get_instance_id(), Vector3.ZERO), serial)


func _resolve_impact(other: Node3D, body: RigidBody3D, incoming: Vector3, cast_serial: int) -> void:
	if cast_serial != serial or not is_instance_valid(other) or not is_instance_valid(body):
		return
	var key := "%d/%d" % [body.get_instance_id(), other.get_instance_id()]
	if _last_reception.has(key):
		return
	_last_reception[key] = true
	var at := body.global_position
	var normal := (other.global_position - at).slide(Vector3.UP).normalized()
	var closing_speed := maxf(0.0, incoming.dot(normal))
	var impulse := body.mass * closing_speed
	if impulse < 12.0:
		return
	var actor_hit: bool = other == bench.knight
	var staggered := false
	if actor_hit and not bench.knight_defeated:
		bench.knight.apply_world_impulse(normal * impulse, at, impulse * 0.88)
		staggered = bench.knight.state == &"staggered"
	audit.rock_contacts.append({"receiver": ChannelReceipt.body_id(other), "body": str(body.get_meta("world_id")),
		"at_s": clock, "closing_speed_m_s": closing_speed, "impulse_Ns": impulse, "actor_stagger": staggered})
	bench.stage.committed_contact(at, -normal, actor_hit)


func _freeze_slice() -> void:
	sequence_ice += 1
	var remaining := ground_mg - _initial_ice_mg
	var target := _initial_ice_mg + roundi(remaining * float(sequence_ice) / int(spec.law.slices))
	var increment := target - ice_mass_mg()
	if increment > 0:
		var status := Phase.freeze(pool, "spring_water", increment, "bench_heat_sink",
			_process_id("freeze/%02d" % sequence_ice))
		if status != "committed":
			audit.freeze_failure = status
			sequence_ice = int(spec.law.slices)


func _consume(item: ChannelReceipt) -> void:
	var phase_sample := item.capability == "phase_change" and item.changes.has("ice_delta_mg")
	if phase_sample and is_instance_valid(ice_visual):
		bench.stage.carrier = ice_visual
	super._consume(item)
	if phase_sample and is_instance_valid(bench.stage.carrier):
		ice_visual = bench.stage.carrier


func _sample_persistence() -> void:
	if spec.operation != Spec.Operation.PHASE_CHANGE:
		super._sample_persistence()
		return
	audit.actor_support_samples = support_samples
	if bench.mage.global_position.x > pool.global_position.x + bench.POOL_DIMENSIONS.x * 0.5 + 0.20 and support_samples > 0:
		audit.actor_crossed = true
	if fired_at >= 0.0 and sequence_ice >= int(spec.law.slices) and clock - fired_at > 3.25:
		bench.stage.finish()


func character_contact(body: CharacterBody3D, mass_kg: float, point: Vector3, normal: Vector3) -> void:
	if body == bench.mage and is_equal_approx(mass_kg, bench.mage.mass) and normal.y > 0.6:
		support_samples += 1
		support_height_min = minf(support_height_min, point.y)
		support_height_max = maxf(support_height_max, point.y)


func ice_mass_mg() -> int:
	return Flow.total_mg(pool.record.components.water_cell.ice_lots)


func _begin_field() -> void:
	field = Field.new()
	add_child(field)
	var center: Vector3 = bench.eclipse_origin
	if bench.playable_mode:
		# The aperture still frames the eclipse in the sky. Its field reaches
		# the actual rubble bed, which a prior cast may have displaced.
		var mean := Vector3.ZERO
		for rock in bench.rocks:
			mean += rock.global_position
		mean /= bench.rocks.size()
		if center.distance_to(mean) > 6.0:
			center.x = lerpf(center.x, mean.x, 0.78)
			center.z = lerpf(center.z, mean.z, 0.78)
	field.global_position = center
	audit.field_center_m = [center.x, center.y, center.z]
	var description := {"Subjects": {"radius_m": spec.law.radius_m, "max_receivers": spec.law.max_receivers},
		"Relations": {"direction": "radial_in", "softening_m": spec.law.softening_m, "peak_m_s2": spec.law.peak_m_s2}}
	audit.field_attached = field.attach(bench, _process_id("field"), description, spec.law.impulse_Ns,
		spec.law.work_J, spec.law.reaction_Ns, receipts)
	bench.stage.committed_contact(bench.eclipse_origin, Vector3.UP, false, false)


func _end_field(cancelled: bool) -> void:
	super._end_field(cancelled)
	if is_instance_valid(field):
		field.queue_free()
		field = null


func interrupt() -> void:
	_omen_pending = false
	_release_pending = false
	_halted = true
	super.interrupt()
