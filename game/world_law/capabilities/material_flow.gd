extends RefCounted
## Ledger lots are the only mass inventory. Ice and surface films earmark shares
## of a holder's inventory; neither is available to a liquid outlet.
const Ledger = preload("res://world_law/world_ledger.gd")
const Registry = preload("res://world_law/capabilities/medium_physics_registry.gd")
const MG_PER_KG := 1_000_000
const DEFAULT_FILM_MG := 1000

var ledger: Ledger
var receipts: ChannelReceipt.TickQueue
var _serial := 0


func _init(book: Ledger, queue := ChannelReceipt.TickQueue.new()) -> void:
	ledger = book
	receipts = queue


## Water cells keep their existing storage contract. Other materials never
## enter the water outlet, rain, wet-film or legacy pool accounting paths.
static func cell(holder: Ledger.WorldRecord) -> Dictionary:
	if not holder: return {}
	return holder.components.get("material_cell", holder.components.get("water_cell", {}))


static func solids(holder: Ledger.WorldRecord) -> Dictionary:
	var storage := cell(holder)
	return storage.get("solid_lots", storage.get("ice_lots", {}))


func mobile_mg(holder: Ledger.WorldRecord, lot: String) -> int:
	var storage := cell(holder)
	if storage.is_empty(): return 0
	if ledger.lot_origin(lot).get("medium_profile") != storage.get("substance","water"): return 0
	return maxi(0, int(holder.content.lot.get(lot,0)) - int(solids(holder).get(lot,0)) - int(film_lots(holder).get(lot,0)))


func liquid_mg(holder: Ledger.WorldRecord, lot: String) -> int:
	return mobile_mg(holder,lot) if holder and holder.components.has("water_cell") else 0


static func film_lots(holder: Ledger.WorldRecord) -> Dictionary:
	return holder.components.get("surface", {}).get("layers", {}).get("water", {}).get("lot", {})


static func wet_mass_mg(holder: Ledger.WorldRecord) -> int:
	return holder.components.get("surface", {}).get("wet_mass_mg", 0)


static func frost_mass_mg(holder: Ledger.WorldRecord) -> int:
	return holder.components.get("surface", {}).get("frost_mass_mg", 0)


static func liquid_film_mg(holder: Ledger.WorldRecord) -> int:
	# Attached rime has its own lots. Only glaze belongs to the wet film.
	var rime := int(holder.components.get("surface",{}).get("host_frost_mass_mg",0))
	return maxi(0,wet_mass_mg(holder)-maxi(0,frost_mass_mg(holder)-rime))


static func loose_earth_mg(holder: Ledger.WorldRecord) -> int:
	return holder.components.get("surface", {}).get("loose_earth_mg", 0)


static func mud_mass_mg(holder: Ledger.WorldRecord) -> int:
	return holder.components.get("surface", {}).get("mud_mass_mg", 0)


static func total_mg(lots: Dictionary) -> int:
	var total := 0
	for mg: int in lots.values():
		total += mg
	return total


## The bulk profile may change when the last liquid share drains away
## or when fresh water enters a previously all-ice cell.
func refresh_profile(holder: Ledger.WorldRecord) -> void:
	var storage := cell(holder)
	if storage.is_empty(): return
	var pair := Registry.pair(storage.get("substance","water"))
	if pair.is_empty(): return
	holder.components.medium_profile = pair.liquid_profile
	if not solids(holder).is_empty():
		for lot: String in holder.content.lot:
			if mobile_mg(holder, lot) > 0: return
		holder.components.medium_profile = pair.solid_profile


func advance(record: Ledger.WorldRecord) -> Dictionary:
	if not record or ledger.world(record.world_id) != record or not record.components.has("water_cell"):
		return {}
	var cell: Dictionary = record.components.water_cell
	var support: Ledger.RelationRecord = cell.get("support")
	if support:
		if ledger.relation(support.relation_id) != support:
			cell.erase("support")
		elif support.capacity_micro > 0 and support.supplied and not support.suppressed:
			return {}
	var tick := Engine.get_physics_frames()
	if cell.outlets.is_empty() or cell.get("last_flow_tick", -1) == tick:
		return {}
	cell.last_flow_tick = tick
	var available := 0
	for lot: String in record.content.lot:
		available += liquid_mg(record, lot)
	var moved_mg := 0
	var direction := Vector3.ZERO
	for edge: Dictionary in cell.outlets:
		if available <= 0:
			break
		var moved := _drain_edge(record, edge, mini(available, edge.rate))
		if moved > 0:
			var other := ledger.world(edge.to)
			var offset: Vector3 = other.engine_binding.to_global(edge.end) - record.engine_binding.to_global(edge.start)
			direction += offset.slide(Vector3.UP).normalized() * float(moved)
			moved_mg += moved
			available -= moved
	return {"moved_mg": moved_mg, "direction": direction}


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


## Contact of one open liquid domain. Refuse a partial or mixed transfer
## before moving anything: the caller has already apportioned every mg.
func deposit_film(source_id: String, target_id: String, lot: String, mg: int, at: Vector3) -> bool:
	var source := ledger.world(source_id)
	var target := ledger.world(target_id)
	if not ledger.is_alive(source_id) or not ledger.is_alive(target_id) or source == target \
			or not at.is_finite() or mg <= 0 or not is_instance_valid(target.engine_binding) \
			or not target.engine_binding is Node3D or liquid_mg(source, lot) < mg \
			or int(target.components.get("surface", {}).get("film_capacity_mg", 0)) - wet_mass_mg(target) < mg:
		return false
	for other: String in source.content.lot:
		if other != lot and liquid_mg(source, other) > 0: return false
	return _transfer_liquid(source, target, mg, true, {"position": at, "normal": Vector3.UP}) == mg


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
			adjust_film(target, moved, 1, ledger, locality.position)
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


static func adjust_film(holder: Ledger.WorldRecord, shares: Dictionary, sign_of_delta: int,
		_book: Ledger = null, _at := Vector3.INF, _radius := INF, _boiled := false) -> void:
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


## Configure loose earth stock on a terrain/surface record. Clean flagstones have 0 mg earth.
static func configure_surface_earth(holder: Ledger.WorldRecord, loose_mg: int, area_m2: float = 1.0) -> bool:
	if not holder or loose_mg < 0 or not is_finite(area_m2) or area_m2 <= 0.0:
		return false
	var surface: Dictionary = holder.components.get_or_add("surface", {})
	surface.loose_earth_mg = loose_mg
	surface.mud_mass_mg = int(surface.get("mud_mass_mg", 0))
	surface.area_m2 = area_m2
	return true


## Source-agnostic rain/water-on-surface mud conversion (in_situ_transform).
## Strictly capped by both available loose earth m_earth and available water m_water:
## clean flagstone (m_earth == 0) produces 0 mg mud and 0 m mud thickness under any deluge.
func settle_surface_mud_transform(water_source_id: String, surface_id: String, offered_water_mg: int,
		operation := "") -> Dictionary:
	var source := ledger.world(water_source_id)
	var target := ledger.world(surface_id)
	if not source or not target or offered_water_mg <= 0:
		return {"mud_delta_mg": 0, "mud_mass_mg": mud_mass_mg(target) if target else 0,
			"mud_thickness_m": 0.0, "wet_delta_mg": 0, "earth_remaining_mg": loose_earth_mg(target) if target else 0}
	var surface: Dictionary = target.components.get_or_add("surface", {})
	var area := maxf(1.0e-4, float(surface.get("area_m2", 1.0)))
	if not surface.has("film_capacity_mg"):
		set_film_capacity(target, roundi(0.002 * area * 998.0 * MG_PER_KG))
	var locality := {"region_key": surface_id, "position": target.engine_binding.global_position if is_instance_valid(target.engine_binding) else Vector3.ZERO}
	var wet_added := _transfer_liquid(source, target, offered_water_mg, true, locality)
	var avail_earth := loose_earth_mg(target)
	var avail_water := liquid_film_mg(target)
	# 1:1 earth-to-water mass pairing cap; if m_earth == 0, mud_earth_used == 0 strictly.
	var mud_pair_mg := mini(avail_earth, avail_water)
	var mud_delta := 0
	if mud_pair_mg > 0:
		surface.loose_earth_mg = avail_earth - mud_pair_mg
		mud_delta = mud_pair_mg * 2
		surface.mud_mass_mg = int(surface.get("mud_mass_mg", 0)) + mud_delta
		var mud_density_mg_m3 := 1_650.0 * MG_PER_KG
		surface.mud_thickness_m = float(surface.mud_mass_mg) / (mud_density_mg_m3 * area)
		publish(water_source_id, surface_id, "surface_mud_transform", "material", locality,
			{"operation": operation, "provenance_mode": "in_situ_transform"},
			{"mud_delta_mg": mud_delta, "mud_mass_mg": surface.mud_mass_mg,
				"mud_thickness_m": surface.mud_thickness_m, "earth_remaining_mg": surface.loose_earth_mg})
	else:
		surface.mud_thickness_m = float(surface.get("mud_mass_mg", 0)) / (1_650.0 * MG_PER_KG * area)
	return {"mud_delta_mg": mud_delta, "mud_mass_mg": int(surface.get("mud_mass_mg", 0)),
		"mud_thickness_m": float(surface.get("mud_thickness_m", 0.0)), "wet_delta_mg": wet_added,
		"earth_remaining_mg": int(surface.get("loose_earth_mg", 0))}


func publish(source: String, receiver: String, capability: String, channel: String,
		locality: Dictionary, facts: Dictionary, changes: Dictionary, account := "") -> void:
	_serial += 1
	var receipt := ChannelReceipt.committed("%s/%d/%d" % [capability, get_instance_id(), _serial],
		source, receiver, capability, channel, locality, facts, changes)
	if not account.is_empty():
		receipt.account_refs.append(account)
	receipts.enqueue(receipt)
