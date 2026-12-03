extends Node3D
## All voices, streams and bus effects are prepared before any readout is accepted.
const Mixer = preload("res://art_kit/environment/S14.gd")
const Layout = preload("res://art_kit/audio/observatory_buses.tres")
const Observatory := "res://assets/audio/observatory/"
const Media := "res://art_kit/media/"
const Authored := {
	&"low_rise": Observatory + "foundation.wav",
	&"air_release": Media + "pressure/pressure_release.wav",
	&"bell": Observatory + "filigree.wav",
}
const Samples := {
	&"draw": Observatory + "breath.wav",
	&"launch": Observatory + "release.wav",
	&"impact": Observatory + "stone_contact.wav",
	&"tail": Observatory + "filigree.wav",
}
const ImpactByPalette := {
	&"earth": Media + "rock/audio/rock_impact.wav",
	&"water_ice": Media + "ice/audio/ice_impact.wav",
	&"fire": Media + "thermal/audio/scorch.wav",
}
const MAX_VOICES := 16

signal voice_started(cue: StringName, event: StringName, player: AudioStreamPlayer3D)

static var _quench_filter: AudioEffectLowPassFilter
static var _mix_requests: Dictionary[int, float] = {}
var allocated_voices := 0
var _voices: Array[AudioStreamPlayer3D] = []
var _streams: Dictionary[String, AudioStreamWAV] = {}
var _stage: WeakRef
var _cursor := 0
var _needs_mix := false
var _quench := 0.0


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
		voice.finished.connect(_release_voice.bind(voice))
		_voices.append(voice)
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
	_play(cue, cue, sample, at)


func _on_authored(cue: StringName, event: StringName, at: Vector3) -> void:
	var sample: String = Authored.get(event, Samples.get(cue, Samples[&"tail"]))
	_play(cue, event, sample, at)


func _play(cue: StringName, event: StringName, path: String, at: Vector3) -> void:
	var stream: AudioStreamWAV = _streams.get(path)
	if not stream or not at.is_finite() or _voices.is_empty():
		return
	var voice := _voices[_cursor]
	for index in _voices.size():
		var candidate := _voices[(_cursor + index) % _voices.size()]
		if candidate.stream == null:
			voice = candidate
			break
	_cursor = (_voices.find(voice) + 1) % _voices.size()
	_release_voice(voice)
	voice.stream = stream
	voice.global_position = at
	voice.volume_db = -10.0 if cue in [&"draw", &"tail"] else -6.0
	voice.bus = &"Foundation" if event == &"low_rise" else (&"Preparation" if cue in [&"draw", &"windup"] else &"Vault")
	voice.play()
	_needs_mix = true
	voice_started.emit(cue, event, voice)


func _release_voice(voice: AudioStreamPlayer3D) -> void:
	if voice.stream:
		voice.stop()
		voice.stream = null


func clear() -> void:
	for voice in _voices:
		if is_instance_valid(voice):
			_release_voice(voice)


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
