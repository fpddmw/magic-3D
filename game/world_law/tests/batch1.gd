extends SceneTree
## godot --headless --path game --fixed-fps 60 --quit-after 600 --script res://world_law/tests/batch1.gd
const World = preload("res://world_law/hall_world.gd")
const Solid = preload("res://world_law/proxies/rigid_proxy.gd")
const Front = preload("res://world_law/proxies/segmented_front.gd")
const Optical = preload("res://world_law/proxies/optical_proxy.gd")
const Arc = preload("res://runtime/arc_cast.gd")

class Arena extends Node3D:
	var world := World.new()
	var player := CharacterBody3D.new()

	func _ready() -> void:
		add_child(world)
		add_child(player)

var arena := Arena.new()
var checks := {}


func _initialize() -> void:
	run.call_deferred()


func check(label: String, ok: bool) -> void:
	checks[label] = ok
	if not ok:
		printerr("BATCH1 FAIL ", label)


func ticks(count: int) -> void:
	for i in count:
		await physics_frame


func box(body: PhysicsBody3D, p: Vector3, size: Vector3) -> PhysicsBody3D:
	var shape := BoxShape3D.new()
	shape.size = size
	var child := CollisionShape3D.new()
	child.shape = shape
	body.add_child(child)
	body.position = p
	arena.world.add_child(body)
	return body


func target(p: Vector3, size: Vector3, id: String) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.gravity_scale = 0.
	body.set_meta("world_id", id)
	box(body, p, size)
	return body


func cuts() -> Array[Dictionary]:
	return [Solid.box_part(Vector3(.25, .3, .3), Transform3D(Basis.IDENTITY, Vector3.LEFT * .25)),
		Solid.box_part(Vector3(.5, .3, .3), Transform3D(Basis.IDENTITY, Vector3.RIGHT * .125))]


func solid(id: String, p: Vector3, velocity: Vector3) -> Solid:
	var body := Solid.new()
	# Synthetic grade-zero bodies retain the original Jolt calibration control.
	body.register_solid(arena.world.ledger, id, "found", "ice", 1000001, cuts(), 0)
	body.position = p
	body.gravity_scale = 0.
	body.linear_velocity = velocity
	arena.world.add_child(body)
	return body


func test_rigid() -> void:
	var book = arena.world.ledger
	var slab := box(StaticBody3D.new(), Vector3(0, 3, 0), Vector3(.4, 5, 9))
	slab.set_meta("stiffness_grade", 2)
	var low := solid("slow", Vector3(-1.6, 3, -3), Vector3.RIGHT * 3.)
	var fast := solid("fast", Vector3(-2.1, 3, 0), Vector3.RIGHT * 16.)
	var parts: Array[RigidBody3D] = []
	fast.fragment_spawned.connect(func(piece, _index): parts.append(piece))
	var original := fast.record
	var fracture_queue := fast.receipts
	# A passive Jolt twin controls for any accidental second impulse.
	var twin := RigidBody3D.new()
	for part in cuts():
		var collision := CollisionShape3D.new()
		collision.shape = part.shape
		collision.transform = part.frame
		twin.add_child(collision)
	twin.position = Vector3(-1.6, 3, 3)
	twin.mass = low.mass
	twin.physics_material_override = low.physics_material_override
	twin.continuous_cd = true
	twin.gravity_scale = 0.
	twin.linear_velocity = low.linear_velocity
	arena.world.add_child(twin)
	await ticks(40)
	var bounce := low.receipts.drain()
	check("subthreshold_deflected", bounce.any(func(r): return (r.channel == "mechanical" and r.changes.get("deflected", false)
		and r.facts.v_n > 2. and r.facts.load_score < r.facts.threshold and r.facts.stiffness_grades == [0, 2])))
	check("no_second_impulse", low.linear_velocity.x < -.5 and low.linear_velocity.distance_to(twin.linear_velocity) < .001)
	check("subthreshold_lot_intact", low.record.content.lot == {"slow/lot": 1000001})
	var receipts := fracture_queue.drain()
	var splits := receipts.filter(func(r): return r.channel == "structure")
	check("one_deferred_partition", splits.size() == 1 and splits[0].changes.partitioned.size() == 2
		and splits[0].facts.load_score >= splits[0].facts.threshold and splits[0].facts.estimated_normal_impulse_Ns > 0.)
	check("parent_ownership_retired", original.engine_binding == null and original.content.lot.is_empty()
		and original.components.structure.broken_edges.size() == 1)
	var mg := 0
	var exact := parts.size() == 2
	for piece in parts:
		var holder = book.world(piece.get_meta("world_id"))
		var share: int = holder.content.lot.get("fast/lot", 0)
		mg += share
		exact = exact and holder.engine_binding == piece and piece.continuous_cd and piece.contact_monitor
		exact = exact and roundi(piece.mass * 1000000.) == share and share in [333334, 666667]
	check("live_fragments_exact_mg", exact and mg == 1000001)
	book.create_world("caster", "world", arena.player)
	check("fragments_can_be_controlled", parts.size() == 2 and parts[0].take_control("caster"))
	var free_body := solid("released", Vector3(-10, 4, 0), Vector3(2, 1, 0))
	free_body.angular_velocity = Vector3(.2, .1, .3)
	free_body.gravity_scale = 1.
	var ground := box(StaticBody3D.new(), Vector3(-8, -.25, 0), Vector3(9, .5, 3))
	free_body.failure_threshold = 30.
	var controlled := free_body.take_control("caster")
	var relation := "caster/guides/released"
	check("live_control_grant", controlled and book.relation(relation) != null and relation in free_body.record.grants)
	await ticks(4)
	var before := free_body.position
	var linear := free_body.linear_velocity
	var angular := free_body.angular_velocity
	free_body.release_control()
	check("release_only_severs_control", book.relation(relation) == null and free_body.record.grants.is_empty()
		and free_body.record.relations.is_empty() and relation not in book.world("caster").relations
		and free_body.linear_velocity == linear and free_body.angular_velocity == angular)
	await ticks(17)
	check("released_body_follows_gravity", free_body.position.x > before.x + .4 and free_body.linear_velocity.y < linear.y - 2.)
	await ticks(64)
	check("released_hits_ground_and_persists", book.world("released").engine_binding == free_body
		and free_body.record.content.lot == {"released/lot": 1000001}
		and free_body.receipts.drain().any(func(r): return ChannelReceipt.body_id(ground) in r.receivers))
	for node in [slab, low, twin, ground, free_body] + parts:
		node.free()


func test_cast_release() -> void:
	var cast := Arc.new()
	cast.arena = arena
	cast.serial = 88
	cast.impulse = 20.
	cast.in_flight = true
	cast.front = Arc.execution_proxies.rigid_solid.new()
	cast.front.configure(arena, front_law(), 10.)
	cast.front.attach(Transform3D(Basis.IDENTITY, Vector3.UP * 8.))
	var stock := solid("flight_lot", Vector3.UP * 8., Vector3.ZERO)
	stock.gravity_scale = 1.
	stock.take_control(arena.world.controller_id(arena.player))
	cast.bodies["blade"] = stock
	cast.trial = {"binding": {"solid_handle": "blade"}}
	cast.front.launch_flight(cast)
	var body: Solid = cast.front.body
	await ticks(3)
	var before := body.global_position
	var v := body.linear_velocity
	var spin := body.angular_velocity
	var had_grant := body.record.grants.size() == 1
	cast.input_event("interrupt")
	check("arc_interrupt_preserves_launched_solid", had_grant and body.record.grants.is_empty()
		and body.record.relations.is_empty() and body.linear_velocity == v and body.angular_velocity == spin)
	await ticks(6)
	check("arc_solid_continues_after_interrupt", body.global_position.z < before.z - .1
		and body.global_position.y < before.y and body.record.engine_binding == body)
	var acquired := body.take_control("caster")
	cast.front.release()
	check("earlier_cast_exit_preserves_new_grant", acquired and body.record.grants.size() == 1)
	body.release_control()
	body.free()


func front_law() -> Dictionary:
	return {"width_m": 6., "span_deg": 90., "speed_m_s": 12., "range_m": 10., "kick_m_s": .75}


func test_segments() -> void:
	var front := Front.new()
	front.configure(arena, front_law(), 10.)
	var start := Vector3(0, 2, 0)
	front.attach(Transform3D(Basis.IDENTITY, start))
	var boundary := front.arc_point(4. / 12.).x - .05
	var pillar := box(StaticBody3D.new(), Vector3((boundary - 4.) * .5, 2, -2.5), Vector3(4. + boundary, 1., .15))
	var shadow := target(Vector3(-2.5, 2, -4.5), Vector3(.6, .5, .3), "shadow")
	var plate := target(Vector3(1, 2, -4.5), Vector3(4.8, .5, .3), "rear")
	await ticks(2)
	var queue := ChannelReceipt.TickQueue.new()
	front.begin("process/arc", 24., queue)
	for i in 32:
		front.advance_sections(1. / 60.)
		await physics_frame
	var states := front.segment_states()
	var blocked := 0
	var live := 0
	var old_end = states[0].ended_at
	for i in states.size():
		var s := states[i]
		if i < 4 and not s.alive and s.ended_at != null and s.normal.z > .9 and s.remaining_capacity == 0.:
			blocked += 1
		if i >= 4 and s.alive and s.ended_at == null and s.position.z < -6.:
			live += 1
	var events := queue.drain()
	var blocks := events.filter(func(r): return r.changes.get("local_block", false))
	var hits := events.filter(func(r): return r.changes.has("applied_impulse_Ns"))
	check("four_local_blocks_eight_live", blocked == 4 and live == 8 and blocks.size() == 4)
	check("read_only_locality", states.is_read_only() and states[0].is_read_only() and blocks.all(
		func(r): return r.locality.has_all(["region_key", "position", "normal"]) and ChannelReceipt.body_id(pillar) in r.receivers))
	check("rear_hit_once_shadow_clear", hits.size() == 1 and hits[0].receivers == ["rear"]
		and plate.linear_velocity.z < -.5 and shadow.linear_velocity.is_zero_approx())
	check("finite_signed_budget", is_equal_approx(front.remaining_capacity, 24. - 8. - .75))
	var replay := Front.new()
	replay.configure(arena, front_law(), 10.)
	var original = arena.world.ledger.effect("process/arc")
	check("one_budget_per_process", not replay.begin("process/arc", 24., queue)
		and replay.advance_sections(1.) == "capability_gap" and original.remaining_micro == 15250000)
	front.advance_sections(.1)
	check("stopped_pose_pinned", front.segment_states()[0].ended_at == old_end and front.distance > 7. and queue.drain().is_empty())
	for node in [pillar, plate, shadow]:
		node.free()


func test_fast_sweep() -> void:
	var front := Front.new()
	front.configure(arena, front_law(), 10.)
	var p := Vector3(0, 3, 0)
	front.attach(Transform3D(Basis.IDENTITY, p))
	var x := front.arc_point(.5).x
	var near := target(p + Vector3(x, 0., -2.), Vector3(.8, .5, .03), "compound_target")
	var alias_body := target(p + Vector3(x, 0., -3.), Vector3(.8, .5, .03), "compound_target")
	var wall := box(StaticBody3D.new(), p + Vector3.FORWARD * 4., Vector3(8., .8, .03))
	var shadow := target(p + Vector3.FORWARD * 5., Vector3(.8, .5, .03), "shadow_target")
	await ticks(2)
	var queue := ChannelReceipt.TickQueue.new()
	front.begin("process/fast", 24., queue)
	var reason := front.advance_sections(.6)
	var stopped := front.distance
	var events := queue.drain()
	var hits := events.filter(func(r): return r.changes.has("applied_impulse_Ns"))
	check("fast_sweep_same_world_id_once", hits.size() == 1 and hits[0].receivers == ["compound_target"])
	check("fast_sweep_thin_wall_all_blocked", reason == "local_block" and events.size() == 13
		and stopped < 4. and front.segment_states().all(func(s): return not s.alive and s.normal.z > .9))
	await ticks(3)
	check("no_tunnel_or_replay_after_stop", front.advance_sections(.6) == reason and front.distance == stopped
		and queue.drain().is_empty() and shadow.linear_velocity.is_zero_approx() and alias_body.linear_velocity.is_zero_approx())
	for node in [near, alias_body, wall, shadow]:
		node.free()


func test_initial_and_ring() -> void:
	var front := Front.new()
	var law := front_law()
	law.segments = 30
	front.configure(arena, law, 10.)
	var p := Vector3(10, 3, 0)
	front.attach(Transform3D(Basis.IDENTITY, p))
	var overlap := target(p + front.arc_point(.5 / 16.), Vector3(.06, .3, .06), "dense")
	overlap.set_meta("front_resistance_Ns", 30.)
	await ticks(2)
	var queue := ChannelReceipt.TickQueue.new()
	front.begin("process/overlap", 16., queue)
	front.advance_sections(.4)
	var events := queue.drain()
	check("initial_overlap_high_resistance", front.segment_states().size() == 16 and events.size() == 1
		and events[0].facts.distance_m == 0. and events[0].receivers == ["dense"] and overlap.linear_velocity.is_zero_approx())
	overlap.free()

	var ring := Front.new()
	ring.configure(arena, {"layout": "ring", "segments": 6, "speed_m_s": 10., "kick_m_s": .5}, 8.)
	ring.attach(Transform3D(Basis.IDENTITY, p))
	var radial := Vector3(cos(PI / 8.), 0., sin(PI / 8.))
	var column := box(StaticBody3D.new(), p + radial * 2., Vector3(.3, 1, .3))
	var behind := target(p + radial * 3.5, Vector3(.25, .4, .25), "ring_shadow")
	var open := target(p - radial * 3.5, Vector3(.4, .4, .4), "ring_target")
	await ticks(2)
	ring.begin("process/ring", 16., queue)
	ring.advance_sections(.5)
	await ticks(3)
	var sections := ring.segment_states()
	var hits := queue.drain().filter(func(r): return r.changes.has("applied_impulse_Ns"))
	check("ring_sector_gap", sections.size() == 8 and not sections[0].alive
		and sections.filter(func(s): return s.alive).size() == 7 and ring.pose.origin == p)
	check("ring_shadow_and_opposite_hit", behind.linear_velocity.is_zero_approx() and open.linear_velocity.dot(-radial) > .4
		and hits.size() == 1 and hits[0].receivers == ["ring_target"])
	for node in [column, behind, open]:
		node.free()


func test_optical() -> void:
	var p := Vector3(0, 3, 0)
	var column := box(StaticBody3D.new(), p + Vector3.FORWARD * 2., Vector3(.7, 1, .5))
	var receiver := target(p + Vector3.FORWARD * 4., Vector3(.15, .2, .15), "observer")
	await ticks(2)
	var count := arena.world.get_child_count()
	var front := Optical.new()
	var law := front_law()
	law.light_level = 4.
	law.transmission = .4
	front.configure(arena, law, 8.)
	front.attach(Transform3D(Basis.IDENTITY, p))
	var queue := ChannelReceipt.TickQueue.new()
	front.begin("light", queue)
	front.advance_optical(.125)
	var to := receiver.global_position
	var exclude: Array[RID] = [receiver.get_rid()]
	check("stone_occludes_light", arena.world.sight_transmission(p, to, exclude) == 0.
		and arena.world.optical_illumination(to, exclude) == 0.)
	column.set_meta("transmission", .5)
	check("transmission_multiplies_sheet_and_stone", is_equal_approx(arena.world.sight_transmission(p, to, exclude), .2))
	column.remove_meta("transmission")
	var reason := front.advance_optical(.2)
	check("sheet_travels_through_pillar", reason.is_empty() and arena.world.optical.light.center.z < -3.
		and is_equal_approx(arena.world.optical_illumination(to, exclude), 4. * (1. - .1 / 3.)))
	check("range_cleanup", front.advance_optical(1.) == "completed")
	front.release()
	check("released_optical_cannot_reopen", front.advance_optical(.1) == "completed" and arena.world.optical.is_empty())
	var events := queue.drain()
	check("optical_only_zero_impulses", arena.world.get_child_count() == count and receiver.linear_velocity.is_zero_approx()
		and arena.world.optical.is_empty() and events.size() == 5 and events.all(func(r): return (r.channel == "optical"
		and not r.facts.has("contact") and not r.changes.has("applied_impulse_Ns"))))
	column.free()
	receiver.free()


func run() -> void:
	root.add_child(arena)
	check("jolt_runtime", ProjectSettings.get_setting("physics/3d/physics_engine") == "Jolt Physics")
	check("f03_registered_providers", Arc.execution_proxies.has_all(["rigid_solid", "segmented_front", "optical_front"]))
	await test_rigid()
	await test_cast_release()
	await test_segments()
	await test_fast_sweep()
	await test_initial_and_ring()
	await test_optical()
	check("all_suites_completed", checks.has_all(["arc_solid_continues_after_interrupt", "released_hits_ground_and_persists", "stopped_pose_pinned",
		"no_tunnel_or_replay_after_stop", "ring_shadow_and_opposite_hit", "optical_only_zero_impulses"]))
	print("BATCH1 RESULT ", JSON.stringify(checks))
	arena.free()
	quit(1 if checks.values().has(false) else 0)
