extends SceneTree
## A fixed-rate feed through the frozen equation and the production Stage.
const Bus = preload("res://art_kit/spells/spell_readout_bus.gd")
const Stage = preload("res://art_kit/spells/spell_stage.gd")
const Spec = preload("res://art_kit/spells/spell_presentation_spec.gd")
const Audio = preload("res://art_kit/spells/spell_channel_audio.gd")
const Scales = preload("res://world_law/physics_scales_v0_4.gd")
const SAMPLE_COUNT := 600
const DT := 1.0 / 60.0
const END_CHI := 1.2
const WORK_J := 220000.0
const METRICS := ["radiative_light_energy", "lens_absorption", "core_scale", "redshift_quench",
	"light_color_r", "light_color_g", "light_color_b", "audio_cutoff_hz", "audio_duck_db"]

var checks := {}


func _initialize() -> void:
	run.call_deferred()


func expect(label: String, passed: bool) -> void:
	checks[label] = passed
	if not passed: push_error("TRANSITION CONTINUITY: " + label)


func _end_mass(field: float) -> int:
	var low := 1_000_000
	var high := 1_000_000_000
	while low < high:
		@warning_ignore("integer_division")
		var mid := low + (high - low) / 2
		if Scales.evaluate_compression_state(mid, field, WORK_J).horizon_ratio < END_CHI:
			low = mid + 1
		else:
			high = mid
	return low


func run() -> void:
	var recipe := load("res://art_kit/spells/recipes/v0_4/gravity_horizon_ritual.tres").duplicate(true) as Spec
	var normal_limit := recipe.max_channel_s
	# A test-only timeout extension gives the full ten-second ramp to this fixture.
	recipe.max_channel_s = maxf(normal_limit, SAMPLE_COUNT * DT + DT)
	var stage := Stage.new()
	for label in ["Ground", "Shapes", "Volume", "Fragments"]:
		var layer := Node3D.new()
		layer.name = label
		stage.add_child(layer)
	root.add_child(stage)
	var origin := Vector3(0, 0, -2.0)
	var opened := stage.begin_channel(recipe, Vector3.ZERO, Vector3.FORWARD, origin)
	expect("opens the production sustained channel", opened)
	if not opened:
		_write({"passed":false,"checks":checks,"samples":0})
		quit(1)
		return
	var field: float = recipe.operations[0].params.field_G
	var end_mass := _end_mass(field)
	var peaks := {}
	var max_step_delta := {}
	var max_step_frame := {}
	var previous := {}
	var rows: Array[Dictionary] = []
	var visited: Array[int] = []
	var lens_seen := false
	var shell_seen := false
	var redshift_before_horizon := false
	var packets_match := true
	var presentation_matches := true
	var audio_bus := AudioServer.get_bus_index(&"Environment")
	var audio_baseline := AudioServer.get_bus_volume_db(audio_bus) if audio_bus >= 0 else 0.0
	for frame in SAMPLE_COUNT:
		await physics_frame
		var t := float(frame) / float(SAMPLE_COUNT - 1)
		var feed := smoothstep(0.0, 1.0, t)
		var mass := roundi(end_mass * feed)
		var state := Scales.evaluate_compression_state(mass, field, WORK_J * feed)
		state.merge({"field_GM":field, "captured_count":0, "swirl_bodies":[]})
		stage.push_readout(&"compression_phase", state)
		stage.advance(DT)
		var view := stage.readout_presentation()
		var packet := stage.readout_bus.latest(&"compression_phase")
		packets_match = packets_match and packet.get("mass_kg", -1.0) == state.mass_kg \
			and Bus.ORDER_PARAMETERS.all(func(key): return packet.get(key) == state[key])
		if visited.is_empty() or visited[-1] != state.phase_index: visited.append(state.phase_index)
		redshift_before_horizon = redshift_before_horizon or (state.redshift_quench > 0.0 and state.horizon_ratio < 1.0)
		var observed := _visual_sample(stage, view, audio_baseline)
		lens_seen = lens_seen or observed.lens_bound
		shell_seen = shell_seen or observed.shell_bound
		presentation_matches = presentation_matches and is_equal_approx(observed.radiative_light_energy, view.radiative_light_energy) \
			and is_equal_approx(observed.lens_absorption, view.lens_absorption) \
			and is_equal_approx(observed.core_scale, view.core_scale) \
			and is_equal_approx(observed.audio_cutoff_hz, view.audio_cutoff_hz)
		for key in METRICS:
			peaks[key] = maxf(peaks.get(key, 0.0), absf(observed[key]))
			if previous.has(key):
				var difference := absf(observed[key] - previous[key])
				if difference > max_step_delta.get(key, 0.0):
					max_step_delta[key] = difference
					max_step_frame[key] = frame
		observed.merge({"frame":frame,"mass_mg":mass,"temperature_K":state.temperature_K,
			"horizon_ratio":state.horizon_ratio,"phase_index":state.phase_index,"radiative_power_W":state.radiative_power_W})
		rows.append(observed)
		previous = observed
	var first := rows[0]
	var last := rows[-1]
	var limits := {"radiative_light_energy":peaks.radiative_light_energy * .08,
		"lens_absorption":.08,"core_scale":.008,"redshift_quench":.08,
		"light_color_r":.08,"light_color_g":.08,"light_color_b":.08,
		"audio_cutoff_hz":1000.0,"audio_duck_db":1.5}
	expect("600 consecutive 60 Hz samples were accepted", rows.size() == SAMPLE_COUNT and packets_match and stage.channel_status().open)
	expect("sampled scene values agree with the continuous presentation", presentation_matches)
	expect("feed visits 0, 1, 2, 3 and 4 with redshift before the horizon", visited == [0,1,2,3,4] and redshift_before_horizon)
	expect("empty well starts blackbody-dark at 293.15 K", first.mass_mg == 0 and first.temperature_K == 293.15
		and first.horizon_ratio == 0.0 and first.core_scale == 0.0 and first.radiative_light_energy == 0.0)
	expect("closed endpoint has chi 1.2, full absorption and zero lamp output", absf(last.horizon_ratio-END_CHI)<.0001
		and last.lens_absorption == 1.0 and last.radiative_light_energy == 0.0 and last.redshift_quench == 1.0)
	expect("the mantle grows and contracts to zero visible radius", peaks.core_scale > .04 and last.core_scale == 0.0)
	expect("the actual audio filter sweeps from 20 kHz to 480 Hz with a full duck", first.audio_cutoff_hz == 20000.0
		and is_equal_approx(last.audio_cutoff_hz,480.0) and is_equal_approx(last.audio_duck_db,-18.0))
	for key in METRICS:
		expect(key + " adjacent step below limit", max_step_delta.get(key, 0.0) < limits[key])
	stage.end_channel()
	expect("channel retirement needs no invented energy bill", stage.spec == null and stage.readout_presentation().release_events == 0)
	expect("retirement preserves the filter at the instant of handoff", is_equal_approx(Audio.cutoff_hz(), 480.0))
	var released_cutoff := Audio.cutoff_hz()
	var monotone := true
	for step in 24:
		await physics_frame
		var cutoff := Audio.cutoff_hz()
		monotone = monotone and cutoff + .01 >= released_cutoff
		released_cutoff = cutoff
	expect("the retired filter reopens smoothly after the channel releases", monotone and is_equal_approx(released_cutoff, 20000.0))
	stage.free()
	expect("channel frees its mixer effect", is_equal_approx(Audio.cutoff_hz(),20000.0))
	await process_frame
	var report := {"passed":not checks.values().has(false), "checks":checks,"samples":SAMPLE_COUNT,"dt_s":DT,
		"duration_s":SAMPLE_COUNT*DT,"production_max_channel_s":normal_limit,"fixture_max_channel_s":recipe.max_channel_s,
		"phase_order":visited,"max_step_delta":max_step_delta,"max_step_frame":max_step_frame,"limits":limits,
		"peak_absolute":peaks,"actual_scene_sampling":{"lens_bound":lens_seen,"shell_bound":shell_seen},"trace":rows}
	_write(report)
	print("TRANSITION CONTINUITY %d/%d · %d samples at 60 Hz" % [checks.values().count(true), checks.size(), rows.size()])
	quit(0 if report.passed else 1)


func _visual_sample(stage: Stage, view: Dictionary, audio_baseline: float) -> Dictionary:
	var lamp_energy := 0.0
	var color: Color = view.radiative_light_color
	for lamp: OmniLight3D in stage.shapes.find_children("*","OmniLight3D",true,false):
		if lamp.light_energy > lamp_energy:
			lamp_energy = lamp.light_energy
			color = lamp.light_color
	var lens := stage.shapes.get_node_or_null("OpticalFieldLens")
	var core := stage.shapes.get_node_or_null("CompressedMatterCore")
	var shell := core.get("body") as Node3D if is_instance_valid(core) else null
	var radius: float = view.core_scale
	if is_instance_valid(shell): radius = shell.scale.x if shell.visible else 0.0
	var absorption: float = view.lens_absorption
	if is_instance_valid(lens):
		var applied: Dictionary = lens.get_meta("spell_compression_readout", {})
		absorption = applied.get("lens_absorption", -1.0)
	var bus := AudioServer.get_bus_index(&"Environment")
	var duck := AudioServer.get_bus_volume_db(bus) - audio_baseline if bus >= 0 else 0.0
	return {"radiative_light_energy":lamp_energy,"lens_absorption":absorption,"core_scale":radius,
		"redshift_quench":view.redshift_quench,"light_color_r":color.r,"light_color_g":color.g,"light_color_b":color.b,
		"audio_cutoff_hz":Audio.cutoff_hz(),"audio_duck_db":duck,"lens_bound":is_instance_valid(lens),"shell_bound":is_instance_valid(shell)}


func _write(report: Dictionary) -> void:
	var args := OS.get_cmdline_user_args()
	var output: String = args[0] if not args.is_empty() else ".local/spell_bench_v0_4/continuity_audit.json"
	if not output.is_absolute_path() and not output.begins_with("user://"):
		output = ProjectSettings.globalize_path("res://../" + output)
	DirAccess.make_dir_recursive_absolute(output.get_base_dir())
	var stream := FileAccess.open(output, FileAccess.WRITE)
	if not stream:
		push_error("Cannot write transition audit: " + output)
		report.passed = false
		return
	stream.store_string(JSON.stringify(report, "  ") + "\n")
