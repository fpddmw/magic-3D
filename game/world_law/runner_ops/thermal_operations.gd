extends RefCounted
## Finite heat accounts are issued from the admitted phase mass or heat rate.
const Ledger = preload("res://world_law/world_ledger.gd")
const Phase = preload("res://world_law/capabilities/phase_change.gd")
const Thermal = preload("res://world_law/capabilities/thermal_exchange.gd")
const Flow = preload("res://world_law/capabilities/material_flow.gd")
const Pool = preload("res://world_law/proxies/water_pool_proxy.gd")
const Rigid = preload("res://world_law/proxies/rigid_proxy.gd")
const Hall = preload("res://world_law/hall_world.gd")
const Snow = preload("res://world_law/capabilities/snow_field.gd")
const Gather = preload("res://world_law/capabilities/advected_gather_stream.gd")
const MICRO := 1_000_000.0


func apply(ops, node: Dictionary, rule: Dictionary, job: Dictionary, center: Vector3,
		radius: float, id: String, dt: float) -> void:
	var op: Dictionary = job.op
	var warming: bool = op.ability == "warm"
	var heating: bool = warming or op.ability == "melt"
	var hall := ops.host() as Hall
	var key: String = ops.provider_key(op)
	if not node.providers.has(key):
		var state := {"kind": "thermal", "elapsed": 0.0, "advanced": 0.0, "applied_micro": 0,
			"center": center, "prev_center": center, "radius": radius}
		node.providers[key] = state
		var targets: Array[Ledger.WorldRecord] = []
		var wet_surfaces: Array[Ledger.WorldRecord] = []
		var dry_surfaces: Array[Ledger.WorldRecord] = []
		var book: Ledger = ops.book
		var pool_map := {}
		for record in book.bound_worlds():
			var body := record.engine_binding
			if not ops._allows(body, rule) or _receiver_distance(record, body, center) > radius:
				continue
			if warming and _is_warm_target(record, body):
				targets.append(record)
			elif not warming and body is Pool:
				pool_map[record.world_id] = record
			elif not warming and record.components.has("surface"):
				if Flow.wet_mass_mg(record) > 0:
					wet_surfaces.append(record)
				elif Flow.frost_mass_mg(record) == 0:
					dry_surfaces.append(record)
		if not warming:
			targets = connected(pool_map, center, op, radius, INF)
			if not wet_surfaces.is_empty():
				wet_surfaces.sort_custom(func(a: Ledger.WorldRecord, b: Ledger.WorldRecord):
					return _receiver_distance(a, a.engine_binding, center) < _receiver_distance(b, b.engine_binding, center))
				targets.append_array(wet_surfaces)
			if not dry_surfaces.is_empty():
				dry_surfaces.sort_custom(func(a: Ledger.WorldRecord, b: Ledger.WorldRecord):
					return _receiver_distance(a, a.engine_binding, center) < _receiver_distance(b, b.engine_binding, center))
				targets.append_array(dry_surfaces)
			state.pools = pool_map
		targets.sort_custom(func(a, b): return a.world_id < b.world_id)
		state.targets = targets
		var aero_ctx := hall.sample_aerodynamic_context(center, radius) if hall else {}
		state.porosity_air = Snow.phase_porosity(op, op.get("scope", {}), aero_ctx)
		state.flow = Flow.new(book, ops.queue)
		var has_inflight := (not heating) and (not Gather.find_freezable_streams(book, center, radius).is_empty())
		var has_vapor := (not heating) and hall != null and (not hall.find_coolable_vapor_layers(center, radius).is_empty())
		if targets.is_empty() and not has_inflight and not has_vapor and not (heating and hall and hall.snow_field.has_snow(center, radius)):
			ops.emit(id, id, "thermal_exchange" if warming else "dry_phase", "thermal", center,
				{"reason": "no_live_thermal_receiver" if warming else "no_connected_water"}, {"mass_mg": 0})
			if not warming:
				ops.runner.publish_readout("contact_settlement", {"step_id": node.id, "process": node.id,
					"position": center, "normal": Vector3.UP, "actor_hit": false, "medium": "ice",
					"event": "dry_phase", "impulse_Ns": 0.0})
			state.account = null
			return
		var units: Dictionary = ops.runner._units
		var scale: float = ops.runner._scale
		var total_micro := roundi(float(units.phase_mass) * scale * 18.0 * MICRO) * Phase.FUSION_UJ_PER_MG if warming \
			else roundi(float(units.phase_mass) * scale * 15.0 * MICRO) * Phase.FUSION_UJ_PER_MG
		state.account = book.open_account(id + "/thermal", "thermal_J", total_micro)
		state.total_micro = total_micro
		state.sensible_total_micro = roundi(float(units.heat_per_s) * scale * float(node.duration) * MICRO)
		state.sensible_applied_micro = 0
	var state: Dictionary = node.providers[key]
	var prev_center: Vector3 = state.get("center", center)
	state.prev_center = prev_center
	state.center = center
	state.radius = radius
	if not heating and hall != null:
		var aero_live := hall.sample_aerodynamic_context(center, radius)
		state.porosity_air = maxf(float(state.get("porosity_air", 0.0)), Snow.phase_porosity(op, op.get("scope", {}), aero_live))
	var account: Ledger.AccountRecord = state.account
	if not account or account.available_micro <= 0:
		return
	# Commit in finite slices instead of rebuilding an ice collider every physics tick.
	state.elapsed += dt if dt > 0.0 else float(node.duration)
	if state.elapsed - state.advanced < 0.095 and state.elapsed + 1e-9 < float(node.duration):
		return
	state.phase_dt_s = state.elapsed - state.advanced
	state.advanced = state.elapsed
	var progress := minf(1.0, float(state.elapsed) / maxf(0.05, float(node.duration)))
	var due := mini(account.available_micro,
		maxi(0, roundi(float(state.total_micro) * progress) - int(state.applied_micro)))
	if due <= 0:
		return
	var initial := account.available_micro
	if heating and hall:
		due -= settle_snow(ops, hall, node.id, id, state, due)
	if warming:
		if ops.runner.has_readout():
			ops.runner.publish_readout("realized_extent", {"process": node.id, "position": center,
				"distance_m": maxf(0.25, radius * (0.35 + 0.65 * progress))})
		warm_accounts(ops, node.id, state, rule, id, due, progress)
	else:
		var propagation: Dictionary = op.get("propagation", {})
		var travel := float(propagation.get("speed_m_s", INF)) * float(state.elapsed)
		var pool_targets := connected(state.pools, center, op, radius, travel)
		if not pool_targets.is_empty():
			state.targets = pool_targets
		change_phase(ops, node.id, state, id, due, op.ability != "melt")
	state.applied_micro += initial - account.available_micro


static func settle_snow(ops, hall: Hall, node_id: String, id: String, state: Dictionary, due: int) -> int:
	var elapsed := float(state.get("phase_dt_s", 0.0))
	var operation := "%s/snow/%d" % [id, Engine.get_physics_frames()]
	var spent := 0
	for change: Dictionary in hall.snow_field.melt(ops.book, state.account, operation,
			state.center, state.radius, due, Phase.FUSION_UJ_PER_MG):
		spent += int(change.spent_micro_J)
		ops.queue.enqueue(ChannelReceipt.committed(operation + "/" + change.world_id, id, change.world_id,
			"snow_melt", "thermal", {"position": change.position}, {"medium_profile": "snow"}, change))
		var sample := change.duplicate()
		sample.step_id = node_id
		sample.mode = "snow_melt"
		sample.radius_m = state.radius
		sample.latent_flux_w = float(change.spent_micro_J) / (MICRO * elapsed) if elapsed > 0.0 else 0.0
		ops.runner.publish_readout("surface_deposit", sample)
	return spent


static func _is_warm_target(record: Ledger.WorldRecord, body: Node3D) -> bool:
	if not is_instance_valid(body) or body.is_queued_for_deletion():
		return false
	if record.components.has("thermal"):
		return true
	if body is Pool:
		if (body as Pool).total_ice_mg() > 0:
			return true
		if not bool(record.components.get("water_cell", {}).get("partitioned_section", false)) \
				and (body as Pool).total_liquid_mg() > 0:
			return true
	if body is Rigid and record.components.get("medium_profile", "") == "ice" and Flow.total_mg(record.content.lot) > 0:
		return true
	if record.components.has("surface") and (Flow.frost_mass_mg(record) > 0 or Flow.wet_mass_mg(record) > 0 or float(record.components.surface.get("dry_frost_coverage", 0.0)) > 0.0):
		return true
	return false


static func _receiver_distance(record: Ledger.WorldRecord, body: Node3D, center: Vector3) -> float:
	if body is Pool:
		if bool(record.components.get("water_cell", {}).get("partitioned_section", false)):
			return body.global_position.distance_to(center)
		var pool := body as Pool
		var fp: Vector2 = record.geometry.get("footprint_m", Vector2.ONE)
		var local := pool.to_local(center)
		var clamped := Vector3(
			clampf(local.x, -fp.x * 0.5, fp.x * 0.5),
			clampf(local.y, 0.0, maxf(0.5, pool.waterline_y_local() + 0.15)),
			clampf(local.z, -fp.y * 0.5, fp.y * 0.5)
		)
		return local.distance_to(clamped)
	if body is Rigid and record.geometry.has("size_m"):
		var sz: Vector3 = record.geometry.size_m
		var half := sz * 0.5
		var local := body.to_local(center)
		var com := (body as Rigid).center_of_mass
		var clamped := Vector3(
			clampf(local.x, com.x - half.x, com.x + half.x),
			clampf(local.y, com.y - half.y, com.y + half.y),
			clampf(local.z, com.z - half.z, com.z + half.z)
		)
		return local.distance_to(clamped)
	if record.components.has("surface") and body is StaticBody3D:
		var area := float(record.components.surface.get("area_m2", 0.0))
		if area > 0.0:
			var half_s := sqrt(area) * 0.5
			var local := body.to_local(center)
			var clamped := Vector3(
				clampf(local.x, -half_s, half_s),
				clampf(local.y, -0.15, 0.25),
				clampf(local.z, -half_s, half_s)
			)
			return local.distance_to(clamped)
	return body.global_position.distance_to(center)


func connected(pools: Dictionary, center: Vector3, op: Dictionary, radius: float, travel: float) -> Array[Ledger.WorldRecord]:
	var result: Array[Ledger.WorldRecord] = []
	if pools.is_empty():
		return result
	var origin: Ledger.WorldRecord
	var nearest := INF
	var neighbors := {}
	for id in pools:
		var record: Ledger.WorldRecord = pools[id]
		var body := record.engine_binding
		if not is_instance_valid(body) or body.is_queued_for_deletion():
			continue
		var distance := _receiver_distance(record, body, center)
		if distance > radius:
			continue
		if distance < nearest or (distance == nearest and id < origin.world_id):
			nearest = distance
			origin = record
		for outlet in record.components.water_cell.outlets:
			if pools.has(outlet.to):
				(neighbors.get_or_add(id, []) as Array).append(outlet.to)
				(neighbors.get_or_add(outlet.to, []) as Array).append(id)
	if not origin:
		return result
	var propagation: Dictionary = op.get("propagation", {})
	var geometry: Dictionary = op.subject.get("spatial", {}).get("geometry", {})
	var hops := clampi(int(propagation.get("hops", 1)), 0, 12)
	var reach := minf(minf(float(propagation.get("reach_m", radius)), radius), travel)
	var max_nodes := clampi(int(geometry.get("nodes", 1)), 1, 16)
	var max_edges := clampi(int(geometry.get("edges", 0)), 0, 24)
	var open: Array[Dictionary] = [{"id": origin.world_id, "depth": 0, "distance": 0.0}]
	var reached := {}
	var visited_states := {}
	var visited_edges := {}
	while not open.is_empty() and result.size() < max_nodes:
		open.sort_custom(func(a, b): return a.distance < b.distance if a.distance != b.distance else a.id < b.id)
		var item: Dictionary = open.pop_front()
		var state_key := [item.id, item.depth]
		if visited_states.has(state_key):
			continue
		visited_states[state_key] = true
		var from: Ledger.WorldRecord = pools[item.id]
		if not reached.has(item.id):
			result.append(from)
			reached[item.id] = true
		if item.depth >= hops:
			continue
		var links: Array = neighbors.get(item.id, [])
		links.sort()
		for id in links:
			var key: String = (item.id + "/" + id) if item.id < id else (id + "/" + item.id)
			if not visited_edges.has(key) and visited_edges.size() >= max_edges:
				continue
			var to: Ledger.WorldRecord = pools[id]
			if not is_instance_valid(to.engine_binding) or to.engine_binding.is_queued_for_deletion():
				continue
			var distance: float = item.distance + from.engine_binding.global_position.distance_to(to.engine_binding.global_position)
			if distance <= reach:
				visited_edges[key] = true
				open.append({"id": id, "depth": item.depth + 1, "distance": distance})
	return result


func _collect_warm_targets(ops, rule: Dictionary, center: Vector3, radius: float) -> Array[Ledger.WorldRecord]:
	var found: Array[Ledger.WorldRecord] = []
	var book: Ledger = ops.book
	for record in book.bound_worlds():
		var body := record.engine_binding
		if not is_instance_valid(body) or body.is_queued_for_deletion():
			continue
		if not ops._allows(body, rule) or _receiver_distance(record, body, center) > radius:
			continue
		if _is_warm_target(record, body):
			found.append(record)
	found.sort_custom(func(a: Ledger.WorldRecord, b: Ledger.WorldRecord):
		if center.is_finite():
			var da := _receiver_distance(a, a.engine_binding, center)
			var db := _receiver_distance(b, b.engine_binding, center)
			if not is_equal_approx(da, db):
				return da < db
		return a.world_id < b.world_id)
	return found


func warm_accounts(ops, node_id: String, state: Dictionary, rule: Dictionary, id: String, due: int, progress: float) -> void:
	var center: Vector3 = state.get("center", Vector3.INF)
	var radius: float = float(state.get("radius", INF))
	var targets := _collect_warm_targets(ops, rule, center, radius)
	if targets.is_empty():
		targets.assign(state.targets)
	else:
		state.targets = targets
	var thermal_targets: Array[Ledger.WorldRecord] = []
	var ice_targets: Array[Ledger.WorldRecord] = []
	var liquid_targets: Array[Ledger.WorldRecord] = []
	var liquid_seen := {}
	for record in targets:
		var body := record.engine_binding
		if not is_instance_valid(body) or body.is_queued_for_deletion():
			continue
		if body is Pool:
			var pool := body as Pool
			if pool.total_ice_mg() > 0:
				ice_targets.append(record)
			if not bool(record.components.get("water_cell", {}).get("partitioned_section", false)) \
					and pool.total_liquid_mg() > 0 and not liquid_seen.has(record.world_id):
				liquid_targets.append(record)
				liquid_seen[record.world_id] = true
		elif body is Rigid and record.components.get("medium_profile", "") == "ice" and Flow.total_mg(record.content.lot) > 0:
			ice_targets.append(record)
		elif record.components.has("surface") and not record.components.has("thermal"):
			if Flow.frost_mass_mg(record) > 0 or float(record.components.surface.get("dry_frost_coverage", 0.0)) > 0.0:
				ice_targets.append(record)
			if Flow.wet_mass_mg(record) > 0 and not liquid_seen.has(record.world_id):
				liquid_targets.append(record)
				liquid_seen[record.world_id] = true
		elif record.components.has("thermal"):
			thermal_targets.append(record)

	var account: Ledger.AccountRecord = state.account
	var evaporated_mg := 0
	var vapor_ids: Array[String] = []
	var available_at_entry := account.available_micro
	var steam_pos := center if center.is_finite() else Vector3.ZERO
	var steam_world_id := ""
	var sensible_total := int(state.get("sensible_total_micro", 0))
	var sensible_applied := int(state.get("sensible_applied_micro", 0))
	var sensible_due := mini(account.available_micro, maxi(0, roundi(float(sensible_total) * progress) - sensible_applied))
	if not thermal_targets.is_empty() and sensible_due > 0:
		var thermal := Thermal.new(state.flow)
		var rem_sensible := sensible_due
		for i in thermal_targets.size():
			var record: Ledger.WorldRecord = thermal_targets[i]
			if not is_instance_valid(record.engine_binding):
				continue
			var wet_before := Flow.wet_mass_mg(record)
			@warning_ignore("integer_division")
			var share := rem_sensible / (thermal_targets.size() - i)
			if share > 0 and thermal.exchange(record.world_id, account.account_id,
					"%s/sensible/%d/%d" % [id, Engine.get_physics_frames(), i], share) == "committed":
				rem_sensible -= share
				state.sensible_applied_micro = int(state.get("sensible_applied_micro", 0)) + share
				var d_evap := maxi(0, wet_before - Flow.wet_mass_mg(record))
				if d_evap > 0:
					evaporated_mg += d_evap
					var v_local_id := record.world_id + "/water_vapor"
					if ops.book.world(v_local_id) != null and v_local_id not in vapor_ids:
						vapor_ids.append(v_local_id)
					if steam_world_id.is_empty():
						steam_world_id = record.world_id
						steam_pos = center if center.is_finite() else record.engine_binding.global_position

	var spent_sensible := available_at_entry - account.available_micro
	var latent_rem := maxi(0, mini(due - spent_sensible, account.available_micro))

	# Stage A: Ice melting (334_000 uJ/mg). Strictly produces liquid water / wet film ONLY.
	if not ice_targets.is_empty() and latent_rem >= Phase.FUSION_UJ_PER_MG:
		var readout_meta := {
			"step_id": node_id,
			"process": node_id,
			"cast_id": ops.runner._cast,
			"phenomenon_id": ops.runner._phenomenon_id,
			"phenomenon_generation": ops.runner._phenomenon_generation,
			"phase_dt_s": state.get("phase_dt_s", 0.0),
			"sweep_from": state.get("prev_center", center),
		}
		var active_ice: Array[Ledger.WorldRecord] = ice_targets.duplicate()
		var melt_budget := latent_rem
		for _pass in 8:
			if latent_rem < Phase.FUSION_UJ_PER_MG or melt_budget < Phase.FUSION_UJ_PER_MG or active_ice.is_empty():
				break
			var next_ice: Array[Ledger.WorldRecord] = []
			var pass_spent_uJ := 0
			var pass_budget := mini(melt_budget, account.available_micro)
			var weights := PackedFloat32Array()
			weights.resize(active_ice.size())
			var total_w := 0.0
			for wi in active_ice.size():
				var rec_w: Ledger.WorldRecord = active_ice[wi]
				var bw := rec_w.engine_binding
				if not is_instance_valid(bw):
					weights[wi] = 0.0
					continue
				var dw := _receiver_distance(rec_w, bw, center) if center.is_finite() else 0.0
				var w_val := 1.0 / ((1.0 + dw * 2.5) * (1.0 + dw * 2.5))
				weights[wi] = w_val
				total_w += w_val
			var used_w := 0.0
			for i in active_ice.size():
				if pass_budget < Phase.FUSION_UJ_PER_MG or account.available_micro < Phase.FUSION_UJ_PER_MG:
					break
				var record: Ledger.WorldRecord = active_ice[i]
				var body := record.engine_binding
				if not is_instance_valid(body):
					continue
				if steam_world_id.is_empty():
					steam_world_id = record.world_id
					steam_pos = center if center.is_finite() else body.global_position
				var w_cur := weights[i]
				var rem_w := maxf(1.0e-6, total_w - used_w)
				used_w += w_cur
				var weighted_uJ := pass_budget if w_cur >= rem_w - 1.0e-6 else roundi(float(pass_budget) * (w_cur / rem_w))
				var share := mini(account.available_micro, mini(pass_budget, maxi(Phase.FUSION_UJ_PER_MG, weighted_uJ)))
				if share < Phase.FUSION_UJ_PER_MG:
					next_ice.append(record)
					continue
				var op_key := "%s/melt/%d/%d/%d" % [id, Engine.get_physics_frames(), _pass, i]
				var before_uJ := account.available_micro
				if body is Rigid:
					var melt_res := _melt_ice_rigid_proxy(ops, state, record, body as Rigid, share, op_key, node_id)
					var dest_rec: Variant = melt_res.get("dest_rec")
					if dest_rec is Ledger.WorldRecord and not liquid_seen.has((dest_rec as Ledger.WorldRecord).world_id):
						liquid_targets.append(dest_rec as Ledger.WorldRecord)
						liquid_seen[(dest_rec as Ledger.WorldRecord).world_id] = true
				else:
					var diag := {}
					var res := Phase.apply_thermal_flux(state.flow, record.world_id, account.account_id,
						op_key, share, center, radius, ops.runner.readout_bus, readout_meta, diag)
					var wb: Variant = res.get("writeback", {})
					if wb is Dictionary:
						var wb_dest_id := String((wb as Dictionary).get("dest_id", ""))
						if not wb_dest_id.is_empty() and not liquid_seen.has(wb_dest_id):
							var wb_rec: Ledger.WorldRecord = ops.book.world(wb_dest_id)
							if wb_rec:
								liquid_targets.append(wb_rec)
								liquid_seen[wb_dest_id] = true
				var spent_i := before_uJ - account.available_micro
				pass_budget -= spent_i
				melt_budget -= spent_i
				latent_rem -= spent_i
				pass_spent_uJ += spent_i
				var has_more_ice := false
				if spent_i > 0 and is_instance_valid(body):
					if body is Pool:
						has_more_ice = (body as Pool).total_ice_mg() > 0
					elif body is Rigid:
						has_more_ice = Flow.total_mg(record.content.lot) > 0
					elif record.components.has("surface"):
						has_more_ice = Flow.frost_mass_mg(record) > 0 or float(record.components.surface.get("dry_frost_coverage", 0.0)) > 0.0
				if has_more_ice:
					next_ice.append(record)
			active_ice = next_ice
			if pass_spent_uJ <= 0:
				break

	# Stage B: Latent vaporization (2_260_000 uJ/mg) ONLY using leftover budget after Stage A melting!
	if latent_rem >= Thermal.VAPORIZATION_UJ_PER_MG and not liquid_targets.is_empty():
		liquid_targets.sort_custom(func(a: Ledger.WorldRecord, b: Ledger.WorldRecord): return a.world_id < b.world_id)
		for i in liquid_targets.size():
			if latent_rem < Thermal.VAPORIZATION_UJ_PER_MG:
				break
			var rec: Ledger.WorldRecord = liquid_targets[i]
			if not is_instance_valid(rec.engine_binding):
				continue
			@warning_ignore("integer_division")
			var share := mini(account.available_micro, latent_rem / (liquid_targets.size() - i))
			if share < Thermal.VAPORIZATION_UJ_PER_MG:
				continue
			var boil_op := "%s/boil/%d/%d" % [id, Engine.get_physics_frames(), i]
			var boil_res := _vaporize_liquid_target(ops.book, state.flow, account, rec, share, boil_op, center, radius)
			var boil_mg := int(boil_res.get("vaporized_mg", 0))
			var spend_uJ := int(boil_res.get("spent_uJ", 0))
			latent_rem -= spend_uJ
			if boil_mg > 0:
				evaporated_mg += boil_mg
				var v_id := String(boil_res.get("vapor_id", ""))
				if not v_id.is_empty() and v_id not in vapor_ids:
					vapor_ids.append(v_id)
				if steam_world_id.is_empty():
					steam_world_id = rec.world_id
					steam_pos = center if center.is_finite() else rec.engine_binding.global_position

	# Beer-Lambert vapor extinction & sight_transmission driven strictly by live vapor_mass_mg / volume!
	if evaporated_mg > 0:
		if steam_world_id.is_empty() and not thermal_targets.is_empty():
			steam_world_id = thermal_targets[0].world_id
			if is_instance_valid(thermal_targets[0].engine_binding):
				steam_pos = thermal_targets[0].engine_binding.global_position
		var steam_r := clampf(radius * 0.75, 1.35, 3.4) if is_finite(radius) else 1.8
		if steam_world_id.is_empty():
			steam_world_id = id
		var opt_id := steam_world_id + "/steam"
		var total_v_mg := 0
		for v_id: String in vapor_ids:
			var v_rec: Ledger.WorldRecord = ops.book.world(v_id)
			if v_rec:
				for mg in v_rec.content.lot.values():
					total_v_mg += int(mg)
		if total_v_mg <= 0:
			total_v_mg = evaporated_mg
		var trans := Hall.compute_vapor_transmission(total_v_mg, steam_r)
		var host_world := ops.host() as Node3D
		if is_instance_valid(host_world) and host_world is Hall:
			var h_node := host_world as Hall
			h_node.register_steam_occlusion(opt_id, steam_pos, steam_r, trans, 3.5, vapor_ids)
			var layer: Dictionary = h_node.optical.get(opt_id, {})
			if not layer.is_empty():
				trans = float(layer.get("transmission", trans))
				total_v_mg = maxi(total_v_mg, int(layer.get("vapor_mass_mg", total_v_mg)))
		ops.runner.publish_readout("surface_deposit", {
			"step_id": node_id,
			"world_id": steam_world_id,
			"optical_id": opt_id,
			"medium": "steam",
			"mode": "boil",
			"position": steam_pos,
			"thickness_m": steam_r,
			"radius_m": steam_r,
			"mass_mg": evaporated_mg,
			"vapor_mass_mg": total_v_mg,
			"transmission": trans,
			"remaining_stock_mg": 0,
			"area_m2": PI * steam_r * steam_r,
		})
		ops.runner.publish_readout("perceptual_channel", {
			"step_id": node_id,
			"world_id": steam_world_id,
			"optical_id": opt_id,
			"channel": "steam_sight",
			"transmission": trans,
			"remaining_vapor_mg": total_v_mg,
			"position": steam_pos,
			"radius_m": steam_r,
			"active": trans < 0.999,
		})


func _vaporize_liquid_target(book: Ledger, flow: Flow, account: Ledger.AccountRecord,
		rec: Ledger.WorldRecord, budget_uJ: int, operation: String, center := Vector3.INF, radius := INF) -> Dictionary:
	var body := rec.engine_binding
	var is_pool := body is Pool
	var avail_mg := (body as Pool).total_liquid_mg() if is_pool else Flow.liquid_film_mg(rec)
	if avail_mg <= 0 or budget_uJ < Thermal.VAPORIZATION_UJ_PER_MG:
		return {"vaporized_mg": 0, "spent_uJ": 0}
	@warning_ignore("integer_division")
	var vap_mg := mini(avail_mg, mini(budget_uJ, account.available_micro) / Thermal.VAPORIZATION_UJ_PER_MG)
	if vap_mg <= 0:
		return {"vaporized_mg": 0, "spent_uJ": 0}
	var shares := {}
	var left := vap_mg
	if is_pool:
		var lot_keys: Array = rec.content.lot.keys()
		lot_keys.sort()
		for lot_id: String in lot_keys:
			if left <= 0:
				break
			var liq := flow.liquid_mg(rec, lot_id)
			var take := mini(left, liq)
			if take > 0:
				shares[lot_id] = take
				left -= take
	else:
		var film := Flow.film_lots(rec)
		var film_keys := film.keys()
		film_keys.sort()
		for lot_id: String in film_keys:
			if left <= 0:
				break
			var take := mini(left, mini(int(film[lot_id]), int(rec.content.lot.get(lot_id, 0))))
			if take > 0:
				shares[lot_id] = take
				left -= take
	var actual_mg := vap_mg - left
	if actual_mg <= 0 or shares.is_empty():
		return {"vaporized_mg": 0, "spent_uJ": 0}
	var cost_uJ := actual_mg * Thermal.VAPORIZATION_UJ_PER_MG
	if not account.spend(operation, "thermal_J", cost_uJ):
		return {"vaporized_mg": 0, "spent_uJ": 0}
	var vapor_id := "vapor/" + rec.world_id
	var vapor_rec := book.world(vapor_id)
	if not vapor_rec:
		vapor_rec = book.create_world(vapor_id, "evaporation:" + rec.world_id)
		if vapor_rec:
			vapor_rec.components.medium_profile = "water_vapor"
			vapor_rec.components.condense_target = rec.world_id
			vapor_rec.geometry = {"carrier": "Region", "region_key": rec.world_id}
	if not vapor_rec:
		return {"vaporized_mg": 0, "spent_uJ": cost_uJ}
	var moved := {}
	var moved_total := 0
	for lot_id: String in shares:
		var s_mg := int(shares[lot_id])
		if s_mg > 0 and book.split_lot(rec.world_id, vapor_id, lot_id, s_mg):
			moved[lot_id] = s_mg
			moved_total += s_mg
	if moved_total > 0:
		if is_pool:
			(body as Pool).on_advected_water_deducted(moved_total)
		else:
			Flow.adjust_film(rec, moved, -1, book, center, radius, true)
		flow.publish(account.account_id, vapor_id, "phase_change", "thermal",
			{"region_key": rec.world_id, "position": body.global_position if is_instance_valid(body) else Vector3.ZERO},
			{"operation": operation, "mass_mg": moved_total, "provenance_mode": "in_situ_transform"},
			{"medium_profile": "water_vapor", "vapor_delta_mg": moved_total, "latent_micro_J": cost_uJ}, account.account_id)
	return {"vaporized_mg": moved_total, "spent_uJ": cost_uJ, "vapor_id": vapor_id}


func _melt_ice_rigid_proxy(ops, state: Dictionary, record: Ledger.WorldRecord, proxy: Rigid,
		budget_uJ: int, operation: String, node_id: String = "") -> Dictionary:
	var flow: Flow = state.flow
	var account: Ledger.AccountRecord = state.account
	var total_mg := Flow.total_mg(record.content.lot)
	if total_mg <= 0 or budget_uJ < Phase.FUSION_UJ_PER_MG:
		return {"melted_mg": 0}
	if not record.components.has("initial_ice_mass_mg"):
		record.components.initial_ice_mass_mg = maxi(total_mg, int(proxy._establishment.get("established_mass_mg", total_mg)))
	var init_mg := maxi(1, int(record.components.initial_ice_mass_mg))
	var proxy_pos := proxy.global_position
	var world_gen := flow.ledger.current_world_generation(record.world_id)
	var porosity := float(record.components.get("porosity_air", 0.05))
	var heat_center: Vector3 = state.get("center", proxy_pos)
	var heat_radius: float = float(state.get("radius", INF))
	var localized_multi := proxy._parts.size() >= 2 and heat_center.is_finite() and is_finite(heat_radius) and heat_radius > 0.0

	var part_weights: Array[float] = []
	var total_w := 0.0
	var avail_heated_mg := total_mg
	if localized_multi:
		if proxy.part_mass_mg.size() != proxy._parts.size():
			proxy._init_section_neck_arrays(total_mg)
		avail_heated_mg = 0
		part_weights.resize(proxy._parts.size())
		for k in proxy._parts.size():
			var p := proxy._parts[k]
			var pm_k := proxy.part_mass_mg[k]
			if pm_k <= 0:
				part_weights[k] = 0.0
				continue
			var p_world: Vector3 = proxy.global_transform * (p.frame as Transform3D).origin
			var init_sz: Vector3 = p.get("initial_size", (p.shape as BoxShape3D).size if p.shape is BoxShape3D else proxy._extent(p.shape).size)
			var half_diag := init_sz.length() * 0.35
			var d_k := maxf(0.0, p_world.distance_to(heat_center) - half_diag)
			if d_k >= heat_radius:
				part_weights[k] = 0.0
			else:
				var q := 1.0 - pow(d_k / maxf(0.12, heat_radius), 2.0)
				var w_k := q * q
				part_weights[k] = w_k
				if w_k > 0.0:
					total_w += w_k * float(pm_k)
					avail_heated_mg += pm_k
		if total_w <= 0.0 or avail_heated_mg <= 0:
			return {"melted_mg": 0}

	@warning_ignore("integer_division")
	var melt_mg := mini(avail_heated_mg, mini(budget_uJ, account.available_micro) / Phase.FUSION_UJ_PER_MG)
	if melt_mg <= 0:
		return {"melted_mg": 0}
	var cost_uJ := melt_mg * Phase.FUSION_UJ_PER_MG
	if not account.spend(operation, "thermal_J", cost_uJ):
		return {"melted_mg": 0}

	var neck_locus_world := proxy_pos
	if localized_multi:
		var dm_parts: Array[int] = []
		dm_parts.resize(proxy._parts.size())
		dm_parts.fill(0)
		var rem_melt := melt_mg
		var last_active := -1
		for k in proxy._parts.size():
			if part_weights[k] > 0.0 and proxy.part_mass_mg[k] > 0:
				last_active = k
		for k in proxy._parts.size():
			if part_weights[k] <= 0.0 or proxy.part_mass_mg[k] <= 0 or rem_melt <= 0:
				continue
			var share_k := rem_melt if k == last_active else mini(proxy.part_mass_mg[k], roundi(float(melt_mg) * (part_weights[k] * float(proxy.part_mass_mg[k])) / total_w))
			share_k = mini(share_k, mini(rem_melt, proxy.part_mass_mg[k]))
			dm_parts[k] = share_k
			rem_melt -= share_k
		if rem_melt > 0:
			for k in proxy._parts.size():
				if rem_melt <= 0:
					break
				if part_weights[k] > 0.0:
					var extra := mini(rem_melt, proxy.part_mass_mg[k] - dm_parts[k])
					dm_parts[k] += extra
					rem_melt -= extra
		var weighted_locus := Vector3.ZERO
		var dm_sum := 0
		for k in proxy._parts.size():
			if dm_parts[k] > 0:
				proxy.part_mass_mg[k] -= dm_parts[k]
				weighted_locus += (proxy.global_transform * proxy._parts[k].frame.origin) * float(dm_parts[k])
				dm_sum += dm_parts[k]
			var init_pk := maxi(1, proxy.part_initial_mass_mg[k] if k < proxy.part_initial_mass_mg.size() else proxy.part_mass_mg[k])
			var ratio_k := sqrt(clampf(float(proxy.part_mass_mg[k]) / float(init_pk), 0.0, 1.0))
			proxy.part_neck_ratio[k] = ratio_k
			var part := proxy._parts[k]
			if dm_parts[k] > 0 and part.get("shape") is BoxShape3D:
				var init_sz: Vector3 = part.get("initial_size", (part.shape as BoxShape3D).size)
				var s_xz := maxf(0.03, ratio_k)
				(part.shape as BoxShape3D).size = Vector3(init_sz.x * s_xz, init_sz.y, init_sz.z * s_xz)
				part.weight = maxf(1.0e-5, float(proxy.part_mass_mg[k]))
		if dm_sum > 0:
			neck_locus_world = weighted_locus / float(dm_sum)
		proxy.record.geometry.part_neck_ratios = proxy.part_neck_ratio

	var shares := {}
	var left := melt_mg
	var lot_keys: Array = record.content.lot.keys()
	lot_keys.sort()
	for lot: String in lot_keys:
		if left <= 0:
			break
		var take := mini(left, int(record.content.lot[lot]))
		if take > 0:
			shares[lot] = take
			left -= take
	var moved_total := 0
	var dest_rec: Ledger.WorldRecord = null
	if not shares.is_empty():
		var dest := _find_melt_destination_at(flow, proxy, neck_locus_world)
		if dest.rec:
			dest_rec = dest.rec
			var moved := {}
			for lot: String in shares:
				var s_mg := int(shares[lot])
				if s_mg > 0 and flow.ledger.split_lot(record.world_id, dest.rec.world_id, lot, s_mg):
					moved[lot] = s_mg
					moved_total += s_mg
			if moved_total > 0:
				if dest.as_film or not dest.rec.components.has("water_cell"):
					Flow.set_film_capacity(dest.rec, maxi(int(dest.rec.components.get("surface", {}).get("film_capacity_mg", 0)), Flow.wet_mass_mg(dest.rec) + moved_total))
					Flow.adjust_film(dest.rec, moved, 1, ops.book, neck_locus_world)
				else:
					var cell_dict: Dictionary = dest.rec.components.water_cell
					cell_dict.capacity_mg = maxi(int(cell_dict.capacity_mg), Flow.total_mg(dest.rec.content.lot))
					if is_instance_valid(dest.rec.engine_binding) and dest.rec.engine_binding.has_method("on_advected_water_deducted"):
						dest.rec.engine_binding.on_advected_water_deducted(-moved_total)
	var rem_mg := Flow.total_mg(record.content.lot)
	if not proxy._establishment.is_empty():
		proxy._establishment.established_mass_mg = rem_mg
	if rem_mg <= 0:
		proxy.release_control()
		var ticket := flow.ledger.control_ticket(record.world_id)
		if not ticket.is_empty():
			flow.ledger.revoke_control(record.world_id, ticket)
		record.engine_binding = null
		proxy.remove_from_group("world_body")
		proxy.collision_layer = 0
		proxy.collision_mask = 0
		proxy.hide()
		proxy.queue_free()
	else:
		proxy.mass = maxf(0.05, float(rem_mg) / Flow.MG_PER_KG)
		if localized_multi:
			proxy._update_center()
	flow.publish(account.account_id, record.world_id, "phase_change", "thermal",
		{"region_key": record.world_id, "position": neck_locus_world},
		{"operation": operation, "mass_mg": moved_total, "provenance_mode": "in_situ_transform"},
		{"medium_profile": "ice", "ice_delta_mg": -moved_total, "latent_micro_J": cost_uJ}, account.account_id)
	var phase_dt := float(state.get("phase_dt_s", 0.0))
	var drip_rate := float(moved_total) / phase_dt if phase_dt > 0.0 else 0.0
	if ops.runner and ops.runner.has_readout():
		var heat_locus: Vector3 = heat_center if heat_center.is_finite() else neck_locus_world
		var melt_pkt := {
			"mode": "melt",
			"world_id": record.world_id,
			"world_generation": world_gen,
			"initial_mass_mg": init_mg,
			"remaining_mass_mg": rem_mg,
			"melted_delta_mg": moved_total if moved_total > 0 else melt_mg,
			"fraction": clampf(float(rem_mg) / float(init_mg), 0.0, 1.0),
			"melt_progress": clampf(1.0 - float(rem_mg) / float(init_mg), 0.0, 1.0),
			"bed": proxy_pos,
			"footprint": record.geometry.get("size_m", Vector3(0.45, 0.45, 0.45)),
			"heat_locus_world": heat_locus,
			"neck_locus_world": neck_locus_world,
			"drip_rate_mg_s": drip_rate,
			"heat_radius_m": heat_radius if is_finite(heat_radius) else 1.5,
			"position": neck_locus_world,
			"porosity_air": porosity,
			"latent_flux_w": float(cost_uJ) / (MICRO * phase_dt) if phase_dt > 0.0 else 0.0,
			"step_id": node_id,
			"process": node_id,
			"phenomenon_id": ops.runner._phenomenon_id,
			"phenomenon_generation": ops.runner._phenomenon_generation,
		}
		if localized_multi:
			melt_pkt["part_neck_ratios"] = proxy.part_neck_ratio
		ops.runner.publish_readout("phase_fraction", melt_pkt)
		if dest_rec != null and moved_total > 0:
			var is_dest_pool := is_instance_valid(dest_rec.engine_binding) and dest_rec.engine_binding is Pool
			var wet_now := (dest_rec.engine_binding as Pool).total_liquid_mg() if is_dest_pool else Flow.wet_mass_mg(dest_rec)
			var surf_area := maxf(0.25, float(dest_rec.components.get("surface", {}).get("area_m2", PI * 1.2 * 1.2)))
			var dep_y := dest_rec.engine_binding.global_position.y if is_instance_valid(dest_rec.engine_binding) else 0.0
			ops.runner.publish_readout("surface_deposit", {
				"step_id": node_id,
				"process": node_id,
				"world_id": dest_rec.world_id,
				"source_world_id": record.world_id,
				"medium": "water",
				"mode": "meltwater",
				"wet_mass_mg": wet_now,
				"mass_mg": wet_now,
				"delta_wet_mg": moved_total,
				"position": Vector3(neck_locus_world.x, dep_y, neck_locus_world.z),
				"thickness_m": float(wet_now) / (1_000_000_000.0 * surf_area),
				"radius_m": clampf(sqrt(surf_area) * 0.25, 0.45, 1.35),
				"area_m2": surf_area,
				"phenomenon_id": ops.runner._phenomenon_id,
				"phenomenon_generation": ops.runner._phenomenon_generation,
			})
	var severed_upper: RigidBody3D = null
	if localized_multi and rem_mg > 0 and proxy.has_anchored_sections():
		var sever_idx := _find_melt_sever_section(proxy)
		if sever_idx >= 0:
			var sever_meta := {
				"step_id": node_id,
				"process": node_id,
				"phenomenon_id": ops.runner._phenomenon_id if ops.runner else "",
				"phenomenon_generation": ops.runner._phenomenon_generation if ops.runner else 1,
			}
			severed_upper = proxy.execute_melt_sever(sever_idx, ops.runner.readout_bus if ops.runner else null, sever_meta)
	return {"melted_mg": moved_total, "dest_rec": dest_rec, "severed_upper": severed_upper}


## Euler-Bernoulli flexural moment & shear instability criterion across anchored compound neck sections.
static func _find_melt_sever_section(proxy: Rigid) -> int:
	var n := proxy._parts.size()
	if n < 2 or proxy.part_mass_mg.size() != n:
		return -1
	var weakest := -1
	var min_ratio := 0.85
	for k in n:
		if k < proxy.anchored_part_mask.size() and proxy.anchored_part_mask[k] != 0:
			continue
		if proxy.part_mass_mg[k] <= 0:
			return k
		if proxy.part_neck_ratio[k] < min_ratio:
			min_ratio = proxy.part_neck_ratio[k]
			weakest = k
	if weakest < 0:
		return -1
	var neck_pos: Vector3 = proxy.global_transform * (proxy._parts[weakest].frame as Transform3D).origin
	var init_sz: Vector3 = proxy._parts[weakest].get("initial_size", Vector3(0.32, 0.32, 0.32))
	var r0 := 0.5 * minf(init_sz.x, init_sz.z)
	var r_res := r0 * proxy.part_neck_ratio[weakest]
	var upper_mass_kg := 0.0
	var moment_vec := Vector3.ZERO
	for j in range(weakest + 1, n):
		var m_j := float(proxy.part_mass_mg[j]) / Flow.MG_PER_KG
		upper_mass_kg += m_j
		var p_j: Vector3 = proxy.global_transform * (proxy._parts[j].frame as Transform3D).origin
		moment_vec += (p_j - neck_pos).cross(Vector3(0.0, -9.81 * m_j, 0.0))
	if upper_mass_kg <= 0.0:
		return -1
	var shear_load := upper_mass_kg * 9.81
	var ecc := maxf(0.05, r0 * (1.0 - proxy.part_neck_ratio[weakest]) * 0.45)
	var moment_load := moment_vec.length() + shear_load * ecc
	const SIGMA_FLEX_PA := 65_000.0
	const TAU_SHEAR_PA := 45_000.0
	var moment_cap := SIGMA_FLEX_PA * (PI * 0.25) * r_res * r_res * r_res
	var shear_cap := TAU_SHEAR_PA * PI * r_res * r_res
	if moment_load > moment_cap or shear_load > shear_cap:
		return weakest
	return -1


static func _find_melt_destination(flow: Flow, body: Node3D) -> Dictionary:
	return _find_melt_destination_at(flow, body, body.global_position)


static func _find_melt_destination_at(flow: Flow, body: Node3D, here: Vector3) -> Dictionary:
	if not is_instance_valid(body):
		return {"rec": null, "as_film": false}
	for rec: Ledger.WorldRecord in flow.ledger.bound_worlds():
		var b := rec.engine_binding
		if not is_instance_valid(b) or b == body or not (b is Pool):
			continue
		if bool(rec.components.get("water_cell", {}).get("partitioned_section", false)):
			continue
		var fp: Vector2 = rec.geometry.get("footprint_m", Vector2.ZERO)
		var local_p := b.to_local(here)
		if fp != Vector2.ZERO and absf(local_p.x) <= fp.x * 0.5 and absf(local_p.z) <= fp.y * 0.5:
			return {"rec": rec, "as_film": false}
	if body.is_inside_tree() and body.get_world_3d() != null:
		var exclude: Array[RID] = [body.get_rid()]
		var space := body.get_world_3d().direct_space_state
		for _step in 6:
			var query := PhysicsRayQueryParameters3D.create(here + Vector3.UP * 0.35, here + Vector3.DOWN * 8.0)
			query.exclude = exclude
			var hit := space.intersect_ray(query)
			if hit.is_empty():
				break
			var col := hit.collider as PhysicsBody3D
			if is_instance_valid(col) and col is Pool:
				var pool_rec := flow.ledger.record_for_body(col)
				if pool_rec and not bool(pool_rec.components.get("water_cell", {}).get("partitioned_section", false)):
					return {"rec": pool_rec, "as_film": false}
				exclude.append(hit.rid)
				continue
			if is_instance_valid(col) and col is StaticBody3D:
				var f_rec := flow.ledger.record_for_body(col)
				if not f_rec:
					var sid := ChannelReceipt.body_id(col)
					if sid.is_empty() or flow.ledger.world(sid) != null:
						sid = "shore_surface/%d" % col.get_instance_id()
					f_rec = flow.ledger.world(sid)
					if not f_rec:
						f_rec = flow.ledger.create_world(sid, "courtyard_floor", col)
				return {"rec": f_rec, "as_film": true}
			if is_instance_valid(col):
				exclude.append(hit.rid)
			else:
				break
	var best_rec: Ledger.WorldRecord = null
	var best_film := false
	var best_d := INF
	if not is_instance_valid(body):
		return {"rec": null, "as_film": false}
	for rec: Ledger.WorldRecord in flow.ledger.bound_worlds():
		if not is_instance_valid(rec.engine_binding) or rec.engine_binding == body:
			continue
		if rec.components.has("surface") or (rec.engine_binding is Pool and not bool(rec.components.get("water_cell", {}).get("partitioned_section", false))):
			var d := here.distance_to(rec.engine_binding.global_position)
			if d < best_d:
				best_d = d
				best_rec = rec
				best_film = rec.components.has("surface") and not rec.components.has("water_cell")
	return {"rec": best_rec, "as_film": best_film}


func change_phase(ops, node_id: String, state: Dictionary, id: String, due: int, freezing: bool) -> void:
	var targets: Array = state.targets
	var remaining := due
	var center: Vector3 = state.get("center", Vector3.INF)
	var radius: float = float(state.get("radius", INF))
	var account_id: String = state.account.account_id
	var host_hall := ops.host() as Hall if ops and ops.has_method("host") else null
	var aero_ctx := host_hall.sample_aerodynamic_context(center, radius) if host_hall else {}
	var wind_dir: Vector3 = aero_ctx.get("wind_dir", Vector3.RIGHT)
	var readout_meta := {
		"step_id": node_id,
		"process": node_id,
		"phase_dt_s": state.get("phase_dt_s", 0.0),
		"freeze_porosity_air": state.get("porosity_air", 0.0),
		"sweep_from": state.get("prev_center", center),
		"cast_id": ops.runner._cast,
		"phenomenon_id": ops.runner._phenomenon_id,
		"phenomenon_generation": ops.runner._phenomenon_generation,
	}
	if freezing and remaining >= Phase.FUSION_UJ_PER_MG and host_hall != null:
		var vapor_layers := host_hall.find_coolable_vapor_layers(center, radius)
		for vi in vapor_layers.size():
			var v_allot := remaining if targets.is_empty() else maxi(Phase.FUSION_UJ_PER_MG, remaining / 2)
			var opt_id := vapor_layers[vi]
			var vapor_ids: Array = host_hall.optical.get(opt_id, {}).get("vapor_world_ids", [])
			var emitter_id := String(vapor_ids[0]) if not vapor_ids.is_empty() else String(opt_id)
			var v_op := "%s/vapor/%d/%d" % [id, Engine.get_physics_frames(), vi]
			var v_res := host_hall.crystallize_vapor_layer(
				opt_id, state.account, v_op, mini(v_allot, remaining), center, radius, ops.runner, node_id, wind_dir
			)
			var deposited_heat := int(v_res.get("spent_uJ", 0))
			remaining -= deposited_heat
			if remaining < Phase.FUSION_UJ_PER_MG:
				break
	for i in targets.size():
		var record: Ledger.WorldRecord = targets[i]
		var body: Node3D = record.engine_binding
		if not is_instance_valid(body):
			continue
		@warning_ignore("integer_division")
		var allotment := remaining / (targets.size() - i)
		if allotment < Phase.FUSION_UJ_PER_MG:
			continue
		var before: int = state.account.available_micro
		var operation := "%s/%d/%d" % [id, Engine.get_physics_frames(), i]
		var local_center := center
		var local_radius := radius
		if local_center.is_finite() and is_finite(local_radius):
			var dist := _receiver_distance(record, body, local_center)
			if i == 0:
				local_radius = minf(local_radius, 0.72 + float(state.get("elapsed", 0.0)) * 0.45)
			else:
				local_center = body.global_position
				local_radius = maxf(local_radius, dist + 1.0)
		var diag := {}
		Phase.apply_thermal_flux(state.flow, record.world_id, account_id, operation,
			-allotment if freezing else allotment, local_center, local_radius, ops.runner.readout_bus, readout_meta, diag)
		remaining -= before - int(state.account.available_micro)
	if freezing and remaining >= Phase.FUSION_UJ_PER_MG:
		var streams := Gather.find_freezable_streams(ops.book, center, radius)
		for s: Gather in streams:
			if remaining < Phase.FUSION_UJ_PER_MG or int(state.account.available_micro) < Phase.FUSION_UJ_PER_MG:
				break
			var before_s := int(state.account.available_micro)
			var host_node: Node3D = ops.host() as Node3D if ops and ops.has_method("host") else null
			var bus_obj: Object = ops.runner.get("readout_bus") if ops and ops.runner else null
			var stream_phi := maxf(float(state.get("porosity_air", 0.0)), Snow.phase_porosity({}, {}, aero_ctx))
			var op_name := "%s/inflight/%d" % [id, Engine.get_physics_frames()]
			var cool_budget := mini(remaining, int(state.account.available_micro))
			var dt_s := float(state.get("phase_dt_s", 0.0))
			if dt_s > 0.0 and cool_budget < s.in_flight_mg * Phase.FUSION_UJ_PER_MG:
				s.apply_cooling_flux(host_node, state.account, op_name, cool_budget, dt_s,
					center, radius, aero_ctx, bus_obj, readout_meta, ops.queue, stream_phi)
			else:
				s.freeze_in_flight_to_rigid(host_node, state.account, op_name,
					center, radius, stream_phi, bus_obj, readout_meta, ops.queue)
			remaining -= before_s - int(state.account.available_micro)
