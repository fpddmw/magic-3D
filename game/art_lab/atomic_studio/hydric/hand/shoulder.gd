extends RefCounted
## The boom follows the actor. Observing the back of a formation cannot
## change an aim or move its pinned origin. Sphere cast before every move.
var yaw := -PI*.5
var pitch := -.12
var distance := 3.35
var side := 1.
var depth := 4.1
var _arm := 0.
var _query := PhysicsShapeQueryParameters3D.new()
var _centre := Vector3.INF
var _radius := 0.
var _blend := 0.
var _orbit := Vector2.ZERO
var _observing := false
var _zoom := 0.


func _init() -> void:
	var near := SphereShape3D.new()
	near.radius = .15
	_query.shape = near
	_query.margin = .01


func look(delta: Vector2) -> void:
	turn(Vector2(-delta.x,delta.y)*.003)


func turn(delta: Vector2) -> void:
	if _observing:
		_orbit.x = wrapf(_orbit.x+delta.x,-PI,PI)
		_orbit.y = clampf(pitch+_orbit.y+delta.y,-1.36,1.4)-pitch
	else:
		yaw = wrapf(yaw+delta.x,-PI,PI)
		pitch = clampf(pitch+delta.y,-1.03,1.19)


func horizontal() -> Vector3:
	return -Vector3(sin(yaw),0.,cos(yaw))


func right() -> Vector3:
	return Vector3(cos(yaw),0.,-sin(yaw))


func optical() -> Vector3:
	return horizontal()*cos(pitch)-Vector3.UP*sin(pitch)


func shoulder(actor: Node3D) -> Vector3:
	return actor.global_position+Vector3.UP*1.58+side*right()*.71


func observe(camera: Camera3D, point: Vector3, enabled: bool) -> void:
	if enabled==_observing: return
	_observing = enabled
	if enabled:
		var axis := -camera.global_basis.z
		_radius = clampf(axis.dot(point-camera.global_position),_zoom,12.)-_zoom
		_centre = camera.global_position+axis*(_radius+_zoom)
		_orbit *= smoothstep(0.,1.,_blend)
		_blend = 1.


func _reach(space: PhysicsDirectSpaceState3D, target: Vector3, boom: Vector3) -> float:
	# Keep scenery between the arm and the lens. A movable subject passing
	# across the sightline should occlude normally, never drag the observer
	# inside the thing being inspected. The lens itself still avoids it.
	while true:
		_query.transform = Transform3D(Basis.IDENTITY,target)
		_query.motion = boom
		var safe := space.cast_motion(_query)
		if safe[0]>=1.: return 1.
		_query.motion = Vector3.ZERO
		_query.transform.origin = target+boom*safe[1]
		var overlap := space.intersect_shape(_query)
		var exclude := _query.exclude
		var before := exclude.size()
		for hit in overlap:
			if not hit.collider is RigidBody3D: return safe[0]
			if not exclude.has(hit.rid): exclude.append(hit.rid)
		if exclude.size()==before: return safe[0]
		_query.transform.origin = target+boom
		if not space.intersect_shape(_query,1).is_empty(): return safe[0]
		_query.exclude = exclude
	return 1.


func place(camera: Camera3D, actor: CharacterBody3D, dt: float) -> void:
	_zoom = distance if _zoom==0. else move_toward(_zoom,distance,dt*6.)
	var target := actor.global_position+Vector3.UP*1.58
	var axis := optical()
	var boom := shoulder(actor)-target-axis*_zoom
	if _centre.is_finite():
		# Only the observer has an offset. Releasing the key interpolates
		# the camera, never the live heading, depth or applied force.
		if not _observing: _blend = move_toward(_blend,0.,dt/(.24+.17*absf(_orbit.x)))
		var weight := smoothstep(0.,1.,_blend)
		var inclination := clampf(pitch+_orbit.y*weight,-1.36,1.4)
		axis = Vector3.FORWARD.rotated(Vector3.RIGHT,-inclination).rotated(Vector3.UP,yaw+_orbit.x*weight)
		target = target.lerp(_centre,weight)
		boom = (shoulder(actor)-actor.global_position-Vector3.UP*1.58)*(1.-weight)-axis*(_radius*weight+_zoom)
		if not _blend: _centre = Vector3.INF
	_query.exclude = [actor.get_rid()]
	var safe := _reach(actor.get_world_3d().direct_space_state,target,boom)
	var reach := maxf(.05,boom.length()*safe-.02)
	_arm = reach if not _arm or dt<=0. or reach<_arm or _blend>=1. else move_toward(_arm,reach,dt*8.)
	camera.global_transform = Transform3D(Basis.looking_at(axis),target+boom.normalized()*_arm)
