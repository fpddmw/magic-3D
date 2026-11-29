extends RefCounted
## Calibrated gameplay load in speed-equivalent units. The manifold impulse is an
## estimate, particularly in multi-body contacts. Never use it as a second drive.
const GRADE_FACTORS := [.65, 1., 1.35]


static func observe(state: PhysicsDirectBodyState3D, index: int, own_grade: int,
		other_grade: int, threshold: float) -> Dictionary:
	var normal := state.get_contact_local_normal(index).normalized()
	var incoming := state.get_contact_local_velocity_at_position(index)
	var other := state.get_contact_collider_velocity_at_position(index)
	var v_n := maxf(0., -(incoming - other).dot(normal))
	var estimate := absf(state.get_contact_impulse(index).dot(normal))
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
		"stiffness_grades": [own_grade, other_grade], "load_score": load_score, "threshold": threshold,
		"velocity_changed": incoming.distance_to(outgoing) > .01,
		"deflected": v_n > .05 and (outgoing - other_outgoing).dot(normal) > .05,
		"failed": load_score >= threshold}
