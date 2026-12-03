extends RefCounted
## Finite heat accounts are issued from the admitted phase mass or heat rate.
const Ledger = preload("res://world_law/world_ledger.gd")
const Phase = preload("res://world_law/capabilities/phase_change.gd")
const Thermal = preload("res://world_law/capabilities/thermal_exchange.gd")
const Flow = preload("res://world_law/capabilities/material_flow.gd")
const Pool = preload("res://world_law/proxies/water_pool_proxy.gd")
const MICRO := 1_000_000.0


func apply(ops, node: Dictionary, rule: Dictionary, job: Dictionary, center: Vector3,
		radius: float, id: String, dt: float) -> void:
	var op: Dictionary = job.op
	var warming: bool = op.ability == "warm"
	var key: String = ops.provider_key(op)
	if not node.providers.has(key):
		var state := {"kind": "thermal", "elapsed": 0.0, "advanced": 0.0, "applied_micro": 0}
		node.providers[key] = state
		var targets: Array[Ledger.WorldRecord] = []
		var book: Ledger = ops.book
		var pool_map := {}
		for record in book.bound_worlds():
			var body := record.engine_binding
			if not ops._allows(body, rule) or body.global_position.distance_to(center) > radius:
				continue
			if warming and record.components.has("thermal"):
				targets.append(record)
			elif not warming and body is Pool:
				pool_map[record.world_id] = record
		if not warming:
			targets = connected(pool_map, center, op, radius, INF)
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
		var total_micro := roundi(float(units.heat_per_s) * scale * node.duration * MICRO) if warming \
			else roundi(float(units.phase_mass) * scale * MICRO) * Phase.FUSION_UJ_PER_MG
		state.account = book.open_account(id + "/thermal", "thermal_J", total_micro)
		state.total_micro = total_micro
	var state: Dictionary = node.providers[key]
	var account: Ledger.AccountRecord = state.account
	if not account or account.available_micro <= 0:
		return
	# Commit in finite slices instead of rebuilding an ice collider every physics tick.
	state.elapsed += dt if dt > 0.0 else float(node.duration)
	if state.elapsed - state.advanced < 0.095 and state.elapsed + 1e-9 < float(node.duration):
		return
	state.advanced = state.elapsed
	var due := mini(account.available_micro,
		maxi(0, roundi(state.total_micro * minf(1.0, state.elapsed / float(node.duration))) - state.applied_micro))
	if due <= 0:
		return
	var initial := account.available_micro
	if warming:
		warm_accounts(state, id, due)
	else:
		var propagation: Dictionary = op.get("propagation", {})
		var travel := float(propagation.get("speed_m_s", INF)) * float(state.elapsed)
		state.targets = connected(state.pools, center, op, radius, travel)
		change_phase(ops, node.id, state, id, due, op.ability != "melt")
	state.applied_micro += initial - account.available_micro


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
		var distance := body.global_position.distance_squared_to(center)
		if distance > radius * radius:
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


func warm_accounts(state: Dictionary, id: String, due: int) -> void:
	var targets: Array = state.targets
	var thermal := Thermal.new(state.flow)
	var remaining := due
	for i in targets.size():
		var record: Ledger.WorldRecord = targets[i]
		if not is_instance_valid(record.engine_binding):
			continue
		@warning_ignore("integer_division")
		var share := remaining / (targets.size() - i)
		if share > 0 and thermal.exchange(record.world_id, state.account.account_id,
				"%s/%d/%d" % [id, Engine.get_physics_frames(), i], share) == "committed":
			remaining -= share


func change_phase(ops, node_id: String, state: Dictionary, id: String, due: int, freezing: bool) -> void:
	var targets: Array = state.targets
	var remaining := due
	for i in targets.size():
		var record: Ledger.WorldRecord = targets[i]
		var pool := record.engine_binding as Pool if is_instance_valid(record.engine_binding) else null
		if not pool:
			continue
		@warning_ignore("integer_division")
		var allotment := remaining / (targets.size() - i)
		var heat: Dictionary = record.components.get("thermal", {})
		if not heat.is_empty():
			var shift := roundi(Phase.MELTING_K * float(heat.heat_capacity_J_per_K) * MICRO) - int(heat.sensible_micro_J)
			allotment -= absi(mini(shift, 0) if freezing else maxi(shift, 0))
		if allotment < Phase.FUSION_UJ_PER_MG:
			continue
		var before: int = state.account.available_micro
		var lots: Array = record.content.lot.keys()
		lots.sort()
		for lot in lots:
			@warning_ignore("integer_division")
			var cap := allotment / Phase.FUSION_UJ_PER_MG
			var ice: Dictionary = record.components.water_cell.ice_lots
			var amount := mini(cap, pool.flow.liquid_mg(record, lot) if freezing else int(ice.get(lot, 0)))
			if amount <= 0:
				continue
			var operation := "%s/%d/%d/%s" % [id, Engine.get_physics_frames(), i, lot]
			var account_id: String = state.account.account_id
			var status := Phase.freeze(pool, lot, amount, account_id, operation) if freezing \
				else Phase.melt(pool, lot, amount, account_id, operation)
			if status == "committed":
				allotment -= amount * Phase.FUSION_UJ_PER_MG
		remaining -= before - int(state.account.available_micro)
		var frozen := Flow.total_mg(record.components.water_cell.ice_lots)
		var total := Flow.total_mg(record.content.lot)
		var xz: Vector2 = record.geometry.get("footprint_m", Vector2(2.0, 2.0))
		var capacity_mg := maxi(1, int(record.components.water_cell.get("capacity_mg", total)))
		var depth := float(capacity_mg) / maxf(1.0, Pool.ICE_DENSITY_MG_M3 * xz.x * xz.y)
		ops.runner.publish_readout("phase_fraction", {"step_id": node_id, "process": node_id,
			"world_id": record.world_id, "ice_mass_mg": frozen, "total_mass_mg": total,
			"fraction": float(frozen) / maxi(1, total), "bed": pool.global_position,
			"footprint": Vector3(xz.x, depth, xz.y)})
