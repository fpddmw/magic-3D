extends SceneTree
const Adapter = preload("res://art_kit/spells/dsl_spell_adapter.gd")
const Spec = preload("res://art_kit/spells/spell_presentation_spec.gd")
const Palette = preload("res://art_kit/spells/spell_palette.gd")
const Assets = preload("res://art_kit/spells/spell_atom_assets.gd")
const DIR := "res://data/magic_v0_3/recipes/"
const Stage = preload("res://art_kit/spells/spell_stage.gd")
const SAMPLES := {
	"gravity":["gravity_void","field","core",Spec.Motion.GATHER],
	"water_front":["water_ice","phase_change","floe",Spec.Motion.HOLD],
	"pressure_wind":["aether","front","wave",Spec.Motion.DIRECT],
	"bear_load":["light_ward","load_bearing_barrier","veil",Spec.Motion.HOLD],
	"heat":["fire","thermal_warm","thermal_core",Spec.Motion.HOLD],
}
var checks := {}

class AdmissionRunner extends RefCounted:
	var records := {}
	var submissions: Array[Dictionary] = []

	func get_admitted_recipe(id: StringName) -> Dictionary:
		return records.get(id, {})

	func cast_admitted(id: StringName, graph: Dictionary, bindings: Dictionary, art: Spec) -> bool:
		submissions.append({"id":id, "graph":graph, "bindings":bindings, "art":art})
		return true


func _initialize() -> void:
	run.call_deferred()


func expect(label: String, passed: bool) -> void:
	checks[label] = passed
	if not passed:
		push_error(label)


func _load(name: String) -> Spec:
	return Adapter.compile_legacy_preview(_document(name))


func _document(name: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(DIR + name + ".json"))


func _quote(name: String) -> Dictionary:
	var rows: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/magic_v0_3/catalog.json"))
	for row in rows:
		if row.path == DIR + name + ".json":
			return row.quote
	return {}


func run() -> void:
	for sample in SAMPLES:
		var wanted: Array = SAMPLES[sample]
		var spec := _load(sample)
		expect(sample+" compiles and validates",spec != null and spec.valid())
		if not spec: continue
		var track := spec.resolved_atoms()
		expect(sample+" selects the canonical palette",spec.palette == wanted[0]
			and track.ground_sigil.color == Palette.colors(wanted[0])[0]
			and track.light_takeover.color == Palette.colors(wanted[0])[0])
		expect(sample+" keeps its admitted ability and motion",spec.operations.size()==1
			and spec.operations[0].kind==wanted[1] and spec.operations[0].params.motion_signature==wanted[3]
			and not spec.operations[0].verb.is_empty() and not spec.operations[0].subject_kind.is_empty()
			and not spec.operations[0].geometry.is_empty() and not spec.operations[0].contract.is_empty())
		expect(sample+" adds the intended carrier or a stand-alone medium",
			track.carrier_atoms.is_empty() and not track.fluid_volumes.is_empty() if wanted[2]==""
			else track.carrier_atoms.any(func(atom): return atom.renderer==wanted[2]))
	var freezing := _load("water_front")
	var phase_source: String = freezing.operations[0].id
	expect("a propagating phase change adds a receipt-driven F04 alongside the floe",
		freezing.resolved_atoms().carrier_atoms.any(func(atom): return atom.renderer=="wave" and atom.receipt_source==phase_source))
	var pressure := _load("pressure_wind")
	var wind := pressure.resolved_atoms()
	expect("charge and release expression survive translation",
		wind.audio.windup_start == "low_rise" and wind.audio.commit_release == "air_release" and wind.pose.commit_release == "cast"
		and wind.camera_cue.local_impact_shake > 0.0 and pressure.operations[0].params.reserve.full_charge_s == 1.5
		and wind.fluid_volumes.any(func(atom): return atom.motion_signature==Spec.Motion.GATHER))
	var template := _load("gravity")
	for palette in ["light_ward","fire","water_ice","earth"]:
		template.palette = palette
		var colors := Palette.colors(palette)
		var atoms := template.resolved_atoms()
		expect(palette+" recombines the core and veils with its own pigments",
			atoms.carrier_atoms[0].primary_color == colors[0] and atoms.carrier_atoms[0].core_color == colors[1]
			and atoms.tether_veils.trim_color == colors[1] and atoms.tether_veils.dye_color==colors[0].lerp(colors[2],.5))
	var ward := _load("bear_load")
	var warmth := _load("heat")
	expect("support and thermal art coexist without creating executable steps",ward.append_presentation(warmth) and ward.valid()
		and ward.capability_steps().is_empty()
		and ward.resolved_atoms().carrier_atoms.size()==2 and ward.resolved_atoms().fluid_volumes.size()==1
		and ward.operations[0].id != ward.operations[1].id
		and ward.atoms.effects_for("thermal_heat",ward.operations[1].id).size()==2)
	expect("gravity styles world receipts without manufacturing compression or force",
		template.atoms.windup_atoms[0].properties.preset=="implosion_snap" and template.atoms.stream_atoms[0].kind=="infall_stream"
		and template.capability_steps().is_empty() and template.operations[0].params.keys().size() == 2
		and template.atoms.bindings_for(&"stored_release",template.operations[0].id).size()==1
		and not template.atoms.camera_cue.has("tilt_to_deg")
		and template.atoms.effects_for("core_landing",template.operations[0].id).size()==1)
	for source in [template, warmth, pressure]:
		var id: String = source.operations[0].id
		var streams: Array[Dictionary] = source.atoms.bindings_for(&"comminution_stream", id)
		var detachment: Array[Dictionary] = source.atoms.bindings_for(&"structural_detach", id)
		expect(String(source.family)+" maps paid comminution and cavity descriptors", streams.size()==2
			and streams.any(func(binding): return binding.renderer=="comminution")
			and streams.any(func(binding): return binding.renderer=="clipped_shards")
			and detachment.any(func(binding): return binding.renderer=="irregular_cavity"))
	expect("gravity and thermal DSL tracks bind interphase byproducts", [template,warmth].all(func(source):
		return source.atoms.bindings_for(&"compression_phase",source.operations[0].id).any(func(binding): return binding.renderer=="byproducts")))
	expect("propagating pressure carries front-following dust",wind.stream_atoms[0].properties.follow_front)
	expect("loaded ward has a receipt-bound X13 overlay",ward.atoms.effects_for("support_load",ward.operations[0].id).size()==1)
	for name in ["attenuate","electric","hosted_light","ice_body","notify"]:
		var supported := _load(name)
		expect(name+" catalog recipe compiles and declares windup",supported != null and supported.valid()
			and supported.atoms.windup_atoms.size()>=1)
	var electric := _load("electric")
	expect("electric branch accepts only committed path pulses",electric.atoms.carrier_atoms[0].renderer=="branch"
		and electric.atoms.effects_for("conduct",electric.operations[0].id)[0].kind=="path_pulse"
		and electric.operations[0].repeat.times==2)
	expect("hosted light has a first-class active anchor",_load("hosted_light").atoms.active_atoms[0].kind=="host_anchor")
	for name in ["f03","b1","j08","t3"]:
		var spec = load("res://art_kit/spells/recipes/"+name+".tres")
		expect(name+" declares track and operation assets",spec.valid() and spec.atoms != null and not spec.operations.is_empty())
	expect("invalid input is rejected",Adapter.compile_presentation({"version":"0.3.0"})==null)
	_verify_admitted()
	expect("an unavailable optional asset is skipped without a node",Assets.spawn(root,
		{"kind":"energy_release_shock","path":"res://art_kit/spells/optional_unavailable.tscn"},Vector3.ZERO)==null)
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		var output: String = args[0]
		if not output.is_absolute_path() and not output.begins_with("user://") and not output.begins_with("res://"):
			output = ProjectSettings.globalize_path("res://../"+output)
		DirAccess.make_dir_recursive_absolute(output.get_base_dir())
		var file := FileAccess.open(output,FileAccess.WRITE)
		if not file:
			push_error("Cannot write spell atom audit: "+output)
			quit(1)
			return
		file.store_string(JSON.stringify({"checks":checks,"passed":not checks.values().has(false)},"  ")+"\n")
	print("SPELL ATOMS RESULT ",JSON.stringify(checks))
	quit(1 if checks.values().has(false) else 0)


func _verify_admitted() -> void:
	var wind := _document("pressure_wind")
	var quote := _quote("pressure_wind")
	var packet := {"recipe":wind, "budget_envelope":{"mana":quote, "physics":{"targets":3}}}
	var graph := Adapter.execution_descriptor(packet)
	var edge: Dictionary = graph.edges[0]
	expect("paid charge and delivery keep separate phases, branch conditions and edge",
		graph.entry == ["charge"] and graph.nodes == wind.Processes.nodes and graph.edges.size() == 1
		and edge.from == "charge" and edge.to == "deliver" and edge.when == "reserve_ready"
		and graph.nodes[0].on[1].when == "reserve_low" and graph.nodes[0].on[2].event == "interrupt")
	expect("admitted quote and caps cross the boundary verbatim", graph.budget_envelope == packet.budget_envelope
		and graph.nodes[1].enter[1].budget == "paid_reserve" and not graph.nodes[1].enter[1].has("impulse_Ns"))
	var hosted := _document("hosted_light")
	var hosted_graph := Adapter.execution_descriptor({"recipe":hosted,"quote":_quote("hosted_light")})
	expect("hosted light retains establishment, autonomous delivery and handoff", hosted_graph.nodes == hosted.Processes.nodes
		and hosted_graph.edges[0].handoff == [{"handle":"field","to":"shine"}] and hosted_graph.contracts[1].provider == "lamp")
	var electric := _document("electric")
	var repeated := Adapter.execution_descriptor({"recipe":electric,"quote":_quote("electric")})
	expect("repeat and withdrawal remain in the admitted process", repeated.nodes[0].repeat == electric.Processes.nodes[0].repeat
		and repeated.nodes[0].exit == electric.Processes.nodes[0].exit and repeated.edges.is_empty())

	# Modern ports and selectors belong to the admitted input, including when a runner binds a Knot.
	var modern := packet.duplicate(true)
	modern.recipe.version = "0.5.0"
	modern.ports = {"charge":{"out":{"pressure":"ReserveHandle"}},"deliver":{"in":{"fuel":"ReserveHandle"}}}
	modern.selector = {"kinds":["RigidBody3D"],"media":["rock"],"require_tags":["test"]}
	modern.knot_refs = {"target":{"id":"altar"}}
	modern.edges = [{"from":{"node":"charge","port":"pressure"},"to":{"node":"deliver","port":"fuel"}}]
	var modern_graph := Adapter.execution_descriptor(modern)
	expect("typed ports, selector and Knot bindings survive with their wire intact", modern_graph.ports == modern.ports
		and modern_graph.selector == modern.selector and modern_graph.knot_refs == modern.knot_refs and modern_graph.edges[1] == modern.edges[0])
	modern_graph.nodes[0].active[0].ability = "edited"
	modern_graph.budget_envelope.mana.total_impulse_budget = 0
	expect("execution descriptor owns an isolated copy of admission data",
		modern.recipe.Processes.nodes[0].active[0].ability == "charge" and modern.budget_envelope.mana.total_impulse_budget > 0)
	var cyclic := modern.duplicate(true)
	cyclic.edges.append({"from":"deliver","to":"charge"})
	var broken_budget := packet.duplicate(true)
	broken_budget.budget_envelope.mana.rates.erase("deliver")
	expect("cycles, unpriced processes and missing envelopes fail closed", Adapter.execution_descriptor(cyclic).is_empty()
		and Adapter.execution_descriptor(broken_budget).is_empty() and Adapter.execution_descriptor({"recipe":wind}).is_empty())
	for name in SAMPLES.keys() + ["attenuate","electric","hosted_light","ice_body","notify"]:
		var document := _document(name)
		var runner := AdmissionRunner.new()
		runner.records[&"accepted"] = {"recipe":document, "quote":_quote(name)}
		expect(name + " reaches the admitted runner with an unchanged DAG", Adapter.cast_admitted(runner, &"accepted")
			and runner.submissions[0].graph.nodes == document.Processes.nodes and runner.submissions[0].art.is_readout_only())
	var runner := AdmissionRunner.new()
	runner.records[&"accepted"] = modern
	expect("formal cast resolves only the runner's admitted ID", not Adapter.cast_admitted(runner, &"unlisted")
		and runner.submissions.is_empty() and Adapter.cast_admitted(runner, &"accepted", {"aim":Vector3.RIGHT})
		and runner.submissions[0].bindings.aim == Vector3.RIGHT)
	var art: Spec = runner.submissions[0].art
	expect("formal presentation exposes no physical inputs", art.valid() and art.operations.is_empty() and art.law.is_empty()
		and art.capability_steps().is_empty() and art.atoms.carrier_atoms[0].beat == "receipt")
	art.operations.append({"kind":"front", "params":{"impulse_Ns":9.0}})
	art.law["joules"] = 9.0
	expect("adding physics fields cannot authorize a formal presentation", not art.valid() and art.capability_steps().is_empty())

	var forged := wind.duplicate(true)
	forged.Processes.nodes[1].enter[1].impulse_Ns = 100000.0
	var legacy := Adapter.compile_legacy_preview(wind)
	var edited := Adapter.compile_legacy_preview(forged)
	expect("bench compatibility applies only the sealed catalog's impulse", legacy.capability_steps().size() == 1
		and legacy.capability_steps()[0].params.impulse_Ns == quote.total_impulse_budget and edited.capability_steps().is_empty())

	var stage := Stage.new()
	for label in ["Ground","Shapes","Volume","Fragments"]:
		var layer := Node3D.new()
		layer.name = label
		stage.add_child(layer)
	root.add_child(stage)
	var emissions: Array[String] = []
	stage.cast_omen.connect(func(_spec): emissions.append("omen"))
	stage.cast_release.connect(func(_spec): emissions.append("release"))
	var ward := Adapter.compile_readout_presentation(_document("bear_load"))
	expect("formal presentation accepts an animation session", stage.begin(ward, Vector3.ZERO, Vector3.FORWARD, Vector3.ZERO))
	stage._beat(&"omen_peak")
	stage._beat(&"commit_release")
	var before := not is_instance_valid(stage.carrier) and emissions.is_empty()
	var receiver: String = ward.atoms.carrier_atoms[0].id
	stage.push_readout(&"support_pressure", {"active":true, "load_ratio":0.01, "pressure_ratio":0.01,
		"punctured":false, "contact_point":Vector3.ZERO, "normal":Vector3.UP, "step_id":receiver})
	expect("read-only presentation ignores execution beats and honors the actual receipt", before and is_instance_valid(stage.carrier))
	var voice := AudioStreamPlayer.new()
	stage.add_child(voice)
	voice.stream = load("res://assets/audio/observatory/release.wav")
	voice.play()
	root.remove_child(stage)
	expect("stage teardown stops and clears an authored carrier's own voice", not voice.playing and voice.stream == null)
	stage.free()
