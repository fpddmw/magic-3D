extends SceneTree
const Adapter = preload("res://art_kit/spells/dsl_spell_adapter.gd")
const Spec = preload("res://art_kit/spells/spell_presentation_spec.gd")
const Palette = preload("res://art_kit/spells/spell_palette.gd")
const Assets = preload("res://art_kit/spells/spell_atom_assets.gd")
const DIR := "res://data/magic_v0_3/recipes/"
const SAMPLES := {
	"gravity":["gravity_void","field","core",Spec.Motion.GATHER],
	"water_front":["water_ice","phase_change","floe",Spec.Motion.HOLD],
	"pressure_wind":["aether","front","wave",Spec.Motion.DIRECT],
	"bear_load":["light_ward","load_bearing_barrier","veil",Spec.Motion.HOLD],
	"heat":["fire","thermal_warm","thermal_core",Spec.Motion.HOLD],
}
var checks := {}


func _initialize() -> void:
	run.call_deferred()


func expect(label: String, passed: bool) -> void:
	checks[label] = passed
	if not passed:
		push_error(label)


func _load(name: String) -> Spec:
	var path := DIR+name+".json"
	var document = JSON.parse_string(FileAccess.get_file_as_string(path))
	return Adapter.compile_presentation(document) if document is Dictionary else null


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
	expect("support and thermal tracks coexist regardless of legacy operation",ward.append_presentation(warmth) and ward.valid()
		and ward.has_capability("load_bearing_barrier") and ward.has_capability("thermal_warm")
		and ward.resolved_atoms().carrier_atoms.size()==2 and ward.resolved_atoms().fluid_volumes.size()==1
		and ward.operations[0].id != ward.operations[1].id
		and ward.atoms.effects_for("thermal_heat",ward.operations[1].id).size()==2)
	expect("gravity has an inflow, swirl, landing receipt and funded release readout",
		template.atoms.windup_atoms[0].properties.preset=="implosion_snap" and template.atoms.stream_atoms[0].kind=="infall_stream"
		and template.operations[0].params.swirl_ratio>0.0 and template.atoms.bindings_for(&"stored_release",template.operations[0].id).size()==1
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
