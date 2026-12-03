extends SceneTree
## Compare the native garment modifier on the same two live action clocks.
const Stage = preload("res://art_lab/actor_bench/ActorBench.tscn")
const Bench = preload("res://art_lab/actor_bench/actor_bench.gd")
const TICKS := 284 # Two complete knight kneels.
const WARMUP := 120
const WIND := Vector3(1.7, 0.4, 0.3)
const COLUMNS := ["physics_tick", "wall_ms", "post_to_process_ms", "process_to_predraw_ms",
	"predraw_to_post_ms", "viewport_cpu_ms", "viewport_gpu_ms", "vram_query_ms", "physics_steps"]
const TIMELINE_COLUMNS := ["post_draw_ticks_us", "draw_index"]

var bench: Bench
var process_us := 0
var predraw_us := 0
var viewport_rid: RID
var peak_bytes := 0
var light_position := Vector3.ZERO
var _timeline := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var flags := OS.get_cmdline_user_args()
	_timeline = "--timeline" in flags
	if flags.is_empty():
		printerr("Expected output JSON path")
		quit(2)
		return
	bench = Stage.instantiate()
	root.add_child(bench)
	var quality := bench.light_rig.audit_render_quality(bench)
	if not quality.ok or not _valid_window() or bench.mage.rig.cloth == null \
			or bench.asset_source != "character_glb" or Engine.physics_ticks_per_second != 60:
		printerr("Expected live 60 Hz character rigs in a native 1080p Metal window")
		quit(2)
		return
	viewport_rid = root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport_rid, true)
	process_frame.connect(func(): process_us = Time.get_ticks_usec())
	RenderingServer.frame_pre_draw.connect(func(): predraw_us = Time.get_ticks_usec())
	bench.knight.rig.clip_finished.connect(func(clip: StringName):
		if clip == &"poise_break":
			bench.knight.rig.play_clip(clip))
	bench.start_performance_loop()
	await bench.cast_omen
	light_position = bench.light_rig.spell_light.global_position
	var camera := bench.camera_rig.camera.global_transform
	var sequence := [true, false, false, true]
	if "--reverse" in flags:
		sequence = [false, true, true, false]
	var blocks := []
	for active: bool in sequence:
		_reset(active)
		for i in WARMUP:
			await RenderingServer.frame_post_draw
		await physics_frame
		_rewind()
		var first_tick := Engine.get_physics_frames()
		await RenderingServer.frame_post_draw
		var first_draw := Engine.get_frames_drawn()
		var clock_start := _clock_anchor() if _timeline else {}
		var samples := await _measure(first_tick)
		var clock_end := _clock_anchor() if _timeline else {}
		var clips := [bench.mage.rig.animation_player.current_animation, bench.knight.rig.animation_player.current_animation]
		var lamp := bench.light_rig.spell_light
		if clips[0] != "channel_loop" or clips[1] != "poise_break" or bench.mage.rig.cloth.active != active \
				or not bench.mage.rig.cloth.external_force.is_equal_approx(WIND) \
				or not lamp.is_visible_in_tree() or not lamp.global_position.is_equal_approx(light_position) \
				or not bench.camera_rig.camera.is_current() or not bench.camera_rig.camera.global_transform.is_equal_approx(camera):
			printerr("Invalid block: clips=", clips, " cloth=", bench.mage.rig.cloth.active, "/", active,
				" wind=", bench.mage.rig.cloth.external_force, " light=", lamp.is_visible_in_tree(), "/", lamp.global_position,
				" camera=", bench.camera_rig.camera.is_current(), "/", bench.camera_rig.camera.global_transform, " expected=", camera)
			quit(2)
			return
		var block := {"cloth": active, "frames": samples, "start_tick": first_tick, "start_draw": first_draw,
			"clips": clips, "camera": str(camera), "light": str(lamp.global_transform)}
		if _timeline:
			block.merge({"clock_start": clock_start, "clock_end": clock_end})
		blocks.append(block)
	var end_quality := bench.light_rig.audit_render_quality(bench)
	if not end_quality.ok or not _valid_window():
		printerr("Render conditions changed during measurement")
		quit(2)
		return
	var stats := {
		"device": RenderingServer.get_video_adapter_name(), "engine": Engine.get_version_info().string,
		"driver": RenderingServer.get_current_rendering_driver_name(), "renderer": RenderingServer.get_current_rendering_method(),
		"render_target_px": [root.get_texture().get_width(), root.get_texture().get_height()],
		"window_px": [root.size.x, root.size.y], "window_mode": root.mode, "borderless": root.borderless,
		"screen_px": str(DisplayServer.screen_get_size(root.current_screen)), "screen_scale": DisplayServer.screen_get_scale(root.current_screen),
		"refresh_hz": DisplayServer.screen_get_refresh_rate(root.current_screen), "render_scale": root.scaling_3d_scale,
		"frame_queue_size": ProjectSettings.get_setting("rendering/rendering_device/vsync/frame_queue_size"),
		"quality": quality, "end_quality": end_quality, "columns": COLUMNS + TIMELINE_COLUMNS if _timeline else COLUMNS, "blocks": blocks,
		"physics_hz": Engine.physics_ticks_per_second, "ticks_per_block": TICKS, "warmup_frames": WARMUP,
		"peak_vram_mib": float(peak_bytes) / 1048576.0, "camera": str(camera), "fov": bench.camera_rig.camera.fov,
		"wind": str(WIND), "spell_light_world": str(light_position), "workload": "channel_loop + poise_break",
		"args": flags.slice(1)}
	var file := FileAccess.open(flags[0], FileAccess.WRITE)
	if file == null:
		printerr("Cannot write ", flags[0])
		quit(2)
		return
	file.store_string(JSON.stringify(stats))
	file.close()
	if "--capture-pair" in flags:
		for active: bool in [false, true]:
			if not await _capture(active, flags[0]):
				printerr("Cannot save native frame pair")
				quit(2)
				return
	print("PACING ", flags[0], " blocks=", blocks.size())
	quit()


func _valid_window() -> bool:
	var cli := OS.get_cmdline_args()
	return root.mode in [Window.MODE_WINDOWED, Window.MODE_MAXIMIZED] \
		and root.get_texture().get_size() == Vector2(1920, 1080) and root.scaling_3d_scale == 1.0 \
		and RenderingServer.get_current_rendering_driver_name() == "metal" \
		and RenderingServer.get_current_rendering_method() == "forward_plus" \
		and DisplayServer.window_get_vsync_mode() == DisplayServer.VSYNC_DISABLED and Engine.max_fps == 0 \
		and "--fixed-fps" not in cli and "--frame-delay" not in cli


func _reset(active: bool) -> void:
	bench.start_performance_loop()
	bench.mage.apply_external_wind(WIND)
	bench.mage.rig.cloth.active = active
	_rewind()
	bench._on_cast_omen()
	bench.light_rig.spell_light.global_position = light_position
	bench._spell_core.global_position = light_position


func _rewind() -> void:
	for actor in [bench.mage, bench.knight]:
		actor.rig.animation_player.stop()
		actor.rig.play_clip(&"channel_loop" if actor == bench.mage else &"poise_break")
		actor.rig.animation_player.advance(0.0)
	bench.mage.rig.cloth.reset()


## Bind engine ticks to the host clock outside the timed loop for native trace correlation.
func _clock_anchor() -> Dictionary:
	var before := Time.get_ticks_usec()
	var epoch := Time.get_unix_time_from_system()
	return {"before_us": before, "epoch_s": epoch, "after_us": Time.get_ticks_usec()}


func _measure(first_tick: int) -> Array:
	var rows := []
	var last := Time.get_ticks_usec()
	var last_tick := Engine.get_physics_frames()
	while last_tick - first_tick < TICKS:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		var tick := Engine.get_physics_frames()
		var before_query := Time.get_ticks_usec()
		peak_bytes = maxi(peak_bytes, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED))
		var query_ms := (Time.get_ticks_usec() - before_query) / 1000.0
		var row := [tick - first_tick, (now - last) / 1000.0, (process_us - last) / 1000.0,
			(predraw_us - process_us) / 1000.0, (now - predraw_us) / 1000.0,
			RenderingServer.viewport_get_measured_render_time_cpu(viewport_rid),
			RenderingServer.viewport_get_measured_render_time_gpu(viewport_rid), query_ms, tick - last_tick]
		if _timeline:
			row.append_array([now, Engine.get_frames_drawn()])
		rows.append(row)
		last_tick = tick
		last = now
	return rows


## Capture after timing. Step the actual poses and cloth at 60 Hz with matching fog phases.
func _capture(active: bool, output: String) -> bool:
	bench.set_physics_process(false)
	var skeleton := bench.mage.rig.skeleton
	skeleton.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	_reset(active)
	while Engine.get_frames_drawn() % 16 != 0:
		await RenderingServer.frame_post_draw
	for i in 64:
		bench.mage.rig.step(1.0 / 60)
		bench.knight.rig.step(1.0 / 60)
		skeleton.advance(1.0 / 60)
		await RenderingServer.frame_post_draw
	var shot := root.get_texture().get_image()
	var suffix := "-on.png" if active else "-off.png"
	return shot.get_size() == Vector2i(1920, 1080) and shot.save_png(output.get_basename() + suffix) == OK
