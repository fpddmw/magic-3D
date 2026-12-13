extends Node3D
## Use the same brick scale and metal response across independent GLB imports.
@export var finish: Material = preload("res://art_kit/architecture/belfry/paint.tres")


func _ready() -> void:
	for mesh: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = finish
