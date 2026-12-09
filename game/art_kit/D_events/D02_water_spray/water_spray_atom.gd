@tool
class_name WaterSprayAtom
extends Node3D
## D02 standalone hydrokinetic tangent droplets & fine spray mist atom.
## Pure GPUParticles3D asset (zero built-in light, zero sound, zero unlit additive glow).

const SPRAY_SHADER := preload("res://art_kit/D_events/D02_water_spray/water_spray.gdshader")
const WAVE_TEX := preload("res://art_kit/B_media/water/textures/wave_normal.png")
const MIST_ATLAS := preload("res://art_kit/B_media/thermal/textures/steam_plume_8x8.png")
const DROPLET_GLB := preload("res://art_kit/D_events/D02_water_spray/D02_droplet_v2.glb")

@export_enum("TangentDroplets:0", "FineMistVeil:1") var spray_mode := 0
@export_range(0.0, 2.5, 0.05) var intensity := 1.0
@export var tangent_velocity := Vector3(1.8, 1.4, 0.0)
@export_range(2.0, 90.0, 1.0, "degrees") var spread_deg := 24.0
@export_range(0.15, 2.0, 0.05) var droplet_scale := 0.55
@export_range(0.05, 1.5, 0.05, "suffix:m") var emission_radius_m := 0.22

@onready var particles: GPUParticles3D = $SprayParticles
var shader_mat: ShaderMaterial
var _proc_mat: ParticleProcessMaterial
var _droplet_mesh: Mesh
var _mist_quad: QuadMesh


func _ready() -> void:
	_ensure_material()
	apply_state(true)


func _ensure_material() -> void:
	if shader_mat != null or not is_instance_valid(particles):
		return
	shader_mat = ShaderMaterial.new()
	shader_mat.shader = SPRAY_SHADER
	shader_mat.set_shader_parameter("water_wave_tex", WAVE_TEX)
	shader_mat.set_shader_parameter("mist_atlas", MIST_ATLAS)

	_mist_quad = QuadMesh.new()
	_mist_quad.size = Vector2(0.42, 0.42)
	_mist_quad.material = shader_mat

	var glb_inst := DROPLET_GLB.instantiate()
	var mi := glb_inst as MeshInstance3D
	if mi == null:
		mi = glb_inst.find_child("*", true, false) as MeshInstance3D
		if mi == null:
			for c in glb_inst.find_children("*", "MeshInstance3D", true, false):
				mi = c as MeshInstance3D
				break
	if mi and mi.mesh:
		_droplet_mesh = mi.mesh.duplicate() as Mesh
		if _droplet_mesh and _droplet_mesh.get_surface_count() > 0:
			_droplet_mesh.surface_set_material(0, shader_mat)
	glb_inst.free()

	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.14, 0.72, 1.0])
	grad.colors = PackedColorArray([
		Color(1, 1, 1, 0.0),
		Color(1, 1, 1, 0.92),
		Color(1, 1, 1, 0.55),
		Color(1, 1, 1, 0.0),
	])
	var ramp := GradientTexture1D.new()
	ramp.gradient = grad

	_proc_mat = ParticleProcessMaterial.new()
	_proc_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	_proc_mat.emission_sphere_radius = maxf(0.04, emission_radius_m)
	_proc_mat.color_ramp = ramp

	particles.material_override = null
	particles.local_coords = true
	particles.fixed_fps = 0
	particles.visibility_aabb = AABB(Vector3(-2.5, -2.0, -2.5), Vector3(5.0, 4.0, 5.0))
	particles.amount = 48
	particles.lifetime = 0.85
	particles.preprocess = 1.2
	particles.process_material = _proc_mat
	particles.draw_pass_1 = _droplet_mesh if _droplet_mesh else _mist_quad


func apply_state(emitting_enabled := true) -> void:
	_ensure_material()
	if not is_instance_valid(particles) or shader_mat == null:
		return
	shader_mat.set_shader_parameter("spray_mode", spray_mode)
	shader_mat.set_shader_parameter("intensity", clampf(intensity, 0.0, 2.5))
	var spd := maxf(0.25, tangent_velocity.length())
	var dir := tangent_velocity.normalized() if tangent_velocity.length_squared() > 1.0e-5 else Vector3(0.6, 0.8, 0.0).normalized()
	if _proc_mat:
		_proc_mat.emission_sphere_radius = maxf(0.04, emission_radius_m)
		_proc_mat.direction = dir
		_proc_mat.spread = clampf(spread_deg, 2.0, 90.0)
		if spray_mode == 0:
			particles.draw_pass_1 = _droplet_mesh if _droplet_mesh else _mist_quad
			particles.amount = 64
			_proc_mat.particle_flag_align_y = true
			_proc_mat.angle_min = 0.0
			_proc_mat.angle_max = 0.0
			_proc_mat.initial_velocity_min = spd * 0.72
			_proc_mat.initial_velocity_max = spd * 1.25
			_proc_mat.gravity = Vector3(0.0, -6.8, 0.0)
			_proc_mat.scale_min = droplet_scale * 0.34
			_proc_mat.scale_max = droplet_scale * 0.78
			particles.lifetime = 0.82
		else:
			particles.draw_pass_1 = _mist_quad
			particles.amount = 42
			_proc_mat.particle_flag_align_y = false
			_proc_mat.initial_velocity_min = spd * 0.35
			_proc_mat.initial_velocity_max = spd * 0.65
			_proc_mat.gravity = Vector3(0.0, -0.75, 0.0)
			_proc_mat.scale_min = droplet_scale * 2.1
			_proc_mat.scale_max = droplet_scale * 3.4
			particles.lifetime = 1.35
	particles.emitting = emitting_enabled


func set_spray_state(mode_idx: int, level: float, tangent_vel: Vector3,
		spread := 24.0, emitting_enabled := true) -> void:
	spray_mode = mode_idx
	intensity = level
	tangent_velocity = tangent_vel
	spread_deg = spread
	apply_state(emitting_enabled)
