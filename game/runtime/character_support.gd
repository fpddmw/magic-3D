extends RefCounted
## Report one native floor contact after move_and_slide, including at a seam.
## The adapter never sets a floor flag, changes position, or applies a second force.
static func after_slide(body: CharacterBody3D, mass_kg: float) -> void:
	if not body.is_on_floor():
		return
	var best := cos(body.floor_max_angle + .01)
	var floor_hit: KinematicCollision3D
	var index := 0
	for i in body.get_slide_collision_count():
		var hit := body.get_slide_collision(i)
		for j in hit.get_collision_count():
			var alignment := hit.get_normal(j).dot(body.up_direction)
			if alignment >= best:
				best = alignment
				floor_hit = hit
				index = j
	# Native floor snapping can set is_on_floor without adding a slide collision.
	if not floor_hit:
		var snap := KinematicCollision3D.new()
		var down := -body.up_direction * maxf(body.safe_margin, body.floor_snap_length)
		if body.test_move(body.global_transform, down, snap, body.safe_margin, true) and snap.get_normal().dot(body.up_direction) >= best:
			floor_hit = snap
	if floor_hit:
		var floor_body := floor_hit.get_collider(index) as PhysicsBody3D
		if floor_body and floor_body.has_meta("mechanical_support"):
			floor_body.get_meta("mechanical_support").character_contact(
				body, mass_kg, floor_hit.get_position(index), floor_hit.get_normal(index))
