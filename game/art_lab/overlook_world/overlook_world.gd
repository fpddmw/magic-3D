extends Node3D
## Open-world Scheme-A Overlook controller: material binding, PURE_CLAY toggle,
## camera presets (0..5), sky/sunlight alignment, ambient drift, and minimal HUD.

const PATH_NEAR := "res://art_kit/architecture/overlook/shaders/overlook_near.tres"
const PATH_MID := "res://art_kit/architecture/overlook/shaders/overlook_mid.tres"
const PATH_FAR := "res://art_kit/architecture/overlook/shaders/overlook_far.tres"
const PATH_FOLIAGE := "res://art_kit/architecture/overlook/shaders/foliage_wind.tres"
const PATH_CLOUD := "res://art_kit/architecture/overlook/shaders/cloud_sea.tres"
const PATH_CLAY := "res://art_kit/architecture/overlook/shaders/overlook_clay.tres"

const DEFAULT_MOON_DIR := Vector3(-0.10, 0.25, -0.96)
const DEFAULT_TWILIGHT_DIR := Vector3(0.28, 0.04, -0.96)

const PRESET_NAMES := {
	0: "0: Free Follow Cam",
	1: "1: Hero Overlook Vista",
	2: "2: Upper Portico Overlook",
	3: "3: Cliff Overhang Plunge",
	4: "4: 180° Reverse View",
	5: "5: Near Craftsmanship",
}

@export var pennon_material: ShaderMaterial

@onready var _world_env: WorldEnvironment = $WorldEnvironment
@onready var _moon_key: DirectionalLight3D = $MoonKey
@onready var _twilight_rim: DirectionalLight3D = $TwilightRim
@onready var _player: CharacterBody3D = $PlayerRigHost
@onready var _near_kit: Node3D = $NearKit
@onready var _banners: Node3D = $NearKit/Banners
@onready var _foliage: Node3D = $Foliage
@onready var _mid_vista: Node3D = $MidVista
@onready var _far_vista: Node3D = $FarVista
@onready var _cloud_sea: Node3D = $CloudSea
@onready var _braziers_root: Node3D = $NearKit/Braziers
@onready var _cameras_root: Node3D = $InspectionCameras
@onready var _hud_panel: PanelContainer = $HUD/Panel
@onready var _hud_label: Label = $HUD/Panel/Margin/InfoLabel

var _mat_near: Material
var _mat_mid: Material
var _mat_far: Material
var _mat_foliage: Material
var _mat_cloud: Material
var _mat_clay: Material
var _sky_mat: ShaderMaterial
var _pennon_mats: Array[ShaderMaterial] = []

var _clay_cache: Array[Dictionary] = []
var _clay_active := false
var _hud_visible := true
var _active_preset := 0
var _drift_m := 0.0
var _flicker_time := 0.0
var _smoothed_ms := 16.6
var _brazier_lights: Array[Dictionary] = []
var _preset_cameras: Dictionary = {}


func _ready() -> void:
	_load_materials()
	_assign_scene_materials()
	_align_sky_and_lights()
	_collect_brazier_lights()
	_collect_preset_cameras()
	set_camera_preset(0)
	_update_hud_text()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo:
		return

	match ke.keycode:
		KEY_0, KEY_KP_0:
			set_camera_preset(0)
		KEY_1, KEY_KP_1:
			set_camera_preset(1)
		KEY_2, KEY_KP_2:
			set_camera_preset(2)
		KEY_3, KEY_KP_3:
			set_camera_preset(3)
		KEY_4, KEY_KP_4:
			set_camera_preset(4)
		KEY_5, KEY_KP_5:
			set_camera_preset(5)
		KEY_C:
			toggle_clay_mode()
		KEY_H:
			_hud_visible = not _hud_visible
			if is_instance_valid(_hud_panel):
				_hud_panel.visible = _hud_visible


func _process(delta: float) -> void:
	_drift_m += delta * 1.15
	_flicker_time += delta
	_smoothed_ms = lerpf(_smoothed_ms, delta * 1000.0, 1.0 - exp(-delta * 6.0))

	_push_drift(_sky_mat)
	_push_drift(_mat_mid as ShaderMaterial)
	_push_drift(_mat_far as ShaderMaterial)
	_push_drift(_mat_foliage as ShaderMaterial)
	_push_drift(_mat_cloud as ShaderMaterial)

	var gust := 2.0 + 0.45 * sin(_flicker_time * 0.75) + 0.25 * cos(_flicker_time * 1.6)
	for pm in _pennon_mats:
		pm.set_shader_parameter(&"drift_m", _drift_m)
		pm.set_shader_parameter(&"wind_m_s", gust)

	for entry in _brazier_lights:
		var light := entry["light"] as OmniLight3D
		if is_instance_valid(light):
			var base: float = entry["base_energy"]
			var phase: float = entry["phase"]
			var mod := 1.0 + 0.055 * sin(_flicker_time * 7.1 + phase) + 0.03 * sin(_flicker_time * 13.4 + phase * 1.7)
			light.light_energy = base * mod

	if _hud_visible:
		_update_hud_text()


func set_camera_preset(index: int) -> void:
	if index == 0:
		_active_preset = 0
		if is_instance_valid(_player) and _player.has_method(&"set_free_cam_active"):
			_player.set_free_cam_active(true)
		_update_hud_text()
		return

	if not _preset_cameras.has(index):
		return
	_active_preset = index
	if is_instance_valid(_player) and _player.has_method(&"set_free_cam_active"):
		_player.set_free_cam_active(false)
	var cam := _preset_cameras[index] as Camera3D
	if is_instance_valid(cam):
		cam.make_current()
	_update_hud_text()


func toggle_clay_mode() -> void:
	if not _mat_clay:
		return
	_clay_active = not _clay_active
	for entry in _clay_cache:
		var mesh_inst := entry["node"] as MeshInstance3D
		if not is_instance_valid(mesh_inst):
			continue
		if _clay_active:
			mesh_inst.material_override = _mat_clay
		else:
			mesh_inst.material_override = entry["override"]
			var surfaces: Array = entry["surfaces"]
			for i in surfaces.size():
				mesh_inst.set_surface_override_material(i, surfaces[i])
	_update_hud_text()


func _load_materials() -> void:
	_mat_near = _safe_load_material(PATH_NEAR)
	_mat_mid = _safe_load_material(PATH_MID)
	_mat_far = _safe_load_material(PATH_FAR)
	_mat_foliage = _safe_load_material(PATH_FOLIAGE)
	_mat_cloud = _safe_load_material(PATH_CLOUD)
	_mat_clay = _safe_load_material(PATH_CLAY)

	if is_instance_valid(_world_env) and _world_env.environment and _world_env.environment.sky:
		_sky_mat = _world_env.environment.sky.sky_material as ShaderMaterial


func _safe_load_material(path: String) -> Material:
	if ResourceLoader.exists(path):
		return load(path) as Material
	return null


func _assign_scene_materials() -> void:
	_clay_cache.clear()
	_pennon_mats.clear()

	if is_instance_valid(_near_kit):
		for m: MeshInstance3D in _near_kit.find_children("*", "MeshInstance3D", true, false):
			var is_banner := is_instance_valid(_banners) and _banners.is_ancestor_of(m)
			var is_water := m.name == &"CisternWater"
			if is_banner:
				if pennon_material:
					m.material_override = pennon_material
				var banner_mat := m.material_override as ShaderMaterial
				if banner_mat and not _pennon_mats.has(banner_mat):
					_pennon_mats.append(banner_mat)
			elif not is_water and _mat_near and _uses_belfry_paint(m):
				m.material_override = _mat_near
			_cache_mesh_materials(m)

	if is_instance_valid(_foliage):
		for m: MeshInstance3D in _foliage.find_children("*", "MeshInstance3D", true, false):
			if _mat_foliage:
				m.material_override = _mat_foliage
			_cache_mesh_materials(m)

	if is_instance_valid(_mid_vista):
		for m: MeshInstance3D in _mid_vista.find_children("*", "MeshInstance3D", true, false):
			if _mat_mid:
				m.material_override = _mat_mid
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_cache_mesh_materials(m)

	if is_instance_valid(_far_vista):
		for m: MeshInstance3D in _far_vista.find_children("*", "MeshInstance3D", true, false):
			if _mat_far:
				m.material_override = _mat_far
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_cache_mesh_materials(m)

	if is_instance_valid(_cloud_sea):
		for m: MeshInstance3D in _cloud_sea.find_children("*", "MeshInstance3D", true, false):
			if _mat_cloud:
				m.material_override = _mat_cloud
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_cache_mesh_materials(m)


func _uses_belfry_paint(mesh_inst: MeshInstance3D) -> bool:
	var cur: Node = mesh_inst
	while cur and cur != _near_kit:
		var sp := cur.scene_file_path
		if sp.contains("/overlook/near/") or sp.contains("/belfry/"):
			return true
		cur = cur.get_parent()
	return false


func _cache_mesh_materials(mesh_inst: MeshInstance3D) -> void:
	var surfaces: Array = []
	if mesh_inst.mesh:
		for i in mesh_inst.mesh.get_surface_count():
			surfaces.append(mesh_inst.get_surface_override_material(i))
	_clay_cache.append({
		"node": mesh_inst,
		"override": mesh_inst.material_override,
		"surfaces": surfaces,
	})


func _align_sky_and_lights() -> void:
	var moon_dir := DEFAULT_MOON_DIR.normalized()
	var twilight_dir := DEFAULT_TWILIGHT_DIR.normalized()

	if is_instance_valid(_sky_mat) and _sky_mat.shader:
		var m_param: Variant = _read_shader_vec3(_sky_mat, &"moon_dir")
		if m_param is Vector3 and (m_param as Vector3).length_squared() > 0.0001:
			moon_dir = (m_param as Vector3).normalized()
		else:
			_sky_mat.set_shader_parameter(&"moon_dir", moon_dir)

		var t_param: Variant = _read_shader_vec3(_sky_mat, &"twilight_dir")
		if t_param is Vector3 and (t_param as Vector3).length_squared() > 0.0001:
			twilight_dir = (t_param as Vector3).normalized()
		else:
			_sky_mat.set_shader_parameter(&"twilight_dir", twilight_dir)

	if is_instance_valid(_moon_key):
		_moon_key.look_at_from_position(moon_dir * 40.0, Vector3.ZERO, Vector3.UP)
	if is_instance_valid(_twilight_rim):
		_twilight_rim.look_at_from_position(twilight_dir * 40.0, Vector3.ZERO, Vector3.UP)


func _read_shader_vec3(mat: ShaderMaterial, param_name: StringName) -> Variant:
	var current: Variant = mat.get_shader_parameter(param_name)
	if current is Vector3 and (current as Vector3).length_squared() > 0.0001:
		return current
	if mat.shader:
		var def_val: Variant = RenderingServer.shader_get_parameter_default(mat.shader.get_rid(), param_name)
		if def_val is Vector3:
			return def_val
	return null


func _collect_brazier_lights() -> void:
	_brazier_lights.clear()
	if not is_instance_valid(_braziers_root):
		return
	var idx := 0
	for light: OmniLight3D in _braziers_root.find_children("*", "OmniLight3D", true, false):
		_brazier_lights.append({
			"light": light,
			"base_energy": light.light_energy,
			"phase": float(idx) * 1.73,
		})
		idx += 1


func _collect_preset_cameras() -> void:
	_preset_cameras.clear()
	if not is_instance_valid(_cameras_root):
		return
	for i in range(1, 6):
		for child in _cameras_root.get_children():
			if child is Camera3D and child.name.begins_with("Cam%d" % i):
				_preset_cameras[i] = child
				break


func _push_drift(mat: ShaderMaterial) -> void:
	if mat:
		mat.set_shader_parameter(&"drift_m", _drift_m)


func _update_hud_text() -> void:
	if not is_instance_valid(_hud_label):
		return
	var fps := Engine.get_frames_per_second()
	var prims := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	var cam_str: String = PRESET_NAMES.get(_active_preset, "Free")
	var clay_str := "PURE_CLAY" if _clay_active else "STYLED"
	_hud_label.text = (
		"FPS: %d (%.2f ms) | Prims: %d\n"
		+ "Cam: %s | Mode: %s\n"
		+ "[WASD] Move  [Shift] Sprint  [Drag/Arrows/QE] Orbit  [Wheel] Zoom\n"
		+ "[0] Free  [1-5] Presets  [C] Clay  [H] Hide HUD"
	) % [fps, _smoothed_ms, prims, cam_str, clay_str]
