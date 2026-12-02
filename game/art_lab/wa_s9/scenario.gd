extends Node3D
## Fixed-step counterfactuals shared by the independent unit runner and the lab.
const Ledger = preload("res://world_law/world_ledger.gd")
const Flow = preload("res://world_law/capabilities/material_flow.gd")
const Thermal = preload("res://world_law/capabilities/thermal_exchange.gd")
const Reactor = preload("res://world_law/capabilities/compression_reactor.gd")
const Well = preload("res://world_law/proxies/anomaly_well_proxy.gd")
const MG := 1_000_000
const CENTER := Vector3(0, 1.45, 0)
const RADIUS := 3.8
const TAKES := ["s9_1", "s9_2", "s9_3_well", "s9_3_chamber", "s9_4", "s9_5"]
const PHASES := ["bare_well", "compacted_solid", "molten_reactor", "degenerate_core", "horizon_collapsed"]
const FIELD := {"s9_1": 7.0, "s9_2": 1.3, "s9_3_well": 2.8, "s9_3_chamber": 2.8, "s9_4": 6.5, "s9_5": 10.5}
const RELEASE_TICKS := {"s9_1": 300, "s9_2": 470, "s9_3_well": 500, "s9_3_chamber": 500, "s9_4": 690, "s9_5": 290}
const WET_WOOD_MG := 800
const TRAY_MG := 1100

static var _feed_mesh := BoxMesh.new()

var take := "s9_4"
var compression_reference: Node
var ledger := Ledger.new()
var queue := ChannelReceipt.TickQueue.new()
var reactor: Reactor
var well: Well
var tick := 0
var done := false
var setup_ok := true
var dry: Ledger.WorldRecord
var wet: Ledger.WorldRecord
var tray: Ledger.WorldRecord
var stone: Ledger.WorldRecord
var probe: Ledger.WorldRecord
var mortar: Ledger.WorldRecord
var phase_log: Array[String]
var jumps: Array[Dictionary]
var capture_log: Array[Dictionary]
var thermal_receipts := 0
var thermal_exchange_micro_J := 0
var thermal_ignitions: Array[String]
var steam_mg := {}
var shock_receipts := 0
var shock_effect_id := ""
var detach_log: Array[Dictionary]
var peak_mass_error_mg := 0
var peak_energy_error_micro_J := 0
var final_state: Dictionary
var outcome: Dictionary
var emission_at_release_micro_J := 0
var product_start_K := 0.0
var molten_probe_ticks := 0
var degenerate_probe_ticks := 0
var molten_probe_delta_micro_J := 0
var degenerate_probe_delta_micro_J := 0
var horizon_ticks := 0
var horizon_start_tick := 0
var horizon_probe_delta_micro_J := 0
var last_window_probe_delta_micro_J := 0
var horizon_violations := 0
var dry_ever_burning := false
var work_before_release_J := 0.0
var release_tick := 0
var _last_probe_micro_J := 0
var _probe_window: Array[int] = []
var _thermal_refs: Array
var _feed_serial := 0
var _mortar_part: Mortar


func _ready() -> void:
	process_physics_priority = 20 if take == "s9_3_chamber" else 10
	var floor_body := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	floor_shape.shape = BoxShape3D.new()
	floor_shape.shape.size = Vector3(11, 0.4, 11)
	floor_body.position.y = -0.2
	floor_body.add_child(floor_shape)
	add_child(floor_body)
	dry = _receiver("dry_wood", Vector3(-1.28, 0.95, 0.68), Vector3(0.25, 0.12, 0.65), Color("#796044"), 7.0, 605.0)
	wet = _receiver("wet_wood", Vector3(1.26, 0.95, 0.73), Vector3(0.25, 0.12, 0.65), Color("#675b46"), 8.0, 605.0)
	stone = _receiver("stone_probe", Vector3(0.8, 0.4, -1.31), Vector3(0.45, 0.35, 0.4), Color("#827d71"), 125.0)
	tray = _receiver("water_tray", Vector3(-0.48, 0.42, -1.7), Vector3(0.61, 0.12, 0.43), Color("#689899"), 30.0)
	probe = _receiver("insulated_probe", Vector3(0.0, 0.52, 1.76), Vector3(0.18, 0.19, 0.18), Color("#c2ad78"), 80.0)
	_add_film(wet, WET_WOOD_MG)
	_add_film(tray, TRAY_MG)
	_thermal_refs = [dry, wet, stone, tray, probe] if take != "s9_4" else [probe]
	_last_probe_micro_J = probe.components.thermal.sensible_micro_J
	if take == "s9_4":
		_mortar_part = Mortar.new()
		_mortar_part.position = CENTER + Vector3(0, 0, -2.0)
		_mortar_part.host = self
		add_child(_mortar_part)
		mortar = ledger.create_world("mortar", "architecture", _mortar_part)
		mortar.components = {"medium_profile": "rock", "structure": {"tier": "mortared_stone"}}
		_mortar_part.set_meta("world_id", mortar.world_id)
		_mortar_part.mortar_record = mortar
		setup_ok = ledger.issue_lot(mortar.world_id, "mortar/lot", "rock", 25 * MG) and setup_ok
	if take == "s9_3_chamber":
		reactor = Reactor.new()
		setup_ok = reactor.attach(ledger, "closed_chamber", to_global(CENTER), FIELD[take], RADIUS, queue, _thermal_refs) and setup_ok
	else:
		well = Well.new()
		add_child(well)
		var mana := ledger.open_account("caster", "mana", 35_000_000_000)
		var targets := [mortar] if mortar else []
		setup_ok = well.attach(self, "well", to_global(CENTER), FIELD[take], RADIUS, 0.22, mana, queue, targets, _thermal_refs) and setup_ok
		reactor = well.reactor
	if take == "s9_5" and reactor:
		reactor.horizon_release_mode = "vapor"


func compression_bodies(_center: Vector3, _radius: float) -> Array:
	return get_children().filter(func(node: Node): return node is RigidBody3D)


func _physics_process(dt: float) -> void:
	if not setup_ok:
		done = true
		return
	var at_end := int(RELEASE_TICKS[take])
	tick += 1
	if not done:
		_feed(tick)
		if take == "s9_3_chamber":
			_chamber_step(dt)
		_observe_active_tick()
		if tick == at_end:
			finish("counterfactual_complete")
	_observe_receipts()
	for balance: Dictionary in ledger.lot_balances().values():
		peak_mass_error_mg = maxi(peak_mass_error_mg, absi(balance.issued_mg - balance.balance_mg))
	peak_energy_error_micro_J = maxi(peak_energy_error_micro_J, absi(reactor.energy_audit().balance_error_micro_J))


func _feed(at_tick: int) -> void:
	match take:
		"s9_2":
			if at_tick == 24:
				_feed_rock(20, Vector3(2.6, 0, -0.75))
				_feed_rock(30, Vector3(-2.5, 0, 0.45))
		"s9_3_well":
			if at_tick == 24:
				_feed_rock(20, Vector3(2.4, 0, -0.75))
				_feed_rock(30, Vector3(-2.7, 0, 0.8))
				_feed_rock(35, Vector3(0.5, 0, -2.8))
		"s9_4":
			match at_tick:
				24: _feed_rock(3, Vector3(2.5, 0, -0.6))
				95: _feed_rock(12, Vector3(-2.5, 0, 0.6))
				180: _feed_rock(50, Vector3(2.4, 0, 0.72))
				285: _feed_rock(75, Vector3(-2.8, 0, -0.5))
				345: _feed_rock(85, Vector3(2.7, 0, -0.8))
		"s9_5":
			if at_tick == 24:
				_feed_rock(95, Vector3(-2.7, 0, 0.5))


func _feed_rock(kg: int, offset: Vector3, medium := "rock") -> Ledger.WorldRecord:
	_feed_serial += 1
	var id := "feed/%02d" % _feed_serial
	var body := _rock_body(kg, CENTER + offset, medium == "ice", _feed_serial)
	body.set_meta("world_id", id)
	var record := ledger.create_world(id, "feedstock", body)
	record.components.medium_profile = medium
	setup_ok = ledger.issue_lot(id, id + "/lot", medium, kg * MG) and setup_ok
	return record


func _chamber_step(dt: float) -> void:
	if is_instance_valid(compression_reference) and compression_reference.reactor:
		# Replay the measured positive mechanical input with a piston on an
		# independent load. The reference supplies only a joule reading.
		var reference_mass: int = compression_reference.reactor.ingested_mass_mg
		if compression_reference.done:
			reference_mass = compression_reference.outcome.get("mass_mg", 0)
		if reference_mass == 85 * MG:
			if reactor.ingested_mass_mg == 0:
				_load_chamber()
			var delta_J: float = compression_reference.reactor.compression_work_J - reactor.compression_work_J
			if delta_J > 0.0:
				setup_ok = reactor.chamber_squeeze(delta_J) and setup_ok
	elif tick >= 45 and tick < 105:
		if tick == 45:
			_load_chamber()
		setup_ok = reactor.chamber_squeeze(1000.0) and setup_ok
	reactor.evaluate()
	reactor.radiate(dt)


func _load_chamber() -> void:
	for kg in [20, 30, 35]:
		var rock := _feed_rock(kg, Vector3(0, 0, (kg - 30) * 0.03))
		setup_ok = reactor.absorb(rock) and setup_ok


func _observe_active_tick() -> void:
	var state := reactor.state
	var current_probe: int = probe.components.thermal.sensible_micro_J
	var delta := current_probe - _last_probe_micro_J
	if state.phase_index == 2 and delta > 0:
		molten_probe_ticks += 1
		molten_probe_delta_micro_J += delta
	if state.phase_index == 3 and delta > 0:
		degenerate_probe_ticks += 1
		degenerate_probe_delta_micro_J += delta
	if state.phase_index == 4:
		if horizon_ticks == 0:
			horizon_start_tick = tick
		horizon_ticks += 1
		horizon_probe_delta_micro_J += delta
		if delta != 0 or state.radiative_power_W != 0.0 or reactor.light_power_W != 0.0:
			horizon_violations += 1
		_probe_window.append(delta)
		if _probe_window.size() > 90:
			_probe_window.pop_front()
	dry_ever_burning = dry_ever_burning or dry.components.thermal.burning
	_last_probe_micro_J = current_probe


func finish(reason := "manual") -> void:
	if done:
		return
	release_tick = tick
	final_state = reactor.state
	work_before_release_J = reactor.compression_work_J
	emission_at_release_micro_J = reactor.energy_audit().exported_heat_micro_J
	for delta in _probe_window:
		last_window_probe_delta_micro_J += delta
	outcome = well.release(reason) if well else reactor.release(reason, self)
	var body: RigidBody3D = outcome.get("body")
	if body:
		var product := ledger.world(outcome.product_id)
		if product.components.has("thermal"):
			product_start_K = product.components.thermal.temperature_K
		var mesh := SphereMesh.new()
		mesh.radius = product.geometry.collider_radius_m
		mesh.height = 2.0 * mesh.radius
		var color := Color("#a55732") if final_state.phase_index in [2, 3] else Color("#3f494c")
		_skin(body, mesh, color)
	done = true


func _observe_receipts() -> void:
	for receipt in queue.drain():
		match receipt.capability:
			"compression_phase":
				phase_log.append(String(receipt.changes.phase))
				jumps.append({"tick": tick, "phase": receipt.changes.phase, "mass_mg": receipt.changes.ingested_mass_mg,
					"compression_work_J": receipt.facts.compression_work_J, "state": receipt.changes.state})
			"compression_capture":
				capture_log.append({"tick": tick, "source": receipt.source, "mass_mg": receipt.changes.transferred_mg,
					"lots": receipt.changes.lot, "radial_work_J": receipt.facts.settled_radial_work_J,
					"root": receipt.facts.get("comminution_root", receipt.source)})
			"compression_tidal_load":
				detach_log.append({"tick": tick, "target": receipt.receivers[0], "tensile_N": receipt.facts.tensile_N,
					"threshold_N": receipt.facts.threshold_N, "phase": receipt.facts.phase})
			"thermal_exchange":
				if receipt.channel == "thermal":
					thermal_receipts += 1
					thermal_exchange_micro_J += receipt.facts.exchange_micro_J
					var id := receipt.receivers[0]
					if receipt.changes.ignited:
						thermal_ignitions.append(id)
					steam_mg[id] = steam_mg.get(id, 0) + int(receipt.changes.steam_mg)
			"gravity_collapse_shock":
				shock_receipts += 1
				shock_effect_id = receipt.receivers[0]


func checks() -> Dictionary:
	if not setup_ok or outcome.is_empty():
		return {"setup_and_release": false}
	var product := ledger.world(outcome.product_id)
	var body: RigidBody3D = outcome.body
	var audit := reactor.energy_audit()
	var result := {
		"setup_and_release": done and reactor.ingested_mass_mg == 0,
		"lot_error_zero": peak_mass_error_mg == 0,
		"work_heat_error_zero": peak_energy_error_micro_J == 0 and audit.balance_error_micro_J == 0,
		"exchange_receipts_reconcile": thermal_exchange_micro_J == audit.exported_heat_micro_J,
		"returned_lots": Flow.total_mg(product.content.lot) == outcome.mass_mg if product else outcome.mass_mg == 0,
	}
	match take:
		"s9_1":
			result.merge({"five_seconds_bare": release_tick == 300 and phase_log == ["bare_well"] and final_state.phase_index == 0,
				"no_mass_body_or_heat": outcome.mass_mg == 0 and not body and not product and not outcome.heat_micro_J and
					thermal_receipts == 0 and work_before_release_J == 0.0 and dry.components.thermal.temperature_K == Reactor.AMBIENT_K,
				"paid_to_maintain": well.mana_spent_micro == well.mana_rate_micro_s * 5})
		"s9_2":
			result.merge({"cold_phase": phase_log == PHASES.slice(0, 2) and final_state.temperature_K < 900 and product_start_K < 900,
				"dry_wood_never_ignited": not dry_ever_burning and not ("dry_wood" in thermal_ignitions),
				"exact_fallout_mass": body != null and body.mass == 50.0 and outcome.mass_mg == 50 * MG,
				"collider_and_contact": product != null and product.geometry.collider_radius_m >= 0.14 and
					product.components.contact_radius_m == maxf(0.075, final_state.radius_m),
				"measured_radial_work": well.work_J > 0.0 and audit.radial_work_micro_J > 0 and capture_log.size() > 30
					and capture_log.back().tick - capture_log.front().tick >= 30})
		"s9_3_well", "s9_3_chamber":
			result.merge({"molten_eos": outcome.mass_mg == 85 * MG and final_state.phase == "molten_reactor" and
					final_state.temperature_K > 1800 and final_state.radiative_power_W > 3000,
				"native_dry_ignition": dry_ever_burning and "dry_wood" in thermal_ignitions,
				"native_wet_film_vapor": steam_mg.get("wet_wood", 0) == WET_WOOD_MG and Flow.wet_mass_mg(wet) == 0 and
					Flow.wet_mass_mg(tray) == 0 and steam_mg.get("water_tray", 0) == TRAY_MG,
				"real_stone_heat": stone.components.thermal.temperature_K > Reactor.AMBIENT_K,
				"hot_fallout_afterglow": product_start_K > 1800 and audit.exported_heat_micro_J > emission_at_release_micro_J,
				"mechanical_source": audit.chamber_work_micro_J > 0 and audit.field_work_micro_J == 0
					if take == "s9_3_chamber" else audit.field_work_micro_J > 0 and audit.chamber_work_micro_J == 0})
		"s9_4":
			var shock := ledger.effect(shock_effect_id)
			result.merge({"ordered_five_phases": phase_log == PHASES,
				"two_radiating_phases": molten_probe_ticks > 30 and degenerate_probe_ticks > 30 and
					molten_probe_delta_micro_J > 0 and degenerate_probe_delta_micro_J > 0,
				"tidal_detach_and_capture": detach_log.size() == 1 and detach_log[0].tensile_N > 3400.0 and
					detach_log[0].phase == "degenerate_core" and
					product != null and product.content.lot.get("mortar/lot", 0) == 25 * MG,
				"fed_horizon": final_state.horizon_ratio >= 1.0 and outcome.mass_mg == 250 * MG,
				"instant_and_last_90_ticks_zero_heat": horizon_ticks >= 90 and horizon_violations == 0 and
					horizon_probe_delta_micro_J == 0 and last_window_probe_delta_micro_J == 0 and final_state.radiative_power_W == 0.0,
				"conserved_collapse_shock": shock_receipts == 1 and shock and shock.remaining_micro == audit.shock_micro_J and
					audit.shock_micro_J > 0 and shock.geometry.direction == "radial_out" and body != null})
		"s9_5":
			result.merge({"small_horizon": final_state.phase_index == 4 and final_state.horizon_ratio >= 1.0 and
					final_state.radius_m < 0.06 and final_state.radiative_power_W == 0.0,
				"no_heat_past_horizon": horizon_violations == 0 and horizon_probe_delta_micro_J == 0,
				"higher_mana_rate": well.mana_rate_micro_s > 2.0 * PhysicsScalesV04.gravity_mana_rate_micro_s(
					4.0 * PI * pow(RADIUS, 3.0) / 3.0, 6.5 * PhysicsScalesV04.G0_M_S2),
				"conserved_vapor_branch": body == null and product != null and product.components.medium_profile == "high_energy_vapor"
					and outcome.mass_mg == 95 * MG and shock_receipts == 1 and audit.shock_micro_J > 0})
	return result


func report() -> Dictionary:
	var thermal_K := {}
	for holder in [dry, wet, tray, stone, probe]:
		thermal_K[holder.world_id] = holder.components.thermal.temperature_K
	return {"checks": checks(), "ticks": release_tick, "state": final_state, "phase_log": jumps,
		"capture_log": capture_log, "detached": detach_log, "mass_mg": outcome.get("mass_mg", 0),
		"mass_error_mg": peak_mass_error_mg, "work_J": work_before_release_J, "energy": reactor.energy_audit(),
		"radial_draw_work_J": well.work_J if well else 0.0, "mana_rate_micro_s": well.mana_rate_micro_s if well else 0,
		"mana_spent_micro": well.mana_spent_micro if well else 0, "thermal_receipts": thermal_receipts,
		"thermal_ignitions": thermal_ignitions, "steam_mg": steam_mg, "thermal_K": thermal_K,
		"molten_probe_ticks": molten_probe_ticks, "degenerate_probe_ticks": degenerate_probe_ticks,
		"molten_probe_delta_micro_J": molten_probe_delta_micro_J,
		"degenerate_probe_delta_micro_J": degenerate_probe_delta_micro_J,
		"horizon_start_tick": horizon_start_tick, "horizon_ticks": horizon_ticks,
		"horizon_probe_delta_micro_J": horizon_probe_delta_micro_J, "last_90_ticks_probe_delta_micro_J": last_window_probe_delta_micro_J,
		"horizon_violations": horizon_violations, "product_start_K": product_start_K,
		"rigid_products": int(outcome.get("body") != null), "shock_receipts": shock_receipts}


func _receiver(id: String, local_point: Vector3, size: Vector3, color: Color, capacity: float,
		ignition := 0.0) -> Ledger.WorldRecord:
	var node := Node3D.new()
	node.position = local_point
	var mesh := BoxMesh.new()
	mesh.size = size
	_skin(node, mesh, color)
	add_child(node)
	var record := ledger.create_world(id, "thermal_fixture", node)
	setup_ok = Thermal.configure(record, Reactor.AMBIENT_K, capacity, ignition) and setup_ok
	return record


func _add_film(holder: Ledger.WorldRecord, mg: int) -> void:
	var id := holder.world_id + "/film"
	setup_ok = ledger.issue_lot(holder.world_id, id, "water", mg) and Flow.set_film_capacity(holder, mg) and setup_ok
	Flow.adjust_film(holder, {id: mg}, 1)


func _rock_body(kg: float, local_point: Vector3, ice: bool, serial: int) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.mass = kg
	body.gravity_scale = 0
	body.continuous_cd = true
	var shape := BoxShape3D.new()
	var size := pow(kg / 2600.0, 1.0 / 3.0)
	shape.size = Vector3(size * 1.2, size, size * 0.9)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	var visual := _skin(body, _feed_mesh, Color("#83a9aa") if ice else Color("#777771"))
	visual.scale = shape.size
	body.rotation = Vector3(serial * 0.36, serial * 0.73, serial * 0.18)
	body.position = local_point
	body.add_to_group("world_body")
	add_child(body)
	return body


func _skin(parent: Node3D, mesh: Mesh, color: Color) -> MeshInstance3D:
	var model := MeshInstance3D.new()
	model.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.86
	model.material_override = mat
	parent.add_child(model)
	return model


class Mortar extends StaticBody3D:
	var host: Node3D
	var mortar_record: Ledger.WorldRecord

	func _ready() -> void:
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.42, 0.28, 0.34)
		host._skin(self, mesh, Color("#88827a"))
		var collision := CollisionShape3D.new()
		collision.shape = BoxShape3D.new()
		collision.shape.size = mesh.size
		add_child(collision)

	func apply_structural_load(force: Vector3, mode: String, _contact_radius_m: float,
			_source_id: String) -> Dictionary:
		var threshold: float = PhysicsScalesV04.structural_tier("mortared_stone").tensile_limit_N
		if mortar_record.engine_binding != self or mode != "tensile" or force.length() <= threshold:
			return {"detached": false}
		var body: RigidBody3D = host._rock_body(25, position, false, 0)
		body.set_meta("world_id", mortar_record.world_id)
		mortar_record.engine_binding = body
		collision_layer = 0
		collision_mask = 0
		hide()
		queue_free()
		return {"detached": true, "dynamic_id": mortar_record.world_id}
