extends CharacterBody3D
## Independent exploration input. The survey and its paths never steer the walker.
const Rig = preload("res://runtime/courtyard_actors/humanoid_rig_adapter.gd")
const WALK := 3.8
const RUN := 6.4
const PITCH_LIMIT := deg_to_rad(72)
const LOOK_SPEED := 0.004
const SLOPE := deg_to_rad(49.0)
const EDGE := deg_to_rad(61.0)
const MAX_RISE := .18

var yaw := deg_to_rad(47.47)
var pitch := deg_to_rad(-13.0)
var distance := 7.0
var cruising := false
var stranded := false

var _arm := distance
var _smoothed_y := 0.0
var _drag := false
var _turn := false
var _pace := Vector3.ZERO
var _moving := false
var _camera_sweep := PhysicsShapeQueryParameters3D.new()
var _ahead := KinematicCollision3D.new()

@onready var rig: Rig = $HumanoidRig
@onready var camera: Camera3D = $View


func _enter_tree() -> void:
	Rig.register_character_texture_uids()
	$HumanoidRig.model_scene = load("res://assets/models/characters/free_hand/mage.glb")


func _ready() -> void:
	var probe := SphereShape3D.new()
	probe.radius = .19
	_camera_sweep.shape = probe
	_camera_sweep.exclude = [get_rid()]
	_camera_sweep.collision_mask = 1
	_camera_sweep.margin = .015
	rig.rotation.y = yaw
	rig.play_clip(&"idle")
	_smoothed_y = global_position.y
	_place_camera(0.0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_drag = false
		cruising = false
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:
			_drag = event.pressed
			if event.button_index == MOUSE_BUTTON_RIGHT:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if _drag else Input.MOUSE_MODE_VISIBLE
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			var step := -1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0
			distance = clampf(distance + step * .65 * event.factor, 2.0, 14.0)
	elif event is InputEventMouseMotion and _drag:
		yaw -= event.relative.x * LOOK_SPEED
		pitch = clampf(pitch - event.relative.y * LOOK_SPEED,-PITCH_LIMIT,PITCH_LIMIT)
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_R:
				cruising = not cruising
			KEY_F:
				_turn = true
			KEY_W, KEY_A, KEY_S, KEY_D:
				cruising = false
			KEY_EQUAL:
				distance = maxf(2.0,distance-1.)
			KEY_MINUS:
				distance = minf(14.0,distance+1.)


func _physics_process(delta: float) -> void:
	var orbit := Input.get_vector("ui_left","ui_right","ui_down","ui_up")
	yaw = wrapf(yaw-orbit.x*1.62*delta,-PI,PI)
	pitch = clampf(pitch+orbit.y*1.38*delta,-PITCH_LIMIT,PITCH_LIMIT)
	if not stranded:
		_walk(delta)
		if global_position.y < -1.35:
			stranded = true
			cruising = false
			_pace = Vector3.ZERO
			rig.play_clip(&"idle",.14)
	rig.step(delta)
	_place_camera(delta)


func _walk(delta: float) -> void:
	var axes := Input.get_vector("move_left","move_right","move_forward","move_back")
	if cruising:
		axes.y = -1.0
	var direction := Vector3(axes.x,0,axes.y).limit_length().rotated(Vector3.UP,yaw)
	var speed := RUN if Input.is_action_pressed("guard") else WALK
	_pace = _pace.move_toward(direction*speed,delta*(23.0 if direction.is_zero_approx() else 17.0))
	velocity.x = _pace.x
	velocity.z = _pace.z
	if not is_on_floor():
		velocity += get_gravity()*delta
	else:
		velocity.y = 4.8 if Input.is_action_just_pressed("dodge") else 0.0
	floor_max_angle = EDGE if _small_step(_pace*delta) else SLOPE
	move_and_slide()
	var moving := _pace.length_squared() > .08
	if moving:
		_turn = false
		rig.rotation.y = rotate_toward(rig.rotation.y,atan2(-_pace.x,-_pace.z),11.5*delta)
	elif _turn:
		rig.rotation.y = rotate_toward(rig.rotation.y,yaw,7.8*delta)
		_turn = absf(angle_difference(rig.rotation.y,yaw)) > .005
	if moving != _moving:
		_moving = moving
		rig.play_clip(&"move" if moving else &"idle",.14)
	rig.animation_player.speed_scale = clampf(_pace.length()/WALK,.6,1.48) if moving else 1.0


func _small_step(motion: Vector3) -> bool:
	# At the lip of a 15 cm stair the capsule meets the edge at ~59 degrees.
	# Allow that contact only if the next tread exists and the head can clear it.
	if velocity.y > .001 or not is_on_floor() or motion.is_zero_approx():
		return false
	# On descent the capsule remains in contact with the previous nosing until
	# the foot reaches the lower tread. Check the *real* support at the next foot.
	var next := global_position + motion
	var down := PhysicsRayQueryParameters3D.create(next + Vector3.UP*.01,next - Vector3.UP*MAX_RISE,1)
	var support := get_world_3d().direct_space_state.intersect_ray(down)
	if not support.is_empty() and support.normal.y > .99 and next.y-support.position.y > .002:
		return true
	if not test_move(global_transform,motion,_ahead,safe_margin):
		return false
	var normal := _ahead.get_normal()
	if normal.y > cos(SLOPE) or normal.y < cos(EDGE):
		return false
	var edge := _ahead.get_position()
	var rise := edge.y - global_position.y
	if rise < .01 or rise > MAX_RISE:
		return false
	var above := Vector3.UP * (rise + .01)
	if test_move(global_transform,above) or test_move(global_transform.translated(above),motion):
		return false
	var toe := edge - Vector3(normal.x,0,normal.z).normalized() * .035
	var query := PhysicsRayQueryParameters3D.create(toe + Vector3.UP*.04,toe - Vector3.UP*.04,1)
	var tread := get_world_3d().direct_space_state.intersect_ray(query)
	return not tread.is_empty() and tread.normal.y >= cos(SLOPE)


func _place_camera(delta: float) -> void:
	# Follow elevation smoothly, retract on the first real surface, recover more slowly.
	var basis_view := Basis(Vector3.UP,yaw) * Basis(Vector3.RIGHT,pitch)
	_smoothed_y = lerpf(_smoothed_y,global_position.y,1.0-exp(-16.0*delta))
	_smoothed_y = clampf(_smoothed_y,global_position.y-.27,global_position.y+.27)
	var pivot := Vector3(global_position.x,_smoothed_y+1.45,global_position.z)
	_arm = move_toward(_arm,distance,delta*14.)
	_camera_sweep.transform = Transform3D(Basis.IDENTITY,pivot)
	_camera_sweep.motion = basis_view.z*_arm + basis_view.x*.42
	var allowed := get_world_3d().direct_space_state.cast_motion(_camera_sweep)[0]
	var offset := _camera_sweep.motion*allowed
	_arm *= allowed
	camera.global_transform = Transform3D(basis_view,pivot+offset)
