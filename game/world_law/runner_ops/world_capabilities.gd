extends RefCounted
## Adapts admitted operations to the shared physics providers.
# Ratio of longitudinal extent to diameter; the selection volume is a mass budget.
const ASPECT_COLUMN := 5.0
const ASPECT_LANCE := 9.0
const SHEET_HEIGHT_RATIO := 6.0
const SOLID_SELECTION_FILL := 0.013

const Snow = preload("res://world_law/capabilities/snow_field.gd")
const Hall = preload("res://world_law/hall_world.gd")
const Ledger = preload("res://world_law/world_ledger.gd")
const Gravity = preload("res://world_law/proxies/pure_gravity_well_proxy.gd")
const Compression = preload("res://world_law/proxies/anomaly_well_proxy.gd")
const Zone = preload("res://world_law/proxies/gravity_zone_proxy.gd")
const Front = preload("res://world_law/proxies/segmented_front.gd")
const Optical = preload("res://world_law/proxies/optical_proxy.gd")
const Support = preload("res://world_law/capabilities/mechanical_support.gd")
const Pressure = preload("res://world_law/capabilities/contact_puncture_support.gd")
const Grant = preload("res://world_law/capabilities/arcane_grant.gd")
const Guide = preload("res://world_law/proxies/constraint_proxy.gd")
const Contact = preload("res://world_law/capabilities/world_contact.gd")
const ThermalOps = preload("res://world_law/runner_ops/thermal_operations.gd")
const Partitioner = preload("res://world_law/capabilities/shard_partitioner.gd")
const Rigid = preload("res://world_law/proxies/rigid_proxy.gd")
const Registry = preload("res://world_law/capabilities/medium_physics_registry.gd")
const Pool = preload("res://world_law/proxies/water_pool_proxy.gd")
const FlowOps = preload("res://world_law/runner_ops/flow_operations.gd")
const Flow = preload("res://world_law/capabilities/material_flow.gd")
const Gather = preload("res://world_law/capabilities/advected_gather_stream.gd")
const Scales = preload("res://world_law/physics_scales_v0_4.gd")
const MICRO := 1_000_000.0
const CONTACT_WATCH := &"admitted_contact_watch"
const PROJECTION_PULLBACK_S := 0.12
const GUARD_GROWTH_WINDOW_S := 0.8

var _owner: WeakRef
var _heat: ThermalOps
var _serial := 0
var runner:
	get: return _owner.get_ref()
var book: Ledger:
	get: return runner.ledger
var queue: ChannelReceipt.TickQueue:
	get: return runner._queue


func _init(owner: Node3D) -> void:
	_owner = weakref(owner)
	_heat = ThermalOps.new()


static func provider_key(op: Dictionary) -> String:
	return op.target + "/" + op.ability


static func subject_providers(node: Dictionary, subject: String) -> Array:
	return node.providers.keys().filter(func(key): return key.rsplit("/", true, 1)[0] == subject)


func area_gravity(rule: Dictionary) -> bool:
	return "compression_collapse" in rule.mechanisms or "gravity_counteract" in rule.mechanisms


func apply(node: Dictionary, rule: Dictionary, job: Dictionary, dt: float) -> String:
	if rule.selection_type in ["FlowHandle", "MaterialHandle"]:
		return FlowOps.apply(node, rule, job, dt, runner)
	var op: Dictionary = job.op
	var geometry: Dictionary = op.subject.get("spatial", {}).get("geometry", {})
	var where := anchor(job)
	var radius := float(geometry.get("radius_m", geometry.get("extent_m", 1.0)))
	var id: String = runner._cast + "/" + node.id + "/" + provider_key(op)
	if runner.has_readout():
		var anchors: Dictionary = node.get_or_add("anchor_poses", {})
		if anchors.get(op.target) != where:
			anchors[op.target] = where
			var aim_axis := heading(where, job.aim)
			runner.publish_readout("anchor_pose", {"process": node.id, "position": where,
				"heading": aim_axis, "pose": Transform3D(orientation(aim_axis), where)})
			runner.publish_readout("realized_extent", {"process": node.id, "position": where, "geometry": geometry})
	match op.ability:
		"accelerate":
			return accelerate(node, rule, job, where, radius, id, dt)
		"project":
			return project(node, rule, job, where, id)
		"impulse", "sustain_force":
			return pressure(node, rule, job, where, radius, id, dt)
		"fracture":
			return fracture(node, rule, job)
		"solidify":
			if String(op.subject.get("spatial", {}).get("carrier", "")) == "Body":
				return solidify(node, rule, job, where, radius, id)
			_heat.apply(self, node, rule, job, where, radius, id, dt)
		"freeze", "melt", "warm":
			_heat.apply(self, node, rule, job, where, radius, id, dt)
		"bear_load":
			return bear(node, rule, op, where, radius, id)
		"attenuate", "illuminate":
			return optical(node, job, where, radius, id)
		"notify", "conduct":
			conduct(node, rule, job, where, radius, id)
	return ""


func anchor(job: Dictionary) -> Vector3:
	if job.location is Vector3:
		return job.location
	var resolved: Variant = runner._bindings.get("locus", runner._bindings.get("aim_ground"))
	if resolved is Vector3 and resolved.is_finite():
		return resolved
	var subject = runner._bindings.get("caster_node")
	if is_instance_valid(subject) and subject is Node3D and subject.is_inside_tree():
		return subject.global_position
	return runner._bindings.get("caster_origin", Vector3.ZERO)


func host() -> Node3D:
	var hall: Variant = runner._bindings.get("hall_world")
	if is_instance_valid(hall) and hall is Node3D and hall.is_inside_tree() and hall.get("ledger") == book:
		return hall
	var ancestor: Node = runner.get_parent()
	while ancestor:
		if ancestor is Node3D and ancestor.get("ledger") == book:
			return ancestor
		ancestor = ancestor.get_parent()
	return runner


func heading(from: Vector3, goal: Variant) -> Vector3:
	var axis := (Vector3(goal) - from).normalized() if goal is Vector3 else Vector3.ZERO
	if axis.is_zero_approx():
		var direction: Variant = runner._bindings.get("heading")
		axis = direction.normalized() if direction is Vector3 and direction.is_finite() else Vector3.FORWARD
	return Vector3.FORWARD if axis.is_zero_approx() else axis


func accelerate(node: Dictionary, rule: Dictionary, job: Dictionary, where: Vector3, radius: float,
		id: String, dt: float) -> String:
	if dt <= 0.0:
		return ""
	var op: Dictionary = job.op
	if rule.radius != null:
		radius = minf(radius, rule.radius)
	var bodies: Array = rule.selected.bodies
	var compression: bool = "compression_collapse" in rule.mechanisms
	var vertical: bool = op.axis in ["up", "down"]
	var zone: bool = not compression and ("gravity_counteract" in rule.mechanisms or (
		vertical and rule.selection_type not in ["BodySet", "FieldHandle"]))
	if not bodies.is_empty() and (compression or zone):
		runner.publish_body_custody(node.id, rule, "hover" if vertical else "active", where, job.aim)
	if not compression and not zone and vertical:
		var impulses := {}
		for pin in bodies:
			var body := book.live_body(pin) as RigidBody3D
			var state := PhysicsServer3D.body_get_direct_state(body.get_rid())
			var impulse := Vector3.DOWN * Scales.G0_M_S2 * body.mass * dt
			if op.axis == "up":
				if not state:
					continue
				var gravity: Vector3 = state.total_gravity
				# A gravity change can arrive one integration late. Also arrest
				# vertical drift while leaving lateral momentum available.
				var drift := clampf(state.linear_velocity.y, -Scales.G0_M_S2 * dt, Scales.G0_M_S2 * dt)
				impulse = (-gravity * dt - Vector3.UP * drift) * body.mass
			if not impulse.is_zero_approx():
				body.apply_central_impulse(impulse)
				impulses[body.get_instance_id()] = impulse
				emit(id, pin.key, "accelerate", "mechanical", body.global_position, {},
					{"applied_impulse_Ns": impulse}, runner._mana_id)
		runner.publish_body_custody(node.id, rule, "hover", where, job.aim, impulses)
		sample_contacts(node, bodies, dt)
		return ""
	if not node.providers.has(provider_key(op)):
		var provider: Node3D = Compression.new() if compression else (Zone.new() if zone else Gravity.new())
		var world := host()
		world.add_child(provider)
		var succeeded := false
		var selector: Dictionary = rule.predicate
		var account := book.account(runner._mana_id)
		var acceleration: float = float(runner._units.acceleration) * runner._scale
		if compression:
			var well := provider as Compression
			var detaches: Array = runner._bindings.get("detach_targets", []) if "tidal_detach" in rule.mechanisms else []
			var thermal: Array = runner._bindings.get("thermal_records", []) if "blackbody_radiation" in rule.mechanisms else []
			succeeded = well.attach_compression(world, id, where, acceleration, radius, 0.25, account, queue, detaches, thermal, selector)
		elif zone:
			var size := Vector3.ONE * radius * 2.0
			var geometry: Dictionary = op.subject.get("spatial", {}).get("geometry", {})
			if geometry.has("height_m"):
				size.y = float(geometry.height_m)
			var delta := (Vector3.UP if op.axis == "up" else Vector3.DOWN) * Scales.G0_M_S2 * acceleration
			if op.axis == "up":
				delta = delta.limit_length(Scales.G0_M_S2)
			var center := where + Vector3.UP * size.y * 0.5 if geometry.has("height_m") else where
			succeeded = provider.attach(book, id, center, size, delta, account, queue, selector, geometry)
		else:
			var well := provider as Gravity
			var r := float(rule.radius) if rule.radius != null else radius
			var pull_center: Vector3 = (Vector3(job.aim) + Vector3.UP * 0.75) if (op.axis == "aim" and job.aim is Vector3) else where
			succeeded = well.attach_gravity(world, id, pull_center, acceleration / Scales.G0_M_S2, r,
				0.0, account, queue, selector)
			well.constant_acceleration = rule.radius != null
			well.settle_radius = 0.75 if (op.axis == "aim" and rule.selection_type == "BodySet") else 0.0
			well.use_admitted_members = rule.selection_type in ["BodySet", "FieldHandle"]
			for pin in bodies:
				well.admitted_members.append(book.live_body(pin))
		if not succeeded:
			provider.queue_free()
			return "gravity_capability_gap"
		provider.set_physics_process(false)
		provider.extra_filter = _allows.bind(rule)
		if provider is Gravity:
			provider.admitted_driver = true
		var entry := {"kind": "gravity", "node": provider}
		if provider is Compression:
			entry.merge({"process_id": node.id, "center": where, "last_radius_m": 0.5})
		node.providers[provider_key(op)] = entry
	var entry: Dictionary = node.providers[provider_key(op)]
	var active: Node3D = entry.node
	if active is Zone:
		_advance_gravity_zone(active, node, dt)
	else:
		if active is Gravity and op.axis == "aim":
			var current_aim: Vector3 = Vector3(job.aim) if job.aim is Vector3 else where
			var pull_center := current_aim + Vector3.UP * 0.75
			active._center = pull_center
			active.global_position = pull_center
		active._physics_process(dt)
		if active is Compression:
			var state: Dictionary = active.state
			entry.last_radius_m = float(state.get("radius_m", 0.5))
			if runner.has_readout():
				runner.publish_readout("compression_phase", {"step_id": node.id, "process": node.id,
					"state": state, "mass_mg": active.ingested_mass_mg, "position": active.global_position,
					"field_GM": active._field_G, "field_radius_m": active._radius_m,
					"captured_count": active.reactor.core.content.lot.size()})
				var stream: Dictionary = active.comminution_readout
				if not stream.is_empty():
					stream.step_id = node.id
					runner.publish_readout("comminution_stream", stream)
		elif not bodies.is_empty():
			runner.publish_body_custody(node.id, rule, "active", where, job.aim, active.step_impulses)
			sample_contacts(node, bodies, dt)
	return ""


func _advance_gravity_zone(zone: Zone, node: Dictionary, dt: float) -> void:
	zone.advance_zone(dt, node.get("step_paid_micro", 0))
	var center := zone.global_position
	var size := zone._size_m
	var delta_y := zone.delta_g_vec.y
	runner.publish_readout("realized_extent", {"process": node.id, "position": center,
		"distance_m": maxf(size.x, size.z) * 0.5, "delta_g_m_s2": delta_y})
	if not zone.active or delta_y >= 0.0:
		return
	var bounds := AABB(center - size * 0.5, size)
	var normal_g := Scales.G0_M_S2 + absf(delta_y)
	var load_ratio := normal_g / Scales.G0_M_S2
	for record in book.bound_worlds():
		var actor := record.engine_binding as CharacterBody3D
		if actor and actor.is_on_floor() and bounds.has_point(actor.global_position) and "_drive" in actor:
			actor._drive *= Scales.G0_M_S2 / normal_g
			runner.publish_readout("support_pressure", {"process": node.id, "load_ratio": load_ratio,
				"max_pressure_ratio": load_ratio})


func _allows(body: Node3D, rule: Dictionary) -> bool:
	var record := book.record_for_body(body)
	if not rule.filter.allows(book, body, record):
		return false
	if not record:
		return rule.excluded.is_empty()
	if record.components.get("medium_profile", "") in rule.excluded:
		return false
	if not record.components.has("medium_profile"):
		for lot in record.content.lot:
			if book.lot_origin(lot).get("medium_profile") in rule.excluded:
				return false
	return true


func project(node: Dictionary, rule: Dictionary, job: Dictionary, where: Vector3, id: String) -> String:
	var op: Dictionary = job.op
	if node.providers.has(provider_key(op)):
		return ""
	var delayed: Array[Dictionary] = []
	var provider := {"kind": "projection", "entries": [], "delayed": delayed, "elapsed": 0.0,
		"rule": rule, "op": op, "locus": where, "id": id}
	var launch_unit := float(runner._units.project_impulse) * float(runner._scale)
	for pin in rule.selected.bodies:
		var body := book.live_body(pin) as RigidBody3D
		if not body:
			return "entity_destroyed"
		if book.world(pin.key).components.get("structural_relay_shard", false):
			delayed.append(pin)
	if not delayed.is_empty() and float(node.duration) < PROJECTION_PULLBACK_S:
		return "projection_window_too_short"
	node.providers[provider_key(op)] = provider
	for pin in rule.selected.bodies:
		var body := book.live_body(pin) as RigidBody3D
		if pin in delayed:
			var caster_pos: Vector3 = runner._bindings.get("caster_origin", where)
			var pull := body.global_position.direction_to(caster_pos).slide(Vector3.UP)
			var arrest_velocity := pull.normalized() * 0.45 + Vector3.UP * 0.45
			body.apply_central_impulse((arrest_velocity - body.linear_velocity) * body.mass)
		else:
			var issue := _launch_projectile(node, provider, pin, body, job.aim, launch_unit)
			if not issue.is_empty():
				return issue
	watch_contacts(node, rule.selected.bodies)
	if delayed.is_empty():
		runner.publish_body_custody(node.id, rule, "project", where, job.aim)
	else:
		_publish_projection_custody(node, provider, "pullback", job.aim)
	return ""


func _launch_projectile(node: Dictionary, provider: Dictionary, pin: Dictionary, body: RigidBody3D,
		aim: Vector3, impulse_Ns: float) -> String:
	var impulse := heading(body.global_position, aim) * impulse_Ns
	if provider.op.scope.aim_binding == "live":
		var source: String = runner._cast + "/supplier"
		if not book.world(source):
			book.create_world(source, "admitted_cast", runner)
		var guide_id: String = provider.id + "/" + pin.key
		var capacity := impulse.length() / .18
		var reserve := book.open_account(guide_id + "/capacity", "support_capacity", roundi(capacity * MICRO))
		var grant := Grant.new()
		var guide := Guide.new()
		var world := host()
		world.add_child(grant)
		world.add_child(guide)
		provider.entries.append({"guide": guide, "grant": grant})
		guide.global_position = aim
		guide.admitted_flight = true
		if not grant.grant_capability(book, guide_id, source, pin.key, "guided_motion", capacity, reserve, 0, queue) \
				or not guide.attach(grant, impulse.length() / body.mass):
			return "guide_capability_gap"
		guide.set_physics_process(false)
	body.apply_central_impulse(impulse)
	emit(provider.id, pin.key, "project", "mechanical", body.global_position,
		{"process": node.id, "collateral": provider.rule.collateral}, {"applied_impulse_Ns": impulse}, runner._mana_id)
	return ""


func _publish_projection_custody(node: Dictionary, provider: Dictionary, subphase: String,
		aim: Vector3, direction := Vector3.ZERO) -> void:
	if not runner.has_readout():
		return
	var positions: Array[Vector3] = []
	var velocities: Array[Vector3] = []
	var masses: Array[float] = []
	var medium := "rock"
	for pin in provider.delayed:
		var body := book.live_body(pin) as RigidBody3D
		if not body:
			continue
		positions.append(body.global_position)
		velocities.append(body.linear_velocity)
		masses.append(body.mass)
		medium = String(book.world(pin.key).components.get("medium_profile", medium))
	var payload := {"step_id": node.id, "process": node.id, "medium": medium,
		"phase": "project", "custody_subphase": subphase, "locus": provider.locus,
		"aim": aim, "bodies": positions, "velocities": velocities, "masses_kg": masses}
	if subphase == "launch":
		payload.launch_impulse_dir = direction
	runner.publish_readout("body_custody", payload)


func _publish_launch_front(node: Dictionary, origin: Vector3, direction: Vector3) -> void:
	if not runner.has_readout():
		return
	const RADIUS_M := 2.6
	var basis := orientation(direction)
	var sections: Array[Dictionary] = []
	for i in 9:
		var axis := direction.rotated(basis.y, deg_to_rad(lerpf(-52.0, 52.0, float(i) / 8.0)))
		sections.append({"alive": true, "disturbed": 0.0,
			"position": origin + axis * RADIUS_M, "normal": axis})
	runner.publish_readout("realized_extent", {"step_id": node.id, "process": node.id, "position": origin,
		"radius_m": RADIUS_M, "distance_m": RADIUS_M, "pose": Transform3D(basis, origin),
		"center": origin, "arc_mix": 0.52, "wind": direction * 11.0,
		"sections": sections, "segment_states": sections})


func _advance_projection(node: Dictionary, provider: Dictionary, dt: float) -> void:
	var op: Dictionary = provider.op
	var rule: Dictionary = provider.rule
	var aim: Dictionary = runner._aim(rule, op.scope.aim_input, op.scope.aim_binding)
	if not provider.delayed.is_empty():
		provider.elapsed += dt
		if float(provider.elapsed) + 1e-9 < PROJECTION_PULLBACK_S or aim.is_empty():
			return
		var origin := Vector3.ZERO
		var momentum := Vector3.ZERO
		var count := 0
		var launch_unit := float(runner._units.project_impulse) * float(runner._scale)
		for pin in provider.delayed:
			var body := book.live_body(pin) as RigidBody3D
			if not body:
				continue
			var issue := _launch_projectile(node, provider, pin, body, aim.position, launch_unit * body.mass)
			if not issue.is_empty():
				runner._abort(node, issue)
				return
			origin += body.global_position
			count += 1
			momentum += heading(body.global_position, aim.position) * launch_unit * body.mass
		if count > 0:
			origin /= float(count)
			var launch_dir := momentum.normalized() if not momentum.is_zero_approx() else heading(origin, aim.position)
			_publish_projection_custody(node, provider, "launch", aim.position, launch_dir)
			_publish_launch_front(node, origin, launch_dir)
		provider.delayed.clear()
		return
	if not aim.is_empty():
		for entry in provider.entries:
			entry.guide.global_position = aim.position
			entry.guide._physics_process(dt)
	var where: Vector3 = provider.locus
	runner.publish_body_custody(node.id, rule, "guide", where, aim.get("position", where))
	sample_contacts(node, rule.selected.bodies, dt)


func pressure(node: Dictionary, rule: Dictionary, job: Dictionary, where: Vector3, radius: float,
		id: String, dt: float) -> String:
	var op: Dictionary = job.op
	var geometry: Dictionary = op.subject.get("spatial", {}).get("geometry", {})
	var paid: bool = op.get("budget") == "paid_reserve"
	var reserve: Dictionary = node.get("paid_release", {})
	var sustained: bool = op.ability == "sustain_force"
	if paid and node.providers.has(provider_key(op)):
		return ""
	var mana: Dictionary = runner._graph.mana
	var impulse := float(reserve.get("impulse_Ns", 0.0))
	if not paid:
		var allowance: Dictionary = node.get_or_add("impulse_spent", {})
		var spent: float = allowance.get(provider_key(op), 0.0)
		var force: float = float(runner._units.force_n) * runner._scale
		var ceiling: float = float(runner._graph.physics.get("sustained_force_ceiling_n", 0.0))
		if ceiling > 0.0:
			force = minf(force, ceiling)
		var requested: float = force * dt if sustained else float(runner._units.impulse_per_work_s) * runner._scale
		var limit: float = float(mana.get("total_impulse_budget", 0.0))
		impulse = minf(requested, maxf(0.0, limit - spent)) if limit > 0.0 else requested
		allowance[provider_key(op)] = spent + impulse
	if impulse <= 0.0:
		return ""
	var mode := "shear" if "structural_shear" in rule.mechanisms else "puncture"
	var direction := heading(where, job.aim)
	if geometry.get("shape") == "cone":
		if node.providers.has(provider_key(op)):
			if sustained:
				node.providers[provider_key(op)].front.fund(impulse)
			return ""
		var host_node := host()
		var excluded: Array[RID] = []
		var caster: Variant = runner._bindings.get("caster_node")
		if is_instance_valid(caster) and caster is CollisionObject3D:
			excluded.append(caster.get_rid())
		var half_angle := float(geometry.get("half_angle_deg", 25.0))
		var law := {"speed_m_s": radius / maxf(0.1, node.duration * (1.0 if sustained else 0.8)), "range_m": radius,
			"width_m": 2.0 * radius * tan(deg_to_rad(half_angle)), "span_deg": 2.0 * half_angle,
			"expand_cone": true, "contact_mode": mode}
		var front := Front.new()
		front.configure_world(host_node, law, radius, excluded)
		front.target_filter = _allows.bind(rule)
		front.funding_account_id = runner._mana_id
		front.attach(Transform3D(orientation(direction), where))
		if not front.begin(id, impulse, queue):
			return "front_capability_gap"
		node.providers[provider_key(op)] = {"kind": "front", "front": front}
		node.impact_port = op.scope.get("aim_input")
	else:
		_radial_pressure(rule, geometry, where, radius, direction, impulse, id, mode, op)
		var world_p := host()
		if world_p is Hall:
			var is_vortex := (String(op.get("axis", "")) == "tangential")
			var swirl_v := clampf(impulse / 22.0, 2.5, 9.0) if is_vortex else 0.0
			var wind_v := direction * clampf(impulse / 18.0, 2.0, 11.0)
			var spray_d := 0.85 if is_vortex else clampf(impulse / 95.0, 0.0, 0.75)
			(world_p as Hall).register_aero_field(id + "/aero", where, maxf(radius, 1.5), wind_v, swirl_v, spray_d, 1.2)
		if paid:
			node.providers[provider_key(op)] = {"kind": "pulse"}
	if paid:
		reserve.impulse_Ns = 0.0
		runner.publish_readout("stored_release", {"process": node.id, "impulse_budget_Ns": impulse})
	return ""


func _radial_pressure(rule: Dictionary, geometry: Dictionary, where: Vector3, radius: float,
		direction: Vector3, impulse: float, id: String, mode: String, op: Dictionary) -> void:
	var recipients: Array[Dictionary] = []
	var weight_sum := 0.0
	var height := float(geometry.get("height_m", 0.0))
	for record in book.bound_worlds():
		var body := _collider(record.engine_binding)
		if not body or body == runner._bindings.get("caster_node") or not _allows(body, rule):
			continue
		var target_pos := body.global_position
		if body is RigidBody3D and body.freeze and body.has_method("local_failure_load_at_world"):
			var fp: Vector2 = record.geometry.get("footprint_m", Vector2.ONE)
			var local_c := body.to_local(where)
			local_c.x = clampf(local_c.x, -fp.x * 0.5, fp.x * 0.5)
			local_c.z = clampf(local_c.z, -fp.y * 0.5, fp.y * 0.5)
			local_c.y = body.waterline_y_local() if body.has_method("waterline_y_local") else 0.0
			target_pos = body.to_global(local_c)
		elif body is Rigid and body.freeze and record.geometry.has("size_m"):
			var sz: Vector3 = record.geometry.size_m
			var half := sz * 0.5
			var com := (body as Rigid).center_of_mass
			var local_r := body.to_local(where)
			local_r.x = clampf(local_r.x, com.x - half.x, com.x + half.x)
			local_r.y = clampf(local_r.y, com.y - half.y, com.y + half.y)
			local_r.z = clampf(local_r.z, com.z - half.z, com.z + half.z)
			target_pos = body.to_global(local_r)
		var delta := target_pos - where
		var distance := Vector2(delta.x, delta.z).length() if height > 0 else delta.length()
		if distance > radius or (height > 0 and (delta.y < -0.5 or delta.y > height)):
			continue
		var weight := maxf(0.0, 1.0 - distance / radius)
		if weight <= 0.0:
			continue
		recipients.append({"body": body, "id": record.world_id, "delta": delta, "weight": weight, "distance": distance, "point": target_pos})
	recipients.sort_custom(func(a, b): return a.distance < b.distance if a.distance != b.distance else a.id < b.id)
	recipients = recipients.slice(0, runner._limits.targets)
	for site in recipients:
		weight_sum += site.weight
	for site in recipients:
		var radial: Vector3 = site.delta
		if height > 0.0:
			radial.y = 0.0
		var axis := radial.normalized()
		match op.axis:
			"aim":
				if op.get("allocation") != "distance_weighted":
					axis = direction
			"up": axis = Vector3.UP
			"down": axis = Vector3.DOWN
			"radial_in": axis = -axis
			"tangential": axis = Vector3.UP.cross(axis)
		var body: PhysicsBody3D = site.body
		var j: Vector3 = axis * impulse * site.weight / weight_sum
		var point: Vector3 = site.point
		if Contact.settle(book, queue, body, j, point, .25, id, str(_serial), mode):
			emit(id, site.id, "impulse_delivery", "mechanical", point, {"actor_hit": body is CharacterBody3D}, {"applied_impulse_Ns": j}, runner._mana_id)


func _collider(binding: Node3D) -> PhysicsBody3D:
	if binding is PhysicsBody3D:
		return binding
	for child in binding.get_children():
		if child is PhysicsBody3D:
			return child
	return null


func bear(node: Dictionary, rule: Dictionary, op: Dictionary, where: Vector3, radius: float, id: String) -> String:
	if node.providers.has(provider_key(op)):
		return ""
	var relation: Dictionary = op.get("relation", {})
	var solid: Dictionary = node.providers.get(String(relation.get("from", "")) + "/solidify", {})
	if not solid.is_empty():
		var proxy := solid.proxy as Rigid if is_instance_valid(solid.get("proxy")) else null
		if is_instance_valid(proxy):
			proxy.reports_established_load = true
		return ""
	var capacity: float = float(runner._units.load_capacity) * runner._scale * Scales.G0_M_S2
	var tab := Vector3(radius, 0.08, radius)
	var use_pressure: bool = "contact_puncture" in rule.mechanisms
	var provider: Node3D = Pressure.new() if use_pressure else Support.new()
	var world := host()
	world.add_child(provider)
	provider.global_position = where
	var holder := book.create_world(id, "admitted_support", provider)
	node.providers[provider_key(op)] = {"kind": "support", "node": provider}
	if not holder:
		return "support_custody_conflict"
	holder.geometry = {"center": where, "size_m": tab}
	var source: String = runner._cast + "/supplier"
	if not book.world(source):
		book.create_world(source, "admitted_cast", runner)
	var grant := Grant.new()
	world.add_child(grant)
	node.providers[provider_key(op)].grant = grant
	var supply := book.open_account(id + "/capacity", "support_capacity", roundi(capacity * MICRO))
	if not grant.grant_capability(book, id + "/relation", source, id, "mechanical_support", capacity, supply, 0, queue):
		return "support_capability_gap"
	if use_pressure:
		var pressure_limit := float(op.get("puncture_limit_Pa", Scales.structural_tier("loose").puncture_limit_Pa))
		if not provider.configure(book, id, tab, capacity, pressure_limit, queue, grant):
			return "puncture_capability_gap"
	elif not provider.attach(book, id, tab, capacity, false, queue, grant):
		return "support_capability_gap"
	var relation_pin := book.open_handle("relation", grant.relation.relation_id, source)
	if not relation_pin.is_empty():
		node.providers[provider_key(op)].relation_pin = relation_pin

	return ""


func fracture(node: Dictionary, rule: Dictionary, job: Dictionary) -> String:
	var op: Dictionary = job.op
	var limit := mini(int(op.subject.spatial.geometry.get("bodies", 0)), int(runner._limits.targets))
	var solid: Dictionary = node.providers.get(String(op.target) + "/solidify", {})
	var parents: Array = rule.selected.bodies if solid.is_empty() else []
	if not solid.is_empty() and solid.get("spawned_shard_pins", []).is_empty():
		var proxy := solid.proxy as Rigid if is_instance_valid(solid.get("proxy")) else null
		if is_instance_valid(proxy):
			var pin := book.world_address(proxy.record.world_id)
			if not pin.is_empty():
				parents = [pin]
	if parents.size() * 2 > limit:
		return "unpriced_fracture"
	var children: Array = solid.get("spawned_shard_pins", []).duplicate(true)
	var direction: Variant = runner._bindings.get("aim_ground")
	for i in parents.size():
		var pin: Dictionary = parents[i]
		var body := book.live_body(pin) as RigidBody3D
		if not body:
			continue
		var count := mini(3, limit - children.size() - 2 * (parents.size() - i - 1))
		var axis := heading(body.global_position, direction)
		var ids: Array = []
		if body is Rigid:
			_flush_gather(solid)
			if Flow.total_mg(body.record.content.lot) < count:
				continue
			var locus := body.to_global(body.center_of_mass)
			runner.publish_readout("support_pressure", {"step_id": node.id, "process": node.id,
				"world_id": body.record.world_id, "load_ratio": 1.0, "pressure_ratio": 1.0,
				"active": true, "punctured": false, "contact_point": locus, "normal": axis})
			var snap: Dictionary = body.establishment_snapshot()
			if snap.is_empty():
				var bounds: AABB = body.collider_local_aabb()
				snap = {"world_id": body.record.world_id, "provenance_mode": "in_situ_transform",
					"medium": body.record.components.get("medium_profile", "rock"),
					"mass_mg": Flow.total_mg(body.record.content.lot), "base_position": body.global_position,
					"center_of_mass": body.center_of_mass, "pose": body.global_transform,
					"envelope_min": bounds.position, "envelope_max": bounds.end}
			snap.merge({"step_id": node.id, "process": node.id, "load_stress_ratio": 1.0}, true)
			runner.publish_readout("solid_establishment", snap)
			if body.detach_established(locus, axis, count):
				ids = body.last_spawned_shard_ids
		else:
			var source_id: String = runner.cast_id + "/" + node.id
			var record := book.world(pin.key)
			var outcome := Partitioner.shatter_body(book, queue, record, axis, body.global_position, count,
				hash([pin.key, runner.cast_id]), {"mount_immediately": true, "impulse_Ns": Vector3.ZERO,
					"source_id": source_id, "capability": "structural_detachment",
					"changes": {"retained_mass_mg": 0, "released_mass_mg": Flow.total_mg(record.content.lot),
						"cavity_locus": body.global_position, "medium_profile": record.components.get("medium_profile", ""), "punctured": false}})
			ids = outcome.get("shard_ids", [])
		children.append_array(_shard_pins(ids))
	if children.is_empty():
		return "empty_selection"
	if children.size() > limit:
		return "unpriced_fracture"
	var expected := {}
	var center := Vector3.ZERO
	for pin in children:
		var shard := book.live_body(pin) as RigidBody3D
		if not shard or shard.freeze or not book.control_ticket(pin.key).is_empty() or expected.has(pin.key):
			return "control_required"
		book.world(pin.key).components.structural_relay_shard = true
		expected[pin.key] = {}
		center += shard.global_position
	var tickets := book.transfer_control(expected, runner._actor, runner._holder(rule))
	if tickets.size() != children.size():
		return "control_required"
	for id in rule.tickets:
		book.revoke_control(id, rule.tickets[id])
	rule.tickets = tickets
	rule.fracture_input_consumed = true
	rule.selected = {"type": "BodySet", "bodies": children, "tickets": tickets.duplicate(true),
		"position": center / children.size()}
	runner.publish_body_custody(node.id, rule, "acquire")
	return ""


func _shard_pins(ids: Array) -> Array[Dictionary]:
	var pins: Array[Dictionary] = []
	for id in ids:
		var pin := book.world_address(id)
		var body := book.live_body(pin) as RigidBody3D
		if body and not body.freeze:
			pins.append(pin)
	return pins


func _wake_fracture(hit: Dictionary, node: Dictionary, key: String) -> void:
	if node.state != "active" or not node.event.is_empty():
		return
	var pins := _shard_pins(hit.get("shard_ids", []))
	if pins.is_empty():
		return
	_flush_gather(node.providers[key])
	node.providers[key].spawned_shard_pins = pins
	node.event = "contact"


func solidify(node: Dictionary, rule: Dictionary, job: Dictionary, where: Vector3, radius: float, id: String) -> String:
	var op: Dictionary = job.op
	if node.providers.has(provider_key(op)):
		return ""
	var subj: Dictionary = op.subject
	var sp: Dictionary = subj.get("spatial", {})
	var geom: Dictionary = sp.get("geometry", {})
	var ref_anchor := String(sp.get("reference", {}).get("anchor", "source"))
	var op_axis := String(op.get("axis", ""))
	var nature := String(op.get("signature", "water"))
	var medium := String(subj.get("medium", ""))
	if medium.is_empty():
		match nature:
			"water":
				medium = "ice"
			"earth":
				medium = "rock"
			"wood":
				medium = "wood"
			_:
				medium = "ice"
	var src_kind := String(subj.get("source", {}).get("kind", "Borrow"))
	var provenance_mode := "advected_gather" if src_kind in ["Borrow", "Derived"] else "arcane_creation"
	var is_airborne := (op_axis == "aim" or ref_anchor == "caster")
	var anchor_mode := "airborne_locus" if is_airborne else "ground_rooted"
	var growth_axis := Vector3.FORWARD if is_airborne else Vector3.UP
	var extent := maxf(0.25, radius)

	var shape := String(geom.get("shape", ""))
	var distribution: Variant = sp.get("distribution", "uniform")
	var vertical: bool = shape == "column" or op_axis == "up" or (not is_airborne
		and (distribution is Dictionary or distribution == "linear_falloff"))
	var aspect := ASPECT_LANCE if is_airborne and not vertical else ASPECT_COLUMN
	if vertical:
		is_airborne = false
		anchor_mode = "ground_rooted"
		growth_axis = Vector3.UP

	# A resolved in-flight water source keeps its existing shape, momentum and lots.
	if medium == "ice" and provenance_mode == "advected_gather":
		for stream in Gather.find_freezable_streams(book, where, radius):
			if stream.overlaps_live_spine(where, radius):
				return _solidify_stream(node, rule, op, id, stream, where, radius)
	var source_ids: Array[String] = []
	var pool_rids: Array[RID] = []
	var search_origins: Array[Vector3] = [where]
	if is_airborne and runner._bindings.has("aim_ground") and runner._bindings.aim_ground is Vector3:
		search_origins.append(runner._bindings.aim_ground)
	var search_r := maxf(extent * 3.2, 5.5)
	var sources: Array[Dictionary] = []
	for rec in book.bound_worlds():
		var body := rec.engine_binding
		if not is_instance_valid(body) or body.is_queued_for_deletion():
			continue
		if body is Pool or body == runner._bindings.get("caster_node"):
			if body is CollisionObject3D:
				pool_rids.append((body as CollisionObject3D).get_rid())
		if provenance_mode != "advected_gather" or not (body is Pool):
			continue
		if bool(rec.components.get("water_cell", {}).get("partitioned_section", false)):
			continue
		var pool := body as Pool
		if pool.total_liquid_mg() <= 0:
			continue
		var d := INF
		for org in search_origins:
			d = minf(d, ThermalOps._receiver_distance(rec, pool, org))
		if d <= search_r:
			sources.append({"id": rec.world_id, "dist": d})
	sources.sort_custom(func(a: Dictionary, b: Dictionary): return a.dist < b.dist if a.dist != b.dist else a.id < b.id)
	for item: Dictionary in sources:
		source_ids.append(String(item.id))
	if provenance_mode == "advected_gather" and source_ids.is_empty():
		emit(id, id, "dry_phase", "material", where, {"reason": "no_connected_water"}, {"mass_mg": 0})
		runner.publish_readout("contact_settlement", {"step_id": node.id, "process": node.id,
			"position": where, "normal": Vector3.UP, "actor_hit": false, "medium": medium,
			"event": "dry_phase", "impulse_Ns": 0.0})
		return "empty_selection"

	var world := host()
	var spawn_ref := where
	var aim_goal: Variant = job.aim if job.aim is Vector3 else runner._bindings.get("aim_ground")
	var aim_fwd := heading(spawn_ref, aim_goal)
	var source_pool: Pool
	if provenance_mode == "advected_gather":
		source_pool = book.world(source_ids[0]).engine_binding as Pool
	if is_airborne:
		var offset := aim_fwd.slide(Vector3.UP).normalized() * 0.55
		if source_pool:
			# Form borrowed material on the source-facing side of the same
			# casting pocket. Aim still governs the carrier's flight axis.
			var intake := source_pool.nearest_liquid_surface_point(where)
			offset = (intake - where).slide(Vector3.UP).limit_length(0.55)
		spawn_ref += offset
	var ground_pos := spawn_ref
	var ground_hit := {}
	if world.is_inside_tree() and world.get_world_3d() != null:
		var start_height := 1.2 if is_airborne else 0.08
		var ray := PhysicsRayQueryParameters3D.create(spawn_ref + Vector3.UP * start_height, spawn_ref + Vector3.DOWN * 3.0)
		ray.exclude = pool_rids
		ground_hit = world.get_world_3d().direct_space_state.intersect_ray(ray)
		if not ground_hit.is_empty() and ground_hit.position is Vector3:
			ground_pos = ground_hit.position

	var awaits_fracture: bool = node.routes.any(func(edge):
		return edge.event == "contact" and op.target in edge.handoff)
	var has_body_output := false
	for out_spec: Dictionary in rule.outputs.values():
		if out_spec.get("type") == "BodySet" and not awaits_fracture:
			has_body_output = true
			break

	var proxy := Rigid.new()
	proxy.receipts = queue
	proxy.name = "%sSolid_%d" % [medium.capitalize(), _serial]
	_serial += 1
	world.add_child(proxy)
	if is_airborne:
		proxy.global_position = Vector3(spawn_ref.x, maxf(spawn_ref.y, ground_pos.y + 1.05), spawn_ref.z)
		var flight_dir := heading(proxy.global_position, aim_goal)
		proxy.global_basis = orientation(flight_dir)
	else:
		proxy.global_position = ground_pos
		var caster_org: Variant = runner._bindings.get("caster_origin")
		var flat_fwd := ((ground_pos - Vector3(caster_org)) if caster_org is Vector3 else aim_fwd).slide(Vector3.UP).normalized()
		if not flat_fwd.is_zero_approx():
			proxy.global_basis = orientation(flat_fwd)

	var profile := Registry.profile(medium)
	var aero_ctx := (world as Hall).sample_aerodynamic_context(proxy.global_position, maxf(radius, 1.5)) if world is Hall else {}
	var phi := Snow.phase_porosity(op, op.get("scope", {}), aero_ctx) if medium == "ice" else 0.0
	var density := Snow.density(phi) if phi > 0.0 else float(profile.density_mg_m3)
	var target_mg := maxi(1, roundi(density * SOLID_SELECTION_FILL * pow(extent, 3.0)))
	var draw_budget_mg := target_mg
	var available := target_mg
	if provenance_mode == "advected_gather":
		available = 0
		for source_id in source_ids:
			available += (book.world(source_id).engine_binding as Pool).total_liquid_mg()
		target_mg = mini(target_mg, available)
	var diameter := pow(float(target_mg) / (density * aspect), 1.0 / 3.0)
	var max_len := diameter * aspect
	var cross := Vector2.ONE * diameter
	proxy.fracture_capacity_N = clampf(cross.x * cross.y * float(profile.strength_factor_N_m2), 95.0, 900.0)
	var solid_id := "%s/%s_solid" % [id, medium]
	while book.world(solid_id):
		_serial += 1
		solid_id = "%s/%s_solid_%d" % [id, medium, _serial]
	var gather: Gather
	var surge_direction := aim_fwd
	var flow_helper: Object
	if provenance_mode == "advected_gather":
		var caster := runner._bindings.get("caster_node") as CollisionObject3D
		var source_pt := source_pool.nearest_liquid_surface_point(proxy.global_position)
		var footing := RID()
		if not ground_hit.is_empty() and ground_hit.normal.dot(Vector3.UP) > 0.95 \
				and source_pt.y < ground_pos.y - 0.18:
			# The receiving slab can extend beneath a shallow source. It is the
			# landing surface rather than a wall on the path.
			footing = ground_hit.rid
		gather = Gather.new()
		if not gather.configure(source_pool, proxy.global_position, solid_id, caster, proxy, footing):
			dispose(proxy)
			return "solidify_capability_gap"
		var fallback_pools: Array[Pool] = []
		for i in range(1, source_ids.size()):
			var alt_rec := book.world(source_ids[i])
			if alt_rec and alt_rec.engine_binding is Pool:
				fallback_pools.append(alt_rec.engine_binding as Pool)
		gather.set_fallback_pools(fallback_pools)
		if not ground_hit.is_empty() and ground_hit.collider is StaticBody3D:
			gather.landing_surface = book.record_for_body(ground_hit.collider)
		if gather.path_blocked:
			gather.try_advance_fallback_source()
		if gather.path_blocked:
			gather.publish_step(runner.readout_bus, {"step_id": node.id, "process": node.id,
				"cast_id": runner._cast, "phenomenon_id": runner._phenomenon_id,
				"phenomenon_generation": runner._phenomenon_generation})
			dispose(proxy)
			return "blocked_water_path"
		if gather.source_point.distance_to(gather.target_point) > Gather.DIRECT_M:
			var surge := (gather.target_point - gather.source_point).slide(Vector3.UP)
			if not surge.is_zero_approx():
				surge_direction = surge.normalized()
		flow_helper = gather.flow_helper
		source_ids.push_front(gather.transit_id)
	var cfg := {
		"provenance_mode": provenance_mode,
		"anchor_mode": anchor_mode,
		"unfreeze_during_establishment": has_body_output,
		"growth_axis_local": growth_axis,
		"root_supported": not ground_hit.is_empty() and (ground_hit.normal as Vector3).dot(Vector3.UP) > 0.0,
		"porosity_air": phi,
		"cross_section_m": cross,
		"max_length_m": max_len,
		"mass_limit_mg": target_mg,
		"source_ids": source_ids,
		"creation_account_id": runner._mana_id if provenance_mode == "arcane_creation" else "",
		"micro_per_mg": 2,
		"flow_helper": flow_helper,
		"surge_direction": surge_direction,
	}
	if not proxy.begin_continuous_establishment(book, solid_id, "admitted_solidify", medium, cfg):
		dispose(proxy)
		return "solidify_capability_gap"
	var readout_meta := {
		"step_id": node.id,
		"process": node.id,
		"cast_id": runner._cast,
		"phenomenon_id": runner._phenomenon_id,
		"phenomenon_generation": runner._phenomenon_generation,
		"surge_direction": surge_direction,
		"landing_point": ground_pos,
		"target_medium": medium,
		"porosity_air": phi,
	}
	var seed_mg := roundi(float(target_mg) * 0.12)
	if gather:
		gather.advance_step(seed_mg, 0.0)
		gather.publish_step(runner.readout_bus, readout_meta)
		seed_mg = gather.ready_mg()
	proxy.step_continuous_establishment(seed_mg, "enter", runner.readout_bus, readout_meta)
	if proxy.established_mass_mg() <= 0 and (not gather or gather.in_flight_mg == 0):
		_flush_gather({"gather": gather, "readout_meta": readout_meta})
		proxy.finish_continuous_establishment(true, Vector3.ZERO, runner.readout_bus, readout_meta)
		dispose(proxy)
		return "empty_selection"
	if has_body_output:
		var pin := book.world_address(solid_id)
		if pin.is_empty():
			_flush_gather({"gather": gather, "readout_meta": readout_meta})
			proxy.finish_continuous_establishment(true, Vector3.ZERO, runner.readout_bus, readout_meta)
			dispose(proxy)
			return "solidify_capability_gap"
		var issued := book.transfer_control({solid_id: {}}, runner._actor, runner._holder(rule))
		if issued.is_empty():
			_flush_gather({"gather": gather, "readout_meta": readout_meta})
			proxy.finish_continuous_establishment(true, Vector3.ZERO, runner.readout_bus, readout_meta)
			dispose(proxy)
			return "control_required"
		rule.tickets.merge(issued, true)
		rule.selected = {
			"type": "BodySet",
			"bodies": [pin],
			"tickets": rule.tickets.duplicate(true),
			"position": proxy.global_position,
		}
	var provider := {
		"kind": "solidify",
		"awaits_fracture": awaits_fracture,
		"proxy": proxy,
		"target_mg": target_mg,
		"draw_budget_mg": draw_budget_mg,
		# Contact relays retain a separate materialized guard window after the draw.
		"duration": maxf(0.25, minf(float(node.duration), GUARD_GROWTH_WINDOW_S) if gather and awaits_fracture else float(node.duration)),
		"gather": gather,
		"readout_meta": readout_meta,
	}
	node.providers[provider_key(op)] = provider
	if awaits_fracture:
		var witness := _wake_fracture.bind(node, provider_key(op))
		provider.fracture_witness = witness
		proxy.fracture_committed.connect(witness, CONNECT_ONE_SHOT)
	return ""


func _solidify_stream(node: Dictionary, rule: Dictionary, op: Dictionary, id: String,
		stream: Gather, where: Vector3, radius: float) -> String:
	var world := host()
	var local_air := (world as Hall).sample_aerodynamic_context(where, radius) if world is Hall else {}
	var phi := Snow.phase_porosity(op, op.get("scope", {}), local_air)
	var budget_mg := roundi(float(runner._units.phase_mass) * runner._scale * 15_000_000.0)
	var thermal := book.open_account(id + "/thermal", "thermal_J", budget_mg * Gather.FUSION_UJ_PER_MG)
	if not thermal or thermal.available_micro < stream.in_flight_mg * Gather.FUSION_UJ_PER_MG:
		return "insufficient_phase_budget"
	var meta := {"step_id": node.id, "process": node.id, "cast_id": runner._cast,
		"phenomenon_id": runner._phenomenon_id, "phenomenon_generation": runner._phenomenon_generation}
	var proxy := stream.freeze_in_flight_to_rigid(world, thermal, id, where, radius, phi, runner.readout_bus, meta, queue)
	if not proxy:
		return "empty_selection"
	var waits_for_contact: bool = node.routes.any(func(edge): return edge.event == "contact" and op.target in edge.handoff)
	var provider := {"kind": "solidify", "awaits_fracture": waits_for_contact,
		"proxy": proxy, "gather": null, "readout_meta": meta}
	node.providers[provider_key(op)] = provider
	if waits_for_contact:
		var witness := _wake_fracture.bind(node, provider_key(op))
		provider.fracture_witness = witness
		proxy.fracture_committed.connect(witness, CONNECT_ONE_SHOT)
	else:
		for spec: Dictionary in rule.outputs.values():
			if spec.get("type") != "BodySet":
				continue
			var world_id: String = proxy.record.world_id
			var pin := book.world_address(world_id)
			var issued := book.transfer_control({world_id: {}}, runner._actor, runner._holder(rule))
			if pin.is_empty() or issued.is_empty():
				return "control_required"
			rule.tickets.merge(issued, true)
			rule.selected = {"type": "BodySet", "bodies": [pin], "tickets": rule.tickets.duplicate(true),
				"position": proxy.global_position}
			break
	return ""


func optical(node: Dictionary, job: Dictionary, where: Vector3, radius: float, id: String) -> String:
	var op: Dictionary = job.op
	if node.providers.has(provider_key(op)):
		return ""
	var world := host()
	if not world.get("optical") is Dictionary:
		world = runner
	var layer := Optical.new()
	var attenuation: float = float(runner._units.transmission) if op.ability == "attenuate" else 1.0
	var level: float = float(runner._units.light_level) * runner._scale if op.ability == "illuminate" else 0.0
	layer.configure_world(world, {"speed_m_s": 0.01, "width_m": radius * 2.0,
		"light_level": level, "transmission": attenuation}, radius)
	layer.attach(Transform3D(orientation(heading(where, job.aim)), where))
	if not layer.begin(id, queue):
		return "optical_capability_gap"
	node.providers[provider_key(op)] = {"kind": "optical", "layer": layer}
	return ""


func conduct(node: Dictionary, rule: Dictionary, job: Dictionary, where: Vector3, radius: float, id: String) -> void:
	var op: Dictionary = job.op
	if node.providers.has(provider_key(op)):
		return
	node.providers[provider_key(op)] = {"kind": "pulse"}
	var channel := "electric" if op.ability == "conduct" else "info"
	var world := host()
	var propagation: Dictionary = op.get("propagation", {})
	var geometry: Dictionary = op.subject.get("spatial", {}).get("geometry", {})
	var range_m := minf(float(propagation.get("reach_m", radius)), radius)
	var eligible := {}
	var origin := ""
	var nearest := INF
	for record in book.bound_worlds():
		var body := record.engine_binding
		var distance := where.distance_to(body.global_position)
		if distance <= range_m and _allows(body, rule):
			eligible[record.world_id] = true
			if distance < nearest or (distance == nearest and record.world_id < origin):
				origin = record.world_id
				nearest = distance
	var reached: Dictionary = {}
	if world.has_method("network") and not origin.is_empty():
		reached = world.network(origin, propagation.get("via", channel), eligible, range_m,
			mini(int(propagation.get("hops", 1)), int(runner._limits.hops)),
			{"edges": int(geometry.get("edges", 1)), "nodes": int(geometry.get("nodes", 1))}, true)
	if reached.is_empty():
		emit(id, id, op.ability, channel, where, {"reason": "no_live_path"}, {"delivered": false})
		return
	var receivers := reached.keys()
	receivers.sort()
	var nodes_pos := {}
	var charge := roundi(float(runner._units.charge_per_pulse) * runner._scale * MICRO) if channel == "electric" else 0
	var account := book.open_account(id + "/pulse", "electric", charge) if charge > 0 else null
	for i in receivers.size():
		var receiver: String = receivers[i]
		var record := book.world(receiver)
		if record and is_instance_valid(record.engine_binding):
			nodes_pos[receiver] = record.engine_binding.global_position
		var changes := {"delivered": true}
		if account:
			@warning_ignore("integer_division")
			var share := account.available_micro / (receivers.size() - i)
			if share > 0 and account.spend(id + "/" + receiver, "electric", share):
				changes.charge_micro = share
		emit(id, receiver, op.ability, channel, where, {"distance_m": reached[receiver]}, changes,
			account.account_id if account else runner._mana_id)
	runner.publish_readout("conduction_pulse", {"step_id": node.id, "process": node.id,
		"nodes": nodes_pos, "route": receivers, "payload": {"channel": channel}})


func watch_contacts(node: Dictionary, pins: Array) -> void:
	var observers: Dictionary = node.get_or_add("contact_observers", {})
	for pin in pins:
		if observers.has(pin.key):
			continue
		var body := book.live_body(pin) as RigidBody3D
		if body:
			observers[pin.key] = {"instance": body.get_instance_id(), "touching": {}}
			var watch: Dictionary = body.get_meta(CONTACT_WATCH, {"count": 0, "reported": body.max_contacts_reported, "monitor": body.contact_monitor})
			watch.count += 1
			body.set_meta(CONTACT_WATCH, watch)
			body.contact_monitor = true
			body.max_contacts_reported = maxi(8, body.max_contacts_reported)


func sample_contacts(node: Dictionary, pins: Array, dt: float) -> void:
	watch_contacts(node, pins)
	for observer in node.get("contact_observers", {}).values():
		var body := instance_from_id(observer.instance) as RigidBody3D
		if not body:
			continue
		var state := PhysicsServer3D.body_get_direct_state(body.get_rid())
		if not state:
			continue
		var contacts := {}
		for i in state.get_contact_count():
			var target := state.get_contact_collider_object(i) as PhysicsBody3D
			if not is_instance_valid(target):
				continue
			var receiver := ChannelReceipt.body_id(target)
			if contacts.has(receiver):
				continue
			contacts[receiver] = true
			if observer.touching.has(receiver):
				continue
			var impulse := -state.get_contact_impulse(i)
			var normal := state.get_contact_local_normal(i)
			var radius := Pressure.contact_radius(book, body, state.get_contact_local_shape(i), normal)
			var source: String = runner._cast + "/" + node.id
			_serial += 1
			Contact.settle(book, queue, target, impulse, state.get_contact_collider_position(i), radius,
				source, str(_serial), "puncture", true, dt)
		observer.touching = contacts


func propagating(node: Dictionary) -> bool:
	return node.providers.values().any(func(provider):
		return provider.kind in ["front", "pulse"] or (provider.kind == "projection" and not provider.delayed.is_empty()))


func advance(node: Dictionary, dt: float) -> bool:
	var finished := false
	for provider in node.providers.values():
		match provider.kind:
			"front":
				var front: Front = provider.front
				finished = not front.advance_sections(dt).is_empty()
				node.impact = front.last_contact if front.last_contact is Vector3 else front.pose.origin
				if runner.has_readout():
					var w_vec: Vector3 = -front.pose.basis.z * 1.35
					var h_world := host()
					if h_world is Hall:
						(h_world as Hall).register_aero_field("front/" + node.id, front.pose.origin, maxf(front.distance, 1.8), -front.pose.basis.z * 6.5, 0.0, 0.35, 0.45)
					runner.publish_readout("realized_extent", {"process": node.id, "position": front.pose.origin,
						"distance_m": front.distance, "sections": front.segment_states(), "pose": front.pose,
						"arc_mix": front.arc_mix, "wind": w_vec})
			"pulse":
				finished = true
			"projection":
				_advance_projection(node, provider, dt)
				if node.state == "aborted":
					return false
			"support":
				var data := {"process": node.id, "load_ratio": provider.node.load_ratio}
				if provider.node is Pressure:
					data.max_pressure_ratio = provider.node.max_pressure_ratio
				runner.publish_readout("support_pressure", data)
			"solidify":
				finished = _advance_solidify(provider, dt) or finished
	return finished


func _advance_solidify(provider: Dictionary, dt: float) -> bool:
	var proxy := provider.proxy as Rigid if is_instance_valid(provider.get("proxy")) else null
	if not is_instance_valid(proxy) or not proxy._establishment.get("active", false):
		_flush_gather(provider)
		return not provider.awaits_fracture
	var gather: Gather = provider.gather
	var meta: Dictionary = provider.readout_meta
	var phase_meta := meta.duplicate()
	phase_meta.phase_dt_s = dt
	var slice_mg := roundi(float(provider.draw_budget_mg) * dt / float(provider.duration))
	var drained := false
	if gather:
		var available := maxi(0, int(provider.target_mg) - gather.total_drawn_mg)
		gather.advance_step(mini(slice_mg, available), dt)
		slice_mg = gather.ready_mg()
		drained = gather.in_flight_mg == 0 and (gather.source_exhausted() or gather.path_blocked or available == 0)
	var snap := proxy.step_continuous_establishment(slice_mg, "step", runner.readout_bus, phase_meta)
	if gather:
		phase_meta.latent_flux_w = float(snap.get("latent_flux_w", 0.0))
		gather.publish_step(runner.readout_bus, phase_meta)
	if drained or bool(snap.get("source_exhausted", false)) or bool(snap.get("headroom_blocked", false)) \
			or int(snap.get("mass_mg", 0)) >= int(provider.target_mg):
		_flush_gather(provider)
		_finish_solid(proxy, meta)
		return not provider.awaits_fracture
	return false


func _flush_gather(provider: Dictionary) -> void:
	var gather: Gather = provider.get("gather")
	if gather and runner:
		gather.flush_on_abort(book, queue, runner.readout_bus, provider.readout_meta)


func _finish_solid(proxy: Rigid, meta: Dictionary) -> void:
	proxy.finish_continuous_establishment(false, Vector3.ZERO, runner.readout_bus if is_instance_valid(runner) else null, meta)


func cleanup(node: Dictionary) -> void:
	for observer in node.get("contact_observers", {}).values():
		var body := instance_from_id(observer.instance) as RigidBody3D
		if body and body.has_meta(CONTACT_WATCH):
			var watch: Dictionary = body.get_meta(CONTACT_WATCH)
			watch.count -= 1
			if watch.count == 0:
				body.max_contacts_reported = watch.reported
				body.contact_monitor = bool(watch.get("monitor", false))
				body.remove_meta(CONTACT_WATCH)
	node.erase("contact_observers")
	for provider in node.providers.values():
		release_provider(provider)
	node.providers.clear()


func release_provider(provider: Dictionary) -> void:
	match provider.kind:
		"front": provider.front.release()
		"optical": provider.layer.release()
		"thermal":
			var budget: Ledger.AccountRecord = provider.account
			if budget and budget.available_micro > 0:
				budget.spend(budget.account_id + "/close", "thermal_J", budget.available_micro)
		"gravity":
			var gravity: Node3D = provider.node
			if gravity is Compression:
				var outcome: Dictionary = gravity.release()
				var executor = runner
				if executor:
					executor.last_compression_release = outcome
					if outcome.get("mass_mg", 0) > 0 and executor.has_readout():
						var process_id: String = provider.get("process_id", "")
						executor.publish_readout("stored_release", {"step_id": process_id, "process": process_id,
							"mode": String(outcome.get("phase", "accounted")), "kinetic_J": 0.0,
							"thermal_J": float(outcome.get("heat_micro_J", 0)) / MICRO,
							"curvature_J": float(outcome.get("shock_micro_J", 0)) / MICRO,
							"radius_m": maxf(0.35, float(provider.get("last_radius_m", 0.5))),
							"position": provider.get("center", Vector3.ZERO)})
			else:
				gravity.release()
			dispose(gravity)
		"support":
			if provider.has("relation_pin"):
				book.retire_handle(provider.relation_pin, runner._cast + "/supplier")
			if provider.has("grant"):
				provider.grant.sever_relation("cast_released")
				dispose(provider.grant)
			dispose(provider.node)
		"projection":
			for entry in provider.entries:
				entry.grant.sever_relation("cast_released")
				dispose(entry.guide)
				dispose(entry.grant)
		"solidify":
			_flush_gather(provider)
			var proxy := provider.proxy as Rigid if is_instance_valid(provider.get("proxy")) else null
			var witness: Callable = provider.get("fracture_witness", Callable())
			if is_instance_valid(proxy) and witness.is_valid() and proxy.fracture_committed.is_connected(witness):
				proxy.fracture_committed.disconnect(witness)
			provider.erase("fracture_witness")
			if is_instance_valid(proxy) and bool(proxy._establishment.get("active", false)):
				_finish_solid(proxy, provider.readout_meta)
			if is_instance_valid(proxy) and proxy._establishment.get("established_mass_mg", -1) == 0:
				dispose(proxy)


func dispose(node: Node) -> void:
	if is_instance_valid(node) and not node.is_queued_for_deletion():
		node.set_physics_process(false)
		node.queue_free()


func emit(source: String, receiver: String, ability: String, channel: String, point: Vector3,
		facts: Dictionary, changes: Dictionary, account := "") -> void:
	_serial += 1
	var receipt := ChannelReceipt.committed(source + "/operation/" + str(_serial), source, receiver,
		ability, channel, {"position": point}, facts, changes)
	if not account.is_empty():
		receipt.account_refs.append(account)
	queue.enqueue(receipt)


static func orientation(forward: Vector3) -> Basis:
	return Basis.looking_at(forward, Vector3.RIGHT if absf(forward.dot(Vector3.UP)) > 0.99 else Vector3.UP)
