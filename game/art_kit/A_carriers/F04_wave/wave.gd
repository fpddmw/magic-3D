@tool
extends Node3D
## A07/C05–C06/C29 standalone radial wave carrier (zero child FX/auto-free ownership).

const ARC = "res://art_kit/A_carriers/F03_arc_blade/"
const FLOW = preload(ARC + "textures/energy_flow.png")
const MASK = preload(ARC + "textures/erosion_mask.png")
const RIPPLES = preload("res://art_kit/B_media/pressure/refraction_ripples.png")
const MAX_SEGMENTS := 16

var skin := ShaderMaterial.new()
var measured_radius := 0.0
var art_clock := 0.0
var threshold := -0.035
var _states := PackedVector2Array()
var _count := 0
@onready var lip: MeshInstance3D = $Carrier/Breaker


func _init() -> void:
	_states.resize(MAX_SEGMENTS)
	_states.fill(Vector2(1.0, 0.0))


func _ready() -> void:
	skin.shader = preload(ARC + "arc_blade.gdshader")
	skin.set_shader_parameter("segment_states", _states)
	skin.set_shader_parameter("segment_count", _count)
	for pair in [
		["flow_map", FLOW],
		["erosion_map", MASK],
		["pressure_ripples", RIPPLES],
		["closed_front", true],
		["retreat", 0.0],
		["erosion", threshold],
		["edge_gain", 1.85],
		["reveal", 1.05],
		["family_core", Color(0.84, 0.90, 0.94)],
	]:
		skin.set_shader_parameter(pair[0], pair[1])
	lip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	configure("P01")
	realized(1.2, 0.75, 0.0)


func configure(pack: String) -> void:
	lip.material_override = skin
	skin.set_shader_parameter("gray_preview", pack == "Gray")
	skin.set_shader_parameter("optical_pack", {"P01": 0, "P04": 1, "P15": 2, "Gray": 0}.get(pack, 0))
	skin.set_shader_parameter("distortion", 0.057)
	skin.set_shader_parameter("flow_speed", 2.6 if pack == "P15" else 0.85)


func realized(radius: float, opening: float, _dust_weight: float = 0.0) -> void:
	$Carrier.scale = Vector3(radius, minf(2.5, radius), radius)
	lip.set_blend_shape_value(0, 1.0 - opening)
	measured_radius = radius


func apply_segment_states(alive: PackedFloat32Array, disturb: PackedFloat32Array) -> void:
	var count := alive.size()
	if count != disturb.size() or (count != 0 and (count < 8 or count > MAX_SEGMENTS)):
		return
	for i in count:
		_states[i] = Vector2(clampf(alive[i], 0.0, 1.0), clampf(disturb[i], 0.0, 1.0))
	_count = count
	skin.set_shader_parameter("segment_states", _states)
	skin.set_shader_parameter("segment_count", _count)


func set_erosion(value: float, fall := 0.0) -> void:
	threshold = value
	skin.set_shader_parameter("erosion", threshold)
	lip.set_blend_shape_value(1, clampf(fall, 0.0, 1.0))


func _process(dt: float) -> void:
	art_clock += dt
	skin.set_shader_parameter("art_clock", art_clock)
