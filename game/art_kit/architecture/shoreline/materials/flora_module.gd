extends Node3D
## Assigns matte bark shader to Bark meshes and alpha-cutout dome-normal shader to Foliage cards.
@export var bark_finish: Material = preload("res://art_kit/architecture/shoreline/trim_paint.tres")
@export var foliage_finish: Material = preload("res://art_kit/architecture/shoreline/materials/foliage_canopy.tres")


func _ready() -> void:
	for mesh: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		if mesh.name.begins_with("Foliage"):
			mesh.material_override = foliage_finish
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
		else:
			mesh.material_override = bark_finish
