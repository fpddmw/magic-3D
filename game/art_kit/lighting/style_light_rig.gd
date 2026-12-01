extends Node3D
## The renderer settings here are global to the running Godot process.

const MaterialAudit = preload("res://art_kit/lighting/style_material_audit.gd")
const MEDIUM := RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM
const HIGH := RenderingServer.SHADOW_QUALITY_SOFT_HIGH
const MIN_FOG_XY := 96
const FOG_DEPTH := 64

@export_enum("2048:2048", "4096:4096") var shadow_size: int = 2048
@export_enum("SOFT_MEDIUM:3", "SOFT_HIGH:4") var shadow_filter: int = MEDIUM
@export var actor_light_offset := Vector3(0.0, 1.95, 0.40)

@onready var moonlight: DirectionalLight3D = $Moonlight
@onready var reflection_probe: ReflectionProbe = $RoomReflectionProbe
@onready var actor_follow_light: OmniLight3D = $ActorFollowLight
@onready var spell_light: OmniLight3D = $SpellLightTakeover
@onready var world_environment: WorldEnvironment = $WorldEnvironment

# Godot 4.5 exposes setters for these values and no public renderer readback.
# Track the last applied settings globally, including changes from another rig.
static var _applied_shadow_size := 0
static var _applied_shadow_filter := -1
static var _applied_fog_base := 0
static var _applied_fog_depth := 0
static var _applied_bicubic_glow := false

var _actor: Node3D
var _takeover: Tween
var _moon_energy := 0.0
var _spell_energy := 0.0
var _moon_dim := 1.0


func _ready() -> void:
	if configure_render_quality(shadow_size, shadow_filter) != OK:
		push_error("StyleLightRig requires 2048/4096 and SOFT_MEDIUM/SOFT_HIGH.")
	get_viewport().size_changed.connect(_apply_fog_grid)
	_apply_fog_grid()
	set_process(is_instance_valid(_actor))
	_update_follow_light()


func configure_render_quality(size: int, quality: int) -> Error:
	if size not in [2048, 4096] or quality not in [MEDIUM, HIGH]:
		return ERR_INVALID_PARAMETER
	RenderingServer.directional_shadow_atlas_set_size(size, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(quality)
	RenderingServer.environment_glow_set_use_bicubic_upscale(true)
	shadow_size = size
	shadow_filter = quality
	_applied_shadow_size = size
	_applied_shadow_filter = quality
	_applied_bicubic_glow = true
	return OK


func _render_extent(viewport: Viewport) -> Vector2i:
	return Vector2i(viewport.get_visible_rect().size * viewport.scaling_3d_scale)


func _fog_ratio(extent: Vector2i) -> float:
	# Forward+ adjusts both froxel axes using width / integer mean of width and height.
	@warning_ignore("integer_division")
	return float(extent.x) / maxi(1, (extent.x + extent.y) / 2)


func _apply_fog_grid() -> void:
	var extent := _render_extent(get_viewport())
	if extent.x <= 0 or extent.y <= 0:
		return
	var ratio := _fog_ratio(extent)
	var base := ceili(MIN_FOG_XY * maxf(ratio, 1.0 / ratio))
	# Match the renderer's float-to-integer truncation at the boundary.
	if int(base * ratio) < MIN_FOG_XY or int(base / ratio) < MIN_FOG_XY:
		base += 1
	RenderingServer.environment_set_volumetric_fog_volume_size(base, FOG_DEPTH)
	RenderingServer.environment_set_volumetric_fog_filter_active(true)
	_applied_fog_base = base
	_applied_fog_depth = FOG_DEPTH


func register_actor(actor: Node3D) -> void:
	_actor = actor
	if is_node_ready():
		set_process(is_instance_valid(_actor))
		_update_follow_light()


func _process(_delta: float) -> void:
	_update_follow_light()


func _update_follow_light() -> void:
	var active := is_instance_valid(_actor) and _actor.is_inside_tree()
	actor_follow_light.visible = active
	if active:
		actor_follow_light.global_position = _actor.to_global(actor_light_offset)
	elif not is_instance_valid(_actor):
		set_process(false)


func begin_takeover(world_pos: Vector3, color: Color, energy: float, radius: float,
		moon_dim_factor: float = 0.28, duration: float = 0.0) -> void:
	if (not world_pos.is_finite() or not is_finite(energy) or not is_finite(radius)
			or not is_finite(moon_dim_factor) or not is_finite(duration) or energy <= 0.0 or radius <= 0.0):
		return
	if _takeover:
		_takeover.kill()
		_takeover = null
	if not spell_light.visible:
		_moon_energy = moonlight.light_energy
	spell_light.global_position = world_pos
	spell_light.light_color = color
	spell_light.omni_range = radius
	spell_light.show()
	_spell_energy = energy
	_moon_dim = clampf(moon_dim_factor, 0.0, 1.0)
	_set_takeover_amount(1.0)
	if duration > 0.0:
		_takeover = create_tween()
		_takeover.tween_interval(duration * 0.60)
		_takeover.tween_method(_set_takeover_amount, 1.0, 0.0, duration * 0.40).set_trans(Tween.TRANS_SINE)
		_takeover.tween_callback(_finish_takeover)


func end_takeover() -> void:
	if _takeover:
		_takeover.kill()
	_finish_takeover()


func _finish_takeover() -> void:
	_takeover = null
	if spell_light.visible:
		_set_takeover_amount(0.0)
		spell_light.hide()


func _set_takeover_amount(amount: float) -> void:
	moonlight.light_energy = _moon_energy * lerpf(1.0, _moon_dim, amount)
	spell_light.light_energy = _spell_energy * amount


func audit_render_quality(root: Node = null) -> Dictionary:
	var viewport := get_viewport()
	var active_camera := viewport.get_camera_3d()
	var environment := get_world_3d().environment
	if active_camera and active_camera.environment:
		environment = active_camera.environment
	var extent := _render_extent(viewport)
	var ratio := _fog_ratio(extent) if extent.x > 0 and extent.y > 0 else 1.0
	var fog_xy := Vector2i(int(_applied_fog_base * ratio), int(_applied_fog_base / ratio))
	var materials := MaterialAudit.new()
	materials.scan(root if root else get_parent())
	var checks := {
		"shadow_atlas": _applied_shadow_size >= 2048,
		"soft_filter": _applied_shadow_filter >= MEDIUM,
		"directional_shadows": moonlight.shadow_enabled
			and moonlight.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			and is_equal_approx(moonlight.directional_shadow_max_distance, 32.0),
		"fog_enabled": environment != null and environment.volumetric_fog_enabled
			and environment.volumetric_fog_density > 0.0 and moonlight.light_volumetric_fog_energy > 0.0,
		"fog_grid": fog_xy.x >= MIN_FOG_XY and fog_xy.y >= MIN_FOG_XY and _applied_fog_depth >= FOG_DEPTH,
		"glow": environment != null and environment.glow_enabled
			and environment.glow_intensity > 0.0 and is_equal_approx(environment.glow_hdr_threshold, 1.35)
			and is_zero_approx(environment.glow_bloom) and _applied_bicubic_glow,
		"agx": environment != null and environment.tonemap_mode == Environment.TONE_MAPPER_AGX
			and is_equal_approx(environment.tonemap_exposure, 1.0),
		"ambient_fill": environment != null and environment.ambient_light_energy > 0.0
			and environment.ambient_light_color.get_luminance() > 0.0,
		"reflection_atlas": ProjectSettings.get_setting_with_override(
				"rendering/reflections/reflection_atlas/reflection_count") == 4,
		"actor_light_mask": actor_follow_light.light_cull_mask == 2 and not actor_follow_light.shadow_enabled,
		"per_pixel_materials": materials.violations.is_empty(),
	}
	return {
		"ok": not checks.values().has(false),
		"checks": checks,
		"shadow_size": _applied_shadow_size,
		"shadow_filter": "SOFT_HIGH" if _applied_shadow_filter == HIGH else "SOFT_MEDIUM",
		"fog_grid_xyz": [fog_xy.x, fog_xy.y, _applied_fog_depth],
		"fog_base": _applied_fog_base,
		"shader_sources_scanned": materials.shader_count,
		"vertex_lighting_violations": materials.violations,
		"renderer_settings_source": "StyleLightRig RenderingServer calls",
	}
