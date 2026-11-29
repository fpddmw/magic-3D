extends "res://world_law/proxies/front_form.gd"
## The formed handle already owns the borrowed lot. Launch at its existing pose.
const Solid = preload("res://world_law/proxies/rigid_proxy.gd")
var body: Solid
var _record
var _grant
var _last_position: Vector3
var launch_Ns := 0.

func accepts(stock, binding: Dictionary) -> bool:
	if not stock is Solid or not stock.record or stock.control_grant:
		return false
	if stock.record.geometry.get("template") != binding.get("chunk_template"):
		return false
	var lots: Dictionary = stock.record.content.lot
	return not lots.is_empty() and lots.keys().all(func(id):
		return stock.ledger.lot_origin(id).medium_profile == binding.get("medium_profile"))


func launch_flight(cast) -> void:
	var handle: String = cast.trial.binding.solid_handle
	body = cast.bodies.get(handle) as Solid
	if not body or not body.control_grant:
		return
	_record = body.record
	_grant = body.control_grant
	body.receipts = cast.channel_receipts
	body.add_collision_exception_with(cast.arena.player)
	body.freeze = false
	pose = body.global_transform
	_last_position = pose.origin
	launch_Ns = minf(cast.impulse, body.mass * speed)
	body.apply_central_impulse(heading * launch_Ns)
	cast.impulse -= launch_Ns

func advance_flight(_cast, _dt: float) -> String:
	if not _record:
		return "capability_gap"
	if not is_instance_valid(body) or not _record.engine_binding:
		return "partitioned"
	pose = body.global_transform
	distance += pose.origin.distance_to(_last_position)
	_last_position = pose.origin
	return "completed" if distance >= limit else ""

func release() -> void:
	if _grant and is_instance_valid(body) and body.control_grant == _grant:
		body.release_control(_grant)
		body.set_meta("control", "world")
	_grant = null
