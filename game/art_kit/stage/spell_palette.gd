extends RefCounted
## Shared sRGB dye, luminous core and secondary pigment.
const FAMILIES := {
	"light_ward": [Color("#f5dfa3"), Color("#fff6d6"), Color("#d9b563")],
	"water_ice": [Color("#7bd3db"), Color("#d2fafd"), Color("#2fbcc3")],
	"fire": [Color("#ff7a2e"), Color("#ffd27d"), Color("#8f2d14")],
	"electric": [Color("#c69cff"), Color("#f4ebff"), Color("#7d52e6")],
	"gravity_void": [Color("#6d5ce8"), Color("#d2e2ff"), Color("#120b20")],
	"aether": [Color("#8ae6df"), Color("#e2fcf9"), Color("#4ca8a6")],
	"earth": [Color("#9a876c"), Color("#d6c3a5"), Color("#524436")],
}
const NATURE := {
	"gravity": "gravity_void", "water": "water_ice", "ice": "water_ice", "fire": "fire",
	"heat": "fire", "electric": "electric", "light": "light_ward", "air": "aether",
	"aether": "aether", "mist": "water_ice", "earth": "earth", "rock": "earth",
}
const SURFACE_MARKS := [Color("#45372d"), Color("#292a2d"), Color("#a1cbd9"), Color("#56777d"), Color("#241a42")]

static func family(nature: String) -> String:
	return NATURE.get(nature, "aether")

static func colors(key: String) -> Array:
	return FAMILIES.get(key, FAMILIES.aether).duplicate()

static func mark(kind: int) -> Color:
	return SURFACE_MARKS[clampi(kind, 0, SURFACE_MARKS.size() - 1)]
