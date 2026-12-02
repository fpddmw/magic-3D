extends RefCounted
## Runtime translation of admitted v0.3 documents. The operation descriptors
## retain subject geometry, phase, contract and expression bindings for consumers.
const Spec = preload("spell_presentation_spec.gd")
const Track = preload("spell_atom_track.gd")
const Palette = preload("spell_palette.gd")
const RIBBON = preload("textures/fluid_ribbon_8x8.png")
const BURST = preload("textures/fluid_burst_8x8.png")
const CHILL = preload("textures/fluid_chill_8x8.png")
const RING = preload("textures/fluid_ring_8x8.png")
const CORE = preload("res://art_kit/families/F01_core/F01_core.tscn")
const WAVE = preload("res://art_kit/families/F04_wave/F04_wave.tscn")
const VEIL = preload("res://art_kit/families/F08_open_veil/F08_open_veil.tscn")
const FLOE = preload("res://art_kit/families/F11_ice_pillar/F11_ice_pillar.tscn")
const ICE = preload("res://art_kit/media/ice/ice_surface_stylized.tres")

const ABILITY := {
	"accelerate":"field", "impulse":"front", "freeze":"phase_change", "solidify":"phase_change",
	"bear_load":"load_bearing_barrier", "attenuate":"optical_screen", "illuminate":"optical_screen",
	"warm":"thermal_warm", "notify":"sensing", "conduct":"conduct", "guide":"guided_motion",
	"project":"front",
}
const STRUCTURAL := ["form", "end", "charge"]


static func compile_presentation(document: Dictionary) -> Spec:
	if not String(document.get("version", "")).begins_with("0.3.") or not document.has_all(
			["Concepts", "Subjects", "Processes", "Contracts", "Expression"]):
		return null
	var result := Spec.new()
	var atoms := Track.new()
	result.atoms = atoms
	result.family = StringName(document.get("name", "DSL"))
	var concepts := {}
	for concept in document.Concepts:
		concepts[concept.id] = concept.nature
	var subjects := {}
	var presentation_subject := {}
	for subject in document.Subjects:
		subjects[subject.id] = subject
		if presentation_subject.is_empty() and subject.has("spatial"):
			presentation_subject = subject
	var nature: String = concepts.get(presentation_subject.get("concept", ""), "aether")
	result.palette = Palette.family(nature)
	var spatial: Dictionary = presentation_subject.get("spatial", {})
	var contracts := {}
	var charge := {}
	for contract in document.Contracts:
		contracts[contract.id] = contract
		if contract.has("reserve"):
			charge = contract.reserve
	var relation_by_id := {}
	for relation in document.get("Relations", []):
		relation_by_id[relation.id] = relation
	var size := clampf(float(spatial.get("geometry", {}).get("extent_m", 4.0)), 0.4, 24.0)
	atoms.ground_sigil = {"kind":"ring_ink", "anchor":"caster", "hdr":1.65, "width_m":minf(size, 4.2),
		"motion_signature":Spec.Motion.DIRECT}
	atoms.light_takeover = {"energy":2.9, "radius_m":minf(7.0, size+1.8), "anchor":"aim_point",
		"height_m":1.45, "moon_factor":0.52}
	for node in document.Processes.get("nodes", []):
		var contract: Dictionary = contracts.get(node.get("contract", ""), {})
		for phase in ["enter", "active", "repeat"]:
			var repeat: Dictionary = node.get("repeat", {}) if phase == "repeat" else {}
			var actions: Array = repeat.get("actions", []) if phase == "repeat" else node.get(phase, [])
			for action in actions:
				var ability: String = action.get("ability", "")
				if ability in STRUCTURAL:
					continue
				if not ABILITY.has(ability):
					return null
				var kind: String = ABILITY[ability]
				var target: String = action.get("target", "")
				var relation: Dictionary = relation_by_id.get(target, {})
				var subject: Dictionary = subjects.get(relation.get("from", target), presentation_subject)
				var subject_space: Dictionary = subject.get("spatial", spatial)
				var geometry: Dictionary = subject_space.get("geometry", {})
				var extent := clampf(float(geometry.get("extent_m", size)), 0.4, 24.0)
				var step := {"kind":kind, "beat":"commit_release", "node":node.id, "phase":phase,
					"verb":action.get("op", ""), "ability":ability, "subject":subject.get("id", ""),
					"subject_kind":subject.get("kind", ""), "reference":subject_space.get("reference", {}),
					"shape":subject_space.get("carrier", ""), "geometry":geometry.duplicate(true),
					"contract":contract.duplicate(true), "repeat":repeat.duplicate(true),
					"transitions":node.get("on", []).duplicate(true), "withdraw":node.get("exit", []).duplicate(true),
					"id":"atom_%d" % result.operations.size()}
				step.params = _parameters(kind, action, extent, contract, charge)
				_attach_visual(atoms, step, extent)
				result.operations.append(step)
	for cue in document.Expression:
		_expression(atoms, cue)
	if atoms.ground_sigil.motion_signature == Spec.Motion.DIRECT and not result.operations.is_empty():
		atoms.ground_sigil.motion_signature = result.operations[0].params.motion_signature
	result.motion_signature = atoms.ground_sigil.motion_signature
	if not charge.is_empty():
		result.cast_rate = minf(1.0, 0.8 / maxf(0.8, float(charge.full_charge_s)))
	return result if result.valid() else null


static func _motion(axis: String, kind: String) -> int:
	match axis:
		"up", "radial_in": return Spec.Motion.GATHER
		"radial_out": return Spec.Motion.DISPERSE
		"aim": return Spec.Motion.DIRECT
	return Spec.Motion.HOLD if kind in ["load_bearing_barrier", "optical_screen", "phase_change", "thermal_warm", "sensing"] else Spec.Motion.DIRECT


static func _parameters(kind: String, action: Dictionary, extent: float, contract: Dictionary, charge: Dictionary) -> Dictionary:
	var axis: String = action.get("axis", "")
	var params := {"axis":axis, "motion_signature":_motion(axis, kind),
		"duration_s":clampf(float(contract.get("max_s", 1.0)), .12, 6.0)}
	match kind:
		"field":
			params.merge({"radius_m":extent, "max_receivers":12, "peak_m_s2":34.0,
				"softening_m":2.0, "impulse_Ns":extent*340., "reaction_Ns":extent*340., "work_J":extent*1100.})
		"front":
			params.merge({"width_m":minf(extent*.68, 4.5), "range_m":extent, "speed_m_s":9.0,
				"span_deg":112.0, "segments":12, "roll_deg":0.0, "impulse_Ns":extent*114., "poise_damage":28.0})
			if action.get("budget") == "paid_reserve":
				params.reserve = charge.duplicate(true)
		"phase_change":
			params.merge({"slices":12, "cadence_s":.065, "reach_m":minf(1.6, extent),
				"propagation":action.get("propagation", {}).duplicate(true)})
		"load_bearing_barrier":
			params.merge({"width_m":minf(extent, 4.5), "capacity_N":extent*450.0, "height_m":0.7})
		"optical_screen", "sensing":
			params.merge({"width_m":minf(extent, 4.5), "transmission":.32 if action.ability == "attenuate" else 1.0,
				"light_level":2.5 if action.ability == "illuminate" else 0.0})
		"thermal_warm":
			params.merge({"radius_m":minf(extent, 3.0), "joules":extent*900.})
		"guided_motion":
			params.merge({"source_radius_m":minf(extent, 4.5), "source_anchor":"aim_point", "max_receivers":8,
				"force_N":2600.0, "lift_m":1.5, "speed_m_s":11.0, "guidance_s":.47})
		"conduct":
			params.radius_m = extent
	return params


static func _attach_visual(atoms: Track, step: Dictionary, extent: float) -> void:
	var motion: int = step.params.motion_signature
	var carrier := {"id":step.id, "anchor":"aim_point", "beat":step.beat, "width_m":minf(extent, 4.5), "atlas":RIBBON}
	match step.kind:
		"field":
			carrier.merge({"renderer":"core", "scene":CORE, "hover_height_m":3.6})
			atoms.ground_sigil.merge({"kind":"umbra_disc", "anchor":"aim_point", "release_tail":false}, true)
			atoms.tether_veils = {"enabled":true, "count":3, "radius_m":1.4, "anchor":"aim_point", "atlas":RIBBON, "fleck_count":10}
			atoms.camera_cue.merge({"tilt_to_deg":38.0, "fov_deg":40.0, "focus_anchor":"midpoint", "beat":step.beat}, true)
		"front":
			carrier.merge({"renderer":"wave", "scene":WAVE})
			carrier.beat = "receipt"
			atoms.fluid_volumes.append({"role":"impact", "atlas":BURST, "motion_signature":Spec.Motion.DISPERSE,
				"density":1.8, "hdr":1.35, "life_s":0.85})
		"phase_change":
			carrier.merge({"renderer":"floe", "scene":FLOE, "persistent":true, "surface":ICE})
			carrier.beat = "receipt"
			atoms.fluid_volumes.append({"role":"phase_mist", "atlas":CHILL, "motion_signature":motion, "density":.8, "hdr":1.0, "life_s":1.6})
			atoms.decal_mark = {"enabled":true, "kind":2, "width_m":2.1, "strength":.82}
			if not step.params.propagation.is_empty():
				atoms.carrier_atoms.append({"id":step.id+"/phase_front", "receipt_source":step.id,
					"beat":"receipt", "renderer":"wave", "scene":WAVE, "core_hdr":1.75})
		"load_bearing_barrier", "optical_screen", "sensing":
			carrier.merge({"renderer":"veil", "scene":VEIL, "hover_height_m":step.params.get("height_m", 0.7)})
		_:
			atoms.fluid_volumes.append({"role":"emitter", "atlas":RING if step.kind == "thermal_warm" else RIBBON,
				"motion_signature":motion, "anchor":"aim_point", "density":1.75, "hdr":1.8, "life_s":1.55})
			atoms.particles = {"enabled":true, "beat":step.beat, "anchor":"aim_point", "scale":0.85}
	if carrier.has("scene"):
		atoms.carrier_atoms.append(carrier)


static func _expression(atoms: Track, cue: Dictionary) -> void:
	var event: String = cue.get("cue", "enter")
	var beat: String = {"enter":"commit_release", "active":"windup_start", "exit":"recovery_end", "impact":"commit_release"}.get(event, "commit_release")
	if cue.has("audio"):
		atoms.audio["impact" if event=="impact" else beat] = cue.audio
	if cue.has("pose"):
		atoms.pose[beat] = cue.pose
	if cue.get("camera") == "local_impact":
		atoms.camera_cue.local_impact_shake = 0.18
	var visual: String = cue.get("visual", "")
	if visual == "air_streaks":
		atoms.fluid_volumes.append({"role":"emitter", "atlas":RIBBON, "motion_signature":Spec.Motion.GATHER,
			"beat":"windup_start", "anchor":"caster", "size_m":Vector2(2.9,1.65), "density":1.35, "life_s":1.2})
	if cue.has("material"):
		for atom in atoms.carrier_atoms:
			atom.material_profile = cue.material
