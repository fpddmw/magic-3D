extends RefCounted
## Compile visual axes from the canonical exported DAG. WorldLaw receives the
## original graph, including its admission budget and runtime binding envelope.
const Spec = preload("spell_presentation_spec.gd")
const Bus = preload("spell_readout_bus.gd")
const Media = preload("medium_material_library.gd")
const PHASES := ["enter", "active", "repeat", "exit"]
const FIELD_ABILITIES := ["accelerate", "sustain_force", "gravity_counteract"]
const EXPRESSION_STAGES := {
	"enter":"windup", "active":"active", "impact":"impact", "exit":"tail",
	"release":"release", "windup":"windup", "omen":"omen", "tail":"tail",
}


static func cast_admitted(runner, stage, dag: Dictionary, runtime_bindings := {},
		actor := "caster", mana_account := "mana") -> bool:
	if not is_instance_valid(runner) or not runner.has_method("start") or not "readout_bus" in runner or runner.running \
			or not is_instance_valid(stage) or not stage.can_begin_presentation():
		return false
	var book = runtime_bindings.get("ledger")
	var queue = runtime_bindings.get("receipt_queue", runtime_bindings.get("queue"))
	var cast_id: String = runtime_bindings.get("cast_id", "")
	if book == null or queue == null or cast_id.is_empty():
		return false
	var plan := compile_presentation(dag)
	if not plan or not stage.begin_presentation(plan, StringName(cast_id)):
		return false
	var prior_bus = runner.readout_bus
	runner.readout_bus = stage.readout_bus
	stage.readout_bus.set_cast_context(runtime_bindings)
	var caster: Variant = runtime_bindings.get("caster_origin")
	var aim: Variant = runtime_bindings.get("aim_ground")
	if caster is Vector3 and aim is Vector3:
		var heading: Variant = runtime_bindings.get("heading", caster.direction_to(aim))
		if not heading is Vector3 or not heading.is_finite() or heading.is_zero_approx():
			heading = Vector3.FORWARD
		stage.readout_bus.publish(&"anchor_pose", {"step_id":Bus.CAST_SCOPE, "cast_id":cast_id,
			"caster":caster, "aim_ground":aim, "locus":runtime_bindings.get("locus", aim),
			"heading":heading})
	if runner.start(book, cast_id, actor, dag, mana_account, queue, runtime_bindings):
		return true
	runner.readout_bus = prior_bus
	stage.discard_presentation()
	return false


static func compile_readout_presentation(dag: Dictionary) -> Spec:
	return compile_presentation(dag)


static func compile_presentation(dag: Dictionary) -> Spec:
	if dag.get("format") != "magic_dag_v0_5" or dag.get("version") != "0.5" \
			or not dag.get("id") is String or not dag.get("cast_profile") is Dictionary:
		return null
	for key in ["concepts", "subjects", "relations", "nodes", "edges", "expression"]:
		if not dag.get(key) is Array or not dag[key].all(func(row): return row is Dictionary):
			return null
	if not dag.get("ports") is Dictionary or not dag.get("scope") is Dictionary or dag.nodes.is_empty():
		return null
	var concepts := _index(dag.concepts)
	var subjects := _index(dag.subjects)
	var relations := _index(dag.relations)
	var scopes := {}
	for rule in dag.ports:
		for node_id in dag.ports[rule].get("processes", []):
			scopes[node_id] = dag.scope.get(rule, {})
	var media := {}
	var forms: Array[Dictionary] = []
	var cues := {}
	var field_focus := false
	var primary: Dictionary
	for node: Dictionary in dag.nodes:
		if not node.get("id") is String or node.id.is_empty() or cues.has(StringName(node.id)):
			return null
		var source := StringName(node.id)
		var cue := {"audio":{}, "camera":{}, "light":{}, "motion":Spec.Motion.HOLD,
			"guide_width":2.4, "shake":0.0, "preview_steps":[]}
		cues[source] = cue
		var rule: Dictionary = scopes.get(node.id, {})
		for phase in PHASES:
			var actions: Variant = node.get("repeat", {}).get("actions", []) if phase == "repeat" else node.get(phase, [])
			if not actions is Array:
				return null
			for action in actions:
				if not action is Dictionary:
					return null
				var ability: String = action.get("ability", "")
				if ability in ["form", "end", "handoff_world", "charge"]:
					continue
				var target: String = action.get("target", "")
				var subject: Dictionary = subjects.get(relations.get(target, {}).get("from", target), {})
				var nature: String = concepts.get(subject.get("concept", ""), {}).get("nature", "")
				var spatial: Dictionary = subject.get("spatial", {})
				var geometry: Dictionary = spatial.get("geometry", {})
				var extent := clampf(float(geometry.get("extent_m", 1.0)), .25, 16.0)
				var medium: String = subject.get("medium", nature)
				var appearance := Media.appearance(medium)
				if not media.has(source): media[source] = appearance
				if primary.is_empty(): primary = appearance
				cue.motion = _motion(action.get("axis", ""), ability)
				cue.guide_width = minf(4.5, extent)
				var shape: String = geometry.get("shape", "")
				match ability:
					"impulse":
						_add_form(forms, media, source, target, &"arc_front" if shape in ["cone", "arc"] else &"radial_wave",
							[&"realized_extent"], extent, appearance, action, geometry)
					"freeze", "solidify", "melt":
						_add_form(forms, media, source, target, &"surface_sheet", [&"phase_fraction"], extent,
							Media.appearance("ice"), action, geometry)
						if not action.get("propagation", {}).is_empty():
							_add_form(forms, media, source, target, &"radial_wave", [&"phase_fraction"], extent,
								appearance, action, geometry)
					"project", "guide":
						_add_form(forms, media, source, target, &"body_cluster", [&"body_custody"], extent,
							_custody_appearance(rule, appearance), action, geometry)
					"bear_load":
						_add_form(forms, media, source, target, &"open_veil", [&"support_pressure"], extent,
							appearance, action, geometry)
					"attenuate", "illuminate":
						_add_form(forms, media, source, target, &"open_veil", [&"realized_extent"], extent,
							appearance, action, geometry)
					"conduct":
						_add_form(forms, media, source, target, &"branch_filament", [&"conduction_pulse"], extent,
							appearance, action, geometry)
					_:
						if ability not in FIELD_ABILITIES:
							continue
						field_focus = true
						_add_form(forms, media, source, target, &"optical_lens", [&"realized_extent", &"compression_phase"], extent,
							appearance, action, geometry)
						_add_form(forms, media, source, target, &"body_cluster", [&"body_custody"], extent,
							_custody_appearance(rule, appearance), action, geometry)
						if "compression_collapse" in rule.get("mechanisms", []):
							_add_form(forms, media, source, target, &"core_orb", [&"compression_phase"], extent,
								appearance, action, geometry)
	_tint_impact_carriers(dag.edges, forms, media)
	media[Bus.CAST_SCOPE] = media.get(forms.front().id, primary) if not forms.is_empty() else primary
	if media[Bus.CAST_SCOPE].is_empty():
		media[Bus.CAST_SCOPE] = Media.appearance("air")
	cues[Bus.CAST_SCOPE] = {"audio":{}, "camera":{}, "light":{}, "motion":Spec.Motion.HOLD,
		"guide_width":2.4, "shake":0.0, "preview_steps":[]}
	for edge in dag.edges:
		if edge.get("kind") == "dependency" and edge.get("event") == "release" and edge.get("to") is String:
			var source := StringName(edge.from)
			var target := StringName(edge.to)
			if cues.has(source) and cues.has(target):
				cues[source].preview_steps.append(target)
				if not media.has(source) and media.has(target): media[source] = media[target]
	for expression in dag.expression:
		_bind_expression(cues, expression)
	var raw: Dictionary = dag.cast_profile
	var profile := {"sustain_mode":raw.get("sustain_mode", ""), "tier":int(raw.get("tier", 2)),
		"min_commit_s":float(raw.get("min_commit_s", -1.0)), "max_channel_s":float(raw.get("max_channel_s", -1.0))}
	var plan := Spec.create(StringName(dag.id), media, forms, cues, profile, field_focus)
	return plan if plan.valid() else null


## A paid carrier can deliver a separate thermal action at its impact port.
## Tint that carrier from the downstream visual medium without changing its shape.
static func _tint_impact_carriers(edges: Array, forms: Array[Dictionary], media: Dictionary) -> void:
	for edge in edges:
		if edge.get("kind") != "port_binding":
			continue
		var upstream: Dictionary = edge.get("from", {})
		var downstream: Dictionary = edge.get("to", {})
		if upstream.get("kind") != "output" or upstream.get("port") != "impact_point":
			continue
		var receiver := StringName(downstream.get("node", ""))
		var appearance: Dictionary = media.get(receiver, {})
		for form in forms:
			if form.step_id == receiver and form.kind == &"surface_sheet":
				appearance = media[form.id]
				break
		if appearance.get("medium") not in ["fire", "ice"]:
			continue
		var producer := StringName(upstream.node)
		for form in forms:
			if form.step_id == producer and form.kind in [&"arc_front", &"radial_wave"]:
				media[form.id] = appearance
				media[producer] = appearance


static func _index(rows: Array) -> Dictionary:
	var index := {}
	for row: Dictionary in rows:
		if row.get("id") is String:
			index[row.id] = row
	return index


static func _custody_appearance(rule: Dictionary, default: Dictionary) -> Dictionary:
	var media: Variant = rule.get("filter", {}).get("media")
	if media is Array and media.size() == 1 and media[0] is String:
		return Media.appearance(media[0])
	return default


static func _add_form(forms: Array[Dictionary], media: Dictionary, source: StringName, target: String, kind: StringName,
		readouts: Array, extent: float, appearance: Dictionary, action: Dictionary, geometry: Dictionary) -> void:
	var id := StringName("%s/%s/%s" % [source, target, kind])
	if media.has(id):
		return
	media[id] = appearance
	var layout := "ring" if geometry.get("shape") in ["sphere", "ring"] else ("layers" if int(geometry.get("bodies", 0)) > 6 else "arc")
	var span := 2.0 * float(geometry.get("half_angle_deg", 63.0))
	forms.append({"id":id, "step_id":source, "kind":kind, "readouts":readouts, "width_m":extent,
		"arc_mix":inverse_lerp(45.0, 160.0, clampf(span, 45.0, 160.0)), "layout":layout, "axis":action.get("axis", "")})


static func _motion(axis: String, ability: String) -> int:
	match axis:
		"up", "radial_in": return Spec.Motion.GATHER
		"radial_out": return Spec.Motion.DISPERSE
		"aim": return Spec.Motion.DIRECT
	return Spec.Motion.DISPERSE if ability == "impulse" else Spec.Motion.HOLD


static func _bind_expression(cues: Dictionary, expression: Dictionary) -> void:
	var source := StringName(expression.get("process", Bus.CAST_SCOPE))
	if not cues.has(source):
		return
	var stage: String = EXPRESSION_STAGES.get(expression.get("cue", "active"), "active")
	var cue: Dictionary = cues[source]
	if expression.get("audio") is String:
		cue.audio[stage] = StringName(expression.audio)
	for lane in ["camera", "light"]:
		if expression.get(lane) is String:
			cue[lane][stage] = StringName(expression[lane])
	if expression.get("camera") == "local_impact":
		cue.shake = .18
