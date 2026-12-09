extends Node3D
## The renderer settings here are global to the running Godot process.
## Supports phenomenon-keyed multi-token weighted arbitration (E11 / E12) so
## retiring Phenomenon A never resets active Phenomenon B or climate lighting.

const MaterialAudit = preload("res://art_kit/E_director/lighting/style_material_audit.gd")
const MEDIUM := RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM
const HIGH := RenderingServer.SHADOW_QUALITY_SOFT_HIGH
const MIN_FOG_XY := 96
const FOG_DEPTH := 64
const LEGACY_TOKEN := &"__legacy_takeover__"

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
var _ambient_energy := 0.0
var _has_baseline := false
var _light_tokens: Dictionary = {}
var _sky_dim_tokens: Dictionary = {}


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
	@warning_ignore("integer_division")
	return float(extent.x) / maxi(1, (extent.x + extent.y) / 2)


func _apply_fog_grid() -> void:
	var extent := _render_extent(get_viewport())
	if extent.x <= 0 or extent.y <= 0:
		return
	var ratio := _fog_ratio(extent)
	var base := ceili(MIN_FOG_XY * maxf(ratio, 1.0 / ratio))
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


func _capture_baseline_if_needed() -> void:
	if not _has_baseline and _light_tokens.is_empty() and _sky_dim_tokens.is_empty():
		if is_instance_valid(moonlight):
			_moon_energy = moonlight.light_energy
		if is_instance_valid(world_environment) and world_environment.environment:
			_ambient_energy = world_environment.environment.ambient_light_energy
		_has_baseline = true


## Acquire or update a dynamic key-light token (atom.E11) keyed by phenomenon_id.
func acquire_light_token(phenomenon_id: StringName, world_pos: Vector3, color: Color,
		energy: float, radius: float, moon_dim_factor: float = 0.28,
		weight: float = 1.0, generation: int = 0) -> bool:
	if phenomenon_id.is_empty() or not world_pos.is_finite() or not is_finite(energy) \
			or not is_finite(radius) or not is_finite(moon_dim_factor) or not is_finite(weight) \
			or energy <= 0.0 or radius <= 0.0 or weight <= 0.0:
		return false
	if _light_tokens.has(phenomenon_id):
		var prev_gen := int(_light_tokens[phenomenon_id].get("generation", 0))
		if generation > 0 and prev_gen > generation:
			return false
	_capture_baseline_if_needed()
	_light_tokens[phenomenon_id] = {
		"phenomenon_id": phenomenon_id,
		"generation": generation,
		"world_pos": world_pos,
		"color": color,
		"energy": energy,
		"radius": radius,
		"moon_dim_factor": clampf(moon_dim_factor, 0.0, 1.0),
		"weight": clampf(weight, 0.0, 1.0),
	}
	_apply_arbitrated_lights()
	return true


func release_light_token(phenomenon_id: StringName, generation: int = -1) -> bool:
	if not _light_tokens.has(phenomenon_id):
		return false
	if generation >= 0 and int(_light_tokens[phenomenon_id].get("generation", 0)) != generation:
		return false
	_light_tokens.erase(phenomenon_id)
	_apply_arbitrated_lights()
	return true


## Acquire or update an ambient/sky dimming token (atom.E12) keyed by phenomenon_id.
func acquire_sky_dim_token(phenomenon_id: StringName, dim_factor: float,
		weight: float = 1.0, generation: int = 0) -> bool:
	if phenomenon_id.is_empty() or not is_finite(dim_factor) or not is_finite(weight) or weight <= 0.0:
		return false
	if _sky_dim_tokens.has(phenomenon_id):
		var prev_gen := int(_sky_dim_tokens[phenomenon_id].get("generation", 0))
		if generation > 0 and prev_gen > generation:
			return false
	_capture_baseline_if_needed()
	_sky_dim_tokens[phenomenon_id] = {
		"phenomenon_id": phenomenon_id,
		"generation": generation,
		"dim_factor": clampf(dim_factor, 0.12, 1.0),
		"weight": clampf(weight, 0.0, 1.0),
	}
	_apply_arbitrated_lights()
	return true


func release_sky_dim_token(phenomenon_id: StringName, generation: int = -1) -> bool:
	if not _sky_dim_tokens.has(phenomenon_id):
		return false
	if generation >= 0 and int(_sky_dim_tokens[phenomenon_id].get("generation", 0)) != generation:
		return false
	_sky_dim_tokens.erase(phenomenon_id)
	_apply_arbitrated_lights()
	return true


func release_phenomenon_tokens(phenomenon_id: StringName, generation: int = -1) -> void:
	var changed := false
	if _light_tokens.has(phenomenon_id):
		if generation < 0 or int(_light_tokens[phenomenon_id].get("generation", 0)) == generation:
			_light_tokens.erase(phenomenon_id)
			changed = true
	if _sky_dim_tokens.has(phenomenon_id):
		if generation < 0 or int(_sky_dim_tokens[phenomenon_id].get("generation", 0)) == generation:
			_sky_dim_tokens.erase(phenomenon_id)
			changed = true
	if changed:
		_apply_arbitrated_lights()


func active_light_token_count() -> int:
	return _light_tokens.size()


func has_light_token(phenomenon_id: StringName) -> bool:
	return _light_tokens.has(phenomenon_id)


func _apply_arbitrated_lights() -> void:
	if not is_instance_valid(moonlight) or not is_instance_valid(spell_light):
		return
	if _light_tokens.is_empty() and _sky_dim_tokens.is_empty():
		if _has_baseline:
			moonlight.light_energy = _moon_energy
			if is_instance_valid(world_environment) and world_environment.environment:
				world_environment.environment.ambient_light_energy = _ambient_energy
		spell_light.light_energy = 0.0
		spell_light.hide()
		_has_baseline = false
		return

	var moon_scale := 1.0
	if not _light_tokens.is_empty():
		var w_sum := 0.0
		var pos_acc := Vector3.ZERO
		var col_r := 0.0
		var col_g := 0.0
		var col_b := 0.0
		var peak_energy := 0.0
		var radius_acc := 0.0
		for entry: Dictionary in _light_tokens.values():
			var eff_e := float(entry.energy) * float(entry.weight)
			var w := maxf(1.0e-4, eff_e)
			w_sum += w
			pos_acc += (entry.world_pos as Vector3) * w
			var c: Color = entry.color
			col_r += c.r * w
			col_g += c.g * w
			col_b += c.b * w
			radius_acc += float(entry.radius) * w
			peak_energy = maxf(peak_energy, eff_e)
			var dim := lerpf(1.0, float(entry.moon_dim_factor), float(entry.weight))
			moon_scale = minf(moon_scale, dim)
		spell_light.global_position = pos_acc / w_sum
		spell_light.light_color = Color(col_r / w_sum, col_g / w_sum, col_b / w_sum, 1.0)
		spell_light.omni_range = radius_acc / w_sum
		spell_light.light_energy = peak_energy
		spell_light.visible = peak_energy > 0.0001
	else:
		spell_light.light_energy = 0.0
		spell_light.hide()

	var ambient_scale := 1.0
	for entry: Dictionary in _sky_dim_tokens.values():
		var dim := lerpf(1.0, float(entry.dim_factor), float(entry.weight))
		moon_scale = minf(moon_scale, dim)
		ambient_scale = minf(ambient_scale, maxf(0.25, dim))

	moonlight.light_energy = _moon_energy * moon_scale
	if is_instance_valid(world_environment) and world_environment.environment:
		world_environment.environment.ambient_light_energy = _ambient_energy * ambient_scale


func begin_takeover(world_pos: Vector3, color: Color, energy: float, radius: float,
		moon_dim_factor: float = 0.28, duration: float = 0.0) -> void:
	if (not world_pos.is_finite() or not is_finite(energy) or not is_finite(radius)
			or not is_finite(moon_dim_factor) or not is_finite(duration) or energy <= 0.0 or radius <= 0.0):
		return
	if _takeover:
		_takeover.kill()
		_takeover = null
	acquire_light_token(LEGACY_TOKEN, world_pos, color, energy, radius, moon_dim_factor, 1.0, 0)
	if duration > 0.0:
		_takeover = create_tween()
		_takeover.tween_interval(duration * 0.60)
		_takeover.tween_method(_set_legacy_takeover_amount, 1.0, 0.0, duration * 0.40).set_trans(Tween.TRANS_SINE)
		_takeover.tween_callback(_finish_takeover)


func end_takeover() -> void:
	if _takeover:
		_takeover.kill()
		_takeover = null
	_finish_takeover()


func _finish_takeover() -> void:
	_takeover = null
	release_light_token(LEGACY_TOKEN)


func _set_legacy_takeover_amount(amount: float) -> void:
	if not _light_tokens.has(LEGACY_TOKEN):
		return
	if amount <= 0.0001:
		release_light_token(LEGACY_TOKEN)
		return
	_light_tokens[LEGACY_TOKEN].weight = clampf(amount, 0.0, 1.0)
	_apply_arbitrated_lights()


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
