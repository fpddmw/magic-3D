extends Node3D
## Readout-only spell stage supporting multi-cast / multi-phenomenon concurrency,
## castless passive aura / terrain / climate phenomena, persistent world_id
## bindings, and structured P0-T07 fault diagnostics.
const Spec = preload("spell_presentation_spec.gd")
const Bus = preload("spell_readout_bus.gd")
const FormPool = preload("form_carrier_pool.gd")
const EffectPool = preload("lifecycle_effect_pool.gd")
const Presenter = preload("spell_readout_presenter.gd")
const Audio = preload("spell_audio_player.gd")
const IceFloe = preload("res://art_kit/families/F11_ice_pillar/ice_floe.gd")

# Only personal caster body-action atoms E01..E08 and E16 are permitted to require cast_lifecycle.
const CAST_LIFECYCLE_ATOMS := [
	&"atom.E01", &"atom.E02", &"atom.E03", &"atom.E04", &"atom.E05",
	&"atom.E06", &"atom.E07", &"atom.E08", &"atom.E16",
]
const RIGID_ONLY_ATOMS := [&"atom.C09", &"atom.C10", &"atom.C16", &"atom.C34", &"atom.C34.a", &"atom.C34.b", &"atom.C34.c", &"atom.C34.d"]
const FLOW_STATES := [&"FlowState", &"water", &"mud", &"lava"]
const IMPLEMENTED_WORLD_CAPABILITIES := {
	&"material_flow": true, &"thermal_exchange": true, &"phase_change": true,
	&"brittle_response": true, &"rigid_contact": true, &"solid_establishment": true,
	&"mechanical_support": true, &"gravity_counteract": true, &"compression_collapse": true,
}

signal audio_cue(cue: StringName, family: StringName, position: Vector3)
signal authored_audio(cue: StringName, event: StringName, position: Vector3)
signal diagnostic_reported(entry: Dictionary)

var readout_bus := Bus.new()
var runtime_allocations_during_cast := 0
var new_expensive_resources_during_cast := 0
var form_pool := FormPool.new()
var effect_pool := EffectPool.new()
var diagnostics: Array[Dictionary] = []
var last_phenomenon_id: StringName = &""
var last_phenomenon_generation := 0

var _presenter := Presenter.new()
var _audio: Audio
var _warmed := false
var _allocation_baseline := 0
var _node_baseline := 0
var _phenomenon_serial := 0
var _active_casts: Dictionary = {}

## Computed property: true while >= 1 active cast_id session is open;
## NEVER blocks concurrent casts or castless phenomena (G11)!
var cast_active: bool:
	get: return not _active_casts.is_empty()

var light_scale: float:
	get: return _presenter.light_scale
	set(value): _presenter.light_scale = maxf(0.0, value)


func _ready() -> void:
	readout_bus.published.connect(_present)


## Call after the gameplay camera exists and before accepting any casts.
func warmup_pools() -> void:
	if _warmed or not is_inside_tree():
		return
	var camera := get_viewport().get_camera_3d()
	form_pool.warmup(self, camera)
	effect_pool.warmup(self, form_pool.units)
	_audio = Audio.new()
	_audio.name = "SpellAudio"
	add_child(_audio)
	_audio.bind_stage(self)
	_presenter.warmup(self, form_pool, effect_pool, _audio, camera)
	_presenter.prepare_media()
	_warmed = true
	_allocation_baseline = _allocations()
	_node_baseline = _stage_descendant_count()


func can_begin_presentation() -> bool:
	return _warmed and is_inside_tree()


func bind_environment(lights: Node3D, lens: Node3D) -> void:
	_presenter.bind_environment(lights, lens)


func begin_presentation(plan: Spec, cast_id := StringName(), phenomenon_id := StringName()) -> bool:
	if not can_begin_presentation() or not plan or not plan.valid():
		return false
	if _active_casts.is_empty() and _presenter.active_phenomenon_ids().is_empty():
		runtime_allocations_during_cast = 0
		new_expensive_resources_during_cast = 0
		_allocation_baseline = _allocations()
		_node_baseline = _stage_descendant_count()
	_phenomenon_serial += 1
	var gen := _phenomenon_serial
	var effective_cast := cast_id if not cast_id.is_empty() else StringName("$cast_%d" % gen)
	var effective_phen := phenomenon_id if not phenomenon_id.is_empty() else StringName("phen_%d" % gen)
	last_phenomenon_id = effective_phen
	last_phenomenon_generation = gen
	_active_casts[effective_cast] = effective_phen
	effect_pool.begin_cast()
	_presenter.begin(plan, effective_cast, effective_phen, gen)
	readout_bus.register_phenomenon_context(effective_phen, {"cast_id": String(effective_cast)}, gen)
	_measure_allocations()
	return true


## Register a castless phenomenon (passive aura, terrain cold spring, anomalous climate).
## Requires NO cast_id and leaves cast_active untouched!
func begin_phenomenon(phenomenon_id := StringName(), plan: Spec = null, source_kind := "passive_aura") -> Dictionary:
	if not can_begin_presentation():
		return {}
	if _active_casts.is_empty() and _presenter.active_phenomenon_ids().is_empty():
		runtime_allocations_during_cast = 0
		new_expensive_resources_during_cast = 0
		_allocation_baseline = _allocations()
		_node_baseline = _stage_descendant_count()
	_phenomenon_serial += 1
	var gen := _phenomenon_serial
	var effective_phen := phenomenon_id if not phenomenon_id.is_empty() else StringName("aura_%d" % gen)
	last_phenomenon_id = effective_phen
	last_phenomenon_generation = gen
	_presenter.begin_phenomenon(effective_phen, gen, plan, &"", source_kind)
	readout_bus.register_phenomenon_context(effective_phen, {"source_kind": source_kind}, gen)
	_measure_allocations()
	return {"phenomenon_id": effective_phen, "generation": gen, "source_kind": source_kind}


func retire_phenomenon(phenomenon_id: StringName, generation: int = -1) -> bool:
	for c_key: StringName in _active_casts.keys():
		if _active_casts[c_key] == phenomenon_id:
			_active_casts.erase(c_key)
	readout_bus.retire_phenomenon_context(phenomenon_id)
	return _presenter.retire_phenomenon(phenomenon_id, generation)


## Cancel a visual reservation (scoped to phenomenon_id if supplied, else last started).
func discard_presentation(phenomenon_id := StringName()) -> void:
	var target := phenomenon_id if not phenomenon_id.is_empty() else last_phenomenon_id
	if not target.is_empty() and _presenter.has_phenomenon(target):
		retire_phenomenon(target)
	elif phenomenon_id.is_empty() and not _active_casts.is_empty():
		var c_keys := _active_casts.keys()
		for k in c_keys:
			retire_phenomenon(_active_casts[k])


func push_readout(kind: StringName, payload: Dictionary) -> bool:
	return readout_bus.publish(kind, payload)


func active_field_wind(at: Vector3) -> Vector3:
	return _presenter.field_wind(at) if _warmed else Vector3.ZERO


func readout_presentation() -> Dictionary:
	return _presenter.observations()


func world_entity_binding(world_id: StringName) -> Dictionary:
	return _presenter.world_entity_binding(world_id)


func active_phenomenon_ids() -> Array[StringName]:
	return _presenter.active_phenomenon_ids()


## P0-T07: Structured fault diagnostics distinguishing incompatible carrier/appearance,
## missing required readouts, and unimplemented world capabilities. Never silent!
func validate_atom_dispatch(request: Dictionary) -> Dictionary:
	var atom_id := StringName(String(request.get("atom_id", "")))
	var carrier_kind := StringName(String(request.get("carrier_kind", "")))
	var state_kind := StringName(String(request.get("state_kind", "")))
	var medium_name := String(request.get("medium", ""))
	var world_dep := StringName(String(request.get("world_capability", "")))
	var required: Array = request.get("required_readouts", [])
	var provided: Array = request.get("provided_readouts", [])

	# Fault class 3: World capability not yet implemented (e.g. P2 viscoplastic mud proxy).
	if not world_dep.is_empty() and not IMPLEMENTED_WORLD_CAPABILITIES.has(world_dep):
		return _emit_diagnostic(&"world_capability_unimplemented",
			"WorldLaw capability '%s' required by '%s' is not implemented in current world tier." % [world_dep, atom_id],
			{"atom_id": atom_id, "world_capability": world_dep})

	# Fault class 1: Incompatible carrier / appearance / state kind (e.g. FlowState mud on rigid C16/C34).
	if (atom_id in RIGID_ONLY_ATOMS or carrier_kind == &"body_cluster") \
			and (state_kind in FLOW_STATES or medium_name in ["water", "mud"]):
		return _emit_diagnostic(&"incompatible_carrier_appearance",
			"Incompatible state/appearance: rigid atom/carrier '%s/%s' rejects continuous FlowState '%s/%s'." % [
				atom_id, carrier_kind, state_kind, medium_name],
			{"atom_id": atom_id, "carrier_kind": carrier_kind, "state_kind": state_kind, "medium": medium_name})
	if carrier_kind == &"branch_filament" and medium_name == "mud":
		return _emit_diagnostic(&"incompatible_carrier_appearance",
			"Incompatible carrier/appearance: branch_filament rejects viscoplastic mud medium.",
			{"atom_id": atom_id, "carrier_kind": carrier_kind, "medium": medium_name})

	# Fault class 2: Missing required read-only snapshot (respecting the 91-atom zero-cast_lifecycle rule).
	var missing: Array[StringName] = []
	for req in required:
		var req_name := StringName(String(req))
		if req_name == &"cast_lifecycle" and atom_id not in CAST_LIFECYCLE_ATOMS:
			continue
		if req_name not in provided and readout_bus.latest(req_name).is_empty():
			missing.append(req_name)
	if atom_id in CAST_LIFECYCLE_ATOMS and &"cast_lifecycle" not in provided and readout_bus.latest(&"cast_lifecycle").is_empty():
		if &"cast_lifecycle" not in missing:
			missing.append(&"cast_lifecycle")
	if not missing.is_empty():
		return _emit_diagnostic(&"missing_required_readout",
			"Missing required readout snapshot(s) %s for atom '%s'." % [str(missing), atom_id],
			{"atom_id": atom_id, "missing_readouts": missing})

	return {"ok": true, "code": &"ok"}


func _emit_diagnostic(code: StringName, message: String, detail: Dictionary) -> Dictionary:
	var entry := {
		"ok": false,
		"code": code,
		"message": message,
		"detail": detail,
		"frame": Engine.get_process_frames(),
	}
	entry.make_read_only()
	diagnostics.append(entry)
	push_warning("[SpellStage Diagnostic:%s] %s" % [code, message])
	diagnostic_reported.emit(entry)
	return entry


func _present(kind: StringName, packet: Dictionary) -> void:
	if not _warmed:
		return
	var finished_phen := _presenter.apply(kind, packet)
	_measure_allocations()
	if not finished_phen.is_empty():
		for c_key: StringName in _active_casts.keys():
			if _active_casts[c_key] == finished_phen:
				_active_casts.erase(c_key)
		readout_bus.retire_phenomenon_context(finished_phen)


func advance(dt: float) -> void:
	if not _warmed or not is_finite(dt) or dt < 0.0:
		return
	form_pool.advance(dt)
	effect_pool.advance(dt)
	_presenter.advance(dt)
	if not _active_casts.is_empty() or not _presenter.active_phenomenon_ids().is_empty():
		_measure_allocations()


func _allocations() -> int:
	return form_pool.allocated_slots + effect_pool.allocated_slots + (_audio.allocated_voices if _audio else 0) + IceFloe.bake_count


func _stage_descendant_count() -> int:
	return find_children("*", "Node", true, false).size()


func _measure_allocations() -> void:
	var pool_delta := maxi(0, _allocations() - _allocation_baseline)
	var node_delta := maxi(0, _stage_descendant_count() - _node_baseline)
	runtime_allocations_during_cast = maxi(runtime_allocations_during_cast, pool_delta)
	new_expensive_resources_during_cast = maxi(new_expensive_resources_during_cast, pool_delta + node_delta)


func _exit_tree() -> void:
	_active_casts.clear()
	_presenter.shutdown()
	form_pool.shutdown()
