extends Node3D
## Deterministic GPU MultiMesh wind-grass & dune-plume scatterer (Batch 7).
## 100% decoupled from terrain .glb; shares the exact closed-form `eval_basin_terrain(x, z)` surface.

const MEADOW_GRASS_GLB := preload("res://art_kit/architecture/shoreline/kit_flora/flora_meadow_grass_clump.glb")
const DUNE_PLUME_GLB := preload("res://art_kit/architecture/shoreline/kit_flora/flora_dune_plume_tuft.glb")
const FOLIAGE_CANOPY_BASE := preload("res://art_kit/architecture/shoreline/materials/foliage_canopy.tres")

@export var meadow_target_count := 8800
@export var plume_target_count := 2400

var grass_mat: ShaderMaterial
var _meadow_mm: MultiMeshInstance3D
var _plume_mm: MultiMeshInstance3D


func _ready() -> void:
	grass_mat = FOLIAGE_CANOPY_BASE.duplicate() as ShaderMaterial
	grass_mat.set_shader_parameter(&"use_instance_tint", true)
	grass_mat.set_shader_parameter(&"backlight_tint", Vector3(0.36, 0.42, 0.22))

	_meadow_mm = _build_multimesh_layer(
		&"FoliageMeadowGrassMM",
		_extract_mesh(MEADOW_GRASS_GLB),
		_scatter_meadow_instances()
	)
	_plume_mm = _build_multimesh_layer(
		&"FoliageCoastalPlumeMM",
		_extract_mesh(DUNE_PLUME_GLB),
		_scatter_plume_instances()
	)


func set_wind(wind_vel: Vector3, wind_phase: float) -> void:
	if grass_mat:
		grass_mat.set_shader_parameter(&"wind_velocity", wind_vel)
		grass_mat.set_shader_parameter(&"wind_phase", wind_phase)


func get_active_material() -> ShaderMaterial:
	return grass_mat


func _extract_mesh(scene_res: PackedScene) -> Mesh:
	var inst := scene_res.instantiate()
	var meshes := inst.find_children("*", "MeshInstance3D", true, false)
	var mesh_res: Mesh = null
	if not meshes.is_empty():
		mesh_res = (meshes[0] as MeshInstance3D).mesh
	inst.free()
	return mesh_res


func _build_multimesh_layer(node_name: StringName, mesh_res: Mesh, entries: Array[Dictionary]) -> MultiMeshInstance3D:
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh_res
	mm.instance_count = entries.size()
	for i in entries.size():
		mm.set_instance_transform(i, entries[i]["xform"])
		mm.set_instance_custom_data(i, entries[i]["tint"])
	mmi.multimesh = mm
	mmi.material_override = grass_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = 215.0
	mmi.visibility_range_end_margin = 24.0
	mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	add_child(mmi)
	return mmi


static func _hash01(idx: int, salt: int) -> float:
	var z: int = (idx * 747796405 + salt * 2891336453 + 1234567) & 0x7FFFFFFF
	z = ((z >> 16) ^ z) * 0x45d9f3b
	z = ((z >> 16) ^ z) * 0x45d9f3b
	z = (z >> 16) ^ z
	return float(z & 0xFFFF) / 65535.0


static func _rect_mask(x: float, z: float, x0: float, x1: float, z0: float, z1: float, feather: float) -> float:
	var dx := maxf(maxf(x0 - x, 0.0), x - x1)
	var dz := maxf(maxf(z0 - z, 0.0), z - z1)
	var dist := sqrt(dx * dx + dz * dz)
	return 1.0 - smoothstep(0.0, feather, dist)


static func eval_shoreline_z(x: float) -> float:
	var ax := absf(x)
	var t_bay := minf(ax / 125.0, 1.15)
	return 3.2 - 25.0 * pow(t_bay, 1.55) + 3.2 * sin(0.055 * x) + 1.7 * cos(0.11 * x + 0.7)


static func eval_basin_terrain(x: float, z: float) -> float:
	var ax := absf(x)
	var z_shore := eval_shoreline_z(x)
	var d_in := z - z_shore
	var y_base := 0.0

	if d_in < 0.0:
		var y_sea := maxf(-2.45, -0.32 + 0.052 * d_in)
		var deep_blend := smoothstep(-32.0, -52.0, z)
		y_sea = lerpf(y_sea, -2.45, deep_blend)
		var chan_mask := (1.0 - smoothstep(12.0, 28.0, ax)) * (1.0 - smoothstep(-16.0, -6.0, z))
		y_base = lerpf(y_sea, minf(y_sea, -1.65), chan_mask)
	else:
		var y_beach := -0.32 + 0.092 * minf(d_in, 16.0)
		var dune_env := smoothstep(2.0, 10.0, d_in) * (1.0 - smoothstep(18.0, 34.0, d_in))
		y_beach += 0.32 * sin(0.14 * x + 0.22 * z) * dune_env

		var t_hill := maxf(0.0, d_in - 14.0)
		var lat := smoothstep(8.0, 48.0, ax)
		var y_meadow := (0.065 * t_hill + 2.8 * smoothstep(12.0, 44.0, d_in)) * (0.28 + 0.72 * lat)
		y_meadow += lat * (
			2.10 * sin(0.038 * x + 0.031 * z + 0.4)
			+ 1.35 * cos(0.067 * x - 0.046 * z + 1.1)
			+ 0.65 * sin(0.125 * x + 0.095 * z)
		)
		y_base = y_beach + y_meadow * smoothstep(10.0, 24.0, d_in)

	var bar_w := 0.78 * exp(-(((x + 38.0) / 15.5) ** 2 + ((z + 14.5) / 5.2) ** 2))
	var bar_e := 0.66 * exp(-(((x - 44.0) / 14.0) ** 2 + ((z + 12.0) / 4.8) ** 2))
	y_base += bar_w + bar_e

	var rim_x := smoothstep(92.0, 138.0, ax)
	var rim_z := smoothstep(80.0, 155.0, z)
	y_base += 6.5 * pow(rim_x, 1.5) + 5.5 * pow(rim_z, 1.4)

	var m_spine := _rect_mask(x, z, -6.80, 6.80, -1.2, 79.5, 1.8)
	var m_quay := _rect_mask(x, z, -6.75, 6.75, -0.5, 8.8, 1.2)
	var m_trav_beach := _rect_mask(ax, z, 6.8, 13.5, 1.8, 8.5, 2.5) * (1.0 - m_quay)
	var m_wing_mid := _rect_mask(x, z, -5.80, 5.80, 25.5, 28.5, 1.5)
	var m_wing_up := _rect_mask(x, z, -5.80, 5.80, 52.5, 55.5, 1.5)
	var m_trench := maxf(maxf(m_spine, m_quay), maxf(m_wing_mid, m_wing_up))

	var m_cloister := _rect_mask(ax, z, 6.8, 13.4, 12.0, 34.2, 1.6)
	var m_portal := _rect_mask(ax, z, 13.0, 16.5, 17.5, 24.5, 2.2)
	var m_under_upper := _rect_mask(ax, z, 8.2, 12.2, 33.2, 51.8, 0.9)
	var m_terrace_dock := _rect_mask(ax, z, 12.65, 17.5, 34.0, 51.5, 2.4) * (1.0 - m_under_upper)

	var y := y_base
	y = lerpf(y, 0.06, m_trav_beach)
	y = lerpf(y, -0.46, m_trench)
	y = lerpf(y, -0.28, m_cloister)
	y = lerpf(y, 0.02, m_portal)
	y = lerpf(y, minf(y, 1.85), m_under_upper)
	y = lerpf(y, 3.56, m_terrace_dock)
	return y


static func eval_basin_normal(x: float, z: float, eps: float = 0.40) -> Vector3:
	var hx := (eval_basin_terrain(x + eps, z) - eval_basin_terrain(x - eps, z)) / (2.0 * eps)
	var hz := (eval_basin_terrain(x, z + eps) - eval_basin_terrain(x, z - eps)) / (2.0 * eps)
	return Vector3(-hx, 1.0, -hz).normalized()


static func _is_inside_architecture_exclusion(x: float, z: float) -> bool:
	var ax := absf(x)
	if ax <= 7.25 and z >= -1.5 and z <= 81.0:
		return true
	if ax <= 6.85 and z >= -0.8 and z <= 10.2:
		return true
	if ax >= 5.6 and ax <= 9.0 and z >= 2.8 and z <= 6.8:
		return true
	if ax >= 6.8 and ax <= 13.5 and z >= 12.0 and z <= 39.5:
		return true
	if ax >= 8.0 and ax <= 13.1 and z >= 33.0 and z <= 52.0:
		return true
	return false


static func _make_tuft_transform(x: float, y: float, z: float, n_w: Vector3, yaw: float, scl: float) -> Transform3D:
	var up_dir := Vector3.UP.lerp(n_w, 0.45).normalized()
	var fwd_ref := Vector3(cos(yaw), 0.0, sin(yaw))
	var right_dir := up_dir.cross(fwd_ref).normalized()
	if right_dir.length_squared() < 0.001:
		right_dir = Vector3.RIGHT
	var fwd_dir := right_dir.cross(up_dir).normalized()
	var b := Basis(right_dir * scl, up_dir * scl, fwd_dir * scl)
	return Transform3D(b, Vector3(x, y - 0.03, z))


func _scatter_meadow_instances() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var near_quota := int(round(meadow_target_count * 0.65))
	var max_attempts := meadow_target_count * 12
	for attempt in max_attempts:
		if out.size() >= meadow_target_count:
			break
		var rx := _hash01(attempt, 11)
		var rz := _hash01(attempt, 29)
		var in_near := out.size() < near_quota
		var x := lerpf(-72.0, 72.0, rx) if in_near else lerpf(-118.0, 118.0, rx)
		var z := lerpf(3.0, 88.0, rz) if in_near else lerpf(4.0, 136.0, rz)
		if _is_inside_architecture_exclusion(x, z):
			continue
		var y := eval_basin_terrain(x, z)
		if y <= 0.38:
			continue
		var n_w := eval_basin_normal(x, z)
		if n_w.y <= 0.74:
			continue
		# Wild patchy meadow density wave
		var patch := 0.5 + 0.5 * sin(x * 0.095 + cos(z * 0.082) * 1.45)
		if patch < 0.22 and _hash01(attempt, 47) > 0.30:
			continue

		var yaw := _hash01(attempt, 63) * TAU
		var scl := lerpf(0.90, 1.45, _hash01(attempt, 81))
		var warm_mix := clampf((y - 1.0) * 0.08 + 0.38 * patch, 0.0, 1.0)
		var cool_sage := Color(0.92, 1.04, 0.90, 0.80)
		var warm_olive := Color(1.18, 1.08, 0.84, 0.80)
		var tint := cool_sage.lerp(warm_olive, warm_mix)
		out.append({
			"xform": _make_tuft_transform(x, y, z, n_w, yaw, scl),
			"tint": tint,
		})
	return out


func _scatter_plume_instances() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var max_attempts := plume_target_count * 16
	for attempt in max_attempts:
		if out.size() >= plume_target_count:
			break
		var bucket := attempt % 5
		var x := 0.0
		var z := 0.0
		if bucket < 2:
			# Back-beach sandy dunes & threshold shore flanks
			x = lerpf(-105.0, 105.0, _hash01(attempt, 101))
			var z_shore := eval_shoreline_z(x)
			z = z_shore + lerpf(0.6, 14.5, _hash01(attempt, 113))
		elif bucket == 2:
			# Travertine pool shore flanks visible right from threshold Cam 1 & Cam 5
			var s_x := -1.0 if (attempt % 2 == 0) else 1.0
			x = s_x * lerpf(7.2, 18.0, _hash01(attempt, 127))
			z = lerpf(2.0, 15.0, _hash01(attempt, 137))
		elif bucket == 3:
			# Open upper bronze canal meadow banks (z = 35..76)
			var s_x := -1.0 if (attempt % 2 == 0) else 1.0
			x = s_x * lerpf(7.1, 22.0, _hash01(attempt, 141))
			z = lerpf(35.0, 76.0, _hash01(attempt, 149))
		else:
			# Windy meadow bluff ridges (z = 22..82)
			x = lerpf(-76.0, 76.0, _hash01(attempt, 157))
			z = lerpf(22.0, 82.0, _hash01(attempt, 163))
		if _is_inside_architecture_exclusion(x, z):
			continue
		var y := eval_basin_terrain(x, z)
		if y <= 0.05 or (bucket < 2 and y > 2.60):
			continue
		var n_w := eval_basin_normal(x, z)
		if n_w.y <= 0.72:
			continue
		var cluster := 0.5 + 0.5 * sin(x * 0.14 - z * 0.11)
		if cluster < 0.24 and _hash01(attempt, 173) > 0.28:
			continue

		var yaw := _hash01(attempt, 191) * TAU
		var scl := lerpf(0.88, 1.38, _hash01(attempt, 211))
		var reed_warm := Color(1.16, 1.06, 0.90, 0.78)
		var dune_cool := Color(0.94, 1.02, 0.96, 0.78)
		var tint := dune_cool.lerp(reed_warm, clampf(cluster, 0.0, 1.0))
		out.append({
			"xform": _make_tuft_transform(x, y, z, n_w, yaw, scl),
			"tint": tint,
		})
	return out
