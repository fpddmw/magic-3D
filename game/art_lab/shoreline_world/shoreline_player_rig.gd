extends CharacterBody3D
## Third-person 360-degree free-roam controller & dual-mode camera rig (Free Orbit <-> 52.5 deg 2.5D Tactical).

const Rig = preload("res://runtime/courtyard_actors/humanoid_rig_adapter.gd")
const BASIN_GUIDE_SCENE := preload("res://art_lab/atomic_studio/hydric/BasinGuide.tscn")

@export_group("Movement")
@export var walk_speed := 3.8
@export var sprint_speed := 6.4
@export var jump_velocity := 4.8
@export var acceleration := 15.0
@export var turn_speed := 11.5

@export_group("Orbit Camera")
@export var default_distance := 4.6
@export var min_distance := 2.2
@export var max_distance := 14.0
@export var shoulder_offset := Vector2(0.42, 1.45)
@export var mouse_sensitivity := 0.0045
@export var key_orbit_speed := 1.85
@export var min_pitch_deg := -56.0
@export var max_pitch_deg := 58.0

@export_group("Tactical 2.5D Camera")
@export var tactical_pitch_deg := -52.5
@export var tactical_fov := 30.0
@export var tactical_distance := 18.0
@export var free_fov := 46.0

var mage: CharacterBody3D
var free_cam_active := true
var tactical_mode := false
var yaw := 0.0
var pitch := deg_to_rad(-15.0)
var target_distance := 4.6

var _saved_free_pitch := deg_to_rad(-15.0)
var _saved_free_dist := 4.6
var _dragging := false
var _planar_vel := Vector3.ZERO
var _wind_time := 0.0
var external_wind := Vector3(0.95, 0.0, 0.36)

@onready var _camera_rig: Node3D = $CameraRig
@onready var _pitch_pivot: Node3D = $CameraRig/PitchPivot
@onready var _spring_arm: SpringArm3D = $CameraRig/PitchPivot/SpringArm3D
@onready var _camera: Camera3D = $CameraRig/PitchPivot/SpringArm3D/Camera3D


func _ready() -> void:
	floor_max_angle = deg_to_rad(52.0)
	floor_snap_length = 0.38
	target_distance = clampf(default_distance, min_distance, max_distance)
	_saved_free_dist = target_distance
	_saved_free_pitch = pitch

	Rig.register_character_texture_uids()
	mage = BASIN_GUIDE_SCENE.instantiate() as CharacterBody3D
	add_child(mage)
	mage.position = Vector3.ZERO
	mage.rotation = Vector3.ZERO
	mage.player_controlled = false
	mage.set_physics_process(false)
	mage.set_process_unhandled_input(false)

	var inner_col := mage.get_node_or_null("CollisionShape3D") as CollisionShape3D
	if inner_col:
		inner_col.disabled = true

	if is_instance_valid(mage.follow_light):
		mage.follow_light.light_energy = 0.28
		mage.follow_light.omni_range = 3.2
		mage.follow_light.light_volumetric_fog_energy = 0.0

	_spring_arm.spring_length = target_distance
	_spring_arm.add_excluded_object(get_rid())
	_spring_arm.add_excluded_object(mage.get_rid())
	_camera_rig.position = Vector3(0.0, shoulder_offset.y, 0.0)
	_spring_arm.position = Vector3(shoulder_offset.x, 0.0, 0.0)
	_camera.fov = free_fov
	_apply_camera_rig()
	set_free_cam_active(true)


func set_free_cam_active(enabled: bool) -> void:
	free_cam_active = enabled
	if not enabled:
		_dragging = false
	if is_instance_valid(_camera) and enabled:
		_camera.make_current()


func toggle_tactical_view() -> bool:
	tactical_mode = not tactical_mode
	if tactical_mode:
		_saved_free_pitch = pitch
		_saved_free_dist = target_distance
	else:
		pitch = _saved_free_pitch
		target_distance = _saved_free_dist
	return tactical_mode


func get_free_camera() -> Camera3D:
	return _camera


func _unhandled_input(event: InputEvent) -> void:
	if not free_cam_active:
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
		elif not tactical_mode and mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			target_distance = clampf(target_distance - 0.55, min_distance, max_distance)
		elif not tactical_mode and mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			target_distance = clampf(target_distance + 0.55, min_distance, max_distance)

	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		yaw = wrapf(yaw - mm.relative.x * mouse_sensitivity, -PI, PI)
		if not tactical_mode:
			pitch = clampf(
				pitch - mm.relative.y * mouse_sensitivity,
				deg_to_rad(min_pitch_deg),
				deg_to_rad(max_pitch_deg)
			)


func _physics_process(delta: float) -> void:
	if free_cam_active:
		_update_keyboard_orbit(delta)
		_blend_camera_mode(delta)
		_apply_camera_rig()

	var move_dir := _read_movement_direction()
	var sprinting := Input.is_key_pressed(KEY_SHIFT)
	var max_spd := sprint_speed if sprinting else walk_speed
	var desired_planar := move_dir * max_spd
	_planar_vel = _planar_vel.move_toward(desired_planar, acceleration * delta)

	if is_on_floor():
		if Input.is_key_pressed(KEY_SPACE):
			velocity.y = jump_velocity
		else:
			velocity.y = minf(velocity.y, 0.0)
	else:
		velocity.y += get_gravity().y * delta

	velocity.x = _planar_vel.x
	velocity.z = _planar_vel.z
	move_and_slide()

	var real_horiz := Vector3(velocity.x, 0.0, velocity.z)
	if move_dir.length_squared() > 0.001 and is_instance_valid(mage):
		var target_yaw := atan2(-move_dir.x, -move_dir.z)
		mage.rotation.y = rotate_toward(mage.rotation.y, target_yaw, turn_speed * delta)

	_drive_mage_rig(real_horiz, delta)


func _blend_camera_mode(delta: float) -> void:
	var k := 1.0 - exp(-delta * 8.0)
	var dst_len := tactical_distance if tactical_mode else target_distance
	var dst_pitch := deg_to_rad(tactical_pitch_deg) if tactical_mode else pitch
	var dst_fov := tactical_fov if tactical_mode else free_fov
	var dst_sx := 0.0 if tactical_mode else shoulder_offset.x

	_spring_arm.spring_length = lerpf(_spring_arm.spring_length, dst_len, k)
	_spring_arm.position.x = lerpf(_spring_arm.position.x, dst_sx, k)
	_camera.fov = lerpf(_camera.fov, dst_fov, k)
	if tactical_mode:
		_pitch_pivot.rotation.x = lerpf(_pitch_pivot.rotation.x, dst_pitch, k)


func _update_keyboard_orbit(delta: float) -> void:
	var yaw_input := 0.0
	if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_Q):
		yaw_input += 1.0
	if Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_E):
		yaw_input -= 1.0
	if yaw_input != 0.0:
		yaw = wrapf(yaw + yaw_input * key_orbit_speed * delta, -PI, PI)

	if not tactical_mode:
		var pitch_input := 0.0
		if Input.is_key_pressed(KEY_UP):
			pitch_input += 1.0
		if Input.is_key_pressed(KEY_DOWN):
			pitch_input -= 1.0
		if pitch_input != 0.0:
			pitch = clampf(
				pitch + pitch_input * key_orbit_speed * 0.8 * delta,
				deg_to_rad(min_pitch_deg),
				deg_to_rad(max_pitch_deg)
			)


func _apply_camera_rig() -> void:
	if is_instance_valid(_camera_rig):
		_camera_rig.rotation = Vector3(0.0, yaw, 0.0)
	if is_instance_valid(_pitch_pivot) and not tactical_mode:
		_pitch_pivot.rotation = Vector3(pitch, 0.0, 0.0)


func _read_movement_direction() -> Vector3:
	var raw := Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	if raw.is_zero_approx():
		var kx := float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A))
		var kz := float(Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_W))
		raw = Vector2(kx, kz)
		if raw.length_squared() > 1.0:
			raw = raw.normalized()
	if raw.is_zero_approx():
		return Vector3.ZERO

	var cam := get_viewport().get_camera_3d()
	var ref_basis := _camera_rig.global_basis if free_cam_active or not cam else cam.global_basis
	var cam_right := Vector3(ref_basis.x.x, 0.0, ref_basis.x.z)
	if cam_right.length_squared() < 0.0001:
		cam_right = Vector3.RIGHT
	cam_right = cam_right.normalized()
	var cam_forward := Vector3(-ref_basis.z.x, 0.0, -ref_basis.z.z)
	if cam_forward.length_squared() < 0.0001:
		cam_forward = Vector3.FORWARD
	cam_forward = cam_forward.normalized()
	return (cam_right * raw.x - cam_forward * raw.y).normalized()


func _drive_mage_rig(horiz_vel: Vector3, delta: float) -> void:
	if not is_instance_valid(mage):
		return
	var rig: Node = mage.get(&"rig")
	if not is_instance_valid(rig):
		return
	var speed := horiz_vel.length()
	var clip: StringName = &"move" if speed > 0.18 else &"idle"
	var anim_player: AnimationPlayer = rig.get(&"animation_player")
	if anim_player and anim_player.current_animation != clip:
		rig.call(&"play_clip", clip, 0.12)
	if anim_player:
		anim_player.speed_scale = lerpf(1.0, 1.32, clampf((speed - walk_speed) / maxf(0.1, sprint_speed - walk_speed), 0.0, 1.0)) if clip == &"move" else 1.0
	_wind_time += delta * clampf(external_wind.length(), 0.2, 2.5)
	var gust := Vector3.ZERO
	if external_wind.length_squared() > 0.0001:
		var wind_scale := clampf(external_wind.length() / 1.0, 0.0, 2.5)
		gust = Vector3(
			external_wind.x + 0.22 * wind_scale * sin(_wind_time * 1.3),
			0.05 * wind_scale,
			external_wind.z + 0.14 * wind_scale * cos(_wind_time * 0.9)
		)
	mage.call(&"apply_external_wind", gust)
	rig.call(&"step", delta)
