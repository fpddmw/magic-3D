class_name MediumPhysicsRegistry
extends RefCounted
## Shared physical profiles for world materials and presentation identifiers.

# The registry pairs phases by lot identity. The flow compiler reads only
# the registered names and the enthalpy debit, never presentation metadata.
const PHASE_PAIRS = preload("res://data/magic_v0_5/flow/materials.json")
# Scripted .tres instances must load after GDScript has initialized
# their exported properties. The pair check limits names to registered IDs.
const MotionLaw = preload("res://world_law/capabilities/fluid_constitution.gd")
const SolidLaw = preload("res://world_law/capabilities/solid_constitution.gd")
const HeatLaw = preload("res://world_law/capabilities/phase_constitution.gd")
const _PROFILES := {
	"molten_metal": {
		"density_mg_m3": 7_300_000_000.0, "friction": 0.07, "bounce": 0.0,
		"linear_damp": 0.68, "angular_damp": 0.86, "structural_tier": "loose",
		"strength_factor_N_m2": 0.0, "puncture_limit_Pa": 25000.0,
		"fracture_law": {"mode": "fluid_disperse", "stump_saddle_ratio": 0.0, "max_aspect_ratio": 4.0},
		"presentation_pack": {}, "melt_product_medium": "", "latent_heat_J_mg": 0.0,
	},
	"ice": {
		"density_mg_m3": 917_000_000.0, "friction": 0.06, "bounce": 0.18,
		"linear_damp": 0.02, "angular_damp": 0.15, "structural_tier": "crystalline_ice",
		"strength_factor_N_m2": 820.0, "puncture_limit_Pa": 92000.0,
		"fracture_law": {
			"mode": "conchoidal_radial", "stump_saddle_ratio": 0.28, "max_aspect_ratio": 3.8,
			"radial_fan_weight": 0.72, "cross_cut_weight": 0.55,
		},
		"presentation_pack": {
			"atom_pack": &"B01", "debris_key": &"ice_shatter", "cavity_key": &"irregular_cavity", "audio_family": &"water_ice",
		},
		"melt_product_medium": "water", "latent_heat_J_mg": 0.334,
	},
	"rock": {
		"density_mg_m3": 2_600_000_000.0, "friction": 0.78, "bounce": 0.08,
		"linear_damp": 0.08, "angular_damp": 0.45, "structural_tier": "mortared_stone",
		"strength_factor_N_m2": 1150.0, "puncture_limit_Pa": 185000.0,
		"fracture_law": {
			"mode": "blocky_joint", "stump_saddle_ratio": 0.34, "max_aspect_ratio": 2.0,
			"radial_fan_weight": 0.45, "cross_cut_weight": 0.85,
		},
		"presentation_pack": {
			"atom_pack": &"B02", "debris_key": &"rock_chips", "cavity_key": &"irregular_cavity", "audio_family": &"earth",
		},
		"melt_product_medium": "", "latent_heat_J_mg": 0.0,
	},
	"wood": {
		"density_mg_m3": 700_000_000.0, "friction": 0.55, "bounce": 0.22,
		"linear_damp": 0.05, "angular_damp": 0.28, "structural_tier": "timber_light",
		"strength_factor_N_m2": 680.0, "puncture_limit_Pa": 48000.0,
		"fracture_law": {
			"mode": "fibrous_splinter", "stump_saddle_ratio": 0.25, "max_aspect_ratio": 4.5,
			"radial_fan_weight": 0.25, "cross_cut_weight": 0.30,
		},
		"presentation_pack": {
			"atom_pack": &"B10", "debris_key": &"rock_chips", "cavity_key": &"irregular_cavity", "audio_family": &"earth",
		},
		"melt_product_medium": "", "latent_heat_J_mg": 0.0,
	},
	"metal": {
		"density_mg_m3": 7_800_000_000.0, "friction": 0.38, "bounce": 0.28,
		"linear_damp": 0.03, "angular_damp": 0.20, "structural_tier": "monolith_armor",
		"strength_factor_N_m2": 3600.0, "puncture_limit_Pa": 520000.0,
		"fracture_law": {"mode": "ductile_resist", "stump_saddle_ratio": 0.0, "max_aspect_ratio": 2.5},
		"presentation_pack": {
			"atom_pack": &"B11", "debris_key": &"contact_spark", "cavity_key": &"irregular_cavity", "audio_family": &"earth",
		},
		"melt_product_medium": "", "latent_heat_J_mg": 0.0,
	},
	"water": {
		"density_mg_m3": 998_000_000.0, "friction": 0.02, "bounce": 0.00,
		"linear_damp": 0.45, "angular_damp": 0.60, "structural_tier": "loose",
		"strength_factor_N_m2": 0.0, "puncture_limit_Pa": 25000.0,
		"fracture_law": {"mode": "fluid_disperse", "stump_saddle_ratio": 0.0, "max_aspect_ratio": 4.0},
		"presentation_pack": {},
		"melt_product_medium": "", "latent_heat_J_mg": 0.0,
	},
	"mud": {
		"density_mg_m3": 1_650_000_000.0, "friction": 0.90, "bounce": 0.02,
		"linear_damp": 0.85, "angular_damp": 0.90, "structural_tier": "loose",
		"strength_factor_N_m2": 0.0, "puncture_limit_Pa": 25000.0,
		"fracture_law": {"mode": "viscoplastic_slump", "stump_saddle_ratio": 0.0, "max_aspect_ratio": 3.0},
		"presentation_pack": {},
		"melt_product_medium": "", "latent_heat_J_mg": 0.0,
	},
}

static var _materials: Dictionary[String, PhysicsMaterial]
static var _cache_owners := 0


static func clear_static_caches() -> void:
	_materials.clear()


static func acquire_cache_owner() -> void:
	_cache_owners += 1


static func release_cache_owner() -> void:
	_cache_owners = maxi(0, _cache_owners - 1)
	if _cache_owners == 0:
		clear_static_caches()


static func pair(medium: String) -> Dictionary:
	return PHASE_PAIRS.data.get(medium, {})


static func motion(medium: String) -> MotionLaw:
	if pair(medium).is_empty(): return null
	return load("res://world_law/capabilities/%s_motion.tres" % medium)


static func phase_law(medium: String) -> HeatLaw:
	var spec := pair(medium)
	if spec.is_empty(): return null
	var law: HeatLaw = load("res://world_law/capabilities/%s_phase.tres" % medium)
	if not law or not law.valid() or law.sensible(law.inlet_k) + law.fusion_j_kg != spec.solid_entry_j_kg:
		return null
	return law


## A solid need not have a liquid phase in the game. Unknown media do
## not inherit fracture/heat capabilities from a display fallback.
static func solid_law(medium: String) -> SolidLaw:
	if pair(medium): return phase_law(medium)
	var paths := {"rock":"rock_solid","stone":"rock_solid","wood":"wood_solid"}
	if not paths.has(medium): return null
	var law: SolidLaw = load("res://world_law/capabilities/%s.tres" % paths[medium])
	if not law or not law.valid() or law.solid_density*1.e6!=density_mg_m3(medium): return null
	return law


static func canonical(medium: String) -> String:
	match medium:
		"timber": return "wood"
		"liquid": return "water"
		"stone", "earth", "ballast": return "rock"
		_: return medium if _PROFILES.has(medium) else "rock"


static func profile(medium: String) -> Dictionary:
	return _snapshot(_PROFILES[canonical(medium)])


static func density_mg_m3(medium: String) -> float:
	return _PROFILES[canonical(medium)].density_mg_m3


static func structural_tier(medium: String) -> String:
	return _PROFILES[canonical(medium)].structural_tier


static func fracture_law(medium: String) -> Dictionary:
	return _snapshot(_PROFILES[canonical(medium)].fracture_law)


static func presentation_pack(medium: String) -> Dictionary:
	return _snapshot(_PROFILES[canonical(medium)].presentation_pack)


## Shared resource. Assign it as an override and treat it as read-only.
## Warm the cache before combat so the first spawn needs no allocation.
static func physics_material(medium: String) -> PhysicsMaterial:
	var key := canonical(medium)
	if not _materials.has(key):
		var values: Dictionary = _PROFILES[key]
		var material := PhysicsMaterial.new()
		material.friction = values.friction
		material.rough = false
		material.bounce = values.bounce
		material.absorbent = false
		_materials[key] = material
	return _materials[key]


static func warmup_materials() -> void:
	for medium: String in _PROFILES:
		physics_material(medium)


static func _snapshot(data: Dictionary) -> Dictionary:
	var copy := data.duplicate(true)
	_freeze(copy)
	return copy


static func _freeze(data: Dictionary) -> void:
	for value in data.values():
		if value is Dictionary:
			_freeze(value)
	data.make_read_only()
