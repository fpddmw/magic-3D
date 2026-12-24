extends RefCounted
## In-place equilibrium phase changes, priced per mg. Issuance provenance in
## the ledger never changes. Only the selected share in the cell or wet surface changes state.
const Pool = preload("res://world_law/proxies/water_pool_proxy.gd")
const Ledger = preload("res://world_law/world_ledger.gd")
const Flow = preload("res://world_law/capabilities/material_flow.gd")
const Thermal = preload("res://world_law/capabilities/thermal_exchange.gd")
const Snow = preload("res://world_law/capabilities/snow_field.gd")
const FUSION_UJ_PER_MG := Snow.FUSION_UJ_PER_MG
const MELTING_K := 273.15
const SUBLIMATION_UJ_PER_MG := FUSION_UJ_PER_MG + Thermal.VAPORIZATION_UJ_PER_MG
const ICE_DENSITY_MG_M3 := 917_000_000.0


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
	var interval := float(readout_meta.get("phase_dt_s", 0.0))
	var holder := flow.ledger.world(target_id)
	if not holder:
		diagnostic.reason = "missing_world_record"
		return {"status": "missing_source", "delta_ice_mg": 0, "spent_micro_J": 0}
	if is_instance_valid(holder.engine_binding) and holder.engine_binding is Pool:
		var pool := holder.engine_binding as Pool
		var res := pool.apply_cooling_flux(-signed_micro_J, account_id, operation, locus_world, radius_m, diagnostic, float(readout_meta.get("freeze_porosity_air", 0.0))) \
			if signed_micro_J < 0 else pool.apply_warming_flux(signed_micro_J, account_id, operation, locus_world, radius_m, diagnostic)
		var delta_mg: int = int(res.get("frozen_delta_mg", 0)) if signed_micro_J < 0 else -int(res.get("melted_delta_mg", 0))
		if (delta_mg != 0 or pool.total_ice_mg() > 0) and is_instance_valid(readout_bus) and readout_bus.has_method("publish"):
			var snap := pool.phase_field_snapshot()
			snap.merge(readout_meta, true)
			snap.melted_delta_mg = maxi(0, -delta_mg)
			snap.delta_ice_mg = delta_mg
			snap.dt_s = maxf(0., interval)
			snap.latent_flux_w = float(absi(delta_mg) * FUSION_UJ_PER_MG) / (1_000_000.0 * interval) if interval > 0.0 else 0.0
			_freeze_readout(snap)
			readout_bus.publish(&"phase_fraction", snap)
		res.delta_ice_mg = delta_mg
		return res

	var account := flow.ledger.account(account_id)
	if not account or account.unit != "thermal_J" or not holder.components.has("surface"):
		return {"status": "missing_thermal_surface", "delta_ice_mg": 0, "spent_micro_J": 0}
	if not account.transaction(operation).is_empty():
		return {"status": "already_settled", "delta_ice_mg": 0, "spent_micro_J": 0}
	var surface: Dictionary = holder.components.surface
	var area := maxf(0.25, float(surface.get("area_m2", 4.0)))
	surface.area_m2 = area
	var position := locus_world if locus_world.is_finite() else (
		holder.engine_binding.global_position if is_instance_valid(holder.engine_binding) else Vector3.ZERO)
	var reach := radius_m if is_finite(radius_m) else clampf(sqrt(area) * 0.5, 0.8, 3.2)
	var budget := mini(absi(signed_micro_J), account.available_micro)
	var delta := 0
	var spent := 0
	var mode := "glaze_freeze" if signed_micro_J < 0 else "glaze_melt"
	var coverage := float(surface.get("dry_frost_coverage", 0.0))
	@warning_ignore("integer_division")
	var max_mg := budget / FUSION_UJ_PER_MG
	if max_mg <= 0:
		return {"status": "insufficient_flux_for_mg", "delta_ice_mg": 0, "spent_micro_J": 0}

	var cur_wet := Flow.wet_mass_mg(holder)
	var cur_frost := Flow.frost_mass_mg(holder)
	var cur_rime := int(surface.get("host_frost_mass_mg", 0))
	var cur_glaze := maxi(0, cur_frost - cur_rime)
	var cur_liquid := maxi(0, cur_wet - cur_glaze)

	if signed_micro_J < 0:
		var freeze_mg := mini(max_mg, cur_liquid)
		if freeze_mg > 0:
			var cost := freeze_mg * FUSION_UJ_PER_MG
			if account.spend(operation, "thermal_J", cost):
				delta = freeze_mg
				spent = cost
				cur_glaze += freeze_mg
				surface.frost_mass_mg = cur_glaze + cur_rime
				surface.frost_thickness_m = float(surface.frost_mass_mg) / (ICE_DENSITY_MG_M3 * area)
		else:
			# Zero liquid film on dry stone -> 0 mg trace desublimation frost (Law 2: 0 mg water created!)
			mode = "desublimation"
			var increment := clampf(float(budget) / (150_000.0 * float(FUSION_UJ_PER_MG)), 0.04, 1.0)
			var cost := mini(budget, maxi(1, roundi((minf(increment, 1.0 - coverage) + 0.02) * 50_000.0 * FUSION_UJ_PER_MG)))
			if account.spend(operation, "thermal_J", cost):
				coverage = clampf(coverage + increment, 0.0, 1.0)
				surface.dry_frost_coverage = coverage
				_record_dry_frost_zone(surface, position, reach, coverage)
				spent = cost
	else:
		var melt_mg := mini(max_mg, cur_glaze)
		if melt_mg > 0:
			var cost := melt_mg * FUSION_UJ_PER_MG
			if account.spend(operation, "thermal_J", cost):
				delta = -melt_mg
				spent = cost
				cur_glaze -= melt_mg
				surface.frost_mass_mg = cur_glaze + cur_rime
				surface.frost_thickness_m = float(surface.frost_mass_mg) / (ICE_DENSITY_MG_M3 * area)
		elif cur_rime > 0:
			@warning_ignore("integer_division")
			var sub_mg := mini(cur_rime, budget / SUBLIMATION_UJ_PER_MG)
			if sub_mg > 0:
				var cost := sub_mg * SUBLIMATION_UJ_PER_MG
				if account.spend(operation, "thermal_J", cost):
					mode = "sublimation"
					spent = cost
					var vapor_id := "vapor/" + holder.world_id
					var vapor_rec := flow.ledger.world(vapor_id)
					if not vapor_rec:
						vapor_rec = flow.ledger.create_world(vapor_id, "sublimation:" + holder.world_id)
						if vapor_rec:
							vapor_rec.components.medium_profile = "water_vapor"
							vapor_rec.components.condense_target = holder.world_id
					var rime_lots: Dictionary = surface.get("rime_lots", {})
					var rem_sub := sub_mg
					for lot_id: String in rime_lots.keys():
						if rem_sub <= 0:
							break
						var take := mini(rem_sub, mini(int(rime_lots[lot_id]), int(holder.content.lot.get(lot_id, 0))))
						if take > 0 and vapor_rec and flow.ledger.split_lot(holder.world_id, vapor_id, lot_id, take):
							rime_lots[lot_id] = int(rime_lots[lot_id]) - take
							if rime_lots[lot_id] <= 0:
								rime_lots.erase(lot_id)
							rem_sub -= take
					var actually_sub := sub_mg - rem_sub
					cur_rime = maxi(0, cur_rime - actually_sub)
					surface.host_frost_mass_mg = cur_rime
					surface.frost_mass_mg = cur_glaze + cur_rime
					surface.frost_thickness_m = float(surface.frost_mass_mg) / (ICE_DENSITY_MG_M3 * area)
		if delta == 0 and spent == 0 and coverage > 0.0:
			mode = "sublimation"
			var reduction := clampf(float(budget) / (120_000.0 * float(FUSION_UJ_PER_MG)), 0.08, 1.0)
			var cost := mini(budget, maxi(1, roundi((minf(coverage, reduction) + 0.02) * 50_000.0 * FUSION_UJ_PER_MG)))
			if account.spend(operation, "thermal_J", cost):
				coverage = clampf(coverage - reduction, 0.0, 1.0)
				surface.dry_frost_coverage = coverage
				_sublimate_dry_frost_zones(surface, position, reach, reduction)
				spent = cost

	var liquid := maxi(0, Flow.wet_mass_mg(holder) - cur_glaze)
	var frozen := int(surface.get("frost_mass_mg", 0))
	var h_frost := float(surface.get("frost_thickness_m", 0.0))
	if delta != 0:
		flow.publish(account_id, target_id, "phase_change", "thermal", {"region_key": target_id, "position": position},
			{"operation": operation, "mass_mg": absi(delta), "provenance_mode": "in_situ_transform"},
			{"medium_profile": "ice" if delta > 0 else "water", "ice_delta_mg": delta,
				"frost_thickness_m": h_frost, "latent_micro_J": -spent if delta > 0 else spent}, account_id)
	if is_instance_valid(readout_bus) and readout_bus.has_method("publish"):
		var flux := float(spent) / (1_000_000.0 * interval) if interval > 0.0 else 0.0
		if mode in ["glaze_freeze", "glaze_melt"]:
			var phase := {
				"mode": "surface_film", "world_id": target_id, "world_generation": flow.ledger.current_world_generation(target_id),
				"fraction": float(frozen) / float(maxi(1, frozen + liquid)),
				"bed": position, "footprint": Vector3(reach * 2.0, h_frost, reach * 2.0),
				"ice_mass_mg": frozen, "max_h_ice_m": h_frost, "mean_h_ice_m": h_frost,
				"latent_flux_w": flux, "capped_cells": int(frozen > 0 and liquid == 0),
			}
			phase.merge(readout_meta, false)
			readout_bus.publish(&"phase_fraction", phase)
		if spent > 0:
			var trace := mode in ["desublimation", "sublimation"]
			var deposit := {
				"world_id": target_id, "world_generation": flow.ledger.current_world_generation(target_id),
				"medium": "frost" if trace else ("ice" if delta > 0 else "water"), "mode": mode,
				"frost_coverage": coverage, "thickness_m": 0.0 if trace else h_frost,
				"mass_mg": 0 if trace else frozen, "remaining_stock_mg": liquid, "area_m2": area,
				"position": position, "radius_m": reach, "latent_flux_w": flux,
				"porosity_air": 0.65 if trace else float(readout_meta.get("freeze_porosity_air", 0.0)),
			}
			deposit.merge(readout_meta, false)
			readout_bus.publish(&"surface_deposit", deposit)
	return {
		"status": "committed" if spent > 0 else ("stock_capped" if frozen > 0 else "no_local_phase_stock"),
		"mode": mode, "delta_ice_mg": delta, "frost_mass_mg": frozen, "frost_thickness_m": h_frost,
		"dry_frost_coverage": float(surface.get("dry_frost_coverage", 0.0)), "spent_micro_J": spent,
		"stock_capped": liquid == 0,
	}


static func _record_dry_frost_zone(surface: Dictionary, pos: Vector3, radius: float, cov: float) -> void:
	var zones: Array = surface.get_or_add("dry_frost_zones", [])
	for z: Dictionary in zones:
		if (z.position as Vector3).distance_squared_to(pos) <= 0.36:
			z.radius_m = maxf(float(z.radius_m), radius)
			z.coverage = maxf(float(z.coverage), cov)
			return
	zones.append({"position": pos, "radius_m": radius, "coverage": cov})


static func _sublimate_dry_frost_zones(surface: Dictionary, pos: Vector3, radius: float, reduction: float) -> void:
	var zones: Array = surface.get("dry_frost_zones", [])
	for i in range(zones.size() - 1, -1, -1):
		var z: Dictionary = zones[i]
		if (z.position as Vector3).distance_to(pos) <= radius + float(z.radius_m):
			z.coverage = clampf(float(z.coverage) - reduction, 0.0, 1.0)
			if float(z.coverage) <= 0.001:
				zones.remove_at(i)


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
	return convert_share(cell.flow, cell.record, lot, mg, account_id, operation, freezing, diagnostic)


## Equilibrium conversion of an identified lot, also for a non-planar volume.
## 2-D pool fields continue to use apply_thermal_flux for local distribution.
static func convert_share(flow: Flow, holder: Ledger.WorldRecord, lot: String, mg: int,
		account_id: String, operation: String, freezing: bool, diagnostic: Dictionary = {}) -> String:
	if not flow or not holder or flow.ledger.world(holder.world_id) != holder \
			or not holder.components.has("water_cell") or mg <= 0 or operation.is_empty():
		return "invalid_request"
	var frozen: Dictionary = holder.components.water_cell.ice_lots
	var ice_mg: int = frozen.get(lot, 0)
	var account := flow.ledger.account(account_id)
	if account and account.unit == "thermal_J" and not account.transaction(operation).is_empty():
		return "already_settled"
	var held_mg: int = holder.content.lot.get(lot, 0)
	if ice_mg > held_mg - int(Flow.film_lots(holder).get(lot, 0)):
		return "missing_source"
	var available := flow.liquid_mg(holder, lot) if freezing else ice_mg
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
	if holder.engine_binding is Pool:
		holder.engine_binding.refresh_ice()
	else:
		flow.refresh_profile(holder)
	flow.publish(account_id, holder.world_id, "phase_change", "thermal", {"region_key": holder.world_id},
		{"operation": operation, "lot": lot, "mass_mg": mg},
		{"medium_profile": "ice" if freezing else "water", "ice_delta_mg": ice_delta,
			"sensible_micro_J": sensible, "latent_micro_J": -latent if freezing else latent}, account_id)
	return "committed"


## Condensed moving samples have individual temperatures. They have already
## planned both sensible and latent work, so convert_share's bulk temperature
## approximation must not charge a second time. A single synchronous commit
## also moves the boiling share to its vapour holder. Caller publishes only
## after updating the matching samples.
static func commit_mobile(flow: Flow, holder_id: String, lot: String, old_ice: int, new_ice: int,
		vapour: String, boiled: int, account_id: String, operation: String, cost: int, peer := {}) -> bool:
	var book := flow.ledger
	var rec := book.world(holder_id)
	if not book.is_alive(holder_id) or (boiled and (not book.is_alive(vapour) or holder_id == vapour)) \
			or operation.is_empty() or cost<1 \
			or new_ice < 0 or boiled < 0 or Flow.cell(rec).is_empty():
		return false
	var frozen: Dictionary = Flow.solids(rec)
	if frozen.get(lot, 0) != old_ice or flow.mobile_mg(rec,lot) + old_ice < new_ice + boiled:
		return false
	if peer:
		if boiled or not account_id.is_empty() or peer.world==holder_id or cost>peer.limit \
				or not book.is_alive(peer.world) or book.current_world_generation(peer.world)!=peer.generation:
			return false
		var thermal: Dictionary = book.world(peer.world).components.get("thermal",{})
		if thermal.get("sensible_micro_J")!=peer.before or thermal.get("contact_w_m2_k",0.)<=0.: return false
		var incoming := cost if peer.cooling else -cost
		if incoming < -int(peer.before) or incoming>Thermal.MAX_MICRO_J-int(peer.before): return false
		Thermal.add_sensible(thermal,incoming)
	else:
		var account := book.account(account_id)
		if Thermal.budget_status(account,operation,cost)!="committed": return false
		if not account.spend(operation, "thermal_J", cost): return false
	# Both distinct endpoints and the full lot were verified above. There is
	# no yield, notification or engine callback between the two changes.
	if boiled and not book.split_lot(holder_id, vapour, lot, boiled): return false
	if new_ice == 0: frozen.erase(lot)
	else: frozen[lot] = new_ice
	flow.refresh_profile(rec)
	return true


## Static contact patches locate the same film and rime lots consumed
## by apply_thermal_flux. Share one grant over only reachable patches.
static func exchange_contacts(w, face: Dictionary, account, signed_uj: int, center: Vector3, reach: float) -> int:
	var book = w.flow.ledger
	var host = book.world(face.id)
	var surface: Dictionary = host.components.surface
	var cooling := signed_uj<0
	var kind := "film" if cooling else ("ice" if surface.get("frost_mass_mg",0)>surface.get("host_frost_mass_mg",0) else "rime")
	var frame: Transform3D = face.frame
	var cells := []
	var total := 0
	for cell in surface.contacts.values():
		if cell[kind]>0 and center.distance_to(frame*cell.at)<=reach:
			total += int(cell[kind])
			cells.append(cell)
	if not total: return 0
	var plume = w.phase.air
	var sub := kind=="rime"
	var rate := SUBLIMATION_UJ_PER_MG if sub else FUSION_UJ_PER_MG
	var before := int(surface.get("host_frost_mass_mg",0))
	var budget := signi(signed_uj)*mini(total*rate,absi(signed_uj))
	var tx := "%s/contact/%d"%[face.id,w.revision]
	var result := apply_thermal_flux(w.flow,face.id,account.account_id,tx,budget,center,reach)
	var amount := before-int(surface.get("host_frost_mass_mg",0)) if sub else absi(result.delta_ice_mg)
	if not amount: return 0
	var left := amount
	var site := Vector3.ZERO
	for cell in cells:
		var old := int(cell[kind])
		var moved := roundi(float(left)*old/total)
		cell[kind] -= moved
		if sub:
			site += (frame*(cell.at+cell.normal*.012))*moved
			if cell.rime==0: cell.direction = Vector3.ZERO
		else: cell["ice" if cooling else "film"] += moved
		left -= moved
		total -= old
	if sub:
		var vapor := "vapor/"+String(face.id)
		if not book.split_lot(vapor,plume.holder,w.lot,amount): return -1
		# The surface supplies latent heat. The resulting saturated
		# vapor enters below the boiling reference enthalpy.
		var parcel = plume.feed(site/amount,Vector3.ZERO,amount,[],.04,true)
		parcel.removed += (plume.heat_per_mg+w.phase._warm-Thermal.VAPORIZATION_UJ_PER_MG)*amount
		w.phase.exported_uj -= (Thermal.VAPORIZATION_UJ_PER_MG-w.phase._warm)*amount
	surface.revision += 1
	return int(result.spent_micro_J)
