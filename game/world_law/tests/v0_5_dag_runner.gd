extends SceneTree
## Jolt integration against the canonical admitted DAGs exported by ClauseLinker.
const Ledger = preload("res://world_law/world_ledger.gd")
const Runner = preload("res://world_law/dag_process_runner.gd")
const Hall = preload("res://world_law/hall_world.gd")
const Flow = preload("res://world_law/capabilities/material_flow.gd")
const Pool = preload("res://world_law/proxies/water_pool_proxy.gd")
const Thermal = preload("res://world_law/capabilities/thermal_exchange.gd")
const Compression = preload("res://world_law/proxies/anomaly_well_proxy.gd")
const Cascade = preload("res://world_law/capabilities/comminution_cascade.gd")
const Support = preload("res://world_law/capabilities/mechanical_support.gd")
const Grant = preload("res://world_law/capabilities/arcane_grant.gd")
const Detach = preload("res://world_law/proxies/detachable_piece_proxy.gd")
const Partitioner = preload("res://world_law/capabilities/shard_partitioner.gd")
const Scales = preload("res://world_law/physics_scales_v0_4.gd")
const MG := 1_000_000

var _checks: Dictionary
var _metrics: Dictionary


class Fixture extends Hall:
	var queue := ChannelReceipt.TickQueue.new()
	var stone: RigidBody3D
	var side: RigidBody3D
	var metal: RigidBody3D
	var aimstone: Node3D
	var mana: Ledger.AccountRecord
	var reserve: Ledger.AccountRecord
	var relation_pin: Dictionary
	var peak_mass_error_mg := 0

	func _physics_process(_dt: float) -> void:
		for lot: Dictionary in ledger.lot_balances().values():
			peak_mass_error_mg = maxi(peak_mass_error_mg, absi(lot.issued_mg - lot.balance_mg))


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _pipeline()
	await _live_relay()
	await _field_relay()
	for loss in ["entity_destroyed", "control_revoked", "reserve_depleted"]:
		await _interruption(loss)
	await _external_reserve()
	await _ledger_generations()
	await _invalid_plans()
	await _runner_reset()
	await _canonical_world_operations()
	await _canonical_catalog()
	_check("teardown/no_remaining_fixture_nodes", root.get_child_count() == 0)
	var passed := _checks.values().count(true)
	print("DAG_RUNTIME_METRICS ", JSON.stringify(_metrics))
	print("GATE_V0_5_DAG %d/%d passed" % [passed, _checks.size()])
	quit(0 if passed == _checks.size() and _checks.size() >= 41 else 1)


func _pipeline() -> void:
	var world := _fixture()
	var cast := _pipeline_plan(world)
	var pull := _entry(cast, "get")
	var side := _entry(cast, "side")
	var hover := _entry(cast, "hold")
	var shot := _entry(cast, "throw")
	var executor := _runner(world, "pipeline", cast)
	_check("pipeline/accepted", executor.running)
	await _ticks(12)
	_check("pipeline/independent_roots_and_pending_successors", executor.state(pull) == "active"
		and executor.state(side) == "active" and executor.state(hover) == "pending" and executor.state(shot) == "pending")
	_check("pipeline/live_field_handle", not executor.field_address(_form_target(cast, pull)).is_empty()
		and world.ledger.live_handle(executor.field_address(_form_target(cast, pull)), "caster") != null)
	await _ticks(46)
	var pull_x := world.stone.position.x
	_check("pipeline/filter_and_real_pull", world.stone.position.x < 0.65 and world.side.position.x < 12.65
		and world.metal.position == Vector3(0.45, 3.0, 1.5))
	_check("pipeline/jolt_server", ProjectSettings.get_setting("physics/3d/physics_engine") == "Jolt Physics")
	await _until(executor, hover, "active")
	_check("pipeline/causal_bodyset_handoff",
		executor.state(pull) == "completed" and executor.state(hover) == "active"
		and executor.state(shot) == "pending" and world.ledger.control_ticket("granite").get("holder") == "pipeline/hold")
	var output := executor.output("get", "bodies")
	_check("pipeline/bodyset_retained_by_consumer", output.get("bodies", []).size() == 1
		and world.ledger.handle_ref_count(output.get("pin", {})) == 1)
	var hover_start := world.stone.position.y
	world.stone.gravity_scale = 1.0
	await _ticks(38)
	_check("pipeline/native_hover_above_ground", hover_start > 2.9 and absf(world.stone.position.y - hover_start) < 0.04
		and absf(world.stone.linear_velocity.y) < 0.05)
	world.aimstone.position = Vector3(0, 3, -9)
	await _until(executor, shot, "active")
	await _ticks(3)
	var aim_impulse := world.queue.drain().filter(func(r: ChannelReceipt) -> bool: return r.capability == "project")
	_check("pipeline/live_follow_and_single_scoped_projection", aim_impulse.size() == 1
		and aim_impulse[0].receivers == ["granite"] and aim_impulse[0].changes.applied_impulse_Ns.z < -5.8
		and world.stone.linear_velocity.z < -1.8 and world.side.linear_velocity.z == 0.0)
	await _until(executor, shot, "completed")
	_check("pipeline/all_completed_weight_and_custody_closed", not executor.running
		and executor.state(side) == "completed" and executor.state(shot) == "completed"
		and world.ledger.control_ticket("granite").is_empty() and world.ledger.control_ticket("side_stone").is_empty()
		and world.ledger.handle_ref_count(output.get("pin", {})) == 0
		and world.ledger.live_handle(output.get("pin", {}), "caster") == null)
	_check("pipeline/exact_admitted_price", world.mana.available_micro == 200 * MG - roundi(cast.budget.mana.max_paid_mana * MG))
	_check("pipeline/no_material_issuance_or_loss", world.peak_mass_error_mg == 0 and _mass_error(world.ledger) == 0
		and world.ledger.world("granite").content.lot == {"granite/lot": 3 * MG}
		and world.ledger.lot_balances().size() == 3)
	_metrics.pipeline = {"pull_position_x_m": pull_x, "hover_start_y_m": hover_start,
		"projection_v_z_m_s": world.stone.linear_velocity.z, "peak_balance_error_mg": world.peak_mass_error_mg,
		"paid_mana_micro": 200 * MG - world.mana.available_micro}
	world.queue_free()
	await _ticks(2)


func _live_relay() -> void:
	var world := _fixture()
	world.ledger.transfer_control({"granite": {}}, "caster", "existing_controller")
	var ends: Dictionary[String, String] = {"from": "aimstone", "to": "granite"}
	var relation := world.ledger.create_relation("suspension", ends, "mechanical", "kinetic", 0, [], ["caster"])
	relation.supplied = true
	var member := world.ledger.world_address("granite")
	world.relation_pin = world.ledger.open_handle("relation", "suspension", "caster", [member])
	var view := world.relation_pin.duplicate()
	view.view = "members"
	_check("relay/pin_active_relation_members", world.ledger.bind_knot("held_rock", view))
	var holding_plan := _bound_plan("sustain_hover", world)
	var hovering := _runner(world, "existing_hover", holding_plan)
	var hold := _entry(holding_plan, "hold")
	await _until(hovering, hold, "active")
	world.stone.gravity_scale = 1.0
	await _ticks(15)
	_check("relay/real_airborne_held_body", world.stone.position.y > 2.95 and absf(world.stone.linear_velocity.y) < 0.05)
	var plan := _bound_plan("project_body", world)
	_binding(plan, "throw", "bodies").from = {"kind": "knot", "name": "held_rock", "pin": _handle(view)}
	var projected := _runner(world, "secondary", plan)
	var shot := _entry(plan, "throw")
	await _until(projected, shot, "active")
	_check("relay/secondary_takes_control_through_relation_knot",
		projected.state(shot) == "active" and world.ledger.handle_ref_count(world.relation_pin) == 1
		and world.ledger.control_ticket("granite").get("holder") == "secondary/throw")
	await _ticks(2)
	_check("relay/old_hover_stops_without_second_act", hovering.state(hold) == "aborted"
		and hovering.reason(hold) == "control_revoked" and world.stone.linear_velocity.z > 1.8)
	world.ledger.remove_relation("suspension")
	await _ticks(2)
	_check("relay/removed_relation_invalidates_and_releases_reference", projected.state(shot) == "aborted"
		and projected.reason(shot) == "stale_handle" and world.ledger.live_handle(world.relation_pin, "caster") == null
		and world.ledger.handle_ref_count(world.relation_pin) == 0 and _mass_error(world.ledger) == 0)
	_metrics.relay = {"projection_v_z_m_s": world.stone.linear_velocity.z, "balance_error_mg": _mass_error(world.ledger)}
	world.queue_free()
	await _ticks(2)


func _interruption(loss: String) -> void:
	var world := _fixture()
	var cast := _pipeline_plan(world)
	var bus := Readout.new()
	var executor := _runner(world, "interruption", cast, {}, bus)
	var pull := _entry(cast, "get")
	var hold := _entry(cast, "hold")
	var shot := _entry(cast, "throw")
	await _ticks(10)
	match loss:
		"entity_destroyed": world.stone.queue_free()
		"control_revoked": world.ledger.revoke_control("granite", world.ledger.control_ticket("granite"))
		"reserve_depleted": world.mana.spend("external_drain", "mana", world.mana.available_micro)
	await _ticks(4)
	_check(loss + "/aborts_upstream_and_dependents", executor.state(pull) == "aborted" and executor.reason(pull) == loss
		and executor.state(hold) == "aborted" and executor.reason(hold) == "upstream_aborted"
		and executor.state(shot) == "aborted" and executor.reason(shot) == "upstream_aborted")
	_check(loss + "/no_project_and_lots_conserved",
		world.queue.drain().all(func(r: ChannelReceipt) -> bool: return r.capability != "project")
		and _mass_error(world.ledger) == 0 and world.ledger.control_ticket("granite").is_empty())
	if loss != "reserve_depleted":
		_check(loss + "/independent_branch_survives", executor.state(_entry(cast, "side")) == "active")
	if loss == "entity_destroyed":
		var packets: Array = bus.packets.get("body_custody", [])
		_check("body_custody/release_without_live_bodies", packets.any(func(packet):
			return (packet.step_id == pull and packet.phase == "release" and packet.bodies.is_empty()
				and packet.medium == "rock" and packet.locus is Vector3)))
	world.queue_free()
	await _ticks(2)


func _field_relay() -> void:
	var world := _fixture()
	world.ledger.transfer_control({"granite": {}}, "caster", "existing_field")
	var field := world.ledger.open_handle("field", "air", "caster", [world.ledger.world_address("granite")],
		Vector3(1, 3, 0), "gravity")
	var cast := _bound_plan("sustain_hover", world)
	cast.ports.hold.inputs.bodies.type = "FieldHandle"
	cast.ports.hold.outputs.bodies.type = "FieldHandle"
	cast.scope.hold.filter.target_type = "FieldHandle"
	var act: Dictionary = cast.scope.hold.act[0]
	act.external_alias = {"symbol": cast.nodes[0].enter[0].target, "port": "bodies", "endpoints": {},
		"form": "bind_existing", "end": "close_local_binding"}
	_binding(cast, "hold", "bodies").merge({"type": "FieldHandle", "from": _handle(field)}, true)
	var executor := _runner(world, "field_relay", cast)
	var hold := _entry(cast, "hold")
	await _until(executor, hold, "active")
	world.stone.gravity_scale = 1.0
	await _ticks(12)
	_check("field/direct_typed_alias_holds_only_bound_members", executor.state(hold) == "active"
		and world.ledger.handle_ref_count(field) == 1 and absf(world.stone.position.y - 3.0) < 0.03
		and world.queue.drain().all(func(r: ChannelReceipt) -> bool: return r.receivers == ["granite"]))
	world.ledger.retire_handle(field, "caster")
	await _ticks(2)
	_check("field/closed_field_halts_act_and_releases_handle", executor.state(hold) == "aborted"
		and executor.reason(hold) == "stale_handle" and world.ledger.handle_ref_count(field) == 0
		and world.peak_mass_error_mg == 0)
	world.queue_free()
	await _ticks(2)


func _external_reserve() -> void:
	for drain in ["never", "before_entry", "while_active"]:
		var world := _fixture()
		world.reserve = world.ledger.open_account("pulse", "mana", 3 * MG)
		var handle := world.ledger.open_handle("reserve", "pulse", "caster")
		var cast := _bound_plan("guided_rock_volley", world)
		_add_reserve(cast, handle)
		var executor := _runner(world, "reserve_cast", cast)
		var hold := _entry(cast, "hold")
		var shot := _entry(cast, "throw")
		await _ticks(10)
		if drain == "before_entry":
			world.reserve.spend("rival_draw", "mana", world.reserve.available_micro)
			await _until(executor, hold, "aborted")
			_check("reserve/late_external_depletion_aborts_relay", executor.reason(hold) == "reserve_depleted"
				and executor.state(shot) == "aborted" and world.ledger.handle_ref_count(handle) == 0)
		elif drain == "while_active":
			await _until(executor, hold, "active")
			world.reserve.spend("rival_draw", "mana", world.reserve.available_micro)
			await _until(executor, hold, "aborted")
			_check("reserve/active_depletion_aborts_downstream", executor.reason(hold) == "reserve_depleted"
				and executor.state(shot) == "aborted" and world.ledger.handle_ref_count(handle) == 0)
		else:
			await _until(executor, hold, "active")
			_check("reserve/one_shot_debit_and_live_reference", world.reserve.available_micro == 2 * MG
				and world.ledger.handle_ref_count(handle) == 1)
			await _until(executor, shot, "completed")
			_check("reserve/reference_closed_without_replay", executor.state(shot) == "completed"
				and world.reserve.available_micro == 2 * MG and world.ledger.handle_ref_count(handle) == 0)
		_check("reserve/mass_" + drain, world.peak_mass_error_mg == 0 and _mass_error(world.ledger) == 0)
		world.queue_free()
		await _ticks(2)


func _ledger_generations() -> void:
	var world := _fixture()
	var marker := world.ledger.world_address("aimstone", "position")
	world.ledger.bind_knot("generation_test", marker)
	world.aimstone.queue_free()
	await _ticks(2)
	var replacement := Node3D.new()
	world.add_child(replacement)
	world.ledger.world("aimstone").engine_binding = replacement
	var now := world.ledger.world_address("aimstone")
	_check("ledger/knot_cannot_retarget_replacement_generation", now.generation > marker.generation
		and world.ledger.live_body(world.ledger.knot("generation_test")) == null and world.ledger.live_body(now) == replacement)
	var expected := {"granite": {}, "side_stone": {"actor": "wrong"}}
	_check("ledger/atomic_control_set", world.ledger.transfer_control(expected, "caster", "holder").is_empty()
		and world.ledger.control_ticket("granite").is_empty())
	var owned := world.ledger.transfer_control({"granite": {}}, "caster", "holder")
	_check("ledger/cross_principal_transfer_requires_prior_authority",
		world.ledger.transfer_control(owned, "other", "receiver").is_empty()
		and not world.ledger.transfer_control(owned, "other", "receiver", "caster").is_empty()
		and world.ledger.control_ticket("granite").get("actor") == "other"
		and not world.ledger.revoke_control("granite", owned.granite))
	world.ledger.create_world("caster", "fixture")
	var legacy_ends: Dictionary[String, String] = {"controller": "caster", "body": "granite"}
	_check("ledger/legacy_control_respects_runtime_custody",
		world.ledger.create_relation("legacy", legacy_ends, "mechanical", "kinetic", 0, [], ["caster"]) == null
		and world.ledger.revoke_control("granite", world.ledger.control_ticket("granite"))
		and world.ledger.create_relation("legacy", legacy_ends, "mechanical", "kinetic", 0, [], ["caster"]) != null)
	var before := world.mana.available_micro
	world.ledger.open_account("short", "kinetic", 1)
	_check("ledger/atomic_multi_account_rejection", not world.ledger.spend_runtime_batch("abort", {"mana": MG, "short": 2})
		and world.mana.available_micro == before and world.ledger.account("short").available_micro == 1)
	world.queue_free()
	await _ticks(2)


func _invalid_plans() -> void:
	var world := _fixture()
	var before := world.mana.available_micro
	var cast := _pipeline_plan(world)
	var bad := Runner.new()
	world.add_child(bad)
	for edge in cast.edges:
		if edge.kind == "dependency" and edge.from == _entry(cast, "throw"):
			edge.to = _entry(cast, "hold")
	_check("admission/cycle_fails_before_upfront", not bad.start(world.ledger, "bad", "caster", cast, "mana", world.queue)
		and world.mana.available_micro == before and world.ledger.control_ticket("granite").is_empty())
	cast = _pipeline_plan(world)
	cast.ports.throw.inputs.aim.type = "FieldHandle"
	_check("admission/typed_aim_fails_before_upfront", not bad.start(world.ledger, "bad", "caster", cast, "mana", world.queue)
		and world.mana.available_micro == before)
	cast = _cast("acquire_rock")
	cast.erase("format")
	_check("admission/rejects_noncanonical_protocol", not bad.start(world.ledger, "bad", "caster", cast, "mana", world.queue)
		and bad.error == "invalid_admitted_cast")
	world.queue_free()
	await _ticks(2)


func _runner_reset() -> void:
	var world := _fixture()
	var cast := _cast("acquire_rock")
	var bus := Readout.new()
	var runner := _runner(world, "reset_first", cast, {}, bus)
	var process := _entry(cast, "get")
	await _until(runner, process, "active")
	var field := _form_target(cast, process)
	var pin := runner.field_address(field)
	_check("reset/read_only_cast_profile_describes_active_cast", runner.cast_id == "reset_first"
		and runner.sustain_mode == cast.cast_profile.sustain_mode and runner.min_commit_s == cast.cast_profile.min_commit_s
		and runner.max_channel_s == cast.cast_profile.max_channel_s and not pin.is_empty())
	runner.request_release("old_pending_release")
	runner.reset()
	_check("reset/cancels_active_cast_and_retires_custody", not runner.running
		and world.ledger.control_ticket("granite").is_empty() and world.ledger.live_handle(pin, "caster") == null
		and not world.queue.committed_receipt.is_connected(runner._observe_receipt)
		and bus.packets.get("cast_lifecycle", []).any(func(packet): return packet.get("reason") == "reset"))
	_check("reset/clears_cast_state_and_keeps_the_readout_bus", runner.cast_id.is_empty() and runner.sustain_mode.is_empty()
		and runner.min_commit_s == 0.0 and runner.max_channel_s == 0.0 and runner.state(process).is_empty()
		and runner.field_address(field).is_empty() and runner.optical.is_empty() and runner.error.is_empty()
		and runner.readout_bus == bus and runner.ledger == null)
	await _ticks(2)
	var mana_before := world.mana.available_micro
	_check("reset/ledger_still_rejects_cast_replay", not runner.start(world.ledger, "reset_first", "caster", cast,
		"mana", world.queue) and runner.error == "duplicate_cast")
	runner.last_compression_release = {"mass_mg": MG}
	var started := runner.start(world.ledger, "reset_second", "caster", cast, "mana", world.queue, {"wait_for_beat": true})
	await _ticks(3)
	_check("reset/reused_runner_waits_for_its_own_commit", started and runner.state(process) == "pending"
		and world.mana.available_micro == mana_before and runner.last_compression_release.is_empty())
	runner.notify_beat(&"commit")
	await _until(runner, process, "completed")
	_check("reset/reused_runner_settles_fresh_budget", not runner.running and runner.state(process) == "completed"
		and runner.cast_id == "reset_second" and mana_before - world.mana.available_micro == roundi(cast.budget.mana.max_paid_mana * MG)
		and world.ledger.control_ticket("granite").is_empty() and _mass_error(world.ledger) == 0)
	runner.reset()
	_check("reset/completed_runner_can_reset_again", runner.cast_id.is_empty() and runner.state(process).is_empty()
		and not world.queue.committed_receipt.is_connected(runner._observe_receipt))
	world.queue_free()
	await _ticks(2)


func _fixture(canonical_aim := false) -> Fixture:
	var world := Fixture.new()
	root.add_child(world)
	world.stone = _body(world, "granite", "rock", Vector3(1.0, 3.0, 0.0))
	world.side = _body(world, "side_stone", "rock", Vector3(13.0, 3.0, 0.0))
	world.metal = _body(world, "iron", "metal", Vector3(0.45, 3.0, 1.5))
	world.aimstone = Node3D.new()
	world.aimstone.position = Vector3(0, 3, 9)
	world.add_child(world.aimstone)
	var aim_id := "courtyard_aim" if canonical_aim else "aimstone"
	world.ledger.create_world(aim_id, "fixture", world.aimstone)
	world.ledger.bind_knot("aim", world.ledger.world_address(aim_id, "position"))
	world.ledger.bind_knot("rubble", {"xyz": Vector3(0, 3, 0)})
	world.mana = world.ledger.open_account("mana", "mana", 200 * MG)
	return world


func _body(world: Fixture, id: String, medium: String, at: Vector3) -> RigidBody3D:
	var body := RigidBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3.ONE * 0.26
	body.add_child(shape)
	body.position = at
	body.mass = 3.0
	body.gravity_scale = 0.0
	body.collision_mask = 0
	body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.linear_damp = 0.0
	body.set_meta("world_id", id)
	world.add_child(body)
	var holder := world.ledger.create_world(id, "fixture", body)
	holder.components.medium_profile = medium
	world.ledger.issue_lot(id, id + "/lot", medium, 3 * MG)
	return body


func _runner(world: Fixture, key: String, cast: Dictionary, bindings := {}, bus: Object = null) -> Runner:
	var executor := Runner.new()
	world.add_child(executor)
	executor.readout_bus = bus
	bindings.hall_world = world
	if not executor.start(world.ledger, key, "caster", cast, "mana", world.queue, bindings):
		push_error("Runner rejected %s: %s" % [key, executor.error])
	return executor


func _cast(name: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(
		"res://data/magic_v0_5/admitted_dags/" + name + ".json"))


func _entry(cast: Dictionary, key: String) -> String:
	return cast.ports[key].entry


func _form_target(cast: Dictionary, id: String) -> String:
	for node in cast.nodes:
		if node.id == id:
			return node.enter[0].target
	return ""


func _handle(pin: Dictionary) -> Dictionary:
	return {"kind": "world_handle", "namespace": pin.kind, "id": pin.key,
		"generation": str(pin.generation), "view": pin.view}


func _binding(cast: Dictionary, rule: String, port: String) -> Dictionary:
	for edge in cast.edges:
		if edge.kind == "port_binding" and edge.to.rule == rule and edge.to.port == port:
			return edge
	return {}


func _bound_plan(name: String, world: Fixture) -> Dictionary:
	var cast := _cast(name)
	for edge in cast.edges:
		if edge.kind != "port_binding":
			continue
		if edge.from.get("name") == "aim":
			edge.from.pin = _handle(world.ledger.world_address("aimstone", "position"))
		elif edge.from.get("namespace") == "world":
			edge.from = _handle(world.ledger.world_address("granite"))
	return cast


func _pipeline_plan(world: Fixture) -> Dictionary:
	var cast := _bound_plan("guided_rock_volley", world)
	var side := _cast("acquire_rock")
	var old := _entry(side, "get")
	var id := "side_process"
	var node: Dictionary = side.nodes[0]
	var contract: Dictionary = side.contracts[0]
	var subject: Dictionary = side.subjects[0]
	var concept: Dictionary = side.concepts[0]
	node.merge({"id": id, "contract": "side_contract"}, true)
	contract.id = "side_contract"
	subject.id = "side_field"
	subject.concept = "side_concept"
	concept.id = "side_concept"
	for phase in ["enter", "active", "exit"]:
		node[phase][0].target = subject.id
	cast.nodes.append(node)
	cast.contracts.append(contract)
	cast.subjects.append(subject)
	cast.concepts.append(concept)
	cast.entry.append(id)
	cast.edges.append({"kind": "dependency", "from": id, "to": null, "event": "timeout", "when": "always", "handoff": []})
	cast.edges.append({"kind": "port_binding", "from": {"kind": "locus", "xyz_m": [12, 3, 0]},
		"to": {"node": id, "port": "anchor", "rule": "side"}, "type": "Locus"})
	cast.ports.side = side.ports["get"].duplicate(true)
	cast.ports.side.merge({"entry": id, "processes": [id], "completion": {"node": id, "event": "timeout"}}, true)
	cast.scope.side = side.scope["get"]
	cast.scope.side.act[0].node = id
	var price: Dictionary = cast.budget.mana
	for key in ["upfront_mana", "max_paid_mana"]:
		price[key] += side.budget.mana[key]
	price.rates[id] = side.budget.mana.rates[old]
	return cast


func _add_reserve(cast: Dictionary, handle: Dictionary) -> void:
	cast.ports.hold.inputs.fuel = {"type": "ReserveHandle"}
	cast.edges.append({"kind": "port_binding", "from": _handle(handle),
		"to": {"node": _entry(cast, "hold"), "port": "fuel", "rule": "hold"}, "type": "ReserveHandle"})
	cast.budget.reserve_obligations.append({"rule": "hold", "port": "fuel", "pin": _handle(handle),
		"minimum": 2, "spend": 1})


func _mass_error(book: Ledger) -> int:
	var error_mg := 0
	for lot: Dictionary in book.lot_balances().values():
		error_mg = maxi(error_mg, absi(lot.issued_mg - lot.balance_mg))
	return error_mg


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _until(executor: Runner, id: String, target: String) -> void:
	for i in 250:
		if not executor.running or executor.state(id) == target or executor.state(id) == "aborted":
			return
		await physics_frame


func _check(label: String, ok: bool) -> void:
	_checks[label] = ok
	if not ok:
		push_error("DAG test failed: " + label)


class Readout extends RefCounted:
	var packets: Dictionary
	var all_read_only := true

	func publish(kind: String, payload: Dictionary) -> void:
		var rows: Array = packets.get_or_add(kind, [])
		rows.append(payload)
		all_read_only = all_read_only and payload.is_read_only()


class ImpulseReceiver extends CharacterBody3D:
	var received := Vector3.ZERO

	func apply_world_impulse(impulse: Vector3, _point: Vector3, _poise: float) -> void:
		received += impulse


class DrivenActor extends CharacterBody3D:
	const DRIVE := Vector3.RIGHT * 4.0
	var _drive := DRIVE

	func _physics_process(dt: float) -> void:
		_drive = DRIVE
		velocity.y -= Scales.G0_M_S2 * dt
		move_and_slide()


func _canonical_world_operations() -> void:
	await _front_release()
	await _structural_front()
	await _projected_contact()
	await _water_and_heat()
	await _gravity_and_support()
	await _grounded_gravity_drive()
	await _late_bystander()
	await _guided_media()
	await _conduction()
	await _optical()
	await _explicit_handoff()
	await _shard_hook()


func _front_release() -> void:
	var world := _fixture()
	var cast := _bound_plan("arc_pressure_front", world)
	var bus := Readout.new()
	var receiver := ImpulseReceiver.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(1.2, 1, 0.25)
	receiver.add_child(shape)
	receiver.position = Vector3(0, 3, 2)
	world.add_child(receiver)
	world.ledger.create_world("receiver", "fixture", receiver)
	var bindings := {"caster_origin": Vector3(0, 3, 0), "wait_for_beat": true}
	var runner := _runner(world, "low", cast, bindings, bus)
	var root_node := _entry(cast, "front")
	await _ticks(3)
	_check("front/awaits_animation_commit", runner.state(root_node) == "pending" and world.mana.available_micro == 200 * MG)
	runner.notify_beat(&"charge_start")
	await _ticks(4)
	runner.request_release()
	await _ticks(5)
	_check("front/low_release_is_terminal", not runner.running and receiver.received.is_zero_approx()
		and bus.packets.stored_release[0].reason == "reserve_low")
	bus = Readout.new()
	runner = _runner(world, "ready", cast, bindings, bus)
	runner.notify_beat(&"charge_start")
	await _ticks(94)
	runner.notify_beat(&"release")
	await _until(runner, cast.ports.front.completion.node, "completed")
	_check("front/paid_segments_reach_registered_character", not runner.running and receiver.received.z > 0.0
		and bus.packets.has("contact_settlement"))
	_check("front/readout_is_read_only_and_has_propagation", bus.all_read_only and bus.packets.has("stored_release")
		and bus.packets.has("cast_lifecycle") and bus.packets.realized_extent.size() > 2)
	_check("front/propagation_readout_has_pose_arc_and_wind", bus.packets.realized_extent.any(func(packet):
		return (packet.has("sections") and packet.get("pose") is Transform3D and packet.get("arc_mix") is float
			and packet.get("wind", Vector3.ZERO).is_equal_approx(-packet.pose.basis.z * 1.35))))
	var charge := world.ledger.effect("ready/" + root_node + "/stored_charge")
	_check("front/phase_reserve_reaches_full", absf(bus.packets.stored_release[0].ratio - 1.0) < 0.00001
		and charge != null and charge.remaining_micro == 0)
	world.queue_free()
	await _ticks(2)


func _pool(world: Fixture, flow: Flow, id: String, at: Vector3) -> Pool:
	var pool := Pool.new()
	world.add_child(pool)
	pool.position = at
	pool.configure(flow, id, 2 * MG, Vector2.ONE)
	world.ledger.issue_lot(id, id + "/water", "water", MG)
	return pool


func _water_and_heat() -> void:
	var world := _fixture()
	var flow := Flow.new(world.ledger, world.queue)
	var inlet := _pool(world, flow, "inlet", Vector3(0, 2, 0))
	var outlet := _pool(world, flow, "outlet", Vector3(1.5, 2, 0))
	var isolated := _pool(world, flow, "isolated", Vector3(0, 2, 2))
	# The path is live, but its flow rate is small enough to keep both shares present.
	inlet.add_outlet(outlet.record.world_id, 1)
	var cast := _cast("freeze_water_surface")
	var bus := Readout.new()
	var runner := _runner(world, "freeze", cast, {"locus": inlet.position}, bus)
	await _ticks(75)
	runner.request_release()
	await _ticks(3)
	_check("freeze/connected_cells_only_retained_after_channel",
		not runner.running and inlet._ice_shape.shape != null and outlet._ice_shape.shape != null
		and isolated.record.components.water_cell.ice_lots.is_empty())
	_check("freeze/typed_heat_receipt_and_exact_mg", bus.packets.has("phase_fraction") and _mass_error(world.ledger) == 0)
	var fractions: Array = bus.packets.get("phase_fraction", [])
	var beds := {"inlet": inlet.position, "outlet": outlet.position}
	_check("freeze/phase_fraction_has_bed_and_capacity_footprint", not fractions.is_empty()
		and fractions.all(func(packet):
			return (packet.get("step_id") == _entry(cast, "freeze") and packet.process == packet.step_id
				and packet.get("bed") == beds.get(packet.world_id)
				and packet.get("footprint", Vector3.ZERO).is_equal_approx(Vector3(1.0, 2 * MG / Pool.ICE_DENSITY_MG_M3, 1.0)))))
	bus = Readout.new()
	var dry_site := Vector3(90, 30, 90)
	runner = _runner(world, "freeze_dry", cast, {"locus": dry_site}, bus)
	await _ticks(9)
	runner.request_release()
	await _ticks(2)
	_check("freeze/dry_phase_issues_no_mass", world.queue.drain().any(func(r): return r.capability == "dry_phase")
		and _mass_error(world.ledger) == 0)
	var dry_contacts: Array = bus.packets.get("contact_settlement", [])
	_check("freeze/dry_phase_publishes_contact_geometry", dry_contacts.size() == 1
		and dry_contacts[0].get("step_id") == _entry(cast, "freeze") and dry_contacts[0].get("position") == dry_site
		and dry_contacts[0].get("normal") == Vector3.UP and dry_contacts[0].get("actor_hit") == false
		and dry_contacts[0].get("medium") == "ice" and dry_contacts[0].get("event") == "dry_phase"
		and dry_contacts[0].get("impulse_Ns") == 0.0 and not bus.packets.has("phase_fraction"))
	var record := world.ledger.world("granite")
	Thermal.configure(record, 290, 2, 0)
	cast = _cast("thermal_warm_pulse")
	runner = _runner(world, "warm", cast, {"locus": world.stone.position})
	await _ticks(42)
	runner.request_release()
	await _ticks(2)
	_check("warm/finite_heat_exchange_in_scope", float(record.components.thermal.get("temperature_K", 0)) > 290.5
		and world.queue.drain().any(func(r): return r.capability == "thermal_exchange") and _mass_error(world.ledger) == 0)
	world.queue_free()
	await _ticks(2)


func _gravity_and_support() -> void:
	var world := _fixture()
	var cast := _cast("pure_gravity_gather")
	var bus := Readout.new()
	var runner := _runner(world, "pure", cast, {"locus": Vector3(0, 3, 0)}, bus)
	await _ticks(39)
	_check("gravity/pure_selector_moves_rock_only", world.stone.position.x < 0.7
		and world.side.position.x == 13.0 and world.metal.position == Vector3(0.45, 3, 1.5)
		and not bus.packets.has("compression_phase"))
	runner.cancel()
	var before := world.mana.available_micro
	cast = _cast("gravity_horizon_ritual")
	bus = Readout.new()
	runner = _runner(world, "reactor", cast, {"locus": Vector3(0, 3, 0)}, bus)
	await _ticks(45)
	_check("gravity/mechanism_mounts_compression", world.get_children().any(func(n): return n is Compression)
		and bus.packets.has("compression_phase") and world.mana.available_micro < before and _mass_error(world.ledger) == 0)
	var well: Compression
	for child in world.get_children():
		if child is Compression:
			well = child
			break
	# Seed the real reactor through its intake port so the release test is independent of ablation timing.
	_body(world, "compression_feed", "rock", Vector3(0, 3, 0))
	_check("compression/release_fixture_has_real_captured_lot",
		well != null and well.reactor.absorb(world.ledger.world("compression_feed"), 180.0))
	await _ticks(2)
	var phases: Array = bus.packets.get("compression_phase", [])
	var streams: Array = bus.packets.get("comminution_stream", [])
	var step_id := _entry(cast, "well")
	_check("compression/readouts_have_field_geometry_and_step", not phases.is_empty() and not streams.is_empty()
		and phases.all(func(packet): return (packet.get("position") == Vector3(0, 3, 0)
			and packet.get("field_GM", 0.0) > 0.0 and packet.get("field_radius_m", 0.0) > 0.0))
		and phases.back().get("captured_count", 0) > 0
		and streams.all(func(packet): return packet.get("step_id") == step_id))
	var painted: Array[int] = []
	world.shard_surface_hook = func(body: RigidBody3D): painted.append(body.get_instance_id())
	runner.cancel()
	var outcome := runner.last_compression_release
	var residue := outcome.get("body") as RigidBody3D
	_check("compression/residue_calls_world_surface_hook_once", is_instance_valid(residue)
		and painted.count(residue.get_instance_id()) == 1 and outcome.get("mass_mg", 0) >= 3 * MG
		and _mass_error(world.ledger) == 0)
	var releases: Array = bus.packets.get("stored_release", [])
	_check("compression/stored_release_matches_settled_energy_and_pose", releases.size() == 1
		and releases[0].get("step_id") == step_id and releases[0].get("process") == step_id
		and releases[0].get("mode") == outcome.get("phase") and releases[0].get("kinetic_J") == 0.0
		and releases[0].get("thermal_J") == float(outcome.get("heat_micro_J", -1)) / MG
		and releases[0].get("curvature_J") == float(outcome.get("shock_micro_J", -1)) / MG
		and releases[0].get("position") == Vector3(0, 3, 0)
		and releases[0].get("radius_m") == maxf(0.35, float(phases.back().state.radius_m)))
	runner.reset()
	_check("compression/reset_clears_the_actual_release_outcome", runner.last_compression_release.is_empty()
		and is_instance_valid(residue) and not residue.is_queued_for_deletion())
	await _ticks(2)
	var actor := _body(world, "zone_body", "rock", Vector3(30, 4, 0))
	actor.gravity_scale = 1.0
	before = world.mana.available_micro
	cast = _cast("zero_g_lift")
	runner = _runner(world, "lift", cast, {"locus": actor.position})
	await _ticks(31)
	_check("gravity/zone_counteracts_and_draws_admitted_mana", absf(actor.position.y - 4.0) < 0.15
		and world.mana.available_micro < before - roundi(float(cast.budget.mana.upfront_mana) * MG))
	runner.cancel()
	await _ticks(2)
	cast = _cast("ward_load_barrier")
	bus = Readout.new()
	runner = _runner(world, "ward", cast, {"locus": Vector3(42, 3, 0)}, bus)
	await _ticks(4)
	var payload := _body(world, "load", "wood", Vector3(42, 3.4, 0))
	payload.gravity_scale = 1.0
	payload.collision_mask = 1
	await _ticks(42)
	_check("ward/jolt_bears_a_real_load", payload.position.y > 3.08 and payload.position.y < 3.19
		and bus.packets.support_pressure.any(func(packet): return packet.get("load_ratio", 0.0) > 0.1))
	runner.request_release()
	await _ticks(33)
	_check("ward/release_removes_its_surface_and_preserves_lot", payload.position.y < 2.8
		and not runner.running and _mass_error(world.ledger) == 0)
	world.queue_free()
	await _ticks(2)


func _guided_media() -> void:
	for medium in ["ice", "wood"]:
		var world := _fixture(true)
		var chosen := _body(world, medium, medium, Vector3(0, 3, 0.9))
		var cast := _cast("guided_" + medium + "_volley")
		var bus := Readout.new()
		var runner := _runner(world, medium + "_guided", cast, {"aim_ground": Vector3(0, 3, 9),
			"locus": Vector3(0, 3, 0)}, bus)
		var shot := _entry(cast, "throw")
		await _until(runner, shot, "active")
		await _ticks(2)
		var launch_speed := chosen.linear_velocity.length()
		world.aimstone.position = Vector3(8, 3, 8)
		await _ticks(20)
		_metrics[medium + "_guide"] = {"velocity_m_s": chosen.linear_velocity, "state": runner.state(shot),
			"reason": runner.reason(shot), "rock_at": world.stone.position}
		_check("guided/" + medium + "_only_selected_medium_tracks_live_aim", chosen.linear_velocity.x > 0.25
			and chosen.linear_velocity.z > 0.6 and chosen.linear_velocity.length() <= launch_speed + 0.005
			and world.stone.position == Vector3(1, 3, 0)
			and bus.packets.has("body_custody"))
		await _until(runner, shot, "completed")
		_check("guided/" + medium + "_zero_mg_and_released_handles", _mass_error(world.ledger) == 0
			and world.ledger.control_ticket(medium).is_empty() and not runner.running)
		var packets: Array = bus.packets.get("body_custody", [])
		_check("guided/" + medium + "_typed_body_custody_across_phases", not packets.is_empty()
			and packets.all(func(packet):
				var positions: Array = packet.bodies
				return (positions.get_typed_builtin() == TYPE_VECTOR3 and positions.is_read_only()
					and packet.step_id == packet.process and packet.medium == medium
					and packet.locus is Vector3 and packet.aim is Vector3))
			and ["acquire", "active", "hover", "project", "guide", "release"].all(func(phase):
				return packets.any(func(packet): return packet.phase == phase))
			and packets.any(func(packet): return packet.phase == "guide" and packet.aim == Vector3(8, 3, 8))
			and packets.filter(func(packet): return packet.phase == "release").size() == 3)
		world.queue_free()
		await _ticks(2)


func _driven_actor(world: Fixture, id: String, at: Vector3) -> DrivenActor:
	var actor := DrivenActor.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3.ONE * 0.5
	actor.add_child(shape)
	actor.position = at
	world.add_child(actor)
	world.ledger.create_world(id, "fixture", actor)
	return actor


func _grounded_gravity_drive() -> void:
	var world := _fixture()
	var floor := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(24, 0.5, 24)
	floor.add_child(shape)
	floor.position.y = -0.25
	world.add_child(floor)
	var grounded := _driven_actor(world, "grounded", Vector3(0, 0.5, 0))
	var outside := _driven_actor(world, "outside", Vector3(8, 0.5, 0))
	await _ticks(22)
	var airborne := _driven_actor(world, "airborne", Vector3(1, 2.5, 0))
	var cast := _cast("heavy_g_crush")
	var bus := Readout.new()
	var runner := _runner(world, "grounded_drive", cast, {"locus": Vector3(0, 0.25, 0)}, bus)
	await _ticks(5)
	var extent: Array = bus.packets.get("realized_extent", []).filter(func(packet): return packet.has("delta_g_m_s2"))
	var delta_y := float(extent.back().get("delta_g_m_s2", 0.0)) if not extent.is_empty() else 0.0
	var ratio := (Scales.G0_M_S2 + absf(delta_y)) / Scales.G0_M_S2
	_check("gravity_zone/only_grounded_in_bounds_drive_is_scaled", grounded.is_on_floor() and outside.is_on_floor()
		and not airborne.is_on_floor() and delta_y < 0.0 and grounded._drive.is_equal_approx(DrivenActor.DRIVE / ratio)
		and outside._drive == DrivenActor.DRIVE and airborne._drive == DrivenActor.DRIVE)
	var support: Array = bus.packets.get("support_pressure", [])
	_check("gravity_zone/readouts_match_applied_extent_and_load", not extent.is_empty() and not support.is_empty()
		and extent.back().get("process") == _entry(cast, "crush") and extent.back().get("position") == Vector3(0, 0.25, 0)
		and is_equal_approx(float(extent.back().get("distance_m", 0.0)), float(cast.scope.crush.filter.radius_m))
		and is_equal_approx(float(support.back().get("load_ratio", 0.0)), ratio)
		and is_equal_approx(float(support.back().get("max_pressure_ratio", 0.0)), ratio))
	runner.cancel()
	await _ticks(2)
	_check("gravity_zone/release_restores_unscaled_drive", grounded._drive == DrivenActor.DRIVE)
	world.queue_free()
	await _ticks(2)


func _explicit_handoff() -> void:
	var world := _fixture()
	world.ledger.transfer_control({"granite": {}}, "caster", "owner")
	var cast := _bound_plan("sustain_hover", world)
	var first: Dictionary = cast.nodes[0]
	var finish: Dictionary = first.duplicate(true)
	finish.id = "finish"
	finish.enter = []
	first.exit = [{"op": "Transfer", "ability": "handoff_world", "target": first.enter[0].target}]
	cast.nodes.append(finish)
	cast.ports.hold.processes.append(finish.id)
	cast.ports.hold.completion.node = finish.id
	cast.budget.mana.rates[finish.id] = cast.budget.mana.rates[first.id]
	cast.budget.mana.max_paid_mana += cast.budget.mana.rates[first.id]
	var declaration: String = first.enter[0].target
	for edge in cast.edges:
		if edge.kind == "dependency":
			edge.to = finish.id
			edge.handoff = [declaration]
	cast.edges.append({"kind": "dependency", "from": finish.id, "to": null, "event": "timeout", "when": "always", "handoff": []})
	var act: Dictionary = cast.scope.hold.act[0].duplicate(true)
	act.node = finish.id
	cast.scope.hold.act.append(act)
	var runner := _runner(world, "field_handoff", cast)
	await _until(runner, finish.id, "active")
	var pin := runner.field_address(declaration)
	_check("handoff/one_live_field_generation_survives_edge", runner.state(finish.id) == "active"
		and world.ledger.live_handle(pin, "caster") != null)
	await _until(runner, finish.id, "completed")
	_check("handoff/receiver_retires_transferred_handle", world.ledger.live_handle(pin, "caster") == null
		and world.ledger.control_ticket("granite").is_empty())
	world.queue_free()
	await _ticks(2)


func _shard_hook() -> void:
	var world := _fixture()
	var calls: Array[int] = []
	world.shard_surface_hook = func(body: RigidBody3D): calls.append(body.get_instance_id())
	var result := Partitioner.shatter_body(world.ledger, world.queue, world.ledger.world("granite"),
		Vector3(2500, 80, -200), world.stone.global_position, 3, 22)
	await _ticks(2)
	_check("shards/direct_world_surface_hook_once_per_piece", result.get("shard_ids", []).size() == 3
		and calls.size() == 3 and _mass_error(world.ledger) == 0)
	calls.clear()
	var cascade := Cascade.new(world.ledger, world, world.queue, "spall")
	world.ledger.issue_lot("iron", "iron/extra", "metal", 9 * MG)
	world.metal.mass = 12.0
	var event := cascade.sample(world.ledger.world("iron"), 1.3, true, 0.0, Vector3.RIGHT, Vector3.FORWARD, 1.0 / 60.0)
	_check("shards/comminution_uses_same_direct_hook", not event.get("shard_ids", []).is_empty()
		and calls.size() == event.shard_ids.size() and _mass_error(world.ledger) == 0)
	world.queue_free()
	await _ticks(2)


func _canonical_catalog() -> void:
	var path := "res://data/magic_v0_5/admitted_dags"
	var names := DirAccess.get_files_at(path)
	var count := 0
	for file in names:
		if not file.ends_with(".json"):
			continue
		var world := _fixture()
		var cast := _cast(file.get_basename())
		var runner := _runner(world, "catalog", cast, {"wait_for_beat": true})
		if runner.running:
			count += 1
		world.queue_free()
		await _ticks(2)
	_check("catalog/all_21_exported_dags_parse", count == 21)
	_metrics.canonical_dags = count


func _structural_front() -> void:
	var world := _fixture()
	var piece := Detach.new()
	world.add_child(piece)
	piece.position = Vector3(0, 3, 2.1)
	piece.configure(world.ledger, world.queue, "screen", "timber_light", Vector3(1.4, 0.8, 0.35), MG, "wood")
	var cast := _bound_plan("gale_pry_barricade", world)
	var bus := Readout.new()
	var runner := _runner(world, "shear", cast, {"caster_origin": Vector3(0, 3, 0)}, bus)
	await _ticks(94)
	runner.request_release()
	await _until(runner, cast.ports.gale.completion.node, "completed")
	_check("front/structural_port_leaves_cavity_and_conserves_mg", piece.binding.detached
		and piece.cavity_body != null and bus.packets.has("structural_detach") and _mass_error(world.ledger) == 0)
	world.queue_free()
	await _ticks(2)


func _projected_contact() -> void:
	var world := _fixture()
	var target := ImpulseReceiver.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(1, 1, .2)
	target.add_child(shape)
	target.position = Vector3(0.9, 3, 0.8)
	world.add_child(target)
	world.ledger.create_world("contact_receiver", "fixture", target)
	world.stone.collision_mask = 1
	world.ledger.transfer_control({"granite": {}}, "caster", "owner")
	var cast := _bound_plan("project_body", world)
	cast.scope.throw.act[0].aim_binding = "enter"
	var bus := Readout.new()
	var runner := _runner(world, "project_contact", cast, {}, bus)
	await _until(runner, _entry(cast, "throw"), "completed")
	_check("project/one_engine_settled_contact_reaches_bound_port",
		target.received.z > 0.0 and bus.packets.get("contact_settlement", []).size() == 1
		and _mass_error(world.ledger) == 0)
	_check("project/restores_contact_observer_after_release", world.stone.max_contacts_reported == 0
		and not world.stone.has_meta("admitted_contact_watch"))
	world.queue_free()
	await _ticks(2)


func _late_bystander() -> void:
	var world := _fixture()
	var support := Support.new()
	var grant := Grant.new()
	world.add_child(support)
	world.add_child(grant)
	world.ledger.create_world("supplier", "fixture", world)
	world.ledger.create_world("private_support", "fixture", support)
	var reserve := world.ledger.open_account("load_supply", "support_capacity", 900 * MG)
	var granted := grant.grant_capability(world.ledger, "private_grant", "supplier", "private_support",
		"mechanical_support", 900, reserve, 0, world.queue, "granite")
	var attached := support.attach(world.ledger, "private_support", Vector3(2, .08, 2), 900, false, world.queue, grant)
	await _ticks(3)
	var bystander := RigidBody3D.new()
	world.ledger.create_world("late_body", "fixture", bystander)
	world.add_child(bystander)
	_check("ward/late_registered_bystander_is_excluded", granted and attached
		and bystander in support.surface.get_collision_exceptions()
		and world.stone not in support.surface.get_collision_exceptions())
	world.queue_free()
	await _ticks(2)


func _conduction() -> void:
	var world := _fixture()
	var cast := _cast("thermal_warm_pulse")
	var subject: Dictionary = cast.subjects[0]
	subject.spatial.geometry = {"shape": "network", "extent_m": 4.0, "nodes": 3, "edges": 2}
	var op: Dictionary = cast.nodes[0].active[0]
	op.ability = "conduct"
	op.propagation = {"via": "electric", "reach_m": 4.0, "hops": 2}
	cast.scope.warm.mechanisms = ["conduction"]
	world.edges = [{"kind": "electric", "a": world.stone, "b": world.metal, "intact": true, "length_m": 1.6},
		{"kind": "electric", "a": "iron", "b": "side_stone", "intact": false, "length_m": 2.0}]
	var bus := Readout.new()
	var runner := _runner(world, "circuit", cast, {"locus": world.stone.position}, bus)
	await _ticks(6)
	runner.request_release()
	await _ticks(2)
	var circuits := world.queue.drain().filter(func(receipt): return receipt.capability == "conduct")
	_check("conduct/only_intact_in_scope_path_commits", circuits.size() == 2
		and circuits.any(func(packet): return "iron" in packet.receivers)
		and circuits.all(func(packet): return "side_stone" not in packet.receivers))
	var pulses: Array = bus.packets.get("conduction_pulse", [])
	var step_id := _entry(cast, "warm")
	_check("conduct/one_readout_has_routed_world_positions", pulses.size() == 1
		and pulses[0].get("step_id") == step_id and pulses[0].get("process") == step_id
		and pulses[0].get("route") == ["granite", "iron"]
		and pulses[0].get("nodes") == {"granite": world.stone.position, "iron": world.metal.position}
		and pulses[0].get("payload") == {"channel": "electric"})
	world.queue_free()
	await _ticks(2)


func _optical() -> void:
	var world := _fixture()
	var cast := _cast("thermal_warm_pulse")
	var process: Dictionary = cast.nodes[0]
	var target: String = process.active[0].target
	process.active = [{"ability": "attenuate", "op": "Drive", "target": target},
		{"ability": "illuminate", "op": "Drive", "target": target}]
	var act: Dictionary = cast.scope.warm.act[0].duplicate(true)
	act.index = 1
	cast.scope.warm.act.append(act)
	cast.scope.warm.mechanisms = ["optical"]
	var runner := _runner(world, "optical", cast, {"caster_origin": Vector3(0, 3, 0)})
	await _ticks(6)
	var layers := world.optical.values()
	_check("optical/orthogonal_operations_share_a_subject", layers.size() == 2
		and layers.any(func(layer): return layer.transmission < 1.0)
		and layers.any(func(layer): return layer.light_level > 0.0))
	runner.request_release()
	await _ticks(2)
	_check("optical/release_retires_both_layers", not runner.running and world.optical.is_empty())
	world.queue_free()
	await _ticks(2)
