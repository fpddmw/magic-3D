extends SceneTree
## Headless Jolt end-to-end proof for unified substrate welding & free ice composition
## inside ONE persistent, never-reset CourtyardSlice instance (0 mg conservation error).
## Run: .local/godot/Godot.app/Contents/MacOS/Godot --headless --log-file /tmp/godot_weld.log --path game --fixed-fps 60 --quit-after 3600 -s res://world_law/tests/test_ice_free_composition_proof.gd

const Court = preload("res://art_lab/courtyard_slice/CourtyardSlice.tscn")
const Ledger = preload("res://world_law/world_ledger.gd")
const Flow = preload("res://world_law/capabilities/material_flow.gd")
const Pool = preload("res://world_law/proxies/water_pool_proxy.gd")
const Rigid = preload("res://world_law/proxies/rigid_proxy.gd")

var _checks := {}
var _metrics := {}


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool) -> void:
	_checks[label] = ok
	if not ok:
		push_error("ICE_COMPOSITION_PROOF FAIL: " + label)


func _ticks(n: int) -> void:
	for _i in n:
		await physics_frame


func _total_water_mg(ledger: Ledger) -> int:
	var sum := 0
	for rec: Ledger.WorldRecord in ledger._worlds.values():
		for lot_id: String in rec.content.lot:
			var orig := ledger.lot_origin(lot_id)
			if orig.get("medium_profile", "") == "water":
				sum += int(rec.content.lot[lot_id])
	return sum


func _ankle_pin_relations(ledger: Ledger) -> Array[Ledger.RelationRecord]:
	var out: Array[Ledger.RelationRecord] = []
	for rel: Ledger.RelationRecord in ledger._relations.values():
		if "ice_ankle_pin" in rel.conditions:
			out.append(rel)
	return out


func _has_abort_reason(runner: Node, expected: String) -> bool:
	if not is_instance_valid(runner):
		return false
	for n: Dictionary in runner._nodes.values():
		if n.get("state") == "aborted" and (expected.is_empty() or n.get("reason") == expected):
			return true
	return false


func _peak_lot_error_mg(ledger: Ledger) -> int:
	var peak := 0
	for bal: Dictionary in ledger.lot_balances().values():
		peak = maxi(peak, absi(int(bal.issued_mg) - int(bal.balance_mg)))
	return peak


func _wait_idle(room: Node3D, max_ticks := 160) -> void:
	for _i in max_ticks:
		await physics_frame
		var busy := false
		if room.runner and room.runner.running:
			busy = true
		if String(room.mage._action) != "":
			busy = true
		if not busy:
			break
	await _ticks(4)


func _run_spell_briefly(room: Node3D, spell_id: StringName, aim: Vector3, hold_ticks: int, hold_cast := true) -> void:
	if not room.switch_or_start_spell(spell_id, aim, hold_cast):
		return
	await _ticks(hold_ticks)
	if hold_cast and room.channel_live():
		room.end_channel("test_release")
	await _wait_idle(room)


func _ice_shards(world: Node3D) -> Array[RigidBody3D]:
	var out: Array[RigidBody3D] = []
	for node in get_nodes_in_group("world_body"):
		if not is_instance_valid(node) or not (node is RigidBody3D):
			continue
		var rb := node as RigidBody3D
		if rb.freeze:
			continue
		var rec: Ledger.WorldRecord = world.ledger.record_for_body(rb)
		if not rec:
			continue
		if rec.components.get("medium_profile", "") == "ice":
			out.append(rb)
	return out


func _find_ice_barrier(world: Node3D) -> Rigid:
	for rec: Ledger.WorldRecord in world.ledger.bound_worlds():
		if is_instance_valid(rec.engine_binding) and rec.engine_binding is Rigid:
			var rp := rec.engine_binding as Rigid
			if rp.freeze and rec.components.get("medium_profile", "") == "ice" \
					and rec.geometry.get("provenance_mode", "") == "advected_gather":
				return rp
	return null


func _run() -> void:
	var room := Court.instantiate()
	room.playable_mode = false
	root.add_child(room)
	await _ticks(25)
	room.knight.target = null

	var initial_world_id: int = room.world.get_instance_id()
	var ledger: Ledger = room.world.ledger
	var initial_water_mg := _total_water_mg(ledger)
	var pool: Pool = room.props.pool
	var wpos: Vector3 = room.water.global_position
	_metrics.initial_water_mg = initial_water_mg
	_check("setup/courtyard_and_subgrid_ready", is_instance_valid(pool) and pool.grid_dimensions() == Vector2i(8, 28) and initial_water_mg > 0)

	# =========================================================================
	# CHAIN 3a (Order Sensitivity & Stock Caps): Reject empty ice / dry shore / 2mm wet cap
	# =========================================================================
	room.mage.global_position = Vector3(-4.0, 0.01, -0.5)
	room.switch_or_start_spell(&"gather_ice_sustain", Vector3(-4.2, 0.0, -3.0), true)
	await _ticks(24)
	await _wait_idle(room)
	_check("order/gather_before_ice_rejected_empty_selection",
		(_has_abort_reason(room.runner, "empty_selection") or room.session.last_error == "empty_selection")
		and _ice_shards(room.world).is_empty())

	room.switch_or_start_spell(&"project_ice_volley", room.knight.global_position + Vector3.UP, false)
	await _ticks(24)
	await _wait_idle(room)
	_check("order/project_before_ice_rejected_no_fake_ice",
		not room.runner.running and (_has_abort_reason(room.runner, "") or not room.session.last_error.is_empty())
		and _ice_shards(room.world).is_empty())

	var dry_pos: Vector3 = room.props.dry_bank.global_position
	var dry_rec := ledger.world("courtyard_dry_stone")
	await _run_spell_briefly(room, &"freeze_water_surface", dry_pos, 35)
	_check("caps/dry_stone_frost_is_zero_and_no_ankle_pin",
		Flow.frost_mass_mg(dry_rec) == 0 and _ankle_pin_relations(ledger).is_empty())

	var wet_pos: Vector3 = room.props.wet_bank.global_position
	var wet_rec := ledger.world("courtyard_wet_stone")
	await _run_spell_briefly(room, &"freeze_water_surface", wet_pos, 45)
	_check("caps/wet_stone_frost_strictly_capped_at_2mm_and_no_pin",
		Flow.frost_mass_mg(wet_rec) <= Flow.wet_mass_mg(wet_rec)
		and float(wet_rec.components.surface.get("frost_thickness_m", 0.0)) <= 0.0021
		and _ankle_pin_relations(ledger).is_empty())

	# =========================================================================
	# CHAIN 1: Localized freeze -> Knight tread + pressure shatter -> Gather/Drop obstacle + Volley
	# =========================================================================
	var south_focus := Vector3(wpos.x, pool.global_position.y + pool.waterline_y_local(), wpos.z + 3.6)
	await _run_spell_briefly(room, &"freeze_water_surface", south_focus, 110)
	var south_cell := pool.world_to_cell(south_focus)
	var south_h := pool.ice_thickness_m(south_cell.x, south_cell.y)
	var far_north_h := pool.ice_thickness_m(3, 0)
	var sheet_slot = room.stage.form_pool.find(&"", pool.global_position, &"", &"pool", &"surface_sheet")
	var any_subcell_vis := pool._subcell_visuals.any(func(v: MeshInstance3D): return is_instance_valid(v) and v.visible)
	_metrics.south_h_m = south_h
	_metrics.far_north_h_m = far_north_h
	_check("chain1/localized_subgrid_freeze_leaves_far_north_liquid",
		south_h > 0.015 and far_north_h == 0.0 and pool.total_ice_mg() > 0)
	_check("chain1/subgrid_spatial_hides_centered_floe_sheet_keeps_subcell_visuals",
		room.stage.form_pool.has_sheet_at(pool.global_position)
		and sheet_slot != null and not sheet_slot.body.visible
		and any_subcell_vis)

	# Freeze a thin fringe patch and let StoneKnight step onto it (CharacterSupport.after_slide -> breakthrough)
	var thin_focus := Vector3(wpos.x, pool.global_position.y + pool.waterline_y_local(), wpos.z - 2.2)
	await _run_spell_briefly(room, &"freeze_water_surface", thin_focus, 16)
	var thin_cell := pool.world_to_cell(thin_focus)
	var thin_h := pool.ice_thickness_m(thin_cell.x, thin_cell.y)
	var thin_y := pool.global_position.y + pool.waterline_y_local(thin_cell.x, thin_cell.y)
	room.knight.global_position = Vector3(thin_focus.x, thin_y + 0.04, thin_focus.z)
	room.knight.velocity = Vector3(0.0, -0.5, 0.0)
	await _ticks(20)
	var shards_after_step := _ice_shards(room.world)
	_metrics.thin_h_m = thin_h
	_metrics.shards_after_step = shards_after_step.size()
	_check("chain1/knight_step_breaks_thin_ice_into_real_ice_shards",
		not shards_after_step.is_empty())

	# Also fracture adjacent frozen subcells with radial_pressure_wave
	room.knight.global_position = Vector3(-4.0, 0.01, -6.0)
	room.mage.global_position = Vector3(wpos.x - 1.6, 0.01, south_focus.z)
	await _run_spell_briefly(room, &"radial_pressure_wave", south_focus + Vector3(0.0, 0.05, -0.2), 18, false)
	var shards_after_wave := _ice_shards(room.world)
	_metrics.shards_after_wave = shards_after_wave.size()
	_check("chain1/pressure_wave_breaks_ice_into_additional_shards",
		shards_after_wave.size() > shards_after_step.size())

	# Move two ice shards near western rock spall to prove strict ice-only filter + hover + C09 drop
	var gather_locus := Vector3(-4.5, 0.0, -3.1)
	var spall_rec := ledger.world("west_rubble_feed_a")
	var spall_body := spall_rec.engine_binding as RigidBody3D
	var spall_before := spall_body.global_position
	var picked_shards: Array[RigidBody3D] = []
	for i in mini(2, shards_after_wave.size()):
		var sb: RigidBody3D = shards_after_wave[i]
		sb.linear_velocity = Vector3.ZERO
		sb.angular_velocity = Vector3.ZERO
		sb.global_position = gather_locus + Vector3(0.25 * i, 0.16, 0.15)
		picked_shards.append(sb)
	await _ticks(6)
	var hover_aim := Vector3(-2.6, 0.2, -3.1)
	room.mage.global_position = Vector3(-3.4, 0.01, -4.6)
	var started_gather: bool = room.switch_or_start_spell(&"gather_ice_sustain", gather_locus, true)
	await _ticks(4)
	if started_gather and is_instance_valid(room.runner) and room.runner.running:
		room.session.aim_node.global_position = hover_aim
	await _ticks(38)
	var held_knot := ledger.knot("held_ice")
	_check("chain1/gather_selects_only_ice_excludes_rock_and_binds_held_ice_knot",
		started_gather and spall_body.global_position.distance_to(spall_before) < 0.08
		and ledger.control_ticket(spall_rec.world_id).is_empty()
		and not held_knot.is_empty()
		and picked_shards.any(func(sb: RigidBody3D): return sb.global_position.y > 0.30))

	# Release early -> C09 drops shards onto ground cleanly as physical obstacles
	room.end_channel("drop_obstacle")
	await _wait_idle(room)
	await _ticks(28)
	var dropped_ok := true
	for sb in picked_shards:
		if is_instance_valid(sb):
			var sid := ChannelReceipt.body_id(sb)
			if not ledger.control_ticket(sid).is_empty() or sb.freeze:
				dropped_ok = false
	_check("chain1/release_drops_ice_as_physical_world_obstacles",
		dropped_ok and picked_shards.any(func(sb: RigidBody3D): return is_instance_valid(sb) and sb.global_position.y < 0.35))

	# Re-gather & hand off into project_ice_volley at StoneKnight
	var re_locus := picked_shards[0].global_position if is_instance_valid(picked_shards[0]) else hover_aim
	room.knight.global_position = Vector3(-0.2, 0.01, -3.1)
	room.knight.velocity = Vector3.ZERO
	var poise_before_volley := float(room.knight.poise)
	var knight_pos_before: Vector3 = room.knight.global_position
	var k_receipts_before := int(room.props.knight_contacts)
	if room.switch_or_start_spell(&"gather_ice_sustain", re_locus, true):
		await _ticks(22)
		room.switch_or_start_spell(&"project_ice_volley", room.knight.global_position + Vector3.UP * 0.85, false)
	await _ticks(70)
	await _wait_idle(room)
	_check("chain1/reprojected_ice_volley_hits_or_drives_knight",
		room.knight.poise < poise_before_volley
		or room.props.knight_contacts > k_receipts_before
		or room.knight.global_position.distance_to(knight_pos_before) > 0.05
		or picked_shards.any(func(sb: RigidBody3D): return is_instance_valid(sb) and sb.global_position.distance_to(re_locus) > 0.8))

	# =========================================================================
	# CHAIN 2: warm melts shore ice shards into wet_mass_mg + channel return + steam occlusion
	# =========================================================================
	room.knight.global_position = Vector3(4.5, 0.01, -5.0)
	var shore_target: Vector3 = dry_pos + Vector3(0.0, 0.08, 0.0)
	var remaining_shards := _ice_shards(room.world)
	_check("chain2/has_ice_shards_to_melt", not remaining_shards.is_empty())
	var melt_shard := remaining_shards[0]
	melt_shard.linear_velocity = Vector3.ZERO
	melt_shard.angular_velocity = Vector3.ZERO
	melt_shard.global_position = shore_target
	await _ticks(8)
	var melt_shard_id := ChannelReceipt.body_id(melt_shard)
	var pool_ice_before_warm := pool.total_ice_mg()
	var pool_liq_before_warm := pool.total_liquid_mg()
	var dry_wet_before := Flow.wet_mass_mg(dry_rec)
	var steam_los_before := float(room.world.sight_transmission(shore_target + Vector3(0, 0.6, -2.5), shore_target + Vector3(0, 0.6, 2.5)))
	await _run_spell_briefly(room, &"thermal_warm_pulse", shore_target, 95)
	var shard_gone_or_shrunk := (not is_instance_valid(melt_shard)) or (ledger.world(melt_shard_id).engine_binding == null) \
		or (Flow.total_mg(ledger.world(melt_shard_id).content.lot) == 0)
	var dry_wet_after := Flow.wet_mass_mg(dry_rec)
	var steam_los_after := float(room.world.sight_transmission(shore_target + Vector3(0, 0.6, -2.5), shore_target + Vector3(0, 0.6, 2.5)))

	# Also warm frozen channel surface directly to confirm ice -> liquid return + D09 steam
	var warm_pool_spot := Vector3(wpos.x, wpos.y, wpos.z + 3.2)
	await _run_spell_briefly(room, &"thermal_warm_pulse", warm_pool_spot, 85)
	var pool_ice_after_warm := pool.total_ice_mg()
	var pool_liq_after_warm := pool.total_liquid_mg()
	var steam_los_pool := float(room.world.sight_transmission(warm_pool_spot + Vector3(-2.5, 0.6, 0.0), warm_pool_spot + Vector3(2.5, 0.6, 0.0)))
	var dep_pkt: Dictionary = room.stage.readout_bus.latest(&"surface_deposit")
	var ext_pkt: Dictionary = room.stage.readout_bus.latest(&"realized_extent")
	var perc_pkt: Dictionary = room.stage.readout_bus.latest(&"perceptual_channel")
	_metrics.dry_wet_after_mg = dry_wet_after
	_metrics.pool_ice_melted_mg = pool_ice_before_warm - pool_ice_after_warm
	_metrics.steam_los_pool = steam_los_pool
	_metrics.steam_los_after = steam_los_after
	_metrics.dep_pkt = dep_pkt
	_metrics.perc_pkt = perc_pkt
	_check("chain2/warm_melts_shore_shard_into_wet_film_and_cleans_shell",
		shard_gone_or_shrunk and dry_wet_after > dry_wet_before)
	_check("chain2/warm_melts_channel_ice_back_to_liquid_and_occludes_sight",
		pool_ice_after_warm < pool_ice_before_warm and pool_liq_after_warm > pool_liq_before_warm
		and (steam_los_after < steam_los_before or steam_los_pool < 1.0)
		and dep_pkt.get("medium", "") == "steam" and float(perc_pkt.get("transmission", 1.0)) < 1.0)
	_check("chain2/warm_publishes_wave_and_steam_position_with_zero_alloc",
		ext_pkt.get("step_id", "") == "c0_d3" and float(ext_pkt.get("radius_m", 0.0)) > 0.0
		and dep_pkt.get("position") is Vector3
		and room.stage.new_expensive_resources_during_cast == 0)

	# =========================================================================
	# CHAIN 3b: raise_ice_barrier advected gather -> cover -> fracture -> pressure blast
	# =========================================================================
	var shoal: Pool = room.props.shoal_pool
	var barrier_locus := Vector3(wpos.x - 1.9, 0.0, wpos.z + 1.0)
	var src_liq_before := pool.total_liquid_mg() + (shoal.total_liquid_mg() if is_instance_valid(shoal) else 0)
	await _run_spell_briefly(room, &"raise_ice_barrier", barrier_locus, 55)
	var barrier := _find_ice_barrier(room.world)
	var barrier_mg := barrier.established_mass_mg() if is_instance_valid(barrier) else 0
	var src_liq_after := pool.total_liquid_mg() + (shoal.total_liquid_mg() if is_instance_valid(shoal) else 0)
	_metrics.barrier_mg = barrier_mg
	_metrics.barrier_src_deducted_mg = src_liq_before - src_liq_after
	_check("chain3/solidify_barrier_advects_exact_pool_mg_and_stays_cover",
		is_instance_valid(barrier) and barrier.freeze and barrier_mg > 0
		and src_liq_before - src_liq_after == barrier_mg)

	# Strike barrier with full-charge arc_pressure_front -> ShardPartitioner splits barrier into medium="ice" shards
	var shards_before_barrier_break := _ice_shards(room.world).size()
	room.mage.global_position = barrier_locus + Vector3(-2.4, 0.01, 0.0)
	room.knight.global_position = barrier_locus + Vector3(1.8, 0.01, 0.0)
	room.knight.velocity = Vector3.ZERO
	await _run_spell_briefly(room, &"arc_pressure_front", barrier_locus + Vector3(0.0, 0.4, 0.0), 75, true)
	await _ticks(12)
	var all_shards_now := _ice_shards(room.world)
	_check("chain3/heavy_pressure_shatters_barrier_via_shard_partitioner",
		(not is_instance_valid(barrier) or barrier.record.engine_binding == null)
		and all_shards_now.size() >= shards_before_barrier_break + 2)

	# Second pressure wave blasts barrier shards toward StoneKnight
	var k_pos_3: Vector3 = room.knight.global_position
	var k_poise_3 := float(room.knight.poise)
	var k_contacts_3 := int(room.props.knight_contacts)
	await _run_spell_briefly(room, &"radial_pressure_wave", barrier_locus + Vector3(-0.3, 0.25, 0.0), 75, true)
	await _ticks(30)
	_check("chain3/blasted_barrier_shards_move_or_strike_knight",
		room.knight.poise < k_poise_3 or room.props.knight_contacts > k_contacts_3
		or room.knight.global_position.distance_to(k_pos_3) > 0.05)

	# =========================================================================
	# CHAIN 4: Wading StoneKnight ice_ankle_pin RelationRecord + warm melt free + 0 mg conservation
	# =========================================================================
	var wade_spot := Vector3(wpos.x + 0.3, pool.global_position.y + 0.02, wpos.z - 4.2)
	var wade_cell := pool.world_to_cell(wade_spot)
	room.knight.target = null
	room.knight.global_position = Vector3(wade_spot.x, pool.global_position.y + 0.19, wade_spot.z)
	room.knight.velocity = Vector3.ZERO
	room.knight._drive = Vector3.ZERO
	room.knight._set_state(&"idle")
	room.mage.global_position = wade_spot + Vector3(-2.6, 0.38, 0.0)
	await _ticks(6)
	await _run_spell_briefly(room, &"freeze_water_surface", wade_spot, 160)
	if pool.ice_thickness_m(wade_cell.x, wade_cell.y) < 0.012:
		await _run_spell_briefly(room, &"freeze_water_surface", wade_spot, 160)
	if pool.ice_thickness_m(wade_cell.x, wade_cell.y) < 0.012:
		await _run_spell_briefly(room, &"freeze_water_surface", wade_spot, 160)
	var pin_rels := _ankle_pin_relations(ledger)
	var wade_h := pool.ice_thickness_m(wade_cell.x, wade_cell.y)
	_metrics.wade_h_m = wade_h
	_metrics.wade_cell = wade_cell
	_metrics.wade_subcell = pool.subcell_state(wade_cell.x, wade_cell.y)
	_metrics.knight_y = room.knight.global_position.y
	_metrics.pool_waterline_y = pool.global_position.y + pool.waterline_y_local(wade_cell.x, wade_cell.y)
	_check("chain4/wading_knight_gets_ice_ankle_pin_scaled_by_h_ice",
		not pin_rels.is_empty() and room.knight.has_meta("ice_ankle_pin_id")
		and wade_h >= 0.012 and pin_rels[0].capacity_micro >= roundi(220.0 * 1_000_000.0))

	# Attempt to walk knight under active AI pursuit along channel -Z while pinned -> displacement must stay tiny
	room.mage.global_position = wade_spot + Vector3(0.0, 0.38, -3.5)
	room.knight.target = room.mage
	var pinned_start: Vector3 = room.knight.global_position
	await _ticks(18)
	var pinned_disp := Vector2(room.knight.global_position.x - pinned_start.x, room.knight.global_position.z - pinned_start.z).length()
	_metrics.pinned_disp_m = pinned_disp
	_check("chain4/ankle_pin_restrains_knight_movement", pinned_disp < 0.12)

	# Warm melt around wading knight -> pin clears automatically and knight moves freely again
	room.knight.target = null
	await _run_spell_briefly(room, &"thermal_warm_pulse", wade_spot, 110)
	var pin_rels_after := _ankle_pin_relations(ledger)
	var free_start: Vector3 = room.knight.global_position
	room.knight.target = room.mage
	await _ticks(25)
	room.knight.target = null
	var free_disp := Vector2(room.knight.global_position.x - free_start.x, room.knight.global_position.z - free_start.z).length()
	_metrics.free_disp_m = free_disp
	_check("chain4/warm_melt_releases_ankle_pin_and_restores_mobility",
		pin_rels_after.is_empty() and not room.knight.has_meta("ice_ankle_pin_id") and free_disp > 0.25)

	# =========================================================================
	# Global World Identity & Exact 0 mg Water/Ice Conservation Audit
	# =========================================================================
	var final_water_mg := _total_water_mg(ledger)
	var lot_err_mg := _peak_lot_error_mg(ledger)
	var water_err_mg := absi(final_water_mg - initial_water_mg)
	_metrics.final_water_mg = final_water_mg
	_metrics.water_conservation_error_mg = water_err_mg
	_metrics.lot_balance_error_mg = lot_err_mg
	_check("global/same_unreset_courtyard_world_instance", room.world.get_instance_id() == initial_world_id)
	_check("global/exact_0mg_water_ice_conservation", water_err_mg == 0 and lot_err_mg == 0)

	room.queue_free()
	await _ticks(2)

	var passed := _checks.values().count(true)
	print("ICE_FREE_COMPOSITION_METRICS ", JSON.stringify(_metrics))
	print("ICE_FREE_COMPOSITION_PROOF %d/%d passed" % [passed, _checks.size()])
	quit(0 if passed == _checks.size() and _checks.size() >= 17 else 1)
