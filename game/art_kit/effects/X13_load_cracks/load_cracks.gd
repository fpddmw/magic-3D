extends Node3D

@export_node_path("MeshInstance3D") var surface_path := NodePath("..")
@export var diameter_m := 2.05
@export var travel_m := 0.0
@export var overlay: ShaderMaterial
@onready var surface := get_node_or_null(surface_path) as MeshInstance3D
var load_ratio := 0.0
var flex := 0.0
var age := 0.0
var previous_overlay: Material


func apply_receipt(event: Dictionary, delta: float) -> void:
	var ratio := clampf(event.get("load_ratio", 0.0), 0.0, 1.0)
	if ratio <= 0.0:
		release()
		return
	if not is_instance_valid(surface):
		push_error("X13 requires a host MeshInstance3D at %s" % surface_path)
		return
	if load_ratio <= 0.0:
		previous_overlay = surface.material_overlay
		surface.material_overlay = overlay
	else:
		age += delta
	load_ratio = ratio
	flex = ratio * (.61 + .39 * exp(-3.8 * age) * cos(13.0 * age))
	var center := surface.to_local(event.contact_point)
	var normal: Vector3 = event.normal.normalized()
	var up := surface.global_basis.y.normalized()
	if absf(up.dot(normal)) > .92:
		up = surface.global_basis.z.normalized()
	var across := up.cross(normal).normalized()
	overlay.set_shader_parameter("tangent_u", across)
	overlay.set_shader_parameter("tangent_v", normal.cross(across))
	overlay.set_shader_parameter("face_normal", normal)
	overlay.set_shader_parameter("diameter_m", diameter_m)
	overlay.set_shader_parameter("load_ratio", ratio)
	surface.set_instance_shader_parameter("surface_region", Vector4(center.x, center.y, center.z, diameter_m * .32))
	surface.set_instance_shader_parameter("surface_travel", surface.global_basis.inverse() * (-normal * travel_m * flex))


func release() -> void:
	if load_ratio > 0.0 and is_instance_valid(surface):
		surface.material_overlay = previous_overlay
		surface.set_instance_shader_parameter("surface_travel", Vector3.ZERO)
		surface.set_instance_shader_parameter("surface_region", Vector4.ZERO)
	overlay.set_shader_parameter("load_ratio", 0.0)
	load_ratio = 0.0
	flex = 0.0
	age = 0.0


func _exit_tree() -> void:
	release()
