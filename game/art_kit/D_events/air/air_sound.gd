extends Node3D
## Three periodic noise spectra. No attack or envelope in the recordings.
## Level and pitch come from a completed volume, including ambient forcing.
var _quiet := true
var _paused := false
var _seen := false


func _ready() -> void:
	top_level = true


func listen(quiet: bool, held: bool) -> void:
	if quiet==_quiet and held==_paused: return
	_quiet = quiet
	_paused = held
	for voice: AudioStreamPlayer3D in get_children():
		if quiet: voice.stop()
		voice.stream_paused = held


func _voice(player: AudioStreamPlayer3D, level: float, pitch: float, dt: float) -> void:
	var gain := lerpf(player.volume_linear,level,1.-exp(-dt*(74. if level>player.volume_linear else 16.)))
	if gain<.0004:
		if player.playing: player.stop()
		player.volume_db = -80.
		return
	player.volume_linear = gain
	player.pitch_scale = lerpf(player.pitch_scale,pitch,1.-exp(-dt*12.))
	if not player.playing: player.play()


func observe(state: Dictionary, dt: float) -> void:
	if _quiet or _paused: return
	var w := 1.-exp(-sqrt(maxf(0.,state.kinetic_j-1.25))*.048)
	var hiss := 1.-exp(-sqrt(maxf(0.,state.gradient_j_m2-12.))*.014)
	var thump := 1.-exp(-sqrt(state.compression_j)*.28)
	if _seen: global_position = global_position.lerp(state.centre,1.-exp(-dt*10.))
	else: global_position = state.centre
	_seen = true
	_voice($Draft,w*.52,.59+.42*w,dt)
	_voice($Rush,hiss*.36,.69+.57*hiss,dt)
	_voice($Compression,thump,.84+.38*thump,dt)


func _exit_tree() -> void:
	for voice: AudioStreamPlayer3D in get_children(): voice.stop()
