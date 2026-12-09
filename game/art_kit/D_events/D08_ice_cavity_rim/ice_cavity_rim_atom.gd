@tool
class_name IceCavityRimAtom
extends Node3D
## D08 standalone sculpted ice cavity rim / perforation lip asset (D08_ice_cavity_rim_v2.glb).

const SOLID_ICE_MAT := preload("res://art_kit/B_media/ice/ice_solid_cleaved.tres")

@export_range(0.2, 3.0, 0.05, "suffix:m") var rim_radius_m := 0.65
@export_range(0.0, 1.0, 0.02) var porosity_air := 0.05
@export_range(0.0, 1.0, 0.02) var melt_progress := 0.0
@export_range(0.0, 1.0, 0.02) var freeze_front_progress := 1.0

var _mat: ShaderMaterial


func _ready() -> void:
	_bind_material()
	set_rim_state(rim_radius_m, porosity_air, melt_progress, freeze_front_progress)


func _bind_material() -> void:
	if _mat != null:
		return
	_mat = SOLID_ICE_MAT.duplicate() as ShaderMaterial
	for mi: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		mi.material_override = _mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func set_rim_state(radius := 0.65, air_porosity := 0.05, melt_p := 0.0, front_prog := 1.0) -> void:
	_bind_material()
	rim_radius_m = clampf(radius, 0.2, 3.0)
	porosity_air = clampf(air_porosity, 0.0, 1.0)
	melt_progress = clampf(melt_p, 0.0, 1.0)
	freeze_front_progress = clampf(front_prog, 0.0, 1.0)
	var mesh_root := get_node_or_null("RimMesh") as Node3D
	if mesh_root:
		mesh_root.scale = Vector3(rim_radius_m, 1.0, rim_radius_m)
	if _mat:
		_mat.set_shader_parameter("porosity_air", porosity_air)
		_mat.set_shader_parameter("melt_progress", melt_progress)
		_mat.set_shader_parameter("freeze_front_progress", freeze_front_progress)
