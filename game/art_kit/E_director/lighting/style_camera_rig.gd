extends Node3D
## Perspective 2.5D camera rig with phenomenon-keyed multi-token arbitration
## for T3 omen pitch lift (atom.E10) and bounded impact shake (atom.E09).

const OMEN_PITCH := 35.0
const MAX_SHAKE_AMP := 0.24
const LEGACY_OMEN_TOKEN := &"__legacy_omen__"

@export_range(50.0, 55.0, 0.1, "suffix:°") var pitch_degrees := 52.5
@export_range(16.0, 20.0, 0.1, "suffix:m") var distance := 18.0
@export_range(-180.0, 180.0, 0.1, "suffix:°") var yaw_degrees := 11.0
@export var focus_offset := Vector3(0, 0.65, 0)

@onready var camera: Camera3D = $Camera3D

var _pitch := 52.5
var _base_v_offset := 0.0
var _omen_tween: Tween
var _pitch_tokens: Dictionary = {}
var _impulse_tokens: Dictionary = {}


func _ready() -> void:
	if is_instance_valid(camera):
		_base_v_offset = camera.v_offset
	_set_pitch(clampf(pitch_degrees, 50.0, 55.0))


func current_pitch_degrees() -> float:
	return _pitch


func active_pitch_token_count() -> int:
	return _pitch_tokens.size()


func active_impulse_token_count() -> int:
	return _impulse_tokens.size()


func _baseline_pitch() -> float:
	return clampf(pitch_degrees, 50.0, 55.0)


func _arbitrated_target_pitch() -> float:
	var base := _baseline_pitch()
	if _pitch_tokens.is_empty():
		return base
	var best := base
	for entry: Dictionary in _pitch_tokens.values():
		var w := clampf(float(entry.weight), 0.0, 1.0)
		var candidate := lerpf(base, float(entry.target_pitch), w)
		# Lower pitch angle = higher skyward tilt (e.g. 52.5 -> 35.0); strongest lift wins.
		best = minf(best, candidate)
	return best


## Acquire or update a camera pitch token (atom.E10) keyed by phenomenon_id.
## When seconds == 0.0 (or driven via advance_tokens), allocates zero Tweens.
func acquire_pitch_token(phenomenon_id: StringName, target_pitch_deg: float = OMEN_PITCH,
		weight: float = 1.0, generation: int = 0, seconds: float = 0.0) -> Tween:
	if phenomenon_id.is_empty() or not is_finite(target_pitch_deg) or not is_finite(weight) or weight <= 0.0:
		return null
	if _pitch_tokens.has(phenomenon_id):
		var prev_gen := int(_pitch_tokens[phenomenon_id].get("generation", 0))
		if generation > 0 and prev_gen > generation:
			return null
	_pitch_tokens[phenomenon_id] = {
		"phenomenon_id": phenomenon_id,
		"generation": generation,
		"target_pitch": clampf(target_pitch_deg, 30.0, 55.0),
		"weight": clampf(weight, 0.0, 1.0),
	}
	return _transition_pitch_to(_arbitrated_target_pitch(), seconds)


func release_pitch_token(phenomenon_id: StringName, generation: int = -1, seconds: float = 0.0) -> Tween:
	if not _pitch_tokens.has(phenomenon_id):
		return null
	if generation >= 0 and int(_pitch_tokens[phenomenon_id].get("generation", 0)) != generation:
		return null
	_pitch_tokens.erase(phenomenon_id)
	return _transition_pitch_to(_arbitrated_target_pitch(), seconds)


## Push a bounded camera impact shake token (atom.E09) keyed by phenomenon_id.
func push_impulse_token(phenomenon_id: StringName, amplitude: float,
		duration_s: float = 0.22, generation: int = 0) -> bool:
	if phenomenon_id.is_empty() or not is_finite(amplitude) or not is_finite(duration_s) \
			or amplitude <= 0.0 or duration_s <= 0.0:
		return false
	if _impulse_tokens.has(phenomenon_id):
		var prev_gen := int(_impulse_tokens[phenomenon_id].get("generation", 0))
		if generation > 0 and prev_gen > generation:
			return false
	var clamped_amp := clampf(amplitude, 0.0, MAX_SHAKE_AMP)
	var existing_amp := float(_impulse_tokens.get(phenomenon_id, {}).get("amplitude", 0.0))
	_impulse_tokens[phenomenon_id] = {
		"phenomenon_id": phenomenon_id,
		"generation": generation,
		"amplitude": maxf(existing_amp, clamped_amp),
		"remaining_s": duration_s,
		"duration_s": duration_s,
	}
	return true


func release_phenomenon_tokens(phenomenon_id: StringName, generation: int = -1, seconds: float = 0.0) -> void:
	if _pitch_tokens.has(phenomenon_id):
		if generation < 0 or int(_pitch_tokens[phenomenon_id].get("generation", 0)) == generation:
			_pitch_tokens.erase(phenomenon_id)
			_transition_pitch_to(_arbitrated_target_pitch(), seconds)
	if _impulse_tokens.has(phenomenon_id):
		if generation < 0 or int(_impulse_tokens[phenomenon_id].get("generation", 0)) == generation:
			_impulse_tokens.erase(phenomenon_id)
			if _impulse_tokens.is_empty() and is_instance_valid(camera):
				camera.v_offset = _base_v_offset


func advance_tokens(dt: float, clock: float) -> void:
	if not is_finite(dt) or dt < 0.0:
		return
	if _omen_tween == null:
		var target := _arbitrated_target_pitch()
		if not is_equal_approx(_pitch, target):
			_set_pitch(move_toward(_pitch, target, dt * 46.0))
	if not is_instance_valid(camera):
		return
	if _impulse_tokens.is_empty():
		camera.v_offset = _base_v_offset
		return
	var peak_shake := 0.0
	var expired: Array[StringName] = []
	for key: StringName in _impulse_tokens:
		var entry: Dictionary = _impulse_tokens[key]
		entry.remaining_s = float(entry.remaining_s) - dt
		if entry.remaining_s <= 0.0:
			expired.append(key)
			continue
		var env := clampf(float(entry.remaining_s) / maxf(0.001, float(entry.duration_s)), 0.0, 1.0)
		peak_shake = maxf(peak_shake, float(entry.amplitude) * env)
	for key in expired:
		_impulse_tokens.erase(key)
	var capped := minf(MAX_SHAKE_AMP, peak_shake)
	camera.v_offset = _base_v_offset + sin(clock * 107.0) * capped * 0.16


func set_omen_active(active: bool, seconds: float = 0.38) -> Tween:
	if active:
		return acquire_pitch_token(LEGACY_OMEN_TOKEN, OMEN_PITCH, 1.0, 0, seconds)
	return release_pitch_token(LEGACY_OMEN_TOKEN, -1, seconds)


func _transition_pitch_to(target: float, seconds: float) -> Tween:
	if _omen_tween:
		_omen_tween.kill()
		_omen_tween = null
	if seconds <= 0.0 or not is_inside_tree():
		_set_pitch(target)
		return null
	_omen_tween = create_tween()
	_omen_tween.tween_method(_set_pitch, _pitch, target, seconds).set_trans(Tween.TRANS_SINE)
	_omen_tween.finished.connect(func(): _omen_tween = null, CONNECT_ONE_SHOT)
	return _omen_tween


func _set_pitch(value: float) -> void:
	_pitch = value
	if not is_instance_valid(camera):
		return
	var axes := Basis.from_euler(Vector3(deg_to_rad(-_pitch), deg_to_rad(yaw_degrees), 0.0))
	camera.transform = Transform3D(axes, focus_offset + axes.z * clampf(distance, 16.0, 20.0))


func measure_actor_screen_height_px(actor_world_pos: Vector3, actor_height_m: float = 1.80,
		viewport_height_px: float = 1080.0) -> float:
	var height := actor_world_pos + Vector3.UP * actor_height_m
	var view_height := camera.get_viewport().get_visible_rect().size.y
	if view_height <= 0.0 or camera.is_position_behind(actor_world_pos) or camera.is_position_behind(height):
		return 0.0
	var height_in_view := absf(camera.unproject_position(height).y - camera.unproject_position(actor_world_pos).y)
	return height_in_view * viewport_height_px / view_height
