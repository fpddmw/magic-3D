extends SceneTree
## Independent Jolt regression. The art lab builds and audits its own fixtures.
const Ledger = preload("res://world_law/world_ledger.gd")
const Support = preload("res://world_law/capabilities/contact_puncture_support.gd")
const Zone = preload("res://world_law/proxies/gravity_zone_proxy.gd")
const G := PhysicsScalesV04.G0_M_S2
const LIGHT_WIND_NS := 180.
const BEAM_KG := 4500.
const ZERO_G_TARIFF := 840_000


class Walker extends CharacterBody3D:
	func _physics_process(dt: float) -> void:
		velocity += get_gravity() * dt
		move_and_slide()


var _checks := {}
var _measured := {}
var _space: Node3D
var _book: Ledger
var _queue: ChannelReceipt.TickQueue


func _initialize() -> void:
	_run.call_deferred()


func _check(id: String, result: bool) -> void:
	_checks[id] = result
	if not result:
		printerr("S8 FAIL ", id)


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _fixture() -> void:
	if is_instance_valid(_space):
		_space.free()
	_space = Node3D.new()
	root.add_child(_space)
	_book = Ledger.new()
	_queue = ChannelReceipt.TickQueue.new()


func _box(body: PhysicsBody3D, point: Vector3, size: Vector3) -> void:
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	body.add_child(collider)
	body.position = point
	_space.add_child(body)


func _ground() -> void:
	_box(StaticBody3D.new(), Vector3.DOWN * .25, Vector3(40., .5, 24.))


func _body(id: String, point: Vector3, size: Vector3, kg: float, radius := 0.) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.mass = kg
	body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.linear_damp = 0.
	body.lock_rotation = true
	body.continuous_cd = true
	body.set_meta("world_id", id)
	_box(body, point, size)
	var record := _book.create_world(id, "found", body)
	if radius > 0.:
		record.components["contact_radius_m"] = radius
	return body


func _zone(id: String, center: Vector3, size: Vector3, delta_g: Vector3, micro: int) -> Zone:
	var account := _book.open_account(id + "/mana", "mana", micro)
	var zone := Zone.new()
	_space.add_child(zone)
	_check(id + "/attached", zone.attach(_book, id, center, size, delta_g, account, _queue))
	return zone


func _contact() -> void:
	_fixture()
	_ground()
	var support := Support.new()
	support.position.y = 2.
	_space.add_child(support)
	_book.create_world("screen", "found")
	_check("s8_1/configured", support.configure(_book, "screen", Vector3(4., .15, 2.), 2200., 48_000., _queue))
	var slab_size := Vector3(.9, .2, PI * .45 * .45 / .9)
	var slab := _body("slab", Vector3(-1., 2.55, 0.), slab_size, 120.)
	await _ticks(60)
	var at_rest := slab.position.y
	var supported := _queue.drain().filter(func(r):
		return (r.capability == "mechanical_support" and r.receivers == ["slab"]
			and r.changes.get("supported", false)))
	await _ticks(180)
	_check("s8_1/slab_held_3s", at_rest > 2.08 and absf(slab.position.y - at_rest) < .006
		and slab.sleeping and is_equal_approx(support.load_ratio, 1176. / 2200.))
	_check("s8_1/one_normal_receipt_with_box_radius", supported.size() == 1
		and absf(supported[0].facts.contact_radius_m - .45) < .001
		and absf(supported[0].facts.pressure_Pa - 1848.56) < 1.)
	var core := _body("core", Vector3(1., 2.55, 0.), Vector3.ONE * .15, 120., .075)
	await _ticks(100)
	var local_receipts := _queue.drain().filter(func(r): return r.capability == "structural_puncture")
	_check("s8_1/one_puncture_receipt", local_receipts.size() == 1 and local_receipts[0].receivers == ["core"]
		and local_receipts[0].changes.punctured and absf(local_receipts[0].facts.pressure_Pa - 66_547.99) < 2.
		and local_receipts[0].facts.load_ratio < 1. and local_receipts[0].facts.max_pressure_ratio > 1.)
	_check("s8_1/only_core_fell", core.position.y < .09 and absf(slab.position.y - at_rest) < .006
		and not support.collapsed and support.punctured_ids == ["core"]
		and support.punctured_ids.is_read_only() and support.surface.get_collision_exceptions() == [core])
	_measured["s8_1"] = {"slab_y_m": slab.position.y, "core_y_m": core.position.y,
		"slab_pressure_Pa": supported[0].facts.pressure_Pa if not supported.is_empty() else 0.,
		"core_pressure_Pa": local_receipts[0].facts.pressure_Pa if not local_receipts.is_empty() else 0.}
	var other := _body("second_slab", Vector3(.4, 2.6, .4), slab_size, 120.)
	await _ticks(90)
	var collapse := _queue.drain().filter(func(r): return r.changes.get("support_collapsed", false))
	_check("s8_1/overload_releases_both_slabs", support.collapsed and support.surface.collision_layer == 0
		and slab.position.y < .12 and other.position.y < .12 and is_equal_approx(support.load_ratio, 2352. / 2200.))
	_check("s8_1/one_overload_receipt", collapse.size() == 1 and collapse[0].receivers.size() == 2
		and "slab" in collapse[0].receivers and "second_slab" in collapse[0].receivers)


func _weightlessness() -> void:
	_fixture()
	var center := Vector3(0., 4., 0.)
	var size := Vector3(2.8, 1., 2. / 2.8)
	var empty := _zone("empty", center + Vector3.FORWARD * 4., size, Vector3.UP * G, 50_000_000)
	var loaded := _zone("loaded", center, size, Vector3.UP * G, 50_000_000)
	var pebble := _body("pebble", Vector3(.35, 4.2, .17), Vector3.ONE * .07, .2)
	var core := _body("dense", Vector3(-.35, 3.8, -.17), Vector3.ONE * .15, 120.)
	var beam := _body("beam", Vector3(-1.08, 4., 0.), Vector3(.34, .24, .23), BEAM_KG)
	beam.sleeping = true
	await _ticks(60)
	var balance_loaded := _book.account("loaded/mana").available_micro
	var balance_empty := _book.account("empty/mana").available_micro
	_check("s8_2/zero_g_equal_cost_empty_and_loaded", loaded.funded_steps == 60
		and balance_loaded == balance_empty and balance_loaded == 50_000_000 - ZERO_G_TARIFF)
	_check("s8_2/three_masses_held_without_contact", absf(pebble.position.y - 4.2) < .005
		and absf(core.position.y - 3.8) < .005 and absf(beam.position.y - 4.) < .005
		and not beam.sleeping)
	var start := beam.position
	beam.apply_central_impulse(Vector3.RIGHT * LIGHT_WIND_NS)
	await _ticks(3240)
	_check("s8_2/native_impulse_crosses_over_2m", beam.position.x - start.x > 2.
		and absf(beam.position.y - start.y) < .02 and absf(beam.linear_velocity.x - .04) < .0001)
	_check("s8_2/long_run_equal_debit", loaded.funded_steps == 3300 and empty.spent_micro == loaded.spent_micro
		and loaded.spent_micro == ZERO_G_TARIFF * 55)
	_measured["s8_2"] = {"one_second_micro": 50_000_000 - balance_loaded,
		"beam_travel_m": beam.position.x - start.x, "beam_speed_m_s": beam.linear_velocity.x}


func _upkeep() -> void:
	_fixture()
	_ground()
	var small := _zone("small", Vector3(-4., 2.5, 0.), Vector3(2., 1., 1.), Vector3.UP * G, ZERO_G_TARIFF)
	var large := _zone("large", Vector3(4., 2.5, 0.), Vector3(2., 2., 2.), Vector3.UP * G, 4 * ZERO_G_TARIFF)
	var a := _body("small_beam", Vector3(-4., 2.5, 0.), Vector3(.6, .25, .3), BEAM_KG)
	var b := _body("large_beam", Vector3(4., 2.5, 0.), Vector3(.6, .25, .3), BEAM_KG)
	await _ticks(60)
	_check("s8_3/exact_fourfold_account_debit", large.funded_steps == 60 and small.funded_steps == 60
		and large.spent_micro == 4 * small.spent_micro and small.spent_micro == ZERO_G_TARIFF
		and _book.account("small/mana").available_micro == 0 and _book.account("large/mana").available_micro == 0
		and absf(a.position.y - 2.5) < .005 and absf(b.position.y - 2.5) < .005)
	await _ticks(1)
	var first_unpaid_speed := b.linear_velocity.y
	var ended := _queue.drain().filter(func(r): return r.changes.get("field_ended", false))
	_check("s8_3/first_unpaid_step_falls", not small.active and not large.active
		and absf(a.linear_velocity.y + G / 60.) < .005 and absf(first_unpaid_speed + G / 60.) < .005)
	_check("s8_3/one_end_receipt_per_zone", ended.size() == 2 and ended.all(func(r):
		return (r.capability == "gravity_counteract" and r.facts.reason == "mana_exhausted"
			and r.facts.funded_steps == 60 and r.account_refs == [r.source + "/mana"])))
	await _ticks(65)
	_check("s8_3/beams_reach_floor", a.position.y < .14 and b.position.y < .14)
	_measured["s8_3"] = {"small_spent_micro": small.spent_micro, "large_spent_micro": large.spent_micro,
		"first_unpaid_vy_m_s": first_unpaid_speed, "floor_y_m": b.position.y}


func _supergravity() -> void:
	_fixture()
	_ground()
	var zone := _zone("crush", Vector3(1.4, 2., 2.), Vector3(6., 4., 2.), Vector3.DOWN * (3. * G), 400_000_000)
	var control := _body("control_shot", Vector3(-2., 2.5, -2.), Vector3.ONE * .2, 4.)
	var pressed := _body("pressed_shot", Vector3(-2., 2.5, 2.), Vector3.ONE * .2, 4.)
	var float_a := _body("control_float", Vector3(0., 2.3, -2.5), Vector3.ONE * .24, 12.)
	var float_b := _body("pressed_float", Vector3(0., 2.3, 2.5), Vector3.ONE * .24, 12.)
	float_a.constant_force = Vector3.UP * float_a.mass * G
	float_b.constant_force = Vector3.UP * float_b.mass * G
	for shot in [control, pressed]:
		shot.apply_central_impulse(Vector3.RIGHT * shot.mass * 7.)
	var control_x := INF
	var pressed_x := INF
	var entered_from_outside := true
	for i in 65:
		await physics_frame
		if i < 2:
			entered_from_outside = entered_from_outside and absf(control.position.y - pressed.position.y) < .005
		if control.position.y < .115 and is_inf(control_x):
			control_x = control.position.x
		if pressed.position.y < .115 and is_inf(pressed_x):
			pressed_x = pressed.position.x
	_check("s8_4/entry_shortens_flight", entered_from_outside and is_finite(pressed_x) and is_finite(control_x)
		and (pressed_x + 2.) < (control_x + 2.) * .72)
	_check("s8_4/limited_hover_crushed", absf(float_a.position.y - 2.3) < .01 and float_b.position.y < .135)
	_check("s8_4/stronger_delta_tariff", zone.mana_rate_micro_s == PhysicsScalesV04.gravity_mana_rate_micro_s(48., zone.delta_g_vec.length())
		and zone.mana_rate_micro_s > 5 * 48 * 420_000)
	_measured["s8_4"] = {"control_range_m": control_x + 2., "pressed_range_m": pressed_x + 2.,
		"control_hover_y_m": float_a.position.y, "pressed_hover_y_m": float_b.position.y}


func _reverse_and_overlap() -> void:
	_fixture()
	var center := Vector3(0., 5., 0.)
	var main := _zone("reverse", center, Vector3(3., 4., 2.), Vector3.UP * (2. * G), 90_000_000)
	var overlap := _zone("overlap", center, Vector3(3., 4., 2.), Vector3.UP * (2. * G), 90_000_000)
	var body := _body("reverse_rock", center + Vector3.RIGHT, Vector3.ONE * .2, 80.)
	var extra := CollisionShape3D.new()
	extra.shape = BoxShape3D.new()
	extra.shape.size = Vector3.ONE * .15
	extra.position.z = .13
	body.add_child(extra)
	var walker := Walker.new()
	_box(walker, center - Vector3.RIGHT, Vector3.ONE * .22)
	# Jolt supplies the character's native gravity after its initial sync step.
	await _ticks(1)
	var rigid_start := body.linear_velocity.y
	var character_start := walker.velocity.y
	await _ticks(12)
	var rigid_lift := body.linear_velocity.y
	var character_lift := walker.velocity.y
	_check("reverse/one_settlement_rigid_and_character", absf(rigid_lift - rigid_start - 12. * G / 60.) < .006
		and absf(character_lift - character_start - 12. * G / 60.) < .006)
	main.release()
	main.release()
	overlap.release()
	var reverse_spent := main.spent_micro
	await _ticks(6)
	_check("reverse/explicit_release_stops_force_and_debit", main.spent_micro == reverse_spent
		and absf(body.linear_velocity.y - rigid_lift + 6. * G / 60.) < .006
		and absf(walker.velocity.y - character_lift + 6. * G / 60.) < .006)
	var ended := _queue.drain()
	_check("reverse/release_is_idempotent", ended.size() == 2 and ended.all(func(r): return r.facts.reason == "released"))
	_measured["reverse"] = {"lift_rigid_vy": rigid_lift, "lift_character_vy": character_lift,
		"released_rigid_vy": body.linear_velocity.y, "released_character_vy": walker.velocity.y}


func _run() -> void:
	await _contact()
	await _weightlessness()
	await _upkeep()
	await _supergravity()
	await _reverse_and_overlap()
	_space.free()
	var failed := _checks.keys().filter(func(id): return not _checks[id])
	print("S8_DUAL_SUPPORT ", JSON.stringify({"passed": _checks.size() - failed.size(),
		"total": _checks.size(), "failed": failed, "measured": _measured}))
	quit(0 if failed.is_empty() else 1)
