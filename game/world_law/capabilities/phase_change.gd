extends RefCounted
## In-place equilibrium phase changes, priced per mg. Issuance provenance in
## the ledger never changes. Only the selected share in the cell changes state.
const Pool = preload("res://world_law/proxies/water_pool_proxy.gd")
const Flow = preload("res://world_law/capabilities/material_flow.gd")
const Thermal = preload("res://world_law/capabilities/thermal_exchange.gd")
const FUSION_UJ_PER_MG := 334_000
const MELTING_K := 273.15


static func freeze(cell: Pool, lot: String, mg: int, sink_id: String, operation: String, diagnostic: Dictionary = {}) -> String:
	return _convert(cell, lot, mg, sink_id, operation, true, diagnostic)


static func melt(cell: Pool, lot: String, mg: int, source_id: String, operation: String, diagnostic: Dictionary = {}) -> String:
	return _convert(cell, lot, mg, source_id, operation, false, diagnostic)


static func _convert(cell: Pool, lot: String, mg: int, account_id: String, operation: String,
		freezing: bool, diagnostic: Dictionary) -> String:
	diagnostic.clear()
	if mg <= 0:
		return "invalid_request"
	if not is_instance_valid(cell) or not cell.record:
		diagnostic.reason = "missing_water_cell"
		return "missing_source"
	var holder := cell.record
	var frozen: Dictionary = holder.components.water_cell.ice_lots
	var ice_mg: int = frozen.get(lot, 0)
	var account := cell.flow.ledger.account(account_id)
	if account and account.unit == "thermal_J" and not account.transaction(operation).is_empty():
		return "already_settled"
	var held_mg: int = holder.content.lot.get(lot, 0)
	if ice_mg > held_mg - int(Flow.film_lots(holder).get(lot, 0)):
		return "missing_source"
	var available := cell.flow.liquid_mg(holder, lot) if freezing else ice_mg
	if available < mg:
		diagnostic.reason = "insufficient_liquid_lot" if freezing else "insufficient_ice_lot"
		return "missing_source"
	if not account or account.unit != "thermal_J":
		diagnostic.reason = "missing_heat_sink" if freezing else "missing_heat_source"
		return "missing_source"
	@warning_ignore("integer_division")
	if mg > account.available_micro / FUSION_UJ_PER_MG:
		return "capacity_exceeded"
	var latent := mg * FUSION_UJ_PER_MG
	var sensible := 0
	# An uninstrumented cell models water at the melting point. When coupled
	# to a finite thermal region, first bring that region to the phase boundary.
	var thermal: Dictionary = holder.components.get("thermal", {})
	if not thermal.is_empty():
		var equilibrium_energy: float = MELTING_K * thermal.heat_capacity_J_per_K * 1_000_000.
		if equilibrium_energy >= float(Thermal.MAX_MICRO_J):
			return "capacity_exceeded"
		var at_melting := roundi(equilibrium_energy)
		var to_boundary := at_melting - int(thermal.sensible_micro_J)
		sensible = mini(0, to_boundary) if freezing else maxi(0, to_boundary)
	if absi(sensible) > account.available_micro - latent:
		return "capacity_exceeded"
	var cost := latent + absi(sensible)
	var status := Thermal.budget_status(account, operation, cost)
	if status != "committed":
		return status
	if not account.spend(operation, "thermal_J", cost):
		return "capacity_exceeded"

	var ice_delta := mg if freezing else -mg
	if ice_mg + ice_delta == 0:
		frozen.erase(lot)
	else:
		frozen[lot] = ice_mg + ice_delta
	if sensible != 0:
		Thermal.add_sensible(thermal, sensible)
	cell.refresh_ice()
	cell.flow.publish(account_id, holder.world_id, "phase_change", "thermal", {"region_key": holder.world_id},
		{"operation": operation, "lot": lot, "mass_mg": mg},
		{"medium_profile": "ice" if freezing else "water", "ice_delta_mg": ice_delta,
			"sensible_micro_J": sensible, "latent_micro_J": -latent if freezing else latent}, account_id)
	return "committed"
