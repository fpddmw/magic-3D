extends Node3D
## One clock for the proxy and imported rigs. Actor scripts advance it once per physics step.
## See README.md for the model, motion and marker import contract.

signal windup_start
signal omen_peak
signal commit_release
signal recovery_start
signal recovery_end
signal clip_finished(clip: StringName)

const Proxy = preload("res://runtime/courtyard_actors/humanoid_proxy.gd")
const FootPlacement = preload("res://runtime/courtyard_actors/foot_placement.gd")
const FRAME_SECONDS := 1.0 / 60.0
const CHARACTER_DIR := "res://assets/models/characters/"
const MOTION_DIR := "res://assets/animations/"
const UAL_SOURCE := "cc0_retargeted_ual1"
const BEATS: Array[StringName] = [
	&"windup_start", &"omen_peak", &"commit_release", &"recovery_start", &"recovery_end",
]
const TIMINGS := {
	&"cast": [1, 32, 48, 55, 72],
	&"cast_t1_quick": [1, 8, 14, 18, 27],
	&"cast_t3_ritual": [1, 132, 144, 156, 173],
	&"channel_release": [1, 6, 12, 20, 41],
	&"heavy_cleave": [1, 54, 68, 80, 130],
}
const BODY_BONES := {
	&"Hips": &"Hips", &"Spine": &"Spine", &"Chest": &"Spine1", &"UpperChest": &"Spine2",
	&"Neck": &"Neck", &"Head": &"Head",
	&"LeftShoulder": &"LeftShoulder", &"RightShoulder": &"RightShoulder",
	&"LeftUpperArm": &"LeftArm", &"RightUpperArm": &"RightArm",
	&"LeftLowerArm": &"LeftForeArm", &"RightLowerArm": &"RightForeArm",
	&"LeftHand": &"LeftHand", &"RightHand": &"RightHand",
	&"LeftUpperLeg": &"LeftUpLeg", &"RightUpperLeg": &"RightUpLeg",
	&"LeftLowerLeg": &"LeftLeg", &"RightLowerLeg": &"RightLeg",
	&"LeftFoot": &"LeftFoot", &"RightFoot": &"RightFoot",
	&"LeftToes": &"LeftToeBase", &"RightToes": &"RightToeBase",
}
const FINGERS := {
	"Thumb": ["Metacarpal", "Proximal", "Distal"],
	"Index": ["Proximal", "Intermediate", "Distal"],
	"Middle": ["Proximal", "Intermediate", "Distal"],
	"Ring": ["Proximal", "Intermediate", "Distal"],
	"Little": ["Proximal", "Intermediate", "Distal"],
}
const SOCKET_BONES := {&"StaffSocket": &"RightHand", &"CloakAnchor": &"UpperChest"}

@export var model_scene: PackedScene
@export var motion_library: AnimationLibrary
@export var channel_library: AnimationLibrary
@export var model_yaw_degrees := 0.0
@export var actor_height := 1.80
@export var stone_armour := false
@export_flags_3d_render var render_layers := 1

var cloth: SpringBoneSimulator3D
var _wind := Vector3.ZERO
var skeleton: Skeleton3D
var bone_map: BoneMap
var motion_source := "proxy"
var _model: Node3D
var _sockets: Dictionary[StringName, Node3D] = {}
var _props: Dictionary[StringName, Node3D] = {}
var _proxy_weapon: Node3D
var _render_owner: Node3D
var _hold_left := 0.0
var _resume_speed := 1.0
var _footing: FootPlacement

@onready var animation_player: AnimationPlayer = $AnimationPlayer


static func mixamo_names() -> Dictionary:
	var names := BODY_BONES.duplicate()
	for side in ["Left", "Right"]:
		for finger in FINGERS:
			var mixamo_finger: String = "Pinky" if finger == "Little" else finger
			for segment in 3:
				var profile := StringName(side + finger + FINGERS[finger][segment])
				names[profile] = StringName("%sHand%s%d" % [side, mixamo_finger, segment + 1])
	return names


static func _bare_name(bone_name: StringName) -> StringName:
	var bare := String(bone_name).get_slice(":", String(bone_name).get_slice_count(":") - 1)
	if bare.to_lower().begins_with("mixamorig"):
		bare = bare.substr("mixamorig".length())
		while not bare.is_empty() and (bare[0] == "_" or bare[0].is_valid_int()):
			bare = bare.substr(1)
	return StringName(bare)


static func register_character_texture_uids() -> void:
	# Scoped imports publish the sidecars without replacing the shared UID cache.
	var folder := CHARACTER_DIR + "textures/"
	for file in DirAccess.get_files_at(folder):
		if file.get_extension() == "png":
			var path := folder + file
			var uid := ResourceLoader.get_resource_uid(path)
			if uid != ResourceUID.INVALID_ID and not ResourceUID.has_id(uid):
				ResourceUID.add_id(uid, path)


static func map_skeleton(source: Skeleton3D) -> BoneMap:
	var result := BoneMap.new()
	result.profile = SkeletonProfileHumanoid.new()
	var aliases := mixamo_names()
	var source_names := {}
	for index in source.get_bone_count():
		var bone_name := source.get_bone_name(index)
		source_names[_bare_name(bone_name)] = bone_name
	for index in result.profile.bone_size:
		var profile_name := result.profile.get_bone_name(index)
		var actual: StringName = source_names.get(profile_name, &"")
		if actual == &"" and aliases.has(profile_name):
			actual = source_names.get(aliases[profile_name], &"")
		if actual != &"":
			result.set_skeleton_bone_name(profile_name, actual)
	return result


func _ready() -> void:
	animation_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	animation_player.callback_mode_method = AnimationMixer.ANIMATION_CALLBACK_MODE_METHOD_IMMEDIATE
	animation_player.deterministic = true
	animation_player.animation_finished.connect(func(clip: StringName): clip_finished.emit(clip))
	var result := set_assets(model_scene, motion_library)
	if result != OK:
		push_warning("Humanoid asset rejected (%s); displaying the proxy." % error_string(result))
		set_assets(null, null)


## Replace assets at rest or while moving. An active action retains its clock until it finishes.
func set_assets(scene: PackedScene, motion: AnimationLibrary) -> Error:
	if animation_player.is_playing() and animation_player.current_animation not in [&"idle", &"move"]:
		return ERR_BUSY
	var native_name := ""
	if scene and scene.resource_path.begins_with(CHARACTER_DIR):
		native_name = scene.resource_path.get_file().get_basename()
	if native_name in ["mage", "stone_knight"]:
		if not motion:
			var path := MOTION_DIR + native_name + "_motions.tres"
			if not ResourceLoader.exists(path, "AnimationLibrary"):
				return ERR_FILE_NOT_FOUND
			motion = ResourceLoader.load(path, "AnimationLibrary") as AnimationLibrary
		if not motion or motion.get_meta(&"source", "") != UAL_SOURCE \
				or motion.get_meta(&"target_rig", "") != native_name:
			return ERR_INVALID_DATA
	var calibrated: bool = motion != null and motion.get_meta(&"source", "") == UAL_SOURCE
	if channel_library and (not calibrated or stone_armour or native_name.is_empty() \
			or channel_library.get_meta(&"source", "") != UAL_SOURCE \
			or channel_library.get_meta(&"target_rig", "") != native_name):
		return ERR_INVALID_DATA
	var clips := [&"idle", &"move", &"heavy_cleave", &"stagger"] if stone_armour \
		else [&"idle", &"move", &"cast", &"dodge"]
	if calibrated:
		for clip in clips:
			if not motion.has_animation(clip):
				return ERR_INVALID_DATA
	var next_model: Node3D
	var next_skeleton: Skeleton3D
	var next_map: BoneMap
	if scene:
		var instance := scene.instantiate()
		if not instance is Node3D:
			instance.free()
			return ERR_INVALID_DATA
		next_model = instance
		next_skeleton = _find_skeleton(next_model)
		if next_skeleton:
			next_map = map_skeleton(next_skeleton)
		if not next_map or BODY_BONES.keys().any(
			func(bone: StringName): return next_map.get_skeleton_bone_name(bone) == &""
		):
			next_model.free()
			return ERR_INVALID_DATA
		# The adapter owns playback even if the supplied GLB has its own player.
		for child in next_model.find_children("*", "AnimationMixer", true, false):
			(child as AnimationMixer).active = false
		next_model.rotation_degrees.y += model_yaw_degrees
	else:
		next_skeleton = Proxy.make_skeleton(actor_height, stone_armour)
		next_model = next_skeleton
		next_map = map_skeleton(next_skeleton)
	var previous_clip := animation_player.current_animation
	animation_player.stop()
	if animation_player.has_animation_library(&""):
		animation_player.remove_animation_library(&"")
	for socket_name in _props.keys():
		var prop := _props[socket_name]
		if not is_instance_valid(prop):
			_props.erase(socket_name)
		elif prop.get_parent():
			prop.get_parent().remove_child(prop)
	cloth = null
	if _model:
		_model.free()
	_model = next_model
	_model.name = &"Model"
	skeleton = next_skeleton
	bone_map = next_map
	add_child(_model)
	_footing = null
	if scene and get_parent() is CharacterBody3D and _model.is_inside_tree():
		_footing = FootPlacement.new()
		_footing.bind(skeleton,_model,bone_map,get_parent())
	_bind_cloth()
	_sockets.clear()
	for socket_name: StringName in SOCKET_BONES:
		_sockets[socket_name] = _bind_socket(socket_name, SOCKET_BONES[socket_name])
	_proxy_weapon = null if scene else Proxy.dress(skeleton, _sockets, actor_height, stone_armour)
	for socket_name: StringName in _props:
		_sockets[socket_name].add_child(_props[socket_name])
	_update_proxy_weapon_visibility()
	_sync_render_layers()
	var library := AnimationLibrary.new() if calibrated else Proxy.make_library(self, stone_armour)
	if motion:
		for clip in clips:
			if motion.has_animation(clip):
				var adapted := _adapt_clip(clip, motion.get_animation(clip), calibrated, clip in [&"idle", &"move"])
				if adapted:
					if library.has_animation(clip):
						library.remove_animation(clip)
					library.add_animation(clip, adapted)
	# Custom rigs may keep their existing library. Optional actor actions use the
	# shipped humanoid rotations when their own library does not supply a clip.
	var extra := [&"poise_break"] if stone_armour else [
		&"channel_loop", &"channel_release", &"channel_interrupted", &"cast_t1_quick", &"cast_t3_ritual"]
	var equipped := motion if calibrated else load(MOTION_DIR + ("stone_knight" if stone_armour else "mage") + "_motions.tres") as AnimationLibrary
	for clip in extra:
		var source := motion if motion and motion.has_animation(clip) else equipped
		if channel_library and clip in [&"channel_loop", &"channel_release", &"channel_interrupted"] \
				and channel_library.has_animation(clip):
			source = channel_library
		if source and source.has_animation(clip):
			var local_rig := calibrated and (source == motion or source == channel_library)
			var adapted := _adapt_clip(clip, source.get_animation(clip), local_rig, clip == &"channel_loop")
			if adapted:
				library.add_animation(clip, adapted)
	for clip in TIMINGS:
		if library.has_animation(clip):
			_add_beats(clip, library.get_animation(clip))
	animation_player.add_animation_library(&"", library)
	model_scene = scene
	motion_library = motion
	motion_source = UAL_SOURCE if calibrated else ("custom" if motion else "proxy")
	play_clip(&"move" if previous_clip == &"move" else &"idle")
	return OK


func _bind_cloth() -> void:
	if stone_armour:
		return
	var chains := ["MantleL", "MantleR", "RearHemL", "RearHemR"]
	for chain: String in chains:
		for level in 4:
			if skeleton.find_bone(chain + str(level)) < 0:
				return
	cloth = SpringBoneSimulator3D.new()
	cloth.name = "GarmentFollow"
	skeleton.add_child(cloth)
	skeleton.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_PHYSICS
	for side in ["Left", "Right"]:
		for pair in [["UpperLeg", "LowerLeg", 0.081], ["LowerLeg", "Foot", 0.059]]:
			var bone := bone_map.get_skeleton_bone_name(side + pair[0])
			var end_bone := bone_map.get_skeleton_bone_name(side + pair[1])
			var tail := skeleton.get_bone_rest(skeleton.find_bone(end_bone)).origin
			var capsule := SpringBoneCollisionCapsule3D.new()
			capsule.name = bone + "Guard"
			cloth.add_child(capsule)
			capsule.bone_name = bone
			capsule.radius = pair[2]
			capsule.height = tail.length() + capsule.radius * 0.75
			capsule.position_offset = tail * 0.5
			capsule.rotation_offset = Quaternion(Vector3.UP, tail.normalized())
	cloth.influence = 0.44
	cloth.setting_count = 4
	for i in chains.size():
		cloth.set_root_bone_name(i, chains[i] + "0")
		cloth.set_end_bone_name(i, chains[i] + "3")
		cloth.set_center_from(i, SpringBoneSimulator3D.CENTER_FROM_WORLD_ORIGIN)
		cloth.set_stiffness(i, 9.0 if i < 2 else 8.0)
		cloth.set_drag(i, 0.69)
		cloth.set_gravity(i, 0.24)
		cloth.set_radius(i, 0.025)
		cloth.set_enable_all_child_collisions(i, true)
	cloth.external_force = _wind
	cloth.reset()


func apply_external_wind(force_vec: Vector3) -> void:
	if force_vec.is_finite():
		_wind = force_vec.limit_length(1.8)
		if cloth:
			cloth.external_force = _wind


func _find_skeleton(model: Node3D) -> Skeleton3D:
	if model is Skeleton3D:
		return model
	var children := model.find_children("*", "Skeleton3D", true, false)
	return children.front() if not children.is_empty() else null


func socket(socket_name: StringName) -> Node3D:
	if socket_name == &"SwordSocket" and stone_armour:
		socket_name = &"StaffSocket"
	return _sockets.get(socket_name)


## Equip one prop per socket. Passing null clears it. The prop survives model swaps.
func attach_prop(prop_scene: PackedScene, socket_name: StringName = &"StaffSocket",
		prop_name: StringName = &"EquippedProp") -> Node3D:
	if socket_name == &"SwordSocket" and stone_armour:
		socket_name = &"StaffSocket"
	var anchor := socket(socket_name)
	if not anchor:
		return null
	var prop: Node3D
	if prop_scene:
		if not prop_scene.can_instantiate():
			return null
		var instance := prop_scene.instantiate()
		if not instance is Node3D:
			instance.free()
			return null
		prop = instance
	var previous: Node3D = _props.get(socket_name)
	_props.erase(socket_name)
	if is_instance_valid(previous):
		previous.free()
	if prop:
		prop.name = prop_name
		anchor.add_child(prop)
		var grip := prop.find_child("Grip", true, false) as Node3D
		if grip:
			var grip_in_prop := prop.global_transform.affine_inverse() * grip.global_transform
			prop.transform = grip_in_prop.affine_inverse()
		_props[socket_name] = prop
	_update_proxy_weapon_visibility()
	_sync_render_layers()
	return prop


func _update_proxy_weapon_visibility() -> void:
	if _proxy_weapon:
		_proxy_weapon.visible = not _props.has(&"StaffSocket")


func configure_render_layers(actor: Node3D, render_mask: int) -> void:
	_render_owner = actor
	render_layers = render_mask
	_sync_render_layers()


func _sync_render_layers() -> void:
	_apply_render_layers(_render_owner if is_instance_valid(_render_owner) else self, render_layers)


static func _apply_render_layers(node: Node, render_mask: int) -> void:
	if node is VisualInstance3D:
		node.layers = render_mask
	for child in node.get_children(true):
		_apply_render_layers(child, render_mask)


func _bind_socket(socket_name: StringName, fallback_bone: StringName) -> Node3D:
	var supplied := _model.find_child(String(socket_name), true, false) as Node3D
	if not supplied and socket_name == &"StaffSocket":
		var weapon_socket := "SwordSocket" if stone_armour else "WeaponSocket"
		supplied = _model.find_child(weapon_socket, true, false) as Node3D
	if supplied:
		return supplied
	var socket_bone := skeleton.find_bone(socket_name)
	var anchor := BoneAttachment3D.new()
	anchor.name = socket_name
	anchor.bone_name = skeleton.get_bone_name(socket_bone) if socket_bone >= 0 else (
		bone_map.get_skeleton_bone_name(fallback_bone)
	)
	skeleton.add_child(anchor)
	return anchor


func bone_track(profile_name: StringName) -> NodePath:
	var bone := bone_map.get_skeleton_bone_name(profile_name)
	return NodePath("%s:%s" % [get_path_to(skeleton), bone])


func _adapt_clip(clip: StringName, source: Animation, calibrated: bool, loop: bool) -> Animation:
	var adapted := Animation.new()
	adapted.length = source.length
	adapted.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	var names := {}
	var aliases := mixamo_names()
	for profile_name: StringName in aliases:
		var actual := bone_map.get_skeleton_bone_name(profile_name)
		if actual != &"":
			names[profile_name] = actual
			names[aliases[profile_name]] = actual
	var root_bone := bone_map.get_skeleton_bone_name(&"Root")
	var hips_bone := bone_map.get_skeleton_bone_name(&"Hips")
	for index in source.get_track_count():
		var path := source.track_get_path(index)
		var type := source.track_get_type(index)
		if path.get_subname_count() == 0 or not source.track_is_enabled(index) or source.track_get_key_count(index) == 0:
			continue
		var bone := path.get_concatenated_subnames()
		var actual: StringName = names.get(_bare_name(bone), bone)
		if actual == root_bone or skeleton.find_bone(actual) < 0:
			continue
		var target_path := NodePath("%s:%s" % [get_path_to(skeleton), actual])
		if type == Animation.TYPE_ROTATION_3D \
				or (calibrated and type == Animation.TYPE_POSITION_3D and actual == hips_bone):
			source.copy_track(index, adapted)
			adapted.track_set_path(adapted.get_track_count() - 1, target_path)
		elif type == Animation.TYPE_POSITION_3D and actual == hips_bone:
			# Shared libraries are imported with Normalize Position Tracks. Keep the
			# vertical excursion while the actor controller owns translation on the floor.
			var up := hips_up()
			var start: Vector3 = source.position_track_interpolate(index, 0.0)
			var rest := hips_rest_position()
			var track := adapted.add_track(Animation.TYPE_POSITION_3D)
			adapted.track_set_path(track, target_path)
			for key in source.track_get_key_count(index):
				var time := source.track_get_key_time(index, key)
				var offset := source.position_track_interpolate(index, time) - start
				adapted.position_track_insert_key(track, time, rest + up * offset.dot(up))
	if adapted.get_track_count() == 0:
		return null
	if TIMINGS.has(clip):
		var last := -1.0
		for beat in BEATS:
			if not source.has_marker(beat):
				return adapted
			var time := source.get_marker_time(beat)
			if time <= last or time < 0.0 or time >= source.length:
				return adapted
			last = time
		for beat in BEATS:
			adapted.add_marker(beat, source.get_marker_time(beat))
	return adapted


func hips_up() -> Vector3:
	var hips := skeleton.find_bone(bone_map.get_skeleton_bone_name(&"Hips"))
	var parent := skeleton.get_bone_parent(hips)
	var parent_basis := skeleton.get_bone_global_rest(parent).basis if parent >= 0 else Basis.IDENTITY
	return (parent_basis.inverse() * Vector3.UP).normalized()


func hips_rest_position() -> Vector3:
	var hips := skeleton.find_bone(bone_map.get_skeleton_bone_name(&"Hips"))
	return skeleton.get_bone_rest(hips).origin / skeleton.motion_scale


func _add_beats(clip: StringName, animation: Animation) -> void:
	var track := animation.add_track(Animation.TYPE_METHOD)
	animation.track_set_path(track, NodePath("."))
	var frames: Array = TIMINGS[clip]
	for index in BEATS.size():
		var beat := BEATS[index]
		var time := animation.get_marker_time(beat) if animation.has_marker(beat) else (
			animation.length * float(frames[index]) / float(frames.back() + 1)
		)
		if not animation.has_marker(beat):
			animation.add_marker(beat, time)
		animation.track_insert_key(track, time, {"method": &"_on_beat", "args": [clip, beat]})


func _on_beat(clip: StringName, beat: StringName) -> void:
	if animation_player.current_animation == clip:
		emit_signal(beat)


func play_clip(clip: StringName, blend := 0.0) -> void:
	animation_player.play(clip, blend)


func hold_animation(seconds: float) -> void:
	if seconds <= 0.0:
		return
	if _hold_left <= 0.0:
		_resume_speed = animation_player.speed_scale
	animation_player.speed_scale = 0.0
	_hold_left = maxf(_hold_left, seconds)


func step(delta: float) -> void:
	if _footing: _footing.restore()
	var dt := delta
	if _hold_left > 0.0:
		var held := minf(delta, _hold_left)
		_hold_left -= held
		delta -= held
		if _hold_left <= 0.000001:
			_hold_left = 0.0
			animation_player.speed_scale = _resume_speed
	if delta > 0.0:
		animation_player.advance(delta)
	if _footing and animation_player.current_animation in [&"idle",&"move"]:
		_footing.place(get_parent(),dt)
