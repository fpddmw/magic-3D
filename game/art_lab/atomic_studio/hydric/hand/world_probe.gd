extends RefCounted
## Only interrogate a sample on explicit request. The result can supply a
## depth, never a ticket. Occlusion is measured against real colliders.
var result := {}
var _near := 0.
var _ray: Vector3
var _eye: Vector3


func _consider(p: Vector3, radius: float, kind: String) -> void:
	var delta := p-_eye
	var distance := delta.dot(_ray)
	if distance<=0. or distance>=_near: return
	if (delta-_ray*distance).length_squared()>radius*radius: return
	_near = distance
	result = {"at":p,"kind":kind}


func pick(camera: Camera3D, rider: CharacterBody3D, bench, surface_only: bool) -> Dictionary:
	_eye = camera.global_position
	_ray = -camera.global_basis.z
	var end := _eye+_ray*24.
	var query := PhysicsRayQueryParameters3D.create(_eye,end,0xffffffff,[rider.get_rid()])
	var hit := camera.get_world_3d().direct_space_state.intersect_ray(query)
	result = {}
	_near = 24.
	if hit:
		_near = _eye.distance_to(hit.position)
		result = {"at":hit.position,"kind":"表面"}
		if hit.collider is RigidBody3D:
			var book = bench.flow.ledger
			for rec in book.bound_worlds():
				if rec.engine_binding==hit.collider and book.motion_access(rec.world_id,bench.ACTOR).has("rigid"):
					result.pin = book.world_address(rec.world_id)
					break
	for stock in bench.world.members:
		if stock.quadrature:
			var contact: PackedVector3Array = stock.quadrature.solid_hit(stock,_eye,end-_eye)
			if contact.size()==2: _consider(contact[0],.02,"实体")
	if surface_only: return result
	for stock in bench.world.members:
		if stock.mass_mg<=stock.solid_mass(): continue
		if stock.quadrature:
			# A row is the source's accounting unit. Its centroid may be
			# empty after a splash. Inspect the committed mobile supports.
			var field: Dictionary = stock.quadrature.snapshot(stock)
			if not field: continue
			var points: PackedFloat32Array = field.samples.to_float32_array()
			for i in range(0,points.size(),16):
				if points[i+3]<=0.: continue
				_consider(Vector3(points[i],points[i+1],points[i+2]),field.spacing_m*.72,"液相")
		else:
			for p in stock.position: _consider(p,stock.spacing*.72,"液相")
	if bench.air and bench.air.reaction:
		var samples: PackedFloat32Array = bench.air.reaction.motion_sample().to_float32_array()
		for i in range(0,samples.size(),8):
			if samples[i+3]>0.: _consider(Vector3(samples[i],samples[i+1],samples[i+2]),.115,"流动份额")
	return result


static func occluded(rider: CharacterBody3D, point: Vector3) -> bool:
	var from := rider.global_position+Vector3.UP*1.32
	if from.distance_squared_to(point)<.01: return false
	var query := PhysicsRayQueryParameters3D.create(from,point,0xffffffff,[rider.get_rid()])
	var world := rider.get_world_3d().direct_space_state
	var hit := world.intersect_ray(query)
	# A loose object in front of a partition cannot mask its occlusion.
	while hit and not hit.collider is StaticBody3D:
		query.exclude = query.exclude+[hit.rid]
		hit = world.intersect_ray(query)
	return hit and point.distance_squared_to(hit.position)>.008
