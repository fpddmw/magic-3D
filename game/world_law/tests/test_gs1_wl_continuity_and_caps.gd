extends SceneTree
## Headless Jolt verification for GS1-WL dual-authority world physics:
## 1) 2D spatial waterline phase front & top-down h_ice(x,z) thickening + stock caps;
## 2) Connected wet-cell front expansion, dry-shore stopping & full-pool sealing;
## 3) Thickness-coupled F_fail(x,z) ~ h_ice^2 thin-ice breakthrough vs thick-ice bearing;
## 4) Continuous solid establishment (advected_gather / arcane_creation / J08 headroom)
##    with fracture-time-only ShardPartitioner splitting.

const Hall = preload("res://world_law/hall_world.gd")
const Ledger = preload("res://world_law/world_ledger.gd")
const Flow = preload("res://world_law/capabilities/material_flow.gd")
const Phase = preload("res://world_law/capabilities/phase_change.gd")
const Thermal = preload("res://world_law/capabilities/thermal_exchange.gd")
const Pool = preload("res://world_law/proxies/water_pool_proxy.gd")
const Solid = preload("res://world_law/proxies/rigid_proxy.gd")

class KnightWalker extends CharacterBody3D:
	var mass_kg := 115.0
	var move_vel_x := 0.0
	var floor_contacts := 0

	func _physics_process(dt: float) -> void:
		velocity += get_gravity() * dt
		velocity.x = move_vel_x
		move_and_slide()
		if is_on_floor():
			for i in get_slide_collision_count():
				var hit := get_slide_collision(i)
				var col := hit.get_collider()
				if col is Pool and hit.get_normal().y > 0.5:
					col.character_contact(self, mass_kg, hit.get_position(), hit.get_normal())
					floor_contacts += 1
					break

var _checks := {}
var _metrics := {}


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool, detail: Variant = null) -> void:
	_checks[label] = ok
	if not ok:
		printerr("GS1_WL FAIL: ", label, " | ", detail)


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _mass_error(book: Ledger) -> int:
	var err := 0
	for entry: Dictionary in book.lot_balances().values():
		err = maxi(err, absi(int(entry.issued_mg) - int(entry.balance_mg)))
	return err


func _test_top_down_waterline_thickening() -> void:
	var world := Hall.new()
	root.add_child(world)
	var flow := Flow.new(world.ledger)
	var footprint := Vector2(4.0, 2.0)
	var depth := 0.40
	var cap_mg := roundi(footprint.x * footprint.y * depth * Pool.ICE_DENSITY_MG_M3)
	var pool := Pool.new()
	pool.configure(flow, "channel_topdown", cap_mg, footprint)
	pool.position = Vector3(0.0, -depth, 0.0) # Bed at y = -0.40, waterline at y = 0.00!
	world.add_child(pool)
	world.ledger.issue_lot("channel_topdown", "channel_water", "water", cap_mg)
	world.ledger.open_account("cold_sink", "thermal_J", cap_mg * Phase.FUSION_UJ_PER_MG * 2)
	await _ticks(2)

	# Freeze 10% (h_ice = 0.04 m). Top MUST sit at waterline y = 0.0 m, bottom at y = -0.04 m!
	var ten_pct_mg := roundi(0.10 * float(cap_mg))
	var res10 := Phase.apply_thermal_flux(flow, "channel_topdown", "cold_sink", "freeze_10pct",
		-ten_pct_mg * Phase.FUSION_UJ_PER_MG)
	await _ticks(2)
	var state0 := pool.subcell_state(0, 0)
	var space := world.get_world_3d().direct_space_state
	var top_ray := PhysicsRayQueryParameters3D.create(Vector3(0, 0.30, 0), Vector3(0, -0.15, 0))
	var top_hit := space.intersect_ray(top_ray)
	var deep_ray := PhysicsRayQueryParameters3D.create(Vector3(-2.5, -0.25, 0), Vector3(2.5, -0.25, 0))
	var deep_hit := space.intersect_ray(deep_ray)
	_check("topdown/10pct_top_at_waterline_not_bed",
		res10.status == "committed"
		and absf(state0.h_ice_m - 0.04) < 0.002
		and absf((pool.global_position.y + state0.y_top_local_m) - 0.0) < 0.002
		and not top_hit.is_empty() and absf(top_hit.position.y - 0.0) < 0.005
		and deep_hit.is_empty(),
		[state0, top_hit])

	# Freeze another 40% -> 50% total (h_ice = 0.20 m, top = 0.0 m, bottom = -0.20 m).
	var forty_pct_mg := roundi(0.40 * float(cap_mg))
	Phase.apply_thermal_flux(flow, "channel_topdown", "cold_sink", "freeze_50pct",
		-forty_pct_mg * Phase.FUSION_UJ_PER_MG)
	await _ticks(2)
	var state50 := pool.subcell_state(0, 0)
	var mid_ray := PhysicsRayQueryParameters3D.create(Vector3(-2.5, -0.10, 0), Vector3(2.5, -0.10, 0))
	var still_liquid_ray := PhysicsRayQueryParameters3D.create(Vector3(-2.5, -0.30, 0), Vector3(2.5, -0.30, 0))
	_check("topdown/50pct_thickens_downward_into_liquid",
		absf(state50.h_ice_m - 0.20) < 0.003
		and absf((pool.global_position.y + state50.y_top_local_m) - 0.0) < 0.002
		and not space.intersect_ray(mid_ray).is_empty()
		and space.intersect_ray(still_liquid_ray).is_empty(),
		state50)

	# Freeze excess 80% budget -> strictly caps at remaining 50% liquid (h_ice = 0.40 m to bed)!
	var excess_res := Phase.apply_thermal_flux(flow, "channel_topdown", "cold_sink", "freeze_cap",
		-cap_mg * Phase.FUSION_UJ_PER_MG)
	await _ticks(2)
	var state100 := pool.subcell_state(0, 0)
	var after_cap := Phase.apply_thermal_flux(flow, "channel_topdown", "cold_sink", "freeze_over_cap",
		-100_000 * Phase.FUSION_UJ_PER_MG)
	_check("topdown/100pct_hits_bed_and_hard_caps_stock",
		excess_res.stock_capped
		and absf(state100.h_ice_m - 0.40) < 0.002
		and pool.total_liquid_mg() == 0
		and after_cap.status == "stock_capped" and after_cap.spent_micro_J == 0
		and _mass_error(world.ledger) == 0,
		[state100, after_cap])
	_metrics.topdown_h_ice_m = [state0.h_ice_m, state50.h_ice_m, state100.h_ice_m]
	world.free()
	await _ticks(2)


func _test_connected_front_dry_shore_and_full_seal() -> void:
	var world := Hall.new()
	root.add_child(world)
	var flow := Flow.new(world.ledger)
	var footprint := Vector2(4.0, 2.0)
	var cap_mg := roundi(footprint.x * footprint.y * 0.12 * Pool.ICE_DENSITY_MG_M3)
	var pool := Pool.new()
	pool.configure(flow, "divided_basin", cap_mg, footprint)
	# 8x4 grid with ix == 4 as a dry stone sill separating West (0..3) and East (5..7).
	var dry := PackedByteArray()
	dry.resize(32)
	dry.fill(0)
	for iz in 4:
		dry[iz * 8 + 4] = 1
	pool.configure_subgrid(8, 4, PackedInt64Array(), dry)
	pool.warmup_subgrid()
	world.add_child(pool)
	world.ledger.issue_lot("divided_basin", "basin_water", "water", cap_mg)
	world.ledger.open_account("west_cold", "thermal_J", cap_mg * Phase.FUSION_UJ_PER_MG * 3)
	await _ticks(2)

	# Localized cooling at West edge (-1.75, 0, 0) with radius 0.45 m:
	# Pulse 1 creates a spatial gradient (thicker at ix=0 than ix=3).
	Phase.apply_thermal_flux(flow, "divided_basin", "west_cold", "pulse_1",
		-roundi(0.18 * float(cap_mg)) * Phase.FUSION_UJ_PER_MG, Vector3(-1.75, 0.0, 0.0), 0.45)
	var h_west_near := pool.ice_thickness_m(0, 1)
	var h_west_mid := pool.ice_thickness_m(2, 1)
	var h_east := pool.ice_thickness_m(6, 1)
	_check("spatial_front/gradient_from_cold_source_and_dry_sill_blocks_east",
		h_west_near > h_west_mid and h_west_near > 0.01 and h_east == 0.0,
		[h_west_near, h_west_mid, h_east])

	# Sustained cooling at West edge seals ALL connected West cells (ix=0..3) while East (ix=5..7) stays 0!
	for step in 6:
		Phase.apply_thermal_flux(flow, "divided_basin", "west_cold", "seal_west_%d" % step,
			-roundi(0.25 * float(cap_mg)) * Phase.FUSION_UJ_PER_MG, Vector3(-1.75, 0.0, 0.0), 0.45)
	var west_all_sealed := true
	var east_any_ice := false
	for iz in 4:
		for ix in [0, 1, 2, 3]:
			var st := pool.subcell_state(ix, iz)
			west_all_sealed = west_all_sealed and st.water_mg == 0 and st.ice_mg > 0
		for ix in [5, 6, 7]:
			east_any_ice = east_any_ice or pool.subcell_state(ix, iz).ice_mg > 0
	_check("spatial_front/seals_connected_pocket_and_stops_at_dry_bank",
		west_all_sealed and not east_any_ice and _mass_error(world.ledger) == 0)

	# Connected open pool without dry barrier: sustained cooling from one corner seals entire pool!
	var open_pool := Pool.new()
	open_pool.configure(flow, "open_pond", cap_mg, footprint)
	open_pool.configure_subgrid(6, 4)
	open_pool.warmup_subgrid()
	open_pool.position = Vector3(10.0, 0.0, 0.0)
	world.add_child(open_pool)
	world.ledger.issue_lot("open_pond", "pond_water", "water", cap_mg)
	for step in 5:
		Phase.apply_thermal_flux(flow, "open_pond", "west_cold", "seal_open_%d" % step,
			-roundi(0.30 * float(cap_mg)) * Phase.FUSION_UJ_PER_MG, Vector3(8.3, 0.0, -0.7), 0.5)
	var snap := open_pool.phase_field_snapshot()
	_check("spatial_front/sustained_cooling_seals_entire_connected_pool",
		is_equal_approx(snap.fraction, 1.0) and snap.capped_cells == 24 and open_pool.total_liquid_mg() == 0
		and _mass_error(world.ledger) == 0, snap)
	world.free()
	await _ticks(2)


func _test_thin_ice_breakthrough_vs_thick_ice_bearing() -> void:
	var world := Hall.new()
	root.add_child(world)
	var flow := Flow.new(world.ledger)
	var footprint := Vector2(4.0, 2.0)
	var depth := 0.30
	var cap_mg := roundi(footprint.x * footprint.y * depth * Pool.ICE_DENSITY_MG_M3)
	var pool := Pool.new()
	pool.configure(flow, "bearing_channel", cap_mg, footprint)
	pool.configure_subgrid(4, 2)
	pool.warmup_subgrid()
	pool.position = Vector3(0.0, -depth, 0.0) # Waterline at y = 0.0 m
	world.add_child(pool)
	world.ledger.issue_lot("bearing_channel", "canal_water", "water", cap_mg)
	world.ledger.open_account("canal_cold", "thermal_J", cap_mg * Phase.FUSION_UJ_PER_MG * 2)
	await _ticks(2)

	# Freeze East end (x = +1.5 m) thickly (~11 cm) while West end (x = -1.5 m) has thin ice (~1.8 cm).
	var cell_a := pool.cell_area_m2()
	var thin_mg := roundi(0.018 * cell_a * Pool.ICE_DENSITY_MG_M3) * 8
	Phase.apply_thermal_flux(flow, "bearing_channel", "canal_cold", "thin_coat",
		-thin_mg * Phase.FUSION_UJ_PER_MG)
	var east_boost_mg := roundi(0.10 * cell_a * Pool.ICE_DENSITY_MG_M3) * 3
	Phase.apply_thermal_flux(flow, "bearing_channel", "canal_cold", "east_thick",
		-east_boost_mg * Phase.FUSION_UJ_PER_MG, Vector3(1.5, 0.0, 0.0), 0.85)
	await _ticks(2)

	var h_west := pool.ice_thickness_at_world(Vector3(-1.5, 0.0, -0.5))
	var h_east := pool.ice_thickness_at_world(Vector3(1.5, 0.0, -0.5))
	var f_west := pool.local_failure_load_at_world(Vector3(-1.5, 0.0, -0.5))
	var f_east := pool.local_failure_load_at_world(Vector3(1.5, 0.0, -0.5))
	_check("bearing/quadratic_thickness_threshold_contrast",
		h_west < 0.03 and f_west < 500.0 and h_east > 0.09 and f_east > 3800.0,
		[h_west, f_west, h_east, f_east])

	# 1) Knight (115 kg -> 1127 N > f_west) steps onto West thin ice -> breaks through and falls below y = 0!
	var knight_thin := KnightWalker.new()
	knight_thin.set_meta("world_id", "knight_thin")
	var cap_shape := CapsuleShape3D.new()
	cap_shape.radius = 0.22
	cap_shape.height = 1.2
	var col_thin := CollisionShape3D.new()
	col_thin.shape = cap_shape
	knight_thin.add_child(col_thin)
	knight_thin.position = Vector3(-1.5, 0.72, -0.5)
	world.add_child(knight_thin)
	await _ticks(28)
	var events := flow.receipts.drain().filter(func(r): return r.channel == "structure")
	_check("bearing/knight_punches_through_thin_ice_and_falls_in_water",
		events.size() >= 1 and events[0].changes.punctured
		and knight_thin.global_position.y < 0.45
		and pool.ice_thickness_at_world(Vector3(1.5, 0.0, -0.5)) > 0.09
		and _mass_error(world.ledger) == 0,
		[knight_thin.global_position, events.size()])

	# 2) Knight (115 kg -> 1127 N < f_east) stands on East thick ice -> supported steadily!
	var knight_thick := KnightWalker.new()
	knight_thick.set_meta("world_id", "knight_thick")
	var col_thick := CollisionShape3D.new()
	col_thick.shape = cap_shape
	knight_thick.add_child(col_thick)
	knight_thick.position = Vector3(1.5, 0.72, -0.5)
	world.add_child(knight_thick)
	await _ticks(30)
	var east_events := flow.receipts.drain().filter(func(r): return r.channel == "structure")
	_check("bearing/knight_steadily_supported_by_thick_ice",
		east_events.is_empty() and knight_thick.is_on_floor() and knight_thick.floor_contacts > 15
		and knight_thick.global_position.y > 0.55,
		[knight_thick.global_position, knight_thick.floor_contacts])
	_metrics.bearing = {"h_west_m": h_west, "f_west_N": f_west, "h_east_m": h_east, "f_east_N": f_east}
	world.free()
	await _ticks(2)


func _test_continuous_solid_establishment_and_caps() -> void:
	var world := Hall.new()
	root.add_child(world)
	var flow := Flow.new(world.ledger)

	# A) J08 advected_gather vertical ice pillar stopped by overhead ceiling slab at y = 0.85 m!
	var pool_mg := 400_000_000 # ~400 kg water
	var pool := Pool.new()
	pool.configure(flow, "j08_source", pool_mg, Vector2(2.0, 2.0))
	world.add_child(pool)
	world.ledger.issue_lot("j08_source", "j08_water", "water", pool_mg)

	var ceiling := StaticBody3D.new()
	ceiling.set_meta("world_id", "stone_lintel")
	var ceil_col := CollisionShape3D.new()
	var ceil_box := BoxShape3D.new()
	ceil_box.size = Vector3(2.0, 0.20, 2.0)
	ceil_col.shape = ceil_box
	ceiling.add_child(ceil_col)
	ceiling.position = Vector3(0.0, 0.95, 0.0) # Bottom face at y = 0.85 m!
	world.add_child(ceiling)
	await _ticks(2)

	var pillar := Solid.new()
	var ok_pillar := pillar.begin_continuous_establishment(world.ledger, "j08_pillar", "manifested", "ice", {
		"provenance_mode": "advected_gather",
		"anchor_mode": "ground_rooted",
		"growth_axis_local": Vector3.UP,
		"cross_section_m": Vector2(0.40, 0.40),
		"max_length_m": 1.80,
		"source_ids": ["j08_source"],
		"flow_helper": flow,
	})
	world.add_child(pillar)
	await _ticks(1)

	var snap_pillar := {}
	for step in 12:
		snap_pillar = pillar.step_continuous_establishment(25_000_000, "j08")
	_check("establishment/j08_stops_at_ceiling_slab_and_deducts_exact_water",
		ok_pillar and snap_pillar.headroom_blocked and snap_pillar.blocker_id == "stone_lintel"
		and absf(snap_pillar.length_m - 0.85) < 0.015
		and absf(pillar.center_of_mass.y - snap_pillar.length_m * 0.5) < 0.001
		and pool.total_liquid_mg() == pool_mg - snap_pillar.mass_mg
		and pillar.pre_cut_visibility_toggles == 0 and snap_pillar.part_count == 1
		and _mass_error(world.ledger) == 0,
		snap_pillar)

	# B) Advected gather from shallow pool stops immediately when water runs dry!
	var shallow_mg := 35_000_000
	var shallow := Pool.new()
	shallow.configure(flow, "shallow_puddle", shallow_mg, Vector2(1.0, 1.0))
	shallow.position = Vector3(4.0, 0.0, 0.0)
	world.add_child(shallow)
	world.ledger.issue_lot("shallow_puddle", "puddle_water", "water", shallow_mg)
	var ridge := Solid.new()
	ridge.begin_continuous_establishment(world.ledger, "a01b_ridge", "manifested", "ice", {
		"provenance_mode": "advected_gather",
		"anchor_mode": "ground_rooted",
		"growth_axis_local": Vector3(0.0, 0.8, -0.6).normalized(),
		"cross_section_m": Vector2(0.30, 0.30),
		"max_length_m": 2.0,
		"source_ids": ["shallow_puddle"],
		"flow_helper": flow,
	})
	ridge.position = Vector3(4.0, 0.0, 0.0)
	world.add_child(ridge)
	await _ticks(1)
	var snap_ridge := {}
	for step in 6:
		snap_ridge = ridge.step_continuous_establishment(12_000_000, "ridge")
	ridge.finish_continuous_establishment(true)
	_check("establishment/advected_gather_stops_when_source_pool_dry_and_stays_rooted",
		snap_ridge.source_exhausted and snap_ridge.mass_mg == shallow_mg
		and shallow.total_liquid_mg() == 0 and ridge.freeze == true
		and _mass_error(world.ledger) == 0,
		snap_ridge)

	# C) Arcane creation airborne spear (A01.a) capped by paid quota, interrupted mid-cast -> drops via Jolt,
	#    then fractures ONLY on detach_established conserving exact partial mass!
	var paid_quota_mg := 18_000_000
	world.ledger.open_account("spear_creation_quota", "material_kg", paid_quota_mg)
	var spear := Solid.new()
	spear.begin_continuous_establishment(world.ledger, "a01a_spear", "manifested", "ice", {
		"provenance_mode": "arcane_creation",
		"anchor_mode": "airborne_custody",
		"growth_axis_local": Vector3.FORWARD,
		"cross_section_m": Vector2(0.16, 0.16),
		"max_length_m": 1.60,
		"creation_account_id": "spear_creation_quota",
		"micro_per_mg": 1,
	})
	spear.position = Vector3(-4.0, 2.2, 0.0)
	world.add_child(spear)
	await _ticks(1)
	var snap_spear := {}
	for step in 5:
		snap_spear = spear.step_continuous_establishment(6_000_000, "spear")
	_check("establishment/arcane_creation_strictly_capped_by_paid_quota",
		snap_spear.source_exhausted and snap_spear.mass_mg == paid_quota_mg
		and world.ledger.account("spear_creation_quota").available_micro == 0
		and snap_spear.part_count == 1 and spear.pre_cut_visibility_toggles == 0
		and _mass_error(world.ledger) == 0,
		snap_spear)

	# Interrupt before launch -> C09 custody release drops partial spear under Jolt gravity!
	var y_before := spear.global_position.y
	spear.finish_continuous_establishment(true)
	await _ticks(12)
	_check("establishment/a01a_interrupted_releases_to_jolt_gravity",
		not spear.freeze and spear.global_position.y < y_before - 0.05)

	# Fracture ONLY at explicit detach / impact instant -> shards sum to exact paid_quota_mg!
	var spear_queue := spear.receipts
	var detached := spear.detach_established(spear.to_global(spear.center_of_mass), Vector3.DOWN, 3)
	await _ticks(2)
	var frac_receipts := spear_queue.drain().filter(func(r): return r.channel == "structure")
	var shard_sum := 0
	if not frac_receipts.is_empty():
		for sid: String in frac_receipts[0].changes.shard_ids:
			shard_sum += Flow.total_mg(world.ledger.world(sid).content.lot)
	_check("establishment/shard_partitioner_invoked_only_at_fracture_with_exact_mg",
		detached and frac_receipts.size() == 1 and shard_sum == paid_quota_mg
		and _mass_error(world.ledger) == 0,
		[detached, shard_sum, paid_quota_mg])
	_metrics.establishment = {
		"j08_blocked_len_m": snap_pillar.length_m,
		"ridge_dry_stop_mg": snap_ridge.mass_mg,
		"spear_quota_cap_mg": snap_spear.mass_mg,
		"fractured_shard_sum_mg": shard_sum,
	}
	world.free()
	await _ticks(2)


func _run() -> void:
	await _test_top_down_waterline_thickening()
	await _test_connected_front_dry_shore_and_full_seal()
	await _test_thin_ice_breakthrough_vs_thick_ice_bearing()
	await _test_continuous_solid_establishment_and_caps()
	var passed := _checks.values().count(true)
	print("GS1_WL_METRICS ", JSON.stringify(_metrics))
	print("TEST_GS1_WL_CONTINUITY_AND_CAPS %d/%d passed" % [passed, _checks.size()])
	quit(0 if passed == _checks.size() and _checks.size() >= 12 else 1)
