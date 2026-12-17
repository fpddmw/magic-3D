extends RefCounted
## Calibrated gameplay load in speed-equivalent units. The manifold impulse is an
## estimate, particularly in multi-body contacts. Never use it as a second drive.
const GRADE_FACTORS := [.65, 1., 1.35]
const Ledger = preload("res://world_law/world_ledger.gd")
const Pressure = preload("res://world_law/capabilities/contact_puncture_support.gd")
const MediumRegistry = preload("res://world_law/capabilities/medium_physics_registry.gd")


static func observe(state: PhysicsDirectBodyState3D, index: int, own_grade: int,
		other_grade: int, threshold: float) -> Dictionary:
	var normal := state.get_contact_local_normal(index).normalized()
	var incoming := state.get_contact_local_velocity_at_position(index)
	var other := state.get_contact_collider_velocity_at_position(index)
	var v_n := maxf(0., -(incoming - other).dot(normal))
	var estimate := absf(state.get_contact_impulse(index).dot(normal))
	var stress := -state.get_contact_impulse(index).normalized()
	if stress.is_zero_approx():
		stress = -normal
	var stiffness := sqrt(float(GRADE_FACTORS[own_grade]) * float(GRADE_FACTORS[other_grade]))
	var load_score := stiffness * (.8 * v_n + .2 * minf(2. * v_n, estimate * state.inverse_mass))
	var point := state.get_contact_local_position(index)
	var arm := point - state.transform.origin - state.center_of_mass
	var outgoing := state.linear_velocity + state.angular_velocity.cross(arm)
	var other_outgoing := other
	if state.get_contact_collider_object(index) is RigidBody3D:
		var other_state := PhysicsServer3D.body_get_direct_state(state.get_contact_collider(index))
		if other_state:
			other_outgoing = other_state.get_velocity_at_local_position(
				state.get_contact_collider_position(index) - other_state.transform.origin)
	return {"tangent_m_s": (incoming - other).slide(normal).length(), "position": point, "normal": normal, "v_n": v_n, "estimated_normal_impulse_Ns": estimate,
		"stress_axis": stress, "incident_velocity": incoming, "shape_index": state.get_contact_local_shape(index),
		"other_shape_index": state.get_contact_collider_shape(index),
		"stiffness_grades": [own_grade, other_grade], "load_score": load_score, "threshold": threshold,
		"velocity_changed": incoming.distance_to(outgoing) > .01,
		"deflected": v_n > .05 and (outgoing - other_outgoing).dot(normal) > .05,
		"failed": load_score >= threshold}


static func puncture_limit(medium: String) -> float:
	return float(MediumRegistry.profile(medium).puncture_limit_Pa)


## A frozen rigid body is reported as static by Jolt. Consume the manifold
## once, and keep measuring previously observed sleeping loads separately.
static func bearing_contacts(body: RigidBody3D, book: Ledger, last: Dictionary, maximum: int,
		bearing_only := true) -> Dictionary:
	var state := PhysicsServer3D.body_get_direct_state(body.get_rid())
	if not state:
		return {}
	var up := body.global_basis.y.normalized()
	var contacts := {}
	var count := state.get_contact_count()
	for i in count:
		var load := state.get_contact_collider_object(i) as RigidBody3D
		var normal := -state.get_contact_local_normal(i).normalized()
		if not load or load.freeze or (bearing_only and normal.dot(up) <= 0.5):
			continue
		var id := load.get_instance_id()
		var point := state.get_contact_local_position(i)
		var shape := state.get_contact_collider_shape(i)
		var speed := maxf(0.0, -state.get_contact_collider_velocity_at_position(i).dot(normal))
		var impulse_vector := state.get_contact_impulse(i)
		var impulse := absf(impulse_vector.dot(normal))
		var site := _bearing_site(book, load, shape, point, normal, maxf(impulse, load.mass * speed))
		var axis := impulse_vector.normalized()
		if not axis.is_zero_approx():
			site.stress_axis = axis if axis.dot(normal) <= 0.0 else -axis
		site.section_shape = state.get_contact_local_shape(i)
		site.estimated_normal_impulse_Ns = impulse
		site.v_n = speed
		site.tangent_m_s = state.get_contact_collider_velocity_at_position(i).slide(normal).length()
		if not contacts.has(id) or site.pressure_Pa > contacts[id].pressure_Pa:
			contacts[id] = site
	if count:
		PhysicsServer3D.body_set_max_contacts_reported(body.get_rid(), 0)
		PhysicsServer3D.body_set_max_contacts_reported(body.get_rid(), maximum)
	if last.is_empty():
		return contacts
	var witness := KinematicCollision3D.new()
	for id: int in last:
		if contacts.has(id):
			continue
		var load := instance_from_id(id) as RigidBody3D
		if not load or not load.sleeping or load.freeze or not load.is_inside_tree():
			continue
		# A general section's inertia axes need not include world up.
		var support_up := up if bearing_only else -load.get_gravity().normalized()
		if load.test_move(load.global_transform, -support_up * 0.005, witness, 0.001, true, 4):
			for i in witness.get_collision_count():
				if witness.get_collider(i) == body and witness.get_normal(i).dot(support_up) > 0.5:
					contacts[id] = _bearing_site(book, load, last[id].shape, witness.get_position(i), witness.get_normal(i), 0.0)
					contacts[id].section_shape = witness.get_collider_shape_index(i)
					break
	return contacts


static func _bearing_site(book: Ledger, load: RigidBody3D, shape: int, point: Vector3,
		normal: Vector3, impulse: float) -> Dictionary:
	var weight := maxf(0.0, -(load.mass * load.get_gravity() + load.constant_force).dot(normal))
	var radius := Pressure.contact_radius(book, load, shape, normal)
	var force := maxf(weight, impulse * Engine.physics_ticks_per_second)
	return {"position": point, "normal": normal, "stress_axis": -normal, "shape": shape,
		"collider_id": ChannelReceipt.body_id(load), "collider_instance": load.get_instance_id(),
		"load_N": weight, "impact_force_N": force, "contact_radius_m": radius,
		"pressure_Pa": PhysicsScalesV04.contact_pressure_Pa(force, radius)}
