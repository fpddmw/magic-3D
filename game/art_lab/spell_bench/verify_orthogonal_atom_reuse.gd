extends "readout_verifier.gd"

const Bench = preload("SpellBench.tscn")
const DSL = preload("res://art_kit/spells/dsl_spell_adapter.gd")
const Ice = preload("res://art_kit/families/F11_ice_pillar/ice_floe.gd")
const Thermal = preload("res://world_law/capabilities/thermal_exchange.gd")
const Cases := [
	["arc_pressure_front", "air", "arc_front", "realized_extent"],
	["arc_heat_front", "air", "arc_front", "realized_extent"],
	["arc_frost_front", "air", "arc_front", "realized_extent"],
	["radial_pressure_wave", "air", "radial_wave", "realized_extent"],
	["thermal_warm_pulse", "fire", "radial_wave", "realized_extent"],
	["guided_rock_volley", "rock", "body_cluster", "body_custody"],
	["guided_ice_volley", "ice", "body_cluster", "body_custody"],
	["guided_wood_volley", "wood", "body_cluster", "body_custody"],
	["freeze_water_surface", "ice", "surface_sheet", "phase_fraction"],
	["ward_load_barrier", "light", "open_veil", "support_pressure"],
	["gravity_horizon_ritual", "gravity", "core_orb", "compression_phase"],
	["gravity_horizon_ritual", "gravity", "optical_lens", "compression_phase"],
]

var _lanes := {}
var _mounted := {}
var _bench: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var bench = Bench.instantiate()
	_bench = bench
	root.add_child(bench)
	await ticks(4)
	var origin := Vector3(-8, 2, 1)
	var anchor := Vector3(0, 2, -8)
	for entry in [["qualified_rock", "rock"], ["qualified_ice", "ice"], ["qualified_wood", "wood"]]:
		var body: RigidBody3D = bench.world.make_body(entry[0], anchor + Vector3.RIGHT * .4, 4.0,
			Vector3.ONE * .26, null, {"world_id":entry[0]})
		body.gravity_scale = 0.0
		body.position.z += ["rock", "ice", "wood"].find(entry[1]) * .55
		var record = bench.world.ledger.create_world(entry[0], "fixture", body)
		record.components.medium_profile = entry[1]
		if entry[1] == "wood":
			Thermal.configure(record, 290.0, 1200.0)
		bench.world.ledger.issue_lot(entry[0], entry[0] + "/lot", entry[1], 4_000_000)
	bench.stage.readout_bus.published.connect(_on_packet)
	var runner_id: int = bench.runner.get_instance_id()
	var slot_ids: Array[int] = []
	for slot in bench.stage.form_pool.slots:
		slot_ids.append(slot.root.get_instance_id())
	var media := {}
	var forms := {}
	for row in Cases:
		var name: String = row[0]
		var label := "%s/%s" % [name, row[2]]
		var plan := DSL.compile_presentation(bench.session.document(name))
		var matching = plan.carrier_forms.filter(func(form): return form.kind == row[2] \
			and plan.medium_appearance[form.id].medium == row[1])
		expect(label + " composes its medium and carrier", not matching.is_empty())
		_lanes.clear()
		_mounted.clear()
		var point: Vector3 = bench.WATER_BED + Vector3.UP * .34 if row[2] == "surface_sheet" else anchor
		var aim := Vector3(7, 2, 0)
		var overrides := {"origin":origin, "get/anchor":anchor, "get_ice/anchor":anchor, "get_wood/anchor":anchor}
		var mana_before: int = bench.world.ledger.account(bench.MANA_ID).available_micro
		var opened: bool = bench.session.start(bench.session.document(name), origin, aim,
			{"locus":point, "override_loci":overrides})
		expect(label + " admitted on shared runner", opened)
		if bench.session.profile.get("sustain_mode") == "charge_release":
			bench.session.release_when_ready(1.0)
		for frame in 410:
			if not bench.runner.running:
				break
			if (row[2] in ["open_veil", "core_orb", "optical_lens", "surface_sheet"] or name == "thermal_warm_pulse") and frame == 80:
				bench.runner.request_release()
			await physics_frame
		var samples: Array = _lanes.get(StringName(row[3]), [])
		var active := samples.any(_realized.bind(String(row[2]), String(row[1])))
		expect(label + " real capability readout leases the matching carrier", active and _mounted.has(StringName(row[2])))
		if row[2] == "body_cluster":
			expect(label + " projects the admitted bodies", samples.any(func(packet): return packet.phase == "project" and not packet.bodies.is_empty()))
		expect(label + " paid and retired", not bench.runner.running and not bench.stage.cast_active \
			and bench.world.ledger.account(bench.MANA_ID).available_micro < mana_before and balanced(bench.world))
		expect(label + " reuses pools", pool_intact(bench.stage))
		if active and not matching.is_empty():
			media[row[1]] = true
			forms[row[2]] = true
		await ticks(36)
	var same: bool = bench.runner.get_instance_id() == runner_id
	for index in slot_ids.size():
		same = same and bench.stage.form_pool.slots[index].root.get_instance_id() == slot_ids[index]
	expect("one runner and same 40 native carrier roots across casts", same)
	expect("four media and four independent forms realized", media.size() >= 4 and forms.size() >= 4)
	expect("one shared unit ice bake", Ice.bake_count == 1)
	var metrics := {"media":media.keys(), "forms":forms.keys(), "carrier_slots":bench.stage.form_pool.allocated_slots,
		"pool_misses":bench.stage.form_pool.pool_misses, "effect_pool_misses":bench.stage.effect_pool.pool_misses,
		"ice_bakes":Ice.bake_count, "runtime_allocations_during_cast":bench.stage.runtime_allocations_during_cast}
	bench.free()
	await process_frame
	finish("ORTHOGONAL ATOM REUSE", metrics)


func _on_packet(kind: StringName, packet: Dictionary) -> void:
	if not _lanes.has(kind):
		_lanes[kind] = []
	_lanes[kind].append(packet)
	for slot in _bench.stage.form_pool.slots:
		if slot.leased and not slot.settled and slot.atom_state != &"transitioning":
			_mounted[slot.kind] = true


func _realized(packet: Dictionary, form: String, medium: String) -> bool:
	match form:
		"arc_front": return not packet.segment_states.is_empty()
		"radial_wave": return packet.radius_m > 0.0
		"surface_sheet": return packet.fraction > 0.0
		"body_cluster": return packet.medium == medium and packet.bodies.size() > 0
		"open_veil": return packet.active
		_: return packet.radius_m >= 0.0
