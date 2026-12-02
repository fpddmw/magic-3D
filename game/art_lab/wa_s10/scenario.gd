extends Node3D
## Mechanical fixtures only. The three providers share the same C3 settlement.
const Ledger = preload("res://world_law/world_ledger.gd")
const Flow = preload("res://world_law/capabilities/material_flow.gd")
const Thermal = preload("res://world_law/capabilities/thermal_exchange.gd")
const Reactor = preload("res://world_law/capabilities/compression_reactor.gd")
const Well = preload("res://world_law/proxies/anomaly_well_proxy.gd")
const Cascade = preload("res://world_law/capabilities/comminution_cascade.gd")
const MG := 1_000_000
const CENTER := Vector3(0.0, 1.38, 0.0)
const TAKES := ["well", "interrupted", "tornado_shred", "impact_spall"]
const RUN_TICKS := 420
const EXPECTED_MG := {"well": 90_000_000, "interrupted": 90_000_000, "tornado_shred": 57_000_000, "impact_spall": 170_000_000}

var take := "well"
var ledger := Ledger.new()
var queue := ChannelReceipt.TickQueue.new()
var well: Well
var cascade: Cascade
var tick := 0
var ready_ok := true
var complete := false
var spalls: Array[Dictionary]
var peak_lot_error_mg := 0
var peak_census_error_mg := 0
var peak_dynamic_mass_error_mg := 0
var peak_ingest_mg := 0
var peak_flight_mg := 0
var peak_flight_speed_m_s := 0.0
var inbound_packets := 0
var per_packet_delay_violations := 0
var shortest_flight_s := INF
var longest_flight_s := 0.0
var first_ingest_tick := -1
var last_ingest_tick := -1
var ingest_ticks := 0
var far_stress_seen := false
var observed_shrink := false
var peak_shard_count := 0
var impact_contact_tick := -1
var interrupt_tick := -1
var interruption_fraction := 0.0
var interrupted_core_mg := 0
var interrupted_flight_mg := 0
var interrupted_residue: Dictionary
var impact_speed_m_s := 0.0
var max_shard_drop_m := 0.0
var spall_geometry_failures := 0
var spall_heat_error_uJ := 0
var initial_sensible_uJ := {}
var first_ingest_mass_mg := 0
var latest_mass := {}
var final_release: Dictionary
var _mother_ids: Array[String]
var _last_ingested_mg := 0
var _packet_start_tick: Dictionary
var _survivor_y: Dictionary
var _shot: RigidBody3D
var _shot_axis := Vector3.RIGHT
var _shot_speed_m_s := 0.0
var _shot_phase := ""
var _contact_pending := false
var _tornado_until := 96
var _last_complete_mg := 0


func _ready() -> void:
	process_physics_priority = 20
	_build_floor()
	if take in ["well", "interrupted"]:
		well = Well.new()
		add_child(well)
		var mana := ledger.open_account("caster", "mana", 20_000_000_000)
		ready_ok = well.attach(self, "tidal_well", to_global(CENTER), 6.5, 4.0, 0.28, mana, queue)
		cascade = well.cascade
		_mother_ids = ["basalt_west", "basalt_east"]
		_stock(_mother_ids[0], 45, CENTER + Vector3(-3.1, 0.12, 0.48), Vector3(0.55, 0.42, 0.49), "rock")
		_stock(_mother_ids[1], 45, CENTER + Vector3(3.08, 0.08, -0.55), Vector3(0.47, 0.55, 0.44), "rock", true)
	elif take == "tornado_shred":
		cascade = Cascade.new(ledger, self, queue, "column_flow")
		_mother_ids = ["crate", "column_stone"]
		_stock("crate", 23, CENTER + Vector3(-1.68, -0.1, 0.24), Vector3(0.65, 0.58, 0.63), "wood")
		_stock("column_stone", 34, CENTER + Vector3(1.72, 0.1, -0.18), Vector3(0.53, 0.47, 0.55), "rock")
	else:
		cascade = Cascade.new(ledger, self, queue, "impact_contact")
		_mother_ids = ["struck_rock"]
		var target := _stock("struck_rock", 50, CENTER + Vector3(0.5, 0.0, 0.0), Vector3(0.56, 0.5, 0.58), "rock")
		(target.engine_binding as RigidBody3D).gravity_scale = 0.0
		var launch := CENTER + Vector3(-4.1, 0.0, 0.0)
		var stock := _stock("dense_stock", 120, launch, Vector3.ONE * 0.46, "rock")
		var chamber := Reactor.new()
		ready_ok = chamber.attach(ledger, "launch_chamber", to_global(launch), 6.5, 3.8, queue)
		ready_ok = chamber.absorb(stock) and chamber.chamber_squeeze(240_000.0) and ready_ok
		var result := chamber.release("released_for_contact", self)
		_shot = result.get("body")
		_shot_phase = result.get("phase", "")
		_shot.gravity_scale = 0.0
		_shot.contact_monitor = true
		_shot.max_contacts_reported = 8
		_shot.body_entered.connect(_on_impact)
		var mesh := SphereMesh.new()
		mesh.radius = 0.14
		mesh.height = 0.28
		_skin(_shot, mesh, Color("#6b87a0"))
		_shot.linear_velocity = _shot_axis * 22.5
		_shot_speed_m_s = _shot.linear_velocity.length()


func compression_bodies(_at: Vector3, _radius_m: float) -> Array:
	return get_children().filter(func(node: Node): return node is RigidBody3D)


func _physics_process(dt: float) -> void:
	if complete or not ready_ok:
		return
	tick += 1
	if not well:
		cascade.begin_step()
		cascade.advance(dt, to_global(CENTER))
		if take == "tornado_shred" and tick <= _tornado_until:
			_tornado(dt)
		if take == "impact_spall":
			_impact(dt)
	var view := cascade.readout()
	_observe_readout(view)
	_observe_receipts()
	_observe_mass(view)
	if take == "interrupted" and interrupt_tick < 0 and spalls.size() == 2:
		var cut_fraction := (well.ingested_mass_mg + int(view.total_in_flight_mg)) / float(EXPECTED_MG[take])
		if cut_fraction >= 0.345:
			interrupt_tick = tick
			interruption_fraction = cut_fraction
			interrupted_core_mg = well.ingested_mass_mg
			interrupted_flight_mg = view.total_in_flight_mg
			for id in _shard_ids():
				var body := ledger.world(id).engine_binding
				if is_instance_valid(body):
					_survivor_y[id] = body.global_position.y
			well.mana_account = null
	elif take == "interrupted" and not well.active and interrupted_residue.is_empty():
		interrupted_residue = well.release()
	for id in _survivor_y:
		var body := ledger.world(id).engine_binding
		if is_instance_valid(body):
			max_shard_drop_m = maxf(max_shard_drop_m, float(_survivor_y[id]) - body.global_position.y)
	if tick == RUN_TICKS:
		if take == "well":
			_last_complete_mg = well.ingested_mass_mg
			final_release = well.release("scenario_complete")
			_observe_mass(cascade.readout())
		complete = true


func _tornado(dt: float) -> void:
	for record in _workpieces():
		var body := record.engine_binding as RigidBody3D
		var offset := body.global_position - to_global(CENTER)
		var radial := Vector3(offset.x, 0.0, offset.z)
		var distance := radial.length()
		if distance > 2.9 or absf(offset.y) > 1.8 or distance < 0.03:
			continue
		var tangent := Vector3.UP.cross(radial / distance)
		var desired := tangent * 7.5 - radial.normalized() * clampf((distance - 1.55) * 4.0, -2.0, 3.0) 			+ Vector3.UP * clampf(-offset.y * 5.0, -3.0, 2.6)
		var flow_step := (desired - body.linear_velocity) * (1.0 - exp(-16.0 * dt))
		var tier := "timber_light" if record.components.medium_profile == "wood" else "mortared_stone"
		var shear_N := body.mass * flow_step.length() / dt
		var strength: float = PhysicsScalesV04.structural_tier(tier).shear_limit_N
		var rate := PhysicsScalesV04.ablation_rate_fraction_s(distance * 0.44, 0.12, 1.5, 4.0)
		body.apply_central_impulse(flow_step * body.mass)
		cascade.sample(record, shear_N / strength, shear_N >= strength, rate * 0.75,
			tangent, body.linear_velocity + tangent * 3.5 + Vector3.UP, dt)


func _on_impact(other: Node) -> void:
	if other == ledger.world("struck_rock").engine_binding:
		_contact_pending = true


func _impact(dt: float) -> void:
	if impact_contact_tick < 0:
		if not _contact_pending:
			_shot_speed_m_s = _shot.linear_velocity.length()
			return
		impact_contact_tick = tick
		impact_speed_m_s = _shot_speed_m_s
		_shot.gravity_scale = 1.0
		var target := ledger.world("struck_rock")
		var target_body := target.engine_binding as RigidBody3D
		target_body.gravity_scale = 1.0
		var load_N := _shot.mass * impact_speed_m_s / dt
		var tensile_N: float = PhysicsScalesV04.structural_tier("mortared_stone").tensile_limit_N
		cascade.sample(target, load_N / tensile_N, load_N >= tensile_N, 0.0, _shot_axis,
			target_body.linear_velocity, dt)
		return
	var age_s := (tick - impact_contact_tick) * dt
	if age_s > 0.68:
		return
	for child in _workpieces():
		var body := child.engine_binding as RigidBody3D
		var equivalent_G := minf(10.5, impact_speed_m_s * 0.4)
		var abrasion := PhysicsScalesV04.ablation_rate_fraction_s(0.53, 0.12, 1.6, equivalent_G) * exp(-3.7 * age_s)
		cascade.sample(child, 0.7 * exp(-3.7 * age_s), false, abrasion, _shot_axis,
			body.linear_velocity + _shot_axis * (impact_speed_m_s * 0.5), dt)


func _workpieces() -> Array[Ledger.WorldRecord]:
	var records: Array[Ledger.WorldRecord] = []
	for body in compression_bodies(Vector3.ZERO, 0.0):
		var record := ledger.world(ChannelReceipt.body_id(body))
		if not record or record.engine_binding != body:
			continue
		if record.components.get("comminution_root", record.world_id) in _mother_ids:
			records.append(record)
	return records


func _observe_readout(view: Dictionary) -> void:
	peak_flight_mg = maxi(peak_flight_mg, view.total_in_flight_mg)
	peak_shard_count = maxi(peak_shard_count, view.active_shards)
	if spalls.is_empty() and view.mean_stress_ratio > 0.0 and view.mean_stress_ratio < 1.0:
		far_stress_seen = true
	for packet: Dictionary in view.ablation_packets:
		peak_flight_speed_m_s = maxf(peak_flight_speed_m_s, packet.velocity.length())
		if not _packet_start_tick.has(packet.world_id):
			_packet_start_tick[packet.world_id] = tick
	for body in _workpieces():
		var scale := float(body.components.get("comminution_scale", 1.0))
		if scale < 0.97 and scale > 0.0:
			observed_shrink = true


func _observe_receipts() -> void:
	var put_into_core_mg := 0
	for receipt in queue.drain():
		if receipt.capability == "comminution_spall":
			var event := receipt.changes
			var count: int = event.shard_ids.size()
			var real_count := 0
			for id in event.shard_ids:
				var body := ledger.world(id).engine_binding
				if is_instance_valid(body) and body is RigidBody3D and body.get_child(0).shape is ConvexPolygonShape3D:
					real_count += 1
			if real_count != count or count < 3 or count > 5:
				spall_geometry_failures += 1
			var sum_heat := 0
			for heat_uJ: int in event.child_sensible_micro_J:
				sum_heat += heat_uJ
			spall_heat_error_uJ += absi(sum_heat - int(initial_sensible_uJ.get(receipt.source, 0)))
			spalls.append({"tick": tick, "source": receipt.source, "shard_ids": event.shard_ids,
				"real_shards": real_count, "mass_mg": event.mass_mg, "partition": event.partition,
				"relative_kinetic_J": event.relative_kinetic_J})
		if receipt.capability == "compression_capture" and receipt.facts.has("comminution_root"):
			put_into_core_mg += int(receipt.changes.transferred_mg)
			var started_at := int(_packet_start_tick.get(receipt.source, -1))
			var flight_s := (tick - started_at) / float(Engine.physics_ticks_per_second)
			if started_at < 0 or flight_s < Cascade.MIN_FLIGHT_S \
					or flight_s > Cascade.MAX_FLIGHT_S + 1.0 / Engine.physics_ticks_per_second:
				per_packet_delay_violations += 1
			if started_at >= 0:
				shortest_flight_s = minf(shortest_flight_s, flight_s)
				longest_flight_s = maxf(longest_flight_s, flight_s)
			inbound_packets += 1
			_packet_start_tick.erase(receipt.source)
	if put_into_core_mg > 0:
		if first_ingest_tick < 0:
			first_ingest_tick = tick
			first_ingest_mass_mg = put_into_core_mg
		last_ingest_tick = tick
		ingest_ticks += 1
	peak_ingest_mg = maxi(peak_ingest_mg, put_into_core_mg)


func _observe_mass(view: Dictionary) -> void:
	for balance: Dictionary in ledger.lot_balances().values():
		peak_lot_error_mg = maxi(peak_lot_error_mg, absi(balance.issued_mg - balance.balance_mg))
	var dynamic_mg := 0
	var shard_mg := 0
	var grit_mg := 0
	var grit_count := 0
	for body in compression_bodies(Vector3.ZERO, 0.0):
		var record := ledger.world(ChannelReceipt.body_id(body))
		if not record or record.engine_binding != body or body.is_queued_for_deletion():
			continue
		var measured := Flow.total_mg(record.content.lot)
		dynamic_mg += measured
		peak_dynamic_mass_error_mg = maxi(peak_dynamic_mass_error_mg, absi(roundi(body.mass * MG) - measured))
		if record.components.has("comminution_parent"):
			shard_mg += measured
		if record.components.get("comminution_grit", false):
			grit_mg += measured
			grit_count += 1
	var core_mg := well.ingested_mass_mg if well else 0
	var packet_mg := 0
	for packet in view.ablation_packets:
		packet_mg += Flow.total_mg(ledger.world(packet.world_id).content.lot)
	var error := absi(dynamic_mg + packet_mg + core_mg - int(EXPECTED_MG[take]))
	peak_census_error_mg = maxi(peak_census_error_mg, maxi(error, absi(packet_mg - int(view.total_in_flight_mg))))
	if core_mg > 0:
		_last_ingested_mg = core_mg
	latest_mass = {"dynamic_mg": dynamic_mg, "in_flight_mg": packet_mg, "core_mg": core_mg,
		"shard_mg": shard_mg, "grit_mg": grit_mg, "grit_count": grit_count}


func _shard_ids() -> Array[String]:
	var ids: Array[String] = []
	for event in spalls:
		ids.append_array(event.shard_ids)
	return ids


func checks() -> Dictionary:
	var shards := _shard_ids()
	var basic := {
		"complete": ready_ok and complete,
		"all_original_lots_conserved": peak_lot_error_mg == 0 and peak_census_error_mg == 0,
		"jolt_mass_matches_ledger": peak_dynamic_mass_error_mg <= 8,
		"real_convex_shards": not shards.is_empty() and spall_geometry_failures == 0,
		"partitioned_heat": spall_heat_error_uJ == 0,
		"continuous_shrink": observed_shrink and peak_flight_mg > 0,
	}
	match take:
		"well":
			basic.merge({"far_field_stress": far_stress_seen,
				"two_distinct_mothers": spalls.size() == 2 and shards.size() >= 6 and spalls[0].source != spalls[1].source,
				"never_macro_intake": peak_ingest_mg < 6_000_000 and first_ingest_mass_mg > 0,
				"packet_delay": per_packet_delay_violations == 0 and inbound_packets > 30,
				"at_least_30_ingesting_frames": ingest_ticks >= 30 and last_ingest_tick - first_ingest_tick >= 30,
				"all_90_kg_settled": _last_complete_mg == 90 * MG and final_release.get("mass_mg", 0) == 90 * MG,
				"energy_reconciled": well.reactor.energy_audit().balance_error_micro_J == 0})
		"interrupted":
			basic.merge({"thirty_five_percent_cut": interruption_fraction >= 0.33 and interruption_fraction <= 0.38,
				"exhausted_while_packets_in_flight": interrupt_tick > 0 and interrupted_flight_mg > 0 and
					interrupted_residue.get("reason") == "depleted" and interrupted_residue.get("mass_mg") == interrupted_core_mg,
				"shards_and_grit_survive": shards.size() >= 6 and latest_mass.shard_mg > 0 and latest_mass.grit_mg > 0 and
					latest_mass.shard_mg + latest_mass.grit_mg + interrupted_core_mg == 90 * MG and latest_mass.in_flight_mg == 0,
				"shards_actually_fall": max_shard_drop_m > 0.16})
		"tornado_shred":
			basic.merge({"both_wood_and_stone_sheared": spalls.size() == 2 and shards.size() >= 6 and not well,
				"ejected_stream_becomes_grit": latest_mass.grit_mg > 0 and latest_mass.in_flight_mg == 0 and peak_flight_speed_m_s > 5.0})
		"impact_spall":
			basic.merge({"real_120kg_degenerate_contact": _shot_phase == "degenerate_core" and _shot.mass == 120.0
					and impact_speed_m_s > 15.0 and impact_contact_tick > 0,
				"fracture_on_contact_only": spalls.size() == 1 and spalls[0].source == "struck_rock" and spalls[0].tick == impact_contact_tick,
				"fast_grit_stream": peak_flight_speed_m_s > 12.0 and latest_mass.grit_mg > 0 and latest_mass.in_flight_mg == 0})
	return basic


func report() -> Dictionary:
	return {"checks": checks(), "ticks": tick, "spalls": spalls, "shard_count": _shard_ids().size(),
		"peak_shard_count": peak_shard_count, "peak_lot_error_mg": peak_lot_error_mg,
		"peak_census_error_mg": peak_census_error_mg, "peak_dynamic_mass_error_mg": peak_dynamic_mass_error_mg,
		"spall_heat_error_micro_J": spall_heat_error_uJ, "peak_ingest_per_tick_mg": peak_ingest_mg,
		"peak_in_flight_mg": peak_flight_mg, "peak_packet_speed_m_s": peak_flight_speed_m_s,
		"first_ingest_tick": first_ingest_tick, "last_ingest_tick": last_ingest_tick,
		"ingest_ticks": ingest_ticks, "inbound_packets": inbound_packets, "delay_violations": per_packet_delay_violations,
		"shortest_flight_s": shortest_flight_s if is_finite(shortest_flight_s) else 0.0, "longest_flight_s": longest_flight_s,
		"far_field_stress": far_stress_seen, "interruption_tick": interrupt_tick, "interruption_fraction": interruption_fraction,
		"interruption_core_mg": interrupted_core_mg, "interruption_flight_mg": interrupted_flight_mg, "max_shard_drop_m": max_shard_drop_m,
		"impact_contact_tick": impact_contact_tick, "impact_speed_m_s": impact_speed_m_s,
		"final_mass": latest_mass, "ingested_before_release_mg": _last_ingested_mg,
		"energy": well.reactor.energy_audit() if well else {}}


func _stock(id: String, kg: int, at: Vector3, size: Vector3, medium: String, mixed := false) -> Ledger.WorldRecord:
	var body := RigidBody3D.new()
	body.name = id
	body.mass = kg
	body.position = at
	body.continuous_cd = true
	var collision := CollisionShape3D.new()
	collision.shape = BoxShape3D.new()
	collision.shape.size = size
	body.add_child(collision)
	var box := BoxMesh.new()
	box.size = size
	_skin(body, box, Color("#a6724f") if medium == "wood" else Color("#a8a39a"))
	body.set_meta("world_id", id)
	body.add_to_group("world_body")
	add_child(body)
	var record := ledger.create_world(id, "fixture_stock", body)
	record.components.medium_profile = medium
	var first_mg := kg * MG if not mixed else 30 * MG
	ready_ok = ledger.issue_lot(id, id + "/lot", medium, first_mg) and ready_ok
	if mixed:
		ready_ok = ledger.issue_lot(id, id + "/ice_inclusions", "ice", kg * MG - first_mg) and ready_ok
		# Give the mixed stock measured sensible energy to trace across cuts.
		ready_ok = Thermal.configure(record, 390.0, 125.0) and ready_ok
		initial_sensible_uJ[id] = record.components.thermal.sensible_micro_J
	return record


func _skin(parent: Node3D, mesh: Mesh, tint: Color) -> void:
	var model := MeshInstance3D.new()
	model.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.roughness = 0.83
	model.material_override = material
	parent.add_child(model)


func _build_floor() -> void:
	var slab := StaticBody3D.new()
	slab.position.y = -0.2
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(31, 0.4, 13)
	slab.add_child(shape)
	add_child(slab)
