extends Node3D
## Only W1 blockout instances get temporary collision and survey lighting.

const SURFACE := preload("res://art_lab/old_sea/study_surface.gdshader")
const WATER := preload("res://art_lab/old_sea/level.gdshader")
const PALETTE := {
	"ground": Color("b7b278"), "stone": Color("d4c7ae"),
	"rock": Color("a89c87"), "metal": Color("ac7743"),
	"grove": Color("62796a"), "bark": Color("7c6654"),
}

var clay := true
var finishes: Dictionary = {}
var sky_model := ProceduralSkyMaterial.new()
@onready var light: DirectionalLight3D = $Sun
@onready var air: Environment = $Atmosphere.environment


func _ready() -> void:
	get_window().title = "旧海之下  ·  W1  |  City Fates 3D"
	for kit in $Site.get_children():
		for piece in kit.get_children():
			_mount(piece)
	air.sky = Sky.new()
	air.sky.sky_material = sky_model
	sky_model.sun_angle_max = 7.0
	sky_model.sun_curve = 0.11
	sky_model.sky_curve = 0.11
	sky_model.ground_bottom_color = Color("887f73")
	sky_model.ground_horizon_color = Color("d9d8d0")
	set_clay(clay)


func _mount(piece: MeshInstance3D) -> void:
	var material_name := (piece.mesh as ArrayMesh).surface_get_name(0)
	if not finishes.has(material_name):
		var finish := ShaderMaterial.new()
		finish.shader = WATER if material_name == "level" else SURFACE
		if material_name != "level":
			finish.set_shader_parameter("tint", PALETTE[material_name])
			finish.set_shader_parameter("group", ["stone","ground","rock"].find(material_name))
		finishes[material_name] = finish
	piece.material_override = finishes[material_name]
	if not piece.get_meta(&"solid"):
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		return
	var body := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	body.name = "Support"
	collision.shape = piece.mesh.create_trimesh_shape()
	piece.add_child(body)
	body.add_child(collision)


func set_clay(value: bool) -> void:
	clay = value
	for finish in finishes.values():
		finish.set_shader_parameter("clay",clay)
	# The same world-space light, independent of heading or player location.
	light.rotation_degrees = Vector3(-48.0 if clay else -24.0, -105.0, 0.0)
	light.light_color = Color.WHITE if clay else Color("fff0d8")
	light.light_energy = 1.95 if clay else 3.35
	air.ambient_light_energy = .54 if clay else .46
	air.ambient_light_color = Color("d6dde5") if clay else Color("c1d2ec")
	air.fog_light_color = Color("ccd2d7") if clay else Color("b6c9df")
	sky_model.sky_top_color = Color("8496ae") if clay else Color("386ea4")
	sky_model.sky_horizon_color = Color("ecedf0") if clay else Color("e7e4de")
	sky_model.energy_multiplier = 1.65
	$Guide.queue_redraw()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	match event.physical_keycode:
		KEY_L:
			set_clay(not clay)
		KEY_V:
			$Site/Levels.visible = not $Site/Levels.visible
			finishes["stone"].set_shader_parameter("show_datum",$Site/Levels.visible)
		KEY_H:
			$Guide.visible = not $Guide.visible
		KEY_M:
			$Guide.visible = true
			$Guide.map_open = not $Guide.map_open
		KEY_BACKSPACE:
			if $Walker.stranded:
				get_tree().reload_current_scene()
		KEY_ESCAPE:
			if $Guide.map_open:
				$Guide.map_open = false
			else:
				get_tree().quit()
