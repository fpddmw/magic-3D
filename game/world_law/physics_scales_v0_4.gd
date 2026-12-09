class_name PhysicsScalesV04
extends RefCounted
## Stage 0 deterministic physical scales and phase equations shared across
## WorldLaw capabilities, AtomBench look-dev, and SpellReadoutBus adapters.

const G0_M_S2 := 9.8

const STRUCTURAL_TIERS := {
	"loose": {"tensile_limit_N": 0.0, "shear_limit_N": 0.0, "puncture_limit_Pa": 25000.0},
	"timber_light": {"tensile_limit_N": 850.0, "shear_limit_N": 620.0, "puncture_limit_Pa": 48000.0},
	"mortared_stone": {"tensile_limit_N": 3400.0, "shear_limit_N": 2800.0, "puncture_limit_Pa": 185000.0},
	"monolith_armor": {"tensile_limit_N": 9200.0, "shear_limit_N": 7600.0, "puncture_limit_Pa": 520000.0},
	"crystalline_ice": {"tensile_limit_N": 1150.0, "shear_limit_N": 920.0, "puncture_limit_Pa": 92000.0},
}


static func structural_tier(tier_name: String) -> Dictionary:
	return STRUCTURAL_TIERS.get(tier_name, STRUCTURAL_TIERS["mortared_stone"]).duplicate()


static func thermal_weakening_factor(temp_K: float, shock_delta_K: float) -> float:
	var heat_term := clampf((temp_K - 520.0) / 380.0, 0.0, 1.0)
	var shock_term := clampf((shock_delta_K - 120.0) / 140.0, 0.0, 1.0)
	return clampf(1.0 - 0.65 * maxf(heat_term, shock_term), 0.35, 1.0)


static func contact_pressure_Pa(force_N: float, contact_radius_m: float) -> float:
	return maxf(0.0, force_N) / maxf(PI * contact_radius_m * contact_radius_m, 1.0e-4)


static func gravity_mana_rate_micro_s(volume_m3: float, delta_g_m_s2: float) -> int:
	return roundi(maxf(0.0, volume_m3) * pow(absf(delta_g_m_s2) / G0_M_S2, 1.5) * 420000.0)


static func roche_limit_m(field_G: float, core_mass_kg: float, tier_name := "mortared_stone") -> float:
	var tier := structural_tier(tier_name)
	var tensile := maxf(250.0, float(tier.get("tensile_limit_N", 3400.0)))
	var strength_scale := clampf(pow(3400.0 / tensile, 0.22), 0.78, 1.48)
	return clampf((1.15 + 0.14 * maxf(0.0, field_G) + 0.35 * log(1.0 + maxf(0.0, core_mass_kg) / 40.0)) * strength_scale, 1.25, 2.65)


static func tidal_stress_ratio(distance_m: float, body_span_m: float, field_G: float, core_mass_kg: float, effective_tensile_N: float) -> float:
	var d := maxf(distance_m, 0.35)
	var pull_N := 280.0 * maxf(0.0, field_G) * (1.0 + maxf(0.0, core_mass_kg) / 65.0) * clampf(maxf(body_span_m, 0.25) / 0.55, 0.5, 2.2) / (0.45 + 0.25 * d * d)
	return pull_N / maxf(effective_tensile_N, 120.0)


static func ablation_rate_fraction_s(distance_m: float, core_radius_m: float, roche_m: float, field_G: float) -> float:
	var inner_m := clampf(maxf(core_radius_m * 1.8 + 0.72, roche_m * 0.62), 0.75, 1.25)
	if distance_m > inner_m:
		return 0.0
	var proximity := 1.0 - smoothstep(core_radius_m * 0.9, inner_m, distance_m)
	return clampf((0.95 + 0.22 * maxf(0.0, field_G)) * (0.45 + 0.95 * proximity), 0.85, 2.8)


static func evaluate_compression_state(mass_mg: int, field_G: float, compression_work_J: float) -> Dictionary:
	var g := maxf(0.0, field_G)
	var mass_kg := float(maxi(0, mass_mg)) / 1.0e6
	if mass_mg < 1_000_000:
		return {
			"phase": &"bare_well",
			"phase_index": 0,
			"mass_kg": mass_kg,
			"radius_m": 0.0,
			"horizon_radius_m": 0.0,
			"horizon_ratio": 0.0,
			"temperature_K": 293.15,
			"density_kg_m3": 0.0,
			"tidal_pull_2m_N": g * 380.0,
			"radiative_power_W": 0.0,
			"pressure_index": 0.0,
			"compaction_progress": 0.0,
			"melt_nucleation": 0.0,
			"degenerate_crush": 0.0,
			"redshift_quench": 0.0,
			"horizon_closure": 0.0,
		}
	var rho0 := 950.0
	var work := maxf(0.0, compression_work_J)
	var pi_index := pow(g, 1.10) * pow(mass_kg / 60.0, 0.55) + work / 160000.0
	var deg_term := pow(maxf(0.0, pi_index - 4.0), 2.05)
	var rho := rho0 * (1.0 + 0.55 * pi_index + 0.85 * deg_term)
	var vol := mass_kg / rho
	var radius := pow((3.0 * vol) / (4.0 * PI), 1.0 / 3.0)
	var temp_k := minf(14000.0, 293.15 + (work / (maxf(12.0, mass_kg) * 380.0)) + 290.0 * pow(pi_index, 1.32))
	var rs := 0.000026 * pow(g, 1.85) * pow(mass_kg, 0.90)
	var chi := rs / maxf(radius, 1.0e-4)
	var tidal_2m := 280.0 * g * (1.0 + mass_kg / 65.0)
	var compaction_progress := smoothstep(0.0, 18.0, mass_kg)
	var melt_nucleation := smoothstep(880.0, 1950.0, temp_k)
	var degenerate_crush := clampf(maxf(smoothstep(2.4, 5.2, pi_index), smoothstep(3400.0, 5600.0, temp_k)), 0.0, 1.0)
	var redshift_quench := smoothstep(0.68, 1.0, chi)
	var horizon_closure := smoothstep(0.96, 1.04, chi)
	var horizon_quench := 1.0 - redshift_quench
	var base_rad := smoothstep(920.0, 1350.0, temp_k) * 3600.0 * pow(maxf(temp_k, 920.0) / 1600.0, 2.1) * (radius / 0.22)
	var rad_w := base_rad * horizon_quench
	var phase := &"compacted_solid"
	var phase_index := 1
	if chi >= 1.0:
		phase = &"horizon_collapsed"
		phase_index = 4
	elif deg_term >= 2.2 or temp_k >= 4600.0:
		phase = &"degenerate_core"
		phase_index = 3
	elif temp_k >= 1350.0:
		phase = &"molten_reactor"
		phase_index = 2
	return {
		"phase": phase,
		"phase_index": phase_index,
		"mass_kg": mass_kg,
		"radius_m": radius,
		"horizon_radius_m": rs,
		"horizon_ratio": chi,
		"temperature_K": temp_k,
		"density_kg_m3": rho,
		"tidal_pull_2m_N": tidal_2m,
		"radiative_power_W": rad_w,
		"pressure_index": pi_index,
		"compaction_progress": compaction_progress,
		"melt_nucleation": melt_nucleation,
		"degenerate_crush": degenerate_crush,
		"redshift_quench": redshift_quench,
		"horizon_closure": horizon_closure,
	}
