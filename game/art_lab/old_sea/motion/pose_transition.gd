extends RefCounted
## Short cross-fades for interrupted takes. Inherit the authored breath channels.
## Solve both legs back to the authored stance after blending the upper body.
## All stored positions are world metres, including the already applied placement.

var elapsed := 0.0
var length := 0.0
var rotation_delta := {}
var shift_delta := {}
var root_delta := Vector3.ZERO
var hip_delta := Vector3.ZERO
var soles := {}
var shapes := PackedFloat32Array()
const LEGS := ["Left", "Right"]


func snapshot(room) -> Dictionary:
	var rig: Skeleton3D = room.bones
	var pose := {}
	var points := {}
	for i in rig.get_bone_count():
		if i != room.lookup.Root:
			pose[i] = rig.get_bone_pose_rotation(i)
			points[i] = rig.get_bone_pose_position(i)
	var feet := {}
	for side: String in LEGS:
		feet[side] = {"foot": room.pose(side + "Foot"), "toe": room.landmark(side + ".toe")}
	var morphs := PackedFloat32Array()
	for j in room.shape.get_blend_shape_count():
		morphs.push_back(room.shape.get_blend_shape_value(j))
	return {"q": pose, "p": points, "root": room.landmark("Root"), "hip": room.landmark("Hips"), "feet": feet, "morphs": morphs}


func begin(room, previous: Dictionary, span: float) -> void:
	length = span
	elapsed = 0.0
	rotation_delta.clear()
	shift_delta.clear()
	soles.clear()
	if length <= 0.0:
		return
	var rig: Skeleton3D = room.bones
	for i: int in previous.q:
		var delta: Quaternion = rig.get_bone_pose_rotation(i).inverse() * previous.q[i]
		var v: Vector3 = previous.p[i] - rig.get_bone_pose_position(i)
		if i != room.lookup.Hips and v.length_squared() > 1.0e-14:
			shift_delta[i] = v
		if Vector3(delta.x, delta.y, delta.z).length_squared() > 1.0e-14:
			rotation_delta[i] = delta.normalized()
	root_delta = previous.root - room.landmark("Root")
	hip_delta = previous.hip - room.landmark("Hips") - root_delta
	shapes = previous.morphs
	for j in shapes.size():
		shapes[j] -= room.shape.get_blend_shape_value(j)
	for side: String in LEGS:
		var a: Transform3D = previous.feet[side].foot
		var b: Transform3D = room.pose(side + "Foot")
		var toe: Vector3 = previous.feet[side].toe
		var swing := (a.basis * b.basis.inverse()).get_rotation_quaternion()
		var toe_offset: Vector3 = toe - room.landmark(side + ".toe")
		# The first departing foot can be closer than the full stride. Keep its
		# toe fixed through push-off, then lose the offset while it is airborne.
		var release := 0.0
		if toe_offset.length() > 0.002:
			for c: Dictionary in room.current.contacts:
				if c.part == side + ".toe" and c.start <= room.frame and c.end >= room.frame:
					release = minf(length * 0.62, c.end - room.frame)
		soles[side] = {"turn": swing, "shift": toe_offset, "delay": release}


func apply(room, ticks: float) -> void:
	elapsed += ticks
	if elapsed >= length:
		return
	var rig: Skeleton3D = room.bones
	var keep := 1.0 - smoothstep(0.0, length, elapsed)
	var targets := {}
	for side: String in LEGS:
		var saved: Dictionary = soles[side]
		var dst: Transform3D = room.pose(side + "Foot")
		var amount := 1.0 - smoothstep(saved.delay, length, elapsed)
		var rotation := Quaternion.IDENTITY.slerp(saved.turn, keep)
		var toe: Vector3 = room.landmark(side + ".toe")
		targets[side] = {
			"toe": toe + saved.shift * amount,
			"basis": Basis(rotation) * dst.basis
		}
	for i: int in shift_delta:
		rig.set_bone_pose_position(i, rig.get_bone_pose_position(i) + shift_delta[i] * keep)
	for i: int in rotation_delta:
		var change := Quaternion.IDENTITY.slerp(rotation_delta[i], keep)
		rig.set_bone_pose_rotation(i, (rig.get_bone_pose_rotation(i) * change).normalized())
	for j in shapes.size():
		var v: float = room.shape.get_blend_shape_value(j)
		var low := -1.0 if room.data.correctives[j].get("kind") == "volume" else 0.0
		room.shape.set_blend_shape_value(j, clampf(v + shapes[j] * keep, low, 1.0))
	# A foot-aligned take can have a slightly different base point. Ease that
	# displacement on Root, compensating Hips, so the observer stays continuous.
	var root: int = room.lookup.Root
	rig.set_bone_pose_position(root, rig.get_bone_pose_position(root) + rig.global_basis.inverse() * root_delta * keep)
	var pelvis: int = room.lookup.Hips
	var basis: Basis = room.pose("Root").basis.inverse()
	rig.set_bone_pose_position(pelvis, rig.get_bone_pose_position(pelvis) + basis * hip_delta * keep)
	for side: String in LEGS:
		var ankle := side + "Foot"
		var here: Transform3D = room.pose(ankle)
		var lever: Vector3 = here.affine_inverse() * room.landmark(side + ".toe")
		var want: Dictionary = targets[side]
		want.position = want.toe - want.basis * lever
	# An interrupt may put the incoming hip just above full reach. Give the
	# knees room by lowering the pelvis instead of lengthening either leg.
	var give := 0.0
	for side: String in LEGS:
		var upper: Vector3 = room.landmark(side + "UpLeg")
		var knee: Vector3 = room.landmark(side + "Leg")
		var shaft: Vector3 = room.landmark(side + "Foot")
		var v: Vector3 = upper - targets[side].position
		var reach := upper.distance_to(knee) + knee.distance_to(shaft) - 0.00005
		give = maxf(give, v.y - sqrt(maxf(0.0, reach * reach - v.x * v.x - v.z * v.z)))
	if give > 0.0:
		rig.set_bone_pose_position(pelvis, rig.get_bone_pose_position(pelvis) - basis * Vector3.UP * give)
	for side: String in LEGS:
		_solve(room, side, targets[side].position, targets[side].basis)


func _orient(room, name: String, goal: Basis) -> void:
	var rig: Skeleton3D = room.bones
	var j: int = room.lookup[name]
	var parent := rig.global_basis * rig.get_bone_global_pose(rig.get_bone_parent(j)).basis
	rig.set_bone_pose_rotation(j, (parent.inverse() * goal).orthonormalized().get_rotation_quaternion())


func _solve(room, side: String, target: Vector3, orientation: Basis) -> void:
	_limb(room,side+"UpLeg",side+"Leg",side+"Foot",target,orientation)


func _limb(room,upper:String,shin:String,ankle:String,target:Vector3,orientation:Basis) -> void:
	var a: Transform3D = room.pose(upper)
	var b: Transform3D = room.pose(shin)
	var c: Transform3D = room.pose(ankle)
	var length_a := a.origin.distance_to(b.origin)
	var length_b := b.origin.distance_to(c.origin)
	var aim := (target - a.origin).normalized()
	var reach := clampf(a.origin.distance_to(target), absf(length_a - length_b) + 0.00001, length_a + length_b)
	var reach_a := (length_a * length_a - length_b * length_b + reach * reach) / (2.0 * reach)
	var pole := (b.origin - a.origin).slide(aim)
	if pole.length_squared() < 0.0000001:
		pole = room.pose("Root").basis.z.slide(aim)
	var knee := a.origin + aim * reach_a + pole.normalized() * sqrt(maxf(0.0, length_a * length_a - reach_a * reach_a))
	var swing := Quaternion((b.origin - a.origin).normalized(), (knee - a.origin).normalized())
	_orient(room, upper, Basis(swing) * a.basis)
	b = room.pose(shin)
	c = room.pose(ankle)
	swing = Quaternion((c.origin - b.origin).normalized(), (target - b.origin).normalized())
	_orient(room, shin, Basis(swing) * b.basis)
	_orient(room, ankle, orientation)
