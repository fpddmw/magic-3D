extends Node3D
## Pre-warmed 16-voice audio pool with per-slot lease_id + lease_generation
## isolation (P0-T04) and phenomenon-keyed S14/LPF ducking arbitration (E14, P0-T02).
const Mixer = preload("res://art_kit/E_director/environment/S14.gd")
const Layout = preload("res://art_kit/E_director/audio/observatory_buses.tres")
const Observatory := "res://assets/audio/observatory/"
const Media := "res://art_kit/B_media/"
const Authored := {
	&"low_rise": Observatory + "foundation.wav",
	&"air_release": Media + "pressure/pressure_release.wav",
	&"bell": Observatory + "filigree.wav",
}
const Samples := {
	&"draw": Observatory + "breath.wav",
	&"launch": Observatory + "release.wav",
	&"impact": Observatory + "stone_contact.wav",
	&"strain": "res://art_kit/A_carriers/H01/oak_strain.wav",
	&"tail": Observatory + "filigree.wav",
}
const ImpactByPalette := {
	&"earth": Media + "rock/audio/rock_impact.wav",
	&"water_ice": Media + "ice/audio/ice_impact.wav",
	&"fire": Media + "thermal/audio/scorch.wav",
}
const MAX_VOICES := 16

signal voice_started(cue: StringName, event: StringName, player: AudioStreamPlayer3D)

class VoiceSlot:
	var lease_id := 0
	var lease_generation := 1
	var owner_phenomenon_id := &""
	var owner_generation := 0
	var active := false
	var player: AudioStreamPlayer3D

	func lease_token() -> Dictionary:
		return {
			"pool": &"audio",
			"lease_id": lease_id,
			"lease_generation": lease_generation,
			"owner_phenomenon_id": owner_phenomenon_id,
			"owner_generation": owner_generation,
		}

static var _quench_filter: AudioEffectLowPassFilter
static var _mix_requests: Dictionary[int, float] = {}


static func clear_static_caches() -> void:
	_quench_filter = null
	_mix_requests.clear()
var allocated_voices := 0
var pool_misses := 0
var dropped_stale_events := 0
var _voices: Array[AudioStreamPlayer3D] = []
var _slots: Array[VoiceSlot] = []
var _streams: Dictionary[String, AudioStreamWAV] = {}
var _stage: WeakRef
var _cursor := 0
var _needs_mix := false
var _quench := 0.0
var _quench_tokens: Dictionary = {}


func _ready() -> void:
	var environment := Mixer.bus_index()
	for slot in [1, 3, 4]:
		var prefix := "bus/%d/" % slot
		var bus: StringName = Layout.get(prefix + "name")
		if AudioServer.get_bus_index(bus) >= 0:
			continue
		var index := AudioServer.bus_count
		AudioServer.add_bus()
		AudioServer.set_bus_name(index, bus)
		var destination: StringName = Layout.get(prefix + "send")
		AudioServer.set_bus_send(index, Mixer.BUS if destination == &"Master" else destination)
		var effect := Layout.get(prefix + "effect/0/effect") as AudioEffect if slot != 4 else null
		if effect:
			AudioServer.add_bus_effect(index, effect)
	if _quench_filter == null:
		_quench_filter = AudioEffectLowPassFilter.new()
		_quench_filter.cutoff_hz = 20000.0
		AudioServer.add_bus_effect(environment, _quench_filter)
	_mix_requests[get_instance_id()] = 0.0
	for table in [Samples, Authored, ImpactByPalette]:
		for path: String in table.values():
			if not _streams.has(path):
				_streams[path] = load(path) as AudioStreamWAV
	for index in MAX_VOICES:
		var voice := AudioStreamPlayer3D.new()
		voice.name = "Voice_%02d" % index
		voice.unit_size = 6.0
		voice.max_distance = 36.0
		add_child(voice)
		var v_slot := VoiceSlot.new()
		v_slot.lease_id = index
		v_slot.lease_generation = 1
		v_slot.player = voice
		voice.finished.connect(_on_voice_finished.bind(v_slot))
		_voices.append(voice)
		_slots.append(v_slot)
		allocated_voices += 1


func bind_stage(stage: Node) -> void:
	_unbind_stage()
	_stage = weakref(stage)
	stage.audio_cue.connect(_on_cue)
	stage.authored_audio.connect(_on_authored)


func _unbind_stage() -> void:
	var stage = _stage.get_ref() if _stage else null
	_stage = null
	if not is_instance_valid(stage):
		return
	stage.audio_cue.disconnect(_on_cue)
	stage.authored_audio.disconnect(_on_authored)


func _on_cue(cue: StringName, family: StringName, at: Vector3) -> void:
	var sample: String = Samples.get(cue, "")
	if cue == &"impact":
		sample = ImpactByPalette.get(family, sample)
	_play_leased(cue, cue, sample, at, &"", 0)


func _on_authored(cue: StringName, event: StringName, at: Vector3) -> void:
	var sample: String = Authored.get(event, Samples.get(cue, Samples[&"tail"]))
	_play_leased(cue, event, sample, at, &"", 0)


func play_leased_cue(cue: StringName, event: StringName, family: StringName, at: Vector3,
		owner_phenomenon_id := &"", owner_generation := 0) -> Dictionary:
	var sample: String = Authored.get(event, "") if not event.is_empty() and event != cue else ""
	if sample.is_empty():
		sample = Samples.get(cue, Samples[&"tail"])
		if cue == &"impact":
			sample = ImpactByPalette.get(family, sample)
	return _play_leased(cue, event if not event.is_empty() else cue, sample, at,
		owner_phenomenon_id, owner_generation)


func _play_leased(cue: StringName, event: StringName, path: String, at: Vector3,
		owner_phenomenon_id: StringName, owner_generation: int) -> Dictionary:
	var stream: AudioStreamWAV = _streams.get(path)
	if not stream or not at.is_finite() or _slots.is_empty():
		return {}
	var chosen: VoiceSlot = null
	for index in _slots.size():
		var candidate := _slots[(_cursor + index) % _slots.size()]
		if not candidate.active and candidate.player.stream == null:
			chosen = candidate
			break
	if chosen == null:
		pool_misses += 1
		chosen = _slots[_cursor]
		_release_slot(chosen)
	_cursor = (chosen.lease_id + 1) % _slots.size()
	chosen.active = true
	chosen.owner_phenomenon_id = owner_phenomenon_id
	chosen.owner_generation = owner_generation
	var voice := chosen.player
	voice.stream = stream
	voice.pitch_scale = 1.0
	voice.global_position = at
	voice.volume_db = -10.0 if cue in [&"draw", &"tail"] else -6.0
	voice.bus = &"Foundation" if event == &"low_rise" else (&"Preparation" if cue in [&"draw", &"windup"] else &"Vault")
	voice.play()
	_needs_mix = true
	voice_started.emit(cue, event, voice)
	return chosen.lease_token()


func validate_voice_lease(token: Dictionary) -> VoiceSlot:
	var id := int(token.get("lease_id", -1))
	var gen := int(token.get("lease_generation", -1))
	if id < 0 or id >= _slots.size():
		dropped_stale_events += 1
		return null
	var slot := _slots[id]
	if not slot.active or slot.lease_generation != gen:
		dropped_stale_events += 1
		return null
	return slot


func modulate_voice_lease(token: Dictionary, volume_db: float, pitch_scale := 1.0) -> bool:
	var slot := validate_voice_lease(token)
	if slot == null or not is_finite(volume_db) or not is_finite(pitch_scale) or pitch_scale <= 0.0:
		return false
	slot.player.volume_db = volume_db
	slot.player.pitch_scale = pitch_scale
	return true


func stop_voice_lease(token: Dictionary) -> bool:
	var slot := validate_voice_lease(token)
	if slot == null:
		return false
	_release_slot(slot)
	return true


func retire_phenomenon_voices(phenomenon_id: StringName, generation: int = -1) -> void:
	if phenomenon_id.is_empty():
		return
	release_quench_token(phenomenon_id, generation)


func _on_voice_finished(slot: VoiceSlot) -> void:
	_release_slot(slot)


func _release_slot(slot: VoiceSlot) -> void:
	if slot == null:
		return
	var was_active := slot.active or (is_instance_valid(slot.player) and slot.player.stream != null)
	if is_instance_valid(slot.player) and slot.player.stream:
		slot.player.stop()
		slot.player.stream = null
	slot.active = false
	slot.owner_phenomenon_id = &""
	slot.owner_generation = 0
	if was_active:
		slot.lease_generation += 1


func clear() -> void:
	for slot in _slots:
		_release_slot(slot)
	_quench_tokens.clear()


## Phenomenon-keyed E14 / S14 low-pass & ducking token arbitration.
func acquire_quench_token(phenomenon_id: StringName, quench_amount: float,
		generation: int = 0, silence_attenuation_db: float = 0.0) -> bool:
	if phenomenon_id.is_empty() or not is_finite(quench_amount) or not is_finite(silence_attenuation_db):
		return false
	if _quench_tokens.has(phenomenon_id):
		var prev_gen := int(_quench_tokens[phenomenon_id].get("generation", 0))
		if generation > 0 and prev_gen > generation:
			return false
	_quench_tokens[phenomenon_id] = {
		"phenomenon_id": phenomenon_id,
		"generation": generation,
		"quench": clampf(quench_amount, 0.0, 1.0),
		"silence_db": minf(0.0, silence_attenuation_db),
	}
	return true


func release_quench_token(phenomenon_id: StringName, generation: int = -1) -> bool:
	if not _quench_tokens.has(phenomenon_id):
		return false
	if generation >= 0 and int(_quench_tokens[phenomenon_id].get("generation", 0)) != generation:
		return false
	_quench_tokens.erase(phenomenon_id)
	return true


func arbitrated_quench_target() -> float:
	var deepest := 0.0
	for entry: Dictionary in _quench_tokens.values():
		deepest = maxf(deepest, float(entry.quench))
	return deepest


func advance_tokens(dt: float) -> void:
	var target := arbitrated_quench_target()
	var silence_extra_db := 0.0
	for entry: Dictionary in _quench_tokens.values():
		silence_extra_db = minf(silence_extra_db, float(entry.silence_db))
	var value := move_toward(_quench, clampf(target, 0.0, 1.0), dt * 4.0)
	if is_equal_approx(_quench, value) and is_zero_approx(silence_extra_db):
		return
	_quench = value
	_mix_requests[get_instance_id()] = value
	Mixer.set_duck(get_instance_id(), minf(-18.0 * value, silence_extra_db))
	_sync_filter()


func advance_quench(target: float, dt: float) -> void:
	var value := move_toward(_quench, clampf(target, 0.0, 1.0), dt * 4.0)
	if is_equal_approx(_quench, value):
		return
	_quench = value
	_mix_requests[get_instance_id()] = value
	Mixer.set_duck(get_instance_id(), -18.0 * value)
	_sync_filter()


static func _sync_filter() -> void:
	var deepest := 0.0
	for value in _mix_requests.values():
		deepest = maxf(deepest, value)
	if _quench_filter:
		_quench_filter.cutoff_hz = 20000.0 * pow(480.0 / 20000.0, deepest)


static func cutoff_hz() -> float:
	return _quench_filter.cutoff_hz if _quench_filter else 20000.0


static func drain_stopped_playback() -> void:
	var mix_s := AudioServer.get_time_since_last_mix() + AudioServer.get_time_to_next_mix()
	OS.delay_msec(clampi(ceili(mix_s * 3000.0), 48, 180))


func _exit_tree() -> void:
	_unbind_stage()
	clear()
	_voices.clear()
	_slots.clear()
	_streams.clear()
	_mix_requests.erase(get_instance_id())
	Mixer.set_duck(get_instance_id(), 0.0)
	if _mix_requests.is_empty() and _quench_filter:
		var bus := Mixer.bus_index()
		for index in AudioServer.get_bus_effect_count(bus):
			if AudioServer.get_bus_effect(bus, index) == _quench_filter:
				AudioServer.remove_bus_effect(bus, index)
				break
		_quench_filter = null
	else:
		_sync_filter()
	if _needs_mix:
		_needs_mix = false
		drain_stopped_playback()
