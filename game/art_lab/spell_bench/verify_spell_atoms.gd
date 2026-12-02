extends SceneTree
const Adapter = preload("res://art_kit/spells/dsl_spell_adapter.gd")
const Spec = preload("res://art_kit/spells/spell_presentation_spec.gd")
const Palette = preload("res://art_kit/spells/spell_palette.gd")
const DIR := "res://data/magic_v0_3/recipes/"
const SAMPLES := {
	"gravity":["gravity_void","field","core",Spec.Motion.GATHER],
	"water_front":["water_ice","phase_change","floe",Spec.Motion.HOLD],
	"pressure_wind":["aether","front","wave",Spec.Motion.DIRECT],
	"bear_load":["light_ward","load_bearing_barrier","veil",Spec.Motion.HOLD],
	"heat":["fire","thermal_warm","",Spec.Motion.HOLD],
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
	ward.operations.append(warmth.operations[0])
	ward.atoms.fluid_volumes.append(warmth.resolved_atoms().fluid_volumes[0])
	expect("support and thermal tracks coexist regardless of legacy operation",ward.valid()
		and ward.has_capability("load_bearing_barrier") and ward.has_capability("thermal_warm")
		and ward.resolved_atoms().carrier_atoms.size()==1 and ward.resolved_atoms().fluid_volumes.size()==1)
	for name in ["attenuate","electric","hosted_light","ice_body","notify"]:
		var supported := _load(name)
		expect(name+" catalog recipe compiles",supported != null and supported.valid())
	for name in ["f03","b1","j08","t3"]:
		var spec = load("res://art_kit/spells/recipes/"+name+".tres")
		expect(name+" declares track and operation assets",spec.valid() and spec.atoms != null and not spec.operations.is_empty())
	expect("invalid input is rejected",Adapter.compile_presentation({"version":"0.3.0"})==null)
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		var file := FileAccess.open(args[0],FileAccess.WRITE)
		if file: file.store_string(JSON.stringify({"checks":checks,"passed":not checks.values().has(false)},"  "))
	print("SPELL ATOMS RESULT ",JSON.stringify(checks))
	quit(1 if checks.values().has(false) else 0)
