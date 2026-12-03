class_name SpellPresentationSpec
extends Resource
## Readout presentation. Physical fixtures are a compatibility surface for the old benches.
const Track = preload("spell_atom_track.gd")
const Palette = preload("spell_palette.gd")
const RIBBON = preload("textures/fluid_ribbon_8x8.png")
const Bus = preload("spell_readout_bus.gd")
const LEGACY_FIXTURE_PATH := "res://art_kit/spells/recipes/"

enum Operation { FRONT, GUIDED_MOTION, PHASE_CHANGE, FIELD }
enum Motion { GATHER, DISPERSE, HOLD, REVERSE, DIRECT }
const LEGACY_KINDS := ["front", "guided_motion", "phase_change", "field"]
const CAPABILITIES := ["front", "guided_motion", "phase_change", "field", "load_bearing_barrier",
	"optical_screen", "thermal_warm", "sensing", "conduct", "compression_field",
	"gravity_counteract", "structural_detach", "thermal_radiation"]
const CAST_MODES := ["instant", "charge_release", "sustained_channel"]

@export var family: StringName
@export var palette := ""
@export var atoms: Track
## Serialized for the pre-admission .tres fixtures and older bench callers.
@export_storage var operations: Array[Dictionary] = []
@export_storage var law: Dictionary
@export_storage var _readout_only := false
@export_storage var _legacy_dsl_preview := false
@export_storage var _preview_steps: Array[Dictionary] = []
@export_enum("instant", "charge_release", "sustained_channel") var sustain_mode := "instant"
@export var max_channel_s := 8.0
@export var min_commit_s := 0.25
@export var operation: Operation
@export var tier := 2
@export var ground_color := Color("#7bd3db")
@export var core_color := Color("#d2fafd")
@export var umbra_color := Color("#120b20")
@export var fluid_color := Color("#7bd3db")
@export var light_color := Color("#7bd3db")
@export var sigil_hdr := 1.1
@export var core_hdr := 4.2
@export var motion_signature: Motion = Motion.DIRECT
@export var main_atlas: Texture2D
@export var impact_atlas: Texture2D
@export var carrier: PackedScene
@export var material: Material
@export var mark_kind := 0
@export var width_m := 3.8
@export var light_energy := 3.0
@export var light_radius := 6.0
@export_range(0.1, 5.0) var light_height := 1.4
@export var moon_factor := 0.36
@export var cast_rate := 1.0
@export var ritual_hold_s := 0.0


func require_readouts() -> void:
	_readout_only = true
	operations.clear()
	law.clear()
	_preview_steps.clear()


func is_readout_only() -> bool:
	return _readout_only or (not _legacy_dsl_preview and not resource_path.begins_with(LEGACY_FIXTURE_PATH))


func configure_legacy_preview(declarations: Array[Dictionary], paid_steps: Array[Dictionary]) -> void:
	if _readout_only:
		return
	_legacy_dsl_preview = true
	operations = declarations.duplicate(true)
	_preview_steps = paid_steps.duplicate(true)

func capability_steps() -> Array[Dictionary]:
	if is_readout_only():
		return []
	if _legacy_dsl_preview:
		return _preview_steps.duplicate(true)
	if not operations.is_empty():
		return operations.duplicate(true)
	if law.is_empty():
		return []
	var kind: String = LEGACY_KINDS[operation]
	var beat := "omen_peak" if kind in ["field", "guided_motion"] else "commit_release"
	return [{"kind": kind, "beat": beat, "params": law.duplicate(true)}]

func has_capability(kind: String) -> bool:
	for step in capability_steps():
		if step.kind == kind:
			return true
	return false

func resolved_atoms() -> Track:
	var result: Track = atoms.copy() if atoms else _legacy_atoms()
	var swatch := Palette.colors(palette) if not palette.is_empty() else [ground_color, core_color, fluid_color]
	var dyes := {"color": swatch[0], "core_color": swatch[1], "secondary": swatch[2]}
	if not result.ground_sigil.is_empty():
		result.ground_sigil.merge(dyes)
	for atom in result.carrier_atoms:
		atom.merge({"id": "main", "anchor": "aim_point", "hover_height_m": 0.0, "scale_m": 1.0,
			"primary_color": swatch[0], "core_color": swatch[1], "core_hdr": core_hdr, "umbra_color": swatch[2],
			"width_m": width_m, "atlas": main_atlas, "surface": material})
	if not result.tether_veils.is_empty():
		result.tether_veils.merge({"dye_color": swatch[0].lerp(swatch[2], 0.5), "trim_color": swatch[1],
			"fleck_color": swatch[2].lerp(swatch[1], 0.54), "atlas": main_atlas})
	for emitter in result.fluid_volumes:
		emitter.merge({"hue": swatch[2], "motion_signature": motion_signature, "atlas": main_atlas})
	if not result.particles.is_empty():
		result.particles.merge({"color": swatch[1], "scale": 1.0})
	if not result.light_takeover.is_empty():
		result.light_takeover.merge({"color": swatch[0], "energy": light_energy, "radius_m": light_radius,
			"height_m": light_height, "moon_factor": moon_factor, "anchor": "aim_point", "beat": "commit_release"})
	for binding in result.readout_bindings:
		binding.merge({"tint":swatch[0], "core_color":swatch[1]})
	return result


func append_presentation(other: SpellPresentationSpec) -> bool:
	if not other or not other.valid() or not valid(): return false
	if _readout_only != other._readout_only or _legacy_dsl_preview != other._legacy_dsl_preview:
		return false
	var merged := resolved_atoms()
	var additions := other.resolved_atoms()
	var declarations := operations.duplicate(true) if _legacy_dsl_preview else capability_steps()
	var prefix := "mix_%d/" % maxi(declarations.size(), merged.carrier_atoms.size())
	if not _readout_only:
		var extra := other.operations.duplicate(true) if _legacy_dsl_preview else other.capability_steps()
		for step in extra:
			step.id = prefix + String(step.get("id", "main"))
			declarations.append(step)
	for pair in [[merged.windup_atoms, additions.windup_atoms], [merged.carrier_atoms, additions.carrier_atoms],
			[merged.active_atoms, additions.active_atoms], [merged.stream_atoms, additions.stream_atoms],
			[merged.receipt_atoms, additions.receipt_atoms], [merged.exit_atoms, additions.exit_atoms],
			[merged.readout_bindings, additions.readout_bindings]]:
		for descriptor in pair[1]:
			for key in ["id","source","receipt_source","carrier_id"]:
				if descriptor.has(key): descriptor[key] = prefix + String(descriptor[key])
			pair[0].append(descriptor)
	merged.fluid_volumes.append_array(additions.fluid_volumes)
	merged.release_modes.merge(additions.release_modes)
	if CAST_MODES.find(other.sustain_mode) > CAST_MODES.find(sustain_mode): sustain_mode = other.sustain_mode
	max_channel_s = maxf(max_channel_s, other.max_channel_s)
	min_commit_s = maxf(min_commit_s, other.min_commit_s)
	atoms = merged
	operations = declarations
	if _legacy_dsl_preview:
		# A preview composition has never received the combined graph's admission.
		_preview_steps.clear()
	return true

func _legacy_atoms() -> Track:
	var result := Track.new()
	var kind: String = LEGACY_KINDS[operation]
	result.ground_sigil = {"kind": "umbra_disc" if kind == "field" else "ring_ink" if kind == "front" else "guide_geo",
		"anchor": "caster", "hdr": sigil_hdr, "width_m": width_m, "motion_signature": motion_signature,
		"color": ground_color, "core_color": core_color, "umbra_color": umbra_color,
		"release_tail": kind != "field"}
	if carrier:
		var renderer := {"front":"crescent", "phase_change":"floe", "field":"core"}
		result.carrier_atoms.append({"renderer": renderer.get(kind, "custom"), "scene": carrier,
			"anchor": "locus", "beat": "omen_peak" if kind == "field" else "receipt",
			"scale_m": 1.08 if kind == "field" else 1.0, "persistent": kind == "phase_change",
			"core_color": core_color, "umbra_color": umbra_color, "hover_height_m": 0.0})
	result.light_takeover = {"color":light_color, "beat":"omen_peak" if kind == "field" else "commit_release",
		"anchor":"caster" if kind == "field" else "locus", "height_m":1.7 if kind == "field" else light_height,
		"attenuation": 1.23 if kind == "front" else 0.0}
	result.camera_cue = {"local_impact_shake":0.24 if kind in ["front", "guided_motion"] else 0.0}
	if kind == "field":
		result.preview_camera = {"tilt_to_deg":35.0, "fov_deg":43.0, "focus_anchor":"midpoint"}
		result.tether_veils = {"enabled":true, "count":3, "radius_m":width_m * 0.4,
			"anchor":"caster", "fleck_count":14}
	if kind in ["front", "guided_motion"]:
		result.fluid_volumes.append({"role":"impact", "atlas":impact_atlas, "density":2.6, "hdr":1.85, "life_s":1.18})
		result.particles = {"enabled":true, "color":core_color}
		result.decal_mark = {"enabled":true, "kind":mark_kind, "width_m":1.38, "strength":0.75}
	if kind == "front":
		result.fluid_volumes.append({"role":"front_ribbons", "count":12, "density":3.7, "hdr":2.48})
	elif kind == "guided_motion":
		result.fluid_volumes.append({"role":"guide_cloud", "density":1.55, "hdr":1.10, "life_s":1.8})
		result.fluid_volumes.append({"role":"receiver_wake", "atlas":RIBBON, "density":2.0, "hdr":1.5, "life_s":1.38})
	elif kind == "phase_change":
		result.fluid_volumes.append({"role":"phase_mist", "density":0.40, "hdr":0.95, "life_s":1.65})
	return result

func valid() -> bool:
	if family == &"" or not is_finite(cast_rate) or cast_rate <= 0.0:
		return false
	if sustain_mode not in CAST_MODES or not is_finite(max_channel_s) or not is_finite(min_commit_s) \
			or max_channel_s <= 0.0 or min_commit_s < 0.0 or min_commit_s > max_channel_s:
		return false
	var steps := capability_steps()
	if _readout_only and (not operations.is_empty() or not law.is_empty() or not _preview_steps.is_empty()):
		return false
	if steps.is_empty() and not atoms:
		return false
	for step in steps:
		if step.get("kind", "") not in CAPABILITIES or not step.get("params", {}) is Dictionary:
			return false
	if not atoms:
		return tier in [2, 3] and main_atlas != null and impact_atlas != null \
			and core_hdr > 1.5 and width_m > 0.0 and light_radius > 0.0 \
			and moon_factor >= 0.0 and moon_factor <= 1.0
	for atom in atoms.carrier_atoms:
		if not atom.get("scene") is PackedScene and String(atom.get("scene_path", "")).is_empty():
			return false
	for slot in [atoms.windup_atoms,atoms.active_atoms,atoms.stream_atoms,atoms.receipt_atoms,atoms.exit_atoms]:
		for descriptor in slot:
			if String(descriptor.get("kind", "")).is_empty() or not descriptor.get("properties", {}) is Dictionary:
				return false
	for binding in atoms.readout_bindings:
		if StringName(binding.get("signal", "")) not in Bus.KINDS or String(binding.get("renderer", "")).is_empty():
			return false
	return true
