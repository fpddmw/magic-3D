extends RefCounted
## Shared visual resources. Never write shader uniforms on a profile's material.
const Palette = preload("spell_palette.gd")
const Rock = preload("res://art_kit/media/rock/rock_stylized.tres")
const Ice = preload("res://art_kit/media/ice/ice_surface_stylized.tres")
const Water = preload("res://art_kit/media/water/water_surface_stylized.tres")
const Air = preload("res://art_kit/media/thermal/heat_haze.tres")
const Fire = preload("res://art_kit/media/thermal/fire_veil.tres")
const Wood = preload("res://art_kit/media/thermal/burning_wood.tres")
const Mist = preload("res://art_kit/media/rock/powder_card.tres")
const Ribbon = preload("textures/fluid_ribbon_8x8.png")
const Burst = preload("textures/fluid_burst_8x8.png")
const Chill = preload("textures/fluid_chill_8x8.png")
const Ring = preload("textures/fluid_ring_8x8.png")

const ALIASES := {
	"earth":"rock", "heat":"fire", "aether":"air", "ambient_air":"air", "timber":"wood", "stone":"rock",
}
const PROFILES := {
	"rock":[Rock, Burst, 0, &"rock_chips", &"dust_ring", &"earth"],
	"water":[Water, Chill, 3, &"frost_attach", &"steam", &"water_ice"],
	"ice":[Ice, Chill, 2, &"ice_shatter", &"frost_attach", &"water_ice"],
	"fire":[Fire, Burst, 1, &"ember_ignite", &"steam", &"fire"],
	"air":[Air, Ribbon, 0, &"contact_spark", &"dust_ring", &"aether"],
	"gravity":[Air, Ring, 4, &"rock_chips", &"dust_ring", &"gravity_void"],
	"light":[Air, Ring, 0, &"contact_spark", &"dust_ring", &"light_ward"],
	"electric":[Air, Ribbon, 1, &"contact_spark", &"dust_ring", &"electric"],
	"wood":[Wood, Burst, 0, &"rock_chips", &"dust_ring", &"earth"],
	"mist":[Mist, Chill, 3, &"frost_attach", &"steam", &"water_ice"],
}


static func key_for(medium: String) -> String:
	var key: String = ALIASES.get(medium, medium)
	return key if PROFILES.has(key) else "air"


static func appearance(medium: String) -> Dictionary:
	var key := key_for(medium)
	var row: Array = PROFILES[key]
	var dyes := Palette.colors(Palette.family("earth" if key == "wood" else key))
	return {"medium":key, "material":row[0], "atlas":row[1], "mark_kind":row[2],
		"debris":row[3], "mist":row[4], "audio_family":row[5], "dye":dyes[0], "core":dyes[1], "shade":dyes[2]}
