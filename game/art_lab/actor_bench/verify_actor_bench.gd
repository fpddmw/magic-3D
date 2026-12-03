extends SceneTree

const Stage = preload("res://art_lab/actor_bench/ActorBench.tscn")
const Bench = preload("res://art_lab/actor_bench/actor_bench.gd")
const Benchmark = preload("res://art_kit/lighting/perf_benchmark.gd")
# Godot 4.5 Forward+ cycles volumetric reprojection across 16 frames. Compare
# matching phases with the camera and animation clocks frozen.
const SETTLE_FRAMES := 64
const AdapterType = preload("res://runtime/courtyard_actors/humanoid_rig_adapter.gd")
const MotionQA = preload("res://art_lab/actor_bench/motion_qa.gd")
const RECT_SIZE := Vector2i(26, 26)

var _checks := {}
var _omen_count := 0
var _release_count := 0
var _hitstop_count := 0
var _caption: Label


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# Instantiation probes the C3 files immediately before this run's captures.
	var bench: Bench = Stage.instantiate()
	root.add_child(bench)
	bench.set_process_unhandled_key_input(false)
	bench.cast_omen.connect(func(): _omen_count += 1)
	bench.cast_release.connect(func(): _release_count += 1)
	bench.cleave_hitstop.connect(func(): _hitstop_count += 1)
	await _check_behaviour(bench)
	bench.refresh_character_assets()
	bench.set_physics_process(false)
	_motion_audit(bench)
	bench.set_physics_process(true)
	print("ACTOR ASSETS ", bench.asset_source, " ", JSON.stringify(bench.asset_status))
	if DisplayServer.get_name() == "headless" or _checks.values().has(false):
		_finish(bench)
		return

	var out := ProjectSettings.globalize_path("res://../docs/art_assets/evidence/actor_bench").simplify_path()
	_check("evidence directory", DirAccess.make_dir_recursive_absolute(out) == OK)
	_check("native Metal at 1920x1080", RenderingServer.get_current_rendering_method() == "forward_plus"
		and RenderingServer.get_current_rendering_driver_name() == "metal"
		and root.get_texture().get_size() == Vector2(1920, 1080))
	if _checks.values().has(false):
		_finish(bench)
		return

	bench.set_mode(Bench.Mode.STAND)
	await _ticks(6)
	bench.set_physics_process(false)
	var camera := bench.camera_rig.camera
	var height := bench.camera_rig.measure_actor_screen_height_px(bench.mage.global_position)
	var on := await _capture()
	var follow_light := bench.light_rig.actor_follow_light
	var follow_energy := follow_light.light_energy
	follow_light.light_energy = 0.0
	var off := await _capture()
	follow_light.light_energy = follow_energy
	var isolation := _check_isolation(bench, on, off)
	_check("overview saved", on.save_png(out.path_join("actor_bench_overview.png")) == OK)

	var main_transform := camera.global_transform
	var shots := await _capture_modes(bench, main_transform)
	_check("all five panels rendered", shots.size() == 5)
	if shots.size() == 5:
		_check("comparison saved", _save_comparison(shots, out.path_join("actor_bench_modes.jpg")) == OK)

	if "--follow" in OS.get_cmdline_user_args():
		await _capture_follow(bench, out)
	else:
		await _capture_motion_boards(bench, out)
	bench.set_physics_process(true)
	bench.start_performance_loop()
	await _ticks(44)
	_check("full cast and cleave workload active before sampling", _perf_lights_active(bench))
	var stats := await Benchmark.measure(root, bench.light_rig, bench)
	if stats.is_empty():
		return
	_check("full workload stayed active after sampling", _perf_lights_active(bench))
	_check("Apple M6 measurement", RenderingServer.get_video_adapter_name().contains("Apple M6"))
	_check("10.0 ms and 350 MiB budget", stats.median_ms <= 10.0 and stats.peak_vram_mib <= 350.0)
	_check("pixel height at the captured main camera", height >= 110.0 and height <= 140.0)
	if "--follow" in OS.get_cmdline_user_args():
		# Keep the same lit workload and main camera for the second measurement.
		_check("T2 and cleave P95 and P99 within 14.7 ms", stats.p95_ms <= 14.7 and stats.p99_ms <= 14.7)
		bench.mage.rig.play_clip(&"channel_loop")
		bench.mage.apply_external_wind(Vector3(1.7,.4,.3))
		var replay := func(clip: StringName):
			if clip == &"poise_break":
				bench.knight.rig.play_clip(&"poise_break")
		bench.knight.rig.clip_finished.connect(replay)
		bench.knight.rig.play_clip(&"poise_break")
		var follow_stats := await Benchmark.measure(root, bench.light_rig, bench)
		bench.knight.rig.clip_finished.disconnect(replay)
		_check("wind, channel and poise break stayed active", bench.mage.rig.animation_player.current_animation == &"channel_loop"
			and bench.knight.rig.animation_player.current_animation == &"poise_break"
			and bench.mage.rig.cloth.active and not bench.mage.rig.cloth.external_force.is_zero_approx()
			and bench.light_rig.spell_light.is_visible_in_tree())
		_check("wind, channel and poise break within 14.7 ms and 350 MiB", follow_stats.get("median_ms", INF) <= 14.7
			and follow_stats.get("peak_vram_mib", INF) <= 350.)
		_check("wind, channel and poise break P95 and P99 within 14.7 ms",
			follow_stats.get("p95_ms", INF) <= 14.7 and follow_stats.get("p99_ms", INF) <= 14.7)
		stats["wind_channel_poise_break"] = follow_stats
		bench.mage.apply_external_wind(Vector3.ZERO)
	stats.merge({
		"asset_source": bench.asset_source,
		"motion_source": bench.motion_source,
		"assets": bench.asset_status,
		"asset_fallback": bench.asset_fallback,
		"actor_screen_height_px_1080p": snappedf(height, 0.01),
		"follow_light_pixel_diff": isolation,
		"engine": Engine.get_version_info().string,
		"adapter": RenderingServer.get_video_adapter_name(),
		"driver": RenderingServer.get_current_rendering_driver_name(),
		"renderer": RenderingServer.get_current_rendering_method(),
		"viewport_px": [int(root.get_texture().get_width()), int(root.get_texture().get_height())],
		"window_px": [root.size.x, root.size.y],
		"window_mode": root.mode,
		"frame_queue_size": ProjectSettings.get_setting("rendering/rendering_device/vsync/frame_queue_size"),
		"render_scale": root.scaling_3d_scale,
		"vsync": DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED,
		"max_fps": Engine.max_fps,
		"camera": {"pitch_deg": 52.5, "fov_deg": camera.fov, "distance_m": 18.0},
		"sample_workload": "animated mage cast and knight cleave, held spell takeover, moon and shared follow light",
		"verification": _checks,
	})
	var file := FileAccess.open(out.path_join("actor_bench_perf.json"), FileAccess.WRITE)
	_check("performance JSON saved", file != null)
	if file:
		file.store_string(JSON.stringify(stats, "\t") + "\n")
		file.close()
	print("ACTOR BENCH PERF ", JSON.stringify(stats))
	_finish(bench)



func _motion_audit(bench: Bench) -> Dictionary:
	var folder := ProjectSettings.globalize_path("res://../docs/art_assets/evidence/actor_bench").simplify_path()
	var result := {
		"asset_source": bench.asset_source,
		"motion_source": bench.motion_source,
		"mage": MotionQA.audit_actor(bench.mage.rig, "mage", bench.mage.rig.socket(&"StaffSocket").get_node_or_null("MageStaff")),
		"stone_knight": MotionQA.audit_actor(bench.knight.rig, "stone_knight",
			bench.knight.rig.socket(&"SwordSocket").get_node_or_null("StoneGreatsword")),
	}
	var digests := {}
	for role in ["mage", "stone_knight", "mage_staff", "stone_greatsword"]:
		var model := "res://assets/models/characters/%s.glb" % role
		digests[model] = FileAccess.get_sha256(model)
	for role in ["mage", "stone_knight"]:
		var library := "res://assets/animations/%s_motions.tres" % role
		digests[library] = FileAccess.get_sha256(library)
	result["source_sha256"] = digests
	result["ok"] = bench.asset_source == "character_glb" and result.mage.ok and result.stone_knight.ok
	_check("fourteen native motions pass contact, grip and clearance", result.ok)
	var output := FileAccess.open(folder.path_join("motion_qa_audit.json"), FileAccess.WRITE)
	if output:
		output.store_string(JSON.stringify(result, "\t") + "\n")
		output.close()
	else:
		_check("motion audit written", false)
	print("MOTION QA ", JSON.stringify(result))
	return result


func _check_behaviour(bench: Bench) -> void:
	await _ticks(12)
	var audit := bench.light_rig.audit_render_quality(bench)
	_check("quality audit and locked default", audit.ok and audit.shadow_size == 2048
		and audit.shadow_filter == "SOFT_MEDIUM" and audit.vertex_lighting_violations.is_empty())
	_check("high tier remains available", bench.light_rig.configure_render_quality(4096, Bench.LightRig.HIGH) == OK
		and bench.light_rig.audit_render_quality(bench).shadow_size == 4096)
	bench.light_rig.configure_render_quality(2048, Bench.LightRig.MEDIUM)
	_check("production rig heights and masses", bench.mage.mass == 75.0 and bench.knight.mass == 220.0
		and bench.knight.max_poise == 120.0 and bench.mage.rig.actor_height == 1.8
		and bench.knight.rig.actor_height == 2.20)
	_check("follow masks and no local duplicate", _layer_mask(bench.mage, 3) and _layer_mask(bench.knight, 1)
		and bench.light_rig.actor_follow_light.light_cull_mask == 2 and not bench.mage.follow_light.visible)
	var height := bench.camera_rig.measure_actor_screen_height_px(bench.mage.global_position)
	_check("projection at 1080p contract fits", height >= 110.0 and height <= 140.0)

	bench.set_mode(Bench.Mode.WALK)
	var high := 0.0
	var supported_on_step := false
	for frame in 82:
		await physics_frame
		high = maxf(high, bench.mage.position.y)
		supported_on_step = supported_on_step or (bench.mage.position.y > 0.10 and bench.mage.is_on_floor())
	_check("real floor collision steps onto the tread", high >= Bench.STEP_HEIGHT - 0.012
		and high <= Bench.STEP_HEIGHT + 0.015 and supported_on_step
		and bench.mage.rig.animation_player.current_animation == &"move")

	bench.set_mode(Bench.Mode.CAST)
	await _ticks(38)
	_check("omen starts real takeover before release", _omen_count == 1 and _release_count == 0
		and bench.light_rig.spell_light.visible and bench.light_rig.moonlight.light_energy < 1.0)
	await _ticks(15)
	_check("commit release follows omen", _release_count == 1 and bench.light_rig.spell_light.visible)
	await _ticks(26)
	_check("recovery restores light and idle", not bench.light_rig.spell_light.visible
		and bench.mage.rig.animation_player.current_animation == &"idle"
		and is_equal_approx(bench.light_rig.moonlight.light_energy, 2.35))

	bench.set_mode(Bench.Mode.CLEAVE)
	var clock := bench.knight.rig.animation_player
	for frame in 78:
		await physics_frame
		if _hitstop_count == 1:
			break
	_check("cleave reaches local hitstop", _hitstop_count == 1 and clock.speed_scale == 0.0
		and Engine.time_scale == 1.0)
	var hit_time := clock.current_animation_position
	await _ticks(2)
	_check("cleave pose holds on two 60 Hz ticks", is_equal_approx(clock.current_animation_position, hit_time)
		and clock.speed_scale == 0.0)
	await _ticks(1)
	_check("50 ms ends on tick three", is_equal_approx(clock.current_animation_position, hit_time)
		and clock.speed_scale == 1.0 and Engine.time_scale == 1.0)
	await _ticks(2)
	_check("cleave clock advances after hitstop", clock.current_animation_position > hit_time)
	bench.show_detail(1)
	_check("detail camera switches and restores", root.get_camera_3d() == bench.detail_camera)
	bench.set_mode(Bench.Mode.STAND)
	_check("mode reset restores shared camera", root.get_camera_3d() == bench.camera_rig.camera)


func _layer_mask(actor: Node3D, mask: int) -> bool:
	return actor.find_children("*", "VisualInstance3D", true, false).all(
		func(visual: VisualInstance3D): return visual.layers == mask
	)


func _check_isolation(bench: Bench, on: Image, off: Image) -> Dictionary:
	var camera := bench.camera_rig.camera
	var lamp := bench.light_rig.actor_follow_light
	var points := {
		"mage": bench.mage.global_position + Vector3.UP * 1.55,
		"knight": bench.knight.global_position + Vector3.UP * 1.45,
		"ground": bench.mage.global_position + Vector3(-0.82, 0, 0.68),
	}
	var evidence := {}
	for key in points:
		var center := Vector2i(camera.unproject_position(points[key]))
		var region := Rect2i(center - RECT_SIZE / 2, RECT_SIZE)
		var diff := _pixel_delta(on, off, region)
		diff["distance_to_light_m"] = snappedf(lamp.global_position.distance_to(points[key]), 0.001)
		evidence[key] = diff
	_check("follow light visibly lights mage", evidence.mage.max_abs_channel_delta >= 6
		and evidence.mage.changed_pixels > 24)
	_check("knight inside radius receives zero follow light", evidence.knight.distance_to_light_m < lamp.omni_range
		and evidence.knight.changed_pixels == 0)
	_check("floor inside radius receives zero follow light", evidence.ground.distance_to_light_m < lamp.omni_range
		and evidence.ground.changed_pixels == 0)
	return evidence


func _pixel_delta(on: Image, off: Image, rect: Rect2i) -> Dictionary:
	var largest := 0
	var changed := 0
	var sum := 0
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var a := on.get_pixel(x, y)
			var b := off.get_pixel(x, y)
			var red := absi(a.r8 - b.r8)
			var green := absi(a.g8 - b.g8)
			var blue := absi(a.b8 - b.b8)
			var maximum := maxi(red, maxi(green, blue))
			largest = maxi(largest, maximum)
			changed += int(maximum > 0)
			sum += red + green + blue
	var count := rect.size.x * rect.size.y
	return {
		"rect_px": [rect.position.x, rect.position.y, rect.size.x, rect.size.y],
		"pixels": count,
		"changed_pixels": changed,
		"max_abs_channel_delta": largest,
		"mean_abs_channel_delta": snappedf(float(sum) / (3 * count), 0.0001),
	}


func _capture_modes(bench: Bench, main_transform: Transform3D) -> Array[Image]:
	var shots: Array[Image] = []
	var overlay := CanvasLayer.new()
	bench.add_child(overlay)
	_caption = Label.new()
	_caption.position = Vector2(36, 23)
	_caption.add_theme_font_size_override("font_size", 34)
	_caption.add_theme_constant_override("outline_size", 6)
	overlay.add_child(_caption)
	for mode in [Bench.Mode.STAND, Bench.Mode.WALK, Bench.Mode.CAST, Bench.Mode.CLEAVE]:
		_caption.text = ["静置对峙", "行走步态", "法师施法 · 主光接管", "骑士重斩 · 50 ms 顿帧"][mode]
		bench.set_mode(mode)
		bench.set_physics_process(true)
		if mode == Bench.Mode.CAST:
			bench.cast_release.connect(bench.set_physics_process.bind(false), CONNECT_ONE_SHOT)
		if mode == Bench.Mode.CLEAVE:
			bench.cleave_hitstop.connect(bench.set_physics_process.bind(false), CONNECT_ONE_SHOT)
		var count: int = [12, 74, 60, 80][mode]
		await _ticks(count)
		if mode == Bench.Mode.CAST:
			_check("cast panel captured at release", not bench.is_physics_processing()
				and bench.light_rig.spell_light.visible)
		if mode == Bench.Mode.CLEAVE:
			_check("cleave panel captured at hitstop", not bench.is_physics_processing()
				and bench.knight.rig.animation_player.speed_scale == 0.0)
		bench.set_physics_process(false)
		_check("shared camera in panel %d" % mode, bench.camera_rig.camera.global_transform == main_transform)
		shots.append(await _capture())
	bench.set_mode(Bench.Mode.STAND)
	bench.set_physics_process(true)
	await _ticks(13)
	bench.set_physics_process(false)
	bench.show_detail(1)
	_caption.position.x = 750.0
	_caption.text = "法师近景"
	bench.knight.hide()
	shots.append(await _capture())
	bench.knight.show()
	overlay.queue_free()
	return shots


func _perf_lights_active(bench: Bench) -> bool:
	var rig := bench.light_rig
	return (rig.actor_follow_light.is_visible_in_tree() and rig.actor_follow_light.light_energy > 0
		and rig.spell_light.is_visible_in_tree() and rig.spell_light.light_energy > 0
		and rig.moonlight.is_visible_in_tree() and rig.moonlight.light_energy > 0
		and bench.mage.rig.animation_player.current_animation == &"cast"
		and bench.knight.rig.animation_player.current_animation == &"heavy_cleave")


func _save_comparison(images: Array[Image], path: String) -> Error:
	const CUT := Vector2i(720, 405)
	const DETAIL := Vector2i(530, 822)
	const GUTTER := 12
	var board := Image.create_empty(2 * CUT.x + DETAIL.x + 4 * GUTTER,
		2 * CUT.y + 3 * GUTTER, false, Image.FORMAT_RGB8)
	board.fill(Color("#111e24"))
	for index in 4:
		var picture := images[index]
		picture.resize(CUT.x, CUT.y, Image.INTERPOLATE_LANCZOS)
		@warning_ignore("integer_division")
		var at := Vector2i((index % 2) * (CUT.x + GUTTER) + GUTTER, (index / 2) * (CUT.y + GUTTER) + GUTTER)
		board.blit_rect(picture, Rect2i(Vector2i.ZERO, CUT), at)
	var detail := images[4].get_region(Rect2i(612, 0, 696, 1080))
	detail.resize(DETAIL.x, DETAIL.y, Image.INTERPOLATE_LANCZOS)
	board.blit_rect(detail, Rect2i(Vector2i.ZERO, DETAIL), Vector2i(2 * CUT.x + 3 * GUTTER, GUTTER))
	return board.save_jpg(path, 0.95)


func _capture_motion_boards(bench: Bench, folder: String) -> void:
	bench.set_mode(Bench.Mode.STAND)
	bench.set_physics_process(false)
	var scene_camera := bench.detail_camera
	scene_camera.make_current()
	var overlay := CanvasLayer.new()
	bench.add_child(overlay)
	var caption := Label.new()
	overlay.add_child(caption)
	caption.add_theme_font_size_override(&"font_size", 39)
	caption.add_theme_constant_override(&"outline_size", 7)
	const STRIP_CROP := Rect2i(458, 0, 1004, 1080)
	const STRIP_PANEL := Vector2i(264, 284)
	var grip_images: Array[Image] = []
	var pair: Array = [[bench.mage, bench.knight, "mage"], [bench.knight, bench.mage, "stone_knight"]]
	for row in pair:
		var subject: Node3D = row[0]
		var other: Node3D = row[1]
		var key: String = row[2]
		var rig = row[0].rig
		other.hide()
		bench.light_rig.register_actor(bench.mage if key == "mage" else null)
		var strip: Array[Image] = []
		var axis := Vector3(-.71, .19, -.87).normalized() if key == "mage" else Vector3(.97, .24, -.58).normalized()
		var height: float = rig.actor_height
		var strip_moon := bench.light_rig.moonlight
		var strip_basis := strip_moon.global_basis
		var strip_key := (subject.global_basis * axis + Vector3.UP * 1.1 - subject.global_basis.z * .35).normalized()
		strip_moon.look_at(strip_moon.global_position - strip_key)
		caption.position = Vector2(STRIP_CROP.position.x + 14, 28)
		for action in (["idle","move","cast","dodge"] if key == "mage" else ["idle","move","heavy_cleave","stagger"]):
			var clip: Animation = rig.animation_player.get_animation(action)
			for frame in 8:
				var t := float(frame) / 7.0 * clip.length
				if action == "cast":
					t = [0., 16., 32., 45., 48., 55., 62., 72.][frame] / 60.
				elif action == "heavy_cleave":
					t = [0., 21., 37., 54., 60., 68., 80., 130.][frame] / 60.
				MotionQA.sample_pose(rig, StringName(action), t)
				var center := subject.global_position + Vector3.UP * height * 0.65
				center += subject.global_basis.x * 0.20
				var radius := 5.75 if key == "mage" else 7.1
				if action in ["cast", "heavy_cleave", "dodge"]:
					center -= subject.global_basis.z * (.36 if key == "mage" else .52)
					radius *= 1.15
				scene_camera.look_at_from_position(center + subject.global_basis * axis * radius, center)
				caption.text = "%s   %.2f s" % [action, t]
				var shot := await _read_crop(STRIP_CROP)
				shot.resize(STRIP_PANEL.x, STRIP_PANEL.y, Image.INTERPOLATE_LANCZOS)
				strip.append(shot)
		strip_moon.global_basis = strip_basis
		var name := "mage_motion_strips.jpg" if key == "mage" else "knight_motion_strips.jpg"
		_check(key + " motion strips saved", _grid(strip, 8, STRIP_PANEL).save_jpg(folder.path_join(name), 0.95) == OK)
		MotionQA.sample_pose(rig, &"idle", 0.25)
		var socket: Node3D = rig.socket(&"StaffSocket" if key == "mage" else &"SwordSocket")
		var skeleton: Skeleton3D = rig.skeleton
		var hand := skeleton.global_basis * skeleton.get_bone_global_pose(skeleton.find_bone(&"RightHand")).basis
		var moon := bench.light_rig.moonlight
		var moon_basis := moon.global_basis
		var inspection_fill := OmniLight3D.new()
		inspection_fill.light_color = Color("#d6e0e4")
		inspection_fill.light_energy = .34 if key == "mage" else .50
		inspection_fill.omni_range = 2.
		inspection_fill.light_volumetric_fog_energy = 0.
		bench.add_child(inspection_fill)
		caption.position.x = 614.0
		for index in 2:
			var center := socket.global_position
			var direction := (hand.x * .76 + hand.y * .70 + hand.z * .24).normalized() if index == 0 \
				else (hand.y * .91 - hand.x * .46 + hand.z * .25).normalized()
			var distance := .78 if key == "mage" else .94
			scene_camera.look_at_from_position(center + direction * distance, center)
			inspection_fill.global_position = center + direction * .52 + scene_camera.global_basis.x * .11
			# Preserve the shared key light, rotating it for the grip inspection view.
			var key_direction := (direction + Vector3.UP * .62 + scene_camera.global_basis.x * .36).normalized()
			moon.look_at(moon.global_position - key_direction)
			caption.text = ("法师" if key == "mage" else "石甲骑士") + (" · 正面" if index == 0 else " · 侧面")
			var shot := await _read_crop(Rect2i(600, 0, 720, 1080))
			shot.resize(460, 690, Image.INTERPOLATE_LANCZOS)
			grip_images.append(shot)
		inspection_fill.free()
		moon.global_basis = moon_basis
		other.show()
	_check("four Metal grip closeups saved", _grid(grip_images, 4, Vector2i(460, 690)).save_jpg(
		folder.path_join("hand_grip_closeups.jpg"), 0.96) == OK)
	overlay.queue_free()
	bench.light_rig.register_actor(bench.mage)
	bench.set_mode(Bench.Mode.STAND)


## Advance the actual animation and spring clocks through every intervening 60 Hz frame.
## Identical camera, light and crop across an actor's rows and the two wind conditions.
func _capture_follow(bench: Bench, folder: String) -> void:
	bench.set_mode(Bench.Mode.STAND)
	bench.set_physics_process(false)
	var camera := bench.detail_camera
	camera.make_current()
	var overlay := CanvasLayer.new()
	bench.add_child(overlay)
	var caption := Label.new()
	overlay.add_child(caption)
	caption.position = Vector2(557, 32)
	caption.add_theme_font_size_override(&"font_size", 37)
	caption.add_theme_constant_override(&"outline_size", 7)
	var spring := bench.mage.rig.cloth
	var sk := bench.mage.rig.skeleton
	var moon := bench.light_rig.moonlight
	var moon_basis := moon.global_basis
	# Keep the staff head, hands and silhouette visible throughout the inspection.
	bench.mage.rig.omen_peak.disconnect(bench._on_cast_omen)
	sk.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	var series := {
		"channel_loop":[0,16,32,48,64,80,96],
		"channel_release":[0,6,12,16,22,32,42],
		"channel_interrupted":[0,7,14,20,30,40,52],
		"cast_t1_quick":[0,5,9,14,17,22,28],
		"cast":[0,16,32,45,48,55,72],
		"cast_t3_ritual":[0,34,92,132,144,156,174],
		"poise_break":[0,11,32,48,76,112,142],
		"stagger":[0,7,14,22,29,38,46],
		"wind_off":[0,8,16,24,32,48,64],
		"wind_on":[0,8,16,24,32,48,64],
		"wind_left":[30,31,32,33],
		"wind_right":[30,31,32,33],
		"release_60hz":[11,12,13,14,15,16,17]}
	var sheets := {"mage_follow_actions":[], "knight_poise_comparison":[], "cloth_wind_comparison":[], "channel_release_consecutive":[]}
	var left: Array[Image] = []
	var right: Array[Image] = []
	const CROP := Rect2i(424,0,1072,1080)
	const PANEL := Vector2i(286,288)
	for label: String in series:
		var is_knight := label in ["stagger","poise_break"]
		var wind := label.begins_with("wind_")
		var close_pair := label in ["wind_left","wind_right"]
		var actor: CharacterBody3D = bench.knight if is_knight else bench.mage
		var rig: AdapterType = actor.rig
		bench.mage.visible = not is_knight
		bench.knight.visible = is_knight
		var axis := Vector3(.86,.38,-.63) if is_knight else Vector3(.85,.40,-.65)
		if wind:
			axis = Vector3(.55,.30,.92)
		var focus := actor.global_position + Vector3.UP * rig.actor_height * .62
		camera.look_at_from_position(focus + actor.global_basis * axis.normalized() * (7.3 if is_knight else 6.2),focus)
		var key_direction := (actor.global_basis * axis + Vector3.UP * .95 - camera.global_basis.x * .45).normalized()
		moon.look_at(moon.global_position - key_direction)
		var clip := "channel_loop" if wind else ("channel_release" if label == "release_60hz" else label)
		var clock := rig.animation_player
		bench.mage.apply_external_wind(Vector3.ZERO)
		clock.stop()
		rig.skeleton.reset_bone_poses()
		rig.play_clip(clip)
		clock.advance(0)
		spring.reset()
		var frames: Array = series[label]
		var group := "knight_poise_comparison" if is_knight else "mage_follow_actions"
		if wind:
			group = "cloth_wind_comparison"
		elif label == "release_60hz":
			group = "channel_release_consecutive"
		for f in int(frames.back())+1:
			if label == "wind_on" and f == 1:
				bench.mage.apply_external_wind(actor.global_basis * Vector3(2.0,.5,1.2))
			if close_pair and f == 1:
				var sign_x := -1.0 if label == "wind_left" else 1.0
				bench.mage.apply_external_wind(camera.global_basis.x * sign_x * 1.75 + Vector3.UP * .40)
			if f > 0:
				clock.advance(1.0/60)
			sk.advance(1.0/60)
			await RenderingServer.frame_post_draw
			if f in frames:
				caption.position = Vector2(740,125) if close_pair else Vector2(CROP.position.x+17,32)
				caption.add_theme_font_size_override(&"font_size",24 if close_pair else 37)
				caption.text = "%s   f%03d" % [label,f]
				await RenderingServer.frame_post_draw
				var native := root.get_texture().get_image()
				if close_pair:
					var detail := native.get_region(Rect2i(725,115,470,885))
					detail.convert(Image.FORMAT_RGB8)
					detail.resize(330,621,Image.INTERPOLATE_LANCZOS)
					if label == "wind_left":
						left.append(detail)
					else:
						right.append(detail)
					continue
				var shot := native.get_region(CROP)
				shot.convert(Image.FORMAT_RGB8)
				shot.resize(PANEL.x,PANEL.y,Image.INTERPOLATE_LANCZOS)
				sheets[group].append(shot)
	for group: String in sheets:
		var shots: Array[Image] = []
		shots.assign(sheets[group])
		_check(group + " saved", _grid(shots,7,PANEL).save_jpg(folder.path_join(group+".jpg"),.95)==OK)
	var paired: Array[Image] = []
	for i in left.size():
		paired.append(left[i])
		paired.append(right[i])
	_check("four consecutive matched wind pairs saved", paired.size() == 8 and _grid(paired,4,Vector2i(330,621)).save_jpg(folder.path_join("cloth_wind_consecutive.jpg"),.96)==OK)
	bench.mage.rig.omen_peak.connect(bench._on_cast_omen)
	moon.global_basis = moon_basis
	bench.mage.apply_external_wind(Vector3.ZERO)
	sk.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_PHYSICS
	bench.mage.show()
	bench.knight.show()
	overlay.free()
	bench.show_detail(0)


func _read_crop(region: Rect2i) -> Image:
	for settle in 5:
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image().get_region(region)
	image.convert(Image.FORMAT_RGB8)
	return image


func _grid(shots: Array[Image], columns: int, panel: Vector2i) -> Image:
	const GUTTER := 8
	var rows := ceili(float(shots.size()) / columns)
	var board := Image.create_empty(columns * (panel.x + GUTTER) + GUTTER,
		rows * (panel.y + GUTTER) + GUTTER, false, Image.FORMAT_RGB8)
	board.fill(Color("#111e24"))
	for index in shots.size():
		@warning_ignore("integer_division")
		var origin := Vector2i(index % columns * (panel.x + GUTTER), index / columns * (panel.y + GUTTER))
		board.blit_rect(shots[index], Rect2i(Vector2i.ZERO, panel), origin + Vector2i(GUTTER, GUTTER))
	return board


func _capture() -> Image:
	for frame in SETTLE_FRAMES:
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	return image


func _ticks(count: int) -> void:
	for index in count:
		await physics_frame


func _check(label: String, condition: bool) -> void:
	_checks[label] = condition
	if not condition:
		printerr("ACTOR BENCH FAIL ", label)


func _finish(bench: Bench) -> void:
	print("ACTOR BENCH RESULT ", JSON.stringify(_checks))
	bench.queue_free()
	await process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
	quit(1 if _checks.values().has(false) else 0)
