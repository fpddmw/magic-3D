extends AudioStreamPlayer3D
## Each physical paddle crossing can sound once, even as the wheel coasts.
@export var axle: Node3D
@export var divisions := 20
var _angle := 0.0
var _sweep := 0.0


func _ready() -> void:
	_angle = axle.rotation.z


func _physics_process(dt: float) -> void:
	var angle := axle.rotation.z
	var delta := absf(angle_difference(_angle, angle))
	_angle = angle
	_sweep += delta
	var pitch := TAU / divisions
	if _sweep >= pitch:
		_sweep = fmod(_sweep, pitch)
		var speed := minf(1., delta / dt)
		volume_db = -22.0 + 13.0 * speed
		pitch_scale = .73 + .25 * speed + .075 * sin(angle * 3.)
		play()


func _exit_tree() -> void:
	stop()
