extends SceneTree
## godot --headless --path game --fixed-fps 60 --quit-after 800 --script res://world_law/tests/batch2_thermal.gd
const Ledger = preload("res://world_law/world_ledger.gd")
const Flow = preload("res://world_law/capabilities/material_flow.gd")
const Thermal = preload("res://world_law/capabilities/thermal_exchange.gd")
const Phase = preload("res://world_law/capabilities/phase_change.gd")
const Pool = preload("res://world_law/proxies/water_pool_proxy.gd")

var arena := Node3D.new()
var book := Ledger.new()
var flow := Flow.new(book)
var heat := Thermal.new(flow)
var checks := {}


func _initialize() -> void:
	run.call_deferred()


func check(label: String, ok: bool) -> void:
	checks[label] = ok
	if not ok:
		printerr("BATCH2 THERMAL FAIL ", label)


func ticks(n: int) -> void:
	for i in n:
		await physics_frame


func pool(id: String, pos: Vector3, capacity: int, footprint := Vector2.ONE) -> Pool:
	var cell := Pool.new()
	cell.configure(flow, id, capacity, footprint)
	cell.position = pos
	arena.add_child(cell)
	return cell


func box(body: PhysicsBody3D, size: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)


func solid(id: String, pos: Vector3) -> Ledger.WorldRecord:
	var body := StaticBody3D.new()
	box(body, Vector3.ONE)
	body.position = pos
	body.set_meta("world_id", id)
	arena.add_child(body)
	return book.create_world(id, "world", body)


func hold(cell: Pool) -> Ledger.RelationRecord:
	var endpoints: Dictionary[String, String] = {"supplier": "caster", "body": cell.record.world_id}
	var link := book.create_relation("hold/" + cell.record.world_id, endpoints, "mechanical", "support_capacity", 1000000, [], ["caster"])
	link.supplied = true
	cell.record.grants.append(link.relation_id)
	cell.hold_by(link)
	return link


func test_flow() -> void:
	var river := book.create_world("curtain", "river")
	book.issue_lot("curtain", "river/a", "water", 900000)
	var curtain := pool("curtain", Vector3(0, 4, 0), 1000001)
	var ground := pool("ground", Vector3.ZERO, 1000001)
	check("binds_existing_water_record", river == curtain.record and river.origin == "river" and river.content.lot == {"river/a": 900000})
	book.issue_lot("curtain", "river/b", "water", 100001)
	var link := hold(curtain)
	check("only_registered_destinations", not curtain.add_outlet("absent", 1000) and not curtain.add_outlet("curtain", 1000))
	curtain.add_outlet("ground", 300000)
	await ticks(4)
	check("support_holds_distribution", ground.record.content.lot.is_empty() and curtain.record.content.lot.size() == 2)
	book.remove_relation(link.relation_id)
	await ticks(6)
	check("sever_drains_exact_mg", curtain.record.content.lot.is_empty() and ground.record.content.lot == {"river/a": 900000, "river/b": 100001})
	var events := flow.receipts.drain()
	var moved := 0
	for r in events:
		moved += r.changes.transferred_mg
	check("downhill_receipts_match_ledger", events.size() == 4 and moved == 1000001 and events.all(
		func(r): return r.is_valid() and r.channel == "material" and r.source == "curtain" and r.receivers == ["ground"]))

	var sluice := pool("sluice", Vector3(10, 5, 0), 2001)
	book.issue_lot("sluice", "sluice/lot", "water", 2001)
	var left := pool("west", Vector3(9, 0, 0), 2001)
	var right := pool("east", Vector3(11, 0, 0), 700)
	var uphill := pool("uphill", Vector3(10, 6, 0), 2001)
	var obstacle := solid("pillar", Vector3(9, 2, 0))
	var bed := solid("east/bed", Vector3(11, 0, 0))
	Flow.set_film_capacity(obstacle, 21)
	Flow.set_film_capacity(bed, 7)
	sluice.add_outlet("uphill", 1000)
	sluice.add_outlet("west", 500, Vector3.LEFT)
	sluice.add_outlet("east", 500, Vector3.RIGHT, Vector3.ZERO, "east/bed")
	await ticks(6)
	check("local_block_and_pool_capacity", left.record.content.lot.is_empty() and uphill.record.content.lot.is_empty()
		and right.record.content.lot == {"sluice/lot": 700} and sluice.record.content.lot == {"sluice/lot": 1273})
	check("contact_films_have_real_shares", obstacle.content.lot == {"sluice/lot": 21} and Flow.film_lots(obstacle) == obstacle.content.lot
		and bed.content.lot == {"sluice/lot": 7} and is_equal_approx(bed.components.surface.layers.water.amount_kg, 7e-6))
	obstacle.engine_binding.position.z += 3.
	await ticks(6)
	check("unblocked_edge_resumes", left.record.content.lot == {"sluice/lot": 1273} and sluice.record.content.lot.is_empty())
	flow.receipts.drain()


func test_fire() -> void:
	var stone := solid("stone", Vector3(20, 2, 0))
	var dry := solid("dry", Vector3(23, 2, 0))
	var wood := solid("beam", Vector3(26, 2, 0))
	Thermal.configure(stone, 293., 1.)
	Thermal.configure(dry, 293., 1., 550.)
	Thermal.configure(wood, 293., 1., 550.)
	var splash := pool("splash", Vector3(26, 4, 0), 201)
	pool("runoff", Vector3(26, 0, 0), 201)
	book.issue_lot("splash", "rain/a", "water", 109)
	book.issue_lot("splash", "rain/b", "water", 92)
	splash.add_outlet("runoff", 201)
	await ticks(3)
	var spray := flow.receipts.drain()
	check("wet_beam_by_contact", Flow.wet_mass_mg(wood) == 201 and spray.size() == 1 and spray[0].channel == "material"
		and spray[0].changes.wet_delta_mg == 201 and spray[0].receivers == ["beam"])
	const PULSE := 320000000
	var fire := book.open_account("fire_core", "thermal_J", 5 * PULSE)
	book.open_account("mana", "mana", 5 * PULSE)
	check("no_free_heat_or_wrong_unit", heat.exchange("dry", "absent", "h", PULSE) == "missing_source"
		and heat.exchange("dry", "mana", "h", PULSE) == "missing_source" and dry.components.thermal.temperature_K == 293.)
	check("sparse_thermal_participation", heat.exchange("caster", "fire_core", "h", PULSE) == "capability_gap")
	var ok := true
	for target in [stone, dry, wood]:
		ok = heat.exchange(target.world_id, "fire_core", "pulse/" + target.world_id, PULSE) == "committed" and ok
	var vapor := book.world("beam/water_vapor")
	check("same_fire_stone_dry_wet", ok and Thermal.has_heat_trace(stone) and not stone.components.thermal.burning
		and dry.components.thermal.burning and not wood.components.thermal.burning and wood.components.thermal.temperature_K == 293.)
	check("steam_keeps_original_lots", vapor != null and vapor.content.lot == {"rain/a": 109, "rain/b": 32}
		and Flow.film_lots(wood) == {"rain/b": 60} and wood.content.lot == {"rain/b": 60})
	var observed := flow.receipts.drain()
	check("steam_and_latent_receipts", observed.any(func(r): return (r.channel == "thermal" and r.changes.steam_mg == 141
		and r.changes.latent_micro_J == PULSE and r.changes.sensible_micro_J == 0 and r.account_refs == ["fire_core"]))
		and observed.any(func(r): return r.channel == "material" and r.receivers == ["beam/water_vapor"] and r.changes.wet_delta_mg == -141))
	check("replayed_heat_cannot_evaporate_twice", heat.exchange("beam", "fire_core", "pulse/beam", PULSE) == "already_settled"
		and fire.available_micro == 2 * PULSE and Flow.wet_mass_mg(wood) == 60 and flow.receipts.drain().is_empty())
	heat.exchange("beam", "fire_core", "pulse/2", PULSE)
	check("film_exhausted_before_ignition", Flow.wet_mass_mg(wood) == 0 and not wood.components.thermal.burning
		and wood.components.surface.layers.water.amount_kg == 0. and wood.content.lot.is_empty())
	heat.exchange("beam", "fire_core", "pulse/3", PULSE)
	check("wet_wood_eventually_ignites", wood.components.thermal.burning and fire.available_micro == 0)
	var deposited: int = wood.components.thermal.sensible_micro_J - 293000000
	check("energy_closes_to_microjoule", deposited + Flow.total_mg(vapor.content.lot) * Thermal.VAPORIZATION_UJ_PER_MG == 3 * PULSE
		and wood.components.thermal.film_latent_micro_J == 0 and vapor.content.lot == {"rain/a": 109, "rain/b": 92})
	book.open_account("air_sink", "thermal_J", PULSE)
	check("finite_ambient_sink_cools_stone", heat.exchange("stone", "air_sink", "cool", -PULSE) == "committed"
		and stone.components.thermal.temperature_K == 293. and book.account("air_sink").available_micro == 0)
	await ticks(Thermal.HEAT_TRACE_TICKS + 2)
	check("stone_trace_expires", not Thermal.has_heat_trace(stone) and not stone.components.thermal.burning)
	flow.receipts.drain()


func test_phase() -> void:
	const WATER := 183400001
	const ICE := 91700001
	const SENSIBLE := 10000000
	var cell := pool("bridge", Vector3(40, 3, 0), WATER + 1, Vector2(2., 1.))
	var drain := pool("basin", Vector3(40, 0, 0), WATER)
	cell.add_outlet("basin", WATER)
	var support := hold(cell)
	book.issue_lot("bridge", "spring", "water", WATER)
	book.issue_lot("bridge", "sand", "rock", 1)
	Thermal.configure(cell.record, Phase.MELTING_K + 10., 1.)
	var latent := ICE * Phase.FUSION_UJ_PER_MG
	var short_sink := book.open_account("short", "thermal_J", latent + SENSIBLE - 1)
	var cold := book.open_account("cold", "thermal_J", latent + SENSIBLE)
	var hot := book.open_account("thaw", "thermal_J", latent)
	check("missing_water_or_non_water_refused", Phase.freeze(drain, "spring", 1, "cold", "empty") == "missing_source"
		and Phase.freeze(cell, "sand", 1, "cold", "sand") == "missing_source"
		and Phase.freeze(cell, "spring", WATER + 1, "cold", "short_lot") == "missing_source")
	check("missing_or_insufficient_sink", Phase.freeze(cell, "spring", ICE, "", "empty") == "missing_source"
		and Phase.freeze(cell, "spring", ICE, "mana", "wrong_unit") == "missing_source"
		and Phase.freeze(cell, "spring", ICE, "short", "short") == "capacity_exceeded")
	check("rejection_is_atomic", short_sink.available_micro == latent + SENSIBLE - 1 and short_sink.transaction("short").is_empty()
		and cold.available_micro == latent + SENSIBLE and cell.record.components.water_cell.ice_lots.is_empty() and flow.receipts.drain().is_empty())
	var origin := book.lot_origin("spring")
	check("partial_freeze_in_place", Phase.freeze(cell, "spring", ICE, "cold", "freeze") == "committed"
		and cold.available_micro == 0 and cell.record.content.lot == {"spring": WATER, "sand": 1}
		and cell.record.components.water_cell.ice_lots == {"spring": ICE} and cell.record.components.thermal.temperature_K == Phase.MELTING_K)
	var events := flow.receipts.drain()
	check("signed_phase_enthalpy", events.size() == 1 and events[0].changes.latent_micro_J == -latent
		and events[0].changes.sensible_micro_J == -SENSIBLE and events[0].account_refs == ["cold"])
	book.remove_relation(support.relation_id)
	await ticks(3)
	check("sever_leaves_natural_ice", cell.record == book.world("bridge") and cell.record.engine_binding == cell and cell.record.grants.is_empty()
		and cell.record.components.medium_profile == "ice" and not cell.record.components.water_cell.has("support")
		and cell.record.natural_capabilities.has("rigid_structure") and cell.record.natural_capabilities.has("brittle_response")
		and cell.record.content.lot == {"spring": ICE, "sand": 1} and drain.record.content.lot == {"spring": WATER - ICE})
	var walker := CharacterBody3D.new()
	box(walker, Vector3(.25, .6, .25))
	walker.position = cell.position + Vector3.UP
	arena.add_child(walker)
	await ticks(2)
	var landed := walker.move_and_collide(Vector3.DOWN * 2.)
	check("character_stands_on_severed_bridge", landed != null and landed.get_collider() == cell and landed.get_normal().y > .99)
	walker.free()
	check("missing_heat_cannot_melt", Phase.melt(cell, "spring", 1, "absent", "unpaid") == "missing_source"
		and cell.record.components.water_cell.ice_lots == {"spring": ICE})
	check("melt_partial_and_replay", Phase.melt(cell, "spring", 1, "thaw", "drip") == "committed"
		and Phase.melt(cell, "spring", 1, "thaw", "drip") == "already_settled" and hot.available_micro == latent - Phase.FUSION_UJ_PER_MG)
	await ticks(3)
	check("one_mg_drips_rest_stays", cell.record.content.lot.spring == ICE - 1 and drain.record.content.lot.spring == WATER - ICE + 1)
	Phase.melt(cell, "spring", ICE - 1, "thaw", "melt")
	await ticks(3)
	var ray := PhysicsRayQueryParameters3D.create(cell.position + Vector3.UP, cell.position - Vector3.UP)
	check("melt_removes_collision_and_returns_lot", arena.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()
		and hot.available_micro == 0 and cell.record.content.lot == {"sand": 1} and drain.record.content.lot == {"spring": WATER}
		and book.lot_origin("spring") == origin and "rigid_structure" not in cell.record.natural_capabilities)
	flow.receipts.drain()


func test_small_heat_pulses() -> void:
	var surface := solid("film_target", Vector3(75, 2, 0))
	Thermal.configure(surface, 293., 1.)
	var drip := pool("droplet", Vector3(75, 4, 0), 1)
	pool("droplet/basin", Vector3(75, 0, 0), 1)
	book.issue_lot("droplet", "dew", "water", 1)
	drip.add_outlet("droplet/basin", 1)
	var support := hold(drip)
	support.suppressed = true
	await ticks(3)
	check("suppressed_support_releases_water", book.relation(support.relation_id) == support and surface.content.lot == {"dew": 1})
	flow.receipts.drain()
	var account := book.open_account("small_source", "thermal_J", Thermal.VAPORIZATION_UJ_PER_MG)
	heat.exchange("film_target", "small_source", "first", Thermal.VAPORIZATION_UJ_PER_MG - 1)
	var first := flow.receipts.drain()
	check("sub_mg_heat_is_carried", surface.content.lot == {"dew": 1} and first.size() == 1 and first[0].changes.steam_mg == 0
		and first[0].changes.sensible_micro_J == 0 and surface.components.thermal.film_latent_micro_J == Thermal.VAPORIZATION_UJ_PER_MG - 1)
	heat.exchange("film_target", "small_source", "last", 1)
	check("last_microjoule_evaporates_last_mg", account.available_micro == 0 and surface.content.lot.is_empty()
		and surface.components.thermal.temperature_K == 293. and book.world("film_target/water_vapor").content.lot == {"dew": 1})
	flow.receipts.drain()


func test_brittle() -> void:
	const MG := 91700001
	var cell := pool("seam", Vector3(60, 3, 0), MG)
	book.issue_lot("seam", "glacier", "water", MG)
	book.open_account("glacier_sink", "thermal_J", MG * Phase.FUSION_UJ_PER_MG)
	Phase.freeze(cell, "glacier", MG, "glacier_sink", "freeze")
	var threshold: float = cell.record.components.structure.failure_load_N
	check("full_freeze_is_ice", cell.record.components.medium_profile == "ice" and not cell.fracture_ice(threshold))
	check("overload_breaks_seam", cell.fracture_ice(threshold + 1.))
	var events := flow.receipts.drain()
	var split: ChannelReceipt = events.back()
	var sum := 0
	var physical := true
	for id: String in split.changes.partitioned:
		var part := book.world(id)
		sum += part.content.lot.glacier
		physical = physical and part.engine_binding is RigidBody3D and not part.engine_binding.freeze and part.components.medium_profile == "ice"
	check("fracture_preserves_ice_lots", physical and split.changes.partitioned.size() == 2 and sum == MG and cell.record.content.lot.is_empty())


func run() -> void:
	root.add_child(arena)
	book.create_world("caster", "world")
	check("jolt", ProjectSettings.get_setting("physics/3d/physics_engine") == "Jolt Physics")
	await test_flow()
	await test_fire()
	await test_phase()
	await test_small_heat_pulses()
	test_brittle()
	check("all_suites_completed", checks.has_all(["unblocked_edge_resumes", "stone_trace_expires",
		"melt_removes_collision_and_returns_lot", "last_microjoule_evaporates_last_mg", "fracture_preserves_ice_lots"]))
	print("BATCH2 THERMAL RESULT ", checks.values().count(true), "/", checks.size(), " ", JSON.stringify(checks))
	arena.free()
	quit(1 if checks.values().has(false) else 0)
