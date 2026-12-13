class_name PureGravityWellProxy
extends Node3D
## A metered radial acceleration field. Its only direct effect is mechanical.
const Ledger = preload("res://world_law/world_ledger.gd")
const Scales = preload("res://world_law/physics_scales_v0_4.gd")
const MAX_SPEED_M_S := 13.0
const FORCE_SOFTENING_M := 1.25
const QUERY_BATCH := 64


class TargetSelector:
	## Empty selects all eligible bodies. Material and kind lists are any-of,
	## while every requested tag must exist in the bound record or a node group.
	const KEYS := ["medium_profile", "body_kind", "tags"]
	const KINDS := ["rigid", "actor", "static"]
	var _rules: Dictionary

	static func parse(spec: Dictionary) -> TargetSelector:
		var selector := TargetSelector.new()
		for key in spec:
			if key not in KEYS:
				return null
			var value: Variant = spec[key]
			var raw: Array = Array(value) if value is PackedStringArray else value if value is Array else [value]
			if raw.is_empty():
				return null
			var names: Array[String] = []
			for item in raw:
				if not (item is String or item is StringName) or String(item).strip_edges().is_empty():
					return null
				if key == "body_kind" and item not in KINDS:
					return null
				names.append(String(item))
			selector._rules[key] = names
		return selector

	func allows(book: Ledger, body: Node3D, record: Ledger.WorldRecord = null) -> bool:
		if not is_instance_valid(body) or body.is_queued_for_deletion() or not body.is_inside_tree():
			return false
		if _rules.is_empty():
			return true
		var actor := body is CharacterBody3D
		var kind := ""
		if actor:
			kind = "actor"
		elif body is RigidBody3D:
			kind = "rigid"
		elif body is StaticBody3D:
			kind = "static"
		if _rules.has("body_kind") and kind not in _rules.body_kind:
			return false
		if not record and body is CollisionObject3D:
			record = book.record_for_body(body)
		if record and book.world(record.world_id) != record:
			record = null
		if _rules.has("medium_profile") and (actor or not _has_medium(book, record, _rules.medium_profile)):
			return false
		var held_tags: Variant = record.components.get("tags", []) if record else []
		for tag: String in _rules.get("tags", []):
			if not body.is_in_group(tag) and not ((held_tags is Array or held_tags is PackedStringArray) and tag in held_tags):
				return false
		return true

	static func _has_medium(book: Ledger, record: Ledger.WorldRecord, allowed: Array) -> bool:
		if not record:
			return false
		if record.components.has("medium_profile"):
			return record.components.medium_profile in allowed
		var lots: Dictionary = record.content.lot
		if lots.is_empty():
			return false
		for lot_id in lots:
			if book.lot_origin(lot_id).get("medium_profile") not in allowed:
				return false
		return true


var mana_account: Ledger.AccountRecord
var mana_rate_micro_s := 0
var mana_spent_micro := 0
var active := false
## DAG steps already paid their admitted tariff. Legacy providers self-meter.
var admitted_driver := false
var admitted_members: Array[RigidBody3D]
var use_admitted_members := false
var extra_filter: Callable
var step_impulses := {}
var constant_acceleration := false
var settle_radius := 0.0

var _world: Node3D
var _book: Ledger
var _queue: ChannelReceipt.TickQueue
var _center: Vector3
var _radius_m: float
var _swirl_ratio: float
var _field_G: float
var _selector: TargetSelector
var _source_id := ""
var _account_id := ""
var _mana_accrued_micro := 0.0
var _region: Ledger.WorldRecord
var _query := PhysicsShapeQueryParameters3D.new()
var _outcome: Dictionary


func attach_gravity(world: Node3D, well_id: String, center: Vector3, field_G: float, radius_m: float,
		swirl_ratio: float, account: Ledger.AccountRecord, queue: ChannelReceipt.TickQueue,
		selector: Dictionary = {}) -> bool:
	if not _prepare_gravity(world, well_id, center, field_G, radius_m, swirl_ratio, account, queue, selector):
		return false
	_region = _book.create_world(well_id, "metered_gravity_well", self)
	if not _region:
		return false
	_region.geometry = {"carrier": "Region", "center": center, "radius_m": radius_m}
	_region.components.gravity = {"active": true}
	var sphere := SphereShape3D.new()
	sphere.radius = radius_m
	_query.shape = sphere
	_query.collision_mask = 0xffffffff
	process_physics_priority = -100  # Velocity deltas precede character controllers.
	_start_gravity(well_id)
	return true


func _prepare_gravity(world: Node3D, well_id: String, center: Vector3, field_G: float, radius_m: float,
		swirl_ratio: float, account: Ledger.AccountRecord, queue: ChannelReceipt.TickQueue,
		selector: Dictionary) -> bool:
	if not _source_id.is_empty() or not queue or well_id.is_empty() or not is_inside_tree():
		return false
	if not is_instance_valid(world) or not world.is_inside_tree() or world.get_world_3d() != get_world_3d():
		return false
	if not center.is_finite() or not is_finite(field_G) or field_G <= 0.0 or not is_finite(radius_m) \
			or radius_m <= 0.0 or not is_finite(swirl_ratio):
		return false
	var book := world.get("ledger") as Ledger
	if not book or not account or book.account(account.account_id) != account or account.unit != "mana":
		return false
	var selection := TargetSelector.parse(selector)
	if not selection:
		return false
	var rate := Scales.gravity_mana_rate_micro_s(4.0 * PI * pow(radius_m, 3.0) / 3.0, field_G * Scales.G0_M_S2)
	if rate <= 0:
		return false
	_world = world
	_book = book
	_queue = queue
	_center = center
	_radius_m = radius_m
	_swirl_ratio = swirl_ratio
	_field_G = field_G
	_selector = selection
	mana_account = account
	_account_id = account.account_id
	mana_rate_micro_s = rate
	return true


func _start_gravity(source_id: String) -> void:
	_source_id = source_id
	global_position = _center
	active = true


func _pay_upkeep(dt: float) -> bool:
	if not is_instance_valid(_world) or not _world.is_inside_tree() or not mana_account \
			or _book.account(mana_account.account_id) != mana_account or mana_account.available_micro <= 0:
		release("depleted")
		return false
	_mana_accrued_micro += mana_rate_micro_s * dt
	var due := roundi(_mana_accrued_micro) - mana_spent_micro
	if due > 0:
		var operation := "%s/upkeep/%d" % [_source_id, Engine.get_physics_frames()]
		if not mana_account.spend(operation, "mana", due):
			release("depleted")
			return false
		mana_spent_micro += due
		if mana_account.available_micro == 0:
			release("depleted")
			return false
	return true


func _physics_process(dt: float) -> void:
	step_impulses.clear()
	if not active or (not admitted_driver and not _pay_upkeep(dt)):
		return
	_query.transform = Transform3D(Basis.IDENTITY, _center)
	var bodies: Array = admitted_members if use_admitted_members else overlapping_bodies(get_world_3d().direct_space_state, _query)
	for body in bodies:
		if not _selector.allows(_book, body) or (extra_filter.is_valid() and not extra_filter.call(body)):
			continue
		var delta: Vector3 = _center - body.global_position
		var distance := delta.length()
		if distance > _radius_m or is_zero_approx(distance):
			continue
		var acceleration := _radial_acceleration(distance)
		var inward := delta / distance
		if body is RigidBody3D:
			var rigid := body as RigidBody3D
			if not rigid.freeze:
				var velocity := rigid.linear_velocity
				var impulse: Vector3
				if settle_radius > 0.0:
					var scaled_acc := acceleration * clampf(distance / settle_radius, 0.0, 1.0)
					var desired_vel := inward * minf(MAX_SPEED_M_S, distance * 3.8)
					var dv := (desired_vel - velocity) * clampf(6.5 * dt, 0.0, 0.85) + inward * (scaled_acc * dt * 0.25)
					impulse = dv * rigid.mass
				else:
					var change := _radial_velocity(velocity, inward, acceleration, dt) - velocity
					impulse = change * rigid.mass
				rigid.apply_central_impulse(impulse)
				if admitted_driver:
					step_impulses[rigid.get_instance_id()] = impulse
		elif body is CharacterBody3D:
			var actor := body as CharacterBody3D
			actor.velocity = _radial_velocity(actor.velocity, inward, acceleration, dt)


func _radial_acceleration(distance: float) -> float:
	if constant_acceleration:
		return _field_G * Scales.G0_M_S2
	var softening_sq := FORCE_SOFTENING_M * FORCE_SOFTENING_M
	return _field_G * Scales.G0_M_S2 * softening_sq / (softening_sq + distance * distance)


func _radial_velocity(velocity: Vector3, inward: Vector3, acceleration: float, dt: float) -> Vector3:
	var tangent := inward.cross(Vector3.UP).normalized()
	return (velocity + inward * acceleration * dt + tangent * (acceleration * dt * _swirl_ratio)).limit_length(
		maxf(MAX_SPEED_M_S, velocity.length()))


## Native shapes supply candidates. Deduplicate bodies before applying a selector
## and leave collision masks and contacts intact for secondary physical effects.
static func overlapping_bodies(space: PhysicsDirectSpaceState3D,
		query: PhysicsShapeQueryParameters3D) -> Array[PhysicsBody3D]:
	var bodies: Array[PhysicsBody3D] = []
	var excluded: Array[RID] = []
	var seen := {}
	query.exclude = excluded
	while true:
		var hits := space.intersect_shape(query, QUERY_BATCH)
		var previous_count := excluded.size()
		for hit in hits:
			var rid: RID = hit.rid
			if seen.has(rid):
				continue
			seen[rid] = true
			excluded.append(rid)
			var body := hit.collider as PhysicsBody3D
			if is_instance_valid(body):
				bodies.append(body)
		if hits.size() < QUERY_BATCH or excluded.size() == previous_count:
			break
		query.exclude = excluded
	return bodies


func release(reason := "released") -> Dictionary:
	if not active:
		return _outcome.duplicate()
	active = false
	_region.components.gravity.active = false
	_outcome = {"reason": reason, "spent_micro": mana_spent_micro}
	var receipt := ChannelReceipt.committed(_source_id + "/end", _source_id, _source_id,
		"gravity_attraction", "mechanical", {"region_key": _source_id, "position": _center},
		_outcome, {"field_ended": true})
	receipt.account_refs.append(_account_id)
	_queue.enqueue(receipt)
	return _outcome.duplicate()


func _exit_tree() -> void:
	if active and _region:
		release("detached")
