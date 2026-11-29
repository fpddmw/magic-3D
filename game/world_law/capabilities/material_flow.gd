extends RefCounted
## Ledger lots are the only mass inventory. Ice and surface films earmark shares
## of a holder's inventory; neither is available to a liquid outlet.
const Ledger = preload("res://world_law/world_ledger.gd")
const MG_PER_KG := 1_000_000
const DEFAULT_FILM_MG := 1000

var ledger: Ledger
var receipts: ChannelReceipt.TickQueue
var _serial := 0


func _init(book: Ledger, queue := ChannelReceipt.TickQueue.new()) -> void:
	ledger = book
	receipts = queue


func liquid_mg(holder: Ledger.WorldRecord, lot: String) -> int:
	if not holder or not holder.components.has("water_cell"):
		return 0
	if ledger.lot_origin(lot).get("medium_profile") != "water":
		return 0
	var frozen: int = holder.components.water_cell.ice_lots.get(lot, 0)
	var film: int = film_lots(holder).get(lot, 0)
	return maxi(0, int(holder.content.lot.get(lot, 0)) - frozen - film)


static func film_lots(holder: Ledger.WorldRecord) -> Dictionary:
	return holder.components.get("surface", {}).get("layers", {}).get("water", {}).get("lot", {})


static func wet_mass_mg(holder: Ledger.WorldRecord) -> int:
	return holder.components.get("surface", {}).get("wet_mass_mg", 0)


static func total_mg(lots: Dictionary) -> int:
	var total := 0
	for mg: int in lots.values():
		total += mg
	return total


## The bulk profile may change when the last liquid share drains away
## or when fresh water enters a previously all-ice cell.
func refresh_profile(holder: Ledger.WorldRecord) -> void:
	if not holder.components.has("water_cell"):
		return
	holder.components.medium_profile = "water"
	if not holder.components.water_cell.ice_lots.is_empty():
		for lot: String in holder.content.lot:
			if liquid_mg(holder, lot) > 0:
				return
		holder.components.medium_profile = "ice"


func advance(record: Ledger.WorldRecord) -> void:
	if not record or ledger.world(record.world_id) != record or not record.components.has("water_cell"):
		return
	var cell: Dictionary = record.components.water_cell
	var support: Ledger.RelationRecord = cell.get("support")
	if support:
		if ledger.relation(support.relation_id) != support:
			cell.erase("support")
		elif support.capacity_micro > 0 and support.supplied and not support.suppressed:
			return
	var tick := Engine.get_physics_frames()
	if cell.outlets.is_empty() or cell.get("last_flow_tick", -1) == tick:
		return
	cell.last_flow_tick = tick
	var available := 0
	for lot: String in record.content.lot:
		available += liquid_mg(record, lot)
	for edge: Dictionary in cell.outlets:
		if available <= 0:
			break
		available -= _drain_edge(record, edge, mini(available, edge.rate))


func _drain_edge(record: Ledger.WorldRecord, edge: Dictionary, budget: int) -> int:
	var dest := ledger.world(edge.to)
	if not dest or not is_instance_valid(dest.engine_binding) or not dest.engine_binding.is_inside_tree():
		return 0
	var body := record.engine_binding as PhysicsBody3D
	if not is_instance_valid(body) or not body.is_inside_tree() or dest.engine_binding.get_world_3d() != body.get_world_3d():
		return 0
	var start := body.to_global(edge.start)
	var end := dest.engine_binding.to_global(edge.end)
	if end.y >= start.y:
		return 0
	var ray := PhysicsRayQueryParameters3D.create(start, end)
	ray.exclude = [body.get_rid()]
	ray.hit_from_inside = true
	var hit := body.get_world_3d().direct_space_state.intersect_ray(ray)
	var locality := {"region_key": record.world_id, "outlet_to": edge.to, "position": end}
	var wet := 0
	if not hit.is_empty():
		var id := ChannelReceipt.body_id(hit.collider)
		var surface := ledger.world(id)
		if not surface:
			surface = ledger.create_world(id, "world", hit.collider)
		if not surface:
			return 0
		locality.position = hit.position
		locality.normal = hit.normal
		if not surface.components.get("surface", {}).has("film_capacity_mg"):
			set_film_capacity(surface, DEFAULT_FILM_MG)
		wet = _transfer_liquid(record, surface, budget, true, locality)
		if id != edge.bed:
			return wet
	return wet + _transfer_liquid(record, dest, budget - wet, false, locality)


## Called only after the outlet ray resolves flow or contact. A saturated contact never resumes
## flow through the blocker. Unaccepted liquid stays in the upstream cell.
func _transfer_liquid(source: Ledger.WorldRecord, target: Ledger.WorldRecord, limit_mg: int,
		as_film: bool, locality: Dictionary) -> int:
	if not source or not target or source == target or limit_mg <= 0:
		return 0
	if ledger.world(source.world_id) != source or ledger.world(target.world_id) != target:
		return 0
	var free_mg: int
	if as_film:
		var surface: Dictionary = target.components.get("surface", {})
		free_mg = int(surface.get("film_capacity_mg", 0)) - wet_mass_mg(target)
	elif target.components.has("water_cell"):
		free_mg = int(target.components.water_cell.capacity_mg) - total_mg(target.content.lot)
	var budget := mini(limit_mg, free_mg)
	if budget <= 0:
		return 0
	var moved := {}
	var amount := 0
	for lot: String in source.content.lot:
		var mg := mini(budget - amount, liquid_mg(source, lot))
		if mg > 0 and ledger.split_lot(source.world_id, target.world_id, lot, mg):
			moved[lot] = mg
			amount += mg
		if amount >= budget:
			break
	if amount > 0:
		var changes := {"lot": moved, "transferred_mg": amount}
		if as_film:
			adjust_film(target, moved, 1)
			target.components.surface.layers.water.contact_local = target.engine_binding.to_local(locality.position)
			changes.wet_delta_mg = amount
		refresh_profile(source)
		refresh_profile(target)
		publish(source.world_id, target.world_id, "material_flow", "material",
			locality, {"surface_contact": as_film}, changes)
	return amount


## A wettable surface can also have unrelated layers (soot, etc.).
static func set_film_capacity(holder: Ledger.WorldRecord, capacity_mg: int) -> bool:
	if not holder or capacity_mg < wet_mass_mg(holder):
		return false
	var surface: Dictionary = holder.components.get_or_add("surface", {})
	surface.film_capacity_mg = capacity_mg
	return true


static func adjust_film(holder: Ledger.WorldRecord, shares: Dictionary, sign_of_delta: int) -> void:
	var surface: Dictionary = holder.components.surface
	var layers: Dictionary = surface.get_or_add("layers", {})
	var film: Dictionary = layers.get_or_add("water", {"lot": {}})
	for lot: String in shares:
		var mg: int = film.lot.get(lot, 0) + sign_of_delta * int(shares[lot])
		if mg == 0:
			film.lot.erase(lot)
		else:
			film.lot[lot] = mg
	surface.wet_mass_mg = total_mg(film.lot)
	film.amount_kg = float(surface.wet_mass_mg) / MG_PER_KG


func publish(source: String, receiver: String, capability: String, channel: String,
		locality: Dictionary, facts: Dictionary, changes: Dictionary, account := "") -> void:
	_serial += 1
	var receipt := ChannelReceipt.committed("%s/%d/%d" % [capability, get_instance_id(), _serial],
		source, receiver, capability, channel, locality, facts, changes)
	if not account.is_empty():
		receipt.account_refs.append(account)
	receipts.enqueue(receipt)
