extends RefCounted
## The formal port forwards an admitted graph to a WorldLaw runner.
## The legacy preview projection is kept separate from execution authority.
const Spec = preload("spell_presentation_spec.gd")
const Track = preload("spell_atom_track.gd")
const Palette = preload("spell_palette.gd")
const RIBBON = preload("textures/fluid_ribbon_8x8.png")
const BURST = preload("textures/fluid_burst_8x8.png")
const CHILL = preload("textures/fluid_chill_8x8.png")
const RING = preload("textures/fluid_ring_8x8.png")
const CORE = "res://art_kit/families/F01_core/F01_core.tscn"
const WAVE = preload("res://art_kit/families/F04_wave/F04_wave.tscn")
const VEIL = preload("res://art_kit/families/F08_open_veil/F08_open_veil.tscn")
const FLOE = preload("res://art_kit/families/F11_ice_pillar/F11_ice_pillar.tscn")
const ICE = preload("res://art_kit/media/ice/ice_surface_stylized.tres")
const BRANCH = preload("res://art_kit/families/F13_branch_net/F13_branch_net.tscn")
const ANCHOR = preload("res://art_kit/families/H07_anchor/H07_anchor.tscn")
const THERMAL_CORE = "res://art_kit/media/thermal/thermal_core.tscn"

const ABILITY := {
	"accelerate":"field", "sustain_force":"field", "impulse":"front", "freeze":"phase_change", "solidify":"phase_change",
	"bear_load":"load_bearing_barrier", "attenuate":"optical_screen", "illuminate":"optical_screen",
	"warm":"thermal_warm", "notify":"sensing", "conduct":"conduct", "guide":"guided_motion",
	"project":"front",
}


## The runner owns admission IDs and must look up the already-admitted record.
## No presentation Resource or raw recipe is accepted at this entry point.
static func cast_admitted(runner: Object, admission_id: StringName, bindings: Dictionary = {}) -> bool:
	if not is_instance_valid(runner) or admission_id.is_empty() \
			or not runner.has_method("get_admitted_recipe") or not runner.has_method("cast_admitted"):
		return false
	var admitted = runner.call("get_admitted_recipe", admission_id)
	if not admitted is Dictionary:
		return false
	var graph := execution_descriptor(admitted)
	if graph.is_empty():
		return false
	var art := compile_readout_presentation(admitted.recipe)
	return art != null and runner.call("cast_admitted", admission_id, graph, bindings.duplicate(true), art) == true


static func execution_descriptor(admitted: Dictionary) -> Dictionary:
	var document = admitted.get("recipe")
	var envelope = admitted.get("budget_envelope", admitted.get("budgets", admitted.get("quote")))
	if not document is Dictionary or not _document_valid(document) or not _budget_valid(envelope):
		return {}
	var process: Dictionary = document.Processes
	var entries: Array = process.get("entry", [])
	var nodes: Array = process.get("nodes", []).duplicate(true)
	var rates: Dictionary = envelope.get("mana", envelope).rates
	var incoming := {}
	var outgoing := {}
	var contracts := {}
	for contract: Dictionary in document.Contracts:
		contracts[contract.id] = contract
	for node: Dictionary in nodes:
		var id: String = node.get("id", "")
		if id.is_empty() or incoming.has(id) or not contracts.has(node.get("contract")) or not rates.has(id):
			return {}
		incoming[id] = 0
		outgoing[id] = []
	if entries.is_empty() or entries.any(func(id): return not incoming.has(id)):
		return {}
	var edges: Array[Dictionary] = []
	for node: Dictionary in nodes:
		for transition: Dictionary in node.get("on", []):
			for target: String in transition.get("to", []):
				var edge := transition.duplicate(true)
				edge["from"] = node.id
				edge["to"] = target
				edges.append(edge)
	# Modern admission may also carry explicitly wired typed ports.
	var wired = admitted.get("edges", process.get("edges", []))
	if not _record_array(wired):
		return {}
	for edge: Dictionary in wired:
		edges.append(edge.duplicate(true))
	for edge in edges:
		var source := _endpoint_node(edge.get("from"))
		var target := _endpoint_node(edge.get("to"))
		if not outgoing.has(source) or not incoming.has(target):
			return {}
		outgoing[source].append(target)
		incoming[target] += 1
	var roots: Array = incoming.keys().filter(func(id): return incoming[id] == 0)
	var visited := 0
	while not roots.is_empty():
		var id: String = roots.pop_back()
		visited += 1
		for target: String in outgoing[id]:
			incoming[target] -= 1
			if incoming[target] == 0:
				roots.append(target)
	if visited != nodes.size():
		return {}
	return {"version": document.version, "scale": document.get("scale", ""), "entry": entries.duplicate(true),
		"nodes": nodes, "edges": edges,
		"ports": _declaration(admitted, document, "ports", process.get("ports", {})),
		"selector": _declaration(admitted, document, "selector", {}),
		"knot_refs": _declaration(admitted, document, "knot_refs", {}),
		"budget_envelope": envelope.duplicate(true), "contracts": document.Contracts.duplicate(true),
		"concepts": document.Concepts.duplicate(true), "subjects": document.Subjects.duplicate(true),
		"relations": document.get("Relations", []).duplicate(true)}


static func _endpoint_node(endpoint: Variant) -> String:
	if endpoint is Dictionary:
		endpoint = endpoint.get("node")
	return String(endpoint) if endpoint is String or endpoint is StringName else ""


static func _declaration(admitted: Dictionary, document: Dictionary, key: String, fallback: Variant) -> Variant:
	var value = admitted.get(key, document.get(key, fallback))
	return value.duplicate(true) if value is Dictionary or value is Array else value


static func _budget_valid(envelope: Variant) -> bool:
	if not envelope is Dictionary or envelope.is_empty():
		return false
	var mana = envelope.get("mana", envelope)
	if not mana is Dictionary or not mana.has_all(["upfront_mana", "max_paid_mana", "rates"]):
		return false
	var quantities := [mana.upfront_mana, mana.max_paid_mana]
	for field in ["mana_per_s", "reserve_capacity", "total_impulse_budget"]:
		if mana.has(field):
			quantities.append(mana[field])
	for value in quantities:
		if not (value is float or value is int) or not is_finite(value) or value < 0:
			return false
	if mana.max_paid_mana < mana.upfront_mana or not mana.rates is Dictionary:
		return false
	for rate in mana.rates.values():
		if not (rate is float or rate is int) or not is_finite(rate) or rate < 0:
			return false
	return true


static func _document_valid(document: Dictionary) -> bool:
	if not document.get("version") is String:
		return false
	var version: String = document.version
	if not version.begins_with("0.3.") and not version.begins_with("0.5."):
		return false
	var process = document.get("Processes")
	if not process is Dictionary or not process.get("entry") is Array or not _record_array(process.get("nodes")):
		return false
	for section in ["Concepts", "Subjects", "Contracts", "Expression"]:
		if not _record_array(document.get(section)):
			return false
		if section != "Expression" and document[section].any(func(row): return not row.get("id") is String):
			return false
	if not _record_array(document.get("Relations", [])):
		return false
	for node: Dictionary in process.nodes:
		if not node.get("id") is String or not node.get("repeat", {}) is Dictionary:
			return false
		for phase in ["enter", "active", "exit", "on"]:
			if not _record_array(node.get(phase, [])):
				return false
		if not _record_array(node.get("repeat", {}).get("actions", [])):
			return false
		for transition: Dictionary in node.get("on", []):
			if not transition.get("to", []) is Array or transition.get("to", []).any(func(id): return not id is String):
				return false
	return true


static func _record_array(value: Variant) -> bool:
	return value is Array and value.all(func(item): return item is Dictionary)


static func compile_readout_presentation(document: Dictionary) -> Spec:
	return _compile_art(document, false)


## Compatibility for the original bench, Courtyard.cast_dsl and saved atom IDs.
## It projects optional art previews and the one supported paid-reserve shorthand.
static func compile_presentation(document: Dictionary) -> Spec:
	return compile_legacy_preview(document)


static func compile_legacy_preview(document: Dictionary) -> Spec:
	if not String(document.get("version", "")).begins_with("0.3."):
		return null
	return _compile_art(document, true)


static func _compile_art(document: Dictionary, legacy_preview: bool) -> Spec:
	if not _document_valid(document):
		return null
	var result := Spec.new()
	var atoms := Track.new()
	result.atoms = atoms
	result.family = StringName(document.get("name", "DSL"))
	var concepts := {}
	for concept: Dictionary in document.Concepts:
		concepts[concept.id] = concept.get("nature", "")
	var subjects := {}
	var presentation_subject := {}
	for subject: Dictionary in document.Subjects:
		subjects[subject.id] = subject
		if presentation_subject.is_empty() and subject.has("spatial"):
			presentation_subject = subject
	result.palette = Palette.family(concepts.get(presentation_subject.get("concept", ""), ""))
	var spatial: Dictionary = presentation_subject.get("spatial", {})
	var contracts := {}
	var reserve := {}
	var channel_limit := 0.0
	var charge_limit := 0.0
	for contract: Dictionary in document.Contracts:
		contracts[contract.id] = contract
		if contract.has("reserve"):
			reserve = contract.reserve.duplicate(true)
			charge_limit = maxf(charge_limit, contract.get("max_s", 0.0))
	var relation_by_id := {}
	for relation: Dictionary in document.get("Relations", []):
		relation_by_id[relation.get("id", "")] = relation
	var size := clampf(float(spatial.get("geometry", {}).get("extent_m", 4.0)), 0.4, 24.0)
	atoms.ground_sigil = {"kind":"ring_ink", "anchor":"caster", "hdr":1.65, "width_m":minf(size, 4.2),
		"motion_signature":Spec.Motion.DIRECT}
	atoms.light_takeover = {"energy":2.9, "radius_m":minf(7.0, size+1.8), "anchor":"aim_point",
		"height_m":1.45, "moon_factor":0.52}
	var preview_steps: Array[Dictionary] = []
	var declarations: Array[Dictionary] = []
	for node: Dictionary in document.Processes.get("nodes", []):
		var contract: Dictionary = contracts.get(node.get("contract", ""), {})
		for phase in ["enter", "active", "repeat"]:
			var repeat: Dictionary = node.get("repeat", {}) if phase == "repeat" else {}
			var actions: Array = repeat.get("actions", []) if phase == "repeat" else node.get(phase, [])
			for index in actions.size():
				var action: Dictionary = actions[index]
				var ability: String = action.get("ability", "")
				if not ABILITY.has(ability):
					continue
				if phase in ["active", "repeat"]:
					channel_limit = maxf(channel_limit, contract.get("max_s", 0.0))
				var kind: String = ABILITY[ability]
				var target: String = action.get("target", "")
				var relation: Dictionary = relation_by_id.get(target, {})
				var subject: Dictionary = subjects.get(relation.get("from", target), {})
				var subject_space: Dictionary = subject.get("spatial", {})
				var geometry: Dictionary = subject_space.get("geometry", {})
				var extent := clampf(float(geometry.get("extent_m", size)), 0.4, 24.0)
				var visual := {"kind":kind, "beat":"commit_release" if legacy_preview else "receipt",
					"node":node.id, "phase":phase, "verb":action.get("op", ""), "ability":ability,
					"axis":action.get("axis", ""),
					"subject":subject.get("id", ""), "subject_kind":subject.get("kind", ""),
					"geometry":geometry.duplicate(true), "contract":contract.duplicate(true),
					"repeat":repeat.duplicate(true), "id":"atom_%d" % declarations.size() if legacy_preview
						else "%s/%s/%d" % [node.id, phase, index],
					"params":{"motion_signature":_motion(action.get("axis", ""), kind),
						"propagation":action.get("propagation", {}).duplicate(true)}}
				if legacy_preview and action.get("budget") == "paid_reserve" and not reserve.is_empty():
					visual.params.reserve = reserve.duplicate(true)
					var paid := _legacy_reserve_front(document, visual, extent, reserve)
					if not paid.is_empty(): preview_steps.append(paid)
				_attach_visual(atoms, visual, extent)
				declarations.append(visual)
	if legacy_preview and declarations.is_empty():
		return null
	if not declarations.is_empty():
		var kind: String = declarations[0].kind
		var preset: String = {"field":"implosion_snap","phase_change":"condense_lock"}.get(kind,"gentle_open")
		atoms.windup_atoms.append({"kind":"birth","anchor":"locus" if kind == "field" else "aim_point",
			"handoff":"commit_release","properties":{"preset":preset}})
		if atoms.ground_sigil.motion_signature == Spec.Motion.DIRECT:
			atoms.ground_sigil.motion_signature = declarations[0].params.motion_signature
	for cue: Dictionary in document.Expression:
		_expression(atoms, cue)
	result.motion_signature = atoms.ground_sigil.motion_signature
	if charge_limit > 0.0:
		result.sustain_mode = "charge_release"
		result.max_channel_s = charge_limit
	elif channel_limit >= 1.0:
		result.sustain_mode = "sustained_channel"
		result.max_channel_s = channel_limit
	if not reserve.is_empty():
		var full := float(reserve.get("full_charge_s", 0.0))
		result.cast_rate = minf(1.0, 0.8 / maxf(0.8, full))
		result.min_commit_s = clampf(full * float(reserve.get("min_release_ratio", 0.0)), 0.0, result.max_channel_s)
	else:
		result.min_commit_s = minf(result.min_commit_s, result.max_channel_s)
	if legacy_preview:
		if preview_steps.size() != 1:
			preview_steps.clear()
		result.configure_legacy_preview(declarations, preview_steps)
	else:
		result.require_readouts()
	return result if result.valid() else null


static func _legacy_reserve_front(document: Dictionary, visual: Dictionary, extent: float, reserve: Dictionary) -> Dictionary:
	if visual.kind != "front" or visual.phase != "enter" or document.Processes.nodes.size() != 2:
		return {}
	var entries: Array = document.Processes.get("entry", [])
	if entries.size() != 1:
		return {}
	var has_release := false
	for node: Dictionary in document.Processes.nodes:
		if node.id == entries[0]:
			has_release = node.get("on", []).any(func(link):
				return link.get("event") == "release" and link.get("when") == "reserve_ready" and link.get("to") == [visual.node])
	if not has_release:
		return {}
	var quote := legacy_catalog_quote(document)
	var impulse: float = quote.get("total_impulse_budget", 0.0)
	if impulse <= 0.0:
		return {}
	# These are the retired segmented-front bench's sampling controls.
	# The impulse cap and reserve limits are copied from the offline admission.
	return {"kind":"front", "beat":"commit_release", "id":visual.id, "params":{
		"width_m":minf(extent * .68, 4.5), "range_m":extent, "speed_m_s":9.0,
		"span_deg":2.0 * float(visual.geometry.half_angle_deg), "segments":12,
		"impulse_Ns":impulse, "reserve":reserve.duplicate(true)}}


## Verifies the shipped v0.3 recipe against the offline catalog for legacy hosts.
static func legacy_catalog_quote(document: Dictionary) -> Dictionary:
	var catalog = JSON.parse_string(FileAccess.get_file_as_string("res://data/magic_v0_3/catalog.json"))
	if not catalog is Array:
		return {}
	for entry: Dictionary in catalog:
		var path: String = entry.get("path", "")
		if not path.begins_with("res://data/magic_v0_3/recipes/"):
			continue
		var json := FileAccess.get_file_as_string(path)
		if json.sha256_text() == entry.get("sha256", "") and JSON.parse_string(json) == document:
			return entry.quote.duplicate(true)
	return {}


static func _motion(axis: String, kind: String) -> int:
	match axis:
		"up", "radial_in": return Spec.Motion.GATHER
		"radial_out": return Spec.Motion.DISPERSE
		"aim": return Spec.Motion.DIRECT
	return Spec.Motion.HOLD if kind in ["load_bearing_barrier", "optical_screen", "phase_change", "thermal_warm", "sensing"] else Spec.Motion.DIRECT


static func _attach_visual(atoms: Track, step: Dictionary, extent: float) -> void:
	var motion: int = step.params.motion_signature
	var carrier := {"id":step.id, "anchor":"aim_point", "beat":step.beat, "width_m":minf(extent, 4.5), "atlas":RIBBON}
	match step.kind:
		"field":
			carrier.merge({"renderer":"core", "scene_path":CORE, "anchor":"locus", "hover_height_m":2.15,
				"tail_s":.90, "clock_only":true},true)
			atoms.ground_sigil.merge({"kind":"umbra_disc", "anchor":"aim_point", "release_tail":false}, true)
			atoms.tether_veils = {"enabled":true, "count":3, "radius_m":1.4, "anchor":"aim_point", "atlas":RIBBON, "fleck_count":10}
			atoms.stream_atoms.append({"kind":"infall_stream","anchor":"locus","source":step.id,"clock_only":true,
				"properties":{"shell_radius":1.25,"ground_y":0.0,"warm":false}})
			atoms.readout_bindings.append({"signal":"stored_release", "renderer":"release", "source":step.id, "life_s":2.35})
			atoms.release_modes.merge({"compacted_solid":"cold_impact", "molten_reactor":"molten_burst",
				"degenerate_core":"horizon_collapse", "horizon_collapsed":"horizon_collapse"})
			for renderer in ["lens", "matter_core", "radiation", "byproducts"]:
				atoms.readout_bindings.append({"signal":"compression_phase", "renderer":renderer, "source":step.id})
			_attach_comminution(atoms, step.id)
			atoms.receipt_atoms.append({"kind":"fissure","event":"core_landing","source":step.id,"offset_m":.016,"scale_m":1.55})
		"front":
			carrier.merge({"renderer":"wave", "scene":WAVE})
			carrier.beat = "receipt"
			atoms.readout_bindings.append({"signal":"realized_extent", "renderer":"front", "source":step.id})
			_attach_comminution(atoms, step.id)
			atoms.stream_atoms.append(_front_dust(step.id))
			atoms.receipt_atoms.append({"kind":"pressure_dissipate","event":"front_block","source":step.id,"life_s":1.3})
			atoms.fluid_volumes.append({"role":"impact", "atlas":BURST, "motion_signature":Spec.Motion.DISPERSE,
				"density":1.8, "hdr":1.35, "life_s":0.85})
		"phase_change":
			carrier.merge({"renderer":"floe", "scene":FLOE, "persistent":true, "surface":ICE})
			carrier.beat = "receipt"
			atoms.readout_bindings.append({"signal":"phase_fraction", "renderer":"phase", "source":step.id})
			atoms.fluid_volumes.append({"role":"phase_mist", "atlas":CHILL, "motion_signature":motion, "density":.8, "hdr":1.0, "life_s":1.6})
			atoms.decal_mark = {"enabled":true,"kind":2,"dry_kind":2,"wet_kind":3,"width_m":2.1,"strength":.82}
			atoms.receipt_atoms.append({"kind":"frost_attach","event":"phase_freeze","source":step.id,"life_s":1.6})
			if not step.params.propagation.is_empty():
				atoms.carrier_atoms.append({"id":step.id+"/phase_front", "receipt_source":step.id,
					"beat":"receipt", "renderer":"wave", "scene":WAVE, "core_hdr":1.75})
				atoms.stream_atoms.append(_front_dust(step.id+"/phase_front"))
		"load_bearing_barrier", "optical_screen", "sensing":
			carrier.merge({"renderer":"veil", "scene":VEIL, "hover_height_m":step.params.get("height_m", 0.7)})
			if step.kind == "load_bearing_barrier":
				atoms.readout_bindings.append_array([
					{"signal":"support_pressure", "renderer":"support", "source":step.id},
					{"signal":"support_pressure", "renderer":"tear", "source":step.id}])
				atoms.receipt_atoms.append({"kind":"load_cracks","event":"support_load","source":step.id})
			elif step.ability == "illuminate":
				atoms.active_atoms.append({"kind":"host_anchor","path":ANCHOR.resource_path,"anchor":"aim_point",
					"source":step.id,"beat":step.beat,"radius_m":extent*.5,"life_s":float(step.contract.get("max_s", 0.0))})
				carrier.clear()
		"conduct":
			carrier.merge({"renderer":"branch","scene":BRANCH})
			atoms.receipt_atoms.append({"kind":"path_pulse","event":"conduct","source":step.id})
		"thermal_warm":
			carrier.merge({"renderer":"thermal_core","scene_path":THERMAL_CORE,"hover_height_m":.82,"scale_m":.42})
			atoms.readout_bindings.append({"signal":"compression_phase", "renderer":"byproducts", "source":step.id})
			_attach_comminution(atoms, step.id)
			atoms.receipt_atoms.append_array([
				{"kind":"ember_ignite","event":"thermal_heat","source":step.id,"life_s":1.7},
				{"kind":"scorch","event":"thermal_heat","source":step.id,"offset_m":.01,"life_s":24.0},
				{"kind":"steam","event":"thermal_steam","source":step.id,"life_s":1.7},
			])
			atoms.fluid_volumes.append({"role":"emitter","atlas":RING,"anchor":"aim_point",
				"beat":step.beat,"motion_signature":motion,"density":1.75,"hdr":1.8,"life_s":1.55})
		_:
			atoms.fluid_volumes.append({"role":"emitter", "atlas":RING if step.kind == "thermal_warm" else RIBBON,
				"motion_signature":motion, "anchor":"aim_point", "density":1.75, "hdr":1.8, "life_s":1.55})
			atoms.particles = {"enabled":true, "beat":step.beat, "anchor":"aim_point", "scale":0.85}
	if carrier.has("scene") or carrier.has("scene_path"):
		atoms.carrier_atoms.append(carrier)


static func _attach_comminution(atoms: Track, id: String) -> void:
	atoms.readout_bindings.append_array([
		{"signal":"comminution_stream", "renderer":"comminution", "source":id},
		{"signal":"comminution_stream", "renderer":"clipped_shards", "source":id},
		{"signal":"structural_detach", "renderer":"irregular_cavity", "source":id},
	])


static func _front_dust(source: String) -> Dictionary:
	return {"kind":"dust_ring","source":source,"properties":{"follow_front":true,"density":.45}}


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
