extends RefCounted
## Sweep a convex front strip. Jolt ignores motion in a rest query.
const SKIN := .012


static func strip(exclude: Array[RID]) -> PhysicsShapeQueryParameters3D:
	var query := PhysicsShapeQueryParameters3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = SKIN
	query.shape = capsule
	query.margin = .0005
	query.exclude = exclude
	return query


static func chord(query: PhysicsShapeQueryParameters3D, a: Vector3, b: Vector3) -> Transform3D:
	var axis := b - a
	query.shape.height = axis.length() + 2. * SKIN
	var basis := Basis(Quaternion(Vector3.UP, axis.normalized())) if not axis.is_zero_approx() else Basis.IDENTITY
	return Transform3D(basis, (a + b) * .5)


static func hit(space: PhysicsDirectSpaceState3D, query: PhysicsShapeQueryParameters3D,
		start: Transform3D, motion: Vector3) -> Dictionary:
	query.transform = start
	query.motion = Vector3.ZERO
	var rest := space.get_rest_info(query)
	var safe := 0.
	if rest.is_empty():
		if motion.is_zero_approx():
			return {}
		query.motion = motion
		var swept := space.cast_motion(query)
		query.motion = Vector3.ZERO
		if swept[0] >= 1.:
			return {}
		safe = swept[0]
		query.transform.origin = start.origin + motion * swept[1]
		rest = space.get_rest_info(query)
		if rest.is_empty():
			# A grazing touch can fall between the safe and unsafe samples.
			# Include that numerical bracket as a static skin at its midpoint.
			var margin := query.margin
			query.transform.origin = start.origin + motion * (safe + swept[1]) * .5
			query.margin += motion.length() * (swept[1] - safe) * .5 + .0015
			rest = space.get_rest_info(query)
			query.margin = margin
	if not rest.is_empty():
		rest["fraction"] = safe
	return rest
