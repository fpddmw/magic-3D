extends SceneTree
## Headless and Metal runs share the same input-driven route and checks.
const COURT = preload("CourtyardSlice.tscn")
const LAB = preload("res://art_lab/asset_viewer/CourtyardWorkbench.tscn")
const Mixer = preload("res://art_kit/environment/S14.gd")
const MOVES := [&"move_left", &"move_right", &"move_forward", &"move_back"]
const STEP_HZ := 60
const WATER_Z := 5.9
const NORTH := Vector3(0.0, 0.0, -8.18)

var court
var output: String
var native := false
var opening_frame := 0
var checks := {}
var readings := {}
var perf := {}


func _initialize() -> void:
	run.call_deferred()


func check(label: String, passed: bool) -> void:
	checks[label] = passed
	if not passed:
		push_error("COURTYARD CHECK: " + label)


func ticks(count: int) -> void:
	for tick in count:
		await physics_frame


func until(condition: Callable, limit: int) -> bool:
	for tick in limit:
		if condition.call():
			return true
		await physics_frame
	return bool(condition.call())


func pace(seconds: float) -> void:
	await ticks(maxi(0, roundi(seconds * STEP_HZ) - (Engine.get_physics_frames() - opening_frame)))


func vec(value: Vector3) -> Array[float]:
	return [value.x, value.y, value.z]


func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	root.push_input(event, true)
	var release := event.duplicate() as InputEventKey
	release.pressed = false
	root.push_input(release, true)


func aim_button(point: Vector3) -> void:
	var event := InputEventMouseButton.new()
	event.position = court.lens.camera.unproject_position(point)
	event.button_index = MOUSE_BUTTON_RIGHT
	event.pressed = true
	root.push_input(event, true)
	var release := event.duplicate() as InputEventMouseButton
	release.pressed = false
	root.push_input(release, true)


func set_drive(direction: Vector3) -> void:
	var axis: Vector3 = court.lens.camera.global_basis.x.slide(Vector3.UP).normalized()
	var across := direction.dot(axis)
	var forward := -direction.dot(axis.cross(Vector3.UP))
	var values := [-across, across, forward, -forward]
	for i in MOVES.size():
		if values[i] > 0.01:
			Input.action_press(MOVES[i], minf(values[i], 1.0))
		else:
			Input.action_release(MOVES[i])


func walk(goal: Vector3, limit := 360, record_bridge := false, minimum_drive := 0.0) -> bool:
	for tick in limit:
		var offset: Vector3 = (goal - court.mage.global_position).slide(Vector3.UP)
		if offset.length() < 0.16:
			break
		var speed := clampf(offset.length() * 1.65, minimum_drive, 1.0)
		set_drive(offset.normalized() * speed)
		await physics_frame
		if record_bridge and not readings.has("ice_crossing_frame_m") and court.mage.is_on_floor() \
				and absf(court.mage.global_position.x - court.WATER_BED.x) < 0.23 and court.law.support_samples > 0:
			readings.ice_crossing_frame_m = vec(court.mage.global_position)
			await shot("walk_06_ice")
	set_drive(Vector3.ZERO)
	await ticks(11)
	var arrival: Vector3 = (goal - court.mage.global_position).slide(Vector3.UP)
	if arrival.length() >= 0.27:
		print("WALK stopped at ", court.mage.global_position, " toward ", goal)
	return arrival.length() < 0.27


func walk_nave(goal: Vector3) -> bool:
	# The field may drop a boulder in the aisle. Plan against the current Jolt
	# bodies, then drive every waypoint through the Mage's normal inputs.
	const STEP := 0.4
	const ORIGIN := Vector2(-4.8, -7.4)
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(0, 0, 22, 26)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.46
	capsule.height = 1.72
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.exclude = [court.mage.get_rid()]
	var space: PhysicsDirectSpaceState3D = court.get_world_3d().direct_space_state
	for y in grid.region.size.y:
		for x in grid.region.size.x:
			var cell := Vector2i(x, y)
			var point := ORIGIN + Vector2(cell) * STEP
			query.transform.origin = Vector3(point.x, 0.90, point.y)
			grid.set_point_solid(cell, not space.intersect_shape(query, 1).is_empty())
	var foot: Vector3 = court.mage.global_position
	var start := Vector2i(((Vector2(foot.x, foot.z) - ORIGIN) / STEP).round())
	var finish := Vector2i(((Vector2(goal.x, goal.z) - ORIGIN) / STEP).round())
	if not grid.region.has_point(start) or not grid.region.has_point(finish):
		return false
	grid.set_point_solid(start, false)
	var route := grid.get_id_path(start, finish)
	if route.is_empty():
		return false
	for i in range(1, route.size()):
		if i + 1 < route.size() and route[i] - route[i - 1] == route[i + 1] - route[i]:
			continue
		var point := ORIGIN + Vector2(route[i]) * STEP
		var waypoint := Vector3(point.x, 0.0, point.y)
		if not await walk(waypoint, 80, false, 0.65) and waypoint.distance_to(court.mage.global_position) > 0.40:
			return false
	return true


func place_knight_by_walking(destination := Vector3.INF) -> bool:
	# Stage the original blade lanes using the real knight approach controller.
	# This waypoint is a test cue so the actor arrives in the signed composition.
	var mark := Marker3D.new()
	court.add_child(mark)
	var goal: Vector3 = destination if destination.is_finite() else court.get_node("KnightSpawn").global_position
	court.knight.target = mark
	for tick in 450:
		var offset: Vector3 = (goal - court.knight.global_position).slide(Vector3.UP)
		if offset.length() < 0.20:
			break
		mark.global_position = goal + offset.normalized() * 2.26
		await physics_frame
	court.knight.target = null
	mark.free()
	await ticks(21)
	return court.knight.global_position.distance_to(goal) < 0.40


func shot(name: String) -> void:
	if not native:
		return
	await RenderingServer.frame_post_draw
	var picture := root.get_texture().get_image()
	if name.begins_with("walk_"):
		if not readings.has("frames"):
			readings.frames = {}
		readings.frames[name] = float(Engine.get_physics_frames() - opening_frame) / STEP_HZ
	check("1080p image " + name, picture.get_size() == Vector2i(1920, 1080)
		and picture.save_png(output.path_join(name + ".png")) == OK)


func run() -> void:
	var arguments := OS.get_cmdline_user_args()
	if arguments.is_empty() and DisplayServer.get_name() == "headless":
		arguments = PackedStringArray(["headless", ".local/courtyard_build/arsenal_v0_4/walk-headless"])
	if arguments.size() != 2 or arguments[0] not in ["headless", "metal", "metal-walkthrough", "atoms-proof"]:
		printerr("Usage: -- headless|metal|metal-walkthrough|atoms-proof <output-directory>")
		quit(2)
		return
	native = DisplayServer.get_name() != "headless"
	output = arguments[1]
	if not output.is_absolute_path() and not output.begins_with("res://") and not output.begins_with("user://"):
		output = ProjectSettings.globalize_path("res://../" + output)
	DirAccess.make_dir_recursive_absolute(output)
	if native:
		root.grab_focus()
		check("native 1080p Metal uncapped", RenderingServer.get_current_rendering_driver_name() == "metal"
			and RenderingServer.get_current_rendering_method() == "forward_plus"
			and root.get_visible_rect().size == Vector2(1920, 1080) and root.scaling_3d_scale == 1.0
			and DisplayServer.window_get_vsync_mode() == DisplayServer.VSYNC_DISABLED and Engine.max_fps == 0
			and "--fixed-fps" not in OS.get_cmdline_args())
		if arguments[0] == "metal":
			await native_evidence()
	if arguments[0] == "atoms-proof":
		await spatial_atoms()
	else:
		await walkthrough()
		await workbench_test()
		if not native:
			await cast_hooks_test()
	var report := {"passed": not checks.values().has(false), "check_count": checks.size(),
		"checks": checks, "walkthrough": readings}
	write_json("courtyard_atoms_audit.json" if arguments[0] == "atoms-proof" else "courtyard_slice_audit.json", report)
	print("COURTYARD ", checks.values().count(true), "/", checks.size(), " checks")
	quit(0 if report.passed else 1)


func write_json(name: String, value: Dictionary) -> void:
	var file := FileAccess.open(output.path_join(name), FileAccess.WRITE)
	file.store_string(JSON.stringify(value, "  ") + "\n")


func cast_hooks_test() -> void:
	await _atom_fixture()
	# A concurrent headless checkout may retain the pre-cloth editor import.
	# Exercise the same production rig against the new GLB in memory in that case.
	var garment_from_source := not is_instance_valid(court.mage.rig.cloth)
	if garment_from_source:
		_mount_source_garment()
	readings.cast_hook_garment_from_source = garment_from_source
	var point: Vector3 = court.mage.global_position + Vector3(1.6, 0.0, -0.8)
	point.y = 0.0
	var instant = load("res://art_kit/spells/recipes/b1.tres").duplicate()
	for tier in [1, 2, 3]:
		instant.tier = tier
		var clip: StringName = court.mage.CAST_TIERS[tier]
		check("courtyard passes T%d to actor clip %s" % [tier, clip], court.cast_presentation(instant, point)
			and court.mage.rig.animation_player.current_animation == clip)
		court.interrupt_spell()
		check("T%d can interrupt its windup" % tier, court.mage._action == &"" and court.stage.spec == null)
		await ticks(2)

	var voices := {}
	court.spell_audio.voice_started.connect(func(cue: StringName, event: StringName, voice: AudioStreamPlayer3D):
		var stream := voice.stream as AudioStreamWAV
		var bus_index := AudioServer.get_bus_index(voice.bus)
		voices[event] = {"cue": String(cue), "file": stream.resource_path, "bus": String(voice.bus),
			"playing": voice.playing, "nonzero_samples": _has_wave_data(stream.data),
			"has_s14_route": _audio_has_environment_send(bus_index), "position": vec(voice.global_position)})
	var commits: Array[Vector3] = []
	court.mage.cast_requested.connect(func(at: Vector3): commits.append(at))
	var stage_commits: Array[StringName] = []
	court.stage.cast_release.connect(func(cast): stage_commits.append(cast.family))
	check("held F03 opens channel_loop", court.start_spell(&"f03", point, true)
		and court.channel_live() and court.mage.rig.animation_player.current_animation == &"channel_loop")
	await ticks(24)
	check("holding a charge never commits or launches a front", commits.is_empty() and stage_commits.is_empty()
		and court.law.fired_at < 0.0 and not voices.has(&"launch"))
	court.end_channel()
	check("charge release starts actor release clip before committing", await until(func():
		return court.mage.rig.animation_player.current_animation == &"channel_release", 5)
		and commits.is_empty() and stage_commits.is_empty())
	check("release marker submits one aimed actor and one stage commit", await until(func(): return court.law.fired_at >= 0.0, 30)
		and commits == [point] and stage_commits == [&"F03"])
	check("the live front pushes wind into the mage rig", await until(func(): return court.mage.rig._wind.length() > 0.1, 20)
		and court.mage.rig._wind.dot(court.heading) < 0.0 and is_instance_valid(court.mage.rig.cloth)
		and court.mage.rig.cloth.external_force.is_equal_approx(court.mage.rig._wind))
	check("charge settles and clears the cloak gust", await until(func(): return not court.stage.spec and court.mage._action == &"", 240)
		and court.mage.rig._wind.is_zero_approx() and stage_commits.size() == 1)

	check("a held charge can start again", court.start_spell(&"f03", point, true))
	await ticks(22)
	court.end_channel()
	await until(func(): return court.mage._action == &"channel_release", 5)
	court.interrupt_spell()
	check("pre-commit charge release changes to channel_interrupted", court.mage.rig.animation_player.current_animation == &"channel_interrupted"
		and await until(func(): return court.mage._action == &"", 90)
		and commits.size() == 1 and stage_commits.size() == 1 and court.law.fired_at < 0.0)

	check("sustained T3 loops on the mage and pulls the cloak toward the live locus", court.start_spell(&"t3", point)
		and court.mage.rig.animation_player.current_animation == &"channel_loop"
		and await until(func(): return is_instance_valid(court.law.field) and court.mage.rig._wind.length() > 0.1, 120)
		and court.mage.rig._wind.dot(court.law.field.global_position - court.mage.global_position) > 0.0)
	court.interrupt_spell()
	check("interrupted sustained cast stops the field, clears wind and plays its interruption", court.mage._action == &"channel_interrupted"
		and await until(func(): return court.mage._action == &"", 180)
		and not is_instance_valid(court.law.field) and court.mage.rig._wind.is_zero_approx())

	check("arsenal gravity holds and pulls the cloak toward the funded well", court.start_spell(&"gravity_horizon_ritual", point)
		and await until(func(): return is_instance_valid(court.law.arsenal.well) and court.mage.rig._wind.length() > 0.1, 75)
		and court.stage.channel_status().committed
		and court.mage.rig._wind.dot(court.law.arsenal.well.global_position - court.mage.global_position) > 0.0)
	var release_count := stage_commits.size()
	court.end_channel()
	check("successful sustained release plays recovery without a second stage commit", court.mage._action == &"channel_release"
		and await until(func(): return not court.stage.spec and court.mage._action == &"", 110)
		and stage_commits.size() == release_count and court.law.audit.get("channel_end_reason") == "released")
	var reopened: bool = court.start_spell(&"zero_g_lift", point)
	court.end_channel("unavailable")
	check("unavailable hold retires without a recovery marker or a release", reopened and court.stage.spec == null
		and court.mage._action == &"channel_interrupted"
		and await until(func(): return court.mage._action == &"", 90) and stage_commits.size() == release_count)

	check("an authored DSL cast reaches the actual spell stage", court.cast_dsl("res://data/magic_v0_3/recipes/pressure_wind.json", point))
	check("authored spell cues play imported sounds on both mix paths", await until(func():
		return voices.has(&"low_rise") and voices.has(&"air_release"), 130)
		and voices[&"low_rise"].bus == "Foundation" and voices[&"air_release"].bus == "Vault")
	await until(func(): return not court.stage.spec and court.mage._action == &"", 240)

	# Two small hits empty poise. Courtyard upgrades the short stagger only when
	# the Stage receives the confirmed actor contact, without counting twice.
	if court.start_spell(&"b1", point):
		var hit: Vector3 = court.knight.global_position + Vector3.UP
		var before: int = court.poise_breaks
		court.knight.apply_world_impulse(Vector3.ZERO, hit, court.knight.max_poise * 0.6)
		court.knight.apply_world_impulse(Vector3.ZERO, hit, court.knight.max_poise * 0.6)
		var short_stagger: bool = court.knight.rig.animation_player.current_animation == &"stagger"
		court.stage.committed_contact(hit, Vector3.UP, true, false)
		check("confirmed actor contact upgrades accumulated poise loss once", short_stagger
			and court.knight.rig.animation_player.current_animation == &"poise_break"
			and court.poise_breaks == before + 1 and is_equal_approx(court.knight.rig._hold_left, 0.05))
	else:
		check("confirmed actor contact upgrades accumulated poise loss once", false)
	check("draw, launch, impact and tail play non-silent spatial WAVs on S14", [&"draw", &"launch", &"impact", &"tail", &"low_rise", &"air_release"].all(func(event):
		return voices.has(event) and voices[event].playing and voices[event].nonzero_samples and voices[event].has_s14_route))
	readings.cast_hook_audio = voices
	court.interrupt_spell()
	court.spell_audio.clear()
	court.free()
	# AudioServer fades stopped streams on the Dummy mixer thread. Fixed-FPS
	# simulation frames can finish before it has mixed and released them.
	OS.delay_msec(clampi(ceili(3000.0 * AudioServer.get_time_to_next_mix()), 120, 500))
	for frame in 4:
		await process_frame


func _mount_source_garment() -> void:
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	state.handle_binary_image = GLTFState.HANDLE_BINARY_DISCARD_TEXTURES
	if document.append_from_file("res://assets/models/characters/mage.glb", state) != OK:
		return
	var source := document.generate_scene(state)
	if not source:
		return
	var packed := PackedScene.new()
	if packed.pack(source) == OK:
		court.mage.rig.set_assets(packed, null)
	source.free()


func _has_wave_data(data: PackedByteArray) -> bool:
	for sample in data:
		if sample != 0:
			return true
	return false


func _audio_has_environment_send(bus_index: int) -> bool:
	for step in AudioServer.bus_count:
		if bus_index <= 0:
			return false
		if AudioServer.get_bus_name(bus_index) == Mixer.BUS:
			return true
		bus_index = AudioServer.get_bus_index(AudioServer.get_bus_send(bus_index))
	return false


func walkthrough() -> void:
	if is_instance_valid(court):
		restart_preview()
		court.set_playable(true)
	else:
		court = COURT.instantiate()
		court.hud_visible = false
		root.add_child(court)
	opening_frame = Engine.get_physics_frames()
	var world: Node = court.world
	var ledger = court.world.ledger
	var pool: RigidBody3D = court.law.pool
	var originals := rock_positions()
	await ticks(20)
	var px: float = court.lens.measure_actor_screen_height_px(court.mage.global_position)
	readings.mage_px_height_1080p = px
	check("entry uses the production pair and Jolt walk plane", court.valid_assets
		and court.mage.player_controlled and court.knight.target == court.mage
		and court.mage.is_on_floor() and court.knight.is_on_floor()
		and court.mage.global_position.distance_to(court.get_node("MageSpawn").global_position) < 0.08)
	check("entry mage 110–140 px at 1080p", px >= 110.0 and px <= 140.0)
	check("real bodies retain their gameplay masses", court.mage.mass == 75.0 and court.knight.mass == 220.0
		and court.knight.max_poise == 120.0 and court.rocks.size() == 8)
	var quality: Dictionary = court.lights.audit_render_quality(court)
	check("shared render quality and baked indirect", quality.ok and court.gi.light_data != null)
	readings.render_quality = quality
	await shot("walk_01_entry")
	# Submit input on the scene clock after the native post-draw callback.
	await physics_frame
	var hud: CanvasLayer = court.get_node("EncounterHUD")
	var began_hidden := not hud.visible
	key(KEY_H)
	check("H shows the encounter status", began_hidden and await until(func(): return hud.visible and court.hud_visible, 12))
	await physics_frame
	key(KEY_H)
	check("H hides the encounter status", await until(func(): return not hud.visible and not court.hud_visible, 12))

	check("knight approaches before the cleave", await until(func(): return court.knight.state == &"approach", 100))
	check("cleave makes real contact outside dodge", await until(func(): return court.cleave_hits == 1, 400))
	var hit_origin: Vector3 = court.mage.global_position
	var returned_kick: float = court.mage._kick.length()
	await ticks(18)
	check("knight cleave knocks the mage back", returned_kick > 3.0
		and court.mage.global_position.distance_to(hit_origin) > 0.20)
	check("next native windup reaches the dodge window", await until(func():
		var player: AnimationPlayer = court.knight.rig.animation_player
		return court.knight.state == &"windup" and player.current_animation_position >= \
			player.get_animation(&"heavy_cleave").get_marker_time(&"commit_release") - 0.085, 370))
	var old_hits: int = court.cleave_hits
	var away: Vector3 = (court.mage.global_position - court.knight.global_position).slide(Vector3.UP).normalized()
	set_drive(away)
	Input.action_press(&"dodge")
	await ticks(2)
	Input.action_release(&"dodge")
	set_drive(Vector3.ZERO)
	check("space starts native dodge clip", court.mage._action == &"dodge"
		and court.mage.rig.animation_player.current_animation == &"dodge")
	check("cleave commit during dodge causes zero hits", await until(func(): return court.dodge_evades > 0, 36)
		and court.cleave_hits == old_hits)
	await shot("walk_02_dodge")
	readings.cleave = {"attempts": court.cleave_attempts, "hits": court.cleave_hits,
		"dodge_evades": court.dodge_evades, "initial_kick_m_s": returned_kick}
	await ticks(44)

	check("knight walks into the north lane", await place_knight_by_walking())
	check("mage walks to the blade lane", await walk(court.get_node("MageSpawn").global_position))
	await pace(14.0)
	var aim: Vector3 = court.knight.global_position
	aim.y = 0.0
	aim_button(aim)
	readings.blade_aim = {"eye": vec(court.lens.camera.global_position), "target": vec(aim),
		"actual_target": vec(court.stage.center), "caster": vec(court.mage.global_position), "heading": vec(court.heading)}
	check("right mouse casts the selected ground aim", await until(func(): return court.stage.spec != null, 10)
		and court.preview_recipe == "f03" and court.stage.center.distance_to(aim) < 0.025)
	check("front reaches the real pillar", await until(func(): return court.law.audit.first_column_time_s >= 0.0, 200))
	var partial: Dictionary = court.law.audit.partial_front
	check("right wing truncates while left continues", partial.get("blocked", 0) > 0
		and partial.get("left_alive", 0) > partial.get("right_alive", 0))
	check("remaining front hits knight after pillar", await until(func(): return court.law.audit.first_actor_time_s >= 0.0, 120)
		and court.law.audit.first_actor_time_s > court.law.audit.first_column_time_s)
	check("F03 delivers 120 N·s, stagger and local 50 ms", is_equal_approx(court.law.audit.get("actor_impulse_Ns", 0.0), 120.0)
		and court.law.audit.actor_stagger and is_equal_approx(court.law.audit.actor_hitstop_ms, 50.0)
		and Engine.time_scale == 1.0)
	check("F03 projects a surface trace", ground_marks() > 0)
	await shot("walk_03_front")
	readings.f03 = court.law.audit.duplicate(true)
	await until(func(): return court.stage.spec == null, 180)
	var scorch_count := ground_marks()
	await pace(22.0)

	var rubble_lane := Vector3(-1.85,0.0,-2.4)
	check("knight approaches the rubble lane", await place_knight_by_walking(rubble_lane))
	check("B1 starts in the same ledger", court.start_spell(&"b1", court.knight.global_position)
		and court.world == world and court.world.ledger == ledger)
	check("B1 lifts real bodies above one metre", await until(func(): return court.law.audit.rock_peak_lift_m >= 1.0, 165))
	await until(func(): return court.law.audit.rocks_released, 120)
	await shot("walk_04_rubble")
	await pace(30.0)
	var b1: Dictionary = court.law.audit.duplicate(true)
	var contacts: Array = b1.rock_contacts
	check("B1 records Jolt contact inside the selected lane", contacts.any(func(hit): return hit.receiver in ["column","knight"]))
	check("B1 Jolt impulse breaks knight poise", contacts.any(func(hit): return hit.receiver == "knight" and hit.actor_stagger and hit.impulse_Ns > 0.0))
	var displaced := rock_positions()
	check("B1 releases and keeps all eight bound rubble records", b1.rocks_released and bound_rocks())
	check("B1 bodies settle at displaced coordinates", displaced_count(originals) >= 2
		and court.rocks.all(func(rock): return rock.linear_velocity.length() < 0.24 and rock.position.y > -0.50))
	readings.b1 = b1
	readings.b1_displaced_positions_m = displaced

	check("walk along the west bank", await walk(Vector3(-0.6, 0, WATER_Z))
		and await walk(Vector3(1.70, 0, WATER_Z)))
	await pace(34.0)
	check("J08 starts on the same finite water pool", court.start_spell(&"j08", pool.global_position)
		and court.law.pool == pool and court.world.ledger == ledger)
	check("J08 freezes the finite 11.3-billion mg cell", await until(func(): return court.law.ice_mass_mg() == court.law.ground_mg, 170)
		and absf(court.law.ice_mass_mg() - 11.3e9) < 5.e6)
	check("ice retains the displaced positions before the field", displaced_count(displaced, 0.05) == 0)
	await ticks(12)
	await shot("walk_05_freeze")
	var freeze_volume: int = court.law.ice_mass_mg()
	var dry_bank: bool = court.mage.global_position.x < court.WATER_BED.x
	check("walk east across the real bridge", await walk(Vector3(6.15, 0, WATER_Z), 360, true) and dry_bank and readings.has("ice_crossing_frame_m"))
	check("ice produces CharacterSupport contact at waterline", court.law.support_samples > 0
		and court.law.support_height_min > -0.05 and court.law.support_height_max < 0.06)
	key(KEY_ESCAPE)
	await ticks(5)
	check("Esc keeps the ice mass and crystalline mesh", court.law.ice_mass_mg() == freeze_volume
		and is_instance_valid(court.law.ice_visual) and not court.water.visible)
	readings.j08 = court.law.audit.duplicate(true)
	readings.j08.support_height_m = [court.law.support_height_min, court.law.support_height_max]
	await until(func(): return court.stage.spec == null, 180)
	check("return across the bridge to the west lane", await walk(Vector3(-2.65, 0, WATER_Z)))
	check("reach the omen circle from the west lane", await walk(Vector3(-2.65, 0, 1.40)))
	await pace(44.0)

	var baseline_moon: float = court.lights.moonlight.light_energy
	check("T3 starts on the same world after freezing", court.start_spell(&"t3", rubble_lane) and court.world == world)
	check("T3 presents finite live veils at the regular playable pitch", await until(func():
		return absf(court.lens._pitch - 52.5) < 0.05 and court.stage.veils.size() == 3 \
			and absf(court.lens.camera.fov - 30.0) < 0.06 \
			and is_instance_valid(court.stage.carrier) and is_instance_valid(court.law.field) \
			and court.stage.carrier.global_position.distance_to(court.law.field.global_position) < 0.00001 \
			and court.law.audit.field_rock_ascent_m > .08 \
			and court.lights.moonlight.light_energy < baseline_moon * 0.5, 205))
	check("finite T3 field moves real rubble", court.law.audit.field_rock_receipts > 0
		and court.law.audit.field_rock_ascent_m > 0.08)
	await shot("walk_07_omen")
	key(KEY_ESCAPE)
	await ticks(36)
	check("Esc cancels field and restores camera, moon and wind", court.law.audit.field_cancelled
		and absf(court.lens._pitch - 52.5) < 0.01 and absf(court.lens.camera.fov - 30.0) < 0.01
		and court.lens.position.distance_to(court.CAMERA_HOME) < 0.01 and is_equal_approx(court.wind_weight, 0.0)
		and is_equal_approx(court.lights.moonlight.light_energy, baseline_moon))
	readings.t3 = court.law.audit.duplicate(true)

	await pace(51.0)
	var nave_entry: Vector3 = court.mage.global_position
	await walk_nave(Vector3(0.0, 0, -7.0))
	await pace(57.0)
	var north_reached := await walk(NORTH)
	if not north_reached:
		await walk_nave(Vector3(0.0, 0, -7.0))
		north_reached = await walk(NORTH)
	check("walk north through the nave", nave_entry.z - court.mage.global_position.z >= 7.0
		and court.mage.is_on_floor())
	check("walk to the north altar exit", north_reached and court.reached_exit)
	await pace(60.0)
	check("exit shares world, ledger and all physical records with entry", court.world == world
		and court.world.ledger == ledger and court.law.pool == pool and bound_rocks())
	check("exit keeps displaced stones, visible ice and ground marks", displaced_count(originals) >= 2
		and court.law.ice_mass_mg() == freeze_volume and is_instance_valid(court.law.ice_visual)
		and ground_marks() > scorch_count and court.law.history.size() == 3)
	var seconds := float(Engine.get_physics_frames() - opening_frame) / STEP_HZ
	readings.session_seconds = seconds
	readings.exit_position_m = vec(court.mage.global_position)
	readings.exit_mark_count = ground_marks()
	readings.exit_ice_mg = court.law.ice_mass_mg()
	readings.exit_rubble_displaced = displaced_count(originals)
	check("single session lasts 60–90 seconds", seconds >= 60.0 and seconds <= 90.0)
	await shot("walk_08_exit")

	# Repeating a cast after the walkthrough must allocate a new effect,
	# while the completed world records remain bound to their original nodes.
	await walk(Vector3(0.0, 0.0, -4.7))
	await walk_nave(Vector3(0.8, 0.0, -2.6))
	check("repeated front can spend a new ledger namespace", court.start_spell(&"f03", court.knight.global_position)
		and await until(func(): return ledger.effect("courtyard/5/front") != null, 180))
	await until(func(): return court.stage.spec == null, 220)
	if not court.knight_defeated:
		await walk_nave(Vector3(0.8, 0.0, -1.4))
		if court.start_spell(&"f03", court.knight.global_position):
			await until(func(): return court.stage.spec == null, 220)
	readings.exit_encounter = {"total_poise_breaks":court.poise_breaks,"yielded":court.knight_defeated}
	check("cumulative physical strikes make the knight yield in place", court.poise_breaks >= court.POISE_BREAK_LIMIT
		and court.knight_defeated and court.knight.target == null and ledger.world("knight").engine_binding == court.knight)
	key(KEY_R)
	await ticks(28)
	check("R clears the encounter and resets persistent effects explicitly", court.world != world
		and court.law.ice_mass_mg() == 0 and ground_marks() == 0 and not court.knight_defeated
		and court.water.visible and bound_rocks())
	var reset_moon: float = court.lights.moonlight.light_energy
	court.set_playable(false)
	check("natural omen completes and restores the rig", court.start_spell(&"t3", Vector3(-4.4,0,-2.7))
		and await until(func(): return court.stage.spec == null, 340)
		and is_equal_approx(court.lens._pitch, 52.5) and is_equal_approx(court.lens.camera.fov, 30.0)
		and is_equal_approx(court.lights.moonlight.light_energy, reset_moon) and is_equal_approx(court.wind_weight, 0.0))
	court.free()
	await ticks(2)


func rock_positions() -> Array:
	var positions := []
	for rock in court.rocks:
		positions.append(vec(rock.global_position))
	return positions


func displaced_count(baseline: Array, epsilon := 0.25) -> int:
	var count := 0
	for i in court.rocks.size():
		var p: Array = baseline[i]
		if court.rocks[i].global_position.distance_to(Vector3(p[0], p[1], p[2])) > epsilon:
			count += 1
	return count


func bound_rocks() -> bool:
	for i in court.rocks.size():
		var rock: RigidBody3D = court.rocks[i]
		var id := "stone/%d" % i
		if not is_instance_valid(rock) or court.world.ledger.world(id).engine_binding != rock or rock.mass != 16.0 + i * 2.5:
			return false
	return court.rocks.size() == 8


func ground_marks() -> int:
	return court.stage.ground.get_children().filter(func(node):
		return node is MeshInstance3D and node.mesh is BoxMesh).size()


func workbench_test() -> void:
	var lab = LAB.instantiate()
	root.add_child(lab)
	await ticks(16)
	check("workbench adopts one production pair, spell stage and camera", lab.stage_path == lab.SLICE
		and lab.mage == lab.stage.mage and lab.knight == lab.stage.knight and lab.spell_stage == lab.stage.stage
		and lab.camera == lab.stage.lens.camera and lab.lights == lab.stage.lights
		and not lab.stage.playable_mode and lab.knight.target == null and lab.mage.is_on_floor() and lab.knight.is_on_floor())
	var filename := "stage2b_roundtrip_%d" % OS.get_process_id()
	check("workbench loads the signed baseline preset", lab.load_preset(lab.BASELINE_NAME) == OK)
	var values: Dictionary = lab.settings()
	var sliders: Array[Node] = lab.panel.find_children("*", "HSlider", true, false)
	check("all eight sliders remain live", sliders.size() == 8 and lab.panel.find_child("ChannelDuration",true,false) is Range)
	(sliders[6] as HSlider).value = 48.5
	(sliders[7] as HSlider).value = 19.1
	var saved: Dictionary = lab.settings()
	check("workbench saves and loads an edited production setting", lab.save_preset(filename) == OK
		and lab.load_preset(lab.BASELINE_NAME) == OK and lab.settings() == values
		and lab.load_preset(filename) == OK and lab.settings() == saved
		and is_equal_approx(lab.stage.lens._pitch, 48.5) and is_equal_approx(lab.stage.lens.distance, 19.1))
	check("workbench removes its temp preset", DirAccess.remove_absolute(lab._preset_file(filename)) == OK)
	lab.load_preset(lab.BASELINE_NAME)
	check("workbench ritual triggers the production stage", lab.preview_ritual(&"f03")
		and await until(func(): return lab.lights.spell_light.visible, 190))
	await shot("workbench_live")
	lab.free()
	await ticks(2)


func native_evidence() -> void:
	var tiers := {}
	await open_preview(&"f03")
	await shot("gate_still")
	set_static_layers(false, false)
	tiers.static_only = await profile("static_only", false)
	set_static_layers(true, false)
	tiers.static_plus_actors = await profile("static_plus_actors", false)
	set_static_layers(true, true)
	tiers.still_full = await profile("still_full", true)

	for id in [&"f03", &"b1", &"j08", &"t3"]:
		if id != &"f03":
			restart_preview()
			await ticks(25)
		check("ritual capture is HUD-free " + id, court.get_node_or_null("EncounterHUD") == null)
		var aim := Vector3.INF
		match id:
			&"b1", &"t3": aim = Vector3(-4.4,0,-2.7)
			&"j08": aim = court.law.pool.global_position
		check("native ritual starts " + id, court.start_spell(id,aim))
		var peak := false
		match id:
			&"f03":
				peak = await until(func(): return court.law.audit.first_column_time_s >= 0.0, 210)
				await shot("gate_f03")
				peak = peak and await until(func(): return court.law.audit.first_actor_time_s >= 0.0, 105)
			&"b1":
				peak = await until(func(): return court.law.fired_at >= 0.0 and court.law.guide_live and \
					court.law.clock - court.law.fired_at >= 0.24 and court.law.audit.rock_peak_lift_m > 1.0, 225)
			&"j08":
				peak = await until(func(): return court.law.ice_mass_mg() == court.law.ground_mg \
					and is_instance_valid(court.stage.carrier) and court.stage.carrier.sheet_fill >= 0.90, 240)
			&"t3":
				peak = await until(func(): return absf(court.lens._pitch - 52.5) < 0.01 and \
					absf(court.lens.camera.fov - 30.0) < 0.02 and court.law.audit.field_rock_receipts > 0 and court.stage.veils.size() == 3, 222)
				await shot("gate_t3")
		check("native real ritual peak " + id, peak)
		hold_peak()
		tiers[id] = await profile(id, true)
	var peak_vram := 0.0
	var all_desktop := true
	for row in tiers.values():
		peak_vram = maxf(peak_vram, row.peak_vram_mib)
		all_desktop = all_desktop and row.presentation == "desktop_focused"
	check("native 600 MiB peak VRAM", peak_vram <= 600.0)
	perf = {"adapter": RenderingServer.get_video_adapter_name(),
		"driver": RenderingServer.get_current_rendering_driver_name(),
		"renderer": RenderingServer.get_current_rendering_method(),
		"viewport": [1920, 1080], "scale": root.scaling_3d_scale,
		"all_tiers_focused_unlocked": all_desktop, "peak_vram_mib": peak_vram,
		"method": "120 warmup + 360 consecutive uncapped frame intervals per tier. Ritual tiers hold the actual committed physics/visual peak and its particles while rendering, with the room and fire live.",
		"slowest_median_budget_ms": 16.6, "goal_ms": 14.7, "tiers": tiers}
	write_json("courtyard_slice_perf.json", perf)


func open_preview(id: StringName) -> void:
	court = COURT.instantiate()
	court.playable_mode = false
	court.hud_visible = false
	court.preview_recipe = String(id)
	root.add_child(court)
	await ticks(30)
	check("capture is HUD-free " + id, court.get_node_or_null("EncounterHUD") == null)


func restart_preview() -> void:
	court.capture_hold = false
	court.mage.set_physics_process(true)
	court.knight.set_physics_process(true)
	for body in court.rocks:
		body.freeze = false
	court.reset_courtyard()


func set_static_layers(actors: bool, atmosphere: bool) -> void:
	court.mage.visible = actors
	court.knight.visible = actors
	court.lights.register_actor(court.mage if actors else null)
	court.get_node("VaultDust").visible = atmosphere
	court.get_node("Braziers").visible = atmosphere
	court.get_node("RubbleSpawnRoot").visible = atmosphere
	court.get_node("WaterChannelZone").visible = atmosphere
	court.water.visible = atmosphere
	var environment: Environment = court.lights.world_environment.environment
	environment.fog_enabled = atmosphere
	environment.volumetric_fog_enabled = atmosphere
	court.reflection.process_mode = Node.PROCESS_MODE_INHERIT if atmosphere else Node.PROCESS_MODE_DISABLED
	if not atmosphere:
		court.reflection.reflected_view.render_target_update_mode = SubViewport.UPDATE_DISABLED


func hold_peak() -> void:
	court.capture_hold = true
	court.law.process_mode = Node.PROCESS_MODE_DISABLED
	court.mage.set_physics_process(false)
	court.knight.set_physics_process(false)
	for body in court.rocks:
		body.freeze = true
	for particle in court.stage.find_children("*", "GPUParticles3D", true, false):
		particle.speed_scale = 0.0


func screen_locked() -> Variant:
	if OS.get_name() != "macOS":
		return null
	var lines: Array = []
	var result := OS.execute("/usr/sbin/ioreg", ["-n", "Root", "-d1"], lines)
	if result != 0 or lines.is_empty():
		return null
	var status := String(lines[0])
	if not status.contains('"kCGSSessionOnConsoleKey"=Yes'):
		return null
	# An active console dictionary has no lock flag when unlocked.
	return status.contains('"CGSSessionScreenIsLocked"=Yes')


func profile(label: StringName, full_quality: bool) -> Dictionary:
	var warmup := 120
	var samples := 360
	root.grab_focus()
	await process_frame
	var audit_before: Dictionary = court.lights.audit_render_quality(court)
	for frame in warmup:
		await RenderingServer.frame_post_draw
	var locked_before = screen_locked()
	var intervals := PackedFloat64Array()
	var front_frames := 0
	var high_draws := 0
	var high_primitives := 0
	var high_memory := 0
	var last := Time.get_ticks_usec()
	for frame in samples:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		intervals.append((now - last) / 1000.0)
		last = now
		front_frames += int(root.has_focus())
		high_memory = maxi(high_memory, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED))
		high_draws = maxi(high_draws, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		high_primitives = maxi(high_primitives, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	var locked_after = screen_locked()
	var audit_after: Dictionary = court.lights.audit_render_quality(court)
	intervals.sort()
	var median := snappedf((intervals[179] + intervals[180]) * 0.5, 0.001)
	var desktop: bool = front_frames == samples and locked_before == false and locked_after == false
	var audit_ok := true
	for audit in [audit_before, audit_after]:
		var flags: Dictionary = audit.checks.duplicate()
		if not full_quality:
			flags["fog_enabled"] = not flags.fog_enabled and not court.water.visible
		audit_ok = audit_ok and not flags.values().has(false) and court.gi.light_data != null
	check("native render audit " + label, audit_ok)
	if desktop:
		check("native median within 16.6 ms " + label, median <= 16.6)
	var row := {
		"warmup_frames": warmup, "sample_frames": samples,
		"median_ms": median, "p95_ms": snappedf(intervals[341], 0.001), "p99_ms": snappedf(intervals[356], 0.001),
		"peak_vram_mib": snappedf(high_memory / 1048576.0, 0.01),
		"peak_draw_calls": high_draws, "peak_primitives": high_primitives,
		"window_focused": front_frames == samples, "focused_frames": front_frames,
		"screen_locked": true if locked_before == true or locked_after == true else (false if locked_before == false and locked_after == false else null),
		"screen_locked_before": locked_before, "screen_locked_after": locked_after,
		"presentation": "desktop_focused" if desktop else "locked" if locked_before == true or locked_after == true else "unfocused_or_unknown",
		"budget_ok": median <= 16.6, "desktop_budget_verified": desktop and median <= 16.6,
		"audit_ok": audit_ok, "audit_before": audit_before, "audit_after": audit_after,
	}
	print("METAL ", label, " ", median, " ms ", row.presentation, " / ", row.peak_vram_mib, " MiB")
	return row


func _atom_fixture() -> void:
	if is_instance_valid(court):
		restart_preview()
	else:
		court = COURT.instantiate()
		court.playable_mode = false
		court.hud_visible = false
		root.add_child(court)
	await ticks(45)


func _projection(marker: Vector3) -> float:
	var camera: Camera3D = court.lens.camera
	return camera.unproject_position(marker).y / root.get_visible_rect().size.y


func spatial_atoms() -> void:
	readings.spatial = {}
	var targets := {
		"southwest":Vector3(-3.2,0,3.4), "west_rubble":Vector3(-4.4,0,-2.7),
		"east_bank":Vector3(1.8,0,4.2),
	}
	for label in targets:
		await _atom_fixture()
		var aim: Vector3 = targets[label]
		check(label+" omen arms", court.start_spell(&"t3",aim))
		check(label+" realizes the local field and veils", await until(func():
			return court.law.field != null and court.stage.veils.size() == 3, 225))
		var core: Node3D = court.stage.carrier
		var field: Node3D = court.law.field
		var locus := aim + Vector3.UP*float(court.stage.atom_for("core").hover_height_m)
		if not is_instance_valid(core) or not is_instance_valid(field):
			check(label+" attaches real field and core",false)
			continue
		var separation := field.global_position.distance_to(core.global_position)
		var image_heights := [_projection(court.stage.ground_anchor),_projection(core.global_position),_projection(court.stage.ground_origin)]
		check(label+" has coincident visual and physical origins", separation < .000001
			and core.global_position.distance_to(locus) < .000001 and court.stage.ground_anchor.distance_to(aim) < .000001)
		check(label+" keeps caster, umbra and core in the safe vertical band", image_heights.all(func(y): return y >= .08 and y <= .92)
			and absf(court.lens._pitch-52.5)<.01 and absf(court.lens.camera.fov-30.0)<.01)
		var veil_bounds: Array = []
		for veil in court.stage.veils:
			veil_bounds.append(vec(veil.mesh.get_aabb().size))
		check(label+" builds three nondegenerate spiral tethers on the vertical axis", veil_bounds.size()==3
			and veil_bounds.all(func(size): return size[0]>.4 and size[1]>2.0 and size[2]>.4))
		if label == "west_rubble":
			check("west field lifts bound rubble over one metre", await until(func(): return court.law.audit.field_rock_ascent_m > 1.0, 58))
		await shot("atom_" + label)
		await ticks(9)
		if label == "southwest":
			check("southwest cast issues zero rubble receipts and no lift", court.law.audit.field_rock_receipts == 0 and court.law.audit.field_rock_ascent_m < .005)
		readings.spatial[label] = {"aim_ground_m":vec(aim),"locus_m":vec(locus),"delta_m":separation,
			"projection_y":image_heights,"veil_bounds_m":veil_bounds,"law":court.law.audit.duplicate(true)}
		court.interrupt_spell()
		await ticks(34)
		check(label+" restores the perspective camera", is_equal_approx(court.lens._pitch,52.5)
			and is_equal_approx(court.lens.camera.fov,30.0))

	await _atom_fixture()
	var dry := Vector3(-3.5,0,2.0)
	check("dry phase cast starts", court.start_spell(&"j08",dry))
	check("dry cold mist and frost land at the aimed tile", await until(func(): return court.law.audit.has("dry_phase_m"),120)
		and court.stage.ground.get_children().any(func(n): return n is MeshInstance3D and n.mesh is BoxMesh and n.global_position.distance_to(dry)<.06)
		and court.stage.volume.get_children().any(func(n): return n.has_meta("dry_phase") and n.global_position.distance_to(dry)<.23))
	check("dry cast freezes no water", court.law.ice_mass_mg()==0 and court.law.audit.ice_frozen_mg==0 and court.water.visible)
	readings.dry_phase = court.law.audit.duplicate(true)
	await ticks(16)
	await shot("atom_dry")

	await _atom_fixture()
	check("water phase cast starts",court.start_spell(&"j08",Vector3(3.8,0,5.2)))
	check("aimed pool commits its full finite water lot",await until(func(): return court.law.ice_mass_mg()==court.law.ground_mg,180)
		and absf(court.law.ground_mg-11.3e9)<5.e6 and court.law.audit.phase_receiver=="pool")
	await ticks(12)
	await shot("atom_water")
	court.interrupt_spell()
	court.set_playable(true)
	court.knight.target = null
	check("aimed ice supports the mage on the native collider",
		await walk(Vector3(-.6,0,WATER_Z)) and await walk(Vector3(1.7,0,WATER_Z))
		and await walk(Vector3(6.15,0,WATER_Z)) and court.law.support_samples>0
		and absf(court.law.support_height_min)<.04 and court.law.ice_mass_mg()==court.law.ground_mg)
	readings.wet_phase = {"frozen_mg":court.law.ice_mass_mg(),"foot_contacts":court.law.support_samples,
		"audit":court.law.audit.duplicate(true)}

	await _atom_fixture()
	court.set_playable(false)
	check("distant guide cast starts", court.start_spell(&"b1",Vector3(6.5,0,7.5)))
	await ticks(65)
	check("out of reach guide grabs and lifts zero rocks", court.law.audit.guided_ids.is_empty() and court.law.audit.rock_peak_lift_m==0.0)
	readings.b1_far = court.law.audit.duplicate(true)
	await shot("atom_b1_far")

	await _atom_fixture()
	var near := Vector3(-4.4,0,-2.7)
	var expected: Array[String] = []
	for row in court.law._within(near,4.5,8,true):
		expected.append(row.record.world_id)
	check("nearby guide cast starts",court.start_spell(&"b1",near))
	check("only in-reach ledger records rise",await until(func(): return court.law.audit.rock_peak_lift_m>=1.0,170)
		and court.law.audit.guided_ids==expected and expected.size()>0 and expected.size()<8)
	await until(func(): return court.law.fired_at>=0,100)
	await ticks(14)
	await shot("atom_b1_near")
	await ticks(120)
	check("nearby guide releases to Jolt and keeps the original bodies",court.law.audit.rocks_released and bound_rocks()
		and court.law.audit.guide_target_m==vec(near))
	readings.b1_near = court.law.audit.duplicate(true)

	var directory := "res://data/magic_v0_3/recipes/"
	for sample in ["bear_load","heat","pressure_wind","water_front","gravity"]:
		await _atom_fixture()
		var aim := Vector3(-1.7,0.0,2.65)
		if sample=="gravity": aim=near
		if sample=="water_front": aim=Vector3(3.8,0,5.2)
		check(sample+" compiled JSON casts through the courtyard",court.cast_dsl(directory+sample+".json",aim))
		await until(func(): return court.law.fired_at>=0,220)
		await ticks(12)
		match sample:
			"bear_load":
				check("gold F08 has a funded mechanical surface",court.law.audit.get("barrier_attached",false)
					and is_instance_valid(court.stage.carrier) and court.stage.carrier.silk_material.get_shader_parameter("silk_dye")==Color("#f5dfa3"))
			"heat":
				check("fire presentation accompanies actual thermal exchange",court.law.audit.thermal_J>0
					and court.law.audit.get("thermal_status")=="committed")
			"pressure_wind":
				check("F04 wave is driven by a paid native front",is_instance_valid(court.stage.carrier)
					and court.stage.atom_for("wave").has("scene") and court.law.audit.get("reserve_fraction",0.0)>=.2)
			"water_front":
				var wave: Dictionary = court.stage.atom_for("wave")
				check("DSL water front freezes the aimed liquid and feeds the F04 wave", not wave.is_empty()
					and await until(func(): return court.law.ice_mass_mg()>0,100)
					and is_instance_valid(court.stage.carrier_nodes.get(wave.id)))
			"gravity":
				check("DSL up-axis field delivers ledger-backed impulses",court.law.audit.field_rock_receipts>0
					and court.stage.carrier.global_position.distance_to(aim+Vector3.UP*float(court.stage.atom_for("core").hover_height_m))<.000001)
		await shot("atom_dsl_"+sample)
		readings["dsl_"+sample]=court.law.audit.duplicate(true)

	await _atom_fixture()
	check("two capability tracks arm together",court.cast_legacy_dsl(
		[directory+"bear_load.json", directory+"heat.json"], Vector3(-1.6,0,2.65)))
	await until(func(): return court.law.fired_at>=0,150)
	await ticks(8)
	check("independent support and thermal receipts execute on one cast",
		court.law.audit.get("barrier_attached",false) and court.law.audit.thermal_J>0.0
		and court.stage.track.fluid_volumes.size()>0)
	readings.recombined = court.law.audit.duplicate(true)
	court.free()
	await ticks(2)
