@tool
extends "res://art_kit/effects/front_carrier.gd"

const HERE = "res://art_kit/families/F03_arc_blade/"
const SHADER = preload(HERE + "arc_blade.gdshader")
const FLOW = preload(HERE + "textures/energy_flow.png")
const MASK = preload(HERE + "textures/erosion_mask.png")
const RIPPLES = preload("res://art_kit/media/pressure/refraction_ripples.png")
const AIR = preload("res://assets/audio/observatory/release.wav")
const CHARGE = preload("res://assets/audio/observatory/foundation.wav")
@export_enum("narrow_edge","wide_crescent") var form := "narrow_edge"
@export_enum("P01","P04","P15") var palette := "P01"
@export_range(.2,7.,.05,"suffix:m") var width_m := 3.8
@export_range(45.,160.,1.,"degrees") var span_deg := 134.
@export_range(0.,3.,.01) var flow_speed := 1.
@export_range(0.,3.,.01) var edge_gain := 1.3
@export_range(0.,2.,.01) var density := 1.
@export_range(0.,.08,.001) var distortion := .031
@export_group("Windup morphology")
@export_range(0.,1.,.01) var crystal_growth := 0.
@export_range(0.,1.,.01) var vortex_compression := 0.
@export_range(0.,1.,.01) var lens_pinch := 0.
@export_range(0.,1.,.01) var preview_charge := 1.
var inspector_state: Array = []
var cfg: Dictionary
var blade: MeshInstance3D
var opening: Curve
var hold: Curve
var art_clock := 0.
var exit_clock := -1.
var wake: GPUParticles3D
var birth: Node3D
var dimmer: OmniLight3D
var ending := ""
var erosion_at_exit := -.035
var retract_at_exit := 0.
var retreat_at_exit := 0.
var shape_indices := {}
var camera_weight := 0.
var travel := false
var reveal := 0.

# A placed instance opens directly as a live silver blade in any 3D scene.
# An owner can then supply a recipe, socket transform and committed physics events.
func _ready() -> void:
	apply_inspector_values()


func apply_inspector_values() -> void:
	inspector_state = inspector_values()
	configure({}, width_m*.5, inverse_lerp(45.,160.,span_deg))
	prepare(preview_charge,0.)


func inspector_values() -> Array:
	return [form,palette,width_m,span_deg,flow_speed,edge_gain,density,distortion,
		crystal_growth,vortex_compression,lens_pinch,preview_charge]


# The medium supplies presentation defaults. A recipe can override any art
# parameter, including the windup geometry, independently of the palette.
func resolve_art(profile: Dictionary) -> Dictionary:
	var art := {"curve_id":"C01", "form":form, "palette":palette, "distortion":distortion,
		"edge_gain":edge_gain, "flow_speed":flow_speed, "density":density, "weight":0.,
		"env_weight":0., "air_db":-4., "air_pitch":1., "tail_s":.75}
	if profile.has("medium_behavior"):
		var file := FileAccess.open(profile.medium_behavior, FileAccess.READ)
		var behavior = JSON.parse_string(file.get_as_text()) if file else null
		if behavior is Dictionary:
			art.merge(behavior.get("art", {}), true)
			if behavior.has("contact_atom"):
				art.contact_atom = behavior.contact_atom
			var variants: Dictionary = behavior.get("shading", {})
			art.merge(variants.get(profile.get("shading", ""), {}), true)
		else:
			push_error("Cannot read front presentation: %s" % profile.medium_behavior)
	art.merge(profile, true)
	return art

func configure(profile: Dictionary, radius: float, arc_mix: float) -> void:
	cfg = resolve_art(profile)
	contact_atom = cfg.get("contact_atom", {})
	opening = load("res://art_kit/curves/" + cfg.curve_id + ".tres")
	hold = load("res://art_kit/curves/C05.tres")
	blade = $Carrier.get_node(cfg.form)
	front_surface = blade
	blade.extra_cull_margin = .55
	for node in $Carrier.get_children():
		node.visible = node == blade
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	blade.scale = Vector3.ONE * radius
	blade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in blade.get_blend_shape_count():
		shape_indices[blade.mesh.get_blend_shape_name(i)] = i
	skin.shader = SHADER
	bind_segment_material(skin)
	blade.material_override = skin
	skin.set_shader_parameter("gray_preview",cfg.palette=="Gray")
	skin.set_shader_parameter("flow_map", FLOW)
	skin.set_shader_parameter("erosion_map", MASK)
	skin.set_shader_parameter("pressure_ripples", RIPPLES)
	skin.set_shader_parameter("optical_pack", 0 if cfg.palette=="P01" else (2 if cfg.palette=="P15" else 1))
	skin.set_shader_parameter("distortion",cfg.distortion)
	skin.set_shader_parameter("edge_gain", cfg.edge_gain)
	skin.set_shader_parameter("flow_speed", cfg.flow_speed)
	skin.set_shader_parameter("mist_density",cfg.get("density",1.))
	skin.set_shader_parameter("windup_shape", Vector3(cfg.get("crystal_growth", crystal_growth),
		cfg.get("vortex_compression", vortex_compression), cfg.get("lens_pinch", lens_pinch)))
	skin.set_shader_parameter("optical_absorption", cfg.get("optical_absorption", 0.))
	apply_optical_transmission(cfg.get("transmission", 1.))
	skin.set_shader_parameter("cold_edge", cfg.get("cold_edge", .38))
	if profile.has("wake_map"):
		skin.set_shader_parameter("wake_map",profile.wake_map)
	skin.set_shader_parameter("family_core", cfg.get("family_core", Color.WHITE))
	skin.set_shader_parameter("core_hdr", cfg.get("core_hdr", 0.))
	skin.set_shader_parameter("central_gather",cfg.get("formation","edge_draw")=="gather_in_place")
	blade.set_blend_shape_value(shape_indices.arc_open, arc_mix)
	skin.set_shader_parameter("erosion",-.035)
	skin.set_shader_parameter("retreat",0.)
	prepare(0., 0.)
	if cfg.weight > .65:
		voice(CHARGE, -6., .88)


func apply_optical_transmission(transmission: float) -> void:
	skin.set_shader_parameter("optical_transmission", clampf(transmission, 0., 1.))

func voice(clip: AudioStream, db: float, pitch: float) -> void:
	if Engine.is_editor_hint() or DisplayServer.get_name() == "headless":
		return
	$Voice.stream = clip
	$Voice.volume_db = db
	$Voice.pitch_scale = pitch
	$Voice.play()

func prepare(fraction: float, apex: float) -> void:
	var charge := clampf(fraction, 0., 1.)
	reveal = opening.sample_baked(charge)
	skin.set_shader_parameter("windup_envelope", smoothstep(0., .88, charge))
	skin.set_shader_parameter("reveal", reveal*1.035)
	blade.set_blend_shape_value(shape_indices.unfold_root_to_tip, 1.-reveal)
	blade.set_blend_shape_value(shape_indices.sweep_bend, reveal*.52)
	camera_weight = smoothstep(.65,.95,cfg.weight)*reveal
	if dimmer:
		dimmer.light_energy = cfg.env_weight * (reveal + .18*hold.sample_baked(apex))

func launch() -> void:
	travel = true
	reveal = 1.
	camera_weight = 0.
	if dimmer:
		dimmer.light_energy = 0.
	blade.set_blend_shape_value(shape_indices.sweep_bend, 0.)
	blade.set_blend_shape_value(shape_indices.unfold_root_to_tip, 0.)
	skin.set_shader_parameter("reveal", 1.035)
	skin.set_shader_parameter("windup_envelope", 0.)
	if cfg.has("wake_atom"):
		wake = MOUNT.attach(self, cfg.wake_atom)
	if cfg.get("launch_voice", true):
		voice(AIR, cfg.air_db, cfg.air_pitch)

func enter_birth() -> void:
	if cfg.has("pressure_atom"):
		dimmer = MOUNT.attach(self, cfg.pressure_atom)
	if cfg.has("birth_atom"):
		birth = MOUNT.attach(self, cfg.birth_atom)
		birth.sample(0.)

func finish(reason: String) -> void:
	if exit_clock >= 0.:
		return
	ending = reason
	erosion_at_exit = skin.get_shader_parameter("erosion")
	retreat_at_exit = skin.get_shader_parameter("retreat")
	retract_at_exit = blade.get_blend_shape_value(shape_indices.edge_retract)
	exit_clock = 0.
	camera_weight = 0.
	if wake:
		wake.emitting = false
		wake.reparent(get_parent(), true)
		wake.create_tween().tween_callback(wake.queue_free).set_delay(wake.lifetime + .05)
		wake = null
	if dimmer:
		dimmer.create_tween().tween_property(dimmer, "light_energy", 0., .16)
	if birth and birth.visible:
		var release := birth.create_tween().set_parallel()
		release.tween_property(birth, "scale", Vector3.ONE * .001, .18)
		release.tween_method(func(db: float): birth.S14.set_duck(birth.get_instance_id(), db), birth.duck_db, 0., .18)
		release.tween_property(birth.get_node("D01"), "light_energy", 0., .18)
		release.chain().tween_callback(birth.queue_free)
	if not travel:
		$Voice.stop()

func _process(dt: float) -> void:
	if Engine.is_editor_hint() and inspector_state != inspector_values():
		apply_inspector_values()
	if not blade:
		return
	art_clock += dt
	skin.set_shader_parameter("art_clock", art_clock)

	if exit_clock < 0.:
		return
	exit_clock += dt
	var t := clampf(exit_clock/cfg.tail_s, 0., 1.)
	sample_tail(t)
	if t >= 1.:
		blade.visible = false
		if not $Voice.playing:
			queue_free()

func sample_tail(t: float) -> void:
	if ending == "released":
		var retract := lerpf(retract_at_exit,1.,smoothstep(0.,1.,t))
		skin.set_shader_parameter("retreat", lerpf(retreat_at_exit, 1., smoothstep(0.,1.,t)))
		blade.set_blend_shape_value(shape_indices.edge_retract, retract)
	else:
		var erosion := lerpf(erosion_at_exit, 1.05, pow(t,.80 if ending=="interrupted" else 1.15))
		skin.set_shader_parameter("erosion",erosion)
