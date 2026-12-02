class_name StructuralBinding
extends RefCounted
## The attachment limits and thermal history of one WorldRecord.

const AMBIENT_TEMP_K := 293.15

var tier: String
var base_tensile_N: float
var base_shear_N: float
var base_puncture_Pa: float
var temp_K := AMBIENT_TEMP_K
var peak_temp_K := AMBIENT_TEMP_K
var shock_delta_K := 0.0
var weakening_factor := 1.0
var detached := false
var shard_ids: Array[String] = []


func _init(tier_name := "mortared_stone", overrides := {}) -> void:
	tier = tier_name
	var limits := PhysicsScalesV04.structural_tier(tier_name)
	base_tensile_N = _limit(limits, overrides, "tensile_limit_N")
	base_shear_N = _limit(limits, overrides, "shear_limit_N")
	base_puncture_Pa = _limit(limits, overrides, "puncture_limit_Pa")


static func _limit(limits: Dictionary, overrides: Dictionary, key: String) -> float:
	var value: Variant = overrides.get(key)
	if (value is int or value is float) and is_finite(float(value)) and value >= 0:
		return float(value)
	return limits[key]


func record_thermal_state(new_temp_K: float) -> void:
	if detached or not is_finite(new_temp_K) or new_temp_K < 0.0:
		return
	# A cold start has no prior heating. After heating, cooling samples retain
	# the largest drop from the historical peak.
	if new_temp_K < temp_K and peak_temp_K > AMBIENT_TEMP_K:
		shock_delta_K = maxf(shock_delta_K, peak_temp_K - new_temp_K)
	temp_K = new_temp_K
	peak_temp_K = maxf(peak_temp_K, new_temp_K)
	weakening_factor = PhysicsScalesV04.thermal_weakening_factor(peak_temp_K, shock_delta_K)


func effective_tensile_N() -> float:
	return base_tensile_N * weakening_factor


func effective_shear_N() -> float:
	return base_shear_N * weakening_factor



func effective_puncture_Pa() -> float:
	return base_puncture_Pa * weakening_factor


func fracture_shard_count(medium: String) -> int:
	if medium == "wood":
		return 3
	if medium == "ice" or tier == "monolith_armor":
		return 5
	return 4
