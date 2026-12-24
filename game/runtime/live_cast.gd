extends RefCounted
## One equipped, already admitted graph. The host owns the physical loci and
## calls step once from inside its ordinary world advance. No implicit repeat.
const Runner = preload("res://world_law/dag_process_runner.gd")
const Graph = preload("res://world_law/runner_ops/admitted_graph.gd")
const Adapter = preload("res://art_kit/stage/dsl_spell_adapter.gd")
var runner := Runner.new()
var graph: Dictionary
var reason := ""
var opening := {}
var deliveries := {}
var _session: Runner.MotionOperations.RegionScope
var _pending := false
var _close := false
var _held := false
var _key := ""
var _serial := 0


func equip(parent: Node, key: String, admitted: Dictionary, scope: Runner.MotionOperations.RegionScope) -> bool:
	var checked := Graph.new()
	if not key or runner.get_parent() or not checked.decode(admitted.duplicate(true)) or not checked.fluid:
		return false
	_key = key
	graph = admitted
	_session = scope
	parent.add_child(runner)
	runner.set_physics_process(false)
	return true


## Keys refer to declared ports. Omitting a port always closes it. Latch
## exhaustion until a fresh press, even when there is still money available.
func read(values: Dictionary) -> bool:
	for key in values:
		if not graph.ports.has(key) or not is_finite(values[key]) or values[key]<0. or values[key]>1.:
			stop()
			reason = "invalid_live_input"
			return false
	opening = values
	var active: bool = values.values().any(func(gain): return gain>0.)
	if active and not _held:
		reason = ""
		_pending = true
	elif _held and not active: stop()
	_held = active
	return true


func stop() -> void:
	_pending = false
	_held = false
	opening = {}
	deliveries.clear()
	if runner.running: _close = true


func step(flow, stage, actor: String, payer: String, dt: float) -> void:
	if _close:
		_close = false
		runner.request_release()
	# A release and a fresh press can arrive in one frame. Drain the
	# release here, then acquire on the next tick, never advance twice.
	if _pending and not runner.running:
		_pending = false
		runner.reset()
		_serial += 1
		var bindings := {"ledger":flow.ledger,"receipt_queue":flow.receipts,
			"regional_scope":_session,"cast_id":"%s/%d"%[_key,_serial]}
		if not Adapter.cast_admitted(runner,stage,graph,bindings,actor,payer):
			reason = runner.error if runner.error else "not_admitted"
			return
	if not runner.running: return
	for port in graph.ports:
		if not runner.set_flow_input(port,opening.get(port,0.) if not _pending else 0.):
			reason = "invalid_live_input"
			runner.cancel(reason)
			return
	runner.advance(dt)
	deliveries.clear()
	for port in opening:
		var status := runner.delivery_status(port)
		if status: deliveries[port] = status
	if not runner.running and not _pending and _held:
		reason = runner.failure_reason()
		if not reason: reason = "ended"
