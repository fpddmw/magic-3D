extends Node3D
## A single spray fan keyed to measured downward discharge at the pool.
@export var stream_id := ""
var spray := ShaderMaterial.new()


func _ready() -> void:
	visible = false
	var points := find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	spray.shader = preload("res://art_kit/D_events/D02_water_spray/impact_spray.gdshader")
	points.material_override = spray
	points.extra_cull_margin = 1.4
	points.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func read_flow(kind: StringName, p: Dictionary) -> void:
	if kind != &"flow_transfer" or p.get("stream_id", "") != stream_id or not p.has("flux_mg_s"):
		return
	var velocity: Vector3 = p.launch_m_s + p.acceleration_m_s2 * p.travel_s
	global_position = p.target_point
	var force := maxf(0.0, -velocity.y) * float(p.rate_mg_s) * 1.0e-6
	visible = force > 0.01
	spray.set_shader_parameter("head", minf(1.2, sqrt(force / 5800.0)))
	spray.set_shader_parameter("flow_time_s", p.flow_time_s)
