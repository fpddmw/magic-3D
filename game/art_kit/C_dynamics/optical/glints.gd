extends MultiMeshInstance3D
## Points released on the rim keep their own inertial positions. Motion and
## lifetime are optical. The water solver never sees the number of flecks.
const SignalState = preload("res://art_kit/stage/outlet_signal.gd")
@export var subject := ""
@export var carrier: PackedScene
@export_range(1, 192) var limit := 80
@export_range(0., 240.) var birth_rate := 113.
var _pulse := SignalState.new()
var _carry := 0.
var _random := RandomNumberGenerator.new()
var _points: Array[Dictionary] = []


func _ready() -> void:
	var source := carrier.instantiate()
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = source.find_children("*", "MeshInstance3D", true, false)[0].mesh
	source.free()
	multimesh.instance_count = limit
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	top_level = true
	global_transform = Transform3D.IDENTITY
	reset_source()


func reset_source() -> void:
	_pulse = SignalState.new()
	_points.clear()
	_random.seed = hash(subject)
	_carry = 0.
	multimesh.visible_instance_count = 0


func read_flow(kind: StringName, packet: Dictionary) -> void:
	_pulse.read(kind, packet, subject)


func _emit() -> void:
	var angle := _random.randf_range(0., TAU)
	var radial := _pulse.frame() * Vector3(cos(angle), 0., sin(angle))
	var up := _pulse.frame().y
	var tangent := radial.cross(up)
	var q := _random.randf_range(-.39,.55)
	var extent := _pulse.size()
	var at := _pulse.pose.origin + up*q*extent.y + radial*extent.x*(.21-.25*q*q)
	var outward := radial * _random.randf_range(.07, .48)
	var v := outward + up * _random.randf_range(-.19,.73) + tangent*.29
	v += .053 * _pulse.launch
	_points.append({"origin": at, "v": v, "bend": (-tangent*.48+up*.56-radial*.48),
		"age": 0., "life": _random.randf_range(.28,.78), "warm": _random.randf(),
		"size": _random.randf_range(.011,.048), "birth": _pulse.strength})


func advance(dt: float) -> void:
	_pulse.advance(dt)
	if _pulse.delivered_kg > 0.:
		_carry += dt * birth_rate * _pulse.strength
		var count := floori(_carry)
		_carry -= count
		for i in mini(count, limit - _points.size()): _emit()
	else:
		_carry = 0.
	if _points.is_empty() and not multimesh.visible_instance_count: return
	for i in range(_points.size()-1, -1, -1):
		var point: Dictionary = _points[i]
		point.age += dt
		var age: float = point.age
		if age >= point.life:
			_points.remove_at(i)
			continue
	var i := 0
	for point in _points:
		var t: float = point.age / point.life
		var vel: Vector3 = point.v + point.bend * point.age
		var p: Vector3 = point.origin + (point.v + vel) * (.5*point.age)
		var orientation := Basis(Quaternion(Vector3.UP, vel.normalized()))
		var r: float = point.size * (.56+.44*point.birth) * sin(PI*t)
		orientation = orientation.scaled_local(Vector3(1.38, .76+.34*vel.length(), 1.7) * r)
		multimesh.set_instance_transform(i, Transform3D(orientation, p))
		multimesh.set_instance_custom_data(i, Color(t, point.warm, point.birth, 1.))
		i += 1
	multimesh.visible_instance_count = i
