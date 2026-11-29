extends SceneTree
## godot --headless --path game --fixed-fps 60 --script res://world_law/tests/batch2_support.gd
const World = preload("res://world_law/hall_world.gd")
const Ledger = preload("res://world_law/world_ledger.gd")
const Grant = preload("res://world_law/capabilities/arcane_grant.gd")
const Support = preload("res://world_law/capabilities/mechanical_support.gd")
const Constraint = preload("res://world_law/proxies/constraint_proxy.gd")
const Field = preload("res://world_law/proxies/field_proxy.gd")
const Player = preload("res://runtime/player.gd")

class Arena extends Node3D:
	var world := World.new()
	var player: CharacterBody3D
	var yaw := 0.

	func mobility() -> float:
		return 1.

var arena := Arena.new()
var book: Ledger
var queue := ChannelReceipt.TickQueue.new()
var checks := {}


func _initialize() -> void:
	run.call_deferred()


func check(label: String, ok: bool) -> void:
	checks[label] = ok
	if not ok:
		printerr("B2-L1 FAIL ", label)


func ticks(count: int) -> void:
	for i in count:
		await physics_frame


func player_at(id: String, point: Vector3) -> Player:
	var actor := Player.new()
	actor.arena = arena
	actor.set_meta("world_id", id)
	actor.position = point
	arena.add_child(actor)
	book.create_world(id, "world", actor)
	return actor


func stone(id: String, point: Vector3, kg: float) -> RigidBody3D:
	var body := RigidBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3.ONE * .5
	shape.shape = box
	body.add_child(shape)
	body.position = point
	body.mass = kg
	body.set_meta("world_id", id)
	arena.add_child(body)
	book.create_world(id, "found", body).natural_capabilities = ["rigid_contact"]
	book.issue_lot(id, id + "/lot", "rock", roundi(kg * 1000000.))
	return body


func grant(id: String, holder: String, ability: String, limit: float,
		subject := "", source := "caster") -> Grant:
	var link := Grant.new()
	arena.add_child(link)
	var account := book.open_account(id + "/reserve", "support_capacity", roundi(limit * 1000000.))
	check(id + "/granted", link.grant_capability(book, id, source, holder, ability, limit, account, 0, queue, subject))
	return link


func patch(holder: String, height: float, limit: float, mobile: bool, link: Grant = null) -> Support:
	var support := Support.new()
	support.position.y = height
	arena.add_child(support)
	check(holder + "/patch", support.attach(book, holder, Vector3(8., .2, 4.), limit, mobile, queue, link))
	return support


func test_water_walk() -> void:
	var water := book.create_world("pool", "found")
	book.issue_lot("pool", "spring_water", "water", 9000000)
	var caster := player_at("walker", Vector3(0, 4.3, 0))
	var stranger := player_at("stranger", Vector3(-2, 4.3, 0))
	var link := grant("walk", "pool", "mechanical_support", 100., "walker", "walker")
	var support := patch("pool", 4., 100., false, link)
	var second := Support.new()
	arena.add_child(second)
	check("one_surface_per_paid_capacity", not second.attach(book, "pool", Vector3.ONE, 100., false, queue, link)
		and not second.surface and link.is_active())
	second.free()
	var rock := stone("outsider", Vector3(2, 4.5, 0), 1.)
	rock.collision_mask = 0xffffffff
	check("dry_visual_state", support.load_ratio == 0. and support.contact_sites().is_empty())
	await ticks(28)
	check("support_only_transmits_light", is_equal_approx(arena.world.sight_transmission(
		Vector3(3, 6, 0), Vector3(3, 2, 0)), 1.))
	check("private_native_floor", caster.is_on_floor() and absf(caster.position.y - 4.) < .02
		and stranger.position.y < 3.7 and rock.position.y < 3.8)
	var start := caster.position
	Input.action_press("move_right")
	await ticks(16)
	Input.action_release("move_right")
	var sites := support.contact_sites()
	check("walk_and_local_weight", caster.is_on_floor() and caster.position.x > start.x + .32
		and absf(support.load_ratio - caster.mass * 9.8 / 100.) < .01 and sites.size() == 1)
	check("read_only_footprint", sites.is_read_only() and sites.size() == 1 and sites[0].is_read_only()
		and sites[0].receiver == "walker" and absf(sites[0].contact_point.y - 4.) < .03
		and absf(sites[0].local_position.y) < .03 and sites[0].normal.y > .99)
	check("sever_immediately_unloads", link.sever_relation() and not link.sever_relation()
		and support.surface.collision_layer == 0 and support.contact_sites().is_empty()
		and support.load_ratio == 0. and water.grants.is_empty() and not book.relation("walk"))
	await ticks(16)
	check("caster_falls_into_water", not caster.is_on_floor() and caster.velocity.y < -2.
		and caster.position.y < 3.8 and water.content.lot == {"spring_water": 9000000})
	var receipts := queue.drain()
	check("one_sever_receipt", receipts.filter(func(r): return (r.channel == "arcane"
		and r.changes.get("grant_revoked", false) and r.account_refs == ["walk/reserve"])).size() == 1)
	for node in [caster, stranger, rock, support, link]:
		node.free()


func test_ice_and_supply() -> void:
	var ice := book.create_world("ice_bridge", "phase_change")
	book.issue_lot(ice.world_id, "frozen_water", "ice", 5000000)
	ice.natural_capabilities = ["rigid_contact", "mechanical_support"]
	var support := patch(ice.world_id, 2., 150., false)
	ice.engine_binding = support.surface
	var actor := player_at("traveller", Vector3(0, 2.2, 0))
	var link := Grant.new()
	arena.add_child(link)
	var mana := book.open_account("caster/mana", "mana", 40)
	check("metered_supply", link.grant_capability(book, "reinforcement", "caster", ice.world_id,
		"mechanical_support", 30., mana, 60, queue))
	await ticks(20)
	check("mana_debited", mana.available_micro > 0 and mana.available_micro < 40 and actor.is_on_floor())
	check("suppress_only_external", link.suppress_relation() and not link.is_active() and ice.grants.is_empty()
		and book.relation("reinforcement").suppressed and "mechanical_support" in ice.natural_capabilities)
	var balance := mana.available_micro
	await ticks(12)
	check("natural_ice_supports_without_upkeep", actor.is_on_floor() and support.load_ratio > .4
		and mana.available_micro == balance and link.suppress_relation(false) and link.is_active())
	await ticks(45)
	check("exhausted_grant_keeps_ice", mana.available_micro == 0 and not book.relation("reinforcement")
		and ice.grants.is_empty() and ice.engine_binding == support.surface and actor.is_on_floor()
		and ice.content.lot == {"frozen_water": 5000000} and ice.natural_capabilities == ["rigid_contact", "mechanical_support"])
	var stored := grant("second_ice_grant", ice.world_id, "mechanical_support", 40.)
	check("explicit_sever_keeps_native_floor", stored.sever_relation("severed", "rescuer") and ice.grants.is_empty()
		and support.surface.collision_layer != 0 and ice.engine_binding == support.surface)
	await ticks(5)
	check("ice_still_bears_weight", actor.is_on_floor() and support.load_ratio > .4 and support.contact_sites().size() == 1)
	Input.action_press("move_right")
	await ticks(95)
	Input.action_release("move_right")
	check("walk_off_clears_pressure", not actor.is_on_floor() and support.load_ratio == 0. and support.contact_sites().is_empty())
	var ball := stone("ice_ballast", Vector3(0, 2.3, 0), 1.)
	await ticks(100)
	check("ice_retains_sleeping_load", ball.sleeping and support.load_ratio > .05)
	ball.get_child(0).disabled = true
	await ticks(5)
	check("removing_sleeping_contact_clears_pressure", support.contact_sites().is_empty() and support.load_ratio == 0.)
	for node in [actor, ball, support, link, stored]:
		node.free()
	queue.drain()


func test_supply_lifetime() -> void:
	var emitter := Node3D.new()
	arena.add_child(emitter)
	book.create_world("emitter", "world", emitter)
	var pool := book.create_world("fed_pool", "found")
	var mana := book.open_account("emitter/mana", "mana", 1000)
	var battery := book.open_account("crystal/mana", "mana", 1000)
	var live := Grant.new()
	var stored := Grant.new()
	arena.add_child(live)
	arena.add_child(stored)
	check("two_distinct_funding_sources", live.grant_capability(book, "live_supply", "emitter", pool.world_id,
		"mechanical_support", 40., mana, 60, queue, "", true) and stored.grant_capability(book,
		"stored_supply", "emitter", pool.world_id, "mechanical_support", 40., battery, 60, queue))
	await ticks(8)
	emitter.free()
	var paid := mana.available_micro
	var charge := battery.available_micro
	await ticks(12)
	check("stored_supply_outlives_caster", not book.relation("live_supply") and stored.is_active()
		and pool.grants == ["stored_supply"] and mana.available_micro == paid and paid < 1000
		and battery.available_micro < charge)
	live.free()
	stored.free()
	queue.drain()


func test_moving_shared_patch() -> void:
	book.create_world("moving_water", "found")
	var link := grant("raft", "moving_water", "mechanical_support", 120.)
	var support := patch("moving_water", 2., 120., true, link)
	var actor := player_at("rider", Vector3(-1., 2.1, 0))
	var rock := stone("ballast", Vector3(1., 2.3, 0), 2.)
	await ticks(36)
	check("shared_rigid_and_character_weight", support.surface is AnimatableBody3D and actor.is_on_floor()
		and support.contact_sites().size() == 2 and absf(support.load_ratio - 9. * 9.8 / 120.) < .01)
	for i in 30:
		support.surface.position.x = (i + 1) * .02
		await physics_frame
	check("rider_carried_by_native_platform", actor.position.x > -.6 and actor.is_on_floor())
	link.suppress_relation()
	await ticks(18)
	check("suppressed_patch_drops_both", actor.position.y < 1.8 and rock.position.y < 2.05
		and support.contact_sites().is_empty() and link.relation.suppressed)
	link.suppress_relation(false)
	var returned := stone("returned", Vector3(1, 2.4, 0), 1.)
	await ticks(32)
	check("resumed_patch_accepts_contacts", support.load_ratio > .07 and absf(returned.position.y - 2.25) < .04)
	book.remove_relation("raft")
	await ticks(4)
	check("raw_ledger_sever_disables_patch", support.surface.collision_layer == 0 and returned.linear_velocity.y < -.1
		and book.account("raft/reserve").available_micro == 120000000)
	for node in [actor, rock, returned, support, link]:
		node.free()
	queue.drain()


func test_character_overload() -> void:
	book.create_world("shallow_pool", "found")
	var optical_only := Support.new()
	arena.add_child(optical_only)
	check("ungranted_surface_has_no_pressure", not optical_only.attach(book, "shallow_pool", Vector3.ONE, 75., false, queue)
		and not optical_only.surface and optical_only.load_ratio == 0. and optical_only.contact_sites().is_empty())
	optical_only.free()
	var link := grant("shared_walk", "shallow_pool", "mechanical_support", 75.)
	var support := patch("shallow_pool", 3., 75., false, link)
	var actor := player_at("walker_two", Vector3(-1, 3.2, 0))
	await ticks(24)
	check("character_within_capacity", actor.is_on_floor() and support.load_ratio > .9 and support.load_ratio < 1.)
	var extra := stone("last_load", Vector3(1, 3.3, 0), 1.)
	await ticks(34)
	var events := queue.drain()
	check("character_falls_on_mixed_overload", not actor.is_on_floor() and actor.position.y < 2.7
		and extra.position.y < 3. and support.contact_sites().is_empty() and events.any(func(r):
			return r.changes.has("support_collapsed") and "walker_two" in r.receivers and "last_load" in r.receivers))
	for node in [extra, actor, support, link]:
		node.free()


func test_catch(overload: bool) -> void:
	var id := "overload" if overload else "enemy_cut"
	var host := book.create_world(id + "/sheet", "manifested")
	var link := grant(id + "/support", host.world_id, "mechanical_support", 12.)
	var support := patch(host.world_id, 6., 12., false, link)
	var target := id + "/rock"
	var rock := stone(target, Vector3(0, 6.3, 0), 1.)
	await ticks(115)
	check(id + "/sleeping_load_counted", rock.sleeping and absf(support.load_ratio - 9.8 / 12.) < .01)
	var extra: RigidBody3D
	if overload:
		extra = stone(id + "/extra", Vector3(1, 6.26, 0), .5)
		await ticks(8)
	else:
		var enemy_grant := Grant.from_relation(book, host.grants[0]) as Grant
		check("external_cast_targets_ledger_grant", enemy_grant != null and enemy_grant.sever_relation("severed", "rescuer")
			and Grant.from_relation(book, id + "/support") == null)
	check(id + "/wake_and_remove", not rock.sleeping and support.surface.collision_layer == 0 and not link.is_active())
	await ticks(13)
	var falling_y := rock.position.y
	check(id + "/free_fall", rock.linear_velocity.y < -1.5 and falling_y < 6.1)
	var events := queue.drain()
	if overload:
		var collapses := events.filter(func(r): return r.channel == "mechanical" and r.changes.has("support_collapsed"))
		check("one_aggregate_collapse", collapses.size() == 1 and collapses[0].facts.sites.size() == 2
			and absf(collapses[0].facts.load_N - 14.7) < .1 and collapses[0].facts.capacity_N == 12.)
	else:
		check("sever_identifies_interferer", events.any(func(r):
			return r.changes.has("grant_revoked") and r.source == "rescuer" and r.facts.supplier == "caster"))
	var guide := Constraint.new()
	guide.position = Vector3(0, 4.8, 0)
	arena.add_child(guide)
	var lift := grant(id + "/lift", target, "guided_motion", 55., "", "rescuer")
	check(id + "/engaged_in_flight", guide.attach(lift, 3.) and rock.position.y == falling_y and rock.linear_velocity.y < -1.5)
	await ticks(125)
	check(id + "/caught_in_air", absf(rock.position.y - 4.8) < .05 and absf(rock.linear_velocity.y) < .1 and not rock.freeze)
	guide.position.y += .8
	await ticks(95)
	var pushes := queue.drain().filter(func(r): return r.capability == "guided_motion" and r.channel == "mechanical")
	check(id + "/bounded_lift", absf(rock.position.y - 5.6) < .07 and not pushes.is_empty()
		and pushes.all(func(r): return r.changes.applied_impulse_Ns.length() <= 55. / 60. + .00001))
	lift.sever_relation()
	var v := rock.linear_velocity
	await ticks(20)
	check(id + "/release_keeps_rock", rock.linear_velocity.y < v.y - 2. and book.world(target).engine_binding == rock
		and book.world(target).content.lot.get(target + "/lot") == 1000000)
	for node in [guide, lift, support, link, rock]:
		node.free()
	if extra:
		extra.free()
	queue.drain()


func test_field() -> void:
	var region := Field.new()
	region.position = Vector3(0, 8, 0)
	arena.add_child(region)
	var inside := stone("field_target", Vector3(1, 8, 0), 1.)
	var outside := stone("out_of_range", Vector3(4, 8, 0), 1.)
	for body in [inside, outside]:
		body.gravity_scale = 0.
		body.add_to_group("world_body")
	var law := {"Subjects": {"radius_m": 2., "max_receivers": 2.0},
		"Relations": {"direction": "radial_in", "softening_m": .1, "peak_m_s2": 16.}}
	check("independent_field", region.attach(arena, "region", law, .5, 5., 1., queue, .5) and region.get_child_count() == 0)
	await ticks(3)
	check("field_debits_effect_per_tick", region.effect.remaining_micro > 0 and region.effect.remaining_micro < 500000)
	await ticks(12)
	var events := queue.drain()
	var kicks := events.filter(func(r): return r.changes.has("applied_impulse_Ns"))
	var total := 0.
	for r in kicks:
		total += r.changes.applied_impulse_Ns.length()
	check("finite_region_delivery", not kicks.is_empty() and kicks.all(func(r): return (r.receivers == ["field_target"]
		and r.source == "region" and r.channel == "mechanical")) and absf(total - .5) < .00001
		and inside.linear_velocity.x < -.45 and outside.linear_velocity.is_zero_approx())
	check("region_ledger_closes_once", region.effect == book.effect("region") and region.effect.remaining_micro == 0
		and region.effect.geometry.carrier == "Region" and events.filter(func(r): return r.changes.has("field_ended")).size() == 1)
	for node in [inside, outside, region]:
		node.free()
	var actor := player_at("field_walker", Vector3(1, 7.1, 0))
	arena.player = actor
	var moving := Field.new()
	moving.position = Vector3.UP * 8.
	arena.add_child(moving)
	check("second_field_attached", moving.attach(arena, "moving_region", law, 100., 100., 100., queue))
	await ticks(5)
	var delivered := queue.drain()
	check("field_delivers_to_character", delivered.any(func(r):
		return r.receivers == ["field_walker"] and r.changes.applied_impulse_Ns.x < 0.) and actor.kick.x < 0.)
	actor.add_to_group("world_body")
	var before := moving.effect.remaining_micro
	await ticks(3)
	var submitted := 0.
	for receipt in queue.drain():
		submitted += receipt.changes.applied_impulse_Ns.length()
	check("one_field_delivery_per_body", submitted > 0. and absf((before - moving.effect.remaining_micro) / 1000000. - submitted) < .000002)
	moving.position.x += 10.
	var balance := moving.effect.remaining_micro
	var start := actor.position
	await ticks(6)
	check("leaving_region_stops_acceleration", queue.drain().is_empty() and balance == moving.effect.remaining_micro
		and actor.position.x < start.x and actor.position.y < start.y and moving.effect.geometry.center == moving.position)
	moving.free()
	arena.player = null
	actor.free()


func run() -> void:
	root.add_child(arena)
	arena.add_child(arena.world)
	book = arena.world.ledger
	book.create_world("caster", "world")
	book.create_world("rescuer", "world")
	check("jolt_4_5_1", Engine.get_version_info().hex == 0x040501
		and ProjectSettings.get_setting("physics/3d/physics_engine") == "Jolt Physics")
	await test_water_walk()
	await test_ice_and_supply()
	await test_supply_lifetime()
	await test_moving_shared_patch()
	await test_character_overload()
	await test_catch(true)
	await test_catch(false)
	await test_field()
	check("all_suites_completed", checks.has_all(["one_sever_receipt", "exhausted_grant_keeps_ice",
		"walk_off_clears_pressure", "stored_supply_outlives_caster", "raw_ledger_sever_disables_patch", "character_falls_on_mixed_overload",
		"one_aggregate_collapse", "overload/release_keeps_rock",
		"enemy_cut/release_keeps_rock", "region_ledger_closes_once", "leaving_region_stops_acceleration"]))
	print("BATCH2 SUPPORT RESULT ", JSON.stringify(checks))
	arena.free()
	quit(1 if checks.values().has(false) else 0)
