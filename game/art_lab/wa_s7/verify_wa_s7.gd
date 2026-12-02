extends SceneTree

const Bench = preload("res://art_lab/wa_s7/bench.tscn")
const SCENARIOS := ["S7-1", "S7-2", "S7-3", "S7-4", "C1/C2"]
const FRACTURE_CHECKS := ["all_live_shards_are_convex_array_meshes", "direction_changes_geometry_at_constant_seed",
	"seed_changes_geometry_at_constant_direction", "all_shard_masses_close_exactly", "all_hosts_keep_colliding_rims",
	"jolt_ray_hits_generated_rim"]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or args[0].is_empty():
		printerr("Usage: verify_wa_s7.gd -- <audit.json>")
		quit(1)
		return
	# Godot's working directory under --path is the project directory.
	var output := args[0] if args[0].is_absolute_path() else ProjectSettings.globalize_path("res://../" + args[0])
	output = output.simplify_path()
	var bench := Bench.instantiate()
	root.add_child(bench)
	var scenarios: Dictionary = await bench.run_scenarios()
	var passed := 0
	var total := 0
	var errors: Array[String] = []
	for id in SCENARIOS:
		var checks: Dictionary = scenarios.get(id, {}).get("checks", {})
		if checks.is_empty():
			errors.append("Missing checks for %s" % id)
		for name in checks:
			total += 1
			if checks[name] == true:
				passed += 1
			else:
				errors.append("%s/%s" % [id, name])
	if not scenarios.get("C1/C2", {}).get("checks", {}).has_all(FRACTURE_CHECKS):
		errors.append("Missing required C1/C2 measurements")
	var physics_engine: String = ProjectSettings.get_setting("physics/3d/physics_engine")
	if physics_engine != "Jolt Physics":
		errors.append("Expected Jolt Physics, got %s" % physics_engine)
	var audit := {"physics_engine": physics_engine,
		"physics_ticks_per_second": Engine.physics_ticks_per_second, "scenarios": scenarios,
		"passed": passed, "total": total, "errors": errors}
	var err := DirAccess.make_dir_recursive_absolute(output.get_base_dir())
	if err == OK:
		var file := FileAccess.open(output, FileAccess.WRITE)
		if file:
			file.store_string(JSON.stringify(audit, "\t") + "\n")
			file.flush()
			err = file.get_error()
			file.close()
		else:
			err = FileAccess.get_open_error()
	if err != OK:
		errors.append("Could not write %s (%s)" % [output, error_string(err)])
	for error in errors:
		printerr("WA S7 FAIL ", error)
	print("WA S7 JOLT BENCH %d/%d passed | %s" % [passed, total, output])
	quit(0 if errors.is_empty() else 1)
