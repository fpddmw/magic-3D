class_name CanalPhaseFieldAtom
extends Node3D
## A13 + B03 standalone continuous water/ice canal field asset.
## Zero cross-atom orchestration, zero hardcoded world coordinates, zero runtime PDE coupling.

const CANAL_MATERIAL := preload("res://art_kit/B_media/ice/ice_canal_field.tres")
const MASS_W := 32
const MASS_H := 112
const STAR_W := 64
const STAR_H := 224
const WAVE_W := 32
const WAVE_H := 96

var world_id := "pool"
var field_origin := Vector2.ZERO
var field_size := Vector2(2.8, 11.0)
var waterline_y := 0.0
var last_ice_mg := -1

var surface: MeshInstance3D
var material: ShaderMaterial

var _mass_image: Image
var _mass_texture: ImageTexture
var _mass_bytes := PackedByteArray()
var _star_image: Image
var _star_texture: ImageTexture
var _star_bytes := PackedByteArray()
var _clean_star := PackedByteArray()
var _wave_image: Image
var _wave_texture: ImageTexture
var _wave_bytes := PackedByteArray()
var _clean_wave := PackedByteArray()
var _wave_eta := PackedFloat32Array()
var _wave_h_ice := PackedFloat32Array()
var _wave_h_wat := PackedFloat32Array()
var _ripples: Array[Dictionary] = []
var _wave_active := false
var _last_signature := 0
var _previous_broken: Array = []

var _smoothed_wind_xz := Vector2.ZERO
var _last_wind_dir := Vector2(1.0, 0.0)
var _wind_phase_uv1 := Vector2.ZERO
var _wind_phase_uv2 := Vector2.ZERO
var _flow_vector_xz := Vector2.ZERO
var _flow_phase_uv := Vector2.ZERO


func configure_pool(id: String, origin_xz: Vector2, size_xz: Vector2, surface_y := 0.0) -> void:
	world_id = id
	field_origin = origin_xz
	field_size = Vector2(maxf(0.2, size_xz.x), maxf(0.2, size_xz.y))
	waterline_y = surface_y
	_ensure_surface()
	if surface.mesh is PlaneMesh:
		var pm := surface.mesh as PlaneMesh
		pm.size = field_size
		pm.subdivide_width = clampi(int(roundi(field_size.x * 12.0)), 16, 48)
		pm.subdivide_depth = clampi(int(roundi(field_size.y * 12.0)), 16, 132)
	var center := field_origin + field_size * 0.5
	var wp := Vector3(center.x, waterline_y + 0.002, center.y)
	if surface.is_inside_tree():
		surface.global_position = wp
	else:
		surface.position = wp
	material.set_shader_parameter("field_world_origin", field_origin)
	material.set_shader_parameter("field_world_size", field_size)


func _ensure_surface() -> void:
	if is_instance_valid(surface):
		return
	_mass_bytes.resize(MASS_W * MASS_H * 4)
	_mass_bytes.fill(0)
	_mass_image = Image.create_from_data(MASS_W, MASS_H, false, Image.FORMAT_RGBA8, _mass_bytes)
	_mass_texture = ImageTexture.create_from_image(_mass_image)

	_clean_star.resize(STAR_W * STAR_H * 2)
	for i in STAR_W * STAR_H:
		_clean_star[i * 2] = 255
		_clean_star[i * 2 + 1] = 0
	_star_bytes = _clean_star.duplicate()
	_star_image = Image.create_from_data(STAR_W, STAR_H, false, Image.FORMAT_RG8, _star_bytes)
	_star_texture = ImageTexture.create_from_image(_star_image)

	var wn := WAVE_W * WAVE_H
	_wave_eta.resize(wn)
	_wave_eta.fill(0.0)
	_wave_h_ice.resize(wn)
	_wave_h_ice.fill(0.0)
	_wave_h_wat.resize(wn)
	_wave_h_wat.fill(0.0)
	_clean_wave.resize(wn * 4)
	for i in wn:
		var o := i * 4
		_clean_wave[o] = 128
		_clean_wave[o + 1] = 128
		_clean_wave[o + 2] = 128
		_clean_wave[o + 3] = 0
	_wave_bytes = _clean_wave.duplicate()
	_wave_image = Image.create_from_data(WAVE_W, WAVE_H, false, Image.FORMAT_RGBA8, _wave_bytes)
	_wave_texture = ImageTexture.create_from_image(_wave_image)

	material = CANAL_MATERIAL.duplicate() as ShaderMaterial
	material.set_shader_parameter("mass_field_tex", _mass_texture)
	material.set_shader_parameter("star_fracture_tex", _star_texture)
	material.set_shader_parameter("wave_field_tex", _wave_texture)
	material.set_shader_parameter("field_world_origin", field_origin)
	material.set_shader_parameter("field_world_size", field_size)
	material.set_shader_parameter("texel_size", Vector2(1.0 / float(MASS_W), 1.0 / float(MASS_H)))

	var pm := PlaneMesh.new()
	pm.size = field_size
	pm.subdivide_width = clampi(int(roundi(field_size.x * 12.0)), 16, 48)
	pm.subdivide_depth = clampi(int(roundi(field_size.y * 12.0)), 16, 132)
	surface = MeshInstance3D.new()
	surface.name = "CanalSurface_%s" % world_id.validate_node_name()
	surface.mesh = pm
	surface.material_override = material
	surface.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(surface)


func set_mass_grid(ice: Array, water: Array, broken: Array, dry: Array, dims: Vector2i,
		surface_y := NAN, total_mass_mg := 1, ice_total_mg := 0, locus := Vector3.INF) -> void:
	_ensure_surface()
	var nx := maxi(1, dims.x)
	var nz := maxi(1, dims.y)
	var total_cells := nx * nz
	if ice.size() < total_cells or water.size() < total_cells:
		return
	if is_finite(surface_y):
		waterline_y = surface_y
	var sig := hash([ice, water, dry, broken, waterline_y])
	if sig == _last_signature:
		return
	_last_signature = sig

	if surface.is_inside_tree():
		surface.global_position.y = waterline_y + 0.002
	else:
		surface.position.y = waterline_y + 0.002
	surface.visible = total_mass_mg > 0

	if last_ice_mg > ice_total_mg and locus.is_finite() and _previous_broken == broken:
		set_melt_hole(Vector2(locus.x, locus.z), 1.65, 1.0)
		add_ripple(Vector2(locus.x, locus.z), 0.72, -0.065)
	elif last_ice_mg < ice_total_mg:
		set_melt_hole(Vector2(-999.0, -999.0), 0.0, 0.0)
	last_ice_mg = ice_total_mg

	for iz in MASS_H:
		var gz_f := ((float(iz) + 0.5) / float(MASS_H)) * float(nz) - 0.5
		var gz0 := clampi(int(floor(gz_f)), 0, nz - 1)
		var gz1 := mini(gz0 + 1, nz - 1)
		var tz := clampf(gz_f - float(gz0), 0.0, 1.0)
		for ix in MASS_W:
			var gx_f := ((float(ix) + 0.5) / float(MASS_W)) * float(nx) - 0.5
			var gx0 := clampi(int(floor(gx_f)), 0, nx - 1)
			var gx1 := mini(gx0 + 1, nx - 1)
			var tx := clampf(gx_f - float(gx0), 0.0, 1.0)
			var i00 := gz0 * nx + gx0
			var i10 := gz0 * nx + gx1
			var i01 := gz1 * nx + gx0
			var i11 := gz1 * nx + gx1
			var h_ice := lerpf(lerpf(float(ice[i00]), float(ice[i10]), tx), lerpf(float(ice[i01]), float(ice[i11]), tx), tz)
			var h_wat := lerpf(lerpf(float(water[i00]), float(water[i10]), tx), lerpf(float(water[i01]), float(water[i11]), tx), tz)
			var b_ok := broken.size() < total_cells or (int(broken[i00]) == 0 and int(broken[i10]) == 0 and int(broken[i01]) == 0 and int(broken[i11]) == 0)
			var d_ok := dry.size() < total_cells or (int(dry[i00]) == 0 or int(dry[i10]) == 0 or int(dry[i01]) == 0 or int(dry[i11]) == 0)
			var off := (iz * MASS_W + ix) * 4
			_mass_bytes[off] = clampi(roundi(sqrt(clampf(h_ice / 0.25, 0.0, 1.0)) * 255.0), 0, 255)
			_mass_bytes[off + 1] = clampi(roundi(sqrt(clampf(h_wat / 0.55, 0.0, 1.0)) * 255.0), 0, 255)
			_mass_bytes[off + 2] = 0
			_mass_bytes[off + 3] = 255 if (b_ok and d_ok) else 0
	_mass_image.set_data(MASS_W, MASS_H, false, Image.FORMAT_RGBA8, _mass_bytes)
	_mass_texture.update(_mass_image)

	_star_bytes = _clean_star.duplicate()
	if broken.size() >= total_cells:
		for iz in nz:
			for ix in nx:
				var c_idx := iz * nx + ix
				if int(broken[c_idx]) == 0:
					continue
				var sx0 := clampi(floori(float(ix) / float(nx) * float(STAR_W)), 0, STAR_W - 1)
				var sx1 := clampi(ceili(float(ix + 1) / float(nx) * float(STAR_W)) - 1, sx0, STAR_W - 1)
				var sz0 := clampi(floori(float(iz) / float(nz) * float(STAR_H)), 0, STAR_H - 1)
				var sz1 := clampi(ceili(float(iz + 1) / float(nz) * float(STAR_H)) - 1, sz0, STAR_H - 1)
				for sz in range(sz0, sz1 + 1):
					for sx in range(sx0, sx1 + 1):
						var s_off := (sz * STAR_W + sx) * 2
						_star_bytes[s_off] = 0
						_star_bytes[s_off + 1] = 180
	_star_image.set_data(STAR_W, STAR_H, false, Image.FORMAT_RG8, _star_bytes)
	_star_texture.update(_star_image)
	_previous_broken = broken.duplicate()

	for iz in WAVE_H:
		var gz := clampi(int(floor((float(iz) + 0.5) / float(WAVE_H) * float(nz))), 0, nz - 1)
		for ix in WAVE_W:
			var gx := clampi(int(floor((float(ix) + 0.5) / float(WAVE_W) * float(nx))), 0, nx - 1)
			var w_idx := iz * WAVE_W + ix
			var src_i := gz * nx + gx
			_wave_h_ice[w_idx] = float(ice[src_i])
			_wave_h_wat[w_idx] = float(water[src_i])


## Clean inspection preset for AtomicStudio (orthogonal parameters: ice, water, melt hole, porosity).
func set_uniform_preview(ice_m: float, water_m: float, melt_locus_xz := Vector2(-999.0, -999.0),
		melt_radius_m := 0.0, porosity_air := 0.0) -> void:
	_ensure_surface()
	var n := MASS_W * MASS_H
	var ice_arr: Array[float] = []
	var wat_arr: Array[float] = []
	ice_arr.resize(n)
	wat_arr.resize(n)
	var dx := field_size.x / float(MASS_W)
	var dz := field_size.y / float(MASS_H)
	for iz in MASS_H:
		var wz := field_origin.y + (float(iz) + 0.5) * dz
		for ix in MASS_W:
			var wx := field_origin.x + (float(ix) + 0.5) * dx
			var idx := iz * MASS_W + ix
			var local_ice := ice_m
			if melt_radius_m > 0.05:
				var d := Vector2(wx - melt_locus_xz.x, wz - melt_locus_xz.y).length()
				if d < melt_radius_m:
					local_ice *= smoothstep(melt_radius_m * 0.42, melt_radius_m, d)
			ice_arr[idx] = local_ice
			wat_arr[idx] = water_m
	_last_signature = 0
	set_mass_grid(ice_arr, wat_arr, [], [], Vector2i(MASS_W, MASS_H), waterline_y, 1, 1, Vector3.INF)
	set_melt_hole(melt_locus_xz, melt_radius_m, 1.0 if melt_radius_m > 0.05 else 0.0)
	material.set_shader_parameter("porosity_air", clampf(porosity_air, 0.0, 1.0))


func set_melt_hole(locus_xz: Vector2, radius_m: float, glaze_weight: float) -> void:
	_ensure_surface()
	material.set_shader_parameter("melt_locus_xz", locus_xz)
	material.set_shader_parameter("melt_radius_m", maxf(0.0, radius_m))
	material.set_shader_parameter("melt_glaze_weight", clampf(glaze_weight, 0.0, 1.0))


func set_load_stress(world_xz: Vector2, ratio: float) -> void:
	_ensure_surface()
	material.set_shader_parameter("load_stress_uv_x", world_xz.x)
	material.set_shader_parameter("load_stress_uv_y", world_xz.y)
	material.set_shader_parameter("load_stress_amount", clampf(ratio, 0.0, 1.0))


func set_flow_velocity(flow_xz: Vector2) -> void:
	_flow_vector_xz = flow_xz


func add_ripple(world_xz: Vector2, radius_m: float, strength_m: float) -> void:
	if is_zero_approx(strength_m):
		return
	if _ripples.size() >= 32:
		_ripples.pop_front()
	_ripples.append({"origin": world_xz, "radius": clampf(radius_m, 0.14, 1.6), "strength": strength_m, "age": 0.0})


func contains_xz(pt_xz: Vector2) -> bool:
	return pt_xz.x >= field_origin.x and pt_xz.x <= field_origin.x + field_size.x \
		and pt_xz.y >= field_origin.y and pt_xz.y <= field_origin.y + field_size.y


func advance(dt: float, raw_wind := Vector3.ZERO) -> void:
	if dt <= 0.0 or not is_instance_valid(material):
		return
	var wind_target := Vector2(raw_wind.x, raw_wind.z)
	if wind_target.length_squared() > 0.001:
		_smoothed_wind_xz = _smoothed_wind_xz.lerp(wind_target, clampf(dt * 8.0, 0.0, 1.0))
	else:
		_smoothed_wind_xz = _smoothed_wind_xz.lerp(Vector2.ZERO, clampf(dt * 6.0, 0.0, 1.0))
		if _smoothed_wind_xz.length() < 0.01:
			_smoothed_wind_xz = Vector2.ZERO
	var wind_spd := _smoothed_wind_xz.length()
	if wind_spd > 0.001:
		_last_wind_dir = _smoothed_wind_xz / wind_spd
		_wind_phase_uv1 += Vector2(wind_spd * 0.24 * dt, wind_spd * 0.03 * dt)
		_wind_phase_uv2 += Vector2(wind_spd * 0.36 * dt, -wind_spd * 0.04 * dt)
	var flow_spd := _flow_vector_xz.length()
	if flow_spd > 0.001:
		_flow_phase_uv += _flow_vector_xz * (0.28 * dt)
	material.set_shader_parameter("wind_dir_xz", _last_wind_dir)
	material.set_shader_parameter("wind_speed_mps", wind_spd)
	material.set_shader_parameter("wind_phase_uv1", _wind_phase_uv1)
	material.set_shader_parameter("wind_phase_uv2", _wind_phase_uv2)
	material.set_shader_parameter("flow_speed_mps", flow_spd)
	material.set_shader_parameter("flow_phase_uv", _flow_phase_uv)

	if _ripples.is_empty():
		if _wave_active:
			_wave_bytes = _clean_wave.duplicate()
			_wave_image.set_data(WAVE_W, WAVE_H, false, Image.FORMAT_RGBA8, _wave_bytes)
			_wave_texture.update(_wave_image)
		_wave_active = false
		return

	_wave_active = true
	for impulse: Dictionary in _ripples:
		impulse.age = float(impulse.age) + dt
	var spacing := field_size / Vector2(WAVE_W, WAVE_H)
	for z in WAVE_H:
		for x in WAVE_W:
			var i := z * WAVE_W + x
			_wave_eta[i] = 0.0
			if _wave_h_ice[i] >= 0.025 or _wave_h_wat[i] <= 0.0025:
				continue
			var point := field_origin + (Vector2(x, z) + Vector2.ONE * 0.5) * spacing
			var c_wave := sqrt(9.81 * maxf(0.02, _wave_h_wat[i]))
			for impulse: Dictionary in _ripples:
				var offset := (point.distance_to(impulse.origin as Vector2) - float(impulse.age) * c_wave) / float(impulse.radius)
				if absf(offset) < 1.0:
					_wave_eta[i] += float(impulse.strength) * exp(-2.2 * float(impulse.age)) * cos(offset * PI * 0.5)
	_ripples = _ripples.filter(func(impulse: Dictionary): return absf(float(impulse.strength)) * exp(-2.2 * float(impulse.age)) >= 0.00025)

	var dx := field_size.x / float(WAVE_W)
	var dz := field_size.y / float(WAVE_H)
	for iz in WAVE_H:
		var zm := maxi(0, iz - 1)
		var zp := mini(WAVE_H - 1, iz + 1)
		for ix in WAVE_W:
			var xm := maxi(0, ix - 1)
			var xp := mini(WAVE_W - 1, ix + 1)
			var idx := iz * WAVE_W + ix
			var sx := (_wave_eta[iz * WAVE_W + xp] - _wave_eta[iz * WAVE_W + xm]) / (2.0 * dx)
			var sz := (_wave_eta[zp * WAVE_W + ix] - _wave_eta[zm * WAVE_W + ix]) / (2.0 * dz)
			var off := idx * 4
			_wave_bytes[off] = clampi(roundi(128.0 + sx * 160.0), 0, 255)
			_wave_bytes[off + 1] = clampi(roundi(128.0 + sz * 160.0), 0, 255)
			_wave_bytes[off + 2] = clampi(roundi(128.0 + _wave_eta[idx] * 900.0), 0, 255)
			_wave_bytes[off + 3] = clampi(roundi(clampf(absf(_wave_eta[idx]) * 4.0, 0.0, 1.0) * 255.0), 0, 255)
	_wave_image.set_data(WAVE_W, WAVE_H, false, Image.FORMAT_RGBA8, _wave_bytes)
	_wave_texture.update(_wave_image)


func clear_surface() -> void:
	_ripples.clear()
	_wave_active = false
	_flow_vector_xz = Vector2.ZERO
	set_melt_hole(Vector2(-999.0, -999.0), 0.0, 0.0)
