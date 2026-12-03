extends SceneTree
## Headless Jolt checks for Filter -> Act -> native contact and opt-in custody.
const Ledger = preload("res://world_law/world_ledger.gd")
const Pure = preload("res://world_law/proxies/pure_gravity_well_proxy.gd")
const Well = preload("res://world_law/proxies/anomaly_well_proxy.gd")
const Zone = preload("res://world_law/proxies/gravity_zone_proxy.gd")
const Scales = preload("res://world_law/physics_scales_v0_4.gd")
const MG := 1_000_000
const FEED := {
	24: [3, Vector3(2.5, 0, -0.6)],
	95: [12, Vector3(-2.5, 0, 0.6)],
	180: [50, Vector3(2.4, 0, 0.72)],
	285: [100, Vector3(-2.8, 0, -0.5)],
	345: [85, Vector3(2.7, 0, -0.8)],
}
const PHASES := ["bare_well", "compacted_solid", "molten_reactor", "degenerate_core", "horizon_collapsed"]

var _checks := {}
var _metrics := {}


class Fixture extends Node3D:
	var ledger := Ledger.new()
	var queue := ChannelReceipt.TickQueue.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _test_pure_and_hover()
	await _test_collateral()
	await _test_compression()
	var passed := _checks.values().count(true)
	print("GRAVITY_SELECTOR_METRICS ", JSON.stringify(_metrics))
	print("GATE_GRAVITY_SELECTOR %d/%d passed" % [passed, _checks.size()])
	quit(0 if passed == _checks.size() else 1)


func _test_pure_and_hover() -> void:
	var world := _fixture(Vector3(0, 10, 0))
	var well := Well.new()
	world.add_child(well)
	var mana := world.ledger.open_account("pull/mana", "mana", 8_000_000_000)
	var before := mana.available_micro
	_check("unknown_selector_fails_before_binding_or_debit",
		not well.attach_gravity(world, "bad", world.global_position, 3.1, 4.0, 0.0, mana, world.queue, {"medum": "rock"})
		and not world.ledger.world("bad") and mana.available_micro == before)
	var rock := _rock(world, "rock", "rock", 45, Vector3(-2.7, 0, 0), Vector3.ONE * 0.4)
	var tagged_lot := _rock(world, "lot_rock", "rock", 18, Vector3(0, 0, -2.7), Vector3.ONE * 0.4)
	world.ledger.world("lot_rock").components.erase("medium_profile")
	var untagged := _rock(world, "untagged", "rock", 12, Vector3(0, 0, 2.7), Vector3.ONE * 0.4)
	var metal := _rock(world, "metal", "metal", 45, Vector3(2.8, 0, 0), Vector3.ONE * 0.4)
	var wood := _rock(world, "wood", "wood", 8, Vector3(1.9, 0, -2.1), Vector3.ONE * 0.4)
	var actor := CharacterBody3D.new()
	_shape_body(world, actor, "actor", Vector3(1.1, 0, 2.3), Vector3.ONE * 0.4)
	actor.collision_mask = 0
	world.ledger.world("actor").components.medium_profile = "rock"
	for id in ["rock", "lot_rock", "metal", "wood", "actor"]:
		world.ledger.world(id).components.tags = ["selectable"]
	for body in [rock, tagged_lot, untagged, metal, wood, actor]:
		body.add_to_group("loose")
	var media := ["rock"]
	var selector := {"medium_profile": media, "tags": ["selectable", "loose"]}
	_check("pure_attached_on_anomaly_proxy",
		well.attach_gravity(world, "pull", world.global_position, 3.1, 4.0, 0.0, mana, world.queue, selector))
	media.append("metal")

	var hover_world := _fixture(Vector3(30, 10, 0))
	var hover_rock := _rock(hover_world, "hover_rock", "rock", 25, Vector3(-1, 0, 0), Vector3.ONE * 0.4)
	var falling_metal := _rock(hover_world, "falling_metal", "metal", 25, Vector3(1, 0, 0), Vector3.ONE * 0.4)
	var zone := Zone.new()
	hover_world.add_child(zone)
	var hover_mana := hover_world.ledger.open_account("hover/mana", "mana", 4_000_000_000)

	var original := {}
	for body in [rock, tagged_lot, untagged, metal, wood, actor]:
		original[ChannelReceipt.body_id(body)] = body.position
	# Let Jolt register both colliders before starting their gravity trial.
	await _ticks(2)
	hover_rock.gravity_scale = 1
	falling_metal.gravity_scale = 1
	_check("filtered_hover_attached", zone.attach(hover_world.ledger, "hover", hover_world.global_position,
		Vector3(6, 10, 6), Vector3.UP * Scales.G0_M_S2, hover_mana, hover_world.queue, {"medium_profile": "rock"}))
	await _ticks(32)
	var travel := rock.position.distance_to(original.rock)
	var provenance_travel := tagged_lot.position.distance_to(original.lot_rock)
	_check("rock_and_lot_classified_rock_move_toward_center",
		travel > 0.30 and provenance_travel > 0.30 and rock.position.length() < original.rock.length()
		and tagged_lot.position.length() < original.lot_rock.length())
	_check("excluded_metal_wood_actor_and_missing_tag_at_rest",
		metal.position == original.metal and metal.linear_velocity == Vector3.ZERO
		and wood.position == original.wood and wood.linear_velocity == Vector3.ZERO
		and untagged.position == original.untagged and untagged.linear_velocity == Vector3.ZERO
		and actor.position == original.actor and actor.velocity == Vector3.ZERO)
	_check("pure_never_creates_reactor_cascade_or_core_record",
		not well.reactor and not well.cascade and well.comminution_readout.is_empty()
		and not world.ledger.world("pull/core") and not world.ledger.world("pull/core/product"))
	_check("pure_preserves_rock_body_and_original_lot",
		rock.mass == 45.0 and world.ledger.world("rock").engine_binding == rock
		and world.ledger.world("rock").content.lot == {"rock/lot": 45 * MG}
		and _mass_error(world.ledger) == 0)
	_check("selected_rock_hovers_and_excluded_metal_falls",
		absf(hover_rock.position.y) < 0.035 and absf(hover_rock.linear_velocity.y) < 0.035
		and falling_metal.position.y < -0.8 and falling_metal.linear_velocity.y < -3.0
		and not hover_world.ledger.world("hover/core"))
	var release := well.release("test_end")
	_check("pure_mana_and_release_receipt", release.get("reason") == "test_end" and not well.active
		and 0 < well.mana_spent_micro and mana.available_micro == before - well.mana_spent_micro
		and world.queue.drain().any(func(r: ChannelReceipt) -> bool:
			return (r.capability == "gravity_attraction" and r.changes.get("field_ended", false)
				and r.account_refs == ["pull/mana"])))
	_metrics.pure = {"rock_travel_m": travel, "lot_rock_travel_m": provenance_travel,
		"hover_rock_y_m": hover_rock.position.y, "excluded_metal_y_m": falling_metal.position.y}
	world.queue_free()
	hover_world.queue_free()


func _test_collateral() -> void:
	var world := _fixture(Vector3(60, 10, 0))
	var pull := Pure.new()
	world.add_child(pull)
	var rock := _rock(world, "driver", "rock", 25, Vector3(-2.6, 0, 0), Vector3.ONE * 0.42)
	var metal := _rock(world, "contact_metal", "metal", 10, Vector3(-1.15, 0, 0), Vector3.ONE * 0.42)
	rock.collision_mask = 1
	metal.collision_mask = 1
	rock.contact_monitor = true
	rock.max_contacts_reported = 4
	var contacts: Array[Node] = []
	rock.body_entered.connect(func(body: Node) -> void: contacts.append(body))
	var mana := world.ledger.open_account("contact/mana", "mana", 8_000_000_000)
	_check("standalone_pure_proxy_attached", pull.attach_gravity(world, "contact_pull", world.global_position, 4.0, 4.0,
		0.0, mana, world.queue, {"medium_profile": "rock"}))
	await _ticks(12)
	_check("excluded_body_unchanged_before_native_contact", metal.linear_velocity == Vector3.ZERO and contacts.is_empty())
	await _ticks(35)
	_check("native_collision_can_move_excluded_metal", metal in contacts and metal.position.x > -0.9)
	_metrics.collateral = {"metal_travel_m": metal.position.x + 1.15, "observed_contact": metal in contacts}
	world.queue_free()


func _test_compression() -> void:
	var world := _fixture(Vector3(90, 10, 0))
	var well := Well.new()
	world.add_child(well)
	var mana := world.ledger.open_account("forge/mana", "mana", 35_000_000_000)
	_check("explicit_compression_attached_with_selector", well.attach_compression(world, "forge", world.global_position,
		6.5, 3.8, 0.22, mana, world.queue, [], [], {"medium_profile": "rock"}))
	if not well.reactor:
		return
	var ice := _rock(world, "excluded_ice", "ice", 9, Vector3(0, 0, 0.8), Vector3.ONE * 0.20)
	ice.add_to_group("world_body")
	var phase_log: Array[String] = []
	var peak_mass_error_mg := 0
	var horizon_steps := 0
	var quench_ok := true
	for tick in 690:
		if FEED.has(tick):
			var wave: Array = FEED[tick]
			var kg: int = wave[0]
			var size := pow(kg / 2600.0, 1.0 / 3.0)
			var stone := _rock(world, "wave_%d" % tick, "rock", kg, wave[1], Vector3(size * 1.2, size, size * 0.9))
			stone.collision_mask = 1
			stone.add_to_group("world_body")
		await physics_frame
		for receipt in world.queue.drain():
			if receipt.capability == "compression_phase":
				phase_log.append(String(receipt.changes.phase))
		peak_mass_error_mg = maxi(peak_mass_error_mg, _mass_error(world.ledger))
		var report := well.state
		if report.phase_index == 4:
			horizon_steps += 1
			quench_ok = quench_ok and report.radiative_power_W == 0.0 and well.reactor.light_power_W == 0.0
	var captured := well.ingested_mass_mg
	var result := well.release("test_end")
	peak_mass_error_mg = maxi(peak_mass_error_mg, _mass_error(world.ledger))
	_check("every_compression_phase_in_order", phase_log == PHASES)
	_check("core_quenches_at_horizon", horizon_steps >= 90 and quench_ok)
	_check("all_250kg_conserved",
		captured == 250 * MG and result.get("mass_mg") == captured and peak_mass_error_mg == 0)
	_check("explicit_selector_excludes_reactor_compatible_ice",
		is_instance_valid(ice) and ice.position == Vector3(0, 0, 0.8) and ice.linear_velocity == Vector3.ZERO
		and world.ledger.world("excluded_ice").content.lot == {"excluded_ice/lot": 9 * MG})
	_metrics.compression = {"phase_log": phase_log, "captured_mg": captured,
		"peak_mass_error_mg": peak_mass_error_mg, "horizon_zero_radiation_steps": horizon_steps}
	world.queue_free()


func _fixture(at: Vector3) -> Fixture:
	var world := Fixture.new()
	world.position = at
	root.add_child(world)
	return world


func _rock(world: Fixture, id: String, medium: String, kg: int, at: Vector3, size: Vector3) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.mass = kg
	body.gravity_scale = 0
	body.collision_mask = 0
	body.continuous_cd = true
	_shape_body(world, body, id, at, size)
	var record := world.ledger.world(id)
	record.components.medium_profile = medium
	world.ledger.issue_lot(id, id + "/lot", medium, kg * MG)
	return body


func _shape_body(world: Fixture, body: PhysicsBody3D, id: String, at: Vector3, size: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	body.position = at
	body.set_meta("world_id", id)
	world.add_child(body)
	world.ledger.create_world(id, "jolt_fixture", body)


func _mass_error(book: Ledger) -> int:
	var error := 0
	for balance: Dictionary in book.lot_balances().values():
		error = maxi(error, absi(balance.issued_mg - balance.balance_mg))
	return error


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _check(label: String, ok: bool) -> void:
	_checks[label] = ok
	if not ok:
		push_error("Gravity selector failed: " + label)
