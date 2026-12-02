extends SceneTree

const Scenario = preload("res://art_lab/wa_s9/scenario.gd")
const Well = preload("res://world_law/proxies/anomaly_well_proxy.gd")
const Reactor = preload("res://world_law/capabilities/compression_reactor.gd")
const Ledger = preload("res://world_law/world_ledger.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var fixtures := {}
	for take in Scenario.TAKES:
		var fixture := Scenario.new()
		fixture.take = take
		fixture.position.x = 20.0 * fixtures.size()
		fixture.compression_reference = fixtures.get("s9_3_well")
		root.add_child(fixture)
		fixtures[take] = fixture
	var exhaustion := _make_isolated_well("exhaustion", 200_000, 140.0)
	var disconnected := _make_isolated_well("disconnection", 70_000_000, 160.0)
	disconnected.well.mana_account = null
	var rejected_body := _make_feed(exhaustion.host, "invalid_feed", Vector3.ZERO, "wood", false)
	var real_ice := _make_feed(exhaustion.host, "real_ice", Vector3.ZERO, "ice", false)
	var unregistered := _make_feed(exhaustion.host, "unregistered", Vector3.ZERO, "rock", true)
	_check("rejects_material_outside_feed_contract", not exhaustion.well.reactor.can_absorb(rejected_body))
	_check("admits_real_ice", exhaustion.well.reactor.can_absorb(real_ice))
	_check("rejects_unregistered_body", not exhaustion.well.reactor.can_absorb(unregistered))
	_check("empty_chamber_rejects_work", not disconnected.well.reactor.chamber_squeeze(100000.0))
	_check_release_edges()
	for _tick in Scenario.RELEASE_TICKS.values().max() + 65:
		await physics_frame
	for take in fixtures:
		var fixture: Scenario = fixtures[take]
		var checks := fixture.checks()
		for key in checks:
			_check(take + "/" + key, checks[key])
		if checks.values().has(false):
			var report := fixture.report()
			report.capture_log = {"packets": fixture.capture_log.size(), "last": fixture.capture_log.back() if not fixture.capture_log.is_empty() else {}}
			print("%s %s" % [take, JSON.stringify(report)])
	var chamber: Scenario = fixtures.s9_3_chamber
	var well: Scenario = fixtures.s9_3_well
	_check("equal_work_matches_eos", chamber.work_before_release_J == well.work_before_release_J and chamber.final_state == well.final_state)
	_check("no_mana_stops_before_capture", exhaustion.well.release().get("reason") == "depleted"
		and exhaustion.well.release().get("mass_mg") == 0 and real_ice.content.lot.size() == 1)
	_check("disconnect_stops_before_physics", disconnected.well.release().get("reason") == "depleted"
		and disconnected.well.mana_spent_micro == 0 and disconnected.well.reactor.compression_work_J == 0.0)
	_check("release_idempotent", fixtures.s9_2.well.release("again") == fixtures.s9_2.outcome)
	print("GATE_S9_COMPRESSION %d/%d passed" % [passed, passed + failed])
	quit(0 if failed == 0 else 1)


func _check_release_edges() -> void:
	var host := FixtureWorld.new()
	host.position.x = 180.0
	root.add_child(host)
	var queue := ChannelReceipt.TickQueue.new()
	var crumbs := Reactor.new()
	var cold := Reactor.new()
	_check("binds_two_isolated_chambers", crumbs.attach(host.ledger, "crumbs", host.global_position, 1.3, 2.0, queue)
		and cold.attach(host.ledger, "cold", host.global_position + Vector3.RIGHT * 2.0, 1.3, 2.0, queue))
	var grit := _make_feed(host, "grit", Vector3.ZERO, "rock", false, 250_000)
	var stock := _make_feed(host, "cold_stock", Vector3.RIGHT * 2.0, "rock", false, 50_000_000)
	_check("absorbs_actual_subkilogram_and_cold_stock", crumbs.absorb(grit) and cold.absorb(stock))
	_check("cold_external_work_credited", cold.chamber_squeeze(160_000.0))
	var tiny := crumbs.release("test", host)
	var simple := cold.release("test", host)
	_check("subkilogram_bare_release_preserves_lot", tiny.phase == "bare_well" and tiny.body.mass == 0.25
		and host.ledger.world(tiny.product_id).content.lot.get("grit/lot", 0) == 250_000)
	var product := host.ledger.world(simple.product_id)
	_check("cold_product_under_900_K_and_exact_work_heat", simple.phase == "compacted_solid"
		and cold.state.temperature_K > 900.0 and product.components.thermal.temperature_K < 900.0
		and simple.heat_micro_J == 160_000_000_000 and cold.energy_audit().balance_error_micro_J == 0)


func _make_isolated_well(id: String, opening: int, x: float) -> Dictionary:
	var host := FixtureWorld.new()
	host.position.x = x
	root.add_child(host)
	var well := Well.new()
	host.add_child(well)
	var account := host.ledger.open_account(id, "mana", opening)
	_check(id + "/attach", well.attach(host, id, host.global_position, 2.0, 2.0, 0.0, account, ChannelReceipt.TickQueue.new()))
	return {"host": host, "well": well}


func _make_feed(host: FixtureWorld, id: String, at: Vector3, medium: String, unregistered: bool, mass_mg := 1_000_000) -> Ledger.WorldRecord:
	var body := RigidBody3D.new()
	body.mass = mass_mg / 1_000_000.0
	body.position = at
	body.gravity_scale = 0.0
	body.set_meta("world_id", id)
	body.add_to_group("world_body")
	host.add_child(body)
	var record := host.ledger.create_world(id, "fixture", body)
	if not unregistered:
		host.ledger.issue_lot(id, id + "/lot", medium, mass_mg)
	else:
		record = Ledger.WorldRecord.new()
		record.world_id = id
		record.engine_binding = body
	return record


func _check(label: String, condition: bool) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		push_error("FAILED [%s]" % label)


class FixtureWorld extends Node3D:
	var ledger := Ledger.new()
