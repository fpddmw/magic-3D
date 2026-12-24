extends Node3D
## Work at actual contact sites drives the sustained voice. A hard landing
## has a separate transient. Silent supports never consume a looping player.
signal struck(stream: AudioStream, site: Vector3, decibels: float, pitch: float)
const Wear = preload("wear.gd")
@export var subject := ""
@export var sliding: Dictionary
@export var striking: Dictionary
@export_range(1,12) var polyphony := 4
var _voices: Array[AudioStreamPlayer3D] = []
var _slide := {}
var _next := 0
var _muted := false
var _held := false
var _revision := -1
var _generation := -1
var _time := 0.
var _last := {}
var _structural := {}
var _sample := -1
var _epoch := -1


func _player() -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.unit_size = 4.
	player.max_db = 0.
	add_child(player)
	return player


func _exit_tree() -> void:
	_silence()


func _silence() -> void:
	for player in _voices:
		player.stop()
		player.stream = null
	for channel in _slide.values():
		channel.gain = 0.
		channel.player.stop()
		channel.player.stream = null
	_last.clear()
	_next = 0


func reset_source() -> void:
	_silence()
	_structural.clear()
	_revision = -1
	_generation = -1
	_time = 0.


func listen(muted: bool, held: bool) -> void:
	if _muted==muted and _held==held: return
	_muted = muted
	_held = held
	if muted: _silence()
	# Leave a completed impact to decay. Only sustained friction
	# needs a live contact when playback resumes.
	for channel in _slide.values(): channel.player.stream_paused = held


func read_surface(kind: StringName, packet: Dictionary) -> void:
	if subject and packet.get("world_id","")!=subject: return
	# A contact already reported as a structural blow belongs to the
	# solid resonance voice. Its tangential loss remains audible here.
	if kind==&"phase_fraction" and packet.has("moving_phase"):
		var state: Dictionary = packet.moving_phase
		if not state.has("resolved"): return
		_epoch = packet.world_generation
		_sample = state.revision
		_structural.clear()
		for hit: Dictionary in state.resolved.impacts:
			_structural[hit.position] = state.substance
		return
	if kind!=&"surface_motion" or packet.world_generation<_generation: return
	if _generation!=packet.world_generation:
		_silence()
		_time = 0.
		_revision = -1
		_generation = packet.world_generation
	if packet.revision<=_revision: return
	_revision = packet.revision
	_time += packet.dt_s
	if _muted or _held: return
	var totals := {}
	for hit: Dictionary in packet.sites:
		var mat: String = hit.material
		if not sliding.has(mat) and not striking.has(mat): continue
		var rub := Wear.rubbing(hit)
		var attack := Wear.crushing(hit)
		if _epoch==_generation and _sample==_revision and _structural.get(hit.at)==mat: attack = 0.
		if rub<=0. and attack<=0.: continue
		if not totals.has(mat):
			totals[mat] = {"rub":0.,"sum":Vector3.ZERO,"speed":0.,"impact":0.,"peak":0.,"site":Vector3.ZERO}
		var s: Dictionary = totals[mat]
		s.rub += rub
		s.sum += hit.at*rub
		s.speed += hit.slip.length()*rub
		s.impact += attack
		if attack>s.peak:
			s.peak = attack
			s.site = hit.at
	for mat in totals:
		var s: Dictionary = totals[mat]
		if s.impact>3. and striking.has(mat) and _time-_last.get(mat,-1.)>.123:
			_last[mat] = _time
			var level := 1.-exp(-sqrt(s.impact)*.065)
			if _next==_voices.size(): _voices.append(_player())
			var v := _voices[_next]
			_next = (_next+1)%polyphony
			v.stop()
			v.stream = striking[mat]
			v.global_position = s.site
			v.volume_db = -22.+17.*level
			v.pitch_scale = 1.16-.48*level
			struck.emit(v.stream,s.site,v.volume_db,v.pitch_scale)
			v.play()
		if s.rub>0. and sliding.has(mat) and not _slide.has(mat):
			_slide[mat] = {"player":_player(),"gain":0.}
	for mat in _slide:
		var channel: Dictionary = _slide[mat]
		var player: AudioStreamPlayer3D = channel.player
		var u: Dictionary = totals.get(mat,{})
		var work: float = u.get("rub",0.)
		var target := .48*(1.-exp(-.027*sqrt(work/packet.dt_s)))
		var rate := 37. if target>channel.gain else 25.
		channel.gain = lerpf(channel.gain,target,1.-exp(-rate*packet.dt_s))
		if channel.gain<.005:
			player.stop()
			continue
		if work>0.:
			player.global_position = u.sum/work
			player.pitch_scale = clampf(.72+.13*u.speed/work,.72,1.36)
		player.volume_db = linear_to_db(channel.gain)
		if not player.playing and work>0.:
			player.stream = sliding[mat]
			player.play()
