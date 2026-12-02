extends SceneTree

var passed := 0
var failed := 0


func check(label: String, condition: bool, detail := "") -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		push_error("FAILED [%s]: %s" % [label, detail])


func _initialize() -> void:
	var s_empty := PhysicsScalesV04.evaluate_compression_state(0, 6.5, 0.0)
	check("empty_bare_well_phase", s_empty.phase == &"bare_well" and s_empty.phase_index == 0)
	check("empty_zero_radius_horizon", s_empty.radius_m == 0.0 and s_empty.horizon_ratio == 0.0 and s_empty.radiative_power_W == 0.0)
	check("empty_tidal_nonzero", s_empty.tidal_pull_2m_N > 2000.0)

	var s_cold := PhysicsScalesV04.evaluate_compression_state(50_000_000, 1.3, 4000.0)
	check("novice_compacted_solid", s_cold.phase == &"compacted_solid" and s_cold.phase_index == 1, str(s_cold))
	check("novice_cold_zero_rad", s_cold.temperature_K < 900.0 and s_cold.radiative_power_W == 0.0, str(s_cold))

	var s_molten := PhysicsScalesV04.evaluate_compression_state(85_000_000, 2.8, 45000.0)
	check("mid_molten_reactor", s_molten.phase == &"molten_reactor" and s_molten.phase_index == 2, str(s_molten))
	check("mid_molten_radiates_heat", s_molten.temperature_K >= 1350.0 and s_molten.radiative_power_W > 3000.0, str(s_molten))

	var s_deg := PhysicsScalesV04.evaluate_compression_state(150_000_000, 5.0, 120000.0)
	check("high_degenerate_core", s_deg.phase == &"degenerate_core" and s_deg.phase_index == 3, str(s_deg))
	check("degenerate_shrinks_radius_and_pries_mortar", s_deg.radius_m < 0.11 and s_deg.tidal_pull_2m_N > 3400.0, str(s_deg))

	var s_bh_fed := PhysicsScalesV04.evaluate_compression_state(250_000_000, 6.5, 220000.0)
	check("apex_fed_horizon", s_bh_fed.phase == &"horizon_collapsed" and s_bh_fed.phase_index == 4, str(s_bh_fed))
	check("horizon_quenches_external_radiation", s_bh_fed.horizon_ratio >= 1.0 and s_bh_fed.radiative_power_W == 0.0, str(s_bh_fed))

	var s_bh_high_g := PhysicsScalesV04.evaluate_compression_state(95_000_000, 10.5, 160000.0)
	check("extreme_g_micro_horizon", s_bh_high_g.phase == &"horizon_collapsed" and s_bh_high_g.horizon_ratio >= 1.0, str(s_bh_high_g))

	# Contact pressure & structural weakening invariants
	var p_slab := PhysicsScalesV04.contact_pressure_Pa(120.0 * 9.8, 0.45)
	var p_core := PhysicsScalesV04.contact_pressure_Pa(120.0 * 9.8, 0.075)
	var stone_p := float(PhysicsScalesV04.STRUCTURAL_TIERS["mortared_stone"]["puncture_limit_Pa"])
	check("slab_under_puncture", p_slab < stone_p, "p_slab=%s stone=%s" % [p_slab, stone_p])
	check("dense_core_exceeds_puncture", p_core > stone_p * 0.35 and p_core > float(PhysicsScalesV04.STRUCTURAL_TIERS["timber_light"]["puncture_limit_Pa"]), "p_core=%s" % p_core)

	check("thermal_weakening_bounds", is_equal_approx(PhysicsScalesV04.thermal_weakening_factor(293.15, 0.0), 1.0)
		and PhysicsScalesV04.thermal_weakening_factor(900.0, 260.0) <= 0.40)

	# Gravity mana rate strictly proportional to volume
	var r2 := PhysicsScalesV04.gravity_mana_rate_micro_s(2.0, 9.8)
	var r8 := PhysicsScalesV04.gravity_mana_rate_micro_s(8.0, 9.8)
	check("mana_proportional_to_volume", r8 == r2 * 4 and r2 > 0, "r2=%d r8=%d" % [r2, r8])

	# Continuous order parameters & comminution helpers
	# Continuous order parameters & comminution helpers across real 720 K -> 3000 K onset
	var prev_rad := -1.0
	var max_rad_jump := 0.0
	for step_w in 120:
		var st := PhysicsScalesV04.evaluate_compression_state(60_000_000, 1.6, float(step_w) * 750.0)
		check("order_params_present_bounded", st.has_all(["compaction_progress", "melt_nucleation", "degenerate_crush", "redshift_quench", "horizon_closure"])
			and st.melt_nucleation >= 0.0 and st.melt_nucleation <= 1.0)
		if prev_rad >= 0.0:
			max_rad_jump = maxf(max_rad_jump, absf(st.radiative_power_W - prev_rad))
		prev_rad = st.radiative_power_W
	check("c1_smooth_melt_radiation_ramp", max_rad_jump < 450.0, "max_jump=%s" % max_rad_jump)
	check("redshift_smooth_progression", s_deg.redshift_quench >= 0.0 and s_bh_fed.redshift_quench == 1.0 and s_bh_fed.horizon_closure == 1.0)
	var roche := PhysicsScalesV04.roche_limit_m(6.5, 120.0, "mortared_stone")
	check("roche_limit_reasonable", roche >= 1.4 and roche <= 2.65, "roche=%s" % roche)
	check("ablation_rate_inner_vs_outer", PhysicsScalesV04.ablation_rate_fraction_s(0.6, 0.2, roche, 6.5) > 0.8
		and PhysicsScalesV04.ablation_rate_fraction_s(3.0, 0.2, roche, 6.5) == 0.0)

	print("GATE_S0_SCALES %d/%d passed" % [passed, passed + failed])
	quit(0 if failed == 0 else 1)
