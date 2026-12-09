@tool
class_name IceFlakesAtom
extends Node3D
## D06 standalone sculpted ice-flake burst asset (uses baked D06_ice_flakes_v2.glb + stylized solid ice).

const SOLID_ICE_MAT := preload("res://art_kit/B_media/ice/ice_solid_cleaved.tres")

@export_range(0.0, 1.0, 0.02) var porosity_air := 0.08
@export_range(0.0, 1.0, 0.02) var melt_progress := 0.0
@export_range(0.0, 1.0, 0.02) var freeze_front_progress := 1.0

var _mat: ShaderMaterial


func _ready() -> void:
	_bind_material()
	set_flake_state(porosity_air, melt_progress, freeze_front_progress)


func _bind_material() -> void:
	if _mat != null:
		return
	_mat = SOLID_ICE_MAT.duplicate() as ShaderMaterial
	for mi: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		mi.material_override = _mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func set_flake_state(air_porosity := 0.08, melt_p := 0.0, front_prog := 1.0) -> void:
	_bind_material()
	porosity_air = clampf(air_porosity, 0.0, 1.0)
	melt_progress = clampf(melt_p, 0.0, 1.0)
	freeze_front_progress = clampf(front_prog, 0.0, 1.0)
	if _mat:
		_mat.set_shader_parameter("porosity_air", porosity_air)
		_mat.set_shader_parameter("melt_progress", melt_progress)
		_mat.set_shader_parameter("freeze_front_progress", freeze_front_progress)
