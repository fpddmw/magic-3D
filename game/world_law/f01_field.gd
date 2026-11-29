extends RefCounted

const Field = preload("res://world_law/finite_field.gd")

# Evaluate the score at the physics clock using only receiver state and field coordinates.
static func acceleration(beat: Dictionary, offset: Vector3, velocity: Vector3, t: float) -> Vector3:
	var flat := Vector3(offset.x, 0., offset.z)
	var r := flat.length()
	var radial := flat / maxf(r, .001)
	var tangent := Vector3.UP.cross(radial)
	var azimuth := atan2(radial.z, radial.x)
	match beat.profile:
		"surface_drag":
			var tremor := sin(t*38. + azimuth*3.)
			return radial*(-beat.drag + 3.*tremor) + tangent*3.*cos(t*27.+azimuth) + Vector3.UP*(5.8+4.5*tremor)
		"confinement":
			var radius := lerpf(beat.radius_m[0],beat.radius_m[1],smoothstep(0.,beat.tighten_s,t))
			var height: float = beat.height_m + .23*sin(2.*azimuth-t*1.5) + .046*sin(11.*t+3.*azimuth)
			var spin: float = beat.orbit_m_s*(1.+.13*sin(azimuth*3.+t))
			return (radial*((radius-r)*beat.radial_s2 - velocity.dot(radial)*4.2 - spin*spin/maxf(.65,r))
				+ tangent*((spin-velocity.dot(tangent))*3.6)
				+ Vector3.UP*(9.8 + (height-offset.y)*beat.lift_s2 - velocity.y*6.4))
		"radial":
			return offset.normalized()*beat.radial_m_s2 + Vector3.UP*beat.axial_m_s2
	return Vector3.ZERO


static func submit(arena, subjects: Dictionary, beat: Dictionary, center: Vector3,
		elapsed: float, dt: float, balance: Dictionary) -> Dictionary:
	var jobs := Field.collect(arena,center,subjects)
	var cost := 0.
	var reaction := Vector3.ZERO
	var work := 0.
	for job in jobs:
		var body: RigidBody3D = job.body
		var offset := body.global_position-center
		var a := acceleration(beat,offset,body.linear_velocity,elapsed).limit_length(beat.peak_m_s2)
		var impulse := a*body.mass*dt
		# A pressure front strikes above the centre of mass and transfers angular momentum.
		var arm := Vector3.UP*float(beat.get("offset_above_com_m",0.))
		var torque := arm.cross(impulse)
		var angular_work := body.angular_velocity.dot(torque) + .5*torque.dot(body.get_inverse_inertia_tensor()*torque)
		work += maxf(0.,body.linear_velocity.dot(impulse) + .5*impulse.length_squared()/body.mass + angular_work)
		cost += impulse.length()
		reaction -= impulse
		job.request = impulse
		job.torque = torque
	var scale := minf(1.,minf(balance.impulse/maxf(cost,.000001),balance.reaction/maxf(reaction.length(),.000001)))
	scale = minf(scale,balance.work/maxf(work,.000001))
	var receipts := []
	for job in jobs:
		var delivered: Vector3 = job.request*scale
		if delivered.length_squared() < 1e-18: continue
		job.body.apply_central_impulse(delivered)
		job.body.apply_torque_impulse(job.torque*scale)
		receipts.append({"key":job.key,"mass":job.body.mass,"delivered":delivered})
	balance.impulse = maxf(0.,balance.impulse-cost*scale)
	balance.reaction = maxf(0.,balance.reaction-reaction.length()*scale)
	balance.work = maxf(0.,balance.work-work*scale)
	return {"scale":scale,"receipts":receipts}
