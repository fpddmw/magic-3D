extends RefCounted
## Dispatch a measured contact through the registered world's physical ports.
const Ledger = preload("res://world_law/world_ledger.gd")


## Inputs already delivered to a free body. The next manifold reports the
## interval that just ended. Keep that interval across the order in which
## visitors and supports are observed. This record never drives a body.
const EXTERNAL := &"_world_loads"


static func record_input(body: RigidBody3D, linear: Vector3, angular: Vector3, pulse: bool) -> void:
	if linear.is_zero_approx() and angular.is_zero_approx(): return
	var tick := Engine.get_physics_frames()
	var history: Dictionary = body.get_meta(EXTERNAL,{})
	if not history.has(tick):
		# Store two actual inputs only. A paused inspection can skip ticks.
		if history.size()>=2: history.erase(history.keys().front())
		history[tick] = {"body":body.get_instance_id(),"linear":Vector3.ZERO,"angular":Vector3.ZERO,"pulse":Vector3.ZERO}
	var applied: Dictionary = history[tick]
	if pulse: applied.pulse += linear
	else:
		applied.linear += linear
		applied.angular += angular
	body.set_meta(EXTERNAL,history)


static func input_at(body: RigidBody3D, tick: int) -> Dictionary:
	var applied: Dictionary = body.get_meta(EXTERNAL,{}).get(tick,{})
	return applied if applied.get("body")==body.get_instance_id() else {}


static func drive(body: RigidBody3D, linear: Vector3, angular: Vector3, pulse: bool) -> void:
	if not linear.is_zero_approx(): body.apply_central_impulse(linear)
	if not angular.is_zero_approx(): body.apply_torque_impulse(angular)
	record_input(body,linear,angular,pulse)


## One oriented sample, expressed on the receiving surface. Either body's
## contact buffer can witness the same constraint. Jolt reports world
## coordinates even for the fields named "local". Outward normals point
## towards the visitor, impulses towards the receiver.
static func sample(state: PhysicsDirectBodyState3D, i: int, reverse := false) -> Dictionary:
	var n := state.get_contact_local_normal(i).normalized()
	var relative := state.get_contact_local_velocity_at_position(i)-state.get_contact_collider_velocity_at_position(i)
	var j := state.get_contact_impulse(i)
	if j.dot(n)<0.: j = -j
	return {
		"at":state.get_contact_collider_position(i) if reverse else state.get_contact_local_position(i),
		"normal":n if reverse else -n,
		"relative_velocity":relative if reverse else -relative,
		"measured":-j if reverse else j,
		"section_shape":state.get_contact_collider_shape(i) if reverse else state.get_contact_local_shape(i),
		"shape":state.get_contact_local_shape(i) if reverse else state.get_contact_collider_shape(i),
		"source":&"manifold",
	}


## Local solver estimates on adjacent convex shapes can each include
## much of the same collision. Bound a single-sided set by the receiver
## impulse inferred from the visitor's momentum. Keep measured values
## intact and never cancel opposing reactions against their resultant.
static func bound_estimates(hits: Array, exchange: Vector3) -> void:
	var total := Vector3.ZERO
	for hit: Dictionary in hits: total += hit.measured
	if total.is_zero_approx(): return
	for hit: Dictionary in hits:
		# An unloaded neighbouring face cannot oppose the resultant.
		if not hit.measured.is_zero_approx() and total.dot(hit.normal)>=0.: return
	var fraction := clampf(total.dot(exchange)/total.length_squared(),0.,1.)
	for hit: Dictionary in hits: hit.estimate = hit.measured*fraction


## Distribute one result over real lever arms. Minimise pressure variation
## subject to a unit total and a centre of pressure under the load. Remove
## tensile points and re-solve. The small diagonal also handles a line of
## contacts or a single point without inventing a second support.
static func shares(sites: Array, centre: Vector3, axis: Vector3) -> PackedFloat64Array:
	var weights := PackedFloat64Array()
	weights.resize(sites.size())
	if sites.is_empty(): return weights
	if sites.size()==1:
		weights[0] = 1.
		return weights
	var u := axis.cross(Vector3.UP if absf(axis.y)<.9 else Vector3.RIGHT).normalized()
	var v := axis.cross(u)
	var arms := PackedVector2Array()
	var active := PackedInt32Array()
	for i in sites.size():
		var r: Vector3 = sites[i].at-centre
		arms.append(Vector2(u.dot(r),v.dot(r)))
		active.append(i)
	while not active.is_empty():
		var mean := Vector2.ZERO
		for i in active: mean += arms[i]
		mean /= active.size()
		var xx := 0.
		var xy := 0.
		var yy := 0.
		for i in active:
			var a := arms[i]-mean
			xx += a.x*a.x
			xy += a.x*a.y
			yy += a.y*a.y
		var eps := maxf(1.e-9,(xx+yy)*1.e-5)
		xx += eps
		yy += eps
		var det := xx*yy-xy*xy
		var x := (yy*mean.x-xy*mean.y)/det
		var y := (xx*mean.y-xy*mean.x)/det
		var least := 0.
		var remove := -1
		var sum := 0.
		for k in active.size():
			var i := active[k]
			var offset := arms[i]-mean
			weights[i] = 1./active.size()-offset.x*x-offset.y*y
			sum += weights[i]
			if weights[i]<least:
				least = weights[i]
				remove = k
		if remove<0:
			for i in active: weights[i] /= sum
			break
		weights[active[remove]] = 0.
		active.remove_at(remove)
	return weights


static func settle(book: Ledger, queue: ChannelReceipt.TickQueue, body: PhysicsBody3D,
		impulse: Vector3, point: Vector3, radius: float, source: String, serial: String,
		mode := "puncture", engine_settled := false, dt := 0.0) -> bool:
	if not is_instance_valid(body) or not impulse.is_finite() or impulse.is_zero_approx():
		return false
	var record := book.record_for_body(body)
	var id := record.world_id if record else ChannelReceipt.body_id(body)
	var binding: Node3D
	if record and is_instance_valid(record.engine_binding):
		var candidate := record.engine_binding
		if candidate == body or candidate.is_ancestor_of(body):
			binding = candidate
		elif body.is_ancestor_of(candidate):
			binding = candidate
		if binding == body and not binding.has_method("apply_structural_load") and not binding.has_method("apply_world_impulse"):
			var parent := body.get_parent()
			if parent is Node3D and parent.has_method("apply_structural_load"):
				binding = parent
	var changes := {}
	var can_fracture := not binding is RigidBody3D or (binding as RigidBody3D).freeze
	if is_instance_valid(binding) and can_fracture and binding.has_method("apply_structural_load"):
		var step := dt if dt > 0.0 else 1.0 / Engine.physics_ticks_per_second
		var result: Variant = binding.apply_structural_load(impulse / step, mode, radius, source, point)
		changes = {"structural_load_N": impulse / step, "result": result}
	elif is_instance_valid(binding) and binding.has_method("apply_world_impulse"):
		# Jolt has already moved a contacted rigid body. The gameplay port
		# still receives its measured load for poise and contact response.
		var drive := Vector3.ZERO if engine_settled and body is RigidBody3D else impulse
		binding.apply_world_impulse(drive, point, impulse.length())
		changes = {"applied_impulse_Ns": drive, "contact_impulse_Ns": impulse}
	elif not engine_settled and body is RigidBody3D and not body.freeze:
		body.apply_impulse(impulse, point - body.global_position)
		return true
	if changes.is_empty():
		return false
	if queue:
		queue.enqueue(ChannelReceipt.committed(source + "/contact/" + serial, source, id,
			"world_contact", "mechanical", {"position": point, "contact_radius_m": radius},
			{"engine_settled": engine_settled, "mode": mode}, changes))
	return true
