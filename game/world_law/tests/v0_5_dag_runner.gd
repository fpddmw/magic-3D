extends SceneTree
## Jolt integration against serialized ClauseLinker artifacts from the three
## canonical v0.5 clauses. The Godot test has no Python dependency.
const Ledger = preload("res://world_law/world_ledger.gd")
const Runner = preload("res://world_law/dag_process_runner.gd")
const MG := 1_000_000

var _checks: Dictionary
var _metrics: Dictionary


class Fixture extends Node3D:
	var ledger := Ledger.new()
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
	_invalid_plans()
	var passed := _checks.values().count(true)
	print("DAG_RUNTIME_METRICS ", JSON.stringify(_metrics))
	print("GATE_V0_5_DAG %d/%d passed" % [passed, _checks.size()])
	quit(0 if passed == _checks.size() and _checks.size() >= 25 else 1)


func _pipeline() -> void:
	var world := _fixture()
	var cast := _cast(PIPELINE)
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
	_check("pipeline/exact_admitted_price", world.mana.available_micro == 200 * MG - roundi(cast.quote.max_paid_mana * MG))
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
	var holding_plan := _cast(HOVER)
	var hovering := _runner(world, "existing_hover", holding_plan)
	var hold := _entry(holding_plan, "hold")
	await _until(hovering, hold, "active")
	world.stone.gravity_scale = 1.0
	await _ticks(15)
	_check("relay/real_airborne_held_body", world.stone.position.y > 2.95 and absf(world.stone.linear_velocity.y) < 0.05)
	var plan := _cast(RELAY)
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
	var cast := _cast(PIPELINE)
	var executor := _runner(world, "interruption", cast)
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
	world.queue_free()
	await _ticks(2)


func _field_relay() -> void:
	var world := _fixture()
	world.ledger.transfer_control({"granite": {}}, "caster", "existing_field")
	var field := world.ledger.open_handle("field", "air", "caster", [world.ledger.world_address("granite")],
		Vector3(1, 3, 0), "gravity")
	var cast := _cast(FIELD_RELAY)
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
		var cast := _cast(RESERVE_PIPELINE)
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
	var cast := _cast(PIPELINE)
	var bad := Runner.new()
	world.add_child(bad)
	var finish: Dictionary = cast.admission_recipe.Processes.nodes.back()
	finish.on[0].to.append(_entry(cast, "hold"))
	_check("admission/cycle_fails_before_upfront", not bad.start(world.ledger, "bad", "caster", cast, "mana", world.queue)
		and world.mana.available_micro == before and world.ledger.control_ticket("granite").is_empty())
	cast = _cast(PIPELINE)
	cast.rules.back().targets[0][1].type = "FieldHandle"
	_check("admission/typed_aim_fails_before_upfront", not bad.start(world.ledger, "bad", "caster", cast, "mana", world.queue)
		and world.mana.available_micro == before)
	world.queue_free()


func _fixture() -> Fixture:
	var world := Fixture.new()
	root.add_child(world)
	world.stone = _body(world, "granite", "rock", Vector3(1.0, 3.0, 0.0))
	world.side = _body(world, "side_stone", "rock", Vector3(13.0, 3.0, 0.0))
	world.metal = _body(world, "iron", "metal", Vector3(0.45, 3.0, 1.5))
	world.aimstone = Node3D.new()
	world.aimstone.position = Vector3(0, 3, 9)
	world.add_child(world.aimstone)
	world.ledger.create_world("aimstone", "fixture", world.aimstone)
	world.ledger.bind_knot("track", world.ledger.world_address("aimstone", "position"))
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


func _runner(world: Fixture, key: String, cast: Dictionary) -> Runner:
	var executor := Runner.new()
	world.add_child(executor)
	if not executor.start(world.ledger, key, "caster", cast, "mana", world.queue):
		push_error("Runner rejected %s: %s" % [key, executor.error])
	return executor


func _cast(serialized: String) -> Dictionary:
	return JSON.parse_string(serialized)


func _entry(cast: Dictionary, key: String) -> String:
	for rule in cast.rules:
		if rule.key == key:
			return rule.entry
	return ""


func _form_target(cast: Dictionary, id: String) -> String:
	for node in cast.admission_recipe.Processes.nodes:
		if node.id == id:
			return node.enter[0].target
	return ""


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


# ClauseLinker outputs for the fixture snapshots above, serialized without rewriting ports or prices.
const PIPELINE := """
{
  "admission_recipe": {
    "version": "0.3.1",
    "scale": "small",
    "name": "v0.5 scoped cast",
    "Concepts": [
      {"id": "c0_d1", "nature": "gravity"},
      {"id": "c1_d1", "nature": "gravity"},
      {"id": "c2_d1", "nature": "gravity"},
      {"id": "c3_d1", "nature": "earth"}
    ],
    "Subjects": [
      {"id": "c0_d0", "kind": "Field", "concept": "c0_d1", "source": {"kind": "Manifest"}, "spatial": {"carrier": "Region", "geometry": {"shape": "sphere", "extent_m": 3}, "reference": {"anchor": "aim_point", "bind": "enter"}, "distribution": "uniform"}},
      {"id": "c1_d0", "kind": "Field", "concept": "c1_d1", "source": {"kind": "Manifest"}, "spatial": {"carrier": "Region", "geometry": {"shape": "sphere", "extent_m": 3}, "reference": {"anchor": "aim_point", "bind": "enter"}, "distribution": "uniform"}},
      {"id": "c2_d0", "kind": "Field", "concept": "c2_d1", "source": {"kind": "Manifest"}, "spatial": {"carrier": "Region", "geometry": {"shape": "sphere", "extent_m": 2}, "reference": {"anchor": "target", "bind": "enter"}, "distribution": "uniform"}},
      {"id": "c3_d0", "kind": "Material", "concept": "c3_d1", "source": {"kind": "Manifest"}, "spatial": {"carrier": "Body", "geometry": {"shape": "mass", "extent_m": 0.75, "bodies": 4}, "reference": {"anchor": "target", "bind": "live"}, "distribution": "uniform"}}
    ],
    "Relations": [],
    "Contracts": [
      {"id": "c0_d2", "controller": "caster", "mobility": "free", "focus": "none", "provider": "@caster", "max_s": 1},
      {"id": "c1_d2", "controller": "caster", "mobility": "free", "focus": "none", "provider": "@caster", "max_s": 1},
      {"id": "c2_d2", "controller": "caster", "mobility": "free", "focus": "none", "provider": "@caster", "max_s": 1},
      {"id": "c3_d2", "controller": "caster", "mobility": "free", "focus": "none", "provider": "@caster", "max_s": 1}
    ],
    "Expression": [],
    "Processes": {
      "entry": ["c0_d3", "c1_d3"],
      "nodes": [
        {"id": "c0_d3", "contract": "c0_d2", "join": "any", "enter": [{"op": "Establish", "ability": "form", "target": "c0_d0"}], "active": [{"op": "Drive", "ability": "accelerate", "target": "c0_d0", "axis": "radial_in"}], "exit": [{"op": "Withdraw", "ability": "end", "target": "c0_d0"}], "on": [{"event": "timeout", "when": "always", "to": ["c2_d3"]}]},
        {"id": "c1_d3", "contract": "c1_d2", "join": "any", "enter": [{"op": "Establish", "ability": "form", "target": "c1_d0"}], "active": [{"op": "Drive", "ability": "accelerate", "target": "c1_d0", "axis": "radial_in"}], "exit": [{"op": "Withdraw", "ability": "end", "target": "c1_d0"}], "on": [{"event": "timeout", "when": "always", "to": []}]},
        {"id": "c2_d3", "contract": "c2_d2", "join": "all", "enter": [{"op": "Establish", "ability": "form", "target": "c2_d0"}], "active": [{"op": "Drive", "ability": "accelerate", "target": "c2_d0", "axis": "up"}], "exit": [{"op": "Withdraw", "ability": "end", "target": "c2_d0"}], "on": [{"event": "timeout", "when": "always", "to": ["c3_d3"]}]},
        {"id": "c3_d3", "contract": "c3_d2", "join": "all", "enter": [{"op": "Establish", "ability": "form", "target": "c3_d0"}, {"op": "Drive", "ability": "project", "target": "c3_d0", "axis": "aim"}], "active": [], "exit": [{"op": "Withdraw", "ability": "end", "target": "c3_d0"}], "on": [{"event": "timeout", "when": "always", "to": []}]}
      ]
    }
  },
  "quote": {"tariff_version": "tariff-0.3.1", "upfront_mana": 42.82, "mana_per_s": 25.692, "rates": {"c0_d3": 8.564, "c1_d3": 8.564, "c2_d3": 8.564, "c3_d3": 0}, "max_paid_mana": 68.512, "reserve_capacity": 0, "total_impulse_budget": 0},
  "rules": [
    {
      "key": "get",
      "entry": "c0_d3",
      "completion": ["c0_d3", "timeout"],
      "bindings": [["anchor", {"xyz": [0, 3, 0]}]],
      "targets": [["anchor", {"type": "Locus", "bodies": [], "position": {"xyz": [0, 3, 0]}, "address": null, "available": 0, "signature": null}]],
      "selector": {"input": "anchor", "media": ["rock"], "excluded_media": [], "tags_all": [], "radius_m": 3},
      "selected": {"type": "BodySet", "bodies": [{"key": "granite", "generation": 1, "medium": "rock", "position": {"xyz": [1, 3, 0]}, "tags": [], "controller": null, "live": true}], "position": {"xyz": [0, 3, 0]}, "address": null, "available": 0, "signature": null},
      "act": [{"process": "c0_d3", "phase": "active", "index": 0, "selector_input": "anchor", "aim_input": null, "aim_binding": null, "external_alias": null, "alias_endpoints": []}],
      "collateral": "physical_transfer",
      "outputs": [["bodies", "anchor"]],
      "reserves": [],
      "processes": ["c0_d3"]
    },
    {
      "key": "side",
      "entry": "c1_d3",
      "completion": ["c1_d3", "timeout"],
      "bindings": [["anchor", {"xyz": [12, 3, 0]}]],
      "targets": [["anchor", {"type": "Locus", "bodies": [], "position": {"xyz": [12, 3, 0]}, "address": null, "available": 0, "signature": null}]],
      "selector": {"input": "anchor", "media": ["rock"], "excluded_media": [], "tags_all": [], "radius_m": 3},
      "selected": {"type": "BodySet", "bodies": [{"key": "side_stone", "generation": 1, "medium": "rock", "position": {"xyz": [13, 3, 0]}, "tags": [], "controller": null, "live": true}], "position": {"xyz": [12, 3, 0]}, "address": null, "available": 0, "signature": null},
      "act": [{"process": "c1_d3", "phase": "active", "index": 0, "selector_input": "anchor", "aim_input": null, "aim_binding": null, "external_alias": null, "alias_endpoints": []}],
      "collateral": "physical_transfer",
      "outputs": [["bodies", "anchor"]],
      "reserves": [],
      "processes": ["c1_d3"]
    },
    {
      "key": "hold",
      "entry": "c2_d3",
      "completion": ["c2_d3", "timeout"],
      "bindings": [["bodies", {"clause": "get", "port": "bodies"}]],
      "targets": [["bodies", {"type": "BodySet", "bodies": [{"key": "granite", "generation": 1, "medium": "rock", "position": {"xyz": [1, 3, 0]}, "tags": [], "controller": null, "live": true}], "position": {"xyz": [0, 3, 0]}, "address": null, "available": 0, "signature": null}]],
      "selector": {"input": "bodies", "media": null, "excluded_media": [], "tags_all": [], "radius_m": null},
      "selected": {"type": "BodySet", "bodies": [{"key": "granite", "generation": 1, "medium": "rock", "position": {"xyz": [1, 3, 0]}, "tags": [], "controller": null, "live": true}], "position": {"xyz": [0, 3, 0]}, "address": null, "available": 0, "signature": null},
      "act": [{"process": "c2_d3", "phase": "active", "index": 0, "selector_input": "bodies", "aim_input": null, "aim_binding": null, "external_alias": null, "alias_endpoints": []}],
      "collateral": "physical_transfer",
      "outputs": [["bodies", "bodies"]],
      "reserves": [],
      "processes": ["c2_d3"]
    },
    {
      "key": "throw",
      "entry": "c3_d3",
      "completion": ["c3_d3", "timeout"],
      "bindings": [["aim", {"kind": "knot", "key": "track", "generation": null, "view": "handle"}], ["bodies", {"clause": "hold", "port": "bodies"}]],
      "targets": [["aim", {"type": "Locus", "bodies": [], "position": {"xyz": [0, 3, 9]}, "address": {"kind": "world", "key": "aimstone", "generation": 1, "view": "position"}, "available": 0, "signature": null}], ["bodies", {"type": "BodySet", "bodies": [{"key": "granite", "generation": 1, "medium": "rock", "position": {"xyz": [1, 3, 0]}, "tags": [], "controller": null, "live": true}], "position": {"xyz": [0, 3, 0]}, "address": null, "available": 0, "signature": null}]],
      "selector": {"input": "bodies", "media": ["rock"], "excluded_media": [], "tags_all": [], "radius_m": null},
      "selected": {"type": "BodySet", "bodies": [{"key": "granite", "generation": 1, "medium": "rock", "position": {"xyz": [1, 3, 0]}, "tags": [], "controller": null, "live": true}], "position": {"xyz": [0, 3, 0]}, "address": null, "available": 0, "signature": null},
      "act": [{"process": "c3_d3", "phase": "enter", "index": 1, "selector_input": "bodies", "aim_input": "aim", "aim_binding": "live", "external_alias": "c3_d0", "alias_endpoints": []}],
      "collateral": "physical_transfer",
      "outputs": [["bodies", "bodies"]],
      "reserves": [],
      "processes": ["c3_d3"]
    }
  ]
}
"""
const HOVER := """
{
  "admission_recipe": {
    "version": "0.3.1",
    "scale": "small",
    "name": "v0.5 scoped cast",
    "Concepts": [
      {"id": "c0_d1", "nature": "gravity"}
    ],
    "Subjects": [
      {"id": "c0_d0", "kind": "Field", "concept": "c0_d1", "source": {"kind": "Manifest"}, "spatial": {"carrier": "Region", "geometry": {"shape": "sphere", "extent_m": 2}, "reference": {"anchor": "target", "bind": "enter"}, "distribution": "uniform"}}
    ],
    "Relations": [],
    "Contracts": [
      {"id": "c0_d2", "controller": "caster", "mobility": "free", "focus": "none", "provider": "@caster", "max_s": 1}
    ],
    "Expression": [],
    "Processes": {
      "entry": ["c0_d3"],
      "nodes": [
        {"id": "c0_d3", "contract": "c0_d2", "join": "any", "enter": [{"op": "Establish", "ability": "form", "target": "c0_d0"}], "active": [{"op": "Drive", "ability": "accelerate", "target": "c0_d0", "axis": "up"}], "exit": [{"op": "Withdraw", "ability": "end", "target": "c0_d0"}], "on": [{"event": "timeout", "when": "always", "to": []}]}
      ]
    }
  },
  "quote": {"tariff_version": "tariff-0.3.1", "upfront_mana": 4.164, "mana_per_s": 2.776, "rates": {"c0_d3": 2.776}, "max_paid_mana": 6.94, "reserve_capacity": 0, "total_impulse_budget": 0},
  "rules": [
    {
      "key": "hold",
      "entry": "c0_d3",
      "completion": ["c0_d3", "timeout"],
      "bindings": [["bodies", {"kind": "world", "key": "granite", "generation": 1, "view": "handle"}]],
      "targets": [["bodies", {"type": "BodySet", "bodies": [{"key": "granite", "generation": 1, "medium": "rock", "position": {"xyz": [1, 3, 0]}, "tags": [], "controller": "caster", "live": true}], "position": null, "address": {"kind": "world", "key": "granite", "generation": 1, "view": "handle"}, "available": 0, "signature": null}]],
      "selector": {"input": "bodies", "media": null, "excluded_media": [], "tags_all": [], "radius_m": null},
      "selected": {"type": "BodySet", "bodies": [{"key": "granite", "generation": 1, "medium": "rock", "position": {"xyz": [1, 3, 0]}, "tags": [], "controller": "caster", "live": true}], "position": null, "address": {"kind": "world", "key": "granite", "generation": 1, "view": "handle"}, "available": 0, "signature": null},
      "act": [{"process": "c0_d3", "phase": "active", "index": 0, "selector_input": "bodies", "aim_input": null, "aim_binding": null, "external_alias": null, "alias_endpoints": []}],
      "collateral": "physical_transfer",
      "outputs": [["bodies", "bodies"]],
      "reserves": [],
      "processes": ["c0_d3"]
    }
  ]
}
"""
const RELAY := """
{
  "admission_recipe": {
    "version": "0.3.1",
    "scale": "small",
    "name": "v0.5 scoped cast",
    "Concepts": [
      {"id": "c0_d1", "nature": "earth"}
    ],
    "Subjects": [
      {"id": "c0_d0", "kind": "Material", "concept": "c0_d1", "source": {"kind": "Manifest"}, "spatial": {"carrier": "Body", "geometry": {"shape": "mass", "extent_m": 0.75, "bodies": 4}, "reference": {"anchor": "target", "bind": "live"}, "distribution": "uniform"}}
    ],
    "Relations": [],
    "Contracts": [
      {"id": "c0_d2", "controller": "caster", "mobility": "free", "focus": "none", "provider": "@caster", "max_s": 1}
    ],
    "Expression": [],
    "Processes": {
      "entry": ["c0_d3"],
      "nodes": [
        {"id": "c0_d3", "contract": "c0_d2", "join": "any", "enter": [{"op": "Establish", "ability": "form", "target": "c0_d0"}, {"op": "Drive", "ability": "project", "target": "c0_d0", "axis": "aim"}], "active": [], "exit": [{"op": "Withdraw", "ability": "end", "target": "c0_d0"}], "on": [{"event": "timeout", "when": "always", "to": []}]}
      ]
    }
  },
  "quote": {"tariff_version": "tariff-0.3.1", "upfront_mana": 9.31, "mana_per_s": 0.0, "rates": {"c0_d3": 0}, "max_paid_mana": 9.31, "reserve_capacity": 0, "total_impulse_budget": 0},
  "rules": [
    {
      "key": "throw",
      "entry": "c0_d3",
      "completion": ["c0_d3", "timeout"],
      "bindings": [["aim", {"kind": "knot", "key": "track", "generation": null, "view": "handle"}], ["bodies", {"kind": "knot", "key": "held_rock", "generation": null, "view": "handle"}]],
      "targets": [["aim", {"type": "Locus", "bodies": [], "position": {"xyz": [0, 3, 9]}, "address": {"kind": "world", "key": "aimstone", "generation": 1, "view": "position"}, "available": 0, "signature": null}], ["bodies", {"type": "BodySet", "bodies": [{"key": "granite", "generation": 1, "medium": "rock", "position": {"xyz": [1, 3, 0]}, "tags": [], "controller": "caster", "live": true}], "position": null, "address": {"kind": "relation", "key": "suspension", "generation": 2, "view": "members"}, "available": 0, "signature": null}]],
      "selector": {"input": "bodies", "media": ["rock"], "excluded_media": [], "tags_all": [], "radius_m": null},
      "selected": {"type": "BodySet", "bodies": [{"key": "granite", "generation": 1, "medium": "rock", "position": {"xyz": [1, 3, 0]}, "tags": [], "controller": "caster", "live": true}], "position": null, "address": {"kind": "relation", "key": "suspension", "generation": 2, "view": "members"}, "available": 0, "signature": null},
      "act": [{"process": "c0_d3", "phase": "enter", "index": 1, "selector_input": "bodies", "aim_input": "aim", "aim_binding": "live", "external_alias": "c0_d0", "alias_endpoints": []}],
      "collateral": "physical_transfer",
      "outputs": [["bodies", "bodies"]],
      "reserves": [],
      "processes": ["c0_d3"]
    }
  ]
}
"""
const RESERVE_PIPELINE := """
{
  "admission_recipe": {
    "version": "0.3.1",
    "scale": "small",
    "name": "v0.5 scoped cast",
    "Concepts": [
      {"id": "c0_d1", "nature": "gravity"},
      {"id": "c1_d1", "nature": "gravity"},
      {"id": "c2_d1", "nature": "earth"}
    ],
    "Subjects": [
      {"id": "c0_d0", "kind": "Field", "concept": "c0_d1", "source": {"kind": "Manifest"}, "spatial": {"carrier": "Region", "geometry": {"shape": "sphere", "extent_m": 3}, "reference": {"anchor": "aim_point", "bind": "enter"}, "distribution": "uniform"}},
      {"id": "c1_d0", "kind": "Field", "concept": "c1_d1", "source": {"kind": "Manifest"}, "spatial": {"carrier": "Region", "geometry": {"shape": "sphere", "extent_m": 2}, "reference": {"anchor": "target", "bind": "enter"}, "distribution": "uniform"}},
      {"id": "c2_d0", "kind": "Material", "concept": "c2_d1", "source": {"kind": "Manifest"}, "spatial": {"carrier": "Body", "geometry": {"shape": "mass", "extent_m": 0.75, "bodies": 4}, "reference": {"anchor": "target", "bind": "live"}, "distribution": "uniform"}}
    ],
    "Relations": [],
    "Contracts": [
      {"id": "c0_d2", "controller": "caster", "mobility": "free", "focus": "none", "provider": "@caster", "max_s": 1},
      {"id": "c1_d2", "controller": "caster", "mobility": "free", "focus": "none", "provider": "@caster", "max_s": 1},
      {"id": "c2_d2", "controller": "caster", "mobility": "free", "focus": "none", "provider": "@caster", "max_s": 1}
    ],
    "Expression": [],
    "Processes": {
      "entry": ["c0_d3"],
      "nodes": [
        {"id": "c0_d3", "contract": "c0_d2", "join": "any", "enter": [{"op": "Establish", "ability": "form", "target": "c0_d0"}], "active": [{"op": "Drive", "ability": "accelerate", "target": "c0_d0", "axis": "radial_in"}], "exit": [{"op": "Withdraw", "ability": "end", "target": "c0_d0"}], "on": [{"event": "timeout", "when": "always", "to": ["c1_d3"]}]},
        {"id": "c1_d3", "contract": "c1_d2", "join": "all", "enter": [{"op": "Establish", "ability": "form", "target": "c1_d0"}], "active": [{"op": "Drive", "ability": "accelerate", "target": "c1_d0", "axis": "up"}], "exit": [{"op": "Withdraw", "ability": "end", "target": "c1_d0"}], "on": [{"event": "timeout", "when": "always", "to": ["c2_d3"]}]},
        {"id": "c2_d3", "contract": "c2_d2", "join": "all", "enter": [{"op": "Establish", "ability": "form", "target": "c2_d0"}, {"op": "Drive", "ability": "project", "target": "c2_d0", "axis": "aim"}], "active": [], "exit": [{"op": "Withdraw", "ability": "end", "target": "c2_d0"}], "on": [{"event": "timeout", "when": "always", "to": []}]}
      ]
    }
  },
  "quote": {"tariff_version": "tariff-0.3.1", "upfront_mana": 29.25, "mana_per_s": 13.0, "rates": {"c0_d3": 6.5, "c1_d3": 6.5, "c2_d3": 0}, "max_paid_mana": 42.25, "reserve_capacity": 0, "total_impulse_budget": 0},
  "rules": [
    {
      "key": "get",
      "entry": "c0_d3",
      "completion": ["c0_d3", "timeout"],
      "bindings": [["anchor", {"xyz": [0, 3, 0]}]],
      "targets": [["anchor", {"type": "Locus", "bodies": [], "position": {"xyz": [0, 3, 0]}, "address": null, "available": 0, "signature": null}]],
      "selector": {"input": "anchor", "media": ["rock"], "excluded_media": [], "tags_all": [], "radius_m": 3},
      "selected": {"type": "BodySet", "bodies": [{"key": "granite", "generation": 1, "medium": "rock", "position": {"xyz": [1, 3, 0]}, "tags": [], "controller": null, "live": true}], "position": {"xyz": [0, 3, 0]}, "address": null, "available": 0, "signature": null},
      "act": [{"process": "c0_d3", "phase": "active", "index": 0, "selector_input": "anchor", "aim_input": null, "aim_binding": null, "external_alias": null, "alias_endpoints": []}],
      "collateral": "physical_transfer",
      "outputs": [["bodies", "anchor"]],
      "reserves": [],
      "processes": ["c0_d3"]
    },
    {
      "key": "hold",
      "entry": "c1_d3",
      "completion": ["c1_d3", "timeout"],
      "bindings": [["bodies", {"clause": "get", "port": "bodies"}], ["fuel", {"kind": "reserve", "key": "pulse", "generation": 1, "view": "handle"}]],
      "targets": [["bodies", {"type": "BodySet", "bodies": [{"key": "granite", "generation": 1, "medium": "rock", "position": {"xyz": [1, 3, 0]}, "tags": [], "controller": null, "live": true}], "position": {"xyz": [0, 3, 0]}, "address": null, "available": 0, "signature": null}], ["fuel", {"type": "ReserveHandle", "bodies": [], "position": null, "address": {"kind": "reserve", "key": "pulse", "generation": 1, "view": "handle"}, "available": 3, "signature": null}]],
      "selector": {"input": "bodies", "media": null, "excluded_media": [], "tags_all": [], "radius_m": null},
      "selected": {"type": "BodySet", "bodies": [{"key": "granite", "generation": 1, "medium": "rock", "position": {"xyz": [1, 3, 0]}, "tags": [], "controller": null, "live": true}], "position": {"xyz": [0, 3, 0]}, "address": null, "available": 0, "signature": null},
      "act": [{"process": "c1_d3", "phase": "active", "index": 0, "selector_input": "bodies", "aim_input": null, "aim_binding": null, "external_alias": null, "alias_endpoints": []}],
      "collateral": "physical_transfer",
      "outputs": [["bodies", "bodies"]],
      "reserves": [{"port": "fuel", "address": {"kind": "reserve", "key": "pulse", "generation": 1, "view": "handle"}, "minimum": 2, "spend": 1}],
      "processes": ["c1_d3"]
    },
    {
      "key": "throw",
      "entry": "c2_d3",
      "completion": ["c2_d3", "timeout"],
      "bindings": [["aim", {"kind": "knot", "key": "track", "generation": null, "view": "handle"}], ["bodies", {"clause": "hold", "port": "bodies"}]],
      "targets": [["aim", {"type": "Locus", "bodies": [], "position": {"xyz": [0, 3, 9]}, "address": {"kind": "world", "key": "aimstone", "generation": 1, "view": "position"}, "available": 0, "signature": null}], ["bodies", {"type": "BodySet", "bodies": [{"key": "granite", "generation": 1, "medium": "rock", "position": {"xyz": [1, 3, 0]}, "tags": [], "controller": null, "live": true}], "position": {"xyz": [0, 3, 0]}, "address": null, "available": 0, "signature": null}]],
      "selector": {"input": "bodies", "media": ["rock"], "excluded_media": [], "tags_all": [], "radius_m": null},
      "selected": {"type": "BodySet", "bodies": [{"key": "granite", "generation": 1, "medium": "rock", "position": {"xyz": [1, 3, 0]}, "tags": [], "controller": null, "live": true}], "position": {"xyz": [0, 3, 0]}, "address": null, "available": 0, "signature": null},
      "act": [{"process": "c2_d3", "phase": "enter", "index": 1, "selector_input": "bodies", "aim_input": "aim", "aim_binding": "live", "external_alias": "c2_d0", "alias_endpoints": []}],
      "collateral": "physical_transfer",
      "outputs": [["bodies", "bodies"]],
      "reserves": [],
      "processes": ["c2_d3"]
    }
  ]
}
"""
const FIELD_RELAY := """
{
  "admission_recipe": {
    "version": "0.3.1",
    "scale": "small",
    "name": "v0.5 scoped cast",
    "Concepts": [
      {"id": "c0_d1", "nature": "gravity"}
    ],
    "Subjects": [
      {"id": "c0_d0", "kind": "Field", "concept": "c0_d1", "source": {"kind": "Manifest"}, "spatial": {"carrier": "Region", "geometry": {"shape": "sphere", "extent_m": 2}, "reference": {"anchor": "target", "bind": "enter"}, "distribution": "uniform"}}
    ],
    "Relations": [],
    "Contracts": [
      {"id": "c0_d2", "controller": "caster", "mobility": "free", "focus": "none", "provider": "@caster", "max_s": 1}
    ],
    "Expression": [],
    "Processes": {
      "entry": ["c0_d3"],
      "nodes": [
        {"id": "c0_d3", "contract": "c0_d2", "join": "any", "enter": [{"op": "Establish", "ability": "form", "target": "c0_d0"}], "active": [{"op": "Drive", "ability": "accelerate", "target": "c0_d0", "axis": "up"}], "exit": [{"op": "Withdraw", "ability": "end", "target": "c0_d0"}], "on": [{"event": "timeout", "when": "always", "to": []}]}
      ]
    }
  },
  "quote": {"tariff_version": "tariff-0.3.1", "upfront_mana": 4.164, "mana_per_s": 2.776, "rates": {"c0_d3": 2.776}, "max_paid_mana": 6.94, "reserve_capacity": 0, "total_impulse_budget": 0},
  "rules": [
    {
      "key": "hold",
      "entry": "c0_d3",
      "completion": ["c0_d3", "timeout"],
      "bindings": [["bodies", {"kind": "field", "key": "air", "generation": 2, "view": "handle"}]],
      "targets": [["bodies", {"type": "FieldHandle", "bodies": [], "position": null, "address": {"kind": "field", "key": "air", "generation": 2, "view": "handle"}, "available": 0, "signature": "gravity"}]],
      "selector": {"input": "bodies", "media": null, "excluded_media": [], "tags_all": [], "radius_m": null},
      "selected": {"type": "FieldHandle", "bodies": [], "position": null, "address": {"kind": "field", "key": "air", "generation": 2, "view": "handle"}, "available": 0, "signature": "gravity"},
      "act": [{"process": "c0_d3", "phase": "active", "index": 0, "selector_input": "bodies", "aim_input": null, "aim_binding": null, "external_alias": "c0_d0", "alias_endpoints": []}],
      "collateral": "physical_transfer",
      "outputs": [["bodies", "bodies"]],
      "reserves": [],
      "processes": ["c0_d3"]
    }
  ]
}
"""
