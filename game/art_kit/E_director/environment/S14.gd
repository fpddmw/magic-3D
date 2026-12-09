extends RefCounted

const BUS := &"Environment"
static var requests := {}
static var baseline_db := 0.

static func bus_index() -> int:
	var index := AudioServer.get_bus_index(BUS)
	if index < 0:
		AudioServer.add_bus()
		index = AudioServer.bus_count - 1
		AudioServer.set_bus_name(index, BUS)
	return index

# Concurrent emitters share the deepest duck. The final release restores the mix.
static func set_duck(owner_id: int, db: float) -> void:
	var index := bus_index()
	if requests.is_empty():
		baseline_db = AudioServer.get_bus_volume_db(index)
	if db < -.001:
		requests[owner_id] = db
	else:
		requests.erase(owner_id)
	var attenuation := 0.
	for value in requests.values():
		attenuation = minf(attenuation, value)
	AudioServer.set_bus_volume_db(index, baseline_db + attenuation)
