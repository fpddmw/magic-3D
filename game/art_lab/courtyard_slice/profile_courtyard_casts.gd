extends SceneTree
## Measure presented frames across the first cast, including the input frame.
## Run with the same uncapped native display flags as capture_courtyard_stage2a.gd.
const Room = preload("CourtyardSlice.tscn")
const OUT := "res://../.local/courtyard_build/live_casts/"
var beats: Array[StringName] = []

func _initialize() -> void:
	call_deferred("_run")

func _on_beat(beat: StringName) -> void:
	beats.append(beat)

func _run() -> void:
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
	var report := {"driver":"metal", "display_driver":DisplayServer.get_name(), "viewport":str(root.get_visible_rect().size),
		"drawable":str(DisplayServer.window_get_size()), "samples":{},
		"method":"Wall time between post-draw callbacks on the specified display driver. Fresh playable room per cast, real ledger and actors. Includes input frame. No capture or disk I/O during sampling."}
	var ok := root.get_texture().get_size() == Vector2(1920,1080) and DisplayServer.window_get_size() == Vector2i(1920,1080)
	for id in [&"f03", &"gravity_horizon_ritual"]:
		var room := Room.instantiate()
		root.add_child(room)
		room.knight.target = null
		room.set_playable(false)
		for warm in 120: await RenderingServer.frame_post_draw
		beats.clear()
		room.stage.beat_observed.connect(_on_beat)
		var mirror: Object = room.reflection.reflected_view
		var target: Vector3 = room.knight.global_position if id == &"f03" else Vector3(-4.4,0.,-2.95)
		var rows := []
		var samples: Array[float] = []
		var previous := Time.get_ticks_usec()
		var started: bool = room.start_spell(id, target)
		var input_ms := (Time.get_ticks_usec()-previous)*.001
		ok = ok and started
		for index in 360:
			await RenderingServer.frame_post_draw
			var now := Time.get_ticks_usec()
			var elapsed := (now-previous)*.001
			previous = now
			var reading: Dictionary = room.stage.readout_bus.latest(&"compression_phase")
			rows.append({"frame":index, "ms":elapsed, "beat":beats.duplicate(),
				"age_s":room.stage.age if room.stage.spec else null, "phase":reading.get("phase_index"),
				"carrier":is_instance_valid(room.stage.carrier), "focused":root.has_focus() if DisplayServer.get_name() != "embedded" else null})
			beats.clear()
			samples.append(elapsed)
		samples.sort()
		var fixed_mirror: bool = mirror == room.reflection.reflected_view
		ok = ok and fixed_mirror
		report.samples[id] = {"started":started, "input_ms":input_ms, "same_reflection_target":fixed_mirror,
			"median_ms":(samples[179]+samples[180])*.5, "p95_ms":samples[341], "max_ms":samples.back(), "frames":rows}
		room.free()
		await process_frame
	var file := FileAccess.open(output.path_join("live_casts.json"),FileAccess.WRITE)
	if file: file.store_string(JSON.stringify(report,"  "))
	quit(0 if ok and file != null else 1)
