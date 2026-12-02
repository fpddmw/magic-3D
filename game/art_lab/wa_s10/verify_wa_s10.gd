extends SceneTree

const Bench = preload("bench.tscn")
const Scenario = preload("scenario.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var benches := {}
	for take in Scenario.TAKES:
		var bench = Bench.instantiate()
		bench.take = take
		bench.position.x = benches.size() * 72.0
		root.add_child(bench)
		benches[take] = bench
	for _tick in Scenario.RUN_TICKS + 3:
		await physics_frame
	var audit := {"engine": Engine.get_version_info().string, "physics_hz": Engine.physics_ticks_per_second, "scenarios": {}}
	for take in benches:
		var bench = benches[take]
		var result: Dictionary = bench.scenario.report()
		result.checks.readout_drives_visible_grit = bench.visible_packet_peak >= 10 and bench.camera.is_inside_tree()
		if take in ["well", "interrupted"]:
			result.checks.readout_drives_precursor_cracks = bench.visible_crack_steps > 0
		result.visible_packet_peak = bench.visible_packet_peak
		result.visible_crack_steps = bench.visible_crack_steps
		audit.scenarios[take] = result
		for key in result.checks:
			if result.checks[key]:
				passed += 1
			else:
				failed += 1
				push_error("FAILED [%s/%s]" % [take, key])
	audit.passed = passed
	audit.total = passed + failed
	var args := OS.get_cmdline_user_args()
	var path: String = args[0] if not args.is_empty() else ".local/wa_s10/s10_audit.json"
	if path.is_relative_path():
		path = OS.get_environment("PWD").path_join(path)
	var error := DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE) if error == OK else null
	if not file:
		push_error("Could not write WA S10 audit: " + path)
		quit(1)
		return
	file.store_string(JSON.stringify(audit, "\t") + "\n")
	file.close()
	print("GATE_WA_S10 %d/%d passed  %s" % [passed, passed + failed, path])
	quit(0 if failed == 0 else 1)
