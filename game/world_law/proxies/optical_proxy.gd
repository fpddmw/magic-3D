extends "res://world_law/proxies/front_form.gd"
## A moving finite optical sheet. Only observers perform visibility queries.
var _world
var _source := ""
var _queue: ChannelReceipt.TickQueue
var transmission: float
var light_level: float
var _sample := 0
var _active := false


func configure(arena, law: Dictionary, max_distance: float) -> void:
	configure_world(arena.world, law, max_distance)


func configure_world(world: Node3D, law: Dictionary, max_distance: float) -> void:
	super.configure(world, law, max_distance)
	_world = world
	transmission = clampf(law.get("transmission", _world.units.get("transmission", .25)), 0., 1.)
	light_level = maxf(0., law.get("light_level", 0.))


func begin(process_id: String, receipts: ChannelReceipt.TickQueue) -> bool:
	if process_id.is_empty() or not _source.is_empty() or _world.optical.has(process_id):
		return false
	_active = true
	_source = process_id
	_queue = receipts
	_publish()
	return true


func _publish() -> void:
	_world.optical[_source] = {"center": pose.origin, "normal": heading, "radius": half_width,
		"transmission": transmission, "light_level": light_level}
	_queue.enqueue(ChannelReceipt.committed("%s/sample/%d" % [_source, _sample], _source,
		_source, "optical_attenuation", "optical",
		{"region_key": "sheet", "position": pose.origin, "normal": heading},
		{"radius_m": half_width}, {"transmission": transmission, "light_level": light_level}))
	_sample += 1


func advance_optical(dt: float) -> String:
	if not _active:
		return "completed"
	var length := minf(speed * maxf(dt, 0.), limit - distance)
	distance += length
	pose.origin += heading * length
	if length > 0.:
		_publish()
	return "completed" if distance >= limit - .00001 else ""


func advance_flight(cast, dt: float) -> String:
	if _source.is_empty():
		if not begin("cast/%d/%s/optical" % [cast.serial, cast.trial.binding.flight], cast.channel_receipts):
			return "capability_gap"
	return advance_optical(dt)


func release() -> void:
	if not _active:
		return
	_active = false
	if _world.optical.erase(_source):
		_queue.enqueue(ChannelReceipt.committed(_source + "/end", _source, _source,
			"optical_attenuation", "optical", {"region_key": "sheet", "position": pose.origin, "normal": heading},
			{}, {"layer_removed": true}))
