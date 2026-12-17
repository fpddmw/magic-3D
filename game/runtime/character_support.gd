extends RefCounted
## Keep the motor in charge of floors, slopes and snapping. Only the change
## in incoming normal speed on first contact is an additional impact.
static func move(body: CharacterBody3D, mass_kg: float, dt: float) -> void:
	var arriving := not body.is_on_floor()
	var approach := body.velocity - body.get_gravity() * dt
	body.move_and_slide()
	after_slide(body, mass_kg, approach, arriving)


static func _floors(body: CharacterBody3D, hit: KinematicCollision3D, feet: Dictionary) -> void:
	var limit := cos(body.floor_max_angle + .01)
	for i in hit.get_collision_count():
		var n := hit.get_normal(i)
		var alignment := n.dot(body.up_direction)
		if alignment < limit: continue
		var floor_body := hit.get_collider(i) as PhysicsBody3D
		if not floor_body: continue
		var id := floor_body.get_instance_id()
		# Jolt can report several convex parts of the same physical body.
		# Give it one share, including ordinary ground under the other foot.
		if feet.has(id) and feet[id].alignment >= alignment: continue
		feet[id] = {"surface":floor_body, "normal":n, "at":hit.get_position(i),
			"speed":hit.get_collider_velocity(i), "alignment":alignment}


static func after_slide(body: CharacterBody3D, mass_kg: float, approach := Vector3.ZERO, arriving := false) -> void:
	if not body.is_on_floor() or mass_kg <= 0.: return
	var feet := {}
	for i in body.get_slide_collision_count():
		_floors(body, body.get_slide_collision(i), feet)
	# Sample the final footprint. A slide can have started on a surface
	# already behind the actor, or ended on two separate pieces at a seam.
	var snap := KinematicCollision3D.new()
	var down := -body.up_direction * maxf(body.safe_margin * 3., body.floor_snap_length)
	if body.test_move(body.global_transform, down, snap, body.safe_margin, true, 16):
		var final := {}
		_floors(body, snap, final)
		if not final.is_empty(): feet = final
	var sum := 0.
	for site: Dictionary in feet.values(): sum += site.alignment
	if sum <= 0.: return
	for site: Dictionary in feet.values():
		var surface: PhysicsBody3D = site.surface
		if not surface.has_meta("mechanical_support"): continue
		var support = surface.get_meta("mechanical_support")
		var share: float = mass_kg * site.alignment / sum
		if support.has_method("foot_load"):
			var removed := 0.
			if arriving:
				removed = maxf(0., minf((site.speed - approach).dot(site.normal),
						(body.velocity - approach).dot(site.normal)))
			support.foot_load(body, share, site.at, site.normal, removed)
		else:
			support.character_contact(body, share, site.at, site.normal)
