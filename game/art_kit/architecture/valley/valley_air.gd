extends Node3D
## Scope the sky and both distance materials to the current world.
@export var horizon: WorldEnvironment
@export var horizon_material: ShaderMaterial
@export var banner_material: ShaderMaterial
var _sky: ShaderMaterial


func _ready() -> void:
	var env := horizon.environment.duplicate() as Environment
	horizon.environment = env
	env.background_mode = Environment.BG_SKY
	env.glow_intensity = .225
	env.sky = Sky.new()
	env.sky.radiance_size = Sky.RADIANCE_SIZE_32
	_sky = ShaderMaterial.new()
	_sky.shader = preload("res://art_kit/E_director/environment/valley.gdshader")
	env.sky.sky_material = _sky
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.ambient_light_sky_contribution = 0.
	horizon_material = horizon_material.duplicate()
	banner_material = banner_material.duplicate()
	for m: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		m.material_override = banner_material if $Banners.is_ancestor_of(m) else horizon_material
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func read_wind(kind: StringName, p: Dictionary) -> void:
	if kind != &"realized_extent" or not p.has("wind_path_m"):
		return
	var drift_m: float = p.wind_path_m
	var wind_m_s: float = p.wind.x
	for m: ShaderMaterial in [_sky, horizon_material, banner_material]:
		m.set_shader_parameter("drift_m", drift_m)
	banner_material.set_shader_parameter("wind_m_s", wind_m_s)
