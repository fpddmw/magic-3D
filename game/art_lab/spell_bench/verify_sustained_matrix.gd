extends SceneTree
## Replays world readouts against the same Stage used by the production bench.
const Spec = preload("res://art_kit/spells/spell_presentation_spec.gd")
const Stage = preload("res://art_kit/spells/spell_stage.gd")
const Bus = preload("res://art_kit/spells/spell_readout_bus.gd")
const Scales = preload("res://world_law/physics_scales_v0_4.gd")
const Adapter = preload("res://art_kit/spells/dsl_spell_adapter.gd")
const Assets = preload("res://art_kit/spells/spell_atom_assets.gd")
const RECIPE_DIR := "res://art_kit/spells/recipes/v0_4/"
const DSL_DIR := "res://data/magic_v0_3/recipes/"
const CAST_ORIGIN := Vector3(0, 0, 2.1)
const AIM := Vector3(0.35, 0, -1.7)

class AnimationClock extends Node:
	var animation_player: AnimationPlayer

var checks := {}
var samples := {}


func _initialize() -> void:
	run.call_deferred()


func expect(label: String, passed: bool) -> void:
	checks[label] = passed
	if not passed: push_error("SUSTAINED MATRIX " + label)


func fixture() -> Stage:
	var stage := Stage.new()
	for label in ["Ground", "Shapes", "Volume", "Fragments"]:
		var layer := Node3D.new()
		layer.name = label
		stage.add_child(layer)
	root.add_child(stage)
	return stage


func recipe(id: String) -> Spec:
	return load(RECIPE_DIR + id + ".tres") as Spec


func bill(mode: String, kinetic := 0.0, thermal := 0.0, curvature := 0.0) -> Dictionary:
	return {"mode":mode, "kinetic_J":kinetic, "thermal_J":thermal, "curvature_J":curvature, "radius_m":2.2}


func run() -> void:
	verify_bus()
	verify_compression("gravity_novice_compact", [[0,0.0],[50_000_000,4000.0]], [0,1], bill("accounted",1400.0))
	verify_compression("molten_reactor_sun", [[0,0.0],[17_000_000,2000.0],[85_000_000,45000.0]],
		[0,1,2], bill("accounted",0.0,5000.0))
	verify_compression("gravity_horizon_ritual", [[0,0.0],[5_000_000,1000.0],[12_000_000,4000.0],
		[65_000_000,110000.0],[250_000_000,220000.0]], [0,1,2,3,4], bill("accounted",0.0,0.0,11000.0))
	verify_gravity("zero_g_lift", 9.8, false)
	verify_gravity("heavy_g_crush", -29.4, true)
	verify_charge()
	verify_dsl()
	verify_support()
	verify_comminution()
	verify_recovery()
	await process_frame
	var counts := [checks.values().count(true), checks.size()]
	var report := {"passed":counts[0] == counts[1], "counts":counts, "checks":checks, "samples":samples,
		"readout_schema":Bus.KINDS, "optional_asset_paths": optional_assets()}
	var args := OS.get_cmdline_user_args()
	var output: String = args[0] if not args.is_empty() else ".local/spell_bench_v0_4/sustained_matrix_audit.json"
	if not output.is_absolute_path() and not output.begins_with("user://"):
		output = ProjectSettings.globalize_path("res://../" + output)
	DirAccess.make_dir_recursive_absolute(output.get_base_dir())
	var stream := FileAccess.open(output, FileAccess.WRITE)
	if not stream:
		push_error("SUSTAINED MATRIX cannot write " + output)
		quit(1)
		return
	stream.store_string(JSON.stringify(report, "  ") + "\n")
	print("SUSTAINED MATRIX %d/%d passed" % counts)
	quit(0 if report.passed else 1)


func verify_bus() -> void:
	var bus := Bus.new()
	var delivery: Array[StringName] = []
	bus.published.connect(func(kind, _packet): delivery.append(kind))
	var bodies := [{"world_id":"rock/1", "velocity":Vector3.ZERO}]
	var extent := {"radius_m":2.3, "segment_states":[{"alive":true}], "covered_bodies":bodies}
	expect("publish all eight standard kinds", bus.publish(&"anchor_pose", {"caster":Transform3D.IDENTITY,
		"aim_ground":AIM,"locus":AIM,"heading":Vector3.FORWARD*3.0})
		and bus.publish(&"realized_extent", extent)
		and bus.publish(&"support_pressure", pressure(false))
		and bus.publish(&"compression_phase", Bus.compression_sample(0,6.5,0.0,0,6.5))
		and bus.publish(&"structural_detach", detach())
		and bus.publish(&"stored_release", bill("kinetic",80.0))
		and bus.publish(&"phase_fraction", {"fraction":.51,"bed":AIM,"footprint":Vector3(3,.4,2)})
		and bus.publish(&"comminution_stream", comminution(0, [], [], 0, .6))
		and delivery == Bus.KINDS)
	bodies[0].world_id = "changed by producer"
	extent.radius_m = 99.0
	var frozen := bus.latest(&"realized_extent")
	expect("readouts are detached and recursively read-only",frozen.is_read_only() and frozen.covered_bodies.is_read_only()
		and frozen.covered_bodies[0].is_read_only() and frozen.segment_states[0].is_read_only()
		and frozen.covered_bodies[0].world_id == "rock/1" and frozen.radius_m == 2.3)
	expect("invalid input preserves the previous accepted sample", not bus.publish(&"realized_extent", {"radius_m":-1.0})
		and not bus.publish(&"realized_extent", {"radius_m":2.0, "covered_bodies":[root]})
		and not bus.publish(&"unknown", {}) and bus.latest(&"realized_extent") == frozen)
	expect("anchor heading is normalized", bus.latest(&"anchor_pose").heading.is_equal_approx(Vector3.FORWARD))
	var broken := Bus.compression_sample(60000000,6.5,90000.,3,6.5).duplicate()
	broken.erase("compaction_progress")
	expect("compression rejects missing or out-of-range order parameters", not bus.publish(&"compression_phase",broken))
	broken.compaction_progress = 1.001
	expect("out-of-range order parameter preserves the previously published state",
		not bus.publish(&"compression_phase",broken) and bus.latest(&"compression_phase").mass_kg == 0.0)
	var first := bill("cold_impact",80.0)
	first.step_id = "carrier/one"
	var second := bill("cold_impact",170.0)
	second.step_id = "carrier/two"
	bus.clear()
	expect("the bus keeps distinct settlements for independently bound steps",bus.publish(&"stored_release",first)
		and bus.publish(&"stored_release",second) and bus.samples(&"stored_release").size() == 2
		and bus.samples(&"stored_release").is_read_only() and bus.latest(&"stored_release").step_id == "carrier/two")


func verify_compression(id: String, frames: Array, expected: Array, offer: Dictionary) -> void:
	var spec := recipe(id)
	expect(id+" is a valid sustained recipe", spec != null and spec.valid() and spec.sustain_mode == "sustained_channel")
	if not spec or not spec.valid(): return
	var stage := fixture()
	expect(id+" begins via the public channel", stage.begin_channel(spec, CAST_ORIGIN, Vector3.FORWARD, AIM)
		and stage.channel_status().committed and not stage.begin_channel(spec,CAST_ORIGIN,Vector3.FORWARD,AIM))
	var operation: Dictionary = spec.operations[0].params
	var received := []
	var optical := []
	var energies := []
	var mounted_world_light := false
	var light_cut := true
	var scene_mirrors_state := true
	var available := optional_assets()
	for index in frames.size():
		var frame: Array = frames[index]
		var state := Scales.evaluate_compression_state(frame[0], operation.field_G, frame[1])
		state.merge({"captured_count":index,"field_GM":operation.field_G, "swirl_bodies":[]})
		if index == frames.size() - 1: state.stored_release = offer
		stage.push_readout(&"compression_phase", state)
		stage.advance(.27)
		var view := stage.readout_presentation()
		received.append(view.phase_index)
		optical.append(view.lens_absorption)
		energies.append(view.radiative_light_energy)
		var lights := stage.shapes.find_children("*", "OmniLight3D", true, false)
		if state.phase_index == 2:
			mounted_world_light = lights.size() == 1 and lights[0].visible and lights[0].light_energy > 0.0
		if state.phase_index == 4:
			light_cut = not lights.is_empty() and lights.all(func(light): return not light.visible and light.light_energy == 0.0)
			var lens := stage.shapes.get_node_or_null("OpticalFieldLens")
			if available.optical_field_lens:
				light_cut = light_cut and is_instance_valid(lens) and lens.chi >= 1.0
		if available.compressed_matter_core:
			var core := stage.shapes.get_node_or_null("CompressedMatterCore")
			scene_mirrors_state = scene_mirrors_state and (not core if index == 0 else is_instance_valid(core) and is_equal_approx(core.compaction_progress, state.compaction_progress) and is_equal_approx(core.horizon_closure, state.horizon_closure))
		expect(id+" phase %d forwards the frozen equation" % index,
			stage.readout_bus.latest(&"compression_phase").phase == state.phase
			and view.core_visible == (state.compaction_progress > 0.0 and state.horizon_closure < 1.0))
	expect(id+" retains only its admitted phase range", received == expected)
	expect(id+" sends the full state to the optional core when installed", scene_mirrors_state)
	if 2 in expected:
		expect(id+" raises real OmniLight energy from phase 0 to 2", energies[0] == 0.0 and energies[2] > energies[0] and mounted_world_light)
	if 4 in expected:
		expect(id+" reaches full absorption and instantly quenches light", optical[4] == 1.0 and energies[4] == 0.0 and light_cut)
		stage.push_readout(&"structural_detach", detach("mortar/5", "mortared_stone"))
		stage.push_readout(&"structural_detach", detach("mortar/5", "mortared_stone"))
		expect("horizon structural tear dispatches once per detached record", stage.readout_presentation().detach_events == 1)
		if available.structural_tear_puncture:
			var tear := stage._tail.get_node_or_null("StructuralTearPuncture")
			expect("installed structural tear consumes the detached size and tier", is_instance_valid(tear) and tear.is_processing())
		var shifted := AIM + Vector3(.5,.2,-.6)
		stage.push_readout(&"anchor_pose", {"caster":CAST_ORIGIN, "locus":shifted, "aim_ground":AIM,"heading":Vector3.FORWARD})
		var mounted_lens := stage.shapes.get_node_or_null("OpticalFieldLens")
		expect("anchor signal relocates the current lens without another phase step", stage.center == shifted
			and (not available.optical_field_lens or (is_instance_valid(mounted_lens) and mounted_lens.global_position == shifted)))
	var mounted := stage.atom_events.duplicate()
	stage.end_channel()
	var end := stage.readout_presentation()
	var mode: String = spec.atoms.release_modes[String(Bus.PHASES[expected[-1]])]
	expect(id+" passes only settled joules to its data-selected release", end.release_events == 1 and end.last_release.mode == mode
		and end.last_release.kinetic_J == offer.kinetic_J and end.last_release.thermal_J == offer.thermal_J
		and end.last_release.curvature_J == offer.curvature_J)
	expect(id+" retires before the following cast", stage.spec == null and stage.channel_status().end_reason == "released")
	if available.energy_release_shock:
		var shock := stage._tail.get_node_or_null("EnergyReleaseShock")
		expect(id+" starts an independent release atom with nonzero energy", is_instance_valid(shock) and shock.is_processing()
			and shock.energy > 0.0 and shock.radius == offer.radius_m)
	samples[id] = {"phases":received,"lens_absorption":optical,"light_energy":energies,"settled_release":end.last_release,
		"settled_detach_events":end.detach_events,"mounted_before_release":mounted,"mounted_after_release":stage.atom_events.duplicate(),
		"actual_core_bound":end.get("core_bound", false),"actual_lens_bound":end.get("lens_bound", false),
		"actual_shock_triggered":end.get("release_atom_triggered", false),"actual_tear_triggered":end.get("tear_atom_triggered", false)}
	stage.free()


func verify_gravity(id: String, delta_g: float, heavy: bool) -> void:
	var spec := recipe(id)
	expect(id+" is a valid sustained recipe", spec != null and spec.valid() and spec.sustain_mode == "sustained_channel")
	if not spec or not spec.valid(): return
	var stage := fixture()
	var params: Dictionary = spec.operations[0].params
	var tariff := Scales.gravity_mana_rate_micro_s(params.volume_m3, params.delta_g_m_s2)
	expect(id+" uses the shared volume tariff", params.delta_g_m_s2 == delta_g and params.volume_m3 == 2.2
		and tariff > 0 and (tariff > 924000 if heavy else tariff == 924000))
	expect(id+" opens with a world extent sample", stage.begin_channel(spec,CAST_ORIGIN,Vector3.FORWARD,AIM))
	stage.push_readout(&"realized_extent", {"radius_m":2.2,"delta_g_m_s2":delta_g,"covered_bodies":["body/1"]})
	stage.push_readout(&"support_pressure", pressure(false))
	expect(id+" pressure alone avoids false detach", stage.readout_presentation().detach_events == 0 and stage.readout_presentation().lens_absorption == 0.0)
	expect(id+" follows its authored pressure visuals", stage.atom_events.get("dust_ring",0) == int(heavy))
	stage.advance(.3)
	stage.end_channel("depleted")
	expect(id+" depletes without an invented energy bill", stage.spec == null and stage.channel_status().end_reason == "depleted"
		and stage.readout_presentation().release_events == 0)
	samples[id] = {"delta_g_m_s2":delta_g,"mana_rate_micro_s":tariff,"covered_bodies":stage.readout_bus.latest(&"realized_extent").covered_bodies.size()}
	stage.free()


func verify_charge() -> void:
	var spec := recipe("gale_pry_barricade")
	expect("gale uses data-only charge release and a paid shear threshold", spec != null and spec.valid()
		and spec.sustain_mode == "charge_release" and spec.operations[1].params.force_N == 950.0
		and Scales.structural_tier("timber_light").shear_limit_N < spec.operations[1].params.force_N)
	if not spec or not spec.valid(): return
	var stage := fixture()
	var release := []
	stage.cast_release.connect(func(event): release.append(event))
	var bins: Array[Dictionary] = []
	for index in 12: bins.append({"alive":index < 8})
	var extent := {"radius_m":2.25,"segment_states":bins,"covered_bodies":["timber/3"]}
	expect("charge begins without committing the frontier", stage.begin_channel(spec,CAST_ORIGIN,Vector3.FORWARD,AIM)
		and not stage.channel_status().committed and release.is_empty())
	stage.push_readout(&"realized_extent", extent)
	stage.push_readout(&"stored_release", bill("kinetic",10.0))
	stage._beat(&"commit_release")
	stage.end_channel()
	expect("early charge release rejects the bill and preview hit", stage.spec == null and release.is_empty()
		and stage.channel_status().end_reason == "interrupted" and stage.readout_presentation().release_events == 0)
	expect("charge can restart immediately", stage.begin_channel(spec,CAST_ORIGIN,Vector3.FORWARD,AIM))
	stage.advance(spec.min_commit_s + .01)
	stage.push_readout(&"realized_extent", extent)
	stage.push_readout(&"structural_detach", detach())
	stage.push_readout(&"stored_release", bill("kinetic",80.0))
	stage.end_channel()
	var state := stage.readout_presentation()
	expect("paid charge renders exactly its eight realized frontier segments", release.size() == 1
		and state.get("visible_segments",0) == 8 and state.get("front_radius_m",0.0) == 2.25)
	expect("the paid shear and settled release dispatch once", state.detach_events == 1 and state.release_events == 1 and stage.spec == null)
	samples["gale_pry_barricade"] = state

	stage.begin_channel(spec,CAST_ORIGIN,Vector3.FORWARD,AIM)
	stage.advance(spec.max_channel_s + .01)
	expect("channel deadline retires and clears observations for the next cast", stage.spec == null and stage.channel_status().end_reason == "completed"
		and stage.readout_presentation().release_events == 0 and stage.readout_bus.latest(&"stored_release").is_empty())
	stage.free()


func verify_dsl() -> void:
	var files := DirAccess.get_files_at(DSL_DIR)
	var count := 0
	var modes := {}
	for file in files:
		if not file.ends_with(".json"): continue
		count += 1
		var source = JSON.parse_string(FileAccess.get_file_as_string(DSL_DIR + file))
		var spec := Adapter.compile_presentation(source)
		expect("frozen DSL " + file + " compiles", spec != null and spec.valid())
		if spec: modes[file] = spec.sustain_mode
	expect("exactly ten frozen DSL inputs", count == 10)
	expect("mode inference covers charge, sustained, and instant", modes.get("pressure_wind.json") == "charge_release"
		and modes.get("gravity.json") == "sustained_channel" and modes.get("electric.json") == "sustained_channel"
		and modes.get("ice_body.json") == "instant")
	samples["dsl_modes"] = modes
	var instant := Adapter.compile_presentation(JSON.parse_string(FileAccess.get_file_as_string(DSL_DIR + "ice_body.json")))
	var stage := fixture()
	expect("instant cast commits on entry", stage.begin_channel(instant,CAST_ORIGIN,Vector3.FORWARD,AIM) and stage.channel_status().committed)
	stage.push_readout(&"phase_fraction", {"fraction":.6,"bed":AIM,"footprint":Vector3(3,.4,2),"step_id":"atom_0"})
	expect("paid phase progress reaches the existing floe carrier", is_instance_valid(stage.carrier) and stage.carrier.phase_fraction == .6)
	stage.end_channel()
	expect("instant retires without a charge timer", stage.spec == null and stage.channel_status().end_reason == "released")
	stage.free()


func verify_recovery() -> void:
	var old := load("res://art_kit/spells/recipes/t3.tres") as Spec
	var stage := fixture()
	var clock := AnimationClock.new()
	var player := AnimationPlayer.new()
	var library := AnimationLibrary.new()
	var animation := Animation.new()
	library.add_animation(&"cast",animation)
	player.add_animation_library(&"",library)
	clock.animation_player = player
	clock.add_child(player)
	stage.add_child(clock)
	stage.rig = clock
	player.play(&"cast")
	expect("legacy preview tilt stays outside the normal recipe cue", not old.atoms.camera_cue.has("tilt_to_deg")
		and old.atoms.preview_camera.get("tilt_to_deg") == 35.0)
	var spec := recipe("gravity_novice_compact")
	stage.begin_channel(spec,CAST_ORIGIN,Vector3.FORWARD,AIM)
	stage.advance(.3)
	stage.end_channel()
	expect("animated channel holds only until recovery_end", stage.spec != null
		and not stage.begin_channel(spec,CAST_ORIGIN,Vector3.FORWARD,AIM))
	stage._beat(&"recovery_end")
	expect("recovery_end permits the next cast alongside the residual", stage.spec == null and is_instance_valid(stage._tail)
		and stage.begin_channel(spec,CAST_ORIGIN,Vector3.FORWARD,AIM))
	stage.interrupt()
	stage.free()


func verify_support() -> void:
	var document = JSON.parse_string(FileAccess.get_file_as_string(DSL_DIR + "bear_load.json"))
	var ward := Adapter.compile_presentation(document)
	var stage := fixture()
	expect("support channel mounts its independently bound veil", stage.begin_channel(ward, CAST_ORIGIN, Vector3.FORWARD, AIM)
		and is_instance_valid(stage.carrier))
	var sample := pressure(false)
	sample.step_id = ward.operations[0].id
	stage.push_readout(&"support_pressure", sample)
	expect("a sustained support sample reaches the existing load crack channel", stage.atom_events.get("load_cracks",0) == 1
		and stage.readout_presentation().detach_events == 0)
	sample.punctured = true
	sample.pressure_ratio = 1.35
	sample.hole_radius_m = .14
	stage.push_readout(&"support_pressure", sample)
	stage.push_readout(&"support_pressure", sample)
	expect("a funded local puncture dispatches once per contact", stage.readout_presentation().detach_events == 1)
	if optional_assets().structural_tear_puncture:
		var tear := stage._tail.get_node_or_null("StructuralTearPuncture")
		expect("the installed puncture atom binds the veil receiver and measured aperture", is_instance_valid(tear)
			and tear.receiver == stage.carrier.cloth and tear.centres.size() == 1 and is_equal_approx(tear.centres[0].w,.14))
	stage.advance(.30)
	stage.end_channel()
	stage.free()


func pressure(punctured: bool) -> Dictionary:
	var force := 920.0
	return {"active":true,"load_ratio":.45,"pressure_ratio":Scales.contact_pressure_Pa(force,.16) /
		Scales.structural_tier("timber_light").puncture_limit_Pa,"punctured":punctured,"contact_point":AIM,"normal":Vector3.UP}


func verify_comminution() -> void:
	var stage := fixture()
	var spec := recipe("gravity_horizon_ritual")
	expect("a maintained field opens its comminution lane", stage.begin_channel(spec, CAST_ORIGIN, Vector3.FORWARD, AIM))
	stage.push_readout(&"comminution_stream", comminution(0, [], [], 0, .64))
	var torn := detach("mortar/cascade", "mortared_stone")
	torn.merge({"cavity_locus":AIM+Vector3.DOWN*.11,"stress_axis":Vector3(1.0,.3,-.2),
		"irregular_seed":107,"shard_ids":PackedStringArray(["mortar/l","mortar/r"])})
	stage.push_readout(&"structural_detach", torn)
	stage.push_readout(&"structural_detach", torn)
	var receipt := stage.readout_bus.latest(&"structural_detach")
	expect("T2 preserves cavity, axis, seed and immutable shard ids", receipt.cavity_locus == torn.cavity_locus
		and receipt.stress_axis == torn.stress_axis and receipt.irregular_seed == 107
		and receipt.shard_ids.is_read_only() and receipt.shard_ids.size() == 2
		and stage.readout_presentation().cavity_events == 1 and stage.readout_presentation().detach_events == 1)
	stage.push_readout(&"comminution_stream", comminution(2, [], [], 0, .98))
	var spall := {"source":"mortar/l","position":AIM,"shard_ids":["mortar/l/1","mortar/l/2"],"mass_mg":5_900_000}
	stage.push_readout(&"comminution_stream", comminution(3, [spall], [], 0, 1.13))
	var grain := {"world_id":"grit/1","source":"mortar/l/2","origin":AIM + Vector3.RIGHT,"position":AIM,
		"velocity":Vector3.LEFT,"mass_mg":450000,"age_s":.12,"flight_s":.3,"temperature_K":1780.0,"medium_profile":"rock"}
	stage.push_readout(&"comminution_stream", comminution(3, [spall], [grain],450000,1.2))
	grain.mass_mg = 0
	var state := stage.readout_presentation()
	var stream := stage.readout_bus.latest(&"comminution_stream")
	expect("T1 through T4 preserve the in-flight mass and deduplicate repeated spall ids", state.comminution_samples == 4
		and state.spall_events == 1 and state.active_shards == 3 and state.total_in_flight_mg == 450000
		and stream.ablation_packets[0].mass_mg == 450000 and stream.ablation_packets[0].is_read_only())
	var assets := optional_assets()
	if assets.comminution:
		expect("T4 binds the installed comminution gravel stream", state.get("comminution_bound", false))
	else:
		expect("T4 binds the stream or observed dust fallback", state.get("comminution_bound", false) or state.get("comminution_fallback", false))
	if assets.clipped_shards:
		expect("T4 binds the installed clipped shards atom", state.get("clipped_shards_bound", false))
	stage.advance(.27)
	stage.end_channel()
	samples["comminution"] = {"snapshots":state.comminution_samples,"clipped_shards_bound":state.get("clipped_shards_bound",false),
		"cavity_bound":state.get("cavity_bound",false),"stream_bound":state.get("comminution_bound",false),
		"fallback":state.get("comminution_fallback",false),"in_flight_mg":state.total_in_flight_mg}
	stage.free()


func comminution(shards: int, spall: Array, ablation: Array, mass_mg: int, stress: float) -> Dictionary:
	return {"active_shards":shards,"spall_events":spall,"ablation_packets":ablation,"total_in_flight_mg":mass_mg,
		"mean_stress_ratio":stress,"center":AIM,"core_radius_m":.18,"temperature_K":1780.0,"redshift_quench":.32}


func detach(id := "timber/3", tier := "timber_light") -> Dictionary:
	return {"world_id":id,"tier":tier,"position":AIM,"size_m":Vector3(.3,.8,.55),
		"weakening_factor":Scales.thermal_weakening_factor(570.0,150.0)}


func optional_assets() -> Dictionary:
	var result := {}
	for atom in ["optical_field_lens","compressed_matter_core","structural_tear_puncture","energy_release_shock",
			"irregular_cavity","clipped_shards","comminution","byproducts"]:
		result[atom] = ResourceLoader.exists(Assets.SCENES[atom], "PackedScene")
	return result
