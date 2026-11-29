extends SceneTree
## godot --headless --path game --fixed-fps 60 --script res://world_law/tests/batch0.gd
const Ledger = preload("res://world_law/world_ledger.gd")
const Specs = preload("res://world_law/contracts.gd")
const Arc = preload("res://runtime/arc_cast.gd")

# Test provider uses the real sweep. It observes a contact, keeps the paid process
# alive for a tick, then requests an exit without spending the legacy impulse.
class ObserveContact extends "res://world_law/arc_front.gd":
	var observed := {}

	func advance_flight(_cast, dt: float) -> String:
		if not observed.is_empty():
			return "completed"
		observed = advance(dt)
		return "completed" if distance >= limit else ""


var checks := {}


func check(key: String, passed: bool) -> void:
	checks[key] = passed
	if not passed:
		printerr("BATCH0 FAIL ", key)


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	test_lots_and_records()
	test_accounts()
	test_queue()
	test_specs()
	test_resources()
	await test_delivery()
	await test_flight()
	check("all_suites_completed", checks.has_all([
		"missing_endpoint_atomic", "reject_unknown_unit_and_duplicate_account", "tick_rollover_keeps_order",
		"reject_missing_fields", "load_scene_X_path_pulse", "strike_breaks_before_impulse", "legacy_contact_replay"
	]))
	print("BATCH0 RESULT ", JSON.stringify(checks))
	quit(1 if checks.values().has(false) else 0)


func test_lots_and_records() -> void:
	var ledger := Ledger.new()
	var a := ledger.create_world("a", "found")
	var b := ledger.create_world("b", "partition")
	check("identities", a == ledger.world("a") and ledger.create_world("a", "manifest") == null)
	check("issue_lots", ledger.issue_lot("a", "river", "ice", 1000001)
		and ledger.issue_lot("b", "chip", "rock", 7500))
	check("reject_second_issuance", not ledger.issue_lot("b", "river", "water", 1000001))
	check("split_exact_mg", ledger.split_lot("a", "b", "river", 333333)
		and a.content.lot.river == 666668 and b.content.lot.river == 333333)
	check("split_atomic_rejections", not ledger.split_lot("b", "a", "river", 333334)
		and not ledger.split_lot("a", "a", "river", 5) and not ledger.split_lot("a", "b", "river", -1)
		and not ledger.split_lot("a", "unknown", "river", 5) and a.content.lot.river == 666668)
	a.content.lot.river = 5
	check("shares_snapshot", a.content.lot.river == 666668)
	check("merge_by_original_lot", ledger.merge_lots("b", "a") and b.content.lot.is_empty()
		and a.content.lot == {"river": 1000001, "chip": 7500} and not ledger.merge_lots("b", "a"))
	check("whole_lot_no_reissue", ledger.split_lot("a", "b", "river", 1000001)
		and not a.content.lot.has("river") and not ledger.issue_lot("a", "river", "ice", 1)
		and ledger.lot_origin("river") == {"source":"a", "medium_profile":"ice", "issued_mg":1000001})
	var light := ledger.create_effect("veil", "grant", "optical", "info", 120)
	check("finite_nonmaterial_effect", ledger.effect("veil") == light and light.remaining_micro == 120
		and ledger.create_effect("f", "grant", "optical", "material_kg", 1) == null
		and ledger.create_effect("f", "grant", "optical", "info", -1) == null
		and ledger.create_effect("a", "grant", "optical", "info", 1) == null)
	var endpoints: Dictionary[String, String] = {"emitter":"veil", "receiver":"a"}
	var link := ledger.create_relation("link", endpoints, "optical", "info", 120, ["sight"], ["caster"])
	endpoints.receiver = "missing"
	check("named_relation", link == ledger.relation("link") and link.endpoints.receiver == "a"
		and link.capacity_micro == 120 and link.controllers == ["caster"] and link.conditions == ["sight"]
		and not link.supplied and not link.suppressed and a.relations == ["link"] and light.relations == ["link"])
	check("missing_endpoint_atomic", ledger.create_relation("bad", endpoints, "optical", "info", 1, [], []) == null
		and light.relations == ["link"])


func test_accounts() -> void:
	var ledger := Ledger.new()
	for unit in Ledger.ACCOUNT_UNITS:
		var acct := ledger.open_account(unit, unit, 100)
		var other := "kinetic" if unit == "mana" else "mana"
		check("typed_account_" + unit, acct == ledger.account(unit)
			and not acct.reserve("op", other, 25) and acct.reserve("op", unit, 25)
			and not acct.spend("op", unit, 25) and not acct.reserve("op", unit, 25)
			and not acct.spend("excess", unit, 76) and acct.available_micro == 75
			and acct.commit("op") and not acct.commit("op") and not acct.release("op")
			and not acct.spend("op", unit, 25) and acct.available_micro == 75)
		check("release_and_spend_" + unit, acct.reserve("hold", unit, 75) and acct.release("hold")
			and not acct.commit("hold") and not acct.spend("hold", unit, 1)
			and not acct.release("hold") and not acct.spend("zero", unit, 0)
			and not acct.reserve("neg", unit, -1) and acct.spend("pay", unit, 75)
			and not acct.spend("pay", unit, 75) and acct.available_micro == 0
			and acct.transaction("op") == {"state":"committed", "amount_micro":25}
			and acct.transaction("hold") == {"state":"released", "amount_micro":75})
	check("reject_unknown_unit_and_duplicate_account", ledger.open_account("x", "energy", 100) == null
		and ledger.open_account("mana", "mana", 9999) == null)


func test_queue() -> void:
	var q := ChannelReceipt.TickQueue.new()
	var r := ChannelReceipt.new()
	check("reject_empty_envelope", not q.enqueue(r))
	r.receipt_id = "arrival"
	r.commit_tick = 11
	r.source = "front"
	r.receivers = ["stone"]
	r.capability = "front_propagation"
	r.channel = "contact"
	r.locality = {"point": Vector3.UP}
	r.facts = {"contacts": [{"u": .5}]}
	r.changes = {"outcome": "local_block"}
	r.account_refs = ["pressure"]
	check("enqueue_once", q.enqueue(r) and not q.enqueue(r))
	r.facts.contacts[0].u = 1.
	r.receivers[0] = "other"
	var first := q.drain()
	check("freeze_on_commit", first.size() == 1 and first[0].facts.contacts[0].u == .5
		and first[0].receivers == ["stone"] and first[0].changes.outcome == "local_block"
		and first[0].locality.point == Vector3.UP and first[0].account_refs == ["pressure"])
	check("drain_cannot_replay", not q.enqueue(r) and q.drain().is_empty())
	r.receipt_id = "other"
	check("distinct_id_same_tick", q.enqueue(r))
	r.commit_tick += 1
	check("new_tick_same_id", q.enqueue(r))
	r.commit_tick -= 1
	check("reject_stale_tick", not q.enqueue(r))
	var pending := q.drain()
	check("tick_rollover_keeps_order", pending.size() == 2 and pending[0].commit_tick == 11
		and pending[1].commit_tick == 12)


func test_specs() -> void:
	var medium := {"id":"ice", "kind":"material", "nature":"water", "state":"solid",
		"density_kg_m3":917., "presentation":"frost"}
	check("medium_nature_separate", Specs.load_spec("MediumProfile", medium).nature == "water")
	medium.kind = "effect"
	check("effect_rejects_mass", Specs.load_spec("MediumProfile", medium) == null)
	medium.erase("state")
	check("effect_rejects_density_alone", Specs.load_spec("MediumProfile", medium) == null)
	medium.erase("density_kg_m3")
	check("effect_profile", Specs.load_spec("MediumProfile", medium).density_kg_m3 == null)
	var form := {"id":"panel", "carrier":"SurfacePatch", "local_frame":"root", "sections":["left"],
		"anchors":["rim"], "fracture_template":"F08_panel_chunks"}
	var spec = Specs.load_spec("FormSpec", form)
	form.sections.append("left")
	check("form_owned_stations", spec.sections == ["left"] and Specs.load_spec("FormSpec", form) == null)
	var cap := {"id":"push", "inputs":{"impulse":"Vector3"}, "outputs":{"applied":"Vector3"},
		"provider":"front", "tariff_ref":"impulse", "account_units":["kinetic"], "receipt_channel":"contact"}
	check("typed_capability_ports", Specs.load_spec("CapabilitySpec", cap).outputs.applied == "Vector3")
	cap.price = 0
	check("reject_self_quote", Specs.load_spec("CapabilitySpec", cap) == null)
	cap.erase("price")
	cap.account_units = ["energy"]
	check("reject_untyped_charge", Specs.load_spec("CapabilitySpec", cap) == null)
	var art := {"id":"core", "scene":"res://art_kit/families/F01_core/F01_core.tscn", "reads":["AnchorPose"]}
	var path := "user://batch0_spec_test_%d.json" % OS.get_process_id()
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(art))
	file.close()
	check("load_json_presentation", Specs.load_json("PresentationSpec", path).reads == ["AnchorPose"])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	art.writes = ["impulse"]
	check("reject_presentation_writes", Specs.load_spec("PresentationSpec", art) == null)
	check("reject_missing_fields", Specs.load_spec("FormSpec", {"id":"solid"}) == null)


func test_resources() -> void:
	for folder in ["families/F01_core", "families/H07_anchor", "families/F08_open_veil",
			"families/F13_branch_net", "families/F16_sigil", "effects/X_infall_stream",
			"effects/X13_load_cracks", "effects/X_path_pulse"]:
		var id: String = folder.get_file()
		var packed = load("res://art_kit/%s/%s.tscn" % [folder, id])
		var scene: Node = packed.instantiate() if packed is PackedScene else null
		check("load_scene_" + id, scene != null)
		if scene:
			scene.free()


func test_delivery() -> void:
	var world := preload("res://world_law/hall_world.gd").new()
	root.add_child(world)
	var b := world.make_body("weight", Vector3.UP * 20., 2., Vector3.ONE, null, {"integrity":8., "poise":5.})
	b.gravity_scale = 0.
	b.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	b.linear_damp = 0.
	await physics_frame
	world.deliver(b, Vector3.UP * 4.)
	for i in 3: await physics_frame
	check("peaceful_lift_velocity", b.linear_velocity.is_equal_approx(Vector3.UP * 2.))
	check("peaceful_lift_integrity", b.get_meta("integrity") == 8. and b.get_meta("poise") == 5.
		and world.damage_events == 0)
	world.apply_structure_response(b, 3.)
	for i in 3: await physics_frame
	check("structure_only_no_second_force", b.linear_velocity.is_equal_approx(Vector3.UP * 2.)
		and b.get_meta("integrity") == 5. and b.get_meta("poise") == 2.)
	b.freeze = true
	check("frozen_body_no_delivery", not world.deliver(b, Vector3.RIGHT) and b.get_meta("integrity") == 5.)
	world.deliver(b, Vector3.RIGHT * 6., b.global_position, true)
	for i in 3: await physics_frame
	check("strike_breaks_before_impulse", b.get_meta("broken", false) and not b.freeze
		and is_equal_approx(b.linear_velocity.x, 3.) and b.get_meta("poise") == 0.)
	world.free()


func test_flight() -> void:
	var hall = preload("res://scenes/main.tscn").instantiate()
	root.add_child(hall)
	hall.pitch = .045
	hall.yaw = 0.
	for i in 48: await physics_frame
	var entry: Dictionary = hall.catalog.filter(func(e): return e.path.ends_with("/v1.json"))[0].duplicate(true)
	entry.trial.binding.execution_mode = "unregistered_test_provider"
	var before: float = hall.mana
	check("missing_proxy_before_charge", hall.cast_entry(entry) == null and hall.mana == before
		and hall.casts.is_empty() and "capability_gap" in hall.status)
	Arc.execution_proxies["test_observe_contact"] = ObserveContact
	entry.trial.binding.execution_mode = "test_observe_contact"
	var probe = hall.cast_entry(entry)
	var continued := false
	for i in 160:
		await physics_frame
		if not probe.front.observed.is_empty() and probe.active.has(entry.trial.binding.flight):
			continued = true
	check("proxy_contact_continues", continued and probe.exit_reason == "completed")
	check("no_legacy_settlement_for_proxy", probe.receipts.is_empty() and probe.channel_receipts.drain().is_empty()
		and probe.impulse > 0. and hall.world.damage_events == 0)
	Arc.execution_proxies.erase("test_observe_contact")
	entry.trial.binding.erase("execution_mode")
	var legacy = hall.cast_entry(entry)
	for i in 160: await physics_frame
	var receipts: Array = legacy.channel_receipts.drain()
	check("legacy_contact_finishes", legacy.receipts.size() == 1 and legacy.exit_reason == "completed"
		and legacy.events.any(func(e): return e.get("reason") == "contact"))
	check("legacy_committed_envelope", receipts.size() == 1 and receipts[0].facts.contact
		and receipts[0].changes.front_stopped and receipts[0].changes.applied_impulse_Ns.length() > 0.
		and hall.world.damage_events == 1)
	legacy.settle_first_contact(legacy.receipts.front())
	check("legacy_contact_replay", legacy.receipts.size() == 1 and legacy.channel_receipts.drain().is_empty()
		and hall.world.damage_events == 1)
	hall.shutdown_audio()
	for i in 16: await physics_frame
