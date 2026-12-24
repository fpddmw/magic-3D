extends Node3D
## Readout-only spell stage hosting pooled standalone atomic carriers and phase fields.
## Single consumer per SpellReadoutBus kind; zero cross-atom prescribed bundles.

const Spec = preload("res://art_kit/stage/spell_presentation_spec.gd")
const Bus = preload("res://art_kit/stage/spell_readout_bus.gd")
const FormPool = preload("res://art_kit/A_carriers/form_carrier_pool.gd")
const EffectPool = preload("res://art_kit/D_events/lifecycle_effect_pool.gd")
const Presenter = preload("res://art_kit/stage/spell_readout_presenter.gd")
const Audio = preload("res://art_kit/stage/spell_audio_player.gd")
const Media = preload("res://art_kit/B_media/medium_material_library.gd")
const IceKit = preload("res://art_kit/C_dynamics/ice_kit_mesh_library_v2.gd")
const CompressedCore = preload("res://art_kit/A_carriers/atoms_v0_4/compressed_matter_core/compressed_matter_core.gd")
const FracturePresenter = preload("res://art_kit/C_dynamics/medium_fracture_presenter.gd")
const CanalAtomScript = preload("res://art_kit/A_carriers/ice/canal_phase_field_atom.gd")
const TerrainAtomScript = preload("res://art_kit/A_carriers/ice/terrain_phase_overlay_atom.gd")

static var _live_stages := 0


static func live_stage_count() -> int:
	return _live_stages


func _init() -> void:
	_live_stages += 1
	Media.acquire_cache_owner()
	Bus.acquire_cache_owner()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_live_stages = maxi(0, _live_stages - 1)
		if _live_stages == 0:
			Audio.clear_static_caches()
			IceKit.clear_cache()
			CompressedCore.clear_static_caches()
			if FracturePresenter.live_presenter_count() == 0:
				FracturePresenter.clear_static_caches()
		Media.release_cache_owner()
		Bus.release_cache_owner()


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
signal presentation_bound(plan: Spec, cast_id: StringName, phenomenon: StringName, generation: int)
var last_phenomenon_id: StringName = &""
var last_phenomenon_generation := 0

var terrain_overlay: TerrainPhaseOverlayAtom
var canal_fields: Dictionary = {}

var _presenter := Presenter.new()
var _consumers: Dictionary = {}
var _audio: Audio
var _warmed := false
var _scene_atoms_only := false
var _allocation_baseline := 0
var _node_baseline := 0
var _phenomenon_serial := 0
var _active_casts: Dictionary = {}

var cast_active: bool:
	get: return not _active_casts.is_empty()

var light_scale: float:
	get: return _presenter.light_scale
	set(value): _presenter.light_scale = maxf(0.0, value)


func _ready() -> void:
	for kind: StringName in Bus.KINDS:
		register_consumer(kind, _presenter)
	readout_bus.published.connect(_present)


func register_consumer(kind: StringName, owner: Object) -> bool:
	if kind.is_empty() or not is_instance_valid(owner):
		return false
	var previous := registered_consumer(kind)
	if previous == owner:
		return true
	if is_instance_valid(previous):
		push_error("SpellStage duplicate readout consumer for '%s'" % kind)
		return false
	_consumers[kind] = weakref(owner)
	return true


func registered_consumer(kind: StringName) -> Object:
	var binding: WeakRef = _consumers.get(kind)
	return binding.get_ref() if binding else null


func registered_consumers() -> Dictionary:
	var live := {}
	for kind: StringName in _consumers:
		var consumer := registered_consumer(kind)
		if is_instance_valid(consumer):
			live[kind] = consumer
	live.make_read_only()
	return live


func configure_surface_bounds(rects: Array[Vector4], floor_y := 0.0) -> void:
	if not is_instance_valid(terrain_overlay):
		terrain_overlay = TerrainAtomScript.new()
		terrain_overlay.name = "TerrainPhaseOverlayAtom"
		add_child(terrain_overlay)
	terrain_overlay.configure_bounds(rects, floor_y)
	_presenter.set_terrain_overlay(terrain_overlay)
	if _warmed and _active_casts.is_empty():
		_node_baseline = _stage_descendant_count()


func ensure_canal_field(world_id: String, origin_xz: Vector2, size_xz: Vector2, waterline_y := 0.0) -> CanalPhaseFieldAtom:
	if canal_fields.has(world_id) and is_instance_valid(canal_fields[world_id]):
		return canal_fields[world_id] as CanalPhaseFieldAtom
	var atom := CanalAtomScript.new()
	atom.name = "CanalPhaseField_%s" % world_id.validate_node_name()
	add_child(atom)
	atom.configure_pool(world_id, origin_xz, size_xz, waterline_y)
	canal_fields[world_id] = atom
	_presenter.register_canal_field(world_id, atom)
	if _warmed and _active_casts.is_empty():
		_node_baseline = _stage_descendant_count()
	return atom


func canal_surface(world_id: StringName = &"") -> MeshInstance3D:
	var key := String(world_id)
	if not key.is_empty() and canal_fields.has(key) and is_instance_valid(canal_fields[key]):
		return (canal_fields[key] as CanalPhaseFieldAtom).surface
	for atom: CanalPhaseFieldAtom in canal_fields.values():
		if is_instance_valid(atom) and is_instance_valid(atom.surface):
			return atom.surface
	return null


func surface_phase_field() -> Node3D:
	return terrain_overlay if is_instance_valid(terrain_overlay) else null


## A studio with its own readout atoms only needs cast ownership, anchors
## and retirement. A normal stage still preallocates all carrier pools.
func warmup_pools(scene_atoms_only := false) -> void:
	if _warmed or not is_inside_tree():
		return
	_scene_atoms_only = scene_atoms_only
	var camera := get_viewport().get_camera_3d()
	if not _scene_atoms_only:
		Media.warmup_solid_pairs()
		form_pool.warmup(self, camera)
		effect_pool.warmup(self, form_pool.units)
		if not is_instance_valid(terrain_overlay):
			terrain_overlay = TerrainAtomScript.new()
			terrain_overlay.name = "TerrainPhaseOverlayAtom"
			add_child(terrain_overlay)
		_presenter.set_terrain_overlay(terrain_overlay)
		_audio = Audio.new()
		_audio.name = "SpellAudio"
		add_child(_audio)
		_audio.bind_stage(self)
	_presenter.set_stage(self)
	_presenter.warmup(self, form_pool, effect_pool, _audio, camera, not _scene_atoms_only)
	if not _scene_atoms_only:
		_presenter.prepare_media()
	_warmed = true
	_allocation_baseline = _allocations()
	_node_baseline = _stage_descendant_count()


func can_begin_presentation() -> bool:
	return _warmed and is_inside_tree()


func bind_environment(lights: Node3D, lens: Node3D) -> void:
	_presenter.bind_environment(lights, lens)


func _supports(plan: Spec) -> bool:
	return not _scene_atoms_only or not plan or (plan.carrier_forms.is_empty() and not plan.has_field_focus)


func begin_presentation(plan: Spec, cast_id := StringName(), phenomenon_id := StringName()) -> bool:
	if not can_begin_presentation() or not plan or not plan.valid() or not _supports(plan):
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


func begin_phenomenon(phenomenon_id := StringName(), plan: Spec = null, source_kind := "passive_aura") -> Dictionary:
	if not can_begin_presentation() or not _supports(plan):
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


func validate_atom_dispatch(request: Dictionary) -> Dictionary:
	var atom_id := StringName(String(request.get("atom_id", "")))
	var carrier_kind := StringName(String(request.get("carrier_kind", "")))
	var state_kind := StringName(String(request.get("state_kind", "")))
	var medium_name := String(request.get("medium", ""))
	var world_dep := StringName(String(request.get("world_capability", "")))
	var required: Array = request.get("required_readouts", [])
	var provided: Array = request.get("provided_readouts", [])
	if not world_dep.is_empty() and not IMPLEMENTED_WORLD_CAPABILITIES.has(world_dep):
		return _emit_diagnostic(&"world_capability_unimplemented",
			"WorldLaw capability '%s' required by '%s' is not implemented in current world tier." % [world_dep, atom_id],
			{"atom_id": atom_id, "world_capability": world_dep})
	if (atom_id in RIGID_ONLY_ATOMS or carrier_kind == &"body_cluster") \
			and (state_kind in FLOW_STATES or medium_name in ["water", "mud"]):
		return _emit_diagnostic(&"incompatible_carrier_appearance",
			"Incompatible state/appearance: rigid atom/carrier '%s/%s' rejects continuous FlowState '%s/%s'." % [
				atom_id, carrier_kind, state_kind, medium_name],
			{"atom_id": atom_id, "carrier_kind": carrier_kind, "state_kind": state_kind, "medium": medium_name})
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
	diagnostic_reported.emit(entry)
	return entry


func _present(kind: StringName, packet: Dictionary) -> void:
	if not _warmed:
		return
	var consumer := registered_consumer(kind)
	if not is_instance_valid(consumer):
		return
	if _scene_atoms_only and consumer == _presenter and kind not in [&"anchor_pose", &"cast_lifecycle"]:
		return
	var finished_phen: StringName = consumer.apply(kind, packet)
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
	for atom: CanalPhaseFieldAtom in canal_fields.values():
		if is_instance_valid(atom):
			atom.advance(dt, _presenter.field_wind(atom.surface.global_position if is_instance_valid(atom.surface) else Vector3.ZERO))
	if not _active_casts.is_empty() or not _presenter.active_phenomenon_ids().is_empty():
		_measure_allocations()


func _allocations() -> int:
	return form_pool.allocated_slots + effect_pool.allocated_slots + (_audio.allocated_voices if _audio else 0)


func _stage_descendant_count() -> int:
	return find_children("*", "Node", true, false).size()


func _measure_allocations() -> void:
	var pool_delta := maxi(0, _allocations() - _allocation_baseline)
	var node_delta := maxi(0, _stage_descendant_count() - _node_baseline)
	runtime_allocations_during_cast = maxi(runtime_allocations_during_cast, pool_delta)
	new_expensive_resources_during_cast = maxi(new_expensive_resources_during_cast, pool_delta + node_delta)


func _exit_tree() -> void:
	_active_casts.clear()
	_consumers.clear()
	canal_fields.clear()
	_presenter.shutdown()
	form_pool.shutdown()
