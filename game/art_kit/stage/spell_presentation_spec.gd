class_name SpellPresentationSpec
extends Resource
## An immutable presentation plan. The three axes share only their step IDs.

enum Motion { GATHER, DISPERSE, HOLD, REVERSE, DIRECT }
const CAST_MODES := ["instant", "charge_release", "sustained_channel"]
const FLUID_ARCH := &"fluid_arch"
const PRESSURE_LAUNCH := &"pressure_launch"

var _id: StringName
var _media: Dictionary
var _forms: Array
var _lifecycle: Dictionary
var _profile: Dictionary
var _field_focus := false
var _cadence: Dictionary
var cadence: Dictionary:
	get: return _cadence

var id: StringName:
	get: return _id
var medium_appearance: Dictionary:
	get: return _media
var carrier_forms: Array:
	get: return _forms
var lifecycle: Dictionary:
	get: return _lifecycle
var has_field_focus: bool:
	get: return _field_focus
var sustain_mode: String:
	get: return _profile.get("sustain_mode", "instant")
var min_commit_s: float:
	get: return _profile.get("min_commit_s", 0.0)
var max_channel_s: float:
	get: return _profile.get("max_channel_s", 0.0)
var tier: int:
	get: return _profile.get("tier", 2)


static func create(plan_id: StringName, media: Dictionary, forms: Array, cues: Dictionary,
		profile: Dictionary, field_focus: bool, binding := {}) -> SpellPresentationSpec:
	var plan := SpellPresentationSpec.new()
	plan._id = plan_id
	plan._media = _freeze(media)
	plan._forms = _freeze(forms)
	plan._lifecycle = _freeze(cues)
	plan._profile = _freeze(profile)
	plan._field_focus = field_focus
	plan._cadence = _freeze(binding)
	return plan


func valid() -> bool:
	return not id.is_empty() and not medium_appearance.is_empty() and sustain_mode in CAST_MODES \
		and is_finite(min_commit_s) and is_finite(max_channel_s) and min_commit_s >= 0.0 \
		and max_channel_s >= min_commit_s and tier in [1, 2, 3]


static func _freeze(value: Variant) -> Variant:
	if value is Dictionary:
		var result := {}
		for key in value:
			result[key] = _freeze(value[key])
		result.make_read_only()
		return result
	if value is Array:
		var result := []
		for item in value:
			result.append(_freeze(item))
		result.make_read_only()
		return result
	return value
