@tool
class_name LitVaporMistAtom
extends Node3D
## D03 / D09 standalone lit Mie-scattering vapor, subcooled mist, and aerial snow particle atom.
## Pure standalone GPUParticles3D asset (zero unlit fog glow, zero built-in light/sound/shockwave triggers).

const MIST_SHADER := preload("res://art_kit/D_events/D03_lit_vapor_mist/ice_spectacle_mist_v2.gdshader")
const MIST_ATLAS := preload("res://art_kit/B_media/thermal/textures/steam_plume_8x8.png")
const FROST_TEX := preload("res://art_kit/B_media/ice/textures/ice_v2_frost_fissure_packed.png")
const FOAM_TEX := preload("res://art_kit/B_media/water/textures/foam.png")

@export_enum("ColdMist:0", "SnowFlake:2", "VaporCloud:3", "WindStreamline:4") var fx_mode := 3
@export_range(0.0, 2.5, 0.05) var intensity := 1.0
@export_range(0.0, 1.0, 0.02) var extinction_alpha := 0.85
@export_range(0.0, 1.0, 0.02) var porosity_air := 0.15
@export_range(0.3, 4.0, 0.05, "suffix:m") var emission_radius_m := 0.9

@onready var particles: GPUParticles3D = $MistParticles
var shader_mat: ShaderMaterial
var _proc_mat: ParticleProcessMaterial


func _ready() -> void:
	_ensure_material()
	apply_state(true)


func _ensure_material() -> void:
	if shader_mat != null or not is_instance_valid(particles):
		return
	shader_mat = ShaderMaterial.new()
	shader_mat.shader = MIST_SHADER
	shader_mat.set_shader_parameter("mist_atlas", MIST_ATLAS)
	shader_mat.set_shader_parameter("frost_fissure_tex", FROST_TEX)
	shader_mat.set_shader_parameter("foam_map", FOAM_TEX)

	var qm := QuadMesh.new()
	qm.size = Vector2(1.45, 1.45)
	qm.material = shader_mat

	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.16, 0.70, 1.0])
	grad.colors = PackedColorArray([
		Color(1, 1, 1, 0.0),
		Color(1, 1, 1, 0.88),
		Color(1, 1, 1, 0.48),
		Color(1, 1, 1, 0.0),
	])
	var ramp := GradientTexture1D.new()
	ramp.gradient = grad

	_proc_mat = ParticleProcessMaterial.new()
	_proc_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	_proc_mat.emission_sphere_radius = maxf(0.15, emission_radius_m)
	_proc_mat.spread = 28.0
	_proc_mat.color_ramp = ramp

	particles.material_override = null
	particles.local_coords = true
	particles.fixed_fps = 0
	particles.visibility_aabb = AABB(Vector3(-3.0, -1.5, -3.0), Vector3(6.0, 4.0, 6.0))
	particles.amount = 36
	particles.lifetime = 2.4
	particles.preprocess = 1.8
	particles.process_material = _proc_mat
	particles.draw_pass_1 = qm


func apply_state(emitting_enabled := true) -> void:
	_ensure_material()
	if not is_instance_valid(particles) or shader_mat == null:
		return
	shader_mat.set_shader_parameter("fx_mode", fx_mode)
	shader_mat.set_shader_parameter("intensity", clampf(intensity, 0.0, 2.5))
	shader_mat.set_shader_parameter("extinction_alpha", clampf(extinction_alpha, 0.0, 1.0))
	shader_mat.set_shader_parameter("porosity_air", clampf(porosity_air, 0.0, 1.0))
	if _proc_mat:
		match fx_mode:
			2:
				particles.amount = 110
				particles.lifetime = 3.2
				particles.preprocess = 2.4
				_proc_mat.scale_min = 0.09
				_proc_mat.scale_max = 0.21
				_proc_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
				_proc_mat.emission_box_extents = Vector3(maxf(1.15, emission_radius_m * 1.25), 0.90, maxf(1.15, emission_radius_m * 1.25))
				_proc_mat.emission_shape_offset = Vector3(0.0, 1.15, 0.0)
				_proc_mat.direction = Vector3(0.42, -1.0, 0.16).normalized()
				_proc_mat.spread = 32.0
				_proc_mat.gravity = Vector3(0.14, -0.32, 0.05)
				_proc_mat.damping_min = 0.0
				_proc_mat.damping_max = 0.0
				_proc_mat.initial_velocity_min = 0.24
				_proc_mat.initial_velocity_max = 0.68
				_proc_mat.turbulence_enabled = true
				_proc_mat.turbulence_noise_strength = 0.65
				_proc_mat.turbulence_noise_scale = 2.2
			0:
				particles.amount = 42
				particles.lifetime = 2.8
				particles.preprocess = 2.0
				_proc_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
				_proc_mat.emission_sphere_radius = maxf(0.55, emission_radius_m * 1.15)
				_proc_mat.emission_shape_offset = Vector3(0.0, 0.18, 0.0)
				_proc_mat.scale_min = 1.0
				_proc_mat.scale_max = 1.65
				_proc_mat.direction = Vector3(0.92, -0.22, 0.18).normalized()
				_proc_mat.spread = 38.0
				_proc_mat.gravity = Vector3(0.0, -0.26, 0.0)
				_proc_mat.damping_min = 0.35
				_proc_mat.damping_max = 0.65
				_proc_mat.initial_velocity_min = 0.35
				_proc_mat.initial_velocity_max = 0.85
				_proc_mat.turbulence_enabled = false
			_:
				particles.amount = 36
				particles.lifetime = 2.4
				particles.preprocess = 1.8
				_proc_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
				_proc_mat.emission_sphere_radius = maxf(0.15, emission_radius_m)
				_proc_mat.emission_shape_offset = Vector3(0.0, 0.25, 0.0)
				_proc_mat.scale_min = 0.95
				_proc_mat.scale_max = 1.65
				_proc_mat.direction = Vector3(0.0, 1.0, 0.0)
				_proc_mat.spread = 28.0
				_proc_mat.gravity = Vector3(0.0, 0.16, 0.0)
				_proc_mat.damping_min = 0.0
				_proc_mat.damping_max = 0.0
				_proc_mat.initial_velocity_min = 0.35
				_proc_mat.initial_velocity_max = 0.85
				_proc_mat.turbulence_enabled = false
	particles.emitting = emitting_enabled


func set_mist_state(mode_idx: int, level: float, ext_alpha: float, air_porosity: float, emitting_enabled := true) -> void:
	fx_mode = mode_idx
	intensity = level
	extinction_alpha = ext_alpha
	porosity_air = air_porosity
	apply_state(emitting_enabled)
