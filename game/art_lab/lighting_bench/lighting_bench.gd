extends Node3D

const LightRig = preload("res://art_kit/lighting/style_light_rig.gd")
const CameraRig = preload("res://art_kit/lighting/style_camera_rig.gd")
const STONE_SHADER = preload("res://art_lab/lighting_bench/neutral_stone.gdshader")
const SPELL_COLOR := Color("#7bd3db")
const WARM_COLOR := Color("#ff8c3a")
const SPELL_POSITION := Vector3(2.25, 1.34, 0.25)
const WARM_POSITION := Vector3(5.05, 1.20, -1.28)
const ACTOR_POSITION := Vector3(1.30, 0.0, 1.45)
const BEVEL := 0.08

enum Mode { MOON, WARM, SPELL }

@onready var light_rig: LightRig = $StyleLightRig
@onready var camera_rig: CameraRig = $StyleCameraRig

var mannequin: Node3D
var warm_light: OmniLight3D
var warm_core: MeshInstance3D
var spell_core: MeshInstance3D
var mode := Mode.MOON
var _age := 0.0


func _ready() -> void:
	_build_deck()
	_build_aperture()
	_build_doorway()
	_build_calibration()
	_build_mannequin()
	_build_practical_lights()
	set_lighting_mode(Mode.MOON)


func set_lighting_mode(next: Mode) -> void:
	mode = next
	warm_light.visible = mode != Mode.MOON
	warm_core.visible = warm_light.visible
	spell_core.visible = mode == Mode.SPELL
	if mode == Mode.SPELL:
		light_rig.begin_takeover(to_global(SPELL_POSITION), SPELL_COLOR, 6.6, 6.1)
	else:
		light_rig.end_takeover()


func _process(delta: float) -> void:
	_age += delta
	if warm_light.visible:
		warm_light.light_energy = 4.6 + sin(_age * 4.2) * 0.22 + sin(_age * 9.1) * 0.08


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		get_tree().quit()
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1: set_lighting_mode(Mode.MOON)
			KEY_2: set_lighting_mode(Mode.WARM)
			KEY_3: set_lighting_mode(Mode.SPELL)
			KEY_T: camera_rig.set_omen_active(camera_rig.camera.rotation_degrees.x < -40.0)


func _build_deck() -> void:
	var floor_material := ShaderMaterial.new()
	floor_material.shader = STONE_SHADER
	_block(self, &"ReceiverDeck", Vector3(0, -0.25, -0.5), Vector3(23, 0.50, 19), floor_material)
	var border := _pbr(Color("#3a4248"), 0.72)
	for side in [-1.0, 1.0]:
		_block(self, &"EdgeStrip", Vector3(7.2 * side, 0.08, -0.65), Vector3(0.32, 0.21, 11.5), border)
	var platform := _pbr(Color("#596064"), 0.76)
	_block(self, &"FirePlinth", Vector3(5.0, 0.27, -1.65), Vector3(2.55, 0.55, 2.10), platform)
	_block(self, &"FireStep", Vector3(5.0, 0.12, -0.35), Vector3(2.55, 0.25, 0.68), platform)
	_block(self, &"FireTread", Vector3(5.0, 0.055, 0.16), Vector3(2.55, 0.12, 0.48), platform, 0.05)
	var wet := _pbr(Color("#353f46"), 0.19)
	_block(self, &"WetReference", Vector3(4.2, 0.12, 1.44), Vector3(2.15, 0.24, 1.45), wet)
	var spell_stone := _pbr(Color("#52595e"), 0.71)
	_block(self, &"SpellReceiver", Vector3(2.97, 0.25, 0.17), Vector3(0.90, 0.50, 0.90), spell_stone)
	_block(self, &"SpellTread", Vector3(2.97, 0.11, 0.75), Vector3(0.90, 0.23, 0.59), spell_stone)


func _build_aperture() -> void:
	var canopy := _pbr(Color("#465056"), 0.84)
	var support := _pbr(Color("#525b60"), 0.78)
	var test_roof := Node3D.new()
	test_roof.name = &"ApertureTest"
	test_roof.position = Vector3(-4.12, 0, 0.10)
	add_child(test_roof)
	# A thick roof ring punches a real 1.42 x 1.20 m opening into directional shadows.
	_block(test_roof, &"WestPanel", Vector3(-1.75, 3.83, 0), Vector3(2.08, 0.39, 3.65), canopy)
	_block(test_roof, &"EastPanel", Vector3(1.36, 3.83, 0), Vector3(1.30, 0.39, 3.65), canopy)
	for side in [-1.0, 1.0]:
		_block(test_roof, &"EndPanel", Vector3(0, 3.83, 1.215 * side), Vector3(1.44, 0.39, 1.23), canopy)
	_block(test_roof, &"RearSupport", Vector3(-2.32, 1.87, -1.40), Vector3(0.50, 3.75, 0.56), support)
	_block(test_roof, &"FrontSupport", Vector3(-2.32, 1.87, 1.40), Vector3(0.50, 3.75, 0.56), support)
	_block(test_roof, &"RearSupport", Vector3(1.69, 1.87, -1.40), Vector3(0.50, 3.75, 0.56), support)
	# Neutral suspended haze. The opening and light's shadow map carve the beam.
	var haze := FogVolume.new()
	haze.name = &"ApertureHaze"
	haze.position = Vector3(1.30, 1.84, -0.53)
	haze.size = Vector3(5.15, 3.75, 3.90)
	var fog := FogMaterial.new()
	fog.density = 0.21
	fog.albedo = Color("#a9c4d7")
	fog.edge_fade = 0.16
	haze.material = fog
	test_roof.add_child(haze)


func _build_doorway() -> void:
	var stone := _pbr(Color("#63696c"), 0.72)
	var doorway := Node3D.new()
	doorway.name = &"DoorwayTest"
	doorway.position = Vector3(0.30, 0.0, -2.25)
	doorway.rotation_degrees.y = -11.0
	add_child(doorway)
	for side in [-1.0, 1.0]:
		_block(doorway, &"Jamb", Vector3(0.97 * side, 1.16, 0), Vector3(0.46, 2.32, 0.64), stone)
	_block(doorway, &"Lintel", Vector3(0, 2.44, 0), Vector3(2.42, 0.35, 0.66), stone)
	var threshold := _pbr(Color("#515b61"), 0.67)
	_block(doorway, &"Threshold", Vector3(0, 0.055, 0.04), Vector3(2.75, 0.12, 1.23), threshold, 0.05)


func _build_calibration() -> void:
	var reference := [
		[0.10, 0.85], [0.25, 0.50], [0.45, 0.15], [0.45, 0.85], [0.60, 0.50],
	]
	var bases := _pbr(Color("#40494e"), 0.83)
	for index in 6:
		var x := -4.70 + 1.88 * index
		var position_in_row := Vector3(x, 0.68, 2.88)
		_block(self, &"SampleStand", Vector3(x, 0.085, 2.88), Vector3(1.47, 0.17, 1.33), bases)
		var label: String
		var sample: StandardMaterial3D
		if index < reference.size():
			var value: float = reference[index][0]
			var roughness: float = reference[index][1]
			sample = _pbr(Color(value, value, value), roughness)
			label = "V %.2f   R %.2f" % [value, roughness]
		else:
			sample = _emissive(Color("#d2fafd"), 3.0)
			label = "HDR 3.0"
		_sphere(self, &"ReferenceSphere", position_in_row, 0.50, sample)
		_label(label, Vector3(x, 0.045, 3.62))


func _build_mannequin() -> void:
	mannequin = Node3D.new()
	mannequin.name = &"Mannequin180"
	mannequin.position = ACTOR_POSITION
	add_child(mannequin)
	var white := _pbr(Color("#b5b9ba"), 0.58)
	_actor_block(&"Torso", Vector3(0, 1.18, 0), Vector3(0.43, 0.58, 0.25), white)
	var head := _sphere(mannequin, &"Head", Vector3(0, 1.64, 0), 0.16, white)
	head.layers = 3
	for side in [-1.0, 1.0]:
		var arm := _actor_block(&"Arm", Vector3(side * 0.30, 1.12, 0), Vector3(0.138, 0.58, 0.15), white)
		arm.rotation_degrees.z = side * 11.0
		_actor_block(&"Leg", Vector3(side * 0.115, 0.47, 0), Vector3(0.18, 0.90, 0.20), white)
		_actor_block(&"Foot", Vector3(side * 0.115, 0.065, 0.035), Vector3(0.18, 0.13, 0.29), white)
	light_rig.register_actor(mannequin)


func _actor_block(label: StringName, center: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var part := _block(mannequin, label, center, size, material, 0.034)
	part.layers = 3
	return part


func _build_practical_lights() -> void:
	var holder := _pbr(Color("#494847"), 0.74)
	_block(self, &"FireCradle", WARM_POSITION - Vector3.UP * 0.60, Vector3(0.70, 0.18, 0.65), holder)
	warm_core = _sphere(self, &"FireCore", WARM_POSITION - Vector3.UP * 0.18, 0.19,
		_emissive(Color("#ffaf51"), 5.2))
	warm_core.scale = Vector3(0.85, 1.45, 0.85)
	warm_light = OmniLight3D.new()
	warm_light.name = &"WarmFireLight"
	warm_light.position = WARM_POSITION
	warm_light.light_color = WARM_COLOR
	warm_light.light_energy = 4.6
	warm_light.light_volumetric_fog_energy = 0.48
	warm_light.light_bake_mode = Light3D.BAKE_DISABLED
	warm_light.omni_range = 5.3
	warm_light.omni_attenuation = 1.38
	add_child(warm_light)
	spell_core = _sphere(self, &"SpellCore", SPELL_POSITION, 0.16, _emissive(Color("#b9f4ff"), 5.0))


func _label(text: String, point: Vector3) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 42
	label.pixel_size = 0.004
	label.rotation_degrees.x = -90.0
	label.modulate = Color("#9eaeb7")
	label.outline_size = 0
	label.position = point
	add_child(label)


func _pbr(color: Color, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	return material


func _emissive(color: Color, energy: float) -> StandardMaterial3D:
	var material := _pbr(Color(0.10, 0.10, 0.10), 0.5)
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = energy
	return material


func _sphere(parent: Node3D, label: StringName, point: Vector3, radius: float,
		material: Material) -> MeshInstance3D:
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = 40
	sphere.rings = 24
	return _mount(parent, label, point, sphere, material)


func _block(parent: Node3D, label: StringName, point: Vector3, size: Vector3,
		material: Material, bevel: float = BEVEL) -> MeshInstance3D:
	return _mount(parent, label, point, _beveled_box(size * 0.5, bevel), material)


func _mount(parent: Node3D, label: StringName, point: Vector3, mesh: Mesh,
		material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = label
	instance.mesh = mesh
	instance.material_override = material
	instance.position = point
	parent.add_child(instance, true)
	return instance


func _beveled_box(outer: Vector3, bevel: float) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var inner := outer - Vector3.ONE * bevel
	for axis in 3:
		var a := (axis + 1) % 3
		var b := (axis + 2) % 3
		for side in [-1.0, 1.0]:
			var normal := Vector3.ZERO
			normal[axis] = side
			var quad: Array[Vector3] = []
			for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var point := normal * outer[axis]
				point[a] = corner.x * inner[a]
				point[b] = corner.y * inner[b]
				quad.append(point)
			_face(surface, quad, normal)
		for sa in [-1.0, 1.0]:
			for sb in [-1.0, 1.0]:
				var first := Vector3.ZERO
				first[axis] = -inner[axis]
				first[a] = sa * outer[a]
				first[b] = sb * inner[b]
				var last := first
				last[a] = sa * inner[a]
				last[b] = sb * outer[b]
				var span := Vector3.ZERO
				span[axis] = 2.0 * inner[axis]
				var normal := Vector3.ZERO
				normal[a] = sa
				normal[b] = sb
				_face(surface, [first, first + span, last + span, last], normal.normalized())
	for x in [-1.0, 1.0]:
		for y in [-1.0, 1.0]:
			for z in [-1.0, 1.0]:
				var signs := Vector3(x, y, z)
				var origin := signs * inner
				_face(surface, [origin + Vector3(x * bevel, 0, 0), origin + Vector3(0, y * bevel, 0),
					origin + Vector3(0, 0, z * bevel)], signs.normalized())
	surface.index()
	return surface.commit()


func _face(surface: SurfaceTool, points: Array[Vector3], normal: Vector3) -> void:
	var clockwise := (points[1] - points[0]).cross(points[2] - points[0]).dot(normal) < 0.0
	for index in range(1, points.size() - 1):
		var indices := [0, index, index + 1] if clockwise else [0, index + 1, index]
		for vertex in indices:
			surface.set_normal(normal)
			surface.add_vertex(points[vertex])
