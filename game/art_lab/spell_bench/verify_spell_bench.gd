extends "readout_verifier.gd"

const Bench = preload("SpellBench.tscn")
const Evidence = preload("spell_evidence.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var bench = Bench.instantiate()
	root.add_child(bench)
	await ticks(12)
	expect("production character rigs", bench.valid_assets)
	var shared_runner: int = bench.runner.get_instance_id()
	var shared_ledger: int = bench.world.ledger.get_instance_id()
	var readouts := [&"realized_extent", &"body_custody", &"phase_fraction", &"compression_phase"]
	var samples := {}
	for index in bench.RECIPES.size():
		bench.load_sample(index)
		var id: StringName = bench.RECIPES[index]
		expect(String(id) + " starts from bench input", bench.start_spell())
		await ticks(126)
		var sample: Dictionary = bench.stage.readout_bus.latest(readouts[index])
		samples[id] = not sample.is_empty()
		expect(String(id) + " produces provider snapshot", not sample.is_empty())
		expect(String(id) + " play cues", "draw" in bench.cues)
		bench.session.cancel()
		await ticks(36)
		expect(String(id) + " has no new pooled objects or stale cast", pool_intact(bench.stage) and not bench.stage.cast_active)
	expect("bench samples keep the same HallWorld ledger and runner", bench.world.ledger.get_instance_id() == shared_ledger \
		and bench.runner.get_instance_id() == shared_runner and balanced(bench.world))
	expect("water has a frozen lot and a visible pooled surface", bench.ice_mass_mg() > 0 \
		and bench.stage.form_pool.has_sheet_at(bench.pool.global_position))
	if DisplayServer.get_name() != "headless":
		var output := "user://spell_bench"
		if not OS.get_cmdline_user_args().is_empty():
			output = OS.get_cmdline_user_args()[0]
		var evidence := Evidence.new()
		expect("native evidence rendered", await evidence.generate(self, bench, output))
	bench.free()
	await process_frame
	finish("SPELL BENCH", samples)
