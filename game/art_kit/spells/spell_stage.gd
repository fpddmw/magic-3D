extends Node3D
## Readout-only spell stage. The world can advance independently of this tree.
const Spec = preload("spell_presentation_spec.gd")
const Bus = preload("spell_readout_bus.gd")
const FormPool = preload("form_carrier_pool.gd")
const EffectPool = preload("lifecycle_effect_pool.gd")
const Presenter = preload("spell_readout_presenter.gd")
const Audio = preload("spell_audio_player.gd")
const IceFloe = preload("res://art_kit/families/F11_ice_pillar/ice_floe.gd")

signal audio_cue(cue: StringName, family: StringName, position: Vector3)
signal authored_audio(cue: StringName, event: StringName, position: Vector3)

var readout_bus := Bus.new()
var cast_active := false
var runtime_allocations_during_cast := 0
var form_pool := FormPool.new()
var effect_pool := EffectPool.new()
var _presenter := Presenter.new()
var _audio: Audio
var _warmed := false
var _allocation_baseline := 0
var light_scale: float:
	get: return _presenter.light_scale
	set(value): _presenter.light_scale = maxf(0.0, value)


func _ready() -> void:
	readout_bus.published.connect(_present)


## Call after the gameplay camera exists and before accepting any casts.
func warmup_pools() -> void:
	if _warmed or not is_inside_tree():
		return
	if cast_active:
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


func can_begin_presentation() -> bool:
	return _warmed and not cast_active and is_inside_tree()


func bind_environment(lights: Node3D, lens: Node3D) -> void:
	_presenter.bind_environment(lights, lens)


func begin_presentation(plan: Spec, cast_id := StringName()) -> bool:
	if not can_begin_presentation() or not plan or not plan.valid():
		return false
	runtime_allocations_during_cast = 0
	_allocation_baseline = _allocations()
	readout_bus.clear()
	effect_pool.begin_cast()
	_presenter.begin(plan, cast_id)
	cast_active = true
	return true


## Cancel the visual reservation if the runtime refuses a cast.
func discard_presentation() -> void:
	if cast_active:
		_presenter.retire()
		cast_active = false


func push_readout(kind: StringName, payload: Dictionary) -> bool:
	return readout_bus.publish(kind, payload)


func active_field_wind(at: Vector3) -> Vector3:
	return _presenter.field_wind(at) if cast_active else Vector3.ZERO


func readout_presentation() -> Dictionary:
	return _presenter.observations()


func _present(kind: StringName, packet: Dictionary) -> void:
	if not cast_active:
		return
	var complete := _presenter.apply(kind, packet)
	_measure_allocations()
	if complete:
		discard_presentation()


func advance(dt: float) -> void:
	if not _warmed or not is_finite(dt) or dt < 0.0:
		return
	form_pool.advance(dt)
	effect_pool.advance(dt)
	_presenter.advance(dt)
	if cast_active:
		_measure_allocations()


func _allocations() -> int:
	return form_pool.allocated_slots + effect_pool.allocated_slots + _audio.allocated_voices + IceFloe.bake_count


func _measure_allocations() -> void:
	runtime_allocations_during_cast = maxi(runtime_allocations_during_cast, _allocations() - _allocation_baseline)


func _exit_tree() -> void:
	discard_presentation()
	_presenter.shutdown()
	form_pool.shutdown()
