extends RefCounted
## Rigid proxy pieces use bone attachments, so their poses exercise the same
## Skeleton3D tracks and sockets as the skinned replacements.

# Profile bone order, with positions in courtyard space for a 1.80 m body.
const JOINTS := [
	[&"Root", &"", Vector3.ZERO],
	[&"Hips", &"Root", Vector3(0, 0.88, 0)],
	[&"Spine", &"Hips", Vector3(0, 1.04, 0)],
	[&"Chest", &"Spine", Vector3(0, 1.20, 0)],
	[&"UpperChest", &"Chest", Vector3(0, 1.36, 0)],
	[&"Neck", &"UpperChest", Vector3(0, 1.49, 0)],
	[&"Head", &"Neck", Vector3(0, 1.59, 0)],
]
const SIDE_JOINTS := [
	["Shoulder", &"UpperChest", Vector3(0.15, 1.39, 0)],
	["UpperArm", "Shoulder", Vector3(0.27, 1.37, 0)],
	["LowerArm", "UpperArm", Vector3(0.34, 1.10, -0.04)],
	["Hand", "LowerArm", Vector3(0.37, 0.91, -0.17)],
	["UpperLeg", &"Hips", Vector3(0.14, 0.86, 0)],
	["LowerLeg", "UpperLeg", Vector3(0.17, 0.46, -0.03)],
	["Foot", "LowerLeg", Vector3(0.18, 0.10, 0.03)],
	["Toes", "Foot", Vector3(0.18, 0.05, -0.10)],
]


static func make_skeleton(height: float, armour: bool) -> Skeleton3D:
	var skeleton := Skeleton3D.new()
	var dimensions := Vector3(1.2 if armour else 1.0, height / 1.80, 1.0)
	var positions := {}
	for joint in JOINTS:
		_add_bone(skeleton, joint[0], joint[1], joint[2] * dimensions, positions)
	for side in ["Left", "Right"]:
		var sign_x := -1.0 if side == "Left" else 1.0
		for joint in SIDE_JOINTS:
			var parent := StringName(side + joint[1]) if joint[1] is String else joint[1] as StringName
			_add_bone(skeleton, StringName(side + joint[0]), parent,
				joint[2] * dimensions * Vector3(sign_x, 1, 1), positions)
	skeleton.reset_bone_poses()
	return skeleton


static func _add_bone(skeleton: Skeleton3D, bone: StringName, parent: StringName,
		point: Vector3, positions: Dictionary) -> void:
	var index := skeleton.add_bone(bone)
	if parent != &"":
		skeleton.set_bone_parent(index, skeleton.find_bone(parent))
	skeleton.set_bone_rest(index, Transform3D(Basis.IDENTITY, point - positions.get(parent, Vector3.ZERO)))
	positions[bone] = point


static func dress(skeleton: Skeleton3D, sockets: Dictionary, height: float, armour: bool) -> Node3D:
	var scale_y := height / 1.80
	var shell := _material("#363e44" if armour else "#4d6068")
	var trim := _material("#515e65" if armour else "#8d9090")
	var inner := _material("#252e31" if armour else "#353e47")
	var chest := _mount(skeleton, &"UpperChest")
	var hips := _mount(skeleton, &"Hips")
	var head := _mount(skeleton, &"Head")
	var staff := Node3D.new()
	staff.name = &"ProxyWeapon"
	sockets[&"StaffSocket"].add_child(staff)
	var cloak: Node3D = sockets[&"CloakAnchor"]
	if armour:
		_taper(chest, Vector3(0, -0.18, 0), 0.38, 0.30, 0.62, 8, shell, scale_y)
		_box(chest, Vector3(0, -0.13, -0.26), Vector3(0.55, 0.30, 0.10), trim, scale_y)
		_box(hips, Vector3(0, -0.06, 0), Vector3(0.58, 0.24, 0.40), shell, scale_y)
		_taper(head, Vector3(0, 0.045, 0), 0.17, 0.21, 0.33, 6, trim, scale_y)
		_box(head, Vector3(0, 0.04, -0.171), Vector3(0.255, 0.045, 0.035), inner, scale_y)
		_box(staff, Vector3(0, 0.28, -0.08), Vector3(0.075, 0.97, 0.23), trim, scale_y,
			Vector3(-22, 0, -12))
		_box(staff, Vector3(0, -0.06, 0.045), Vector3(0.27, 0.07, 0.11), inner, scale_y)
	else:
		_taper(hips, Vector3(0, -0.21, 0.025), 0.25, 0.43, 0.95, 9, shell, scale_y)
		_taper(chest, Vector3(0, -0.18, 0), 0.29, 0.23, 0.54, 8, shell, scale_y)
		_box(chest, Vector3(0, -0.015, -0.15), Vector3(0.36, 0.12, 0.16), trim, scale_y)
		_taper(head, Vector3(0, 0.025, 0.02), 0.082, 0.21, 0.37, 8, shell, scale_y)
		_box(head, Vector3(0, -0.025, -0.148), Vector3(0.23, 0.15, 0.095), inner, scale_y)
		_box(cloak, Vector3(0, -0.53, 0.23), Vector3(0.57, 1.03, 0.095), inner, scale_y,
			Vector3(-9, 0, 0))
		_taper(staff, Vector3(0, 0.003, 0), 0.027, 0.036, 1.76, 8, trim, scale_y, Vector3(-8, 0, -8))
		_taper(staff, Vector3(0.115, 0.82, -0.118), 0.05, 0.029, 0.14, 6, trim, scale_y)
	for side in ["Left", "Right"]:
		var sign_x := -1.0 if side == "Left" else 1.0
		var upper_arm := _mount(skeleton, StringName(side + "UpperArm"))
		var lower_arm := _mount(skeleton, StringName(side + "LowerArm"))
		var leg := _mount(skeleton, StringName(side + "UpperLeg"))
		var shin := _mount(skeleton, StringName(side + "LowerLeg"))
		var foot := _mount(skeleton, StringName(side + "Foot"))
		var width := 0.22 if armour else 0.135
		_box(upper_arm, Vector3(0.05 * sign_x, -0.13, -0.02), Vector3(width, 0.31, width), shell, scale_y)
		_box(lower_arm, Vector3(0.02 * sign_x, -0.095, -0.065), Vector3(width, 0.24, width), shell,
			scale_y, Vector3(23, 0, sign_x * 7))
		_box(leg, Vector3(0.025 * sign_x, -0.19, 0), Vector3(width, 0.42, width), inner, scale_y)
		_box(shin, Vector3(0, -0.17, 0.02), Vector3(width, 0.38, width), shell, scale_y)
		_box(foot, Vector3(0, -0.05, -0.06), Vector3(width, 0.10, width + 0.13), inner, scale_y)
		if armour:
			_taper(upper_arm, Vector3(sign_x * 0.10, -0.02, 0), 0.19, 0.27, 0.32, 6, trim,
				scale_y, Vector3(0, 0, sign_x * -17))
			_box(upper_arm, Vector3(sign_x * 0.17, -0.17, 0.01), Vector3(0.38, 0.16, 0.40), shell,
				scale_y, Vector3(0, 0, sign_x * -17))
	if armour:
		var shield := _mount(skeleton, &"LeftHand")
		_box(shield, Vector3(-0.15, 0.065, -0.12), Vector3(0.62, 1.13, 0.15), shell, scale_y,
			Vector3(9, -18, 8))
		_box(shield, Vector3(-0.22, 0.095, -0.21), Vector3(0.07, 0.96, 0.04), trim, scale_y,
			Vector3(9, -18, 8))
	return staff


static func _mount(skeleton: Skeleton3D, bone: StringName) -> BoneAttachment3D:
	var mount := BoneAttachment3D.new()
	mount.bone_name = bone
	skeleton.add_child(mount)
	return mount


static func _material(colour: String) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(colour)
	material.roughness = 0.85
	return material


static func _box(parent: Node3D, point: Vector3, size: Vector3, material: Material,
		scale_y: float, angles := Vector3.ZERO) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size * Vector3(1, scale_y, 1)
	_attach(parent, mesh, point, material, scale_y, angles)


static func _taper(parent: Node3D, point: Vector3, top: float, bottom: float, height: float,
		sides: int, material: Material, scale_y: float, angles := Vector3.ZERO) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height * scale_y
	mesh.radial_segments = sides
	mesh.rings = 0
	_attach(parent, mesh, point, material, scale_y, angles)


static func _attach(parent: Node3D, mesh: Mesh, point: Vector3, material: Material,
		scale_y: float, angles: Vector3) -> void:
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.material_override = material
	piece.position = point * Vector3(1, scale_y, 1)
	piece.rotation_degrees = angles
	parent.add_child(piece)


static func make_library(rig, armour: bool) -> AnimationLibrary:
	var library := AnimationLibrary.new()
	library.add_animation(&"idle", _clip(rig, true, [
		[0, 0.0, {}], [42, -0.012, {&"Chest": Vector3(2, 0, 0)}], [84, 0.0, {}],
	]))
	var stride_frames := 58 if armour else 40
	var stride_angle := 23.0 if armour else 34.0
	library.add_animation(&"move", _clip(rig, true, [
		[0, -0.04, _stride(stride_angle)], [stride_frames / 4.0, -0.01, _stride(0.0)],
		[stride_frames / 2.0, -0.04, _stride(-stride_angle)],
		[stride_frames * 0.75, -0.01, _stride(0.0)], [stride_frames, -0.04, _stride(stride_angle)],
	]))
	if armour:
		library.add_animation(&"heavy_cleave", _clip(rig, false, _cleave_poses()))
		library.add_animation(&"stagger", _clip(rig, false, [
			[0, 0.0, {}],
			[6, -0.13, {&"Hips": Vector3(-22, 0, 7), &"Chest": Vector3(-27, -10, 0),
				&"RightUpperArm": Vector3(-15, 10, -28), &"LeftUpperLeg": Vector3(22, 0, 0),
				&"RightUpperLeg": Vector3(-22, 0, 0)}],
			[20, -0.16, {&"Hips": Vector3(-20, 0, 0), &"Chest": Vector3(-13, 0, 0),
				&"LeftUpperLeg": Vector3(23, 0, 0), &"RightLowerLeg": Vector3(21, 0, 0)}],
			[51, 0.0, {}],
		]))
	else:
		library.add_animation(&"cast", _clip(rig, false, _cast_poses()))
		library.add_animation(&"dodge", _clip(rig, false, [
			[0, 0.0, {}], [5, -0.23, {&"Hips": Vector3(42, 0, 0),
				&"LeftLowerLeg": Vector3(-52, 0, 0), &"RightLowerLeg": Vector3(-52, 0, 0)}],
			[12, -0.35, {&"Hips": Vector3(144, 0, 0), &"Chest": Vector3(23, 0, 0)}],
			[19, -0.33, {&"Hips": Vector3(247, 0, 0), &"Chest": Vector3(23, 0, 0)}],
			[29, -0.12, {&"Hips": Vector3(333, 0, 0)}], [35, 0.0, {}],
		]))
	return library


static func _stride(angle: float) -> Dictionary:
	return {&"Hips": Vector3(2, angle * 0.15, 0),
		&"LeftUpperLeg": Vector3(angle, 0, 0), &"RightUpperLeg": Vector3(-angle, 0, 0),
		&"LeftLowerLeg": Vector3(maxf(0.0, -angle * 0.55), 0, 0),
		&"RightLowerLeg": Vector3(maxf(0.0, angle * 0.55), 0, 0),
		&"LeftUpperArm": Vector3(-angle * 0.35, 0, 0), &"RightUpperArm": Vector3(angle * 0.25, 0, 0)}


static func _cast_poses() -> Array:
	return [
		[0, 0.0, {}],
		[19, -0.13, {&"Hips": Vector3(13, -23, 0), &"Chest": Vector3(-9, -22, 0),
			&"RightUpperArm": Vector3(31, 0, 26), &"RightLowerArm": Vector3(32, 0, 0),
			&"LeftUpperLeg": Vector3(-21, 0, 0), &"RightLowerLeg": Vector3(22, 0, 0)}],
		[32, -0.09, {&"Hips": Vector3(9, -31, 0), &"Chest": Vector3(-16, -22, 0),
			&"RightUpperArm": Vector3(94, -14, 39), &"RightLowerArm": Vector3(34, 0, 18),
			&"LeftUpperArm": Vector3(47, 0, -20)}],
		[43, -0.14, {&"Hips": Vector3(22, -20, 0), &"Chest": Vector3(-7, -20, 0),
			&"RightUpperArm": Vector3(94, -30, 35), &"RightLowerArm": Vector3(20, 0, 40)}],
		[48, -0.10, {&"Hips": Vector3(18, 22, -7), &"Chest": Vector3(11, 36, -9),
			&"RightUpperArm": Vector3(65, 27, 48), &"RightLowerArm": Vector3(10, 0, -34),
			&"RightHand": Vector3(0, 15, -61), &"LeftUpperLeg": Vector3(22, 0, 0)}],
		[55, -0.07, {&"Hips": Vector3(14, 42, 0), &"Chest": Vector3(16, 20, 0),
			&"RightUpperArm": Vector3(43, 24, 15), &"RightHand": Vector3(0, 15, -40)}],
		[73, 0.0, {}],
	]


static func _cleave_poses() -> Array:
	return [
		[0, 0.0, {}],
		[28, -0.11, {&"Hips": Vector3(13, -20, 0), &"Chest": Vector3(-12, -32, 4),
			&"RightUpperArm": Vector3(54, 0, 43), &"LeftUpperLeg": Vector3(-18, 0, 0)}],
		[54, -0.15, {&"Hips": Vector3(12, -30, 0), &"Chest": Vector3(-23, -39, 0),
			&"RightUpperArm": Vector3(139, -22, 42), &"RightLowerArm": Vector3(31, 0, 0),
			&"LeftUpperArm": Vector3(35, 12, -27), &"RightLowerLeg": Vector3(23, 0, 0)}],
		[63, -0.19, {&"Hips": Vector3(24, -31, 0), &"Chest": Vector3(-15, -35, 0),
			&"RightUpperArm": Vector3(134, -25, 37), &"RightLowerArm": Vector3(22, 0, 0)}],
		[68, -0.17, {&"Hips": Vector3(17, 24, 0), &"Chest": Vector3(22, 39, -3),
			&"RightUpperArm": Vector3(53, 27, 49), &"RightLowerArm": Vector3(0, 14, -15),
			&"RightHand": Vector3(0, 0, -52), &"LeftUpperLeg": Vector3(28, 0, 0)}],
		[80, -0.16, {&"Hips": Vector3(24, 36, 0), &"Chest": Vector3(23, 13, -4),
			&"RightUpperArm": Vector3(40, 20, 30), &"RightHand": Vector3(0, 0, -73)}],
		[131, 0.0, {}],
	]


static func _clip(rig, loop: bool, poses: Array) -> Animation:
	var animation := Animation.new()
	animation.length = poses.back()[0] / 60.0
	animation.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	var hips := animation.add_track(Animation.TYPE_POSITION_3D)
	animation.track_set_path(hips, rig.bone_track(&"Hips"))
	var tracks := {}
	for pose in poses:
		for bone in pose[2]:
			if not tracks.has(bone):
				var track := animation.add_track(Animation.TYPE_ROTATION_3D)
				animation.track_set_path(track, rig.bone_track(bone))
				tracks[bone] = track
	var skeleton: Skeleton3D = rig.skeleton
	var model_basis: Basis = rig.global_basis.inverse() * skeleton.global_basis
	var hip_rest: Vector3 = rig.hips_rest_position()
	var hip_up: Vector3 = rig.hips_up() * rig.actor_height / 1.8 / skeleton.motion_scale
	for pose in poses:
		var time: float = pose[0] / 60.0
		animation.position_track_insert_key(hips, time, hip_rest + hip_up * pose[1])
	for bone in tracks:
		var index := skeleton.find_bone(rig.bone_map.get_skeleton_bone_name(bone))
		var local_rest := skeleton.get_bone_rest(index).basis.get_rotation_quaternion()
		var axes := (model_basis * skeleton.get_bone_global_rest(index).basis).orthonormalized()
		for pose in poses:
			var angles: Vector3 = pose[2].get(bone, Vector3.ZERO)
			var rotation := Basis.from_euler(angles * PI / 180.0)
			var relative := (axes.inverse() * rotation * axes).get_rotation_quaternion()
			animation.rotation_track_insert_key(tracks[bone], pose[0] / 60.0, local_rest * relative)
	return animation
