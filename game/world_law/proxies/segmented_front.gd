extends "res://world_law/proxies/front_form.gd"
## One instance per paid propagation process. Section order follows the carrier's local frame.
const Ledger = preload("res://world_law/world_ledger.gd")
const Contact = preload("res://world_law/capabilities/world_contact.gd")
const Pressure = preload("res://world_law/capabilities/contact_puncture_support.gd")
const Sweep = preload("res://world_law/proxies/front_sweep.gd")
var _world
var _space: PhysicsDirectSpaceState3D
var _source := ""
var _queue: ChannelReceipt.TickQueue
var _ring := false
var _expanding_cone := false
var _loft := 0.
var _kick_m_s := 1.
var _exclude: Array[RID]
var _queries: Array[PhysicsShapeQueryParameters3D]
var _sections: Array[Dictionary]
var _paid_targets := {}
var _blocked_count := 0
var _terminal_reason := ""
var _effect: Ledger.EffectRecord
var _contact_mode := ""
var target_filter: Callable
var funding_account_id := ""
var last_contact: Variant
var remaining_capacity := 0.
signal delivered(body: RigidBody3D, radius_or_distance: float, impulse_Ns: Vector3)


func configure(arena, law: Dictionary, max_distance: float) -> void:
	if not _source.is_empty():
		return
	var excluded: Array[RID] = [arena.player.get_rid()]
	configure_world(arena.world, law, max_distance, excluded)


func configure_world(world: Node3D, law: Dictionary, max_distance: float, excluded: Array[RID]) -> void:
	_queries.clear()
	_sections.clear()
	super.configure(world, law, max_distance)
	_world = world
	_space = world.get_world_3d().direct_space_state
	_exclude = excluded
	_contact_mode = law.get("contact_mode", "")
	_ring = law.get("layout", "arc") == "ring"
	_expanding_cone = law.get("expand_cone", false)
	_loft = law.get("loft", 0.)
	_kick_m_s = maxf(0., law.get("kick_m_s", 1.))
	for i in clampi(law.get("segments", 12), 8, 16):
		_queries.append(Sweep.strip(_exclude))
		_sections.append({"region_key": "segment/%d" % i, "alive": true, "remaining_capacity": 0.,
			"disturbed": 0., "ended_at": null, "position": Vector3.ZERO, "normal": Vector3.ZERO})


func begin(process_id: String, impulse_Ns: float, receipts: ChannelReceipt.TickQueue) -> bool:
	if not _source.is_empty() or process_id.is_empty() or not is_finite(impulse_Ns):
		return false
	_source = process_id
	_queue = receipts
	var micro := floori(maxf(0., impulse_Ns) * 1000000.)
	if micro == 0:
		_terminal_reason = "completed"
		return false
	_effect = _world.ledger.create_effect(process_id, "paid_front", "mechanical", "kinetic", micro)
	if not _effect:
		_terminal_reason = "capability_gap"
		return false
	_effect.geometry = {"carrier": "ring" if _ring else "arc", "sections": _sections.size()}
	remaining_capacity = micro / 1000000.
	for section in _sections:
		section.remaining_capacity = remaining_capacity / _sections.size()
	return true


func fund(impulse_Ns: float) -> void:
	if not _effect or not _terminal_reason.is_empty() or impulse_Ns <= 0.0:
		return
	var living := _sections.filter(func(section): return section.alive)
	if living.is_empty():
		return
	var share := impulse_Ns / living.size()
	for section in living:
		section.remaining_capacity += share
	remaining_capacity += impulse_Ns
	_effect.remaining_micro = roundi(remaining_capacity * 1000000.0)


func segment_states() -> Array[Dictionary]:
	var snapshot := _sections.duplicate(true)
	for section in snapshot:
		section.make_read_only()
	snapshot.make_read_only()
	return snapshot


func _point(index: int, radius: float) -> Vector3:
	var u := float(index) / _sections.size()
	if _ring:
		return Vector3(cos(TAU * u), 0., sin(TAU * u)) * radius
	var point := arc_point(u)
	if _expanding_cone:
		point *= clampf(maxf(radius, Sweep.SKIN) / maxf(limit, Sweep.SKIN), 0.0, 1.0)
	return point


func _contact(i: int, hit: Dictionary, body: PhysicsBody3D, direction: Vector3, at: float) -> void:
	var section := _sections[i]
	var record: Ledger.WorldRecord = _world.ledger.record_for_body(body)
	var receiver := record.world_id if record else ChannelReceipt.body_id(body)
	var where := {"region_key": section.region_key, "position": hit.point, "normal": hit.normal}
	var capacity: float = section.remaining_capacity
	var resistance: float = body.get_meta("front_resistance_Ns", 0.)
	var blocked := not body is RigidBody3D or (body as RigidBody3D).freeze or (resistance > 0. and resistance >= capacity)
	var changes := {}
	var amount := 0.
	section.disturbed = 1.
	var eligible := not target_filter.is_valid() or bool(target_filter.call(body))
	if not eligible and not blocked:
		return
	if not blocked and _paid_targets.has(receiver):
		return
	amount = capacity if blocked else minf(capacity, body.mass * _kick_m_s)
	var impulse := (direction + pose.basis.y * _loft).normalized() * amount
	var received := false
	if eligible and not _contact_mode.is_empty() and not _paid_targets.has(receiver):
		var radius := Pressure.contact_radius(_world.ledger, body, hit.get("shape", 0), hit.normal)
		received = Contact.settle(_world.ledger, _queue, body, impulse, hit.point, radius, _source,
			"%d/%s" % [i, receiver], _contact_mode)
	if blocked:
		_blocked_count += 1
		changes = {"local_block": true, "dissipated_Ns": amount, "port_settled": received}
	else:
		if not received and not _world.deliver(body, impulse, hit.point):
			return
		_paid_targets[receiver] = true
		changes = {"velocity_changed": true, "applied_impulse_Ns": impulse}
	if received:
		_paid_targets[receiver] = true
	last_contact = hit.point
	section.remaining_capacity = maxf(0., capacity - amount)
	remaining_capacity = maxf(0., remaining_capacity - amount)
	_effect.remaining_micro = roundi(remaining_capacity * 1000000.)
	if blocked or section.remaining_capacity == 0.:
		section.alive = false
		section.ended_at = hit.point
		section.ended_distance = at
		section.position = hit.point
		section.normal = hit.normal
	var receipt := ChannelReceipt.committed("%s/%d/%s" % [_source, i, receiver], _source, receiver,
		"front_propagation" if blocked else "impulse_delivery", "mechanical", where,
		{"contact": true, "distance_m": at, "actor_hit": body is CharacterBody3D}, changes)
	if not funding_account_id.is_empty():
		receipt.account_refs.append(funding_account_id)
	_queue.enqueue(receipt)
	if not blocked:
		delivered.emit(body, at, changes.applied_impulse_Ns)


func _sweep_section(i: int, length: float) -> void:
	var query := _queries[i]
	query.exclude = _exclude
	var a := _point(i, distance)
	var b := _point(i + 1, distance)
	var start := pose * Sweep.chord(query, a, b)
	var left_motion := heading * length
	var right_motion := left_motion
	if _ring or _expanding_cone:
		# Sweep both endpoints of a widening section.
		var drift := Vector3.ZERO if _ring else heading * length
		left_motion = drift + pose.basis * (_point(i, distance + length) - a)
		right_motion = drift + pose.basis * (_point(i + 1, distance + length) - b)
	var motion := (left_motion + right_motion) * .5
	while _sections[i].alive:
		var hit := Sweep.hit(_space, query, start, left_motion)
		if _ring or _expanding_cone:
			var right := Sweep.hit(_space, query, start, right_motion)
			if not right.is_empty() and (hit.is_empty() or right.fraction < hit.fraction):
				hit = right
		if hit.is_empty():
			_sections[i].position = start.origin + motion
			return
		var body := instance_from_id(hit.collider_id) as PhysicsBody3D
		if body:
			_contact(i, hit, body, motion.normalized(), distance + length * hit.fraction)
		# Look through a movable receiver in this same step, even on a long frame.
		# Blockers must still be tested independently by every other section.
		var skipped := query.exclude
		skipped.append(hit.rid)
		query.exclude = skipped


func advance_sections(dt: float) -> String:
	assert(not _source.is_empty())
	if not _terminal_reason.is_empty():
		return _terminal_reason
	var travel := minf(speed * maxf(dt, 0.), limit - distance)
	while travel > 0.:
		var length := minf(travel, maxf(distance, Sweep.SKIN)) if _ring else travel
		for i in _sections.size():
			if _sections[i].alive:
				_sweep_section(i, length)
		if not _sections.any(func(section): return section.alive):
			var last := distance
			for section in _sections:
				last = maxf(last, section.ended_distance)
			length = last - distance
			_terminal_reason = "local_block" if _blocked_count == _sections.size() else "completed"
		distance += length
		if not _ring:
			pose.origin += heading * length
		if not _terminal_reason.is_empty():
			release()
			return _terminal_reason
		travel -= length
	if distance >= limit - .00001:
		for section in _sections:
			if section.alive:
				section.alive = false
				section.ended_at = section.position
		_terminal_reason = "completed"
		release()
	return _terminal_reason


func advance_flight(cast, dt: float) -> String:
	if _source.is_empty():
		begin("cast/%d/%s" % [cast.serial, cast.trial.binding.flight], cast.impulse, cast.channel_receipts)
	var reason := advance_sections(dt)
	cast.impulse = remaining_capacity
	return reason


func release() -> void:
	if _effect and not _effect.geometry.has("ended_tick"):
		_effect.geometry.ended_tick = Engine.get_physics_frames()
		if _terminal_reason.is_empty():
			_terminal_reason = "released"
		_effect.geometry.ended_reason = _terminal_reason
		if not funding_account_id.is_empty():
			_effect.geometry.unused_impulse_micro = _effect.remaining_micro
			_effect.remaining_micro = 0
