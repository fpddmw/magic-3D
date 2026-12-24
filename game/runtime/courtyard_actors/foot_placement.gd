extends RefCounted
## Read-only terrain adaptation for an imported humanoid. Retain the
## authored swing, solve the planted limb, never move the actor or its
## collision shape. No knowledge of material types or level geometry.

class Leg:
	var thigh: int
	var knee: int
	var foot: int
	var toe: int
	var arm: int
	var length: float
	var width: float
	var probes: Array[Dictionary] = []
	var sole: ConvexPolygonShape3D
	var shift := Vector3.ZERO
	var tilt := Quaternion.IDENTITY
	var target: Transform3D
	var drop := 0.
	var planted := false

var _legs: Array[Leg] = []
var _rig: Skeleton3D
var _hips: int
var _spine: int
var _position: Vector3
var _rotations := {}
var _tracing := PhysicsRayQueryParameters3D.new()
var _sweep := PhysicsShapeQueryParameters3D.new()
var _last_speed := 0.
var _supported := false
var _sink := 0.
var _compression := 0.
var _balance := 0.
var _incline := Vector3.ZERO


## Extract the lower envelope once. A shoe can extend well outside both
## the toe joint and the motor's hemisphere. Use skin weights, not a
## named mesh, a bone-origin offset or the dimensions of a particular boot.
func bind(rig: Skeleton3D, model: Node3D, bones: BoneMap, actor: CharacterBody3D) -> void:
	_rig = rig
	_hips = rig.find_bone(bones.get_skeleton_bone_name(&"Hips"))
	_spine = rig.find_bone(bones.get_skeleton_bone_name(&"Spine"))
	if _hips<0: return
	_tracing.exclude = [actor.get_rid()]
	_sweep.exclude = _tracing.exclude
	var up := (rig.global_basis.inverse()*actor.up_direction).normalized()
	for side in ["Left","Right"]:
		var leg := Leg.new()
		leg.thigh = rig.find_bone(bones.get_skeleton_bone_name(side+"UpperLeg"))
		leg.knee = rig.find_bone(bones.get_skeleton_bone_name(side+"LowerLeg"))
		leg.foot = rig.find_bone(bones.get_skeleton_bone_name(side+"Foot"))
		leg.toe = rig.find_bone(bones.get_skeleton_bone_name(side+"Toes"))
		leg.arm = rig.find_bone(bones.get_skeleton_bone_name(side+"UpperArm"))
		if mini(mini(leg.foot,leg.toe),mini(leg.thigh,leg.knee))<0: continue
		var rest := rig.get_bone_global_rest(leg.foot)
		var toe := rig.get_bone_global_rest(leg.toe)
		var forward := (toe.origin-rest.origin).slide(up).normalized()
		if not forward.is_normalized(): continue
		var frame := Transform3D(Basis(up.cross(forward),up,forward),rest.origin)
		var points := PackedVector3Array()
		for mesh: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
			if not mesh.mesh or not mesh.skin or mesh.get_node_or_null(mesh.skeleton)!=rig: continue
			_vertices(mesh,leg,frame.affine_inverse(),points)
		if points.size()<4: continue
		var box := AABB(points[0],Vector3.ZERO)
		for point in points: box = box.expand(point)
		if box.size.x<=0. or box.size.z<=0.: continue
		var cells := {}
		var hull := PackedVector3Array()
		var inverse := rest.affine_inverse()*frame
		for point in points:
			if point.y>box.position.y+box.size.z*.13: continue
			hull.append(inverse*point)
			var delta := point-box.position
			var bin := Vector2i(mini(2,int(delta.x*3/box.size.x)),mini(5,int(delta.z*6/box.size.z)))
			if not cells.has(bin) or point.y<cells[bin].y: cells[bin] = point
		# A sloping surface can touch the rim before the lowest vertex.
		var rim := cells.values()
		for j in 12:
			var axis := Vector3(sin(TAU*j/12.),-1.,cos(TAU*j/12.))
			var outer := points[0]
			for point in points:
				if point.dot(axis)>outer.dot(axis): outer = point
			if not rim.has(outer): rim.append(outer)
		for point: Vector3 in rim:
			var bone := leg.toe if point.z>toe.origin.distance_to(rest.origin) else leg.foot
			var local := rig.get_bone_global_rest(bone).affine_inverse()*(frame*point)
			leg.probes.append({"bone":bone,"local":local})
		leg.length = (rig.global_basis*forward).length()*box.size.z
		leg.width = (rig.global_basis*frame.basis.x).length()*box.size.x
		if hull.size()>4 and box.size.y>.001:
			leg.sole = ConvexPolygonShape3D.new()
			leg.sole.margin = 0.
			leg.sole.points = hull
		if leg.probes.size()>=3: _legs.append(leg)


func _vertices(mesh: MeshInstance3D, leg: Leg, inverse: Transform3D, points: PackedVector3Array) -> void:
	var skin := mesh.skin
	var bindings := {}
	for i in skin.get_bind_count():
		var bone := skin.get_bind_bone(i)
		if skin.get_bind_name(i)!=&"": bone = _rig.find_bone(skin.get_bind_name(i))
		if bone==leg.foot or bone==leg.toe:
			bindings[i] = inverse*_rig.get_bone_global_rest(bone)*skin.get_bind_pose(i)
	if bindings.is_empty(): return
	for k in mesh.mesh.get_surface_count():
		var data := mesh.mesh.surface_get_arrays(k)
		if data[Mesh.ARRAY_WEIGHTS]==null: continue
		var weights: PackedFloat32Array = data[Mesh.ARRAY_WEIGHTS]
		var indices: PackedInt32Array = data[Mesh.ARRAY_BONES]
		var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		var n := weights.size()/vertices.size()
		for i in vertices.size():
			var point := Vector3.ZERO
			var amount := 0.
			for j in range(i*n,(i+1)*n):
				if weights[j]<=0. or not bindings.has(indices[j]): continue
				amount += weights[j]
				point += (bindings[indices[j]]*vertices[i])*weights[j]
			if amount>=.5: points.append(point/amount)


func _world(bone: int) -> Transform3D:
	return _rig.global_transform*_rig.get_bone_global_pose(bone)


func _cast(p: Vector3, reach: float, up: Vector3) -> Dictionary:
	_tracing.from = p+up*reach
	_tracing.to = p-up*reach
	return _rig.get_world_3d().direct_space_state.intersect_ray(_tracing)


# Prefer the animated stance. Only search within a step when the arch of
# the foot has no floor. An unsupported capsule cannot acquire an anchor.
func _stance(leg: Leg, centre: Vector3, forward: Vector3, up: Vector3, limit: float) -> Vector3:
	var l := leg.length
	var right := forward.cross(up)
	var resting := 0
	for delta in [Vector3.ZERO,right*leg.width*.26,-right*leg.width*.26,forward*l*.25,-forward*l*.25]:
		var under := _cast(centre+delta,l*.60,up)
		if not under or up.dot(under.normal)<limit: continue
		if absf(up.dot(under.position-centre))<l*.37: resting += 1
		if resting>=2: return Vector3.ZERO
	var best := INF
	var offset := Vector3.ZERO
	for axis in [forward,-forward,right,-right]:
		for fraction in [.26,.52,.78]:
			var delta: Vector3 = axis*(fraction*l)
			var hit := _cast(centre+delta,l*.69,up)
			if not hit or up.dot(hit.normal)<limit: continue
			var height := absf(up.dot(hit.position-centre))
			var cost := delta.length()+height+delta.distance_to(leg.shift)*.5
			cost += (1.-up.dot(hit.normal))*l
			if cost<best:
				best = cost
				offset = delta
	return offset


func _place(leg: Leg, actor: CharacterBody3D, down: bool, dt: float) -> void:
	var up := actor.up_direction
	var ankle := _world(leg.foot)
	var toe := _world(leg.toe)
	var forward := (toe.origin-ankle.origin).slide(up).normalized()
	var l := leg.length
	var low := INF
	var points := PackedVector3Array()
	for probe in leg.probes:
		var point: Vector3 = (ankle if probe.bone==leg.foot else toe)*probe.local
		points.append(point)
		low = minf(low,up.dot(point-actor.global_position))
	var stance := 1.-smoothstep(.054*l,.17*l,low) if down else 0.
	var shift := Vector3.ZERO
	var centre := ankle.origin+forward*(l*.22)
	centre += up*(low-up.dot(centre-actor.global_position))
	if stance>.02:
		shift = _stance(leg,centre,forward,up,cos(actor.floor_max_angle))
	leg.shift = leg.shift.move_toward(shift*stance,l*dt*8.)
	var normal := Vector3.ZERO
	var best := -INF
	# A thick edge can touch the toe while the support point is under
	# the heel. Keep separate heights for both sides of the sole.
	for point in points:
		var hit := _cast(point+leg.shift,l*.75,up)
		if hit and up.dot(hit.normal)>.46:
			var gap := up.dot(hit.position-point)
			normal += hit.normal
			best = maxf(best,gap)
	leg.planted = down and best>-.37*l and normal.length_squared()>0.
	var align := Quaternion.IDENTITY
	if leg.planted:
		align = Quaternion(up,normal.normalized())
		align = Quaternion.IDENTITY.slerp(align,minf(stance,.65/maxf(.001,align.get_angle())))
	leg.tilt = leg.tilt.slerp(align,1.-exp(-dt*22.)).normalized()
	# A tilted foot also moves horizontally. Sample *after* rotation,
	# otherwise a heel can cross a sloping face by the ankle's full lever.
	var elevation := -INF
	for point in points:
		var projected := ankle.origin+leg.shift+leg.tilt*(point-ankle.origin)
		var hit := _cast(projected,l*.8,up)
		if hit and up.dot(hit.normal)>.10:
			elevation = maxf(elevation,up.dot(hit.position-projected))
	# The first obstacle between rays may be a narrow ridge. Sweep the
	# fitted sole as a query only. It never participates in the motor.
	if leg.sole and (down or is_finite(elevation)):
		_sweep.shape = leg.sole
		_sweep.transform = Transform3D(Basis(leg.tilt)*ankle.basis,ankle.origin+leg.shift+up*(.82*l))
		_sweep.motion = -up*(1.64*l)
		var contact := _rig.get_world_3d().direct_space_state.cast_motion(_sweep)
		if contact.size()==2 and contact[1]<1.:
			elevation = maxf(elevation,(.5-contact[1])*(1.64*l))
	if is_finite(elevation): elevation += .008*l
	if elevation<-.38*l: leg.planted = false
	if not leg.planted:
		elevation = maxf(0.,elevation)
		if down: elevation = maxf(.10*l*stance,elevation)
	elif elevation<0.: elevation *= stance
	# Never ease through a rising surface. Release into a lower stance
	# over several steps, never follow a falling slab into the void.
	leg.drop = maxf(elevation,move_toward(leg.drop,elevation,dt*l*5.))
	leg.target = Transform3D(Basis(leg.tilt)*ankle.basis,ankle.origin+leg.shift+up*leg.drop)


func _parent_basis(index: int) -> Basis:
	var parent := _rig.get_bone_parent(index)
	return _world(parent).basis if parent>=0 else _rig.global_basis


func _orient(index: int, world_basis: Basis) -> void:
	var parent := _parent_basis(index)
	_rotations[index] = _rig.get_bone_pose_rotation(index)
	_rig.set_bone_pose_rotation(index,(parent.inverse()*world_basis).orthonormalized().get_rotation_quaternion())


func _bend(leg: Leg, up: Vector3) -> void:
	var a := _world(leg.thigh)
	var b := _world(leg.knee)
	var c := _world(leg.foot)
	var u := a.origin.distance_to(b.origin)
	var v := b.origin.distance_to(c.origin)
	var axis := (leg.target.origin-a.origin).normalized()
	var length := clampf(leg.target.origin.distance_to(a.origin),absf(u-v)+.0001,u+v-.00001)
	var along := (u*u-v*v+length*length)/(2.*length)
	var forward := (_world(leg.toe).origin-c.origin).slide(up).normalized()
	var pole := (b.origin-a.origin).slide(axis)
	# Retain the authored knee plane away from the straight-leg singularity.
	var front := forward.slide(axis).normalized()
	if pole.dot(front)<.04*u: pole += front*(.04*u-pole.dot(front))
	var knee := a.origin+axis*along+pole.normalized()*sqrt(maxf(0.,u*u-along*along))
	var end := a.origin+axis*length
	var upper := Quaternion((b.origin-a.origin).normalized(),(knee-a.origin).normalized())
	var lower := Quaternion((c.origin-b.origin).normalized(),(end-knee).normalized())
	_orient(leg.thigh,Basis(upper)*a.basis)
	_orient(leg.knee,Basis(lower)*b.basis)
	_orient(leg.foot,leg.target.basis)


func restore() -> void:
	if _rotations.is_empty(): return
	_rig.set_bone_pose_position(_hips,_position)
	for i in _rotations: _rig.set_bone_pose_rotation(i,_rotations[i])
	_rotations.clear()


# Lower the centre of the pose, lean into the slope and open the arms
# for balance. Only idle and locomotion use this additive adjustment.
func _counterbalance(up: Vector3) -> void:
	if _balance<.001 or _spine<0: return
	var spine := _world(_spine)
	var ahead := Vector3.ZERO
	for leg in _legs:
		ahead += (_world(leg.toe).origin-_world(leg.foot).origin).slide(up)
	var lean := (ahead.normalized()*.25-_incline*.29)*_balance
	var tilt := Quaternion(up,(up+lean).normalized())
	_orient(_spine,Basis(tilt)*spine.basis)
	for leg in _legs:
		if leg.arm<0: continue
		var arm := _world(leg.arm)
		var axis := (arm.origin-spine.origin).cross(up).normalized()
		if axis.is_normalized():
			_orient(leg.arm,Basis(axis,.72*_balance)*arm.basis)


func place(actor: CharacterBody3D, dt: float) -> void:
	if _legs.is_empty() or not actor.is_inside_tree(): return
	_tracing.collision_mask = actor.collision_mask
	_sweep.collision_mask = actor.collision_mask
	var up := actor.up_direction
	var down := actor.is_on_floor()
	var l := _legs[0].length
	# A damped response to arrest of the incoming vertical speed. No clip
	# markers, world displacements, impacts or time-based ground lock.
	var speed := actor.get_platform_velocity().dot(up) if down else actor.velocity.dot(up)
	if down:
		# A carrier can arrest a fall even when both stayed in contact.
		var arrest := speed-_last_speed
		if not _supported or arrest>actor.get_gravity().length()*dt:
			_compression = maxf(_compression,clampf(arrest,0.,l*12.))
	_last_speed = speed
	_supported = down
	var rate := 13.
	var v := _compression+rate*_sink
	var decay := exp(-rate*dt)
	_sink = (_sink+v*dt)*decay
	_compression = (_compression-rate*v*dt)*decay
	# Scale the response with the speed acquired in falling one foot
	# length. A tilted carrier and a drop both call for a wider stance.
	var slope := actor.get_floor_normal().slide(up) if down else Vector3.ZERO
	var descent := maxf(0.,-speed)/sqrt(maxf(.001,2.*l*actor.get_gravity().length()))
	var demand := maxf(smoothstep(.09,.68,slope.length()),smoothstep(.10,1.2,descent))
	demand = maxf(demand,smoothstep(.03,.30,_sink/l))
	_balance = lerpf(_balance,demand,1.-exp(-dt*(13. if demand>_balance else 6.5)))
	_incline = _incline.lerp(slope,1.-exp(-dt*12.))
	var hips := -maxf(_sink,.23*_balance*l)
	for leg in _legs:
		_place(leg,actor,down,dt)
		var a := _world(leg.thigh).origin
		var b := _world(leg.knee).origin
		var reach := a.distance_to(b)+b.distance_to(_world(leg.foot).origin)
		var r := leg.target.origin-a
		var need := r.dot(up)+sqrt(maxf(0.,reach*reach-r.slide(up).length_squared()))
		hips = minf(hips,need)
	_position = _rig.get_bone_pose_position(_hips)
	var parent := _parent_basis(_hips)
	_rig.set_bone_pose_position(_hips,_position+parent.inverse()*up*maxf(hips,-.52*l))
	for leg in _legs: _bend(leg,up)
	_counterbalance(up)
