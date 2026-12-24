extends RefCounted
## The motor alone moves the capsule. Animation and visible sole geometry
## have no vote in whether a load is applied.
const Contact = preload("res://world_law/capabilities/world_contact.gd")


static func move(body: CharacterBody3D, mass_kg: float, dt: float) -> void:
	var arriving := not body.is_on_floor()
	# Gravity over this interval is already accounted for by steady weight.
	var approach := body.velocity-body.get_gravity()*dt
	var up := body.up_direction
	var carrier := body.get_platform_velocity() if not arriving else Vector3.ZERO
	var snap := body.floor_snap_length
	var layers := body.platform_floor_layers
	var descending := -carrier.dot(up)*dt>body.safe_margin*.25
	if descending:
		# Do not let an automatically followed floor pull the motor down
		# faster than free fall. Travel on the last known velocity and let
		# the new surface stop the capsule only if it actually catches it.
		body.platform_floor_layers = 0
		body.floor_snap_length = 0.
		body.velocity += carrier
		approach += carrier
	body.move_and_slide()
	if descending:
		body.platform_floor_layers = layers
		body.floor_snap_length = snap
		if body.is_on_floor(): body.velocity -= carrier.slide(up)
	after_slide(body, mass_kg, approach, arriving or descending)


static func footprint(body: CharacterBody3D) -> Array[Dictionary]:
	var feet: Array[Dictionary] = []
	if not body.is_on_floor(): return feet
	# The long motor snap can search for a new floor. Once the motor has
	# stopped, only a near contact at the final pose can carry weight.
	var hit := KinematicCollision3D.new()
	var skin := maxf(body.safe_margin,.0005)
	var up := body.up_direction
	if not body.test_move(body.global_transform,-up*skin*2.,hit,skin,true,24): return feet
	var limit := cos(body.floor_max_angle+.01)
	for i in hit.get_collision_count():
		var n := hit.get_normal(i)
		var floor_body := hit.get_collider(i) as PhysicsBody3D
		if not floor_body or n.dot(up)<limit: continue
		var at := hit.get_position(i)
		var duplicate := false
		for site in feet:
			if site.surface==floor_body and at.distance_squared_to(site.at)<skin*skin and n.dot(site.normal)>.999:
				duplicate = true
				break
		if duplicate: continue
		var shape := hit.get_local_shape(i) as CollisionShape3D
		var radius := 0.
		if shape and (shape.shape is CapsuleShape3D or shape.shape is SphereShape3D):
			radius = shape.shape.radius*shape.global_basis.x.length()
		feet.append({"surface":floor_body,"at":at,"normal":n,"velocity":hit.get_collider_velocity(i),
			"curvature_m":radius,"section_shape":hit.get_collider_shape_index(i)})
	return feet


static func after_slide(body: CharacterBody3D, mass_kg: float, approach := Vector3.ZERO, arriving := false) -> void:
	if mass_kg<=0.: return
	var feet := footprint(body)
	var weights := Contact.shares(feet,body.global_position,body.up_direction)
	# Contact tessellation changes the number of arms but cannot make the
	# supported mass lighter at each of them for the inverse mass solve.
	var on_surface := {}
	for i in feet.size():
		var support: PhysicsBody3D = feet[i].surface
		on_surface[support] = on_surface.get(support,0.)+mass_kg*weights[i]
	for i in feet.size():
		var site := feet[i]
		var surface: PhysicsBody3D = site.surface
		if not surface.has_meta("mechanical_support") or weights[i]<=0.: continue
		var support = surface.get_meta("mechanical_support")
		var share := mass_kg*weights[i]
		if support.has_method("foot_load"):
			site.supported_kg = on_surface[surface]
			var normal: Vector3 = site.normal
			var removed := 0.
			if arriving:
				removed = maxf(0., minf((site.velocity-approach).dot(normal),
						(body.velocity-approach).dot(normal)))
			support.foot_load(body,share,site,approach,removed)
		else:
			support.character_contact(body,share,site.at,site.normal)
