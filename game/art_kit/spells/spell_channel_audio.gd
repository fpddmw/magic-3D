extends Node
## One Environment filter shared by live channels and their short release tails.
const Mixer = preload("res://art_kit/environment/S14.gd")
const OPEN_HZ := 20000.0
const CLOSED_HZ := 480.0
const MAX_DUCK_DB := -18.0

static var _requests: Dictionary[int, float]
static var _filter: AudioEffectLowPassFilter

var _quench := 0.0


func apply_quench(value: float) -> void:
	_quench = clampf(value, 0.0, 1.0)
	_requests[get_instance_id()] = _quench
	Mixer.set_duck(get_instance_id(), MAX_DUCK_DB * _quench)
	_sync_filter()


func retire() -> void:
	if _quench <= 0.0:
		queue_free()
		return
	var tail := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tail.tween_method(apply_quench, _quench, 0.0, .32)
	tail.tween_callback(queue_free)


static func cutoff_hz() -> float:
	return _filter.cutoff_hz if _filter else OPEN_HZ


static func _sync_filter() -> void:
	var bus := Mixer.bus_index()
	if _requests.is_empty():
		if _filter:
			for index in AudioServer.get_bus_effect_count(bus):
				if AudioServer.get_bus_effect(bus, index) == _filter:
					AudioServer.remove_bus_effect(bus, index)
					break
			_filter = null
		return
	if not _filter:
		_filter = AudioEffectLowPassFilter.new()
		AudioServer.add_bus_effect(bus, _filter)
	var deepest := 0.0
	for request in _requests.values(): deepest = maxf(deepest, request)
	_filter.cutoff_hz = OPEN_HZ * pow(CLOSED_HZ / OPEN_HZ, deepest)


func _exit_tree() -> void:
	_requests.erase(get_instance_id())
	Mixer.set_duck(get_instance_id(), 0.0)
	_sync_filter()
