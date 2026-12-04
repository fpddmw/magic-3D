extends RefCounted
## Adapts admitted operations to the shared physics providers.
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
const Rigid = preload("res://world_law/proxies/rigid_proxy.gd")
const Pool = preload("res://world_law/proxies/water_pool_proxy.gd")
const Flow = preload("res://world_law/capabilities/material_flow.gd")
const Media = preload("res://art_kit/spells/medium_material_library.gd")
const Scales = preload("res://world_law/physics_scales_v0_4.gd")
const MICRO := 1_000_000.0
const CONTACT_WATCH := &"admitted_contact_watch"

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
	if not bodies.is_empty():
		runner.publish_body_custody(node.id, rule, "hover" if vertical else "active", where, job.aim)
	if not compression and not zone and vertical:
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
				emit(id, pin.key, "accelerate", "mechanical", body.global_position, {},
					{"applied_impulse_Ns": impulse}, runner._mana_id)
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
	var entries: Array[Dictionary] = []
	node.providers[provider_key(op)] = {"kind": "projection", "entries": entries, "rule": rule,
		"op": op, "locus": where}
	for pin in rule.selected.bodies:
		var body := book.live_body(pin) as RigidBody3D
		var impulse: Vector3 = heading(body.global_position, job.aim) * float(runner._units.project_impulse) * runner._scale
		body.apply_central_impulse(impulse)
		emit(id, pin.key, "project", "mechanical", body.global_position,
			{"process": node.id, "collateral": rule.collateral}, {"applied_impulse_Ns": impulse}, runner._mana_id)
		if op.scope.aim_binding == "live":
			var source: String = runner._cast + "/supplier"
			if not book.world(source):
				book.create_world(source, "admitted_cast", runner)
			var guide_id: String = id + "/" + pin.key
			var capacity := impulse.length() / .18
			var reserve := book.open_account(guide_id + "/capacity", "support_capacity", roundi(capacity * MICRO))
			var grant := Grant.new()
			var guide := Guide.new()
			var world := host()
			world.add_child(grant)
			world.add_child(guide)
			entries.append({"guide": guide, "grant": grant})
			guide.global_position = job.aim
			guide.admitted_flight = true
			if not grant.grant_capability(book, guide_id, source, pin.key, "guided_motion", capacity, reserve, 0, queue) \
					or not guide.attach(grant, impulse.length() / body.mass):
				return "guide_capability_gap"
			guide.set_physics_process(false)
	watch_contacts(node, rule.selected.bodies)
	runner.publish_body_custody(node.id, rule, "project", where, job.aim)
	return ""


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
			emit(id, site.id, "impulse_delivery", "mechanical", point, {}, {"applied_impulse_Ns": j}, runner._mana_id)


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


func solidify(node: Dictionary, _rule: Dictionary, job: Dictionary, where: Vector3, radius: float, id: String) -> String:
	var op: Dictionary = job.op
	if node.providers.has(provider_key(op)):
		return ""
	var search_r := maxf(radius * 2.5, 3.8)
	var sources: Array[Dictionary] = []
	var pool_rids: Array[RID] = []
	for rec in book.bound_worlds():
		var body := rec.engine_binding
		if not is_instance_valid(body) or body.is_queued_for_deletion() or not (body is Pool):
			continue
		if bool(rec.components.get("water_cell", {}).get("partitioned_section", false)):
			continue
		pool_rids.append((body as PhysicsBody3D).get_rid())
		var pool := body as Pool
		if pool.total_liquid_mg() <= 0:
			continue
		var d := ThermalOps._receiver_distance(rec, pool, where)
		if d <= search_r:
			sources.append({"id": rec.world_id, "dist": d})
	sources.sort_custom(func(a: Dictionary, b: Dictionary): return a.dist < b.dist if a.dist != b.dist else a.id < b.id)
	var source_ids: Array[String] = []
	for item: Dictionary in sources:
		source_ids.append(String(item.id))
	if source_ids.is_empty():
		emit(id, id, "dry_phase", "material", where, {"reason": "no_connected_water"}, {"mass_mg": 0})
		runner.publish_readout("contact_settlement", {"step_id": node.id, "process": node.id,
			"position": where, "normal": Vector3.UP, "actor_hit": false, "medium": "ice",
			"event": "dry_phase", "impulse_Ns": 0.0})
		return "empty_selection"
	var world := host()
	var ground_pos := where
	if world.is_inside_tree() and world.get_world_3d() != null:
		var ray := PhysicsRayQueryParameters3D.create(where + Vector3.UP * 1.2, where + Vector3.DOWN * 3.0)
		ray.exclude = pool_rids
		var hit := world.get_world_3d().direct_space_state.intersect_ray(ray)
		if not hit.is_empty() and hit.position is Vector3:
			ground_pos = hit.position
	var proxy := Rigid.new()
	proxy.name = "IceBarrier_%d" % _serial
	_serial += 1
	world.add_child(proxy)
	proxy.global_position = ground_pos
	proxy.fracture_capacity_N = 320.0
	var cross := Vector2(1.30, 0.30)
	var max_len := 1.10
	var target_mg := roundi(cross.x * cross.y * max_len * Rigid.default_density_mg_m3("ice"))
	var barrier_id := id + "/ice_barrier"
	while book.world(barrier_id):
		_serial += 1
		barrier_id = "%s/ice_barrier_%d" % [id, _serial]
	var cfg := {
		"provenance_mode": "advected_gather",
		"anchor_mode": "ground_rooted",
		"growth_axis_local": Vector3.UP,
		"cross_section_m": cross,
		"max_length_m": max_len,
		"source_ids": source_ids,
		"flow_helper": Flow.new(book, queue),
		"material_override": Media.Ice,
	}
	if not proxy.begin_continuous_establishment(book, barrier_id, "admitted_solidify", "ice", cfg):
		dispose(proxy)
		return "solidify_capability_gap"
	var readout_meta := {
		"step_id": node.id,
		"process": node.id,
		"cast_id": runner._cast,
		"phenomenon_id": runner._phenomenon_id,
		"phenomenon_generation": runner._phenomenon_generation,
	}
	proxy.step_continuous_establishment(roundi(float(target_mg) * 0.12), "enter", runner.readout_bus, readout_meta)
	if proxy.established_mass_mg() <= 0:
		proxy.finish_continuous_establishment(true, Vector3.ZERO, runner.readout_bus, readout_meta)
		dispose(proxy)
		return "empty_selection"
	node.providers[provider_key(op)] = {
		"kind": "solidify",
		"proxy": proxy,
		"target_mg": target_mg,
		"duration": maxf(0.25, float(node.duration)),
		"process_id": node.id,
	}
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
			var watch: Dictionary = body.get_meta(CONTACT_WATCH, {"count": 0, "reported": body.max_contacts_reported})
			watch.count += 1
			body.set_meta(CONTACT_WATCH, watch)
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
	return node.providers.values().any(func(provider): return provider.kind in ["front", "pulse"])


func advance(node: Dictionary, dt: float) -> bool:
	var finished := false
	for provider in node.providers.values():
		match provider.kind:
			"front":
				var front: Front = provider.front
				finished = not front.advance_sections(dt).is_empty()
				node.impact = front.last_contact if front.last_contact is Vector3 else front.pose.origin
				if runner.has_readout():
					runner.publish_readout("realized_extent", {"process": node.id, "position": front.pose.origin,
						"distance_m": front.distance, "sections": front.segment_states(), "pose": front.pose,
						"arc_mix": front.arc_mix, "wind": -front.pose.basis.z * 1.35})
			"pulse":
				finished = true
			"projection":
				var op: Dictionary = provider.op
				var rule: Dictionary = provider.rule
				var aim: Dictionary = runner._aim(rule, op.scope.aim_input, op.scope.aim_binding)
				if not aim.is_empty():
					for entry in provider.entries:
						entry.guide.global_position = aim.position
						entry.guide._physics_process(dt)
				var where: Vector3 = provider.locus
				runner.publish_body_custody(node.id, rule, "guide", where, aim.get("position", where))
				sample_contacts(node, rule.selected.bodies, dt)
			"support":
				var data := {"process": node.id, "load_ratio": provider.node.load_ratio}
				if provider.node is Pressure:
					data.max_pressure_ratio = provider.node.max_pressure_ratio
				runner.publish_readout("support_pressure", data)
			"solidify":
				var proxy: Rigid = provider.get("proxy")
				if is_instance_valid(proxy) and not proxy._establishment.is_empty() and bool(proxy._establishment.get("active", false)):
					var slice_mg := maxi(1, roundi(float(provider.target_mg) * (dt / maxf(0.05, float(provider.duration)))))
					var meta := {
						"step_id": node.id,
						"process": node.id,
						"cast_id": runner._cast,
						"phenomenon_id": runner._phenomenon_id,
						"phenomenon_generation": runner._phenomenon_generation,
					}
					var snap := proxy.step_continuous_establishment(slice_mg, "step", runner.readout_bus, meta)
					if bool(snap.get("source_exhausted", false)) or bool(snap.get("headroom_blocked", false)) \
							or float(snap.get("length_m", 0.0)) >= float(snap.get("max_length_m", 1.1)) - 1.0e-4:
						proxy.finish_continuous_establishment(false, Vector3.ZERO, runner.readout_bus, meta)
						finished = true
				else:
					finished = true
	return finished


func cleanup(node: Dictionary) -> void:
	for observer in node.get("contact_observers", {}).values():
		var body := instance_from_id(observer.instance) as RigidBody3D
		if body and body.has_meta(CONTACT_WATCH):
			var watch: Dictionary = body.get_meta(CONTACT_WATCH)
			watch.count -= 1
			if watch.count == 0:
				body.max_contacts_reported = watch.reported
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
			var proxy: Rigid = provider.get("proxy")
			if is_instance_valid(proxy) and not proxy._establishment.is_empty() and bool(proxy._establishment.get("active", false)):
				var meta := {
					"step_id": String(provider.get("process_id", "")),
					"process": String(provider.get("process_id", "")),
					"cast_id": runner._cast if runner else "",
					"phenomenon_id": runner._phenomenon_id if runner else "",
					"phenomenon_generation": runner._phenomenon_generation if runner else 0,
				}
				proxy.finish_continuous_establishment(false, Vector3.ZERO, runner.readout_bus if runner else null, meta)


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
