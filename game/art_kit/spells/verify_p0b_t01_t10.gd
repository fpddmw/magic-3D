extends SceneTree
## End-to-end headless gate for P0b + P0d + GS1-WL:
## Explicitly asserts P0-T01 .. P0-T10 on real WorldLaw + Jolt + SpellStage + StyleLightRig/CameraRig/Audio.

const Hall = preload("res://world_law/hall_world.gd")
const Ledger = preload("res://world_law/world_ledger.gd")
const Flow = preload("res://world_law/capabilities/material_flow.gd")
const Phase = preload("res://world_law/capabilities/phase_change.gd")
const Thermal = preload("res://world_law/capabilities/thermal_exchange.gd")
const Pool = preload("res://world_law/proxies/water_pool_proxy.gd")
const Solid = preload("res://world_law/proxies/rigid_proxy.gd")
const Session = preload("res://art_lab/admitted_spell_session.gd")
const Stage = preload("res://art_kit/spells/spell_stage.gd")
const Bus = preload("res://art_kit/spells/spell_readout_bus.gd")
const Spec = preload("res://art_kit/spells/spell_presentation_spec.gd")
const Media = preload("res://art_kit/spells/medium_material_library.gd")
const Audio = preload("res://art_kit/spells/spell_audio_player.gd")
const Mixer = preload("res://art_kit/environment/S14.gd")
const LightRigScene = preload("res://art_kit/lighting/StyleLightRig.tscn")
const CameraRigScene = preload("res://art_kit/lighting/StyleCameraRig.tscn")

var _checks := {}
var _report := {}


func _initialize() -> void:
	_run.call_deferred()


func _assert_gate(gate_id: String, label: String, ok: bool, detail: Variant = null) -> void:
	var key := "%s/%s" % [gate_id, label]
	_checks[key] = ok
	if not ok:
		printerr("FAIL ", key, " | ", detail)


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _mass_error(book: Ledger) -> int:
	var err := 0
	for entry: Dictionary in book.lot_balances().values():
		err = maxi(err, absi(int(entry.issued_mg) - int(entry.balance_mg)))
	return err


func _build_stage_fixture() -> Dictionary:
	var container := Node3D.new()
	root.add_child(container)
	var world := Hall.new()
	container.add_child(world)
	var lights := LightRigScene.instantiate()
	container.add_child(lights)
	var cam_rig := CameraRigScene.instantiate()
	container.add_child(cam_rig)
	cam_rig.camera.make_current()
	var stage := Stage.new()
	container.add_child(stage)
	stage.warmup_pools()
	stage.bind_environment(lights, cam_rig)
	var queue := ChannelReceipt.TickQueue.new()
	world.ledger.open_account("mana_main", "mana", 900_000_000)
	var session := Session.new()
	world.add_child(session)
	session.mount(world, stage, queue, "mana_main")
	return {"root": container, "world": world, "lights": lights, "cam_rig": cam_rig,
		"stage": stage, "queue": queue, "session": session}


func _teardown_fixture(fx: Dictionary) -> void:
	fx.root.free()
	await _ticks(2)


## P0-T01: Same DAG cast twice in the same frame -> isolated by phenomenon_id without crosstalk.
func _test_p0_t01() -> void:
	var fx := _build_stage_fixture()
	var session: Session = fx.session
	var stage: Stage = fx.stage
	var dag := session.document("arc_pressure_front")

	var ok_a := session.start(dag, Vector3(-5.0, 0.5, 2.0), Vector3(-5.0, 0.5, -4.0), {"cast_id": "dual_a", "phenomenon_id": "phen_dual_a"})
	var phen_a := session.last_phenomenon_id
	var gen_a := session.last_phenomenon_generation
	var ok_b := session.start(dag, Vector3(5.0, 0.5, 2.0), Vector3(5.0, 0.5, -4.0), {"cast_id": "dual_b", "phenomenon_id": "phen_dual_b"})
	var phen_b := session.last_phenomenon_id
	var gen_b := session.last_phenomenon_generation

	_assert_gate("P0-T01", "same_frame_dual_cast_accepted",
		ok_a and ok_b and phen_a != phen_b and gen_a != gen_b and session.active_cast_ids().size() == 2)

	session.release_when_ready(0.0, "dual_a")
	session.release_when_ready(0.0, "dual_b")
	for i in 26:
		await physics_frame
		session.advance(1.0 / 60.0)

	var ext_a := stage.readout_bus.latest_for_phenomenon(StringName(phen_a), &"realized_extent")
	var ext_b := stage.readout_bus.latest_for_phenomenon(StringName(phen_b), &"realized_extent")
	var leased_arcs: Array = []
	for slot in stage.form_pool.slots:
		if slot.leased and slot.kind == &"arc_front":
			leased_arcs.append(slot)
	_assert_gate("P0-T01", "snapshots_and_carriers_isolated_by_phenomenon_id",
		not ext_a.is_empty() and not ext_b.is_empty()
		and ext_a.center.x < -3.0 and ext_b.center.x > 3.0
		and leased_arcs.size() == 2
		and leased_arcs[0].owner_phenomenon_id != leased_arcs[1].owner_phenomenon_id
		and leased_arcs[0].lease_id != leased_arcs[1].lease_id,
		[ext_a, ext_b, leased_arcs.size()])
	_report["P0-T01"] = {"phen_a": phen_a, "phen_b": phen_b, "leased_arcs": leased_arcs.size()}
	await _teardown_fixture(fx)


## P0-T02: Retiring Cast A never resets active Cast B or climate phenomenon light/camera/LPF/carrier.
func _test_p0_t02() -> void:
	var fx := _build_stage_fixture()
	var stage: Stage = fx.stage
	var lights = fx.lights
	var cam_rig = fx.cam_rig
	var base_moon: float = lights.moonlight.light_energy

	var forms := [
		{"id": &"front_step", "step_id": &"front_step", "kind": &"arc_front",
			"readouts": [&"realized_extent"], "width_m": 2.0, "arc_mix": 0.6, "axis": "", "layout": "arc"},
		{"id": &"core_step", "step_id": &"core_step", "kind": &"core_orb",
			"readouts": [&"compression_phase"], "width_m": 1.6, "arc_mix": 0.6, "axis": "", "layout": "ring"},
	]
	var plan := Spec.create(&"t02_plan", {Bus.CAST_SCOPE: Media.appearance("gravity")}, forms,
		{Bus.CAST_SCOPE: {"light": {"active": &"takeover"}}}, {"sustain_mode": "sustained_channel",
			"tier": 3, "min_commit_s": 0.0, "max_channel_s": 4.0}, true)

	stage.begin_presentation(plan, &"cast_A", &"phen_A")
	var gen_a := stage.last_phenomenon_generation
	stage.begin_presentation(plan, &"cast_B", &"phen_B")
	var gen_b := stage.last_phenomenon_generation

	for pair in [["cast_A", "phen_A", gen_a, Vector3(-3, 1, 0), 0.45], ["cast_B", "phen_B", gen_b, Vector3(3, 1, 0), 0.90]]:
		stage.push_readout(&"cast_lifecycle", {"cast_id": pair[0], "phenomenon_id": pair[1],
			"phenomenon_generation": pair[2], "step_id": Bus.CAST_SCOPE, "stage": "omen",
			"progress": 0.6, "reserve_ratio": 0.6, "charge_ready": true})
		stage.push_readout(&"realized_extent", {"cast_id": pair[0], "phenomenon_id": pair[1],
			"phenomenon_generation": pair[2], "step_id": "front_step", "radius_m": 2.2,
			"center": pair[3], "pose": Transform3D(Basis.IDENTITY, pair[3])})
		var comp := Bus.compression_sample(120_000_000, 2.5, 220_000.0, 6, 18.0)
		var comp_mut := {}
		comp_mut.assign(comp)
		comp_mut.merge({"cast_id": pair[0], "phenomenon_id": pair[1], "phenomenon_generation": pair[2],
			"step_id": "core_step", "position": pair[3], "redshift_quench": pair[4]}, true)
		stage.push_readout(&"compression_phase", comp_mut)

	for i in 30:
		stage.advance(1.0 / 60.0)

	var cutoff_both := Audio.cutoff_hz()
	# Now Cast A completes and exits!
	stage.push_readout(&"cast_lifecycle", {"cast_id": "cast_A", "phenomenon_id": "phen_A",
		"phenomenon_generation": gen_a, "step_id": Bus.CAST_SCOPE, "stage": "completed",
		"progress": 1.0, "reserve_ratio": 1.0, "charge_ready": true})
	for i in 10:
		stage.advance(1.0 / 60.0)

	var slot_b := stage.form_pool.find(&"front_step", null, &"phen_B")
	_assert_gate("P0-T02", "cast_a_exit_preserves_cast_b_carrier_light_camera_and_lpf",
		stage.cast_active
		and slot_b != null and slot_b.root.visible and is_equal_approx(slot_b.root.scale.x, 1.0)
		and lights.spell_light.visible and lights.spell_light.light_energy > 0.1
		and lights.moonlight.light_energy < base_moon * 0.9
		and is_equal_approx(cam_rig.current_pitch_degrees(), 35.0)
		and Audio.cutoff_hz() < 1500.0 and Mixer.requests.size() >= 1,
		[cutoff_both, Audio.cutoff_hz(), cam_rig.current_pitch_degrees(), lights.spell_light.light_energy])

	# Verify Cast A carrier transitions WITHOUT 0.46s root scale shrinking!
	var a_scaled_down := false
	for slot in stage.form_pool.slots:
		if slot.leased and not slot.root.scale.is_equal_approx(Vector3.ONE):
			a_scaled_down = true
	_assert_gate("P0-T02", "zero_046s_uniform_root_scale_on_retire", not a_scaled_down)

	# Now Cast B also completes -> baseline environment restores!
	stage.push_readout(&"cast_lifecycle", {"cast_id": "cast_B", "phenomenon_id": "phen_B",
		"phenomenon_generation": gen_b, "step_id": Bus.CAST_SCOPE, "stage": "completed",
		"progress": 1.0, "reserve_ratio": 1.0, "charge_ready": true})
	for i in 45:
		stage.advance(1.0 / 60.0)
	_assert_gate("P0-T02", "final_phenomenon_exit_restores_baseline",
		not stage.cast_active
		and not lights.spell_light.visible and is_equal_approx(lights.moonlight.light_energy, base_moon)
		and is_equal_approx(cam_rig.current_pitch_degrees(), 52.5)
		and is_equal_approx(Audio.cutoff_hz(), 20000.0))
	_report["P0-T02"] = {"cutoff_during_b_hz": cutoff_both, "restored_cutoff_hz": Audio.cutoff_hz()}
	await _teardown_fixture(fx)


## P0-T03: Persistent world_id + generation entity outlives cast_id and responds to C10/C16/C21.
func _test_p0_t03() -> void:
	var fx := _build_stage_fixture()
	var stage: Stage = fx.stage
	var forms := [
		{"id": &"sheet", "step_id": &"sheet", "kind": &"surface_sheet",
			"readouts": [&"phase_fraction"], "width_m": 2.0, "arc_mix": 0.6, "axis": "", "layout": "arc"},
		{"id": &"solid", "step_id": &"solid", "kind": &"solid_accretion",
			"readouts": [&"solid_establishment"], "width_m": 1.0, "arc_mix": 0.6, "axis": "", "layout": "arc"},
	]
	var plan := Spec.create(&"t03_plan", {Bus.CAST_SCOPE: Media.appearance("ice")}, forms,
		{Bus.CAST_SCOPE: {}}, {"sustain_mode": "instant", "tier": 2, "min_commit_s": 0.0, "max_channel_s": 1.0}, false)

	stage.begin_presentation(plan, &"cast_origin", &"phen_origin")
	var bed := Vector3(2.0, -0.35, -1.0)
	stage.push_readout(&"phase_fraction", {"cast_id": "cast_origin", "phenomenon_id": "phen_origin",
		"step_id": "sheet", "world_id": "canal_ice_01", "world_generation": 1,
		"fraction": 1.0, "bed": bed, "footprint": Vector3(2.5, 0.35, 2.0), "waterline_y": 0.0})
	stage.push_readout(&"solid_establishment", {"cast_id": "cast_origin", "phenomenon_id": "phen_origin",
		"step_id": "solid", "world_id": "spear_01", "world_generation": 2, "medium": "ice",
		"provenance_mode": "arcane_creation", "anchor_mode": "airborne_custody",
		"mass_mg": 12_000_000, "envelope_min": Vector3(-0.1, 0.0, -0.1),
		"envelope_max": Vector3(0.1, 0.8, 0.1), "center_of_mass": Vector3(0.0, 0.4, 0.0),
		"base_position": Vector3(-2.0, 1.0, 0.0)})
	stage.advance(0.1)

	# Complete and close original cast completely!
	stage.push_readout(&"cast_lifecycle", {"cast_id": "cast_origin", "phenomenon_id": "phen_origin",
		"step_id": Bus.CAST_SCOPE, "stage": "completed", "progress": 1.0, "reserve_ratio": 1.0, "charge_ready": true})
	stage.advance(0.2)
	_assert_gate("P0-T03", "world_entities_survive_after_cast_closed",
		not stage.cast_active and stage.active_phenomenon_ids().is_empty()
		and not stage.world_entity_binding(&"canal_ice_01").is_empty()
		and not stage.world_entity_binding(&"spear_01").is_empty()
		and stage.form_pool.has_sheet_at(bed))

	# 1) Secondary custody re-grab & release (C16 -> C09) with NO cast_id:
	stage.push_readout(&"body_custody", {"world_id": "spear_01", "world_generation": 2,
		"medium": "ice", "phase": "guide", "locus": Vector3(-2.0, 1.5, 0.0),
		"aim": Vector3(0.0, 1.5, -4.0), "bodies": [Vector3(-2.0, 1.5, 0.0)]})
	stage.push_readout(&"body_custody", {"world_id": "spear_01", "world_generation": 2,
		"medium": "ice", "phase": "release", "locus": Vector3(-1.5, 1.5, -1.0),
		"aim": Vector3(0.0, 1.5, -4.0), "bodies": []})

	# 2) Stale generation (generation=1 < 2) rejected!
	stage.push_readout(&"body_custody", {"world_id": "spear_01", "world_generation": 1,
		"medium": "ice", "phase": "guide", "locus": Vector3.ZERO, "aim": Vector3.FORWARD, "bodies": [Vector3.ZERO]})

	# 3) Post-cast collision fracture (C10) on canal_ice_01:
	var detach_before: int = stage.readout_presentation().detach_events
	stage.push_readout(&"structural_detach", {"world_id": "canal_ice_01", "world_generation": 1,
		"tier": "loose", "position": bed + Vector3(0, 0.35, 0), "size_m": 0.4,
		"weakening_factor": 1.0, "shard_ids": ["canal_ice_01/ice/0", "canal_ice_01/ice/1"]})

	# 4) Post-cast melt (C21) recycles canal_ice_01 sheet:
	stage.push_readout(&"phase_fraction", {"world_id": "canal_ice_01", "world_generation": 1,
		"fraction": 0.0, "bed": bed, "footprint": Vector3(2.5, 0.35, 2.0)})
	for i in 30:
		stage.advance(1.0 / 60.0)

	_assert_gate("P0-T03", "post_cast_regrab_fracture_melt_and_generation_guard",
		stage.world_entity_binding(&"spear_01").custody_updates == 2
		and stage._presenter.stale_world_events_dropped == 1
		and int(stage.readout_presentation().detach_events) == detach_before + 1
		and not stage.world_entity_binding(&"canal_ice_01/ice/0").is_empty()
		and not stage.form_pool.has_sheet_at(bed))
	_report["P0-T03"] = {"detach_events": stage.readout_presentation().detach_events, "stale_world_drops": stage._presenter.stale_world_events_dropped}
	await _teardown_fixture(fx)


## P0-T04: lease_id + lease_generation intercepts stale delayed events across all 3 pools.
func _test_p0_t04() -> void:
	var fx := _build_stage_fixture()
	var stage: Stage = fx.stage
	var audio: Audio = stage.get_node("SpellAudio")
	var air_med := Media.appearance("air")
	var ice_med := Media.appearance("ice")

	# 1) FormCarrierPool lease generation guard:
	var old_form := stage.form_pool.bind_lease(&"arc_front", &"slash_1", &"step_1", Vector3(-3, 1, 0), &"phen_old", 1)
	stage.form_pool.settle_lease(old_form)
	var new_form := stage.form_pool.bind_lease(&"arc_front", &"slash_2", &"step_2", Vector3(4, 2, 0), &"phen_new", 2)
	var stale_form_sample := stage.form_pool.sample_lease(old_form, &"realized_extent",
		{"pose": Transform3D(Basis.IDENTITY, Vector3(-99, 0, 0)), "radius_m": 9.0, "segment_states": []}, air_med)
	var stale_form_retire := stage.form_pool.transition_lease(old_form)
	var live_slot := stage.form_pool.validate_lease(new_form)

	# 2) LifecycleEffectPool lease generation guard:
	var old_eff := stage.effect_pool.guide(&"step_1", Vector3(-3, 0, 0), 2.0, air_med, 0, 0.5, false, &"phen_old", 1)
	var eff_slot := stage.effect_pool.slots[int(old_eff.lease_id)]
	stage.effect_pool._release(eff_slot)
	var new_eff := stage.effect_pool.guide(&"step_2", Vector3(6, 0, 0), 2.5, ice_med, 0, 0.8, false, &"phen_new", 2)
	var stale_eff_upd := stage.effect_pool.update_lease(old_eff, Vector3(-88, 0, 0), 0.1)
	var stale_eff_ret := stage.effect_pool.retire_lease(old_eff)
	var live_eff_slot := stage.effect_pool.validate_lease(new_eff)

	# 3) AudioPool lease generation guard:
	var old_voice := audio.play_leased_cue(&"impact", &"impact", &"earth", Vector3(-2, 0, 0), &"phen_old", 1)
	audio.stop_voice_lease(old_voice)
	var new_voice := audio.play_leased_cue(&"launch", &"launch", &"water_ice", Vector3(5, 0, 0), &"phen_new", 2)
	var stale_voice_mod := audio.modulate_voice_lease(old_voice, -40.0, 0.5)
	var stale_voice_stop := audio.stop_voice_lease(old_voice)
	var live_voice_slot := audio.validate_voice_lease(new_voice)

	_assert_gate("P0-T04", "stale_lease_generations_rejected_across_form_effect_and_audio_pools",
		int(old_form.lease_id) == int(new_form.lease_id)
		and int(new_form.lease_generation) == int(old_form.lease_generation) + 1
		and not stale_form_sample and not stale_form_retire
		and live_slot != null and live_slot.root.global_position.is_equal_approx(Vector3(4, 2, 0))
		and not stale_eff_upd and not stale_eff_ret
		and live_eff_slot != null and live_eff_slot.node.global_position.x > 5.5 and not live_eff_slot.retiring
		and not stale_voice_mod and not stale_voice_stop
		and live_voice_slot != null and is_equal_approx(live_voice_slot.player.pitch_scale, 1.0)
		and stage.form_pool.dropped_stale_events >= 2
		and stage.effect_pool.dropped_stale_events >= 2
		and audio.dropped_stale_events >= 2)
	_report["P0-T04"] = {
		"form_stale_drops": stage.form_pool.dropped_stale_events,
		"effect_stale_drops": stage.effect_pool.dropped_stale_events,
		"audio_stale_drops": audio.dropped_stale_events,
	}
	await _teardown_fixture(fx)


## P0-T05: Duplicate event_id triggers one-shot D feedback only once; continuous updates never drop frames.
func _test_p0_t05() -> void:
	var fx := _build_stage_fixture()
	var stage: Stage = fx.stage
	var detach_pkt := {
		"event_id": "receipt_detach_001",
		"world_id": "pillar_west",
		"tier": "mortared_stone",
		"position": Vector3(1.0, 0.5, 0.0),
		"size_m": 0.5,
		"weakening_factor": 1.0,
	}
	var first_ok := stage.push_readout(&"structural_detach", detach_pkt)
	var dup_1 := stage.push_readout(&"structural_detach", detach_pkt)
	var dup_2 := stage.push_readout(&"structural_detach", detach_pkt)

	var stream_accepted := 0
	var same_bed := Vector3(0.0, -0.3, 0.0)
	for i in 12:
		var frac := float(i + 1) / 12.0
		if stage.push_readout(&"phase_fraction", {"phenomenon_id": "stream_test", "world_id": "pool_stream",
				"fraction": frac, "bed": same_bed, "footprint": Vector3(2.0, 0.3, 2.0)}):
			stream_accepted += 1

	_assert_gate("P0-T05", "event_id_deduplicates_oneshot_while_continuous_stream_keeps_every_frame",
		first_ok and not dup_1 and not dup_2
		and stage.readout_bus.duplicate_event_drops == 2
		and int(stage.readout_presentation().detach_events) == 1
		and stream_accepted == 12
		and is_equal_approx(stage.readout_bus.latest(&"phase_fraction").fraction, 1.0))
	_report["P0-T05"] = {"duplicate_event_drops": stage.readout_bus.duplicate_event_drops, "continuous_frames_accepted": stream_accepted}
	await _teardown_fixture(fx)


## P0-T06: Continuous solid establishment 5-way consistency (deducted mg / mass / COM & inertia / collider / C01 visual)
##         at arbitrary continuous cutoff, headroom block, and dry-source cap + zero pre-cut toggles.
func _test_p0_t06() -> void:
	var fx := _build_stage_fixture()
	var world: Hall = fx.world
	var stage: Stage = fx.stage
	var flow := Flow.new(world.ledger)

	var init_water_mg := 300_000_000
	var pool := Pool.new()
	pool.configure(flow, "t06_pool", init_water_mg, Vector2(2.0, 2.0))
	world.add_child(pool)
	world.ledger.issue_lot("t06_pool", "t06_water", "water", init_water_mg)

	var solid := Solid.new()
	solid.begin_continuous_establishment(world.ledger, "t06_ice_column", "manifested", "ice", {
		"provenance_mode": "advected_gather",
		"anchor_mode": "ground_rooted",
		"growth_axis_local": Vector3.UP,
		"cross_section_m": Vector2(0.36, 0.36),
		"max_length_m": 2.0,
		"source_ids": ["t06_pool"],
		"flow_helper": flow,
	})
	solid.position = Vector3(0.0, 0.0, 0.0)
	world.add_child(solid)
	await _ticks(2)

	# Grow for 7 arbitrary fractional steps (~0.37 s) and interrupt mid-growth!
	var snap := {}
	for i in 7:
		snap = solid.step_continuous_establishment(14_285_714, "t06", stage.readout_bus, {"phenomenon_id": "phen_t06"})
	solid.finish_continuous_establishment(true, Vector3.ZERO, stage.readout_bus, {"phenomenon_id": "phen_t06"})
	await _ticks(2)

	var deducted_mg := init_water_mg - pool.total_liquid_mg()
	var expected_len := float(snap.mass_mg) / (Pool.ICE_DENSITY_MG_M3 * 0.36 * 0.36)
	var expected_com := Vector3(0.0, expected_len * 0.5, 0.0)
	var col_aabb := solid.collider_local_aabb()
	var vis_slot := stage.form_pool.find(&"t06_ice_column", null, &"", &"t06_ice_column")
	var vis_aabb := stage.form_pool.solid_local_aabb(vis_slot)

	# Jolt raycast just below vs just above established top:
	var space := world.get_world_3d().direct_space_state
	var ray_below := PhysicsRayQueryParameters3D.create(Vector3(-1.0, expected_len * 0.85, 0.0), Vector3(1.0, expected_len * 0.85, 0.0))
	var ray_above := PhysicsRayQueryParameters3D.create(Vector3(-1.0, expected_len + 0.06, 0.0), Vector3(1.0, expected_len + 0.06, 0.0))

	_assert_gate("P0-T06", "five_way_cutoff_consistency_and_zero_precut_toggles",
		deducted_mg == snap.mass_mg
		and is_equal_approx(solid.mass, float(snap.mass_mg) / 1.0e6)
		and solid.center_of_mass.distance_to(expected_com) < 1.0e-4
		and solid.inertia.length() > 1.0e-5
		and col_aabb.position.distance_to(vis_aabb.position) < 1.0e-4
		and col_aabb.size.distance_to(vis_aabb.size) < 1.0e-4
		and space.intersect_ray(ray_below).get("collider") == solid
		and space.intersect_ray(ray_above).is_empty()
		and solid.pre_cut_visibility_toggles == 0
		and snap.part_count == 1
		and _mass_error(world.ledger) == 0,
		[deducted_mg, snap.mass_mg, expected_len, col_aabb, vis_aabb])
	_report["P0-T06"] = {"established_mg": snap.mass_mg, "cutoff_length_m": expected_len, "pre_cut_toggles": solid.pre_cut_visibility_toggles}
	await _teardown_fixture(fx)


## P0-T07: Three fault classes emit distinct diagnostic codes & messages (never silent).
func _test_p0_t07() -> void:
	var fx := _build_stage_fixture()
	var stage: Stage = fx.stage
	stage.diagnostics.clear()

	var d1 := stage.validate_atom_dispatch({
		"atom_id": &"atom.C16",
		"carrier_kind": &"body_cluster",
		"state_kind": &"FlowState",
		"medium": "mud",
		"required_readouts": [&"body_custody"],
		"provided_readouts": [&"body_custody"],
	})
	var d2 := stage.validate_atom_dispatch({
		"atom_id": &"atom.C01",
		"carrier_kind": &"solid_accretion",
		"state_kind": &"SolidState",
		"medium": "ice",
		"required_readouts": [&"realized_extent", &"solid_establishment"],
		"provided_readouts": [&"realized_extent"],
	})
	var d3 := stage.validate_atom_dispatch({
		"atom_id": &"atom.C03",
		"carrier_kind": &"fluid_ribbon",
		"state_kind": &"FlowState",
		"medium": "mud",
		"world_capability": &"viscoplastic_mud_proxy_p2",
		"required_readouts": [&"flow_transfer", &"realized_extent"],
		"provided_readouts": [&"flow_transfer", &"realized_extent"],
	})
	# Also verify non-E01..E08/E16 atom succeeds WITHOUT cast_lifecycle!
	var ok_castless := stage.validate_atom_dispatch({
		"atom_id": &"atom.C20",
		"carrier_kind": &"surface_sheet",
		"state_kind": &"PhaseState",
		"medium": "ice",
		"world_capability": &"phase_change",
		"required_readouts": [&"phase_fraction"],
		"provided_readouts": [&"phase_fraction"],
	})

	_assert_gate("P0-T07", "three_distinct_diagnostic_codes_and_non_silent_messages",
		not d1.ok and d1.code == &"incompatible_carrier_appearance"
		and not d2.ok and d2.code == &"missing_required_readout"
		and not d3.ok and d3.code == &"world_capability_unimplemented"
		and d1.message != d2.message and d2.message != d3.message and d1.message != d3.message
		and stage.diagnostics.size() == 3
		and ok_castless.ok)
	_report["P0-T07"] = {"codes": [d1.code, d2.code, d3.code]}
	await _teardown_fixture(fx)


## P0-T08: Deliberate visual/particle pool saturation logs pool_miss gracefully without altering WorldLaw physics.
func _test_p0_t08() -> void:
	var fx := _build_stage_fixture()
	var world: Hall = fx.world
	var stage: Stage = fx.stage
	var flow := Flow.new(world.ledger)

	# Saturate all 4 arc_front slots and all 16 spark slots + overflow!
	var air_med := Media.appearance("air")
	for i in 7:
		stage.form_pool.bind_lease(&"arc_front", StringName("sat_%d" % i), &"step", Vector3(i, 1, 0), StringName("sat_p_%d" % i), i + 1)
	for i in 22:
		stage.effect_pool.atom(&"ice_shatter", Vector3(0, 1, 0), Vector3.UP, air_med, 1.0, &"sat_eff", 1)

	# Run real WorldLaw freeze & rigid body collision while pools are saturated:
	var cap_mg := 91_700_000
	var pool := Pool.new()
	pool.configure(flow, "t08_pool", cap_mg, Vector2(1.0, 1.0))
	world.add_child(pool)
	world.ledger.issue_lot("t08_pool", "t08_water", "water", cap_mg)
	world.ledger.open_account("t08_sink", "thermal_J", cap_mg * Phase.FUSION_UJ_PER_MG)
	var res := Phase.apply_thermal_flux(flow, "t08_pool", "t08_sink", "t08_freeze",
		-cap_mg * Phase.FUSION_UJ_PER_MG, Vector3.INF, INF, stage.readout_bus, {"phenomenon_id": "t08_phen"})
	await _ticks(2)
	var ray := PhysicsRayQueryParameters3D.create(Vector3(0, 0.5, 0), Vector3(0, -0.2, 0))
	var hit := world.get_world_3d().direct_space_state.intersect_ray(ray)

	_assert_gate("P0-T08", "pool_exhaustion_graceful_degradation_preserves_world_physics",
		stage.form_pool.pool_misses == 3 and stage.effect_pool.pool_misses == 6
		and not stage.form_pool.degradation_log.is_empty()
		and not stage.effect_pool.degradation_log.is_empty()
		and res.status == "committed" and pool.total_ice_mg() == cap_mg
		and hit.get("collider") == pool and _mass_error(world.ledger) == 0)
	_report["P0-T08"] = {"form_pool_misses": stage.form_pool.pool_misses, "effect_pool_misses": stage.effect_pool.pool_misses}
	await _teardown_fixture(fx)


## P0-T09: Zero new expensive resources during cast & P50/P95/P99/Max frame-time telemetry.
func _test_p0_t09() -> void:
	var fx := _build_stage_fixture()
	var world: Hall = fx.world
	var stage: Stage = fx.stage
	var session: Session = fx.session
	var flow := Flow.new(world.ledger)

	var cap_mg := 366_800_000
	var pool := Pool.new()
	pool.configure(flow, "t09_pool", cap_mg, Vector2(2.0, 2.0))
	pool.configure_subgrid(4, 4)
	pool.warmup_subgrid()
	pool.position = Vector3(0.0, -0.10, -2.0)
	world.add_child(pool)
	world.ledger.issue_lot("t09_pool", "t09_water", "water", cap_mg)
	await _ticks(2)

	var baseline_nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var dag_arc := session.document("arc_pressure_front")
	var dag_freeze := session.document("freeze_water_surface")
	var ok1 := session.start(dag_arc, Vector3(-3.0, 0.5, 1.0), Vector3(3.0, 0.5, 1.0), {"cast_id": "t09_arc"})
	var ok2 := session.start(dag_freeze, Vector3(0.0, 0.5, 0.0), Vector3(0.0, 0.0, -2.0), {"cast_id": "t09_freeze"})

	var step_ms: Array[float] = []
	var peak_node_delta := 0
	for i in 120:
		var t0 := Time.get_ticks_usec()
		await physics_frame
		session.advance(1.0 / 60.0)
		var dt_ms := float(Time.get_ticks_usec() - t0) / 1000.0
		step_ms.append(dt_ms)
		var cur_nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
		peak_node_delta = maxi(peak_node_delta, cur_nodes - baseline_nodes)

	step_ms.sort()
	var n := step_ms.size()
	var p50 := step_ms[int(n * 0.50)]
	var p95 := step_ms[int(n * 0.95)]
	var p99: float = step_ms[mini(n - 1, int(n * 0.99))]
	var pmax: float = step_ms[n - 1]

	_assert_gate("P0-T09", "new_expensive_resources_during_cast_is_zero_and_frame_budget_measured",
		ok1 and ok2
		and stage.new_expensive_resources_during_cast == 0
		and stage.runtime_allocations_during_cast == 0
		and peak_node_delta == 0
		and p50 < 14.7)
	_report["P0-T09"] = {
		"new_expensive_resources_during_cast": stage.new_expensive_resources_during_cast,
		"peak_engine_node_delta": peak_node_delta,
		"frame_ms_p50": snappedf(p50, 0.001),
		"frame_ms_p95": snappedf(p95, 0.001),
		"frame_ms_p99": snappedf(p99, 0.001),
		"frame_ms_max": snappedf(pmax, 0.001),
	}
	await _teardown_fixture(fx)


## P0-T10: All-source zero-cast_id reuse (cast / passive aura / terrain / climate)
##         & stock-exhaustion hard caps (2mm wet film, clean stone rain m_earth=0, firewood m_fuel=0).
func _test_p0_t10() -> void:
	var fx := _build_stage_fixture()
	var world: Hall = fx.world
	var stage: Stage = fx.stage
	var flow := Flow.new(world.ledger)
	var heat := Thermal.new(flow)

	# Part A: Equal cooling flux (-DeltaQ) from 4 sources drives identical WorldLaw + SpellStage C20/A13!
	var sources := [
		{"id": "src_cast", "cast_id": "cast_freeze_eq", "phen": "phen_cast_eq", "kind": "active_cast", "x": -6.0},
		{"id": "src_aura", "cast_id": "", "phen": "phen_aura_eq", "kind": "passive_aura", "x": -2.0},
		{"id": "src_terrain", "cast_id": "", "phen": "phen_terrain_eq", "kind": "terrain_source", "x": 2.0},
		{"id": "src_climate", "cast_id": "", "phen": "phen_climate_eq", "kind": "anomalous_climate", "x": 6.0},
	]
	var bill_mg := 45_850_000 # exact 5 cm over 1 m^2
	var bill_uJ := bill_mg * Phase.FUSION_UJ_PER_MG
	var frozen_results: Array[int] = []
	var thickness_results: Array[float] = []
	var sheets_mounted := 0

	for row: Dictionary in sources:
		var pid: String = row.id
		var cap_mg := bill_mg * 2
		var p := Pool.new()
		p.configure(flow, pid, cap_mg, Vector2(1.0, 1.0))
		p.position = Vector3(float(row.x), -0.10, 0.0)
		world.add_child(p)
		world.ledger.issue_lot(pid, pid + "/water", "water", cap_mg)
		world.ledger.open_account(pid + "/sink", "thermal_J", bill_uJ)
		var meta := {"phenomenon_id": row.phen, "source_kind": row.kind}
		if not String(row.cast_id).is_empty():
			meta.cast_id = row.cast_id
		var out := Phase.apply_thermal_flux(flow, pid, pid + "/sink", pid + "/op",
			-bill_uJ, Vector3.INF, INF, stage.readout_bus, meta)
		stage.advance(0.05)
		frozen_results.append(int(out.delta_ice_mg))
		thickness_results.append(p.ice_thickness_m(0, 0))
		if stage.form_pool.has_sheet_at(p.global_position):
			sheets_mounted += 1

	_assert_gate("P0-T10", "four_sources_with_and_without_cast_id_produce_identical_freeze_and_visual_sheets",
		not stage.cast_active # None of the castless sources opened a cast session!
		and sheets_mounted == 4
		and frozen_results.all(func(m): return m == bill_mg)
		and thickness_results.all(func(h): return absf(h - 0.05) < 0.0005))

	# Part B1: 2mm wet stone film hard-caps at 0.002 m; dry stone produces 0 mg ice / 0.0 m lift!
	var wet_slab := StaticBody3D.new()
	wet_slab.set_meta("world_id", "wet_stone_2mm")
	world.add_child(wet_slab)
	var wet_rec := world.ledger.create_world("wet_stone_2mm", "courtyard", wet_slab)
	Flow.configure_surface_earth(wet_rec, 0, 1.0)
	var two_mm_mg := roundi(0.002 * 1.0 * Pool.ICE_DENSITY_MG_M3)
	Flow.set_film_capacity(wet_rec, two_mm_mg)
	world.ledger.issue_lot("wet_stone_2mm", "dew_2mm", "water", two_mm_mg)
	Flow.adjust_film(wet_rec, {"dew_2mm": two_mm_mg}, 1)
	world.ledger.open_account("arctic_gale", "thermal_J", two_mm_mg * Phase.FUSION_UJ_PER_MG * 20)

	var film_res1 := Phase.apply_thermal_flux(flow, "wet_stone_2mm", "arctic_gale", "gale_1",
		-two_mm_mg * Phase.FUSION_UJ_PER_MG * 15, Vector3.ZERO, INF, stage.readout_bus,
		{"phenomenon_id": "arctic_climate", "source_kind": "anomalous_climate"})
	var film_res2 := Phase.apply_thermal_flux(flow, "wet_stone_2mm", "arctic_gale", "gale_2",
		-two_mm_mg * Phase.FUSION_UJ_PER_MG * 5, Vector3.ZERO, INF, stage.readout_bus,
		{"phenomenon_id": "arctic_climate", "source_kind": "anomalous_climate"})

	var dry_slab := StaticBody3D.new()
	dry_slab.set_meta("world_id", "dry_flagstone")
	world.add_child(dry_slab)
	var dry_rec := world.ledger.create_world("dry_flagstone", "courtyard", dry_slab)
	Flow.configure_surface_earth(dry_rec, 0, 1.0)
	var dry_res := Phase.apply_thermal_flux(flow, "dry_flagstone", "arctic_gale", "gale_dry",
		-10_000_000 * Phase.FUSION_UJ_PER_MG)

	_assert_gate("P0-T10", "2mm_wet_film_and_dry_stone_strictly_capped_by_water_stock",
		film_res1.delta_ice_mg == two_mm_mg and absf(film_res1.frost_thickness_m - 0.002) < 1.0e-5
		and film_res2.status == "stock_capped" and film_res2.delta_ice_mg == 0 and film_res2.spent_micro_J == 0
		and dry_res.delta_ice_mg == 0 and is_zero_approx(dry_res.frost_thickness_m))

	# Part B2: Clean flagstone (m_earth == 0) drenched by rain produces 0 mg mud!
	var rain_cloud := Pool.new()
	rain_cloud.configure(flow, "rain_source", 50_000_000, Vector2(1.0, 1.0))
	world.add_child(rain_cloud)
	world.ledger.issue_lot("rain_source", "rain_lot", "water", 50_000_000)
	var mud_clean := flow.settle_surface_mud_transform("rain_source", "dry_flagstone", 20_000_000, "downpour")
	_assert_gate("P0-T10", "clean_flagstone_zero_earth_produces_zero_mud_under_rain",
		mud_clean.mud_mass_mg == 0 and is_zero_approx(mud_clean.mud_thickness_m))

	# Part B3: Firewood (m_fuel = 40_000 mg) in permanent scorching heat aura extinguishes once fuel burns out!
	var log_body := StaticBody3D.new()
	log_body.set_meta("world_id", "dry_firewood")
	world.add_child(log_body)
	var log_rec := world.ledger.create_world("dry_firewood", "courtyard", log_body)
	Thermal.configure(log_rec, 300.0, 1.0, 520.0)
	Thermal.configure_fuel(log_rec, 40_000, 100_000_000) # 100 g burned per MJ sensible heat
	world.ledger.open_account("scorch_aura", "thermal_J", 5_000_000_000)
	heat.exchange("dry_firewood", "scorch_aura", "aura_ignite", 300_000_000) # Ignites and burns part of fuel
	var ignited_first: bool = log_rec.components.thermal.burning
	for step in 5:
		heat.exchange("dry_firewood", "scorch_aura", "aura_burn_%d" % step, 300_000_000)
	_assert_gate("P0-T10", "firewood_m_fuel_exhaustion_extinguishes_inside_permanent_heat_aura",
		ignited_first
		and int(log_rec.components.thermal.fuel_mass_mg) == 0
		and int(log_rec.components.thermal.char_mass_mg) == 40_000
		and not bool(log_rec.components.thermal.burning)
		and _mass_error(world.ledger) == 0)

	_report["P0-T10"] = {
		"equal_source_frozen_mg": bill_mg,
		"wet_film_cap_m": film_res1.frost_thickness_m,
		"clean_stone_mud_mg": mud_clean.mud_mass_mg,
		"firewood_remaining_fuel_mg": log_rec.components.thermal.fuel_mass_mg,
		"firewood_burning_after_exhaustion": log_rec.components.thermal.burning,
	}
	await _teardown_fixture(fx)


func _run() -> void:
	await _test_p0_t01()
	await _test_p0_t02()
	await _test_p0_t03()
	await _test_p0_t04()
	await _test_p0_t05()
	await _test_p0_t06()
	await _test_p0_t07()
	await _test_p0_t08()
	await _test_p0_t09()
	await _test_p0_t10()
	var passed := _checks.values().count(true)
	print("P0B_T01_T10_REPORT ", JSON.stringify(_report))
	print("VERIFY_P0B_T01_T10 %d/%d passed" % [passed, _checks.size()])
	quit(0 if passed == _checks.size() and _checks.size() >= 15 else 1)
