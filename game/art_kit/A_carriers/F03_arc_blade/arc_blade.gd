@tool
extends Node3D
## A03/C04–C06 standalone macro open-front blade carrier (zero private VFX/light/orphan spawning).

const HERE = "res://art_kit/A_carriers/F03_arc_blade/"
const SHADER = preload(HERE + "arc_blade.gdshader")
const FLOW = preload(HERE + "textures/energy_flow.png")
const MASK = preload(HERE + "textures/erosion_mask.png")
const RIPPLES = preload("res://art_kit/B_media/pressure/refraction_ripples.png")
const MAX_SEGMENTS := 16

@export_enum("narrow_edge", "wide_crescent") var form := "narrow_edge"
@export_enum("P01", "P04", "P15") var palette := "P01"
@export_range(0.2, 7.0, 0.05, "suffix:m") var width_m := 3.8
@export_range(45.0, 160.0, 1.0, "degrees") var span_deg := 134.0
@export_range(0.0, 3.0, 0.01) var flow_speed := 1.0
@export_range(0.0, 3.0, 0.01) var edge_gain := 1.3
@export_range(0.0, 2.0, 0.01) var density := 1.0
@export_range(0.0, 0.08, 0.001) var distortion := 0.031
@export_group("Windup morphology")
@export_range(0.0, 1.0, 0.01) var crystal_growth := 0.0
@export_range(0.0, 1.0, 0.01) var vortex_compression := 0.0
@export_range(0.0, 1.0, 0.01) var lens_pinch := 0.0
@export_range(0.0, 1.0, 0.01) var preview_charge := 1.0

var skin := ShaderMaterial.new()
var cfg: Dictionary = {}
var blade: MeshInstance3D
var opening: Curve
var hold: Curve
var art_clock := 0.0
var shape_indices := {}
var reveal := 0.0
var _states := PackedVector2Array()
var _count := 0


func _init() -> void:
	_states.resize(MAX_SEGMENTS)
	_states.fill(Vector2(1.0, 0.0))


func _ready() -> void:
	apply_inspector_values()


func apply_inspector_values() -> void:
	configure({}, width_m * 0.5, inverse_lerp(45.0, 160.0, span_deg))
	prepare(preview_charge, 0.0)


func resolve_art(profile: Dictionary) -> Dictionary:
	var art := {
		"curve_id": "C01", "form": form, "palette": palette, "distortion": distortion,
		"edge_gain": edge_gain, "flow_speed": flow_speed, "density": density,
	}
	art.merge(profile, true)
	return art


func configure(profile: Dictionary, radius: float, arc_mix: float) -> void:
	cfg = resolve_art(profile)
	opening = load("res://art_kit/C_dynamics/curves/" + String(cfg.curve_id) + ".tres")
	hold = load("res://art_kit/C_dynamics/curves/C05.tres")
	blade = $Carrier.get_node(cfg.form)
	blade.extra_cull_margin = 0.55
	for node in $Carrier.get_children():
		node.visible = node == blade
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	blade.scale = Vector3.ONE * radius
	for i in blade.get_blend_shape_count():
		shape_indices[blade.mesh.get_blend_shape_name(i)] = i
	skin.shader = SHADER
	skin.set_shader_parameter("segment_states", _states)
	skin.set_shader_parameter("segment_count", _count)
	blade.material_override = skin
	skin.set_shader_parameter("gray_preview", cfg.palette == "Gray")
	skin.set_shader_parameter("flow_map", FLOW)
	skin.set_shader_parameter("erosion_map", MASK)
	skin.set_shader_parameter("pressure_ripples", RIPPLES)
	skin.set_shader_parameter("optical_pack", 0 if cfg.palette == "P01" else (2 if cfg.palette == "P15" else 1))
	skin.set_shader_parameter("distortion", cfg.distortion)
	skin.set_shader_parameter("edge_gain", cfg.edge_gain)
	skin.set_shader_parameter("flow_speed", cfg.flow_speed)
	skin.set_shader_parameter("mist_density", cfg.get("density", 1.0))
	skin.set_shader_parameter("windup_shape", Vector3(
		cfg.get("crystal_growth", crystal_growth),
		cfg.get("vortex_compression", vortex_compression),
		cfg.get("lens_pinch", lens_pinch)))
	skin.set_shader_parameter("optical_absorption", cfg.get("optical_absorption", 0.0))
	apply_optical_transmission(cfg.get("transmission", 1.0))
	skin.set_shader_parameter("cold_edge", cfg.get("cold_edge", 0.38))
	if profile.has("wake_map"):
		skin.set_shader_parameter("wake_map", profile.wake_map)
	skin.set_shader_parameter("family_core", cfg.get("family_core", Color(0.84, 0.90, 0.94)))
	skin.set_shader_parameter("core_hdr", cfg.get("core_hdr", 0.0))
	skin.set_shader_parameter("central_gather", cfg.get("formation", "edge_draw") == "gather_in_place")
	if shape_indices.has("arc_open"):
		blade.set_blend_shape_value(shape_indices.arc_open, arc_mix)
	skin.set_shader_parameter("erosion", -0.035)
	skin.set_shader_parameter("retreat", 0.0)


func apply_optical_transmission(transmission: float) -> void:
	skin.set_shader_parameter("optical_transmission", clampf(transmission, 0.0, 1.0))


func apply_segment_states(alive: PackedFloat32Array, disturb: PackedFloat32Array) -> void:
	var count := alive.size()
	if count != disturb.size() or (count != 0 and (count < 8 or count > MAX_SEGMENTS)):
		return
	for i in count:
		_states[i] = Vector2(clampf(alive[i], 0.0, 1.0), clampf(disturb[i], 0.0, 1.0))
	_count = count
	skin.set_shader_parameter("segment_states", _states)
	skin.set_shader_parameter("segment_count", _count)


func prepare(fraction: float, _apex: float = 0.0) -> void:
	if not blade or not opening:
		return
	var charge := clampf(fraction, 0.0, 1.0)
	reveal = opening.sample_baked(charge)
	skin.set_shader_parameter("windup_envelope", smoothstep(0.0, 0.88, charge))
	skin.set_shader_parameter("reveal", reveal * 1.035)
	if shape_indices.has("unfold_root_to_tip"):
		blade.set_blend_shape_value(shape_indices.unfold_root_to_tip, 1.0 - reveal)
	if shape_indices.has("sweep_bend"):
		blade.set_blend_shape_value(shape_indices.sweep_bend, reveal * 0.52)


func launch() -> void:
	if not blade:
		return
	reveal = 1.0
	if shape_indices.has("sweep_bend"):
		blade.set_blend_shape_value(shape_indices.sweep_bend, 0.0)
	if shape_indices.has("unfold_root_to_tip"):
		blade.set_blend_shape_value(shape_indices.unfold_root_to_tip, 0.0)
	skin.set_shader_parameter("reveal", 1.035)
	skin.set_shader_parameter("windup_envelope", 0.0)


func _process(dt: float) -> void:
	if not blade:
		return
	art_clock += dt
	skin.set_shader_parameter("art_clock", art_clock)
