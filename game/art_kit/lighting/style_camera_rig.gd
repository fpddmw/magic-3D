extends Node3D

const OMEN_PITCH := 35.0

@export_range(50.0, 55.0, 0.1, "suffix:°") var pitch_degrees := 52.5
@export_range(16.0, 20.0, 0.1, "suffix:m") var distance := 18.0
@export_range(-180.0, 180.0, 0.1, "suffix:°") var yaw_degrees := 11.0
@export var focus_offset := Vector3(0, 0.65, 0)

@onready var camera: Camera3D = $Camera3D

var _pitch := 52.5
var _omen_tween: Tween


func _ready() -> void:
	_set_pitch(clampf(pitch_degrees, 50.0, 55.0))


func set_omen_active(active: bool, seconds: float = 0.38) -> Tween:
	if _omen_tween:
		_omen_tween.kill()
		_omen_tween = null
	var target := OMEN_PITCH if active else clampf(pitch_degrees, 50.0, 55.0)
	if seconds <= 0.0:
		_set_pitch(target)
		return null
	_omen_tween = create_tween()
	_omen_tween.tween_method(_set_pitch, _pitch, target, seconds).set_trans(Tween.TRANS_SINE)
	return _omen_tween


func _set_pitch(value: float) -> void:
	_pitch = value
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
