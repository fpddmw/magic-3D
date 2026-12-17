extends Node3D
## Shoreline 360-degree Open-World controller (Batch 6C):
## - Chiaroscuro twilight sky + Forward+ SSR + analytic lantern & lunar glints (zero cyclic World3D VP)
## - Zero hardcoded TIME water/waterfall scrolling (calm mirror-flat & zero plume when breeze & flow == 0)
## - PURE_CLAY vs STYLED toggle [C], Dual camera [V], Presets [0..6], HUD [H]

const FOLIAGE_CLAY_MAT := preload("res://art_lab/shoreline_world/shaders/foliage_clay.tres")
const FOLIAGE_CANOPY_MAT := preload("res://art_kit/architecture/shoreline/materials/foliage_canopy.tres")
const TERRAIN_SPLAT_MAT := preload("res://art_kit/architecture/shoreline/materials/shoreline_terrain_splat.tres")
const SKY_TWILIGHT := preload("res://art_lab/shoreline_world/shaders/sky_shoreline_twilight.tres")
const MAT_VALLEY_DIST := preload("res://art_lab/shoreline_world/shaders/valley_distance_360.tres")
const MAT_WATER_SEA := preload("res://art_lab/shoreline_world/shaders/water_mirror_sea.tres")
const MAT_WATERFALL := preload("res://art_kit/architecture/shoreline/materials/waterfall_plume.tres")
const PENNON_SHADER := preload("res://art_kit/architecture/valley/pennon.gdshader")

const PRESET_NAMES := {
	0: "0: Player Cam",
	1: "1: 0 deg Seaward Sanctuary & Beaches",
	2: "2: 180 deg Open Meadow Cloister Valley",
	3: "3: West Crescent Beach & Sandbar",
	4: "4: East Meadow Bluff & Wind Grass",
	5: "5: 52.5 deg Oblique 2.5D Tactical",
	6: "6: 360 deg Master Basin Overview",
}

@export var clay_mode := false
@export var ambient_breeze := Vector3(0.95, 0.0, 0.36)
@export var canal_flow_m_s := 0.95

@onready var _world_env: WorldEnvironment = $WorldEnvironment
@onready var _sun_key: DirectionalLight3D = $SunKey
@onready var _sky_fill: DirectionalLight3D = $SkyFill
@onready var _player: CharacterBody3D = $PlayerRig
@onready var _water_root: Node3D = $Water
@onready var _mirror_sea: MeshInstance3D = $Water/MirrorSea
@onready var _waterfalls_root: Node3D = $Water/Waterfalls
@onready var _distant_root: Node3D = $DistantValley
@onready var _pennons_root: Node3D = $CloisterValley/Pennons
@onready var _lanterns_root: Node3D = $ThresholdGate/BelfryLanterns
@onready var _sanctuary_swifts: MultiMeshInstance3D = $AtmosphericLife/SanctuarySwifts
@onready var _viaduct_swifts: MultiMeshInstance3D = $AtmosphericLife/ViaductSwifts
@onready var _grass_fields: Node3D = get_node_or_null("Flora/GrassFields")
@onready var _cameras_root: Node3D = $InspectionCameras
@onready var _hud_panel: PanelContainer = $HUD/Panel
@onready var _hud_label: Label = $HUD/Panel/Margin/InfoLabel

var _clay_solid: StandardMaterial3D
var _clay_water: StandardMaterial3D
var _clay_sky: ProceduralSkyMaterial

var _sky_mat: ShaderMaterial
var _sea_water_mat: ShaderMaterial
var _canal_water_mat: ShaderMaterial
var _waterfall_mat: ShaderMaterial
var _pennon_mat: ShaderMaterial

var _lantern_lights: Array[OmniLight3D] = []
var _lantern_base_energies: Array[float] = []
var _emitter_sites: Array[Vector4] = []
var _emitter_radiance: Array[Vector4] = []

var _clay_cache: Array[Dictionary] = []
var _clay_active := false
var _hud_visible := true
var _active_preset := 0
var _smoothed_ms := 16.6
var _preset_cameras: Dictionary = {}

var _wind_drift_m := 0.0
var _flow_path_m := 0.0
var _flame_phase := 0.0


func _ready() -> void:
	_build_clay_materials()
	_setup_styled_materials()
	_collect_preset_cameras()
	set_camera_preset(0)
	call_deferred("_finalize_materials_and_lighting")


func _finalize_materials_and_lighting() -> void:
	await get_tree().process_frame
	_apply_styled_materials()
	_attach_lantern_lights()
	sync_world_physical_drivers()
	_cache_all_meshes()
	set_clay_mode(clay_mode)
	_update_hud_text()


func _build_clay_materials() -> void:
	_clay_solid = StandardMaterial3D.new()
	_clay_solid.albedo_color = Color(0.76, 0.78, 0.81)
	_clay_solid.roughness = 0.90
	_clay_solid.metallic = 0.0

	_clay_water = StandardMaterial3D.new()
	_clay_water.albedo_color = Color(0.42, 0.46, 0.52)
	_clay_water.roughness = 0.84
	_clay_water.metallic = 0.0

	_clay_sky = ProceduralSkyMaterial.new()
	_clay_sky.sky_top_color = Color(0.11, 0.15, 0.23)
	_clay_sky.sky_horizon_color = Color(0.26, 0.28, 0.36)
	_clay_sky.ground_bottom_color = Color(0.08, 0.10, 0.14)
	_clay_sky.ground_horizon_color = Color(0.26, 0.28, 0.36)


func _setup_styled_materials() -> void:
	_sky_mat = SKY_TWILIGHT
	_sea_water_mat = MAT_WATER_SEA.duplicate() as ShaderMaterial
	_canal_water_mat = MAT_WATER_SEA.duplicate() as ShaderMaterial
	_waterfall_mat = MAT_WATERFALL.duplicate() as ShaderMaterial
	_pennon_mat = ShaderMaterial.new()
	_pennon_mat.shader = PENNON_SHADER
	_pennon_mat.set_shader_parameter(&"drift_m", 0.0)
	_pennon_mat.set_shader_parameter(&"wind_m_s", 1.0)


func _apply_styled_materials() -> void:
	if is_instance_valid(_mirror_sea) and _sea_water_mat:
		_sea_water_mat.set_shader_parameter(&"use_bathymetry", true)
		_mirror_sea.material_override = _sea_water_mat

	if is_instance_valid(_waterfalls_root) and _waterfall_mat:
		for m: MeshInstance3D in _waterfalls_root.find_children("*", "MeshInstance3D", true, false):
			m.material_override = _waterfall_mat
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	if is_instance_valid(_water_root) and _canal_water_mat:
		_canal_water_mat.set_shader_parameter(&"use_bathymetry", false)
		for m: MeshInstance3D in _water_root.find_children("*", "MeshInstance3D", true, false):
			if m == _mirror_sea:
				continue
			if is_instance_valid(_waterfalls_root) and _waterfalls_root.is_ancestor_of(m):
				continue
			m.material_override = _canal_water_mat

	if is_instance_valid(_distant_root):
		for m: MeshInstance3D in _distant_root.find_children("*", "MeshInstance3D", true, false):
			m.material_override = MAT_VALLEY_DIST
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	if is_instance_valid(_pennons_root) and _pennon_mat:
		for m: MeshInstance3D in _pennons_root.find_children("*", "MeshInstance3D", true, false):
			m.material_override = _pennon_mat
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _attach_lantern_lights() -> void:
	_lantern_lights.clear()
	_lantern_base_energies.clear()
	_emitter_sites.clear()
	_emitter_radiance.clear()
	if not is_instance_valid(_lanterns_root):
		return
	for child in _lanterns_root.get_children():
		if not (child is Node3D):
			continue
		var light := OmniLight3D.new()
		light.name = &"WarmLanternGlow"
		light.position = Vector3(0.0, 1.05, 0.0)
		light.light_color = Color(1.0, 0.60, 0.22)
		light.light_energy = 3.1
		light.omni_range = 10.2
		light.omni_attenuation = 1.30
		light.light_specular = 0.28
		light.shadow_enabled = false
		child.add_child(light)
		_lantern_lights.append(light)
		_lantern_base_energies.append(3.1)

		if _emitter_sites.size() < 12:
			var gp := light.global_position
			_emitter_sites.append(Vector4(gp.x, gp.y, gp.z, 0.065))
			_emitter_radiance.append(Vector4(0.92, 0.44, 0.14, 26.0))

	while _emitter_sites.size() < 12:
		_emitter_sites.append(Vector4.ZERO)
		_emitter_radiance.append(Vector4.ZERO)

	var count := mini(_lantern_lights.size(), 12)
	for wm in [_sea_water_mat, _canal_water_mat]:
		if wm:
			wm.set_shader_parameter(&"emitter_count", count)
			wm.set_shader_parameter(&"emitter_sites", _emitter_sites)
			wm.set_shader_parameter(&"emitter_radiance", _emitter_radiance)


func sync_world_physical_drivers() -> void:
	var wind_spd := ambient_breeze.length()
	if _sky_mat:
		_sky_mat.set_shader_parameter(&"wind_drift_m", _wind_drift_m)
	MAT_VALLEY_DIST.set_shader_parameter(&"wind_drift_m", _wind_drift_m)
	TERRAIN_SPLAT_MAT.set_shader_parameter(&"wind_path_m", _wind_drift_m)
	FOLIAGE_CANOPY_MAT.set_shader_parameter(&"wind_velocity", ambient_breeze)
	FOLIAGE_CANOPY_MAT.set_shader_parameter(&"wind_phase", _wind_drift_m)
	if is_instance_valid(_grass_fields) and _grass_fields.has_method(&"set_wind"):
		_grass_fields.set_wind(ambient_breeze, _wind_drift_m)
	if _pennon_mat:
		_pennon_mat.set_shader_parameter(&"drift_m", _wind_drift_m)
		_pennon_mat.set_shader_parameter(&"wind_m_s", wind_spd)

	var wind_pkt := {"wind_path_m": _wind_drift_m, "wind": ambient_breeze}
	if is_instance_valid(_sanctuary_swifts) and _sanctuary_swifts.has_method(&"read_wind"):
		_sanctuary_swifts.read_wind(&"realized_extent", wind_pkt)
	if is_instance_valid(_viaduct_swifts) and _viaduct_swifts.has_method(&"read_wind"):
		_viaduct_swifts.read_wind(&"realized_extent", wind_pkt)
	if is_instance_valid(_player):
		_player.set(&"external_wind", ambient_breeze)

	var flow_abs := absf(canal_flow_m_s)
	var sea_amp := clampf(flow_abs * 0.45, 0.0, 0.65)
	var sea_ripples: Array[Vector4] = [
		Vector4(0.0, -0.70, sea_amp, fmod(_flow_path_m * 1.40, 2.4) if sea_amp > 0.0 else 0.0),
		Vector4(-8.0, 3.20, sea_amp * 0.85, fmod(_flow_path_m * 1.40 + 0.85, 2.4) if sea_amp > 0.0 else 0.0),
		Vector4(8.0, 3.20, sea_amp * 0.85, fmod(_flow_path_m * 1.40 + 1.70, 2.4) if sea_amp > 0.0 else 0.0),
		Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO,
	]
	if _sea_water_mat:
		_sea_water_mat.set_shader_parameter(&"wind_velocity", ambient_breeze)
		_sea_water_mat.set_shader_parameter(&"wind_path_m", _wind_drift_m)
		_sea_water_mat.set_shader_parameter(&"flow_speed", 0.0)
		_sea_water_mat.set_shader_parameter(&"flow_path_m", 0.0)
		_sea_water_mat.set_shader_parameter(&"ripple_sources", sea_ripples)

	var canal_amp := clampf(flow_abs * 0.35, 0.0, 0.50)
	var canal_ripples: Array[Vector4] = [
		Vector4(0.0, 27.0, canal_amp, fmod(_flow_path_m * 1.10, 2.0) if canal_amp > 0.0 else 0.0),
		Vector4(0.0, 54.0, canal_amp, fmod(_flow_path_m * 1.10 + 0.90, 2.0) if canal_amp > 0.0 else 0.0),
		Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO,
	]
	if _canal_water_mat:
		_canal_water_mat.set_shader_parameter(&"wind_velocity", ambient_breeze * 0.35)
		_canal_water_mat.set_shader_parameter(&"wind_path_m", _wind_drift_m)
		_canal_water_mat.set_shader_parameter(&"flow_speed", canal_flow_m_s)
		_canal_water_mat.set_shader_parameter(&"flow_path_m", _flow_path_m)
		_canal_water_mat.set_shader_parameter(&"ripple_sources", canal_ripples)

	if _waterfall_mat:
		_waterfall_mat.set_shader_parameter(&"flow_speed", canal_flow_m_s)
		_waterfall_mat.set_shader_parameter(&"flow_path_m", _flow_path_m)


func _cache_all_meshes() -> void:
	_clay_cache.clear()
	for m: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		var surfaces: Array = []
		if m.mesh:
			for i in m.mesh.get_surface_count():
				surfaces.append(m.get_surface_override_material(i))
		var is_water := is_instance_valid(_water_root) and (_water_root == m or _water_root.is_ancestor_of(m))
		var is_foliage := m.name.begins_with("Foliage")
		_clay_cache.append({
			"node": m,
			"is_multimesh": false,
			"override": m.material_override,
			"surfaces": surfaces,
			"is_water": is_water,
			"is_foliage": is_foliage,
		})
	for mm: MultiMeshInstance3D in find_children("*", "MultiMeshInstance3D", true, false):
		_clay_cache.append({
			"node": mm,
			"is_multimesh": true,
			"override": mm.material_override,
			"surfaces": [],
			"is_water": false,
			"is_foliage": mm.name.begins_with("Foliage"),
		})


func set_clay_mode(enabled: bool) -> void:
	if _clay_cache.is_empty():
		_cache_all_meshes()
	_clay_active = enabled
	for entry in _clay_cache:
		var node_obj := entry["node"] as GeometryInstance3D
		if not is_instance_valid(node_obj):
			continue
		if _clay_active:
			if entry["is_foliage"]:
				node_obj.material_override = FOLIAGE_CLAY_MAT
			elif entry["is_water"]:
				node_obj.material_override = _clay_water
			else:
				node_obj.material_override = _clay_solid
		else:
			node_obj.material_override = entry["override"]
			if not entry["is_multimesh"]:
				var m := node_obj as MeshInstance3D
				var surfaces: Array = entry["surfaces"]
				for i in surfaces.size():
					m.set_surface_override_material(i, surfaces[i])

	if is_instance_valid(_world_env) and _world_env.environment:
		var env := _world_env.environment
		if env.sky:
			env.sky.sky_material = _clay_sky if _clay_active else SKY_TWILIGHT
		env.ssr_enabled = not _clay_active
		env.fog_enabled = not _clay_active
		if _clay_active:
			env.ambient_light_color = Color(0.32, 0.40, 0.56)
			env.ambient_light_energy = 0.68
		else:
			env.fog_light_color = Color(0.052, 0.072, 0.118)
			env.fog_density = 0.0015
			env.fog_aerial_perspective = 0.32
			env.fog_sky_affect = 0.04
			env.fog_height = 1.8
			env.fog_height_density = 0.055
			env.ambient_light_color = Color(0.18, 0.25, 0.40)
			env.ambient_light_energy = 0.46

	if is_instance_valid(_sun_key):
		_sun_key.light_energy = 1.65 if _clay_active else 1.18
		_sun_key.light_specular = 0.25 if _clay_active else 0.0
	if is_instance_valid(_sky_fill):
		_sky_fill.light_energy = 0.62 if _clay_active else 0.48

	for l in _lantern_lights:
		if is_instance_valid(l):
			l.visible = not _clay_active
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
		KEY_6, KEY_KP_6:
			set_camera_preset(6)
		KEY_C:
			set_clay_mode(not _clay_active)
		KEY_V:
			set_camera_preset(0)
			if is_instance_valid(_player) and _player.has_method(&"toggle_tactical_view"):
				_player.toggle_tactical_view()
			_update_hud_text()
		KEY_H:
			_hud_visible = not _hud_visible
			if is_instance_valid(_hud_panel):
				_hud_panel.visible = _hud_visible


func _process(delta: float) -> void:
	_smoothed_ms = lerpf(_smoothed_ms, delta * 1000.0, 1.0 - exp(-delta * 6.0))
	_wind_drift_m += ambient_breeze.length() * delta
	_flow_path_m += canal_flow_m_s * delta
	_flame_phase += delta
	if not _clay_active:
		for i in _lantern_lights.size():
			var l := _lantern_lights[i]
			if is_instance_valid(l):
				l.light_energy = _lantern_base_energies[i] + 0.22 * sin(_flame_phase * 5.2 + float(i) * 1.37)
	sync_world_physical_drivers()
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


func _collect_preset_cameras() -> void:
	_preset_cameras.clear()
	if not is_instance_valid(_cameras_root):
		return
	for i in range(1, 7):
		for child in _cameras_root.get_children():
			if child is Camera3D and child.name.begins_with("Cam%d" % i):
				_preset_cameras[i] = child
				break


func _update_hud_text() -> void:
	if not is_instance_valid(_hud_label):
		return
	var fps := Engine.get_frames_per_second()
	var prims := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	var cam_str: String = PRESET_NAMES.get(_active_preset, "Free")
	var rig_mode := "52.5° Tactical" if (is_instance_valid(_player) and _player.get(&"tactical_mode")) else "360° Free"
	var clay_str := "PURE_CLAY" if _clay_active else "STYLED"
	_hud_label.text = (
		"FPS: %d (%.2f ms) | Prims: %d\n"
		+ "Cam: %s (%s) | Render: %s\n"
		+ "[WASD+Space] Move/Jump  [V] 52.5° Tactical  [0..6] Presets  [C] Clay  [H] Hide"
	) % [fps, _smoothed_ms, prims, cam_str, rig_mode, clay_str]
