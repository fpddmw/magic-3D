extends Node3D

const PACKS = {
	"P19": [Color("#d1c3aa"), Color("#e2cda7"), .59, .0, .0, .32],
	"P04": [Color("#799796"), Color("#9cbabf"), .87, .037, .0, .095],
	"P03": [Color("#242331"), Color("#686477"), .87, .0, .95, .068],
}
const START = {
	"F08-01": Vector4(1, 0, 0, 0), "F08-02": Vector4(0, 1, 0, 0),
	"F08-04": Vector4.ZERO, "F08-05": Vector4.ZERO, "F08-06": Vector4.ZERO
}
const TARGET = {
	"F08-01": Vector4.ZERO, "F08-02": Vector4.ZERO, "F08-04": Vector4.ZERO,
	"F08-05": Vector4(0, 0, 1, 0), "F08-06": Vector4(0, 0, 0, 1)
}
const SHAPES = ["unfold_from_line", "rise_from_ground", "fracture_open", "retract_to_root"]
const FIRE_SHADER := preload("res://art_kit/media/thermal/fire_veil.gdshader")
const THERMAL_LIGHT := preload("res://art_kit/media/thermal/thermal_light.tscn")
@export var base_material: ShaderMaterial
@onready var player: AnimationPlayer = $AnimationPlayer
var silk_material: ShaderMaterial
var material: ShaderMaterial
var medium_template: ShaderMaterial
var medium_surface: ShaderMaterial
var flow_speed := 1.0
var flow_offset := 0.0
var support_load := 0.0
var pour_fraction := 0.0
var cloth: MeshInstance3D
var wick_carrier: Node3D
var burning_cut: MeshInstance3D
var fire_light: OmniLight3D
var cuts: Array[MeshInstance3D] = []
var active_clip := ""
var duration := 1.0
var elapsed := 0.0
var art_clock := 0.0
var time_curve: Curve
var progress := 0.0
var handling := 1.0
var entry_handling := 1.0
var grip := 1.0
var pose := Vector4.ZERO
var destination := Vector4.ZERO
var origin := Vector4.ZERO
var erosion := 0.0
var origin_erosion := 0.0
var end_erosion := 0.0


func _ready() -> void:
	cuts.assign($Carrier.find_children("*", "MeshInstance3D", true, false))
	silk_material = base_material.duplicate()
	material = medium_surface if medium_surface else silk_material
	for cut in cuts:
		cut.material_override = material
		cut.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	configure("P19", "ArcVeil")


func configure(pack: String, form: String) -> void:
	var p: Array = PACKS[pack]
	for i in 6:
		silk_material.set_shader_parameter(["silk_dye","selvage","density","distortion","absorption","edge_gain"][i], p[i])
	for cut in cuts:
		cut.visible = cut.name == form
		if cut.visible:
			cloth = cut
	_sync_surface()


## Pass behavior.materials.veil from the external medium. Null restores the optical pack.
func set_medium_visual(surface: ShaderMaterial, speed := 1.0) -> void:
	flow_speed = absf(speed) if surface and surface.shader == FIRE_SHADER else speed
	if surface == medium_template:
		return
	medium_template = surface
	medium_surface = surface.duplicate() if surface else null
	if cloth:
		material = medium_surface if medium_surface else silk_material
		for cut in cuts:
			cut.material_override = material
		_sync_surface()


func set_support_state(support_active: bool, load_ratio: float) -> void:
	var effective := clampf(load_ratio, 0.0, 1.0) if support_active else 0.0
	if effective == support_load:
		return
	support_load = effective
	if cloth:
		_apply_support()


## Committed share of the released water. The world emitter is mounted at the outlet.
func set_pour_fraction(fraction: float) -> void:
	pour_fraction = clampf(fraction, 0.0, 1.0)
	if material:
		material.set_shader_parameter("pour_fraction", pour_fraction)


func enter(clip: String, seconds: float, curve: Curve = null, fresh := false) -> void:
	if fresh or active_clip.is_empty():
		pose = START[clip]
		erosion = 0.0
	entry_handling = 1.0 if fresh else grip
	origin = pose
	destination = TARGET[clip]
	if clip == "F08-05":
		destination = origin
		var visible_span := 1.0 - maxf(origin.x, maxf(origin.y, origin.w))
		destination.z += (1.0-origin.z) * visible_span
	elif clip == "F08-06":
		destination.x = origin.x
	origin_erosion = erosion
	end_erosion = erosion if clip == "F08-06" else (0.94 if clip == "F08-05" else 0.0)
	active_clip = clip
	duration = maxf(seconds, .001)
	time_curve = curve
	elapsed = 0.0
	player.play(clip)
	sample_phase(0.0)


func sample_phase(unit_time: float) -> void:
	var t := clampf(unit_time, 0, 1)
	if time_curve:
		t = clampf(time_curve.sample_baked(t), 0, 1)
	player.seek(t, true)
	grip = lerpf(entry_handling, handling, smoothstep(0, .2, t))
	pose = origin.lerp(destination, progress)
	erosion = lerpf(origin_erosion, end_erosion, progress)
	_apply_pose()


func advance(delta: float) -> void:
	art_clock += delta
	flow_offset += delta * flow_speed
	material.set_shader_parameter("flow_offset", flow_offset)
	material.set_shader_parameter("art_clock", art_clock)
	if burning_cut:
		for parameter in [&"surface_region", &"surface_travel"]:
			var offset: Variant = cloth.get_instance_shader_parameter(parameter)
			if offset != burning_cut.get_instance_shader_parameter(parameter):
				burning_cut.set_instance_shader_parameter(parameter, offset)
	elapsed += delta
	if not active_clip.is_empty():
		sample_phase(elapsed / duration)


func _process(delta: float) -> void:
	advance(delta)


func _apply_pose() -> void:
	for i in SHAPES.size():
		cloth.set_blend_shape_value(cloth.find_blend_shape_by_name(SHAPES[i]), pose[i])
		if burning_cut:
			burning_cut.set_blend_shape_value(burning_cut.find_blend_shape_by_name(SHAPES[i]), pose[i])
	if burning_cut:
		var opening := 1.0 - maxf(pose.x, maxf(pose.y, pose.w))
		material.set_shader_parameter("wick_opening", opening)
		fire_light.set_output(3.1 * opening * (1.0 - erosion))
	material.set_shader_parameter("erosion_threshold", erosion)
	material.set_shader_parameter("closure", pose.w)
	material.set_shader_parameter("weave_tension", grip)


func _apply_support() -> void:
	cloth.set_blend_shape_value(cloth.find_blend_shape_by_name("load_bulge"), support_load)
	if burning_cut:
		burning_cut.set_blend_shape_value(burning_cut.find_blend_shape_by_name("load_bulge"), support_load)
	material.set_shader_parameter("support_load", support_load)


func _sync_surface() -> void:
	_sync_fire()
	material.set_shader_parameter("art_clock", art_clock)
	material.set_shader_parameter("flow_offset", flow_offset)
	material.set_shader_parameter("pour_fraction", pour_fraction)
	_apply_support()
	_apply_pose()


func _sync_fire() -> void:
	burning_cut = null
	var thermal := material.shader == FIRE_SHADER
	if thermal and not wick_carrier:
		var scene: PackedScene = load("res://art_kit/families/F08_open_veil/thermal_wicks.glb")
		wick_carrier = scene.instantiate()
		add_child(wick_carrier)
		fire_light = THERMAL_LIGHT.instantiate()
		wick_carrier.add_child(fire_light)
	if not wick_carrier:
		return
	wick_carrier.visible = thermal
	if not thermal:
		fire_light.set_output(0.0)
		return
	for mesh: MeshInstance3D in wick_carrier.find_children("*", "MeshInstance3D", true, false):
		mesh.visible = mesh.name == cloth.name
		if mesh.visible:
			burning_cut = mesh
			mesh.extra_cull_margin = 2.4
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mesh.material_override = material
			mesh.set_instance_shader_parameter("raised_wick", 1.0)
	fire_light.position = cloth.get_aabb().get_center()
