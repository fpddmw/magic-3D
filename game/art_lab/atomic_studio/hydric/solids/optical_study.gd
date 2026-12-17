extends Node3D
## AtomicStudio only. The original camera poses are Blender film gates.
## Alternate specimens with the AutoFrame group share the same optics at any scale.
const Closed = preload("res://art_lab/atomic_studio/hydric/solids/closed_occupancy.gd")
const Ice = preload("res://art_kit/B_media/matter/IceSkin.tres")
@export var clay: Material
@export var neutral: Material
@export var backdrop: Material

var samples: Array[MeshInstance3D] = []
var volumes: Array[Closed] = []
var surfaces: Dictionary[Mesh, ShaderMaterial] = {}
var poses: Array[Transform3D] = []
var bench_floor: MeshInstance3D
var reference: Environment
var selected := 0
var plain := false
var diagnostic := false
var wetness := 0.0
var entrained := 0.65
var stress := 0.45
var _camera: Camera3D
var _pivot: Vector3
var _lights := 0.0
var _saved_size := Vector2i.ZERO

func _ready() -> void:
	# A standalone F6 view should use the same film gate as the source.
	if get_tree().current_scene == self:
		_saved_size = get_window().content_scale_size
		get_window().content_scale_size = Vector2i(1920, 1200)
	reference = $Studio.environment.duplicate()
	$Studio.environment = reference
	bench_floor = $Plinth.find_children("*", "MeshInstance3D")[0]
	reference.glow_intensity = 0.84
	for layer in 7:
		reference.set_glow_level(layer, [0.24, 0.54, 0.85, 0.57, 0.21, 0.12, 0.03][layer])
	reference.glow_strength = 1.0
	reference.glow_hdr_threshold = 1.2
	for view: Camera3D in $Views.get_children():
		poses.append(view.global_transform)
		if view.current:
			_camera = view
	for instance: Node3D in $Samples.get_children():
		var obj: MeshInstance3D = instance.find_children("*", "MeshInstance3D")[0]
		samples.append(obj)
		if instance.is_in_group("AutoFrame"):
			instance.position.y -= (obj.global_transform * obj.get_aabb()).position.y
	choose_sample(0)

func _material_for(mesh: Mesh) -> ShaderMaterial:
	if not surfaces.has(mesh):
		var material: ShaderMaterial = Ice.duplicate()
		var field := Closed.new()
		field.build(mesh, material)
		volumes.append(field)
		surfaces[mesh] = material
	return surfaces[mesh]

func choose_sample(index: int) -> void:
	selected = index % samples.size()
	for i in samples.size():
		$Samples.get_child(i).visible = i == selected
	select_view(_camera.get_index())
	present()

func select_view(index: int) -> void:
	_camera = $Views.get_child(index)
	_camera.global_transform = poses[index]
	var obj := samples[selected]
	var box := obj.global_transform * obj.get_aabb()
	var axis := _camera.global_basis.z
	if $Samples.get_child(selected).is_in_group("AutoFrame"):
		var distance := box.size[box.size.max_axis_index()] * 0.84 / tan(deg_to_rad(_camera.fov) * 0.5)
		_camera.global_position = box.get_center() + axis * distance
	_pivot = _camera.global_position - axis * axis.dot(_camera.global_position - box.get_center())
	_camera.make_current()
	_update_guide()

func orbit(yaw: float, pitch: float = 0.0, zoom: float = 1.0) -> void:
	var radius := _camera.global_position.distance_to(_pivot)
	var frame := _camera.global_basis
	var angle := asin(clampf(frame.z.y, -1.0, 1.0))
	var tilt := clampf(angle + pitch, 0.015, 1.52) - angle
	frame = (Basis(Vector3.UP, yaw) * frame * Basis(Vector3.RIGHT, -tilt)).orthonormalized()
	var distance := clampf(radius * zoom, _camera.near * 2.0, _camera.far * 0.5)
	_camera.global_transform = Transform3D(frame, _pivot + frame.z * distance)

func turn_lights(angle: float) -> void:
	_lights += angle
	var rotation_y := Basis(Vector3.UP, angle)
	$Key.basis = rotation_y * $Key.basis
	$Rim.basis = rotation_y * $Rim.basis
	$Canopy.position = rotation_y * $Canopy.position
	present()

func present() -> void:
	bench_floor.material_override = neutral if plain else backdrop
	reference.background_color = Color(0.095, 0.105, 0.13) if plain else Color(0.16, 0.185, 0.235)
	reference.glow_enabled = not plain and not diagnostic
	reference.ssao_enabled = plain
	$Key.light_color = Color(1, 0.952, 0.906) if plain else Color(0.79, 0.921, 1)
	$Canopy.visible = not plain
	var obj := samples[selected]
	_update_guide()
	if plain:
		obj.material_override = clay
		return
	var material := _material_for(obj.mesh)
	obj.material_override = material
	var color: Color = $Key.light_color.srgb_to_linear()
	material.set_shader_parameter("light_direction", $Key.global_basis.z)
	material.set_shader_parameter("light_energy", Vector3(color.r, color.g, color.b) * $Key.light_energy)
	material.set_shader_parameter("rim_direction", $Rim.global_basis.z)
	material.set_shader_parameter("source_origin", $Canopy.global_position)
	material.set_shader_parameter("source_flux", $Canopy.light_energy)
	material.set_shader_parameter("source_radius", $Canopy.light_size)
	material.set_shader_parameter("diagnostic", int(diagnostic))
	material.set_shader_parameter("wetness", wetness)
	material.set_shader_parameter("entrained", entrained)
	material.set_shader_parameter("stress", stress)

func _update_guide() -> void:
	if not $Guide.visible:
		return
	var mode := "白模" if plain else ("光程" if diagnostic else "参考光")
	var obj := samples[selected]
	var size := (obj.global_transform * obj.get_aabb()).size
	$Guide/Title.text = "冰   /   %s      %02d   %s" % [mode, _camera.get_index() + 1, _camera.name]
	$Guide/Values.text = "%.2f × %.2f × %.2f m      湿润 %.2f    夹气 %.2f    细裂 %.2f" % [
		size.x, size.y, size.z, wetness, entrained, stress]

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		orbit(-0.005 * event.relative.x, 0.005 * event.relative.y)
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			orbit(0.0, 0.0, 0.92)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			orbit(0.0, 0.0, 1.0 / 0.92)
	if not event is InputEventKey or not event.pressed:
		return
	var step := -0.05 if event.shift_pressed else 0.05
	if event.keycode in [KEY_W, KEY_A, KEY_S]:
		match event.keycode:
			KEY_W: wetness = clampf(wetness + step, 0.0, 1.0)
			KEY_A: entrained = clampf(entrained + step, 0.0, 1.0)
			KEY_S: stress = clampf(stress + step, 0.0, 1.0)
		present()
		return
	if event.echo:
		return
	if event.keycode >= KEY_1 and event.keycode < KEY_1 + poses.size():
		select_view(event.keycode - KEY_1)
	match event.keycode:
		KEY_H:
			$Guide.visible = not $Guide.visible
			_update_guide()
		KEY_TAB: choose_sample(selected + 1)
		KEY_C:
			plain = not plain
			present()
		KEY_D:
			diagnostic = plain or not diagnostic
			plain = false
			present()
		KEY_L: turn_lights(signf(step) * PI / 3.0)
		KEY_R:
			wetness = 0.0
			entrained = 0.65
			stress = 0.45
			plain = false
			diagnostic = false
			select_view(0)
			turn_lights(-_lights)

func _exit_tree() -> void:
	if _saved_size != Vector2i.ZERO:
		get_window().content_scale_size = _saved_size
	for field in volumes:
		field.release()
