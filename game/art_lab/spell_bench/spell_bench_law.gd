extends Node
## Ports used by the bench fixtures. Visual nodes receive receipts and snapshots.
const Spec = preload("res://art_kit/spells/spell_presentation_spec.gd")
const Segmented = preload("res://world_law/proxies/segmented_front.gd")
const Field = preload("res://world_law/proxies/field_proxy.gd")
const Guide = preload("res://world_law/proxies/constraint_proxy.gd")
const Grant = preload("res://world_law/capabilities/arcane_grant.gd")
const Pool = preload("res://world_law/proxies/water_pool_proxy.gd")
const Flow = preload("res://world_law/capabilities/material_flow.gd")
const Phase = preload("res://world_law/capabilities/phase_change.gd")

var bench
var spec: Spec
var receipts := ChannelReceipt.TickQueue.new()
var front: Segmented
var pool: Pool
var field: Field
var guide_jobs: Array[Dictionary] = []
var audit := {}
var clock := 0.0
var fired_at := -1.0
var sequence_ice := 0
var ground_mg := 0
var guide_live := false
var _omen_pending := false
var _release_pending := false
var _halted := false
var _last_reception := {}
var _rock_origins: Dictionary


func bind(fixture) -> void:
	bench = fixture
	spec = bench.recipe
	bench.stage.cast_omen.connect(func(_recipe): _omen_pending = true)
	bench.stage.cast_release.connect(func(_recipe): _release_pending = true)
	bench.stage.interrupted.connect(interrupt)
	audit = {"operation": spec.operation, "receipts": {}, "first_column_time_s": -1.0, "first_actor_time_s": -1.0,
		"partial_front": {}, "actor_stagger": false, "actor_hitstop_ms": 0.0, "rock_contacts": [],
		"rock_peak_lift_m": 0.0, "rock_peak_speed_m_s": 0.0, "rocks_released": false,
		"ice_frozen_mg": 0, "ice_signed_thermal_uJ": 0, "ice_after_cancel_mg": 0, "actor_support_samples": 0,
		"actor_crossed": false, "field_rock_receipts": 0, "field_rock_ascent_m": 0.0, "field_cancelled": false}
	for rock in bench.rocks:
		_rock_origins[rock.get_instance_id()] = rock.position
		rock.body_entered.connect(_queue_rock_contact.bind(rock))
	pool = Pool.new()
	pool.position = bench.WATER_BED
	add_child(pool)
	var footprint: Vector3 = bench.POOL_DIMENSIONS
	ground_mg = roundi(footprint.x * footprint.y * footprint.z * Pool.ICE_DENSITY_MG_M3)
	assert(pool.configure(Flow.new(bench.world.ledger, receipts), "pool", ground_mg, Vector2(footprint.x, footprint.z)))
	assert(bench.world.ledger.issue_lot("pool", "spring_water", "water", ground_mg))
	bench.world.ledger.open_account("bench_heat_sink", "thermal_J", ground_mg * Phase.FUSION_UJ_PER_MG)


func advance(dt: float) -> void:
	clock += dt
	if _omen_pending:
		_omen_pending = false
		if spec.operation == Spec.Operation.GUIDED_MOTION:
			_begin_guides()
		elif spec.operation == Spec.Operation.FIELD:
			_begin_field()
	if _release_pending:
		_release_pending = false
		fired_at = clock
		if spec.operation == Spec.Operation.FRONT:
			_begin_front()
	if front and not _halted and front.distance < front.limit:
		var result := front.advance_sections(dt)
		bench.stage.front_sample(front.pose, front.segment_states())
		if not result.is_empty():
			_halted = true
			bench.stage.finish()
	if guide_live:
		_guide()
	if fired_at >= 0.0 and spec.operation == Spec.Operation.PHASE_CHANGE and sequence_ice < int(spec.law.slices):
		if clock - fired_at >= spec.law.cadence_s * sequence_ice:
			_freeze_slice()
	if fired_at >= 0.0 and spec.operation == Spec.Operation.FIELD and not _halted and clock - fired_at >= spec.ritual_hold_s:
		_end_field(false)
	for item in receipts.drain():
		_consume(item)
	_sample_persistence()


func _begin_front() -> void:
	front = Segmented.new()
	front.configure(bench, spec.law, spec.law.range_m)
	var origin: Vector3 = bench.mage.global_position + Vector3.UP * 0.88 + bench.heading * 0.65
	front.attach(Transform3D(Basis.looking_at(bench.heading, Vector3.UP), origin))
	if front.begin("spellbench/paid_front", spec.law.impulse_Ns, receipts):
		bench.stage.front_started(front.pose, front.arc_mix)
		bench.stage.front_sample(front.pose, front.segment_states())


func _begin_guides() -> void:
	var account = bench.world.ledger.open_account("bench_guide_force", "support_capacity",
		roundi(spec.law.force_N * bench.rocks.size() * 1000000.0))
	for i in bench.rocks.size():
		var body: RigidBody3D = bench.rocks[i]
		var grant := Grant.new()
		add_child(grant)
		var anchor := Guide.new()
		add_child(anchor)
		anchor.global_position = body.global_position
		var id: String = body.get_meta("world_id")
		var granted := grant.grant_capability(bench.world.ledger, "bench/guide/%d" % i,
			"caster", id, "guided_motion", spec.law.force_N, account, 0, receipts, id)
		if granted and anchor.attach(grant, spec.law.speed_m_s, 0.095):
			var target: Vector3 = bench.column.global_position if i == 0 else bench.knight.global_position
			target.y = 0.95 if i == 0 else 1.15
			guide_jobs.append({"body": body, "anchor": anchor, "grant": grant, "start": body.global_position,
				"target": target, "launch_from": Vector3.ZERO})
	bench.stage.guide_started(bench.mage.global_position + bench.heading * 0.80)
	guide_live = not guide_jobs.is_empty()


func _guide() -> void:
	for job in guide_jobs:
		var body: RigidBody3D = job.body
		var anchor: Node3D = job.anchor
		if fired_at < 0.0:
			anchor.global_position = job.start + Vector3.UP * float(spec.law.lift_m)
		else:
			if job.launch_from.is_zero_approx():
				job.launch_from = anchor.global_position
			var advance := clampf((clock-fired_at)/float(spec.law.guidance_s), 0.0, 1.0)
			anchor.global_position = job.launch_from.lerp(job.target, advance)
		audit.rock_peak_speed_m_s = maxf(audit.rock_peak_speed_m_s, body.linear_velocity.length())
	if fired_at >= 0.0 and clock-fired_at >= spec.law.guidance_s:
		_release_guides()


func _release_guides() -> void:
	for job in guide_jobs:
		job.grant.sever_relation("released")
		job.anchor.queue_free()
		job.grant.queue_free()
	guide_jobs.clear()
	guide_live = false
	audit.rocks_released = true


func _queue_rock_contact(other: Node, body: RigidBody3D) -> void:
	if spec.operation != Spec.Operation.GUIDED_MOTION or fired_at < 0.0:
		return
	if other == bench.column or other == bench.knight:
		_resolve_rock_contact.call_deferred(other, body)


func _resolve_rock_contact(other: Node3D, body: RigidBody3D) -> void:
	if _last_reception.has(body.get_instance_id()):
		return
	_last_reception[body.get_instance_id()] = true
	var id := ChannelReceipt.body_id(other)
	var p := body.global_position
	var normal := (p-other.global_position).slide(Vector3.UP).normalized()
	audit.rock_contacts.append({"receiver": id, "body": str(body.get_meta("world_id")), "at_s": clock})
	# Jolt already resolved the contact on the real bodies.
	bench.stage.committed_contact(p, normal, other == bench.knight)
	if audit.rocks_released:
		bench.stage.finish()


func _freeze_slice() -> void:
	sequence_ice += 1
	var now := roundi(ground_mg * (float(sequence_ice) / int(spec.law.slices)))
	var remaining: int = now - int(audit.ice_frozen_mg)
	var status := Phase.freeze(pool, "spring_water", remaining, "bench_heat_sink", "bench/freeze/%02d" % sequence_ice)
	if status != "committed":
		audit.freeze_failure = status
		sequence_ice = int(spec.law.slices)


func _begin_field() -> void:
	field = Field.new()
	add_child(field)
	field.global_position = bench.eclipse_origin
	var description := { "Subjects": {"radius_m": spec.law.radius_m, "max_receivers": spec.law.max_receivers},
		"Relations": {"direction": "radial_in", "softening_m": spec.law.softening_m, "peak_m_s2": spec.law.peak_m_s2}}
	audit.field_attached = field.attach(bench, "bench/funded_field", description, spec.law.impulse_Ns,
		spec.law.work_J, spec.law.reaction_Ns, receipts)
	bench.stage.committed_contact(bench.eclipse_origin, Vector3.UP, false, false)


func _end_field(cancelled: bool) -> void:
	if field:
		field.release()
	_halted = true
	audit.field_cancelled = cancelled
	bench.stage.finish()


func interrupt() -> void:
	if field:
		_end_field(true)
	if guide_live:
		_release_guides()
	if front:
		front.release()
		_halted = true
	if spec.operation == Spec.Operation.PHASE_CHANGE:
		sequence_ice = int(spec.law.slices)
		audit.ice_after_cancel_mg = Flow.total_mg(pool.record.components.water_cell.ice_lots)


func _consume(item: ChannelReceipt) -> void:
	audit.receipts[item.capability] = int(audit.receipts.get(item.capability, 0)) + 1
	if item.capability == "front_propagation" and item.changes.get("local_block", false):
		_front_contact(item)
	elif item.capability == "phase_change" and item.changes.has("ice_delta_mg"):
		audit.ice_frozen_mg += int(item.changes.ice_delta_mg)
		audit.ice_signed_thermal_uJ += int(item.changes.latent_micro_J)
		var fill := float(audit.ice_frozen_mg) / ground_mg
		bench.stage.freeze_sample(pow(fill, 1.0/3.0), pool.global_position, bench.POOL_DIMENSIONS)
		if sequence_ice == 1:
			bench.stage.committed_contact(pool.global_position + Vector3.UP * .43, Vector3.UP, false, false)
		if audit.ice_frozen_mg == ground_mg:
			bench.water.hide()
			for sign_z:float in [-1.,1.]:
				for fraction_x:float in [-.72,0.,.72]:
					var bank:=pool.global_position+Vector3(bench.POOL_DIMENSIONS.x*.5*fraction_x,.43,sign_z*(bench.POOL_DIMENSIONS.z*.5+.11))
					bench.stage.project_mark(bank,.87,2,.44)
			bench.stage.project_mark(pool.global_position + Vector3(1.95,.42,-.76), 1.34, 3, .59)
	elif item.capability == "field_acceleration" and item.changes.has("applied_impulse_Ns") and item.receivers[0].begins_with("stone/"):
		audit.field_rock_receipts += 1


func _front_contact(item: ChannelReceipt) -> void:
	var receiver: String = item.receivers[0]
	var at: Vector3 = item.locality.position
	var normal: Vector3 = item.locality.normal
	if receiver == "column" and audit.first_column_time_s < 0.0:
		audit.first_column_time_s = clock
		var left := 0
		var right := 0
		var blocked := 0
		var bins := front.segment_states()
		for i in bins.size():
			if bins[i].alive:
				if i < bins.size()/2.0:
					left += 1
				else:
					right += 1
			else:
				blocked += 1
		audit.partial_front = {"left_alive": left, "right_alive": right, "blocked": blocked}
		bench.stage.committed_contact(at, normal, false)
	elif receiver == "knight" and audit.first_actor_time_s < 0.0:
		audit.first_actor_time_s = clock
		# The blocked CharacterBody lane owns the spent section capacity. Apply
		# that counted contact once through the character's public impulse port.
		var used: float = item.changes.dissipated_Ns
		bench.knight.apply_world_impulse(bench.heading * used, at, spec.law.poise_damage)
		bench.stage.committed_contact(at, normal, true, false)
		audit.actor_stagger = bench.knight.state == &"staggered"
		audit.actor_hitstop_ms = bench.knight.HITSTOP_SECONDS * 1000.0 if bench.knight.rig.animation_player.speed_scale == 0.0 else 0.0
		audit.actor_impulse_Ns = used


func _sample_persistence() -> void:
	var survivors := []
	for body: RigidBody3D in bench.rocks:
		var id: String = body.get_meta("world_id")
		var gain: float = body.position.y - _rock_origins[body.get_instance_id()].y
		if spec.operation == Spec.Operation.GUIDED_MOTION:
			audit.rock_peak_lift_m = maxf(audit.rock_peak_lift_m, gain)
		elif spec.operation == Spec.Operation.FIELD:
			audit.field_rock_ascent_m = maxf(audit.field_rock_ascent_m, gain)
		if body.position.y < .60 and absf(body.linear_velocity.y) < .20 and bench.world.ledger.world(id).engine_binding == body:
			survivors.append(id)
	audit.rocks_grounded = survivors
	if spec.operation == Spec.Operation.GUIDED_MOTION and audit.rocks_released and fired_at >= 0.0 and clock-fired_at > 1.55:
		bench.stage.finish()
	if spec.operation == Spec.Operation.PHASE_CHANGE and audit.ice_frozen_mg == ground_mg:
		var p: Vector3 = bench.mage.global_position
		if absf(p.x) < bench.POOL_DIMENSIONS.x * 0.5 - .28 and bench.mage.is_on_floor():
			if bench.mage.get_slide_collision_count() > 0:
				for i in bench.mage.get_slide_collision_count():
					if bench.mage.get_slide_collision(i).get_collider() == pool:
						audit.actor_support_samples += 1
		if p.x > bench.POOL_DIMENSIONS.x * 0.5 + .20 and audit.actor_support_samples > 0:
			audit.actor_crossed = true
		if audit.ice_after_cancel_mg > 0:
			audit.ice_after_cancel_mg = Flow.total_mg(pool.record.components.water_cell.ice_lots)
