extends RefCounted
## A physical obstruction and, for a free rigid body, a quadrature of
## exposed area. Kept in object space so a tumbling body needs no rebake.
const Q = preload("res://world_law/capabilities/parcel_quadrature.gd")
const Influence = preload("res://world_law/capabilities/motion_influence.gd")
var collider: CollisionShape3D
var points := PackedVector3Array()
var normals := PackedVector3Array()
var areas := PackedFloat32Array()
var centre := Vector3.ZERO
var half := Vector3.ZERO
var cuts: Array[Plane] = []
var resolved := false
var coefficient := 1.1
var skin := .018
var _pose := Transform3D()
var _age := -1
var _resource: Shape3D


func _area(a: Vector3, b: Vector3, c: Vector3, pitch: float, depth := 0) -> void:
	var normal := (b-a).cross(c-a)
	if normal.length_squared()<1.e-18: return
	if normal.length()>2.*pitch*pitch and depth<5:
		var ab := (a+b)*.5
		var bc := (b+c)*.5
		var ca := (c+a)*.5
		_area(a,ab,ca,pitch,depth+1)
		_area(ab,b,bc,pitch,depth+1)
		_area(ca,bc,c,pitch,depth+1)
		_area(ab,bc,ca,pitch,depth+1)
		return
	var p := (a+b+c)/3.
	points.append(p)
	areas.append(.5*normal.length())
	normals.append(normal.normalized()*(1. if normal.dot(p-centre)>0 else -1.))


func bind(shape: CollisionShape3D, pitch: float, triangles := PackedVector3Array()) -> bool:
	collider = shape
	_resource = shape.shape
	if not shape.get_parent() is CollisionObject3D: return false
	if _resource is BoxShape3D:
		half = (_resource as BoxShape3D).size*.5
		if shape.get_parent() is RigidBody3D:
			for i in 3:
				var a := Vector3.ZERO
				var b := Vector3.ZERO
				var c := Vector3.ZERO
				a[i] = half[i]
				b[(i+1)%3] = half[(i+1)%3]
				c[(i+2)%3] = half[(i+2)%3]
				for d: Vector3 in [a,-a]:
					_area(d+b+c,d-b+c,d-b-c,pitch)
					_area(d-b-c,d+b-c,d+b+c,pitch)
	elif _resource is SphereShape3D:
		# Equal solid angles, paired into opposite patches. Rotating the
		# sphere changes shear velocity, never its projected area.
		var radius := (_resource as SphereShape3D).radius
		half = Vector3.ONE*radius
		var pairs := clampi(ceili(2.*PI*radius*radius/(pitch*pitch)),32,128)
		for j in pairs:
			var y := (j+.5)/pairs
			var angle := TAU*j*.61803398875
			var close := sqrt(1.-y*y)
			var n := Vector3(close*cos(angle),y,close*sin(angle))
			for d: Vector3 in [n,-n]:
				cuts.append(Plane(d,radius))
				points.append(d*radius)
				areas.append(2.*PI*radius*radius/pairs)
				normals.append(d)
	elif _resource is ConvexPolygonShape3D and not triangles.is_empty() and triangles.size()%3==0:
		var bounds := AABB(triangles[0],Vector3.ZERO)
		for point in triangles: bounds = bounds.expand(point)
		centre = bounds.get_center()
		half = bounds.size*.5
		for i in range(0,triangles.size(),3):
			_area(triangles[i],triangles[i+1],triangles[i+2],pitch)
		# Only true supporting planes can close a face of the hull.
		if half.length()>pitch*.5:
			for i in points.size():
				var cut := Plane(normals[i],points[i]-centre)
				if cuts.any(func(n): return n.is_equal_approx(cut)): continue
				if not triangles_as_hull(cut,triangles): continue
				cuts.append(cut)
				if cuts.size()>256: return false
	else: return false
	resolved = (half.length_squared()-half[half.max_axis_index()]**2)>.18*pitch*pitch
	return points.size()<=4096 and half[half.min_axis_index()]>0.


func triangles_as_hull(plane: Plane, points_in: PackedVector3Array) -> bool:
	for p in points_in:
		if plane.distance_to(p-centre)>.0001: return false
	return true


func collect(dt: float, walls: PackedFloat64Array, receivers: PackedFloat64Array, order: Array, step: int) -> int:
	if not is_instance_valid(collider) or not collider.is_inside_tree() or collider.disabled: return 0
	var body := collider.get_parent() as CollisionObject3D
	if not body or not body.collision_layer: return 0
	if collider.shape!=_resource: return -1
	var free := body is RigidBody3D and not (body as RigidBody3D).freeze
	var sample := Influence.rigid_state(body) if free else {}
	if free and not sample: return -1
	var pose := collider.global_transform
	if free:
		pose = PhysicsServer3D.body_get_direct_state(body.get_rid()).transform*collider.transform
	if not pose.basis.get_scale().is_equal_approx(Vector3.ONE): return -1
	var v := Vector3.ZERO
	var spin := Vector3.ZERO
	if _age==step-1 and _age>=0:
		v = (pose.origin-_pose.origin)/dt
		var rot := (pose.basis*_pose.basis.transposed()).get_rotation_quaternion()
		if rot.w<0: rot = -rot
		if rot.get_angle()>.00001: spin = rot.get_axis()*rot.get_angle()/dt
	_pose = pose
	_age = step
	var p: Vector3 = sample.get("p",pose.origin)
	v = sample.get("v",v)
	spin = sample.get("omega",spin)
	if resolved or not free:
		Q._put(walls,pose*centre)
		Q._basis(walls,pose.basis)
		for item: Vector3 in [half,v,spin,p]: Q._put(walls,item)
		walls.append(cuts.size())
		for n in cuts:
			Q._put(walls,n.normal)
			walls.append(n.d)
	if free:
		order.append(body)
		receivers.append(sample.kg)
		for item: Vector3 in [p,v,spin]: Q._put(receivers,item)
		receivers.append_array(PackedFloat64Array([coefficient,skin,int(resolved),points.size()]))
		for i in points.size():
			Q._put(receivers,pose*points[i])
			Q._put(receivers,pose.basis*normals[i])
			receivers.append(areas[i])
	return int(resolved or not free)
