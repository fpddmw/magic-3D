extends SceneTree
## Run with --fixed-fps 60. The first user argument is the audit path, relative
## to the workspace root or absolute. --capture=<path> also saves four paired views.
const Bench = preload("res://art_lab/wa_s8/bench.gd")
const Scene = preload("res://art_lab/wa_s8/bench.tscn")
const G := PhysicsScalesV04.G0_M_S2
const BUDGET_TICKS := [370, 3330, 155, 95]

var _results: Dictionary[int, Dictionary]
var _checks: Dictionary[String, bool]


func _initialize() -> void:
	_run.call_deferred()


func _check(id: String, passed: bool) -> void:
	_checks[id] = passed
	if not passed:
		printerr("WA_S8 FAIL ", id)


func _path(path: String) -> String:
	return ProjectSettings.globalize_path("res://../").path_join(path).simplify_path() if path.is_relative_path() else path


func _run() -> void:
	var output := _path(".local/wa_s8/s8_audit.json")
	var capture := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="):
			capture = _path(arg.trim_prefix("--capture="))
		else:
			output = _path(arg)
	var bench: Bench = Scene.instantiate()
	bench.auto_start = false
	bench.case_finished.connect(func(take, metrics): _results[take] = metrics)
	root.add_child(bench)
	_check("Jolt at 60 physics ticks/s", ProjectSettings.get_setting("physics/3d/physics_engine") == "Jolt Physics"
		and Engine.physics_ticks_per_second == 60)
	var render := not capture.is_empty() and DisplayServer.get_name() != "headless"
	if render:
		RenderingServer.render_loop_enabled = false
	var frames: Array[Image] = []
	for take in range(1, 5):
		bench.start_case(take)
		for i in BUDGET_TICKS[take - 1]:
			await physics_frame
			if _results.has(take):
				break
		_check("S8-%d fixture completed" % take, _results.get(take, {}).get("setup_ok", false))
		await process_frame
		if render and _results.has(take):
			RenderingServer.force_draw(false, 0.)
			frames.append(root.get_texture().get_image())
	_assert_results()
	if not capture.is_empty():
		_check("four paired views saved", _save_views(frames, capture))
	bench.free()

	var failed := _checks.keys().filter(func(id): return not _checks[id])
	var audit := {
		"godot": Engine.get_version_info().string,
		"physics_engine": ProjectSettings.get_setting("physics/3d/physics_engine"),
		"physics_ticks_per_second": Engine.physics_ticks_per_second,
		"passed": _checks.size() - failed.size(), "total": _checks.size(), "failed": failed,
		"checks": _checks, "scenarios": {"S8-1": _results.get(1, {}), "S8-2": _results.get(2, {}),
			"S8-3": _results.get(3, {}), "S8-4": _results.get(4, {})},
	}
	var dir_error := DirAccess.make_dir_recursive_absolute(output.get_base_dir())
	var file := FileAccess.open(output, FileAccess.WRITE) if dir_error == OK else null
	if not file:
		printerr("WA_S8 failed to open audit ", output)
		quit(1)
		return
	file.store_string(JSON.stringify(audit, "\t") + "\n")
	var write_error := file.get_error()
	file.close()
	print("WA_S8 ", JSON.stringify({"passed": audit.passed, "total": audit.total, "failed": failed, "output": output}))
	quit(0 if failed.is_empty() and write_error == OK else 1)


func _assert_results() -> void:
	var contact := _results.get(1, {}) as Dictionary
	_check("S8-1 wide slab held for three seconds and after piercing", contact.get("slab_drift_3s_m", INF) < .006
		and contact.get("slab_drift_after_puncture_m", INF) < .006 and contact.get("slab_y_m", 0.) > 1.85
		and contact.get("core_y_m", INF) < .09)
	_check("S8-1 contact and puncture receipts match the two thresholds", contact.get("normal_receipts", 0) == 1
		and contact.get("puncture_receipts", 0) == 1 and contact.get("punctured_ids", []) == ["core"]
		and absf(contact.get("slab_pressure_Pa", 0.) - 1848.56) < 1.
		and absf(contact.get("core_pressure_Pa", 0.) - 66_547.99) < 2.
		and absf(contact.get("local_load_ratio", 0.) - 1176. / 2200.) < .001)
	_check("S8-1 two wide slabs overload the control patch", contact.get("collapse_receipts", 0) == 1
		and contact.get("overload_slab_y_m", INF) < .12
		and absf(contact.get("overload_load_ratio", 0.) - 2352. / 2200.) < .001)

	var zero := _results.get(2, {}) as Dictionary
	_check("S8-2 empty and loaded accounts match at one and 55 seconds", zero.get("empty_micro_1s", 0) == 840_000
		and zero.get("loaded_micro_1s", 0) == 840_000 and zero.get("empty_micro_total", 0) == 46_200_000
		and zero.get("loaded_micro_total", 0) == 46_200_000)
	var start: Array = zero.get("start_heights_m", [])
	var end: Array = zero.get("end_heights_m", [])
	_check("S8-2 three masses stay airborne", start.size() == 3 and end.size() == 3
		and absf(start[0] - 1.78) < .005 and absf(start[1] - 1.4) < .005 and absf(start[2] - 1.6) < .005
		and absf(end[0] - start[0]) < .02 and absf(end[1] - start[1]) < .02 and absf(end[2] - start[2]) < .02)
	_check("S8-2 180 N·s moves the beam across more than two meters", zero.get("beam_travel_m", 0.) > 2.
		and absf(zero.get("beam_vx_m_s", 0.) - 180. / 4500.) < .0001 and zero.get("beam_flight_s", 0.) == 54.)

	var upkeep := _results.get(3, {}) as Dictionary
	_check("S8-3 actual account debits scale fourfold over 60 steps", upkeep.get("small_steps", 0) == 60
		and upkeep.get("large_steps", 0) == 60 and upkeep.get("small_micro", 0) == 840_000
		and upkeep.get("large_micro", 0) == 3_360_000)
	_check("S8-3 no supported step after exhaustion", upkeep.get("ended_before_second_unpaid_step", false)
		and absf(upkeep.get("funded_y_m", 0.) - 1.7) < .005
		and absf(upkeep.get("first_unpaid_vy_m_s", 0.) + G / 60.) < .005
		and upkeep.get("beam_floor_y_m", INF) < .12 and upkeep.get("end_receipts", 0) == 2)

	var crush := _results.get(4, {}) as Dictionary
	_check("S8-4 extra 3g shortens the projectile range", crush.get("control_range_m", 0.) > 4.
		and crush.get("pressed_range_m", INF) < crush.get("control_range_m", 0.) * .72
		and absf(crush.get("delta_y_m_s2", 0.) + 3. * G) < .001)
	_check("S8-4 finite thrust only hovers in the control", absf(crush.get("control_hover_y_m", 0.) - 1.8) < .01
		and crush.get("pressed_hover_y_m", INF) < .135)


func _save_views(frames: Array[Image], path: String) -> bool:
	if frames.size() != 4 or frames.any(func(frame): return not frame or frame.is_empty()):
		return false
	var size := frames[0].get_size()
	var paired := Image.create_empty(size.x * 2, size.y * 2, false, Image.FORMAT_RGB8)
	for i in frames.size():
		frames[i].convert(Image.FORMAT_RGB8)
		var offset := Vector2i((i % 2) * size.x, (i >> 1) * size.y)
		paired.blit_rect(frames[i], Rect2i(Vector2i.ZERO, size), offset)
	return paired.save_png(path) == OK
