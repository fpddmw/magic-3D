extends RefCounted
## Shared visual resources. Never write shader uniforms on a profile's material.
const Palette = preload("res://art_kit/stage/spell_palette.gd")
const Rock = preload("res://art_kit/B_media/rock/rock_stylized.tres")
const Ice = preload("res://art_kit/B_media/ice/ice_solid_kit.tres")
const Water = preload("res://art_kit/B_media/water/water_surface_stylized.tres")
const Air = preload("res://art_kit/B_media/thermal/heat_haze.tres")
const Fire = preload("res://art_kit/B_media/thermal/fire_veil.tres")
const Wood = preload("res://art_kit/B_media/thermal/burning_wood.tres")
const Mist = preload("res://art_kit/B_media/rock/powder_card.tres")
const Ribbon = preload("res://art_kit/B_media/fluid_textures/fluid_ribbon_8x8.png")
const Burst = preload("res://art_kit/B_media/fluid_textures/fluid_burst_8x8.png")
const Chill = preload("res://art_kit/B_media/fluid_textures/fluid_chill_8x8.png")
const Ring = preload("res://art_kit/B_media/fluid_textures/fluid_ring_8x8.png")
const SolidIce = preload("res://art_kit/B_media/ice/ice_stylized_solid_v2.gdshader")
const IceKitNormal = preload("res://art_kit/B_media/ice/textures/kit_ice_normal_v2_3.png")
const IceKitMasks = preload("res://art_kit/B_media/ice/textures/kit_ice_masks_v2_3.png")
const IceInteriorCracks = preload("res://art_kit/B_media/ice/textures/ice_interior_cracks_v2_3.png")
const IceSnowRimeGrain = preload("res://art_kit/B_media/ice/textures/ice_snow_rime_grain_v2_5.png")
const IceFissures = preload("res://art_kit/B_media/ice/textures/ice_v2_frost_fissure_packed.png")
const IceFacets = preload("res://art_kit/B_media/ice/textures/ice_v2_facet_normal.png")
const RockBrush = preload("res://art_kit/B_media/rock/textures/slate_brush_stylized.png")
const RockRelief = preload("res://art_kit/B_media/rock/textures/slate_relief_stylized.png")

const ALIASES := {
	"earth":"rock", "heat":"fire", "aether":"air", "ambient_air":"air", "timber":"wood", "stone":"rock",
	"rime":"frost", "water_vapor":"steam",
}
const PROFILES := {
	"rock": [Rock, Burst, 0, &"clipped_shards", &"vapor_mist", &"earth"],
	"water": [Water, Chill, 3, &"ice_cavity_rim", &"vapor_mist", &"water_ice"],
	"ice": [Ice, Chill, 2, &"ice_flakes", &"ice_flakes", &"water_ice"],
	"snow": [Ice, Chill, 3, &"ice_flakes", &"vapor_mist", &"water_ice"],
	"frost": [Ice, Chill, 3, &"ice_flakes", &"vapor_mist", &"water_ice"],
	"steam": [Mist, Chill, 3, &"vapor_mist", &"vapor_mist", &"water_ice"],
	"fire": [Fire, Burst, 1, &"vapor_mist", &"vapor_mist", &"fire"],
	"air": [Air, Ribbon, 0, &"vapor_mist", &"vapor_mist", &"aether"],
	"gravity": [Air, Ring, 4, &"clipped_shards", &"vapor_mist", &"gravity_void"],
	"light": [Air, Ring, 0, &"vapor_mist", &"vapor_mist", &"light_ward"],
	"electric": [Air, Ribbon, 1, &"vapor_mist", &"vapor_mist", &"electric"],
	"wood": [Wood, Burst, 0, &"clipped_shards", &"vapor_mist", &"earth"],
	"mist": [Mist, Chill, 3, &"vapor_mist", &"vapor_mist", &"water_ice"],
}
static var _solid_pairs: Dictionary
static var _cache_owners := 0


static func clear_static_caches() -> void:
	_solid_pairs = {}


static func acquire_cache_owner() -> void:
	_cache_owners += 1


static func release_cache_owner() -> void:
	_cache_owners = maxi(0, _cache_owners - 1)
	if _cache_owners == 0:
		clear_static_caches()


static func build_stylized_ice_material(is_cleavage: bool = false, baked_kit_uv: bool = false) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.resource_name = "ice_cut" if is_cleavage else "ice_ext"
	material.shader = SolidIce
	material.set_shader_parameter("has_baked_kit_uv", baked_kit_uv)
	material.set_shader_parameter("is_cleavage_slot", is_cleavage)
	material.set_shader_parameter("kit_normal_tex", IceKitNormal)
	material.set_shader_parameter("kit_masks_tex", IceKitMasks)
	material.set_shader_parameter("interior_cracks_tex", IceInteriorCracks)
	material.set_shader_parameter("cleavage_normal_tex", IceFacets)
	material.set_shader_parameter("snow_rime_grain_tex", IceSnowRimeGrain)
	material.set_shader_parameter("porosity_air", 0.05)
	material.set_shader_parameter("load_stress_ratio", 0.0)
	material.set_shader_parameter("freeze_front_progress", 1.0)
	return material


static func warmup_solid_pairs() -> void:
	if not _solid_pairs.is_empty():
		return
	var ice: Array[Material] = []
	for cut in [false, true]:
		ice.append(build_stylized_ice_material(cut, false))
	var rock_cut := StandardMaterial3D.new()
	rock_cut.resource_name = "rock_cut"
	rock_cut.albedo_color = Color(0.36, 0.42, 0.44)
	rock_cut.roughness = 0.92
	rock_cut.albedo_texture = RockBrush
	rock_cut.normal_enabled = true
	rock_cut.normal_texture = RockRelief
	var rock: Array[Material] = [Rock, rock_cut]
	ice.make_read_only()
	rock.make_read_only()
	_solid_pairs = {"ice": ice, "rock": rock}
	_solid_pairs.make_read_only()


static func solid_pair(medium: String) -> Array:
	warmup_solid_pairs()
	return _solid_pairs.get(key_for(medium), [])


static func key_for(medium: String) -> String:
	var key: String = ALIASES.get(medium, medium)
	return key if PROFILES.has(key) else "air"


static func appearance(medium: String) -> Dictionary:
	var key := key_for(medium)
	var row: Array = PROFILES[key]
	var dyes := Palette.colors(Palette.family("earth" if key == "wood" else key))
	return {"medium":key, "material":row[0], "atlas":row[1], "mark_kind":row[2],
		"debris":row[3], "mist":row[4], "audio_family":row[5], "dye":dyes[0], "core":dyes[1], "shade":dyes[2]}
