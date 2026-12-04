extends RefCounted
## In-place equilibrium phase changes, priced per mg. Issuance provenance in
## the ledger never changes. Only the selected share in the cell or wet surface changes state.
const Pool = preload("res://world_law/proxies/water_pool_proxy.gd")
const Ledger = preload("res://world_law/world_ledger.gd")
const Flow = preload("res://world_law/capabilities/material_flow.gd")
const Thermal = preload("res://world_law/capabilities/thermal_exchange.gd")
const FUSION_UJ_PER_MG := 334_000
const MELTING_K := 273.15


static func freeze(cell: Pool, lot: String, mg: int, sink_id: String, operation: String, diagnostic: Dictionary = {}) -> String:
	return _convert(cell, lot, mg, sink_id, operation, true, diagnostic)


static func melt(cell: Pool, lot: String, mg: int, source_id: String, operation: String, diagnostic: Dictionary = {}) -> String:
	return _convert(cell, lot, mg, source_id, operation, false, diagnostic)


## Source-agnostic thermal flux settlement for both WaterPoolProxy (2D subgrid h_ice(x,z))
## and wet/dry solid surfaces (e.g. 2mm wet stone film vs 0mm dry flagstone).
## Negative signed_micro_J extracts heat (freezes); positive supplies heat (melts).
static func apply_thermal_flux(flow: Flow, target_id: String, account_id: String, operation: String,
		signed_micro_J: int, locus_world := Vector3.INF, radius_m := INF,
		readout_bus: Object = null, readout_meta: Dictionary = {}, diagnostic: Dictionary = {}) -> Dictionary:
	diagnostic.clear()
	if not flow or signed_micro_J == 0 or operation.is_empty():
		return {"status": "invalid_request", "delta_ice_mg": 0, "spent_micro_J": 0}
	var holder := flow.ledger.world(target_id)
	if not holder:
		diagnostic.reason = "missing_world_record"
		return {"status": "missing_source", "delta_ice_mg": 0, "spent_micro_J": 0}
	if is_instance_valid(holder.engine_binding) and holder.engine_binding is Pool:
		var pool := holder.engine_binding as Pool
		var res := pool.apply_cooling_flux(-signed_micro_J, account_id, operation, locus_world, radius_m, diagnostic) \
			if signed_micro_J < 0 else pool.apply_warming_flux(signed_micro_J, account_id, operation, locus_world, radius_m, diagnostic)
		var delta_mg: int = int(res.get("frozen_delta_mg", 0)) if signed_micro_J < 0 else -int(res.get("melted_delta_mg", 0))
		if (delta_mg != 0 or pool.total_ice_mg() > 0) and is_instance_valid(readout_bus) and readout_bus.has_method("publish"):
			var snap := pool.phase_field_snapshot()
			snap.merge(readout_meta, true)
			_freeze_readout(snap)
			readout_bus.publish(&"phase_fraction", snap)
		res.delta_ice_mg = delta_mg
		return res

	# Surface film / dry flagstone path (in_situ_transform strictly capped at surface wet_mass_mg).
	var account := flow.ledger.account(account_id)
	if not account or account.unit != "thermal_J":
		diagnostic.reason = "missing_thermal_account"
		return {"status": "missing_source", "delta_ice_mg": 0, "spent_micro_J": 0}
	if not account.transaction(operation).is_empty():
		return {"status": "already_settled", "delta_ice_mg": 0, "spent_micro_J": 0}
	var surface: Dictionary = holder.components.get_or_add("surface", {})
	var area := maxf(1.0e-4, float(surface.get("area_m2", 1.0)))
	var wet_total := Flow.wet_mass_mg(holder)
	var frost_cur := Flow.frost_mass_mg(holder)
	var liq_film := maxi(0, wet_total - frost_cur)
	var budget := mini(absi(signed_micro_J), account.available_micro)
	@warning_ignore("integer_division")
	var max_mg := budget / FUSION_UJ_PER_MG
	if max_mg <= 0:
		return {"status": "insufficient_flux_for_mg", "delta_ice_mg": 0, "spent_micro_J": 0}

	var delta_frost := 0
	if signed_micro_J < 0:
		delta_frost = mini(liq_film, max_mg)
	else:
		delta_frost = -mini(frost_cur, max_mg)

	var new_frost := frost_cur + delta_frost
	var h_frost := float(new_frost) / (Pool.ICE_DENSITY_MG_M3 * area)
	var pos := holder.engine_binding.global_position if is_instance_valid(holder.engine_binding) else (locus_world if locus_world.is_finite() else Vector3.ZERO)

	if delta_frost == 0:
		surface.frost_thickness_m = h_frost
		if is_instance_valid(readout_bus) and readout_bus.has_method("publish"):
			var capped_pkt := {
				"world_id": target_id,
				"world_generation": flow.ledger.current_world_generation(target_id),
				"fraction": 1.0 if wet_total > 0 and new_frost >= wet_total else 0.0,
				"bed": pos,
				"footprint": Vector3(sqrt(area), maxf(0.0001, h_frost), sqrt(area)),
				"waterline_y": pos.y + h_frost,
				"max_h_ice_m": h_frost,
				"mean_h_ice_m": h_frost,
				"capped_cells": 1 if wet_total > 0 else 0,
			}
			capped_pkt.merge(readout_meta, true)
			_freeze_readout(capped_pkt)
			readout_bus.publish(&"phase_fraction", capped_pkt)
			var dep_pkt := {
				"world_id": target_id,
				"medium": "ice" if new_frost > 0 else "frost",
				"thickness_m": h_frost,
				"mass_mg": new_frost,
				"remaining_stock_mg": maxi(0, wet_total - new_frost),
				"area_m2": area,
			}
			dep_pkt.merge(readout_meta, true)
			_freeze_readout(dep_pkt)
			readout_bus.publish(&"surface_deposit", dep_pkt)
		return {
			"status": "stock_capped" if wet_total > 0 else "dry_surface_frost_only",
			"delta_ice_mg": 0,
			"frost_mass_mg": new_frost,
			"frost_thickness_m": h_frost,
			"spent_micro_J": 0,
		}

	var cost_uJ := absi(delta_frost) * FUSION_UJ_PER_MG
	if not account.spend(operation, "thermal_J", cost_uJ):
		return {"status": "capacity_exceeded", "delta_ice_mg": 0, "spent_micro_J": 0}

	surface.frost_mass_mg = new_frost
	surface.frost_thickness_m = h_frost
	flow.publish(account_id, target_id, "phase_change", "thermal", {"region_key": target_id, "position": pos},
		{"operation": operation, "mass_mg": absi(delta_frost), "provenance_mode": "in_situ_transform"},
		{"medium_profile": "ice" if delta_frost > 0 else "water", "ice_delta_mg": delta_frost,
			"frost_thickness_m": h_frost, "latent_micro_J": -cost_uJ if delta_frost > 0 else cost_uJ}, account_id)
	if is_instance_valid(readout_bus) and readout_bus.has_method("publish"):
		var pkt := {
			"world_id": target_id,
			"world_generation": flow.ledger.current_world_generation(target_id),
			"fraction": clampf(float(new_frost) / float(maxi(1, wet_total)), 0.0, 1.0),
			"bed": pos,
			"footprint": Vector3(sqrt(area), maxf(0.0001, h_frost), sqrt(area)),
			"waterline_y": pos.y + h_frost,
			"max_h_ice_m": h_frost,
			"mean_h_ice_m": h_frost,
			"capped_cells": 1 if new_frost >= wet_total else 0,
		}
		pkt.merge(readout_meta, true)
		_freeze_readout(pkt)
		readout_bus.publish(&"phase_fraction", pkt)
		var dep := {
			"world_id": target_id,
			"medium": "ice" if new_frost > 0 else "water",
			"thickness_m": h_frost,
			"mass_mg": new_frost,
			"remaining_stock_mg": maxi(0, wet_total - new_frost),
			"area_m2": area,
		}
		dep.merge(readout_meta, true)
		_freeze_readout(dep)
		readout_bus.publish(&"surface_deposit", dep)
	return {
		"status": "committed",
		"delta_ice_mg": delta_frost,
		"frost_mass_mg": new_frost,
		"frost_thickness_m": h_frost,
		"spent_micro_J": cost_uJ,
		"stock_capped": new_frost >= wet_total,
	}


static func _freeze_readout(value: Variant) -> void:
	if value is Dictionary:
		for v in value.values():
			_freeze_readout(v)
		value.make_read_only()
	elif value is Array:
		for v in value:
			_freeze_readout(v)
		value.make_read_only()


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
	var thermal: Dictionary = holder.components.get("thermal", {})
	if not thermal.is_empty():
		var equilibrium_energy: float = MELTING_K * thermal.heat_capacity_J_per_K * 1_000_000.0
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
