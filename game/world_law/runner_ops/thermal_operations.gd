extends RefCounted
## Finite heat accounts are issued from the admitted phase mass or heat rate.
const Ledger = preload("res://world_law/world_ledger.gd")
const Phase = preload("res://world_law/capabilities/phase_change.gd")
const Thermal = preload("res://world_law/capabilities/thermal_exchange.gd")
const Flow = preload("res://world_law/capabilities/material_flow.gd")
const Pool = preload("res://world_law/proxies/water_pool_proxy.gd")
const Rigid = preload("res://world_law/proxies/rigid_proxy.gd")
const Hall = preload("res://world_law/hall_world.gd")
const MICRO := 1_000_000.0


func apply(ops, node: Dictionary, rule: Dictionary, job: Dictionary, center: Vector3,
		radius: float, id: String, dt: float) -> void:
	var op: Dictionary = job.op
	var warming: bool = op.ability == "warm"
	var key: String = ops.provider_key(op)
	if not node.providers.has(key):
		var state := {"kind": "thermal", "elapsed": 0.0, "advanced": 0.0, "applied_micro": 0,
			"center": center, "radius": radius}
		node.providers[key] = state
		var targets: Array[Ledger.WorldRecord] = []
		var wet_surfaces: Array[Ledger.WorldRecord] = []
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
			elif not warming and record.components.has("surface") and Flow.wet_mass_mg(record) > 0:
				wet_surfaces.append(record)
		if not warming:
			targets = connected(pool_map, center, op, radius, INF)
			if targets.is_empty() and not wet_surfaces.is_empty():
				wet_surfaces.sort_custom(func(a: Ledger.WorldRecord, b: Ledger.WorldRecord):
					return _receiver_distance(a, a.engine_binding, center) < _receiver_distance(b, b.engine_binding, center))
				targets = [wet_surfaces[0]]
			state.pools = pool_map
		targets.sort_custom(func(a, b): return a.world_id < b.world_id)
		state.targets = targets
		state.flow = Flow.new(book, ops.queue)
		if targets.is_empty():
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
	state.center = center
	state.radius = radius
	var account: Ledger.AccountRecord = state.account
	if not account or account.available_micro <= 0:
		return
	# Commit in finite slices instead of rebuilding an ice collider every physics tick.
	state.elapsed += dt if dt > 0.0 else float(node.duration)
	if state.elapsed - state.advanced < 0.095 and state.elapsed + 1e-9 < float(node.duration):
		return
	state.advanced = state.elapsed
	var progress := minf(1.0, float(state.elapsed) / maxf(0.05, float(node.duration)))
	var due := mini(account.available_micro,
		maxi(0, roundi(float(state.total_micro) * progress) - int(state.applied_micro)))
	if due <= 0:
		return
	var initial := account.available_micro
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


static func _is_warm_target(record: Ledger.WorldRecord, body: Node3D) -> bool:
	if not is_instance_valid(body) or body.is_queued_for_deletion():
		return false
	if record.components.has("thermal"):
		return true
	if body is Pool and (body as Pool).total_ice_mg() > 0:
		return true
	if body is Rigid and record.components.get("medium_profile", "") == "ice" and Flow.total_mg(record.content.lot) > 0:
		return true
	if record.components.has("surface") and Flow.frost_mass_mg(record) > 0:
		return true
	return false


static func _receiver_distance(record: Ledger.WorldRecord, body: Node3D, center: Vector3) -> float:
	if body is Pool:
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
	found.sort_custom(func(a: Ledger.WorldRecord, b: Ledger.WorldRecord): return a.world_id < b.world_id)
	return found


func warm_accounts(ops, node_id: String, state: Dictionary, rule: Dictionary, id: String, due: int, progress: float) -> void:
	var center: Vector3 = state.get("center", Vector3.INF)
	var radius: float = float(state.get("radius", INF))
	var targets := _collect_warm_targets(ops, rule, center, radius)
	if targets.is_empty():
		targets = state.targets
	else:
		state.targets = targets
	var thermal_targets: Array[Ledger.WorldRecord] = []
	var ice_targets: Array[Ledger.WorldRecord] = []
	for record in targets:
		var body := record.engine_binding
		if not is_instance_valid(body) or body.is_queued_for_deletion():
			continue
		if body is Pool and (body as Pool).total_ice_mg() > 0:
			ice_targets.append(record)
		elif body is Rigid and record.components.get("medium_profile", "") == "ice" and Flow.total_mg(record.content.lot) > 0:
			ice_targets.append(record)
		elif record.components.has("surface") and Flow.frost_mass_mg(record) > 0 and not record.components.has("thermal"):
			ice_targets.append(record)
		elif record.components.has("thermal"):
			thermal_targets.append(record)

	var account: Ledger.AccountRecord = state.account
	var evaporated_mg := 0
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
				evaporated_mg += maxi(0, wet_before - Flow.wet_mass_mg(record))

	var melted_mg := 0
	var steam_pos := center if center.is_finite() else Vector3.ZERO
	var steam_world_id := ""
	if not ice_targets.is_empty() and due > 0:
		var readout_meta := {
			"step_id": node_id,
			"process": node_id,
			"cast_id": ops.runner._cast,
			"phenomenon_id": ops.runner._phenomenon_id,
			"phenomenon_generation": ops.runner._phenomenon_generation,
		}
		var rem_latent := mini(due, account.available_micro)
		for i in ice_targets.size():
			var record: Ledger.WorldRecord = ice_targets[i]
			var body := record.engine_binding
			if not is_instance_valid(body):
				continue
			if steam_world_id.is_empty():
				steam_world_id = record.world_id
				steam_pos = center if center.is_finite() else body.global_position
			@warning_ignore("integer_division")
			var share := mini(account.available_micro, rem_latent / (ice_targets.size() - i))
			if share < Phase.FUSION_UJ_PER_MG:
				continue
			var op_key := "%s/melt/%d/%d" % [id, Engine.get_physics_frames(), i]
			if body is Rigid:
				var before_uJ := account.available_micro
				melted_mg += _melt_ice_rigid_proxy(ops, state, record, body as Rigid, share, op_key)
				rem_latent -= before_uJ - account.available_micro
			else:
				var before_uJ := account.available_micro
				var diag := {}
				var res := Phase.apply_thermal_flux(state.flow, record.world_id, account.account_id,
					op_key, share, center, radius, ops.runner.readout_bus, readout_meta, diag)
				var d_ice := int(res.get("melted_delta_mg", 0))
				if d_ice == 0:
					d_ice = maxi(0, -int(res.get("delta_ice_mg", 0)))
				melted_mg += d_ice
				rem_latent -= before_uJ - account.available_micro

	if melted_mg > 0 or evaporated_mg > 0:
		if steam_world_id.is_empty() and not thermal_targets.is_empty():
			steam_world_id = thermal_targets[0].world_id
			if is_instance_valid(thermal_targets[0].engine_binding):
				steam_pos = thermal_targets[0].engine_binding.global_position
		var steam_r := clampf(radius * 0.65, 1.4, 3.6) if is_finite(radius) else 2.2
		var trans := clampf(0.58 - 0.25 * minf(1.0, float(melted_mg + evaporated_mg) / 1_500_000.0), 0.22, 0.65)
		if steam_world_id.is_empty():
			steam_world_id = id
		var host_world := ops.host() as Node3D
		if is_instance_valid(host_world) and host_world is Hall:
			(host_world as Hall).register_steam_occlusion(id + "/steam", steam_pos, steam_r, trans, 4.0)
		ops.runner.publish_readout("surface_deposit", {
			"step_id": node_id,
			"world_id": steam_world_id,
			"medium": "steam",
			"position": steam_pos,
			"thickness_m": steam_r,
			"mass_mg": melted_mg + evaporated_mg,
			"remaining_stock_mg": 0,
			"area_m2": PI * steam_r * steam_r,
		})
		ops.runner.publish_readout("perceptual_channel", {
			"step_id": node_id,
			"world_id": steam_world_id,
			"channel": "steam_sight",
			"transmission": trans,
			"active": true,
		})


func _melt_ice_rigid_proxy(ops, state: Dictionary, record: Ledger.WorldRecord, proxy: Rigid,
		budget_uJ: int, operation: String) -> int:
	var flow: Flow = state.flow
	var account: Ledger.AccountRecord = state.account
	var total_mg := Flow.total_mg(record.content.lot)
	if total_mg <= 0 or budget_uJ < Phase.FUSION_UJ_PER_MG:
		return 0
	@warning_ignore("integer_division")
	var melt_mg := mini(total_mg, mini(budget_uJ, account.available_micro) / Phase.FUSION_UJ_PER_MG)
	if melt_mg <= 0:
		return 0
	var cost_uJ := melt_mg * Phase.FUSION_UJ_PER_MG
	if not account.spend(operation, "thermal_J", cost_uJ):
		return 0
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
	if not shares.is_empty():
		var dest := _find_melt_destination(flow, proxy)
		if dest.rec:
			var moved := {}
			for lot: String in shares:
				var s_mg := int(shares[lot])
				if s_mg > 0 and flow.ledger.split_lot(record.world_id, dest.rec.world_id, lot, s_mg):
					moved[lot] = s_mg
					moved_total += s_mg
			if moved_total > 0:
				if dest.as_film or not dest.rec.components.has("water_cell"):
					Flow.set_film_capacity(dest.rec, maxi(int(dest.rec.components.get("surface", {}).get("film_capacity_mg", 0)), Flow.wet_mass_mg(dest.rec) + moved_total))
					Flow.adjust_film(dest.rec, moved, 1)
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
	flow.publish(account.account_id, record.world_id, "phase_change", "thermal",
		{"region_key": record.world_id, "position": proxy.global_position},
		{"operation": operation, "mass_mg": moved_total, "provenance_mode": "in_situ_transform"},
		{"medium_profile": "ice", "ice_delta_mg": -moved_total, "latent_micro_J": cost_uJ}, account.account_id)
	return moved_total


static func _find_melt_destination(flow: Flow, body: Node3D) -> Dictionary:
	var here := body.global_position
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
	var readout_meta := {
		"step_id": node_id,
		"process": node_id,
		"cast_id": ops.runner._cast,
		"phenomenon_id": ops.runner._phenomenon_id,
		"phenomenon_generation": ops.runner._phenomenon_generation,
	}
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
