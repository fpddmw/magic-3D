extends SceneTree
## Measure time between render completions across the first cast, including its input frame.
## On macOS use --embedded --debug --windowed for a Metal drawable without a desktop window.
const Room = preload("res://art_lab/courtyard_slice/CourtyardSlice.tscn")
const OUT := "user://courtyard_build/live_casts/"
var beats: Array[StringName] = []
var idle_us := 0
var pre_draw_us := 0

func _initialize() -> void:
	call_deferred("_run")

func _on_beat(beat: StringName, _point: Vector3) -> void:
	beats.append(beat)

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		await _verify_profile_inputs()
		return
	if RenderingServer.get_current_rendering_driver_name() != "metal":
		push_error("Live courtyard profiling requires a native Metal viewport.")
		quit(1)
		return
	var output := ProjectSettings.globalize_path(OUT)
	if not OS.get_cmdline_user_args().is_empty():
		output = ProjectSettings.globalize_path(OS.get_cmdline_user_args()[0])
	if DirAccess.make_dir_recursive_absolute(output) != OK:
		quit(1)
		return
	var whole_cast := "--whole-cast" in OS.get_cmdline_user_args()
	if whole_cast:
		process_frame.connect(func(): idle_us = Time.get_ticks_usec())
		RenderingServer.frame_pre_draw.connect(func(): pre_draw_us = Time.get_ticks_usec())
	var report := {"driver":"metal", "display_driver":DisplayServer.get_name(), "viewport":str(root.get_visible_rect().size),
		"drawable":str(DisplayServer.window_get_size()), "samples":{},
		"whole_cast":whole_cast,
		"method":"Wall time between post-draw callbacks on the specified display driver. Fresh playable room per cast, real ledger and actors. Includes input frame. No capture or disk I/O during sampling."}
	var ok := root.get_texture().get_size() == Vector2(1920,1080) and DisplayServer.window_get_size() == Vector2i(1920,1080)
	for id in [&"f03", &"gravity_horizon_ritual"]:
		var room := Room.instantiate()
		root.add_child(room)
		room.knight.target = null
		room.set_playable(false)
		for warm in 120: await RenderingServer.frame_post_draw
		beats.clear()
		room.mage.cast_window.connect(_on_beat)
		var mirror: Object = room.reflection.reflected_view
		var target: Vector3 = room.knight.global_position + Vector3.UP if id == &"f03" else Vector3(-4.4,0.,-2.95)
		var rows := []
		var samples: Array[float] = []
		var start_epoch := Time.get_unix_time_from_system()
		var previous := Time.get_ticks_usec()
		var start_tick := Engine.get_physics_frames()
		var started: bool = room.start_spell(id, target)
		var input_ms := (Time.get_ticks_usec()-previous)*.001
		ok = ok and started
		var index := 0
		var ended_tick := -1
		# Fixed frame counts cover less spell time when rendering is faster.
		# The full-cast mode covers input through retirement plus 12 physics ticks.
		while whole_cast or index < 360:
			await RenderingServer.frame_post_draw
			var now := Time.get_ticks_usec()
			var begin := previous
			var elapsed := (now-previous)*.001
			previous = now
			var reading: Dictionary = room.stage.readout_bus.latest(&"compression_phase")
			rows.append({"frame":index, "ms":elapsed, "beat":beats.duplicate(),
				"age_s":room.session.elapsed if room.stage.cast_active else null, "phase":reading.get("phase_index"),
				"carrier":room.stage.form_pool.slots.any(func(slot): return slot.leased), "focused":root.has_focus() if DisplayServer.get_name() != "embedded" else null})
			beats.clear()
			samples.append(elapsed)
			if whole_cast:
				var tick := Engine.get_physics_frames() - start_tick
				var row: Dictionary = rows.back()
				row.physics_tick = tick
				row.from_post_to_idle_ms = (idle_us - begin) * .001
				row.idle_to_pre_ms = (pre_draw_us - idle_us) * .001
				row.draw_ms = (now - pre_draw_us) * .001
				if not room.stage.cast_active and ended_tick < 0:
					ended_tick = tick
				if ended_tick >= 0 and tick - ended_tick >= 12: break
				if not started or tick > 1200:
					ok = false
					break
			index += 1
		samples.sort()
		var by_cost := rows.duplicate()
		by_cost.sort_custom(func(a, b): return a.ms > b.ms)
		var active_frames := by_cost.filter(func(row): return row.age_s != null)
		var fixed_mirror: bool = mirror == room.reflection.reflected_view
		ok = ok and fixed_mirror
		report.samples[id] = {"started":started, "start_unix_time":start_epoch, "input_ms":input_ms,
			"slowest_active":active_frames.slice(0,5), "slowest_including_tail":by_cost.slice(0,5), "same_reflection_target":fixed_mirror,
			"median_ms":(samples[(samples.size()-1)/2]+samples[samples.size()/2])*.5,
			"p95_ms":samples[ceili(.95*samples.size())-1], "max_ms":samples.back(), "frames":rows}
		room.interrupt_spell()
		await process_frame
		room.free()
		await process_frame
	var file := FileAccess.open(output.path_join("live_casts.json"),FileAccess.WRITE)
	if file: file.store_string(JSON.stringify(report,"  "))
	# Allow the audio mixer to retire stopped WAV playbacks after the last sample.
	await create_timer(.2, true, false, true).timeout
	quit(0 if ok and file != null else 1)


func _verify_profile_inputs() -> void:
	var passed := 0
	for id in [&"f03", &"gravity_horizon_ritual"]:
		var room := Room.instantiate()
		room.playable_mode = false
		root.add_child(room)
		await physics_frame
		var pool_size: int = room.stage.form_pool.allocated_slots
		if room.start_spell(id):
			for i in 110:
				await physics_frame
			var kind := &"compression_phase" if id == &"gravity_horizon_ritual" else &"realized_extent"
			if not room.stage.readout_bus.latest(kind).is_empty() and room.stage.form_pool.allocated_slots == pool_size \
					and room.stage.runtime_allocations_during_cast == 0:
				passed += 1
		room.interrupt_spell()
		await process_frame
		room.free()
		await process_frame
	print("COURTYARD PROFILE INPUTS %d/2 passed (headless)" % passed)
	quit(0 if passed == 2 else 1)
