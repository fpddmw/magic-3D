extends "readout_verifier.gd"
## Deterministic continuity signal on the actual pooled presentation of an admitted DAG.
const Court = preload("res://art_lab/courtyard_slice/CourtyardSlice.tscn")
const Audio = preload("res://art_kit/spells/spell_audio_player.gd")
const Bus = preload("res://art_kit/spells/spell_readout_bus.gd")
const Scales = preload("res://world_law/physics_scales_v0_4.gd")
const WORK_J := 220000.0
const FIELD_G := 6.5
const SAMPLE_COUNT := 600


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var court = Court.instantiate()
	court.playable_mode = false
	root.add_child(court)
	await ticks(4)
	var anchor := Vector3(0, 3, 0)
	var dag: Dictionary = court.session.document("gravity_horizon_ritual")
	# Reserve the real DAG while withholding the commit beat during this controlled feed.
	var opened: bool = court.session.start(dag, Vector3.ZERO, anchor, {}, true)
	expect("continuity uses admitted DAG and pooled stage", opened and court.runner.running)
	var step: String = dag.entry[0]
	var low := 1_000_000
	var high := 1_000_000_000
	while low < high:
		@warning_ignore("integer_division")
		var mid := (low + high) / 2
		if Scales.evaluate_compression_state(mid, FIELD_G, WORK_J).horizon_ratio < 1.2:
			low = mid + 1
		else:
			high = mid
	var visited := []
	var max_light := 0.0
	var max_light_delta := 0.0
	var max_lens_delta := 0.0
	var max_cutoff_delta := 0.0
	var last := {"radiative_light_energy":0.0, "audio_cutoff_hz":20000.0, "lens_absorption":0.0}
	var monotone := true
	var accepted := true
	for i in SAMPLE_COUNT:
		var feed := smoothstep(0.0, 1.0, i / float(SAMPLE_COUNT - 1))
		var state := Bus.compression_sample(roundi(low * feed), FIELD_G, WORK_J * feed, 0, FIELD_G)
		var payload := {}
		payload.assign(state)
		payload.merge({"step_id":step, "position":anchor, "field_radius_m":4.0})
		accepted = court.stage.push_readout(&"compression_phase", payload) and accepted
		await physics_frame
		var view: Dictionary = court.stage.readout_presentation()
		if visited.is_empty() or visited.back() != state.phase_index:
			visited.append(state.phase_index)
		max_light = maxf(max_light, view.radiative_light_energy)
		max_light_delta = maxf(max_light_delta, absf(view.radiative_light_energy - last.radiative_light_energy))
		max_lens_delta = maxf(max_lens_delta, absf(view.lens_absorption - last.lens_absorption))
		max_cutoff_delta = maxf(max_cutoff_delta, absf(view.audio_cutoff_hz - last.audio_cutoff_hz))
		monotone = monotone and view.audio_cutoff_hz <= last.audio_cutoff_hz + .02
		last = view
	expect("600 accepted readouts traverse all compression phases", accepted and visited == [0,1,2,3,4])
	expect("radiative energy remains continuous", max_light > .01 and max_light_delta < max_light * .08)
	expect("lens absorption remains continuous", max_lens_delta < .08 and is_equal_approx(last.lens_absorption, 1.0))
	expect("actual LPF closes from 20 kHz to 480 Hz without a jump", monotone and max_cutoff_delta < 1000.0 \
		and is_equal_approx(last.audio_cutoff_hz, 480.0) and is_equal_approx(Audio.cutoff_hz(), 480.0))
	expect("horizon goes dark and restores shared light", last.radiative_light_energy <= .001 and not court.lights.spell_light.visible)
	court.runner.cancel()
	var previous := Audio.cutoff_hz()
	var reopens := previous < 20000.0
	for i in 24:
		await physics_frame
		var cutoff := Audio.cutoff_hz()
		reopens = reopens and cutoff >= previous - .01
		previous = cutoff
	expect("retired cast smoothly reopens the real filter", reopens and is_equal_approx(previous, 20000.0))
	expect("continuity has zero new pooled objects", pool_intact(court.stage))
	court.free()
	await process_frame
	finish("TRANSITION CONTINUITY", {"samples":SAMPLE_COUNT, "phase_order":visited,
		"max_light_step":max_light_delta, "max_lens_step":max_lens_delta, "max_cutoff_step_hz":max_cutoff_delta})
