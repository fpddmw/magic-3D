extends RefCounted
## Studio input only. A click reuses the installed graph with a fresh
## acquisition, never a preselected body, velocity write or virtual joint.
var available := false
var air_only := false
var strength := 1.
var held := false
var _queued := false
var _first := Vector3.ZERO
var _offset := Vector3.ZERO
var _latching := false


func configure(study: JSON) -> void:
	if not study: return
	for node in study.data.nodes:
		for op in node.active:
			if not op.has("motion") and op.get("selection")!="mixture":
				available = false
				return
			available = true
	air_only = available and study.data.scope.values().all(func(s):
		return s.filter.get("media",[])==["air"])


func begin(bench, at: Vector3) -> void:
	if bench.runner.running: bench.runner.request_release()
	_first = at
	_offset = Vector3.ZERO
	_queued = true
	held = true


func move(bench, diff: Vector3) -> void:
	if _queued or _latching:
		_offset += diff
	else:
		bench.focus.global_position += diff


func weaken(bench, change: float) -> void:
	strength = clampf(strength+change,0.,1.)
	if bench.runner.running: bench.power = strength


func release(bench) -> void:
	held = false
	_queued = false
	_latching = false
	bench.runner.request_release()


func tick(bench) -> void:
	if _queued and not bench.runner.running:
		_queued = false
		bench.focus.global_position = _first
		bench.power = strength
		_latching = bench.cast("study")
		if not _latching: held = false
	elif _latching:
		# A drag can arrive in the same display frame as the press.
		# Binding a domain is not yet a sample of its mobile contents.
		if not bench.runner.running:
			held = false
			_latching = false
			return
		if not bench.runner.has_active_interval(): return
		_latching = false
		bench.focus.global_position += _offset
