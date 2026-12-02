extends SceneTree

const BenchScene = preload("bench.tscn")
const Scenario = preload("scenario.gd")
const DETACHABLE_PATH := "res://world_law/proxies/detachable_piece_proxy.gd"
const SUPPORT_PATH := "res://world_law/capabilities/contact_puncture_support.gd"
const Ledger = preload("res://world_law/world_ledger.gd")
const Reactor = preload("res://world_law/capabilities/compression_reactor.gd")
const Well = preload("res://world_law/proxies/anomaly_well_proxy.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var labs := {}
	for take in Scenario.TAKES:
		var lab = BenchScene.instantiate()
		lab.take = take
		lab.position.x = labs.size() * 80.0
		if take == "s9_3_chamber":
			lab.compression_reference = labs.s9_3_well.scenario
		root.add_child(lab)
		labs[take] = lab
	var links := _setup_cross_lane_checks()
	# Process-frame synchronization keeps the view and physics sampled at 60 Hz.
	var quench_view_observations := 0
	var quench_view_violations := 0
	var firing_view_observations := 0
	for _tick in Scenario.RELEASE_TICKS.values().max() + 60:
		await process_frame
		var chain = labs.s9_4
		if chain.scenario.done or not chain.scenario.reactor:
			continue
		var state: Dictionary = chain.scenario.reactor.state
		if state.phase_index in [2, 3] and chain.core_light.light_energy > 0.0 and chain.core_visual.visible:
			firing_view_observations += 1
		if state.phase_index == 4:
			quench_view_observations += 1
			var mat := chain.core_visual.material_override as StandardMaterial3D
			if chain.core_light.light_energy != 0.0 or mat.emission_energy_multiplier != 0.0 or mat.albedo_color != Color.BLACK \
					or chain.core_visual.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				quench_view_violations += 1
	var zero_heat_emission: bool = labs.s9_1.scenario.emission_at_release_micro_J == 0
	var chamber = labs.s9_3_chamber
	var well = labs.s9_3_well
	var study_checks := {
		"same_input_and_eos_for_both_compression_modes": chamber.scenario.work_before_release_J == well.scenario.work_before_release_J
			and chamber.scenario.final_state == well.scenario.final_state,
		"active_view_removed_heat_and_light_at_horizon": quench_view_observations >= 90 and quench_view_violations == 0,
		"furnace_illuminated_geometry": firing_view_observations > 120,
		"empty_view_never_posted_heat": zero_heat_emission,
		"closed_chamber_rig_visible": chamber.get("_chamber_rig").visible and not well.get("_chamber_rig").visible,
	}
	var cross_lane := _audit_cross_lane_checks(links)
	for key in cross_lane.checks:
		_check("cross_lane/" + key, cross_lane.checks[key])
	var result := {"cross_lane": cross_lane, "engine": Engine.get_version_info().string, "physics_hz": Engine.physics_ticks_per_second,
		"study_checks": study_checks, "view_horizon_samples": quench_view_observations,
		"view_horizon_violations": quench_view_violations, "view_firing_samples": firing_view_observations, "scenarios": {}}
	for take in labs:
		var fixture: Scenario = labs[take].scenario
		var report := fixture.report()
		result.scenarios[take] = report
		_check(take + "/3d_scene", labs[take].camera.is_inside_tree() and fixture.tick >= Scenario.RELEASE_TICKS[take])
		for key in report.checks:
			_check(take + "/" + key, report.checks[key])
	for key in study_checks:
		_check("lab/" + key, study_checks[key])
	result.passed = passed
	result.total = passed + failed
	var args := OS.get_cmdline_user_args()
	var path: String = args[0] if not args.is_empty() else ".local/wa_s9/s9_audit.json"
	if path.is_relative_path():
		path = OS.get_environment("PWD").path_join(path)
	var error := DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE) if error == OK else null
	if not file:
		push_error("Could not write WA S9 audit: " + path)
		quit(1)
		return
	file.store_string(JSON.stringify(result, "\t") + "\n")
	file.close()
	print("GATE_WA_S9 %d/%d passed  %s" % [passed, passed + failed, path])
	quit(0 if failed == 0 else 1)


## These use the public S7 and S8 providers at their actual Jolt entry points.
func _setup_cross_lane_checks() -> Dictionary:
	if not ResourceLoader.exists(DETACHABLE_PATH) or not ResourceLoader.exists(SUPPORT_PATH):
		return {}
	var world := LinkWorld.new()
	world.position.x = 600.0
	root.add_child(world)
	var piece = load(DETACHABLE_PATH).new()
	piece.position = Vector3(2.0, 0.42, 0.0)
	world.add_child(piece)
	var ok: bool = piece.configure(world.ledger, world.queue, "linked_mortar", "mortared_stone",
		Vector3(0.34, 0.26, 0.34), 25_000_000)
	var well := Well.new()
	world.add_child(well)
	var mana := world.ledger.open_account("linked_mana", "mana", 35_000_000_000)
	ok = well.attach(world, "linked_well", world.to_global(Vector3(0, 0.42, 0)), 6.5, 3.8,
		0.16, mana, world.queue, [piece.record]) and ok
	_link_feed(world, "linked_seed", Vector3(0.2, 0.42, 0), 65)
	var shield = load(SUPPORT_PATH).new()
	shield.position = Vector3(10.0, 2.0, 0.0)
	world.add_child(shield)
	world.ledger.create_world("s8_shield", "cross_lane_test")
	ok = shield.configure(world.ledger, "s8_shield", Vector3(4.0, 0.15, 2.0), 2200.0, 48_000.0, world.queue) and ok
	var reactor := Reactor.new()
	var drop := Vector3(10.0, 2.55, 0.0)
	ok = reactor.attach(world.ledger, "linked_chamber", world.to_global(drop), 6.5, 3.8, world.queue) and ok
	ok = reactor.absorb(_link_feed(world, "linked_dense_stock", drop, 120)) and ok
	ok = reactor.chamber_squeeze(240_000.0) and ok
	var output := reactor.release("s8_cross_lane", world)
	return {"setup": ok, "world": world, "shield": shield, "output": output}


func _link_feed(world: LinkWorld, id: String, at: Vector3, kg: int) -> Ledger.WorldRecord:
	var body := RigidBody3D.new()
	body.mass = kg
	body.position = at
	body.gravity_scale = 0.0
	body.set_meta("world_id", id)
	body.add_to_group("world_body")
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3.ONE * 0.3
	body.add_child(shape)
	world.add_child(body)
	var record := world.ledger.create_world(id, "cross_lane_test", body)
	world.ledger.issue_lot(id, id + "/lot", "rock", kg * 1_000_000)
	return record


func _audit_cross_lane_checks(links: Dictionary) -> Dictionary:
	if links.is_empty():
		return {"available": false, "checks": {}}
	var world: LinkWorld = links.world
	var detached: Array[ChannelReceipt] = []
	var pierced: Array[ChannelReceipt] = []
	for receipt in world.queue.drain():
		if receipt.capability == "structural_detachment":
			detached.append(receipt)
		if receipt.capability == "structural_puncture":
			pierced.append(receipt)
	var balances := world.ledger.lot_balances()
	var lot: Dictionary = balances.get("linked_mortar/lot", {})
	var captured_mg: int = lot.get("holders_mg", {}).get("linked_well/core", 0)
	return {"available": true, "checks": {"setup": links.setup,
		"s7_standard_tidal_detachment_and_capture": detached.size() == 1 and captured_mg == 25_000_000
			and lot.get("balance_mg", 0) == lot.get("issued_mg", -1),
		"s8_degenerate_residue_punctures_shield": links.output.get("phase") == "degenerate_core"
			and pierced.size() == 1 and pierced[0].receivers == [links.output.product_id]
			and pierced[0].facts.contact_radius_m == 0.075 and pierced[0].facts.pressure_Pa > 48_000
			and not links.shield.collapsed},
		"s7_captured_mg": captured_mg, "s7_detach_receipts": detached.size(),
		"s8_puncture_receipts": pierced.size(), "s8_pressure_Pa": pierced[0].facts.pressure_Pa if not pierced.is_empty() else 0.0}


class LinkWorld extends Node3D:
	var ledger := Ledger.new()
	var queue := ChannelReceipt.TickQueue.new()


func _check(label: String, condition: bool) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		push_error("FAILED [%s]" % label)
