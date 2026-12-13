extends Node3D
## A replaceable mark for each buoyancy tracer. No second drift simulation.
@export var stream_id := ""
@export var skin: PackedScene
@export var finish: Material
@export_range(0, 64) var reserve := 4
var marks := {}
var _idle: Array[Node3D] = []


func _ready() -> void:
	for i in reserve:
		_idle.append(_create())


func _create() -> Node3D:
	var obj := skin.instantiate() as Node3D
	obj.hide()
	add_child(obj)
	for mesh: MeshInstance3D in obj.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = finish
	return obj


func read_flow(kind: StringName, p: Dictionary) -> void:
	if kind != &"flow_transfer" or not p.has("drifters") or p.stream_id != stream_id:
		return
	var keep := {}
	for f in p.drifters:
		if not marks.has(f.id):
			marks[f.id] = _create() if _idle.is_empty() else _idle.pop_back()
			marks[f.id].show()
		var leaf: Node3D = marks[f.id]
		leaf.global_position = f.position
		var v: Vector3 = f.velocity
		leaf.rotation = Vector3(
			.18 * sin(f.s * 6.), atan2(-v.z, v.x) + .21 * sin(f.s * 2.), .13 * sin(f.s * 3.)
		)
		keep[f.id] = true
	for id in marks.keys():
		if not keep.has(id):
			marks[id].hide()
			_idle.append(marks[id])
			marks.erase(id)
