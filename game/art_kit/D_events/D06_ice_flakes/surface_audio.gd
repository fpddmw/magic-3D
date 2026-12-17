extends Node3D
## A small independent voice pool. One contact can produce one dry
## transient. Only advancing interfaces can accumulate a growing tone.
signal struck(stream: AudioStream, site: Vector3, decibels: float, pitch: float)
const Contacts = preload("surface_contacts.gd")
@export var subject := ""
@export var formation: Array[AudioStream]
@export var split: AudioStream
@export var knock: AudioStream
@export_range(2,16) var polyphony := 6
var contact := Contacts.new()
var _voices: Array[AudioStreamPlayer3D] = []
var _held := false
var _muted := false
var _next := 0
var _notes := 0
var _credit := 0.
var _hit := -10.
var _cut := -10.
var _tone := -10.


func _exit_tree() -> void:
	reset_source()


func reset_source() -> void:
	contact = Contacts.new()
	_silence()


func _silence() -> void:
	for voice in _voices:
		voice.stop()
		voice.stream = null
	_next = 0
	_notes = 0
	_credit = 0.
	_hit = -10.
	_cut = -10.
	_tone = -10.


func listen(muted: bool, held: bool) -> void:
	if _muted==muted and _held==held: return
	_muted = muted
	_held = held
	for voice in _voices:
		if muted: voice.stop()
		else: voice.stream_paused = held


func _play(stream: AudioStream, at: Vector3, db: float, pitch: float) -> void:
	if _muted or not stream: return
	struck.emit(stream,at,db,pitch)
	if _held: return
	if _voices.size()<=_next:
		var node := AudioStreamPlayer3D.new()
		node.unit_size = 4.
		node.max_db = 0.
		add_child(node)
		_voices.append(node)
	var v := _voices[_next]
	_next = (_next+1)%polyphony
	v.stop()
	v.stream = stream
	v.global_position = at
	v.volume_db = db
	v.pitch_scale = pitch
	v.play()


func read_phase(kind: StringName, packet: Dictionary) -> void:
	if not contact.accept(kind,packet,subject): return
	if contact.new_source: _silence()
	if contact.material!="water": return
	var now: float = contact.time
	if not contact.cuts.is_empty() and now-_cut>.16:
		var magnitude := 1.-exp(-contact.cuts.size()*.12)
		_play(split,contact.position(contact.cuts[0]),-8.+6.*magnitude,1.18-.33*magnitude)
		_cut = now
	if contact.attack>8. and now-_hit>.23:
		var shock: float = contact.shock()
		_play(knock,contact.impulses[contact.strike].position,-15.+11.*shock,1.22-.48*shock)
		_hit = now
	if contact.peak<0 or formation.is_empty():
		_credit = 0.
		return
	var level: float = contact.intensity()
	_credit += level*contact.dt
	if _credit<.24 and (now-_tone<.56 or level<.22): return
	var stream := formation[_notes%formation.size()]
	_play(stream,contact.position(contact.peak),-17.+7.*level,.92+.17*level)
	_tone = now
	_credit = 0.
	_notes += 1

