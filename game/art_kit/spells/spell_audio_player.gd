extends Node3D
## Spatial spell cues use the shared S14 mix and the Observatory room buses.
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
	"earth": Media + "rock/audio/rock_impact.wav",
	"water_ice": Media + "ice/audio/ice_impact.wav",
	"fire": Media + "thermal/audio/scorch.wav",
}
const MAX_VOICES := 16

signal voice_started(cue: StringName, event: StringName, player: AudioStreamPlayer3D)

var _voices: Array[AudioStreamPlayer3D] = []
var _stage: WeakRef
var _needs_mix := false


func _ready() -> void:
	Mixer.bus_index()
	# Merge only missing buses. Keep unrelated scenes' mix and active S14 effects.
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


func bind_stage(stage: Node) -> void:
	_unbind_stage()
	_stage = weakref(stage)
	stage.routes_front_voice = true
	stage.audio_cue.connect(_on_cue)
	stage.authored_audio.connect(_on_authored)
	stage.front_launched.connect(_on_front)
	stage.tree_exiting.connect(_on_stage_exiting)


func _unbind_stage() -> void:
	var stage = _stage.get_ref() if _stage else null
	_stage = null
	if not is_instance_valid(stage):
		return
	stage.routes_front_voice = false
	stage.audio_cue.disconnect(_on_cue)
	stage.authored_audio.disconnect(_on_authored)
	stage.front_launched.disconnect(_on_front)
	stage.tree_exiting.disconnect(_on_stage_exiting)


func _on_stage_exiting() -> void:
	_unbind_stage()
	_shutdown()


func _on_cue(cue: StringName, _family: StringName, at: Vector3) -> void:
	var stage = _stage.get_ref()
	var event := StringName(stage.track.audio.get(String(cue), ""))
	if Authored.has(event):
		return
	var sample: String = Samples[cue]
	if cue == &"impact":
		sample = ImpactByPalette.get(stage.spec.palette, sample)
	_play(cue, cue, sample, at)


func _on_authored(cue: StringName, event: StringName, at: Vector3) -> void:
	if Authored.has(event):
		_play(cue, event, Authored[event], at)
	elif not Samples.has(cue):
		_play(cue, event, Samples[&"draw"] if cue == &"windup_start" else Samples[&"tail"], at)


func _on_front(pose: Transform3D, _heading: Vector3) -> void:
	var stage = _stage.get_ref()
	if StringName(stage.track.audio.get("commit_release", "")) != &"air_release":
		_play(&"launch", &"launch", Samples[&"launch"], pose.origin)


func _play(cue: StringName, event: StringName, path: String, at: Vector3) -> void:
	var stream := load(path) as AudioStreamWAV
	if not stream or not at.is_finite():
		return
	_voices = _voices.filter(is_instance_valid)
	if _voices.size() >= MAX_VOICES:
		_release_voice(_voices[0])
	var voice := AudioStreamPlayer3D.new()
	voice.stream = stream
	voice.unit_size = 6.0
	voice.max_distance = 36.0
	voice.volume_db = -10.0 if cue in [&"draw", &"tail"] else -6.0
	if event == &"low_rise":
		voice.bus = &"Foundation"
	elif cue in [&"draw", &"windup_start"]:
		voice.bus = &"Preparation"
	else:
		voice.bus = &"Vault"
	add_child(voice)
	voice.global_position = at
	_voices.append(voice)
	voice.finished.connect(_release_voice.bind(voice), CONNECT_ONE_SHOT)
	voice.play()
	_needs_mix = true
	voice_started.emit(cue, event, voice)


func _release_voice(voice: AudioStreamPlayer3D) -> void:
	_voices.erase(voice)
	voice.stop()
	voice.stream = null
	if not voice.is_queued_for_deletion():
		voice.queue_free()


func clear() -> void:
	for voice in _voices.duplicate():
		if is_instance_valid(voice):
			_release_voice(voice)
	_voices.clear()


func _shutdown() -> void:
	clear()
	if _needs_mix:
		_needs_mix = false
		drain_stopped_playback()


static func drain_stopped_playback() -> void:
	# Godot 4.5 removes stopped streams after a fade on the mixer thread.
	# SceneTree.quit() may reach teardown without another frame to mix it.
	var mix_s := AudioServer.get_time_since_last_mix() + AudioServer.get_time_to_next_mix()
	OS.delay_msec(clampi(ceili(mix_s * 3000.0), 48, 180))


func _exit_tree() -> void:
	_unbind_stage()
	_shutdown()
