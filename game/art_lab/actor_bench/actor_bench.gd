extends Node3D

signal cast_omen
signal cast_release
signal cleave_hitstop

const Mage = preload("res://runtime/courtyard_actors/courtyard_mage.gd")
const Knight = preload("res://runtime/courtyard_actors/stone_knight.gd")
const Adapter = preload("res://runtime/courtyard_actors/humanoid_rig_adapter.gd")
const LightRig = preload("res://art_kit/lighting/style_light_rig.gd")
const CameraRig = preload("res://art_kit/lighting/style_camera_rig.gd")
const CalibrationStone = preload("res://art_lab/actor_bench/calibration_stone.gdshader")
const ASSET_NAMES: Array[String] = ["mage", "stone_knight", "mage_staff", "stone_greatsword"]
const MAGE_START := Vector3(-1.16, 0.006, 1.06)
const KNIGHT_START := Vector3(1.34, 0.006, -0.30)
const MAGE_WALK_START := Vector3(-2.45, 0.006, 1.06)
const KNIGHT_WALK_START := Vector3(2.06, 0.006, -0.66)
const STEP_HEIGHT := 0.12
const SPELL_COLOR := Color("#7bd3db")

enum Mode { STAND, WALK, CAST, CLEAVE }

@export var mage_model_yaw_degrees := 0.0
@export var knight_model_yaw_degrees := 0.0

@onready var mage: Mage = $CourtyardMage
@onready var knight: Knight = $StoneKnight
@onready var light_rig: LightRig = $StyleLightRig
@onready var camera_rig: CameraRig = $StyleCameraRig
@onready var detail_camera: Camera3D = $DetailCamera
@onready var _deck: StaticBody3D = $CalibrationDeck

var asset_source := "proxy"
var motion_source := "proxy"
var asset_status := {}
var asset_fallback := ""
var mode := Mode.STAND
var _spell_core: MeshInstance3D
var _mage_walk := 1.0
var _knight_walk := -1.0
var _detail_view := 0
var _performance_loop := false


func _ready() -> void:
	mage.set_physics_process(false)
	knight.set_physics_process(false)
	# The shared rig is the sole follow light in this bench.
	mage.follow_light.hide()
	light_rig.register_actor(mage)
	_build_floor()
	_build_step()
	_build_spell_core()
	refresh_character_assets()
	mage.rig.omen_peak.connect(_on_cast_omen)
	mage.rig.commit_release.connect(func(): cast_release.emit())
	mage.rig.recovery_end.connect(_on_cast_recovery)
	knight.rig.commit_release.connect(_on_cleave_release)
	mage.rig.clip_finished.connect(_loop_mage_clip)
	knight.rig.clip_finished.connect(_loop_knight_clip)
	set_mode(Mode.STAND)


func refresh_character_assets() -> void:
	if mode != Mode.STAND or asset_source == "character_glb":
		return
	Adapter.register_character_texture_uids()
	var scenes: Dictionary[String, PackedScene] = {}
	for key in ASSET_NAMES:
		var path := Adapter.CHARACTER_DIR + key + ".glb"
		var on_disk := FileAccess.file_exists(path)
		var import_exists := FileAccess.file_exists(path + ".import")
		var has_resource := ResourceLoader.exists(path, "PackedScene")
		var scene := ResourceLoader.load(path, "PackedScene") as PackedScene if on_disk and has_resource else null
		var usable := scene != null and _has_mesh(scene)
		asset_status[key] = {"path": path, "on_disk": on_disk, "import_exists": import_exists,
			"resource_exists": has_resource, "has_mesh": usable}
		if usable:
			scenes[key] = scene
	if scenes.size() != ASSET_NAMES.size():
		asset_fallback = "one or more meshes are missing or unavailable as imported PackedScenes"
		return
	mage.rig.model_yaw_degrees = mage_model_yaw_degrees
	knight.rig.model_yaw_degrees = knight_model_yaw_degrees
	var mage_result := mage.rig.set_assets(scenes["mage"], null)
	var knight_result := knight.rig.set_assets(scenes["stone_knight"], null)
	asset_status["mage"]["rig_result"] = error_string(mage_result)
	asset_status["stone_knight"]["rig_result"] = error_string(knight_result)
	if mage_result == OK and knight_result == OK:
		var staff := mage.attach_prop(scenes["mage_staff"], &"StaffSocket", &"MageStaff")
		var sword := knight.attach_prop(scenes["stone_greatsword"], &"SwordSocket", &"StoneGreatsword")
		asset_status["mage_staff"]["attached"] = staff != null
		asset_status["stone_greatsword"]["attached"] = sword != null
		if staff and staff.find_child("Grip", true, false) and sword and sword.find_child("Grip", true, false) \
				and mage.rig.motion_source == mage.rig.UAL_SOURCE and knight.rig.motion_source == knight.rig.UAL_SOURCE:
			asset_source = "character_glb"
			motion_source = mage.rig.motion_source
			asset_fallback = ""
			return
	mage.attach_prop(null)
	knight.attach_prop(null)
	mage.rig.set_assets(null, null)
	knight.rig.set_assets(null, null)
	asset_fallback = "at least one model or prop failed the humanoid or attachment contract"
	push_warning(asset_fallback)


func _has_mesh(scene: PackedScene) -> bool:
	if not scene.can_instantiate():
		return false
	var instance := scene.instantiate()
	var meshes := instance.find_children("*", "MeshInstance3D", true, false)
	if instance is MeshInstance3D:
		meshes.push_front(instance)
	var usable := instance is Node3D and meshes.any(
		func(node: MeshInstance3D): return node.mesh != null and node.mesh.get_surface_count() > 0
	)
	instance.free()
	return usable


func set_mode(next: Mode) -> void:
	_performance_loop = false
	mode = next
	light_rig.end_takeover()
	_spell_core.hide()
	show_detail(0)
	var walking := mode == Mode.WALK
	mage.position = MAGE_WALK_START if walking else MAGE_START
	knight.position = KNIGHT_WALK_START if walking else KNIGHT_START
	mage.velocity = Vector3.ZERO
	knight.velocity = Vector3.ZERO
	_mage_walk = 1.0
	_knight_walk = -1.0
	var bearing := knight.global_position - mage.global_position
	_face(mage, Vector3.RIGHT if walking else bearing)
	_face(knight, Vector3.LEFT if walking else -bearing)
	mage.rig.animation_player.stop()
	knight.rig.animation_player.stop()
	match mode:
		Mode.STAND:
			mage.rig.play_clip(&"idle")
			knight.rig.play_clip(&"idle")
		Mode.WALK:
			mage.rig.play_clip(&"move")
			knight.rig.play_clip(&"move")
		Mode.CAST:
			mage.rig.play_clip(&"cast")
			knight.rig.play_clip(&"idle")
		Mode.CLEAVE:
			mage.rig.play_clip(&"idle")
			knight.rig.play_clip(&"heavy_cleave")


func start_performance_loop() -> void:
	set_mode(Mode.CAST)
	_performance_loop = true
	knight.rig.play_clip(&"heavy_cleave")


## View 0 is the shared camera, 1 is the mage and 2 is the knight.
func show_detail(view: int) -> void:
	_detail_view = view
	if view == 0:
		camera_rig.camera.make_current()
		return
	_position_detail_camera()
	detail_camera.make_current()


func _position_detail_camera() -> void:
	var subject: Node3D = mage if _detail_view == 1 else knight
	var height := mage.rig.actor_height if _detail_view == 1 else knight.rig.actor_height
	var focus := subject.global_position + Vector3.UP * height * 0.51
	var forward := -subject.global_basis.z
	var yaw := 36.0 if _detail_view == 1 else -28.0
	var eye := focus + forward.rotated(Vector3.UP, deg_to_rad(yaw)) * 4.65 + Vector3.UP * 2.26
	detail_camera.look_at_from_position(eye, focus)


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1: set_mode(Mode.STAND)
			KEY_2: set_mode(Mode.WALK)
			KEY_3: set_mode(Mode.CAST)
			KEY_4: set_mode(Mode.CLEAVE)
			KEY_R: show_detail((_detail_view + 1) % 3)
			KEY_ESCAPE: get_tree().quit()


func _physics_process(delta: float) -> void:
	if mode == Mode.WALK:
		_mage_walk = _walk(mage, _mage_walk, 1.90, delta)
		_knight_walk = _walk(knight, _knight_walk, 1.46, delta)
	else:
		_move(mage, Vector3.ZERO, delta)
		_move(knight, Vector3.ZERO, delta)
	mage.rig.step(delta)
	knight.rig.step(delta)
	if _detail_view != 0:
		_position_detail_camera()


func _walk(actor: CharacterBody3D, sign_x: float, speed: float, delta: float) -> float:
	if actor.position.x * sign_x >= 2.48:
		sign_x = -sign_x
	var axis := global_basis.x * sign_x
	_face(actor, axis)
	_move(actor, axis * speed, delta)
	return sign_x


func _move(actor: CharacterBody3D, planar: Vector3, delta: float) -> void:
	actor.velocity = planar + Vector3.UP * actor.velocity.y + actor.get_gravity() * delta
	actor.move_and_slide()


func _face(actor: Node3D, heading: Vector3) -> void:
	actor.global_rotation.y = atan2(-heading.x, -heading.z)


func _on_cast_omen() -> void:
	var staff := mage.rig.socket(&"StaffSocket")
	var position := staff.global_position - mage.global_basis.z * 0.65 + Vector3.UP * 0.43
	_spell_core.global_position = position
	_spell_core.show()
	light_rig.begin_takeover(position, SPELL_COLOR, 3.6, 5.1)
	cast_omen.emit()


func _on_cast_recovery() -> void:
	if not _performance_loop:
		light_rig.end_takeover()
		_spell_core.hide()


func _on_cleave_release() -> void:
	knight.rig.hold_animation(Knight.HITSTOP_SECONDS)
	cleave_hitstop.emit()


func _loop_mage_clip(clip: StringName) -> void:
	if clip == &"cast":
		mage.rig.play_clip(&"cast" if _performance_loop else &"idle")


func _loop_knight_clip(clip: StringName) -> void:
	if clip == &"heavy_cleave":
		knight.rig.play_clip(&"heavy_cleave" if _performance_loop else &"idle")


func _build_floor() -> void:
	_deck.get_node("Foundation").material_override = _stone(Color("#30373e"), 0.88)
	var stones := [_stone(Color("#3c454b"), 0.83), _stone(Color("#40494e"), 0.80),
		_stone(Color("#384249"), 0.86)]
	# The twenty paving stones use three material finishes.
	# Batch each finish while retaining every original face, normal and seam.
	var tile := BoxMesh.new()
	tile.size = Vector3(2.781, 0.024, 2.286)
	var deck_mesh := ArrayMesh.new()
	for finish in stones.size():
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		for x in 5:
			for z in 4:
				if (x + z * 2) % stones.size() == finish:
					var origin := Vector3(2.8 * (x - 2), 0.148, 2.3 * (z - 1.5))
					surface.append_from(tile, 0, Transform3D(Basis.IDENTITY, origin))
		surface.set_material(stones[finish])
		surface.commit(deck_mesh)
	var paving := MeshInstance3D.new()
	paving.name = "Paving"
	paving.mesh = deck_mesh
	_deck.add_child(paving)


func _build_step() -> void:
	# The long edges slope at atan(0.12 / 0.29), within the actor's floor-angle limit.
	var profile := [
		Vector2(-1.19, -0.072), Vector2(1.19, -0.072), Vector2(1.19, 0),
		Vector2(0.90, STEP_HEIGHT), Vector2(-0.90, STEP_HEIGHT), Vector2(-1.19, 0),
	]
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var front: Array[Vector3] = []
	var back: Array[Vector3] = []
	for corner: Vector2 in profile:
		front.append(Vector3(corner.x, corner.y, 0.66))
		back.append(Vector3(corner.x, corner.y, -0.66))
	_face_mesh(surface, front, Vector3.BACK)
	_face_mesh(surface, back, Vector3.FORWARD)
	for edge in profile.size():
		var next := (edge + 1) % profile.size()
		var span: Vector2 = profile[next] - profile[edge]
		var normal := Vector3(span.y, -span.x, 0).normalized()
		_face_mesh(surface, [front[edge], back[edge], back[next], front[next]], normal)
	var mesh := surface.commit()
	var step := StaticBody3D.new()
	step.name = &"LowStep"
	step.position = Vector3(0.18, 0, MAGE_WALK_START.z)
	var tread := MeshInstance3D.new()
	tread.mesh = mesh
	tread.material_override = _stone(Color("#566168"), 0.75)
	step.add_child(tread)
	var shape := CollisionShape3D.new()
	shape.shape = mesh.create_trimesh_shape()
	step.add_child(shape)
	add_child(step)


func _face_mesh(surface: SurfaceTool, vertices: Array[Vector3], normal: Vector3) -> void:
	var clockwise := (vertices[1] - vertices[0]).cross(vertices[2] - vertices[0]).dot(normal) < 0.0
	for index in range(1, vertices.size() - 1):
		var triangle := [0, index, index + 1] if clockwise else [0, index + 1, index]
		for vertex in triangle:
			surface.set_normal(normal)
			surface.add_vertex(vertices[vertex])


func _build_spell_core() -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 0.085
	mesh.height = 0.17
	mesh.radial_segments = 16
	mesh.rings = 10
	var emission := StandardMaterial3D.new()
	emission.albedo_color = Color("#d2fafd")
	emission.roughness = 0.5
	emission.emission_enabled = true
	emission.emission = Color("#b9f4ff")
	emission.emission_energy_multiplier = 4.0
	_spell_core = MeshInstance3D.new()
	_spell_core.mesh = mesh
	_spell_core.material_override = emission
	_spell_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_spell_core.hide()
	add_child(_spell_core)


func _stone(color: Color, roughness: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = CalibrationStone
	material.set_shader_parameter(&"stone_color", color)
	material.set_shader_parameter(&"stone_roughness", roughness)
	return material
