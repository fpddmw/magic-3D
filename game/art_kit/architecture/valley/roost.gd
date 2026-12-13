extends MultiMeshInstance3D
## Distant birds circle an actual roost. Global air velocity changes
## the return leg and the speed and bank of every wingbeat.
@export var shape: PackedScene
@export_range(1, 50) var count := 9
@export var orbit_radius := 11.0
@export var air_speed := 3.7
var wind_m_s := 0.
var _time := 0.
var _angle := 0.


func _ready() -> void:
	var model := shape.instantiate()
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = model.find_children("*", "MeshInstance3D", true, false)[0].mesh
	model.free()
	multimesh.instance_count = count
	material_override = ShaderMaterial.new()
	material_override.shader = preload("res://art_kit/architecture/valley/swift.gdshader")
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _physics_process(dt: float) -> void:
	_time += dt
	var speed := maxf(.5, air_speed + .68 * wind_m_s * cos(_angle))
	_angle += dt * speed / orbit_radius
	for j in count:
		var seed := j * 12.183
		var a := _angle + .08 * j + .029 * sin(seed + _time) - 1.34
		var r := orbit_radius + sin(seed * 1.4) * 1.36
		var p := Vector3(
			r * sin(a), .41 * sin(seed) + .31 * sin(_time + seed) + .53 * sin(a * 3.), .65 * r * cos(a)
		)
		var tangent := Vector3(cos(a), .1 * cos(seed + _time), -.65 * sin(a)).normalized()
		var v := Vector3.UP.cross(tangent).normalized()
		var b := Basis(tangent, tangent.cross(v), -v).rotated(tangent, .23 + .21 * sin(seed + a))
		var scale_factor := .55 + .16 * sin(seed * .84)
		multimesh.set_instance_transform(j, Transform3D(b.scaled(Vector3.ONE * scale_factor), p))
		var effort := smoothstep(-.48, .57, sin(seed + _time * 2.9))
		multimesh.set_instance_custom_data(
			j, Color(sin(_time * (22. + sin(seed) * 3.) + seed) * effort, 0., 0.)
		)


func read_wind(kind: StringName, packet: Dictionary) -> void:
	if kind == &"realized_extent" and packet.has("wind_path_m"):
		wind_m_s = packet.wind.x
