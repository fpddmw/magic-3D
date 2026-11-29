extends "res://art_kit/effects/front_carrier.gd"
const ARC = "res://art_kit/families/F03_arc_blade/"
const FLOW = preload(ARC + "textures/energy_flow.png")
const MASK = preload(ARC + "textures/erosion_mask.png")
const RIPPLES = preload("res://art_kit/media/pressure/refraction_ripples.png")
var front_atom: Node3D
var measured_radius := 0.
var art_clock := 0.
var threshold := -.035
var at_cut := -.035
var fall := 0.
var fall_at_cut := 0.
var tail := -1.
var dust_level := 0.
var dust_at_cut := 0.
@onready var lip: MeshInstance3D = $Carrier/Breaker


func _ready() -> void:
	front_surface = lip
	skin.shader = preload(ARC + "arc_blade.gdshader")
	bind_segment_material(skin)
	for pair in [
		["flow_map", FLOW],
		["erosion_map", MASK],
		["pressure_ripples", RIPPLES],
		["closed_front", true],
		["retreat", 0.],
		["erosion", threshold],
		["edge_gain", 1.85],
		["reveal", 1.05]
	]:
		skin.set_shader_parameter(pair[0], pair[1])
	lip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	configure("P15")
	realized(.2, 0., 0.)


func configure(pack: String) -> void:
	lip.material_override = skin
	skin.set_shader_parameter("gray_preview", pack == "Gray")
	skin.set_shader_parameter("optical_pack", {"P01": 0, "P04": 1, "P15": 2, "Gray": 0}[pack])
	skin.set_shader_parameter("distortion", .057)
	skin.set_shader_parameter("flow_speed", 2.6 if pack == "P15" else .85)


func mount_front(config: Dictionary) -> void:
	if config.has("contact_atom"):
		contact_atom = config.contact_atom
	front_atom = MOUNT.attach(self, config)
	if front_atom.has_method("segment_materials"):
		for material: ShaderMaterial in front_atom.segment_materials():
			bind_segment_material(material)


func realized(radius: float, opening: float, dust_weight: float) -> void:
	$Carrier.scale = Vector3(radius, minf(2.5, radius), radius)
	lip.set_blend_shape_value(0, 1. - opening)
	measured_radius = radius
	dust_level = dust_weight
	if front_atom:
		front_atom.realized(radius, dust_level)


func finish(_reason: String) -> void:
	at_cut = threshold
	fall_at_cut = fall
	dust_at_cut = dust_level
	tail = 0.


func sample_tail(t: float) -> void:
	threshold = lerpf(at_cut, 1.055, t)
	fall = lerpf(fall_at_cut, 1., smoothstep(0., 1., t))
	skin.set_shader_parameter("erosion", threshold)
	lip.set_blend_shape_value(1, fall)
	dust_level = dust_at_cut * (1. - t)
	if front_atom:
		front_atom.realized(measured_radius, dust_level)


func _process(dt: float) -> void:
	art_clock += dt
	skin.set_shader_parameter("art_clock", art_clock)
	if tail >= 0.:
		tail += dt
		sample_tail(minf(1., tail / .88))
		if tail >= .88:
			queue_free()


func inspect_state(index: int, p: float, pack: String) -> void:
	configure(pack)
	threshold = -.035
	fall = 0.
	tail = -1.
	skin.set_shader_parameter("erosion", threshold)
	skin.set_shader_parameter("art_clock", p)
	lip.set_blend_shape_value(1, 0.)
	match index:
		0:
			realized(lerpf(1.28, .32, p), .15 * p, 0.)
		1:
			realized(lerpf(.32, 2.08, p), p, 0.)
		2:
			realized(2.08, 1., 0.)
			finish("completed")
			sample_tail(p)
			tail = -1.
