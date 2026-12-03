extends SceneTree
## Godot 4.5.1, --headless --path game --fixed-fps 60 --script res://runtime/courtyard_actors/test_courtyard_actors.gd

const Mage = preload("res://runtime/courtyard_actors/CourtyardMage.tscn")
const Knight = preload("res://runtime/courtyard_actors/StoneKnight.tscn")
const Rig = preload("res://runtime/courtyard_actors/humanoid_rig_adapter.gd")
const WORKBENCH_PATH := "res://art_lab/asset_viewer/CourtyardWorkbench.tscn"
const STEP := 1.0 / 60.0

class ContactProbe extends RefCounted:
	var weights := {}

	func character_contact(body: CharacterBody3D, mass_kg: float, _point: Vector3, _normal: Vector3) -> void:
		weights[body.name] = mass_kg

var _checks := {}
var _frame := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool) -> void:
	_checks[label] = ok
	if not ok:
		printerr("COURTYARD FAIL ", label)


func _ticks(count: int) -> void:
	for index in count:
		await physics_frame


func _floor() -> StaticBody3D:
	var floor := StaticBody3D.new()
	floor.position.y = -0.5
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(36, 1, 36)
	collision.shape = shape
	floor.add_child(collision)
	return floor


func _test_clock(mage: CharacterBody3D) -> void:
	mage.set_physics_process(false)
	var release_frames: Array[int] = []
	var received: Array[StringName] = []
	var aim := Vector3(5, 0, -3)
	mage.cast_window.connect(func(beat: StringName, _point: Vector3): received.append(beat))
	mage.cast_requested.connect(func(point: Vector3):
		if point == aim:
			release_frames.append(_frame)
	)
	_check("cast window rejects retrigger", mage.begin_cast(aim) and not mage.begin_cast(aim))
	for frame in range(1, 80):
		_frame = frame
		mage.rig.step(STEP)
		if frame == 47:
			_check("no early commit", release_frames.is_empty())
	_check("all cast beats in order", received == Rig.BEATS)
	_check("one release on frame 48", release_frames == [48])
	_check("cast recovers", mage.begin_cast(aim))
	for frame in 80:
		mage.rig.step(STEP)
	mage.set_physics_process(true)


func _mixamo_model(rig: Rig) -> PackedScene:
	var model := Skeleton3D.new()
	var aliases := Rig.mixamo_names()
	for index in rig.skeleton.get_bone_count():
		var name_in_profile := rig.skeleton.get_bone_name(index)
		var raw: StringName = aliases.get(name_in_profile, name_in_profile)
		model.add_bone(StringName("mixamorig_%s" % raw))
		if rig.skeleton.get_bone_parent(index) >= 0:
			model.set_bone_parent(index, rig.skeleton.get_bone_parent(index))
		model.set_bone_rest(index, rig.skeleton.get_bone_rest(index))
	for profile_name in aliases:
		if model.find_bone(StringName("mixamorig_%s" % aliases[profile_name])) < 0:
			model.add_bone(StringName("mixamorig2_%s" % aliases[profile_name]))
	var mesh := MeshInstance3D.new()
	mesh.name = &"ImportedBody"
	mesh.mesh = BoxMesh.new()
	mesh.layers = 16
	model.add_child(mesh)
	mesh.owner = model
	model.reset_bone_poses()
	var packed := PackedScene.new()
	packed.pack(model)
	model.free()
	return packed


func _test_hot_swap(mage: CharacterBody3D) -> void:
	mage.set_physics_process(false)
	var rig: Rig = mage.rig
	var model := _mixamo_model(rig)
	var clip := Animation.new()
	clip.length = 1.5
	var track := clip.add_track(Animation.TYPE_ROTATION_3D)
	clip.track_set_path(track, NodePath("%ImportedSkeleton:mixamorig_RightForeArm"))
	clip.rotation_track_insert_key(track, 0.0, Quaternion.IDENTITY)
	clip.rotation_track_insert_key(track, 0.5, Quaternion(Vector3.RIGHT, 0.9))
	for index in Rig.BEATS.size():
		clip.add_marker(Rig.BEATS[index], [1, 18, 30, 36, 75][index] * STEP)
	var library := AnimationLibrary.new()
	library.add_animation(&"cast", clip)
	_check("proxy can be swapped for a Mixamo scene", rig.set_assets(model, library) == OK)
	var profile_to_mixamo := Rig.mixamo_names()
	var profile_names_ok := profile_to_mixamo.size() == 52
	for profile_name in profile_to_mixamo:
		var mapped := String(rig.bone_map.get_skeleton_bone_name(profile_name))
		profile_names_ok = profile_names_ok and rig.bone_map.profile.find_bone(profile_name) >= 0
		profile_names_ok = profile_names_ok and mapped.ends_with("_" + profile_to_mixamo[profile_name])
	_check("all 52 Mixamo body and finger bones mapped", profile_names_ok)
	var staff := rig.socket(&"StaffSocket") as BoneAttachment3D
	var cloak := rig.socket(&"CloakAnchor") as BoneAttachment3D
	_check("staff and cloak sockets follow mapped bones", staff != null and cloak != null
		and staff.bone_name == "mixamorig_RightHand" and cloak.bone_name == "mixamorig_Spine2")

	var imported_release: Array[int] = []
	rig.commit_release.connect(func(): imported_release.append(_frame))
	_check("imported cast starts", mage.begin_cast(Vector3.FORWARD))
	_check("hot swap waits for active action", rig.set_assets(null, null) == ERR_BUSY)
	for frame in range(1, 31):
		_frame = frame
		rig.step(STEP)
	var forearm := rig.skeleton.find_bone(&"mixamorig_RightForeArm")
	_check("imported motion and frame-30 marker survive remapping", imported_release == [30]
		and is_equal_approx(rig.skeleton.get_bone_pose_rotation(forearm).get_angle(), 0.9))
	for frame in 72:
		rig.step(STEP)
	_check("return to proxy without replacing the actor", rig.set_assets(null, null) == OK)
	mage.set_physics_process(true)


func _prop_fixture() -> PackedScene:
	var prop := Node3D.new()
	var nested := Node3D.new()
	prop.add_child(nested)
	nested.owner = prop
	var grip := Marker3D.new()
	grip.name = &"Grip"
	grip.position = Vector3(0.11, -0.23, 0.15)
	grip.rotation.y = 0.3
	nested.add_child(grip)
	grip.owner = prop
	var piece := MeshInstance3D.new()
	piece.mesh = BoxMesh.new()
	piece.layers = 16
	nested.add_child(piece)
	piece.owner = prop
	var packed := PackedScene.new()
	packed.pack(prop)
	prop.free()
	return packed


func _all_visual_layers(node: Node, expected: int) -> bool:
	var visuals := node.find_children("*", "VisualInstance3D", true, false)
	return not visuals.is_empty() and visuals.all(
		func(visual: VisualInstance3D): return visual.layers == expected
	)


func _test_equipment(mage: CharacterBody3D, knight: CharacterBody3D) -> void:
	_check("proxy actors use the correct render layers", _all_visual_layers(mage, 3)
		and _all_visual_layers(knight, 1))
	var item := _prop_fixture()
	var added_mesh := MeshInstance3D.new()
	added_mesh.mesh = BoxMesh.new()
	mage.add_child(added_mesh)
	var mage_socket: Node3D = mage.rig.socket(&"StaffSocket")
	var old_staff: Node3D = mage.attach_prop(item)
	var grip := old_staff.find_child("Grip", true, false) as Marker3D
	_check("staff attaches and authored Grip aligns to the socket", old_staff.get_parent() == mage_socket
		and grip.global_transform.is_equal_approx(mage_socket.global_transform)
		and _all_visual_layers(old_staff, 3)
		and added_mesh.layers == 3
		and not mage_socket.get_node("ProxyWeapon").visible)
	added_mesh.free()
	var sword: Node3D = knight.attach_prop(item, &"StaffSocket", &"Greatsword")
	_check("knight sword stays on layer 1", sword.get_parent() == knight.rig.socket(&"StaffSocket")
		and sword.name == &"Greatsword" and _all_visual_layers(sword, 1))
	var bad_root := Node.new()
	var invalid := PackedScene.new()
	invalid.pack(bad_root)
	bad_root.free()
	_check("invalid swap keeps the mounted weapon", mage.attach_prop(item, &"UnknownSocket") == null
		and mage.attach_prop(invalid) == null and old_staff.get_parent() == mage_socket)
	var replacement: Node3D = mage.attach_prop(item, &"StaffSocket", &"NewStaff")
	_check("replacing the prop removes the old instance", not is_instance_valid(old_staff)
		and replacement.get_parent() == mage_socket and replacement.name == &"NewStaff")
	var mage_model := _mixamo_model(mage.rig)
	var knight_model := _mixamo_model(knight.rig)
	_check("both imported models and their retained props inherit actor masks",
		mage.rig.set_assets(mage_model, null) == OK and knight.rig.set_assets(knight_model, null) == OK
		and replacement.get_parent() == mage.rig.socket(&"StaffSocket")
		and sword.get_parent() == knight.rig.socket(&"StaffSocket")
		and _all_visual_layers(mage, 3) and _all_visual_layers(knight, 1))
	_check("returning to proxy keeps equipment and clearing restores proxy weapons",
		mage.rig.set_assets(null, null) == OK and knight.rig.set_assets(null, null) == OK
		and replacement.get_parent() == mage.rig.socket(&"StaffSocket")
		and not mage.rig.socket(&"StaffSocket").get_node("ProxyWeapon").visible
		and mage.attach_prop(null) == null and knight.attach_prop(null) == null
		and not is_instance_valid(replacement) and not is_instance_valid(sword)
		and mage.rig.socket(&"StaffSocket").get_node("ProxyWeapon").visible
		and knight.rig.socket(&"StaffSocket").get_node("ProxyWeapon").visible)


func _test_movement(mage: CharacterBody3D) -> void:
	mage.player_controlled = true
	var start := mage.position
	Input.action_press(&"move_right")
	await _ticks(2)
	_check("mage accelerates towards directional input", mage.velocity.x > 0.0 and mage.velocity.x < 1.0)
	await _ticks(16)
	_check("mage moves and faces input without a pointer", mage.position.x > start.x + 0.35 and mage.facing.x > 0.95)
	Input.action_press(&"dodge")
	await _ticks(2)
	Input.action_release(&"dodge")
	_check("dodge switches to the roll clip", mage.rig.animation_player.current_animation == &"dodge")
	Input.action_release(&"move_right")
	var roll_start := mage.position
	await _ticks(18)
	_check("dodge keeps moving after releasing directional input", mage.position.x > roll_start.x + 0.8)
	await _ticks(40)
	_check("mage returns to idle after the roll", mage.rig.animation_player.current_animation == &"idle")
	mage.player_controlled = false


func _test_knight(knight: CharacterBody3D, arena: Node3D) -> void:
	var target := Marker3D.new()
	target.position = knight.position + Vector3(0.0, 0.0, -3.3)
	arena.add_child(target)
	var states: Array[StringName] = []
	knight.state_changed.connect(func(next: StringName): states.append(next))
	knight.target = target
	await _ticks(220)
	_check("slow cleave progresses from approach to recovery", states.slice(0, 5) == [
		&"approach", &"windup", &"heavy_cleave", &"recovery", &"idle",
	])
	knight.target = null
	await _ticks(4)
	var origin := knight.position
	var clock: AnimationPlayer = knight.rig.animation_player
	knight.apply_world_impulse(Vector3(880, 0, 0), origin + Vector3.UP, 125.0)
	_check("heavy impulse breaks poise", knight.state == &"staggered" and knight.poise == 0.0)
	_check("hitstop sets only local speed to zero", clock.speed_scale == 0.0 and Engine.time_scale == 1.0)
	await _ticks(2)
	_check("animation stays paused while the body moves", clock.speed_scale == 0.0 and
		is_zero_approx(clock.current_animation_position) and knight.position.x > origin.x + 0.10)
	await _ticks(1)
	_check("50 ms hitstop expires on the third 60 Hz tick", clock.speed_scale == 1.0 and
		is_zero_approx(clock.current_animation_position))
	await _ticks(14)
	_check("knight slides by a measurable distance", knight.position.x > origin.x + 0.6)
	_check("animation speed resumes without changing time scale", clock.speed_scale == 1.0
		and clock.current_animation_position > 0.18 and Engine.time_scale == 1.0)
	_check("single heavy hit holds the knight in the kneeling clip", clock.current_animation == &"poise_break")
	await _ticks(142)
	_check("stagger recovers with full poise", knight.state == &"idle" and knight.poise == knight.max_poise)
	var breaks: Array[Vector3] = []
	knight.staggered.connect(func(point: Vector3): breaks.append(point))
	knight.apply_world_impulse(Vector3.ZERO, origin, knight.max_poise * 0.6)
	knight.apply_world_impulse(Vector3.ZERO, origin, knight.max_poise * 0.6)
	_check("accumulated small contacts use the short stagger", clock.current_animation == &"stagger")
	_check("a confirmed break upgrades the stagger", knight.trigger_poise_break(origin) and clock.current_animation == &"poise_break")
	_check("the same poise loss produces one transition", not knight.trigger_poise_break(origin) and breaks == [origin])
	await _ticks(150)
	target.free()


func _test_channel_and_tiers(mage: CharacterBody3D) -> void:
	var aim := Vector3(2, 1, -3)
	var receipts: Array[Vector3] = []
	var collect := func(point: Vector3): receipts.append(point)
	mage.cast_requested.connect(collect)
	_check("T1 accepted and T3 cannot replace a moving cast", mage.begin_cast(aim, 1) and not mage.begin_cast(aim, 3))
	await _ticks(32)
	_check("T1 releases once in half a second", receipts == [aim] and mage._action == &"")
	_check("T3 starts", mage.begin_cast(aim, 3))
	await _ticks(133)
	_check("T3 still winding up", receipts.size() == 1 and mage._action == &"cast_t3_ritual")
	await _ticks(48)
	_check("T3 finishes and releases once", receipts == [aim, aim] and mage._action == &"")
	_check("begin sustained channel", mage.begin_channel(aim))
	await _ticks(206)
	_check("channel loops without delivery", receipts.size() == 2 and mage._action == &"channel_loop")
	_check("release channel once", mage.end_channel() and not mage.end_channel())
	await _ticks(16)
	_check("a delivered release cannot be cancelled", receipts.size() == 3 and not mage.interrupt_channel())
	await _ticks(32)
	_check("release returns to locomotion with one commit", mage._action == &"" and receipts.size() == 3)
	_check("interrupt a second channel", mage.begin_channel(aim) and mage.interrupt_channel() and not mage.end_channel())
	await _ticks(60)
	_check("interruption does not release", receipts.size() == 3 and mage._action == &"")
	mage.begin_channel(aim)
	mage.end_channel()
	await _ticks(5)
	_check("release can be interrupted before the commit", mage.interrupt_channel())
	await _ticks(60)
	_check("cancelled release has no delivery", receipts.size() == 3 and mage._action == &"")
	mage.cast_requested.disconnect(collect)


func _test_workbench() -> void:
	if not FileAccess.file_exists(WORKBENCH_PATH):
		print("COURTYARD ACTORS INFO Workbench integration requires CourtyardWorkbench.tscn")
		return
	var workbench := load(WORKBENCH_PATH) as PackedScene
	if workbench == null:
		_check("workbench scene loads", false)
		return
	var lab := workbench.instantiate()
	var workbench_script = lab.get_script()
	if workbench_script == null:
		_check("workbench script loads", false)
		lab.free()
		return
	root.add_child(lab)
	var slice_exists := ResourceLoader.exists(workbench_script.SLICE, "PackedScene")
	_check("workbench adopts loaded stage and spawns both actors", lab.stage != null
		and lab.stage_path in [workbench_script.SLICE, workbench_script.GREYBOX]
		and lab.stage_path == (workbench_script.SLICE if slice_exists else workbench_script.GREYBOX)
		and lab.mage.mass == 75.0 and lab.knight.mass == 220.0
		and lab.camera.projection == Camera3D.PROJECTION_PERSPECTIVE)
	if not lab.stage:
		lab.free()
		return
	_check("baseline preset loads", lab.load_preset(workbench_script.BASELINE_NAME) == OK)
	var sliders: Array[Node] = lab.panel.find_children("*", "HSlider", true, false)
	_check("all eight tuning sliders mount", sliders.size() == 8)
	(sliders[0] as HSlider).value = 4.2
	(sliders[4] as HSlider).value = 2.0
	var values: Dictionary = lab.settings()
	_check("slider values reach the actual lights", is_equal_approx(lab.moonlight.light_energy, 4.2)
		and is_equal_approx(lab.mage.follow_light.light_energy, 2.0))
	var temp_name := "test_roundtrip_%d" % OS.get_process_id()
	var saved: Error = lab.save_preset(temp_name)
	var reset: Error = lab.load_preset(workbench_script.BASELINE_NAME)
	var loaded: Error = lab.load_preset(temp_name)
	_check("JSON preset survives a disk roundtrip", saved == OK and reset == OK and loaded == OK
		and lab.settings() == values and is_equal_approx(lab.moonlight.light_energy, 4.2))
	var path := "%s/%s.json" % [workbench_script.PRESETS, temp_name]
	var invalid := FileAccess.open(path, FileAccess.WRITE)
	if invalid:
		invalid.store_string('{"version":1,"settings":{"moonlight":99}}')
		invalid.close()
	_check("invalid preset cannot partially change the scene", lab.load_preset(temp_name) == ERR_INVALID_DATA
		and lab.settings() == values and lab.save_preset("../unsafe") == ERR_INVALID_PARAMETER)
	_check("roundtrip fixture removed", DirAccess.remove_absolute(path) == OK)
	await _ticks(12)
	if lab.stage_path == workbench_script.GREYBOX:
		_check("greybox fallback supports both bodies", lab.mage.is_on_floor() and lab.knight.is_on_floor())
	lab.mage.begin_cast(lab.knight.global_position)
	await _ticks(49)
	_check("workbench cast beat hands the light to the spell", lab.spell_light.visible
		and lab.moonlight.light_energy < values["moonlight"])
	await _ticks(20)
	_check("workbench restores moonlight after the flash", not lab.spell_light.visible
		and is_equal_approx(lab.moonlight.light_energy, values["moonlight"]))
	lab.free()


func _test_ual_assets(arena: Node3D) -> void:
	Rig.register_character_texture_uids()
	for role in ["mage", "stone_knight"]:
		var knight: bool = role == "stone_knight"
		var body = Knight.instantiate() if knight else Mage.instantiate()
		body.position = Vector3(0, 0.02, 0)
		if not knight:
			body.apply_external_wind(Vector3.UP * 20.0)
		arena.add_child(body)
		body.set_physics_process(false)
		var rig: Rig = body.rig
		var scene := load(Rig.CHARACTER_DIR + role + ".glb") as PackedScene
		var action: StringName = &"heavy_cleave" if knight else &"cast"
		var last: StringName = &"stagger" if knight else &"dodge"
		var names := [&"idle", &"move", action, last]
		var loaded := rig.set_assets(scene, null) == OK and rig.motion_source == Rig.UAL_SOURCE
		_check(role + " automatically loads all four native UAL motions", loaded
			and names.all(func(clip): return rig.animation_player.has_animation(clip)))
		if not loaded:
			body.free()
			continue
		if not knight and rig.cloth:
			_check("pre-ready wind reaches the mounted native garment", rig.cloth.external_force.is_equal_approx(Vector3.UP * 1.8))
			body.apply_external_wind(Vector3(NAN,0.0,0.0))
			_check("invalid field sample preserves finite wind", rig.cloth.external_force.is_equal_approx(Vector3.UP * 1.8))
			body.apply_external_wind(Vector3.ZERO)
			_check("withdrawn wind clears the external force", rig.cloth.external_force.is_zero_approx())
		var invalid := AnimationLibrary.new()
		_check(role + " rejects a replacement library without native provenance",
			rig.set_assets(scene, invalid) == ERR_INVALID_DATA and rig.motion_source == Rig.UAL_SOURCE)
		var event_frames := {}
		var tick := [0]
		for beat in Rig.BEATS:
			rig.connect(beat, func(): event_frames[beat] = tick[0])
		var animation := rig.animation_player.get_animation(action)
		var marks: Array = Rig.TIMINGS[action]
		var locations_ok := true
		for i in Rig.BEATS.size():
			locations_ok = locations_ok and animation.has_marker(Rig.BEATS[i]) and is_equal_approx(
				animation.get_marker_time(Rig.BEATS[i]), float(marks[i]) / 60.0)
		rig.play_clip(action)
		for i in range(1, int(marks.back()) + 2):
			tick[0] = i
			rig.step(STEP)
		_check(role + " delivers all five native animation beats on schedule", locations_ok and
			Rig.BEATS.all(func(beat): return event_frames.get(beat) == marks[Rig.BEATS.find(beat)]))
		body.free()


func _run() -> void:
	_check("Godot 4.5.1 and Jolt", Engine.get_version_info().hex == 0x040501
		and ProjectSettings.get_setting("physics/3d/physics_engine") == "Jolt Physics")
	var arena := Node3D.new()
	root.add_child(arena)
	var floor := _floor()
	var contacts := ContactProbe.new()
	floor.set_meta("mechanical_support", contacts)
	arena.add_child(floor)
	var mage := Mage.instantiate()
	var knight := Knight.instantiate()
	mage.player_controlled = false
	mage.position = Vector3(-4, 0.02, 0)
	knight.position = Vector3(4, 0.02, 0)
	arena.add_child(mage)
	arena.add_child(knight)
	_check("mage scene mass, height and shadowless light", mage.mass == 75.0
		and is_equal_approx(mage.get_node("CollisionShape3D").shape.height, 1.80)
		and not mage.follow_light.shadow_enabled)
	_check("knight scene mass, height and poise", knight.mass == 220.0
		and is_equal_approx(knight.get_node("CollisionShape3D").shape.height, 2.20) and knight.max_poise == 120.0)
	await _ticks(12)
	_check("native support receives both real masses", contacts.weights == {"CourtyardMage": 75.0, "StoneKnight": 220.0})
	_test_clock(mage)
	_test_hot_swap(mage)
	_test_equipment(mage, knight)
	await _test_movement(mage)
	await _test_knight(knight, arena)
	await _test_channel_and_tiers(mage)
	_test_ual_assets(arena)
	arena.free()
	await _test_workbench()
	print("COURTYARD ACTORS RESULT ", JSON.stringify(_checks))
	quit(1 if _checks.values().has(false) else 0)
