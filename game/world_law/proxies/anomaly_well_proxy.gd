class_name AnomalyWellProxy
extends "res://world_law/proxies/pure_gravity_well_proxy.gd"
## Optional compression and comminution around the shared radial gravity law.
const Reactor = preload("res://world_law/capabilities/compression_reactor.gd")
const Cascade = preload("res://world_law/capabilities/comminution_cascade.gd")
const Flow = preload("res://world_law/capabilities/material_flow.gd")

var capture_radius_m := 0.85
var reactor: Reactor
var cascade: Cascade
var comminution_readout: Dictionary:
	get:
		return cascade.readout() if cascade else {}
var work_J := 0.0
var state: Dictionary:
	get:
		return reactor.state if reactor else {}
var ingested_mass_mg: int:
	get:
		return reactor.ingested_mass_mg if reactor else 0
var compression_work_J: float:
	get:
		return reactor.compression_work_J if reactor else 0.0

var _tracks: Dictionary
var _targets: Array
var _torn: Dictionary


## Compatibility entry point for existing compression callers.
func attach(world: Node3D, well_id: String, center: Vector3, field_G: float, radius_m: float,
		swirl_ratio: float, account: Ledger.AccountRecord, queue: ChannelReceipt.TickQueue,
		detachable_targets: Array = [], thermal_receivers: Array = [], selector: Dictionary = {}) -> bool:
	return attach_compression(world, well_id, center, field_G, radius_m, swirl_ratio, account, queue,
		detachable_targets, thermal_receivers, selector)


## Pure attraction uses the inherited attach_gravity port. This port also
## creates ledger custody for compressed material and starts the cascade.
func attach_compression(world: Node3D, well_id: String, center: Vector3, field_G: float, radius_m: float,
		swirl_ratio: float, account: Ledger.AccountRecord, queue: ChannelReceipt.TickQueue,
		detachable_targets: Array = [], thermal_receivers: Array = [], selector: Dictionary = {}) -> bool:
	if not is_finite(capture_radius_m) or capture_radius_m <= 0.0 or radius_m <= capture_radius_m:
		return false
	if not _prepare_gravity(world, well_id, center, field_G, radius_m, swirl_ratio, account, queue, selector):
		return false
	var compression := Reactor.new()
	if not compression.attach(_book, well_id, center, field_G, radius_m, queue, thermal_receivers):
		return false
	reactor = compression
	cascade = Cascade.new(_book, world, queue, compression.core.world_id)
	_targets = detachable_targets.duplicate()
	_start_gravity(compression.core.world_id)
	return true


func _physics_process(dt: float) -> void:
	if not reactor:
		super._physics_process(dt)
		return
	if not active or (not admitted_driver and not _pay_upkeep(dt)):
		return
	cascade.begin_step()
	cascade.advance(dt, _center, reactor.ingest_ablation_mg)
	var bodies := _bodies()
	for id in _tracks.keys():
		if not bodies.has(id):
			_tracks.erase(id)
	var core_state := reactor.state
	var core_mass_kg := reactor.ingested_mass_mg / 1_000_000.0
	for id in bodies:
		var body: RigidBody3D = bodies[id]
		var record := _book.world(id)
		var delta := _center - body.global_position
		var distance := delta.length()
		if distance > _radius_m:
			_tracks.erase(id)
			continue
		var track: Dictionary = _tracks.get_or_add(id, _new_track(distance))
		var travel := maxf(track.radius_m - distance, 0.0)
		var delta_work := clampf(track.force_N * travel, 0.0, track.force_N * track.max_travel_m)
		track.work_J += delta_work
		work_J += delta_work
		var mass_mg := Flow.total_mg(record.content.lot)
		var tier := _tier_name(record)
		var roche := PhysicsScalesV04.roche_limit_m(_field_G, core_mass_kg, tier)
		var stress := PhysicsScalesV04.tidal_stress_ratio(distance, cascade.span_m(record), _field_G,
			core_mass_kg, _tensile_limit(record))
		var ablation := PhysicsScalesV04.ablation_rate_fraction_s(distance, core_state.radius_m, roche, _field_G)
		var inward := delta.normalized() if distance > 0.001 else Vector3.FORWARD
		var tangent := inward.cross(Vector3.UP).normalized()
		var stream := body.linear_velocity + tangent * 2.0 + inward
		var change := cascade.sample(record, stress, distance <= roche, ablation, inward, stream, dt,
			float(track.work_J) / (mass_mg / 1_000_000.0))
		if change.has("shard_ids"):
			for i in change.shard_ids.size():
				var child := _new_track(distance)
				child.work_J = float(track.work_J) * change.child_masses_mg[i] / mass_mg
				_tracks[change.shard_ids[i]] = child
			_tracks.erase(id)
			continue
		track.work_J -= float(change.get("radial_work_J", 0.0))
		if record.engine_binding:
			track.inner = track.inner or ablation > 0.0
			_apply_swirl(body, inward, distance, dt, track)
	reactor.compress_in_well(dt)
	reactor.evaluate()
	_apply_tidal_loads(reactor.state)
	reactor.radiate(dt)


func _new_track(distance: float) -> Dictionary:
	return {"work_J": 0.0, "force_N": 0.0, "radius_m": distance,
		"max_travel_m": 0.0, "inner": false}


func _bodies() -> Dictionary:
	var pool: Array
	if _world.has_method("compression_bodies"):
		pool = _world.call("compression_bodies", _center, _radius_m)
	elif admitted_driver:
		var query := PhysicsShapeQueryParameters3D.new()
		var sphere := SphereShape3D.new()
		sphere.radius = _radius_m
		query.shape = sphere
		query.collision_mask = 0xffffffff
		query.transform = Transform3D(Basis.IDENTITY, _center)
		pool = overlapping_bodies(get_world_3d().direct_space_state, query)
	else:
		pool = get_tree().get_nodes_in_group("world_body")
	var by_id := {}
	for item in pool:
		if not is_instance_valid(item) or not item is RigidBody3D or not _selector.allows(_book, item) \
				or item.get_world_3d() != get_world_3d() or (extra_filter.is_valid() and not extra_filter.call(item)):
			continue
		var record := _book.record_for_body(item)
		if record and record.engine_binding == item and not record.components.get("comminution_grit", false) \
				and reactor.can_absorb(record):
			by_id[record.world_id] = item
	by_id.sort()
	return by_id


func _apply_swirl(body: RigidBody3D, inward: Vector3, distance: float, dt: float, track: Dictionary) -> void:
	var acceleration := _radial_acceleration(distance)
	var velocity := body.linear_velocity
	var desired := _radial_velocity(velocity, inward, acceleration, dt)
	if track.inner:
		# Abrasive drag dissipates the inbound speed into a tight, stable
		# orbit so fragments continue moving while the frozen rate removes mass.
		var tangent := inward.cross(Vector3.UP).normalized()
		var orbit_m := capture_radius_m * 0.62
		var approach_m_s := clampf((distance - orbit_m) * 6.0, -2.5, 5.0)
		var orbit_velocity := inward * approach_m_s + tangent * minf(2.0, 0.8 + 3.0 * absf(_swirl_ratio))
		desired = velocity.lerp(orbit_velocity, 1.0 - exp(-14.0 * dt))
	var applied_step := desired - velocity
	body.apply_central_impulse(applied_step * body.mass)
	track.force_N = minf(maxf(0.0, applied_step.dot(inward)) * body.mass / dt, acceleration * body.mass)
	track.radius_m = distance
	track.max_travel_m = MAX_SPEED_M_S * dt


## Uses the structural proxy's force-vector port. A WorldRecord can point
## to the intact collider nested under the port, or the port can be passed directly.
func _apply_tidal_loads(observed: Dictionary) -> void:
	for entry in _targets:
		var record: Ledger.WorldRecord
		var target: Node3D
		if entry is Ledger.WorldRecord:
			record = entry
			if not is_instance_valid(record.engine_binding):
				continue
			target = record.engine_binding
			if is_instance_valid(target) and not target.has_method("apply_structural_load"):
				target = target.get_parent() as Node3D
		elif is_instance_valid(entry) and entry is Node3D:
			target = entry
			record = target.get("record") as Ledger.WorldRecord
			if not record and target is CollisionObject3D:
				record = _book.world(ChannelReceipt.body_id(target))
		if not record or _book.world(record.world_id) != record or not is_instance_valid(target) \
				or not target.is_inside_tree() or not target.has_method("apply_structural_load") or _torn.has(record.world_id):
			continue
		var subject := record.engine_binding if is_instance_valid(record.engine_binding) \
			and record.engine_binding.is_inside_tree() else target
		if not _selector.allows(_book, subject, record):
			continue
		var at := subject.global_position
		var distance := at.distance_to(_center)
		if distance > _radius_m or is_zero_approx(distance):
			continue
		var threshold := _tensile_limit(record)
		var tensile_N: float = observed.tidal_pull_2m_N * pow(2.0 / maxf(distance, 1.0), 3.0)
		if tensile_N <= threshold:
			continue
		var direction := at.direction_to(_center)
		var result: Variant = target.call("apply_structural_load", direction * tensile_N, "tensile",
			maxf(Reactor.MIN_CONTACT_M, observed.radius_m), reactor.core.world_id)
		if not result is Dictionary or not result.get("detached", false):
			continue
		_torn[record.world_id] = true
		var facts := {"direction": direction, "tensile_N": tensile_N, "threshold_N": threshold,
			"tidal_pull_2m_N": observed.tidal_pull_2m_N, "phase": observed.phase}
		var receipt := ChannelReceipt.committed("%s/tidal/%s" % [reactor.core.world_id, record.world_id],
			reactor.core.world_id, record.world_id, "compression_tidal_load", "structure",
			{"region_key": reactor.core.world_id, "position": at}, facts,
			{"detached": true, "dynamic_id": result.get("dynamic_id", record.world_id)})
		_queue.enqueue(receipt)


func _tier_name(record: Ledger.WorldRecord) -> String:
	var structure: Dictionary = record.components.get("structure", {})
	return structure.get("tier", record.components.get("structural_tier", "mortared_stone"))


func _tensile_limit(record: Ledger.WorldRecord) -> float:
	var port: Variant = record.components.get("structural_binding")
	if port is Object and is_instance_valid(port) and port.has_method("effective_tensile_N"):
		return float(port.call("effective_tensile_N"))
	var thermal: Dictionary = record.components.get("thermal", {})
	return float(PhysicsScalesV04.structural_tier(_tier_name(record)).tensile_limit_N) * PhysicsScalesV04.thermal_weakening_factor(
		thermal.get("temperature_K", Reactor.AMBIENT_K), thermal.get("shock_delta_K", 0.0))


func release(reason := "released") -> Dictionary:
	if not reactor:
		return super.release(reason)
	if not active:
		return _outcome.duplicate()
	active = false
	_tracks.clear()
	var parent := _world if is_instance_valid(_world) and _world.is_inside_tree() else get_parent() as Node3D
	cascade.release(parent)
	_outcome = reactor.release(reason, parent)
	return _outcome.duplicate()
