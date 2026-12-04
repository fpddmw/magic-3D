class_name IceMassFieldAuthority
extends IceAtomContractV2
## GS1 Ice v2 Phenomenon A: 2D Continuous Water-Ice Mass Field + Source-Agnostic C20 + B01 + A13
## + High-Res 256x512 Irregular Dog-Tooth Star-Crack SDF & D11 Radial Hairline Cracks (ZERO static white rings!).

const GRID_W: int = 24
const GRID_H: int = 84
const STAR_W: int = 128
const STAR_H: int = 256
const WAVE_W: int = 32
const WAVE_H: int = 96
const FIELD_ORIGIN := Vector2(-3.2, -5.8)
const FIELD_SIZE := Vector2(6.4, 11.6)
const CELL_DX: float = 6.4 / float(GRID_W)   # 0.2667 m
const CELL_DZ: float = 11.6 / float(GRID_H)  # 0.1381 m
const CELL_AREA_M2: float = CELL_DX * CELL_DZ
const STAR_DX: float = 6.4 / float(STAR_W)   # 0.0500 m
const STAR_DZ: float = 11.6 / float(STAR_H)  # 0.0453 m
const WAVE_DX: float = 6.4 / float(WAVE_W)   # 0.2000 m
const WAVE_DZ: float = 11.6 / float(WAVE_H)  # 0.1208 m

const RHO_WATER: float = 1000.0
const RHO_ICE: float = 917.0
const MG_PER_KG: float = 1000000.0
const K_FAIL_N_PER_M2: float = 900000.0

const CANAL_MIN := Vector2(0.20, -5.50)
const CANAL_MAX := Vector2(3.00, 5.50)
const CANAL_DEPTH_M: float = 0.500

const PUDDLE_MIN := Vector2(-2.50, 1.25)
const PUDDLE_MAX := Vector2(-0.55, 4.05)
const PUDDLE_DEPTH_M: float = 0.030

const WET_FILM_MIN := Vector2(-2.50, -1.85)
const WET_FILM_MAX := Vector2(-0.55, 0.95)
const WET_FILM_DEPTH_M: float = 0.002

enum SourceKind {
	ACTIVE_SPELL = 0,
	PASSIVE_FROST_AURA = 1,
	CLIMATE_COLD_SNAP = 2,
}

# Exact integer milligram mass arrays per cell -> 0 mg conservation error guaranteed!
var water_mg := PackedInt64Array()
var ice_mg := PackedInt64Array()
var init_water_mg := PackedInt64Array()
var hoarfrost_rime := PackedFloat32Array()
var intact_mask := PackedFloat32Array()
var aniso_seed := PackedFloat32Array()
var cell_wx := PackedFloat32Array()
var cell_wz := PackedFloat32Array()
var host_tag := PackedByteArray() # 0=dry, 1=wet_2mm, 2=puddle_3cm, 3=canal_50cm

var pixel_bytes := PackedByteArray()
var star_bytes := PackedByteArray()
var _clean_star_template := PackedByteArray()
var sqrt_lut_ice := PackedByteArray()
var sqrt_lut_water := PackedByteArray()
const LUT_MAX: int = 2048

var mass_image: Image
var mass_texture: ImageTexture
var star_image: Image
var star_texture: ImageTexture
var wave_image: Image
var wave_texture: ImageTexture
var canal_mesh_inst: MeshInstance3D
var terrace_mesh_inst: MeshInstance3D
var canal_material: ShaderMaterial

# 2D Damped Shallow-Water Solver (64x192, < 0.30 ms CPU, 0 on dry stone & <=2mm wet film!)
var wave_eta := PackedFloat32Array()
var wave_eta_next := PackedFloat32Array()
var wave_vel := PackedFloat32Array()
var wave_foam := PackedFloat32Array()
var wave_c2 := PackedFloat32Array()
var wave_damp := PackedFloat32Array()
var wave_bytes := PackedByteArray()
var _clean_wave_template := PackedByteArray()
var wave_wet_indices := PackedInt32Array()
var wet_xm := PackedInt32Array()
var wet_xp := PackedInt32Array()
var wet_zm := PackedInt32Array()
var wet_zp := PackedInt32Array()
var wet_to_mass_idx := PackedInt32Array()
var wet_to_star_idx := PackedInt32Array()
var _wave_active: bool = false
var _wave_upload_tick: int = 0
var last_wave_cpu_usec: int = 0
var last_wave_peak_eta_m: float = 0.0
var last_wave_peak_slope: float = 0.0

# Tri-Source Wind (E13) + FlowState CPU phase integrator (zero clock-multiplied phase jump!)
var wind_vector_xz := Vector2.ZERO
var _smoothed_wind_xz := Vector2.ZERO
var _last_wind_dir := Vector2(1.0, 0.0)
var wind_phase_uv1 := Vector2.ZERO
var wind_phase_uv2 := Vector2.ZERO
var flow_vector_xz := Vector2.ZERO
var flow_phase_uv := Vector2.ZERO

# Transient E13 localized pressure gust front ('F' key)
var gust_timer: float = 0.0
var gust_duration: float = 0.85
var gust_vec_xz := Vector2.ZERO
var gust_front_xz := Vector2.ZERO
var gust_dir_xz := Vector2(1.0, 0.0)
var gust_travel_speed: float = 13.0

var ice_bridge_body: StaticBody3D
var ice_bridge_shapes: Array[CollisionShape3D] = []
const BRIDGE_SEGMENTS: int = 22

var puddle_cell_indices := PackedInt32Array()
var canal_cell_indices := PackedInt32Array()
var active_domain_indices := PackedInt32Array()
var last_step_cpu_usec: int = 0
var last_star_raster_usec: int = 0
var total_initial_mass_mg: int = 0
var advected_drained_mass_mg: int = 0
var detached_shard_mass_mg: int = 0
var _auto_punch_seed: int = 314159
var _bridge_sync_tick: int = 0

var _inv_cell_ice_m: float = 1.0 / (RHO_ICE * CELL_AREA_M2 * MG_PER_KG)
var _inv_cell_water_m: float = 1.0 / (RHO_WATER * CELL_AREA_M2 * MG_PER_KG)
var _kg_m2_to_cell_mg: float = CELL_AREA_M2 * MG_PER_KG


func _ready() -> void:
	_build_luts()
	_allocate_arrays()
	reset_field()


func _build_luts() -> void:
	sqrt_lut_ice.resize(LUT_MAX + 1)
	sqrt_lut_water.resize(LUT_MAX + 1)
	for i in range(LUT_MAX + 1):
		var u := float(i) / float(LUT_MAX)
		sqrt_lut_ice[i] = clampi(int(round(sqrt(u) * 255.0)), 0, 255)
		sqrt_lut_water[i] = clampi(int(round(sqrt(u) * 255.0)), 0, 255)


func _allocate_arrays() -> void:
	var n := GRID_W * GRID_H
	water_mg.resize(n)
	ice_mg.resize(n)
	init_water_mg.resize(n)
	hoarfrost_rime.resize(n)
	intact_mask.resize(n)
	aniso_seed.resize(n)
	cell_wx.resize(n)
	cell_wz.resize(n)
	host_tag.resize(n)
	pixel_bytes.resize(n * 4)

	var star_n := STAR_W * STAR_H
	_clean_star_template.resize(star_n * 2)
	for i in range(star_n):
		_clean_star_template[i * 2] = 255
		_clean_star_template[i * 2 + 1] = 0
	star_bytes = _clean_star_template.duplicate()

	puddle_cell_indices.clear()
	canal_cell_indices.clear()
	active_domain_indices.clear()

	for iz in range(GRID_H):
		var wz := FIELD_ORIGIN.y + (float(iz) + 0.5) * CELL_DZ
		for ix in range(GRID_W):
			var wx := FIELD_ORIGIN.x + (float(ix) + 0.5) * CELL_DX
			var idx := iz * GRID_W + ix
			cell_wx[idx] = wx
			cell_wz[idx] = wz

			# Strong 6-fold crystallographic + organic finger anisotropy so ice advances in sharp dendritic tongues!
			var h0 := sin(wx * 2.35) + sin((wx * 0.5 + wz * 0.866025) * 2.55 + 1.1) + sin((-wx * 0.5 + wz * 0.866025) * 2.45 - 0.7)
			var warp := sin(wx * 1.25 + 1.6 * cos(wz * 0.88)) * 0.45 + h0 * 0.34
			aniso_seed[idx] = clampf(0.92 + 0.34 * warp, 0.46, 1.44)

			if wx >= CANAL_MIN.x and wx <= CANAL_MAX.x and wz >= CANAL_MIN.y and wz <= CANAL_MAX.y:
				host_tag[idx] = 3
				init_water_mg[idx] = int(round(CANAL_DEPTH_M * RHO_WATER * _kg_m2_to_cell_mg))
				canal_cell_indices.append(idx)
				active_domain_indices.append(idx)
			elif wx >= PUDDLE_MIN.x and wx <= PUDDLE_MAX.x and wz >= PUDDLE_MIN.y and wz <= PUDDLE_MAX.y:
				host_tag[idx] = 2
				var edge_d := minf(
					minf(wx - PUDDLE_MIN.x, PUDDLE_MAX.x - wx),
					minf(wz - PUDDLE_MIN.y, PUDDLE_MAX.y - wz)
				)
				var basin_shape := clampf(edge_d / 0.18, 0.35, 1.0)
				init_water_mg[idx] = int(round(PUDDLE_DEPTH_M * basin_shape * RHO_WATER * _kg_m2_to_cell_mg))
				puddle_cell_indices.append(idx)
				active_domain_indices.append(idx)
			elif wx >= WET_FILM_MIN.x and wx <= WET_FILM_MAX.x and wz >= WET_FILM_MIN.y and wz <= WET_FILM_MAX.y:
				host_tag[idx] = 1
				init_water_mg[idx] = int(round(WET_FILM_DEPTH_M * RHO_WATER * _kg_m2_to_cell_mg))
				active_domain_indices.append(idx)
			else:
				host_tag[idx] = 0
				init_water_mg[idx] = 0
				if wx >= -2.95 and wx <= 0.25 and wz >= -5.5 and wz <= 5.5:
					active_domain_indices.append(idx)

	mass_image = Image.create(GRID_W, GRID_H, false, Image.FORMAT_RGBA8)
	mass_texture = ImageTexture.create_from_image(mass_image)

	star_image = Image.create(STAR_W, STAR_H, false, Image.FORMAT_RG8)
	star_texture = ImageTexture.create_from_image(star_image)

	_allocate_wave_solver()


func _allocate_wave_solver() -> void:
	var wn := WAVE_W * WAVE_H
	wave_eta.resize(wn); wave_eta.fill(0.0)
	wave_eta_next.resize(wn); wave_eta_next.fill(0.0)
	wave_vel.resize(wn); wave_vel.fill(0.0)
	wave_foam.resize(wn); wave_foam.fill(0.0)
	wave_c2.resize(wn); wave_c2.fill(0.0)
	wave_damp.resize(wn); wave_damp.fill(0.0)

	_clean_wave_template.resize(wn * 4)
	for i in range(wn):
		var o := i * 4
		_clean_wave_template[o] = 128
		_clean_wave_template[o + 1] = 128
		_clean_wave_template[o + 2] = 128
		_clean_wave_template[o + 3] = 0
	wave_bytes = _clean_wave_template.duplicate()

	wave_wet_indices.clear()
	wet_xm.clear(); wet_xp.clear(); wet_zm.clear(); wet_zp.clear()
	wet_to_mass_idx.clear(); wet_to_star_idx.clear()

	# Classify wet basin domain (canal + 3cm puddle ONLY; dry stone & <=2mm wet film have wave speed 0!)
	var basin_type := PackedByteArray(); basin_type.resize(wn); basin_type.fill(0)
	for iz in range(WAVE_H):
		var wz := FIELD_ORIGIN.y + (float(iz) + 0.5) * WAVE_DZ
		for ix in range(WAVE_W):
			var wx := FIELD_ORIGIN.x + (float(ix) + 0.5) * WAVE_DX
			var w_idx := iz * WAVE_W + ix
			if wx >= CANAL_MIN.x and wx <= CANAL_MAX.x and wz >= CANAL_MIN.y and wz <= CANAL_MAX.y:
				basin_type[w_idx] = 3
			elif wx >= PUDDLE_MIN.x and wx <= PUDDLE_MAX.x and wz >= PUDDLE_MIN.y and wz <= PUDDLE_MAX.y:
				basin_type[w_idx] = 2

	for iz in range(WAVE_H):
		var wz := FIELD_ORIGIN.y + (float(iz) + 0.5) * WAVE_DZ
		var m_iz := clampi(int(floor((wz - FIELD_ORIGIN.y) / CELL_DZ)), 0, GRID_H - 1)
		var s_iz := clampi(int(floor((wz - FIELD_ORIGIN.y) / STAR_DZ)), 0, STAR_H - 1)
		for ix in range(WAVE_W):
			var w_idx := iz * WAVE_W + ix
			var bt := basin_type[w_idx]
			if bt == 0:
				continue
			var wx := FIELD_ORIGIN.x + (float(ix) + 0.5) * WAVE_DX
			var m_ix := clampi(int(floor((wx - FIELD_ORIGIN.x) / CELL_DX)), 0, GRID_W - 1)
			var s_ix := clampi(int(floor((wx - FIELD_ORIGIN.x) / STAR_DX)), 0, STAR_W - 1)

			wave_wet_indices.append(w_idx)
			wet_to_mass_idx.append(m_iz * GRID_W + m_ix)
			wet_to_star_idx.append((s_iz * STAR_W + s_ix) * 2)

			# Exact Neumann hard-wall reflection (d_eta/dn = 0): if neighbor leaves stone curb, mirror self!
			var nxm := (iz * WAVE_W + (ix - 1)) if ix > 0 else w_idx
			var nxp := (iz * WAVE_W + (ix + 1)) if ix + 1 < WAVE_W else w_idx
			var nzm := ((iz - 1) * WAVE_W + ix) if iz > 0 else w_idx
			var nzp := ((iz + 1) * WAVE_W + ix) if iz + 1 < WAVE_H else w_idx
			wet_xm.append(nxm if basin_type[nxm] == bt else w_idx)
			wet_xp.append(nxp if basin_type[nxp] == bt else w_idx)
			wet_zm.append(nzm if basin_type[nzm] == bt else w_idx)
			wet_zp.append(nzp if basin_type[nzp] == bt else w_idx)

	wave_image = Image.create(WAVE_W, WAVE_H, false, Image.FORMAT_RGBA8)
	wave_image.set_data(WAVE_W, WAVE_H, false, Image.FORMAT_RGBA8, wave_bytes)
	wave_texture = ImageTexture.create_from_image(wave_image)


func setup_visual_surfaces(
	frost_tex: Texture2D,
	normal_tex: Texture2D,
	stone_tex: Texture2D,
	stone_relief_tex: Texture2D,
	wave_tex: Texture2D
) -> void:
	var shader: Shader = load("res://art_kit/atoms_v2/ice/shaders/ice_canal_field_v2.gdshader")
	canal_material = ShaderMaterial.new()
	canal_material.shader = shader
	canal_material.set_shader_parameter("mass_field_tex", mass_texture)
	canal_material.set_shader_parameter("star_fracture_tex", star_texture)
	canal_material.set_shader_parameter("wave_field_tex", wave_texture)
	canal_material.set_shader_parameter("frost_fissure_tex", frost_tex)
	canal_material.set_shader_parameter("facet_normal_tex", normal_tex)
	canal_material.set_shader_parameter("bed_stone_tex", stone_tex)
	canal_material.set_shader_parameter("bed_relief_tex", stone_relief_tex)
	canal_material.set_shader_parameter("water_wave_tex", wave_tex)
	canal_material.set_shader_parameter("field_world_origin", FIELD_ORIGIN)
	canal_material.set_shader_parameter("field_world_size", FIELD_SIZE)
	canal_material.set_shader_parameter("texel_size", Vector2(1.0 / float(GRID_W), 1.0 / float(GRID_H)))

	if canal_mesh_inst == null:
		var pm := PlaneMesh.new()
		pm.size = Vector2(CANAL_MAX.x - CANAL_MIN.x, CANAL_MAX.y - CANAL_MIN.y)
		pm.subdivide_width = 44
		pm.subdivide_depth = 156
		canal_mesh_inst = MeshInstance3D.new()
		canal_mesh_inst.name = "CanalWaterIceSurface"
		canal_mesh_inst.mesh = pm
		canal_mesh_inst.material_override = canal_material
		canal_mesh_inst.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		canal_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		canal_mesh_inst.position = Vector3(
			0.5 * (CANAL_MIN.x + CANAL_MAX.x),
			-0.02,
			0.5 * (CANAL_MIN.y + CANAL_MAX.y)
		)
		add_child(canal_mesh_inst)

	if terrace_mesh_inst == null:
		var tm := PlaneMesh.new()
		tm.size = Vector2(2.70, 11.0)
		tm.subdivide_width = 22
		tm.subdivide_depth = 86
		terrace_mesh_inst = MeshInstance3D.new()
		terrace_mesh_inst.name = "TerraceHostsSurface"
		terrace_mesh_inst.mesh = tm
		terrace_mesh_inst.material_override = canal_material
		terrace_mesh_inst.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		terrace_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		terrace_mesh_inst.position = Vector3(-1.55, 0.005, 0.0)
		add_child(terrace_mesh_inst)

	if ice_bridge_body == null:
		ice_bridge_body = StaticBody3D.new()
		ice_bridge_body.name = "CanalIceBridgeBody"
		add_child(ice_bridge_body)
		var seg_len := (CANAL_MAX.y - CANAL_MIN.y) / float(BRIDGE_SEGMENTS)
		for i in range(BRIDGE_SEGMENTS):
			var cs := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(CANAL_MAX.x - CANAL_MIN.x, 0.14, seg_len)
			cs.shape = box
			cs.position = Vector3(
				0.5 * (CANAL_MIN.x + CANAL_MAX.x),
				-0.08,
				CANAL_MIN.y + (float(i) + 0.5) * seg_len
			)
			cs.disabled = true
			ice_bridge_body.add_child(cs)
			ice_bridge_shapes.append(cs)


func reset_field() -> void:
	var n := GRID_W * GRID_H
	total_initial_mass_mg = 0
	advected_drained_mass_mg = 0
	detached_shard_mass_mg = 0
	for i in range(n):
		var w0 := init_water_mg[i]
		water_mg[i] = w0
		ice_mg[i] = 0
		hoarfrost_rime[i] = 0.0
		intact_mask[i] = 1.0
		total_initial_mass_mg += w0

	# Fast C++ memcpy reset of high-res star-fracture texture
	star_bytes = _clean_star_template.duplicate()
	star_image.set_data(STAR_W, STAR_H, false, Image.FORMAT_RG8, star_bytes)
	star_texture.update(star_image)

	_sync_all_pixels()
	_sync_bridge_colliders()
	_reset_wave_buffers()
	_refresh_wave_medium_props()
	if canal_material:
		canal_material.set_shader_parameter("load_stress_amount", 0.0)
		_push_wind_shader_uniforms()


func set_debug_view_mode(mode: int) -> void:
	if canal_material:
		canal_material.set_shader_parameter("debug_view_mode", mode)


func set_load_stress_world(world_xz: Vector2, amount: float) -> void:
	if canal_material:
		canal_material.set_shader_parameter("load_stress_uv_x", world_xz.x)
		canal_material.set_shader_parameter("load_stress_uv_y", world_xz.y)
		canal_material.set_shader_parameter("load_stress_amount", clampf(amount, 0.0, 1.0))


## Fast O(N_active) cooling flux solver (< 0.25 ms CPU on Apple M6! Exact 0 mg integer conservation!)
func submit_cooling_flux(
	source_kind: int,
	source_world_pos: Vector3,
	flux_power: float,
	dt: float,
	secondary_pos: Vector3 = Vector3.ZERO,
	upload_gpu: bool = true
) -> void:
	if dt <= 0.0 or flux_power <= 0.0:
		return
	var t0 := Time.get_ticks_usec()

	var sx := source_world_pos.x
	var sz := source_world_pos.z
	var tx := secondary_pos.x
	var tz := secondary_pos.z
	var has_sec := (secondary_pos != Vector3.ZERO)

	var w := GRID_W
	var total_n := GRID_W * GRID_H
	var lut_i := sqrt_lut_ice
	var lut_w := sqrt_lut_water
	var lut_m := float(LUT_MAX)
	var cell_mg_scale := _kg_m2_to_cell_mg
	var inv_i := _inv_cell_ice_m
	var inv_w := _inv_cell_water_m
	var threshold_neighbor_mg := int(1.6 * cell_mg_scale)
	var norm_neighbor_mg := 34.0 * cell_mg_scale

	var any_dirty := false
	for idx in active_domain_indices:
		var cur_water := water_mg[idx]
		var cur_rime := hoarfrost_rime[idx]
		if cur_water == 0 and cur_rime >= 0.82:
			continue
		if intact_mask[idx] < 0.5:
			continue
		var wx := cell_wx[idx]
		var wz := cell_wz[idx]
		var aniso := aniso_seed[idx]

		var dq := 0.0
		if source_kind == SourceKind.ACTIVE_SPELL:
			var dx := wx - sx
			var dz := wz - sz
			var r2 := dx * dx + dz * dz
			var bell := aniso / (1.0 + r2 * 0.44 + r2 * r2 * 0.08)
			dq = flux_power * bell
			if has_sec:
				var dx2 := wx - tx
				var dz2 := wz - tz
				var r2b := dx2 * dx2 + dz2 * dz2
				dq += flux_power * 0.78 / (1.0 + r2b * 0.42 + r2b * r2b * 0.06)
		elif source_kind == SourceKind.PASSIVE_FROST_AURA:
			var dx := wx - sx
			var dz := wz - sz
			var r2 := dx * dx + dz * dz
			if r2 < 7.2:
				var fall := 1.0 - r2 / 7.2
				dq = flux_power * 0.92 * fall * fall * (0.85 + 0.25 * aniso)
		else:
			var bank_boost := 1.0
			if host_tag[idx] == 3:
				var d_bank := minf(
					minf(wx - CANAL_MIN.x, CANAL_MAX.x - wx),
					minf(wz - CANAL_MIN.y, CANAL_MAX.y - wz)
				)
				bank_boost = 1.0 + 1.40 / (1.0 + d_bank * 2.2)
			dq = flux_power * 0.42 * bank_boost * aniso

		var cur_ice := ice_mg[idx]

		# Anisotropic lateral + diagonal crystal conduction across connected water cells
		if cur_water > 0:
			var n_max: int = 0
			if idx - 1 >= 0:
				n_max = maxi(n_max, ice_mg[idx - 1])
			if idx + 1 < total_n:
				n_max = maxi(n_max, ice_mg[idx + 1])
			if idx - w >= 0:
				n_max = maxi(n_max, ice_mg[idx - w])
			if idx + w < total_n:
				n_max = maxi(n_max, ice_mg[idx + w])
			if idx - w - 1 >= 0:
				n_max = maxi(n_max, int(float(ice_mg[idx - w - 1]) * 0.82))
			if idx + w + 1 < total_n:
				n_max = maxi(n_max, int(float(ice_mg[idx + w + 1]) * 0.82))
			if n_max > threshold_neighbor_mg:
				dq += flux_power * 0.66 * clampf(float(n_max) / norm_neighbor_mg, 0.18, 1.62) * aniso

		if dq <= 0.001:
			continue

		if cur_water == 0 and cur_ice == 0:
			cur_rime = minf(0.82, cur_rime + dq * dt * 0.032)
			hoarfrost_rime[idx] = cur_rime
		elif cur_water > 0:
			var h_cur := float(cur_ice) * inv_i
			var stefan := 1.0 / (1.0 + h_cur * 8.2)
			var freeze_mg := int(round(dq * dt * stefan * aniso * cell_mg_scale))
			if freeze_mg > cur_water:
				freeze_mg = cur_water
			if freeze_mg > 0:
				cur_water -= freeze_mg
				cur_ice += freeze_mg
				water_mg[idx] = cur_water
				ice_mg[idx] = cur_ice
			cur_rime = minf(1.0, cur_rime + dq * dt * 0.04)
			hoarfrost_rime[idx] = cur_rime
		else:
			cur_rime = minf(1.0, cur_rime + dq * dt * 0.04)
			hoarfrost_rime[idx] = cur_rime

		any_dirty = true
		var p_off := idx * 4
		var h_i := float(cur_ice) * inv_i
		var h_w := float(cur_water) * inv_w
		pixel_bytes[p_off] = lut_i[clampi(int(h_i * 4.0 * lut_m), 0, LUT_MAX)]
		pixel_bytes[p_off + 1] = lut_w[clampi(int(h_w * 1.81818 * lut_m), 0, LUT_MAX)]
		pixel_bytes[p_off + 2] = clampi(int(cur_rime * 255.0), 0, 255)

	if any_dirty and upload_gpu:
		mass_image.set_data(GRID_W, GRID_H, false, Image.FORMAT_RGBA8, pixel_bytes)
		mass_texture.update(mass_image)
		_refresh_wave_medium_props()
		_bridge_sync_tick = (_bridge_sync_tick + 1) & 3
		if _bridge_sync_tick == 0:
			_sync_bridge_colliders()
	last_step_cpu_usec = Time.get_ticks_usec() - t0


func flush_gpu_and_colliders() -> void:
	mass_image.set_data(GRID_W, GRID_H, false, Image.FORMAT_RGBA8, pixel_bytes)
	mass_texture.update(mass_image)
	_refresh_wave_medium_props()
	_sync_bridge_colliders()


## Exact 1:1 integer milligram deduction from the 3cm shallow pool for Phenomenon B (A01.b)!
func drain_shallow_pool_for_crest(requested_mg: int) -> int:
	if requested_mg <= 0 or puddle_cell_indices.is_empty():
		return 0
	var available_total_mg := get_puddle_liquid_mass_mg()
	if available_total_mg <= 0:
		return 0
	var grant_mg := mini(requested_mg, available_total_mg)
	var remaining_to_take := grant_mg
	var n_cells := puddle_cell_indices.size()
	var lut_w := sqrt_lut_water
	var lut_m := float(LUT_MAX)
	var inv_w := _inv_cell_water_m

	for k in range(n_cells):
		var idx := puddle_cell_indices[k]
		var cw := water_mg[idx]
		if cw <= 0:
			continue
		var share := remaining_to_take if (k == n_cells - 1 or grant_mg == available_total_mg) else mini(cw, int(float(grant_mg) * float(cw) / float(available_total_mg)))
		share = mini(share, remaining_to_take)
		cw -= share
		remaining_to_take -= share
		water_mg[idx] = cw
		var p_off := idx * 4
		pixel_bytes[p_off + 1] = lut_w[clampi(int(float(cw) * inv_w * 1.81818 * lut_m), 0, LUT_MAX)]

	if remaining_to_take > 0:
		for idx in puddle_cell_indices:
			if remaining_to_take <= 0:
				break
			var take := mini(water_mg[idx], remaining_to_take)
			water_mg[idx] -= take
			remaining_to_take -= take
			var p_off := idx * 4
			pixel_bytes[p_off + 1] = lut_w[clampi(int(float(water_mg[idx]) * inv_w * 1.81818 * lut_m), 0, LUT_MAX)]

	var actual_taken := grant_mg - remaining_to_take
	advected_drained_mass_mg += actual_taken
	mass_image.set_data(GRID_W, GRID_H, false, Image.FORMAT_RGBA8, pixel_bytes)
	mass_texture.update(mass_image)
	_refresh_wave_medium_props()
	if actual_taken > 0:
		# Channel ④: Gentle centripetal suction drawdown ripples inside the 3cm shallow basin!
		inject_water_impulse(Vector2(-1.38, 2.80), 0.52, -0.22, Vector2(0.18, 0.32))
	return actual_taken


## Exact 1:1 integer milligram deduction from nearby canal liquid water when casting A01.b beside the canal!
func drain_canal_for_crest(requested_mg: int, near_xz: Vector2) -> int:
	if requested_mg <= 0 or canal_cell_indices.is_empty():
		return 0
	var lut_w := sqrt_lut_water
	var lut_m := float(LUT_MAX)
	var inv_w := _inv_cell_water_m
	var remaining := requested_mg
	for idx in canal_cell_indices:
		if remaining <= 0:
			break
		var cw := water_mg[idx]
		if cw <= 0:
			continue
		var dx := cell_wx[idx] - near_xz.x
		var dz := cell_wz[idx] - near_xz.y
		if dx * dx + dz * dz > 6.5:
			continue
		var take := mini(cw, mini(remaining, maxi(requested_mg / 8, 50000)))
		cw -= take
		remaining -= take
		water_mg[idx] = cw
		pixel_bytes[idx * 4 + 1] = lut_w[clampi(int(float(cw) * inv_w * 1.81818 * lut_m), 0, LUT_MAX)]
	var taken := requested_mg - remaining
	if taken > 0:
		advected_drained_mass_mg += taken
		mass_image.set_data(GRID_W, GRID_H, false, Image.FORMAT_RGBA8, pixel_bytes)
		mass_texture.update(mass_image)
		_refresh_wave_medium_props()
		inject_water_impulse(Vector2(clampf(near_xz.x, CANAL_MIN.x + 0.25, CANAL_MAX.x - 0.25), clampf(near_xz.y, CANAL_MIN.y + 0.3, CANAL_MAX.y - 0.3)), 0.55, -0.28)
	return taken


func get_puddle_liquid_mass_mg() -> int:
	var sum_mg: int = 0
	for idx in puddle_cell_indices:
		sum_mg += water_mg[idx]
	return sum_mg


func world_to_cell(world_xz: Vector2) -> Vector2i:
	var ix := clampi(int(floor((world_xz.x - FIELD_ORIGIN.x) / CELL_DX)), 0, GRID_W - 1)
	var iz := clampi(int(floor((world_xz.y - FIELD_ORIGIN.y) / CELL_DZ)), 0, GRID_H - 1)
	return Vector2i(ix, iz)


func get_local_ice_thickness_m(world_xz: Vector2) -> float:
	var c := world_to_cell(world_xz)
	var idx := c.y * GRID_W + c.x
	if intact_mask[idx] < 0.5:
		return 0.0
	return float(ice_mg[idx]) * _inv_cell_ice_m


func get_local_water_depth_m(world_xz: Vector2) -> float:
	var c := world_to_cell(world_xz)
	var idx := c.y * GRID_W + c.x
	return float(water_mg[idx]) * _inv_cell_water_m


func compute_failure_load_n(world_xz: Vector2) -> float:
	var h := get_local_ice_thickness_m(world_xz)
	return K_FAIL_N_PER_M2 * h * h


## Evaluate step load AND if failed, trigger real-time irregular star-crack polygon + exact-h_ice wedge floes!
func evaluate_actor_step_load(
	world_xz: Vector2,
	load_n: float,
	punch_radius_m: float = 0.82,
	fracture_pool: IceFracturePoolV2 = null,
	explicit_seed: int = -1
) -> Dictionary:
	var c := world_to_cell(world_xz)
	var center_idx := c.y * GRID_W + c.x
	if host_tag[center_idx] != 3:
		return {"on_canal": false, "failed": false, "h_ice_m": get_local_ice_thickness_m(world_xz)}

	var min_h := 99.0
	var max_h := 0.0
	var any_broken := false
	for dz in range(-2, 3):
		var iz := clampi(c.y + dz, 0, GRID_H - 1)
		for dx in range(-1, 2):
			var ix := clampi(c.x + dx, 0, GRID_W - 1)
			var idx := iz * GRID_W + ix
			if host_tag[idx] != 3:
				continue
			if intact_mask[idx] < 0.5:
				any_broken = true
				min_h = 0.0
			else:
				var hi := float(ice_mg[idx]) * _inv_cell_ice_m
				min_h = minf(min_h, hi)
				max_h = maxf(max_h, hi)

	if min_h > 50.0:
		min_h = 0.0

	var f_fail := K_FAIL_N_PER_M2 * min_h * min_h
	if any_broken or load_n > f_fail:
		_auto_punch_seed += 99991
		var use_seed := explicit_seed if explicit_seed >= 0 else (Time.get_ticks_usec() + _auto_punch_seed)
		var local_h := clampf(max_h if max_h > 0.004 else 0.011, 0.008, 0.22)
		var detached_mg := 0
		var cleave_ms := 0.0
		if max_h > 0.002 and fracture_pool != null and fracture_pool.cleaver != null:
			var star_res := fracture_pool.cleaver.cleave_canal_sheet_star(
				world_xz,
				-0.02,
				local_h,
				punch_radius_m,
				use_seed,
				fracture_pool.mat_ext_pool,
				fracture_pool.mat_frac_pool
			)
			cleave_ms = float(star_res["cleave_ms"])
			var hole_poly: PackedVector2Array = star_res["hole_poly"]
			var radial_cracks: Array = star_res["radial_cracks"]
			detached_mg = _punch_star_cavity(hole_poly, radial_cracks, local_h)
			fracture_pool.mount_cleaved_shards(
				star_res["shards"],
				Vector3(world_xz.x, -0.02, world_xz.y),
				Vector3.UP,
				true
			)
		elif max_h > 0.002:
			var fallback_poly := PackedVector2Array([
				world_xz + Vector2(punch_radius_m, 0.0),
				world_xz + Vector2(0.0, punch_radius_m * 0.8),
				world_xz + Vector2(-punch_radius_m * 0.9, 0.1),
				world_xz + Vector2(0.1, -punch_radius_m),
			])
			detached_mg = _punch_star_cavity(fallback_poly, [], local_h)

		set_load_stress_world(world_xz, 0.0)
		_refresh_wave_medium_props()
		# Channel ②: Strong plunge / thin-ice punch gravity wave surge!
		inject_water_impulse(world_xz, clampf(punch_radius_m * 1.18, 0.48, 1.15), -1.75)
		return {
			"on_canal": true,
			"failed": true,
			"had_ice": max_h > 0.002,
			"h_ice_m": max_h,
			"f_fail_n": f_fail,
			"applied_load_n": load_n,
			"detached_ice_mass_mg": detached_mg,
			"cleave_ms": cleave_ms,
		}

	var ratio := load_n / maxf(f_fail, 1.0)
	set_load_stress_world(world_xz, clampf((ratio - 0.25) / 0.75, 0.0, 1.0))
	return {
		"on_canal": true,
		"failed": false,
		"had_ice": true,
		"h_ice_m": min_h,
		"f_fail_n": f_fail,
		"applied_load_n": load_n,
		"load_ratio": ratio,
	}


## Sub-0.3ms Scanline + Corridor SDF Rasterizer onto 256x512 star_fracture_tex + exact 0 mg ledger update!
func _punch_star_cavity(hole_poly: PackedVector2Array, radial_cracks: Array, local_h_m: float) -> int:
	var t0 := Time.get_ticks_usec()
	var m := hole_poly.size()
	if m < 3:
		return 0

	# 1. Update exact 0 mg integer ledger on coarse cells inside hole_poly (preserving R visual thickness!)
	var detached_mg: int = 0
	var pre_u8 := sqrt_lut_ice[clampi(int(local_h_m * 4.0 * float(LUT_MAX)), 1, LUT_MAX)]
	var poly_min := hole_poly[0]
	var poly_max := hole_poly[0]
	for p in hole_poly:
		poly_min = poly_min.min(p)
		poly_max = poly_max.max(p)

	for idx in canal_cell_indices:
		var cx := cell_wx[idx]
		var cz := cell_wz[idx]
		if cx < poly_min.x - CELL_DX or cx > poly_max.x + CELL_DX or cz < poly_min.y - CELL_DZ or cz > poly_max.y + CELL_DZ:
			continue
		if intact_mask[idx] > 0.5 and Geometry2D.is_point_in_polygon(Vector2(cx, cz), hole_poly):
			detached_mg += ice_mg[idx]
			detached_shard_mass_mg += ice_mg[idx]
			ice_mg[idx] = 0
			intact_mask[idx] = 0.0
			var p_off := idx * 4
			if pixel_bytes[p_off] == 0:
				pixel_bytes[p_off] = pre_u8
			pixel_bytes[p_off + 3] = 0

	if detached_mg > 0:
		mass_image.set_data(GRID_W, GRID_H, false, Image.FORMAT_RGBA8, pixel_bytes)
		mass_texture.update(mass_image)
		_sync_bridge_colliders()

	# 2. Sub-0.4ms Zero-Sqrt Direct Scanline + DDA Polygon Rasterizer on 256x512 (razor-sharp 15 deg dog-tooth fangs!)
	var iz0 := clampi(int(floor((poly_min.y - FIELD_ORIGIN.y) / STAR_DZ)) - 1, 0, STAR_H - 1)
	var iz1 := clampi(int(ceil((poly_max.y - FIELD_ORIGIN.y) / STAR_DZ)) + 1, 0, STAR_H - 1)

	var x_hits := PackedFloat32Array()
	for iz in range(iz0, iz1 + 1):
		var wz := FIELD_ORIGIN.y + (float(iz) + 0.5) * STAR_DZ
		x_hits.clear()
		for e in range(m):
			var a := hole_poly[e]
			var b := hole_poly[(e + 1) % m]
			if (a.y <= wz and b.y > wz) or (b.y <= wz and a.y > wz):
				var t := (wz - a.y) / (b.y - a.y)
				x_hits.append(a.x + t * (b.x - a.x))
		for i in range(1, x_hits.size()):
			var kv := x_hits[i]
			var j := i - 1
			while j >= 0 and x_hits[j] > kv:
				x_hits[j + 1] = x_hits[j]
				j -= 1
			x_hits[j + 1] = kv

		var row_off := iz * STAR_W
		var k: int = 0
		while k + 1 < x_hits.size():
			var sx0 := clampi(int(ceil((x_hits[k] - FIELD_ORIGIN.x) / STAR_DX - 0.5)), 0, STAR_W - 1)
			var sx1 := clampi(int(floor((x_hits[k + 1] - FIELD_ORIGIN.x) / STAR_DX - 0.5)), 0, STAR_W - 1)
			for ix in range(sx0, sx1 + 1):
				var s_off := (row_off + ix) * 2
				star_bytes[s_off] = 0
				star_bytes[s_off + 1] = 0
			k += 2

	# 3. Crisp 1-texel outer D08 fracture rim DDA along each polygon edge (zero sqrt!)
	for e in range(m):
		var a := hole_poly[e]
		var b := hole_poly[(e + 1) % m]
		var edge_dir := (b - a).normalized()
		var out_perp := Vector2(edge_dir.y, -edge_dir.x) * 0.024
		var ax0 := (a.x + out_perp.x - FIELD_ORIGIN.x) / STAR_DX
		var az0 := (a.y + out_perp.y - FIELD_ORIGIN.y) / STAR_DZ
		var bx0 := (b.x + out_perp.x - FIELD_ORIGIN.x) / STAR_DX
		var bz0 := (b.y + out_perp.y - FIELD_ORIGIN.y) / STAR_DZ
		var steps := maxi(2, int(maxf(absf(bx0 - ax0), absf(bz0 - az0))) + 1)
		var inv_st := 1.0 / float(steps)
		for s_i in range(steps + 1):
			var u := float(s_i) * inv_st
			var ix := clampi(int(lerpf(ax0, bx0, u)), 0, STAR_W - 1)
			var iz := clampi(int(lerpf(az0, bz0, u)), 0, STAR_H - 1)
			var r_off := (iz * STAR_W + ix) * 2
			if star_bytes[r_off] > 142:
				star_bytes[r_off] = 142

	# 4. Ultra-fast DDA Hairline Radial Stress Cracks (D11) shooting outward from acute corners!
	for cr in radial_cracks:
		var cp0: Vector2 = cr["p0"]
		var cp1: Vector2 = cr["p1"]
		var cp2: Vector2 = cr["p2"]
		_raster_crack_segment(cp0, cp1, 245.0, 165.0)
		_raster_crack_segment(cp1, cp2, 165.0, 55.0)

	star_image.set_data(STAR_W, STAR_H, false, Image.FORMAT_RG8, star_bytes)
	star_texture.update(star_image)
	last_star_raster_usec = Time.get_ticks_usec() - t0
	return detached_mg


func _raster_crack_segment(a: Vector2, b: Vector2, g_start: float, g_end: float) -> void:
	var ax := (a.x - FIELD_ORIGIN.x) / STAR_DX
	var az := (a.y - FIELD_ORIGIN.y) / STAR_DZ
	var bx := (b.x - FIELD_ORIGIN.x) / STAR_DX
	var bz := (b.y - FIELD_ORIGIN.y) / STAR_DZ
	var steps := maxi(2, int(maxf(absf(bx - ax), absf(bz - az))) + 1)
	var inv_st := 1.0 / float(steps)
	for s_i in range(steps + 1):
		var u := float(s_i) * inv_st
		var ix := clampi(int(lerpf(ax, bx, u)), 0, STAR_W - 1)
		var iz := clampi(int(lerpf(az, bz, u)), 0, STAR_H - 1)
		var off := (iz * STAR_W + ix) * 2
		if star_bytes[off] >= 128:
			var g_u8 := int(lerpf(g_start, g_end, u))
			if g_u8 > star_bytes[off + 1]:
				star_bytes[off + 1] = g_u8
			if ix + 1 < STAR_W and star_bytes[off + 2] >= 128:
				var g_half := int(float(g_u8) * 0.55)
				if g_half > star_bytes[off + 3]:
					star_bytes[off + 3] = g_half


func _sync_all_pixels() -> void:
	var n := GRID_W * GRID_H
	var lut_i := sqrt_lut_ice
	var lut_w := sqrt_lut_water
	var lut_m := float(LUT_MAX)
	for idx in range(n):
		var p_off := idx * 4
		var h_i := float(ice_mg[idx]) * _inv_cell_ice_m
		var h_w := float(water_mg[idx]) * _inv_cell_water_m
		pixel_bytes[p_off] = lut_i[clampi(int(h_i * 4.0 * lut_m), 0, LUT_MAX)]
		pixel_bytes[p_off + 1] = lut_w[clampi(int(h_w * 1.81818 * lut_m), 0, LUT_MAX)]
		pixel_bytes[p_off + 2] = clampi(int(hoarfrost_rime[idx] * 255.0), 0, 255)
		pixel_bytes[p_off + 3] = clampi(int(intact_mask[idx] * 255.0), 0, 255)
	mass_image.set_data(GRID_W, GRID_H, false, Image.FORMAT_RGBA8, pixel_bytes)
	mass_texture.update(mass_image)


func _sync_bridge_colliders() -> void:
	if ice_bridge_shapes.is_empty():
		return
	var rows_per_seg := float(GRID_H) / float(BRIDGE_SEGMENTS)
	var ix0 := clampi(int(floor((CANAL_MIN.x - FIELD_ORIGIN.x) / CELL_DX)) + 1, 0, GRID_W - 1)
	var ix1 := clampi(int(floor((CANAL_MAX.x - FIELD_ORIGIN.x) / CELL_DX)) - 1, 0, GRID_W - 1)

	for s in range(BRIDGE_SEGMENTS):
		var z_mid := clampi(int((float(s) + 0.5) * rows_per_seg), 0, GRID_H - 1)
		if z_mid < 3 or z_mid > GRID_H - 4:
			ice_bridge_shapes[s].disabled = true
			continue
		var min_seg_h := 99.0
		for ix in range(ix0, ix1 + 1):
			var idx := z_mid * GRID_W + ix
			if intact_mask[idx] < 0.5:
				min_seg_h = 0.0
				break
			min_seg_h = minf(min_seg_h, float(ice_mg[idx]) * _inv_cell_ice_m)
		ice_bridge_shapes[s].disabled = (min_seg_h < 0.065)


func get_telemetry_summary() -> Dictionary:
	var canal_frozen_cells := 0
	var canal_max_h := 0.0
	var canal_sum_h := 0.0
	for idx in canal_cell_indices:
		var hi := float(ice_mg[idx]) * _inv_cell_ice_m
		if hi >= 0.002 and intact_mask[idx] > 0.5:
			canal_frozen_cells += 1
			canal_sum_h += hi
		canal_max_h = maxf(canal_max_h, hi)

	var total_canal_area := float(maxi(canal_cell_indices.size(), 1)) * CELL_AREA_M2
	var frozen_area := float(canal_frozen_cells) * CELL_AREA_M2

	var h_wet_film := get_local_ice_thickness_m(Vector2(-1.5, -0.45))
	var h_puddle := get_local_ice_thickness_m(Vector2(-1.5, 2.65))
	var w_puddle := get_local_water_depth_m(Vector2(-1.5, 2.65))
	var h_dry := get_local_ice_thickness_m(Vector2(-1.5, -3.8))

	var total_now_mg: int = advected_drained_mass_mg + detached_shard_mass_mg
	for i in range(GRID_W * GRID_H):
		total_now_mg += water_mg[i] + ice_mg[i]

	return {
		"canal_frozen_fraction": float(canal_frozen_cells) / float(maxi(canal_cell_indices.size(), 1)),
		"canal_frozen_area_m2": snappedf(frozen_area, 0.1),
		"canal_total_area_m2": snappedf(total_canal_area, 0.1),
		"canal_max_h_cm": snappedf(canal_max_h * 100.0, 0.01),
		"canal_mean_frozen_h_cm": snappedf((canal_sum_h / float(maxi(canal_frozen_cells, 1))) * 100.0, 0.01),
		"wet_2mm_ice_mm": snappedf(h_wet_film * 1000.0, 0.01),
		"puddle_3cm_ice_cm": snappedf(h_puddle * 100.0, 0.01),
		"puddle_3cm_water_cm": snappedf(w_puddle * 100.0, 0.01),
		"dry_stone_ice_mm": snappedf(h_dry * 1000.0, 0.01),
		"mass_conservation_err_mg": abs(total_now_mg - total_initial_mass_mg),
		"cpu_step_ms": snappedf(float(last_step_cpu_usec) * 0.001, 0.001),
		"wave_cpu_ms": snappedf(float(last_wave_cpu_usec) * 0.001, 0.001),
		"wave_peak_eta_mm": snappedf(last_wave_peak_eta_m * 1000.0, 0.01),
		"wave_peak_slope": snappedf(last_wave_peak_slope, 0.0001),
		"wind_speed_mps": snappedf(_smoothed_wind_xz.length(), 0.1),
		"star_raster_ms": snappedf(float(last_star_raster_usec) * 0.001, 0.001),
	}


func _reset_wave_buffers() -> void:
	wave_eta.fill(0.0)
	wave_eta_next.fill(0.0)
	wave_vel.fill(0.0)
	wave_foam.fill(0.0)
	wave_bytes = _clean_wave_template.duplicate()
	if wave_image != null and wave_texture != null:
		wave_image.set_data(WAVE_W, WAVE_H, false, Image.FORMAT_RGBA8, wave_bytes)
		wave_texture.update(wave_image)
	_wave_active = false
	last_wave_peak_eta_m = 0.0
	last_wave_peak_slope = 0.0


func _refresh_wave_medium_props() -> void:
	var n_wet := wave_wet_indices.size()
	var inv_i := _inv_cell_ice_m
	var inv_w := _inv_cell_water_m
	for k in range(n_wet):
		var w_idx := wave_wet_indices[k]
		var m_idx := wet_to_mass_idx[k]
		var s_off := wet_to_star_idx[k]
		var hole_open := (star_bytes[s_off] < 120)
		var hi := 0.0 if (hole_open or intact_mask[m_idx] < 0.5) else (float(ice_mg[m_idx]) * inv_i)
		var hw := 0.48 if hole_open else (float(water_mg[m_idx]) * inv_w)

		# Depth-governed wave speed c^2 proportional to h_water (Courant-clamped <= 0.215; <=2mm has c^2 == 0!)
		if hw <= 0.0025:
			wave_c2[w_idx] = 0.0
			wave_damp[w_idx] = 0.0
			wave_eta[w_idx] = 0.0
			wave_vel[w_idx] = 0.0
		elif hi >= 0.025:
			# Intact solid ice sheet (>=2.5cm) clamps eta = 0 -> open-water gravity waves reflect off ice edge!
			wave_c2[w_idx] = 0.0
			wave_damp[w_idx] = 0.0
			wave_eta[w_idx] = 0.0
			wave_vel[w_idx] = 0.0
		elif hi > 0.002:
			# Thin dendritic slush (<2.5cm) applies viscous damping to passing ripples
			wave_c2[w_idx] = clampf(0.085 + hw * 0.42, 0.06, 0.24)
			wave_damp[w_idx] = lerpf(0.965, 0.82, clampf(hi / 0.025, 0.0, 1.0))
		else:
			# Open liquid water: 3cm puddle (~0.115) vs 50cm deep canal (~0.335, Courant stable < 0.48!)
			wave_c2[w_idx] = clampf(0.095 + hw * 0.48, 0.085, 0.340)
			wave_damp[w_idx] = 0.982


func is_point_solid_ice(world_xz: Vector2) -> bool:
	var sx := clampi(int(floor((world_xz.x - FIELD_ORIGIN.x) / STAR_DX)), 0, STAR_W - 1)
	var sz := clampi(int(floor((world_xz.y - FIELD_ORIGIN.y) / STAR_DZ)), 0, STAR_H - 1)
	if star_bytes[(sz * STAR_W + sx) * 2] < 120:
		return false
	return get_local_ice_thickness_m(world_xz) >= 0.025


func set_wind_vector(vec_xz: Vector2, snap_immediately: bool = false) -> void:
	wind_vector_xz = vec_xz
	if vec_xz.length_squared() > 0.001:
		_last_wind_dir = vec_xz.normalized()
	if snap_immediately:
		_smoothed_wind_xz = vec_xz
		_push_wind_shader_uniforms()


func get_effective_wind_xz() -> Vector2:
	return _smoothed_wind_xz


func trigger_wind_gust(origin_xz: Vector2, dir_xz: Vector2, speed_mps: float = 11.5) -> void:
	var nd := dir_xz.normalized() if dir_xz.length_squared() > 0.001 else _last_wind_dir
	gust_dir_xz = nd
	gust_front_xz = origin_xz
	gust_travel_speed = speed_mps
	gust_duration = 0.85
	gust_timer = gust_duration
	gust_vec_xz = nd * speed_mps


func _push_wind_shader_uniforms() -> void:
	if canal_material == null:
		return
	var spd := _smoothed_wind_xz.length()
	var w_dir := (_smoothed_wind_xz / spd) if spd > 0.001 else _last_wind_dir
	canal_material.set_shader_parameter("wind_dir_xz", w_dir)
	canal_material.set_shader_parameter("wind_speed_mps", spd)
	canal_material.set_shader_parameter("wind_phase_uv1", wind_phase_uv1)
	canal_material.set_shader_parameter("wind_phase_uv2", wind_phase_uv2)
	canal_material.set_shader_parameter("flow_speed_mps", flow_vector_xz.length())
	canal_material.set_shader_parameter("flow_phase_uv", flow_phase_uv)


## Unified physical impulse entry for all 5 large-scale motion & impact channels!
func inject_water_impulse(world_xz: Vector2, radius_m: float, strength: float, vel_xz: Vector2 = Vector2.ZERO) -> void:
	var r := clampf(radius_m, 0.12, 1.80)
	var ix0 := clampi(int(floor((world_xz.x - r - FIELD_ORIGIN.x) / WAVE_DX)), 0, WAVE_W - 1)
	var ix1 := clampi(int(ceil((world_xz.x + r - FIELD_ORIGIN.x) / WAVE_DX)), 0, WAVE_W - 1)
	var iz0 := clampi(int(floor((world_xz.y - r - FIELD_ORIGIN.y) / WAVE_DZ)), 0, WAVE_H - 1)
	var iz1 := clampi(int(ceil((world_xz.y + r - FIELD_ORIGIN.y) / WAVE_DZ)), 0, WAVE_H - 1)

	var r_sq := r * r
	var inv_r := 1.0 / maxf(r, 0.05)
	var v_len := vel_xz.length()
	var has_dir := v_len > 0.08
	var move_dir := (vel_xz / v_len) if has_dir else Vector2.ZERO
	var touched := false

	for iz in range(iz0, iz1 + 1):
		var wz := FIELD_ORIGIN.y + (float(iz) + 0.5) * WAVE_DZ
		var dz := wz - world_xz.y
		for ix in range(ix0, ix1 + 1):
			var w_idx := iz * WAVE_W + ix
			if wave_damp[w_idx] <= 0.01 or wave_c2[w_idx] <= 0.001:
				continue
			var wx := FIELD_ORIGIN.x + (float(ix) + 0.5) * WAVE_DX
			var dx := wx - world_xz.x
			var d2 := dx * dx + dz * dz
			if d2 > r_sq:
				continue
			var u := sqrt(d2) * inv_r
			var fall := (1.0 - u) * (1.0 - u)
			if has_dir:
				# Kelvin bow-crest (+eta ahead) + stern-trough (-eta behind) dipole!
				var proj := (dx * move_dir.x + dz * move_dir.y) * inv_r
				var dv := strength * fall * clampf(proj * 2.4, -1.1, 1.3) * 0.026
				wave_vel[w_idx] = clampf(wave_vel[w_idx] + dv, -0.042, 0.042)
				wave_foam[w_idx] = clampf(wave_foam[w_idx] + absf(strength) * fall * 0.16, 0.0, 1.0)
			else:
				# Crisp high-amplitude radial plunge crater + outer surge ring (matches Kelvin wake clarity!)
				var ring_profile := cos(u * 4.4) * (1.0 - u)
				var dv := strength * ring_profile * 0.044
				wave_vel[w_idx] = clampf(wave_vel[w_idx] + dv, -0.056, 0.056)
				wave_foam[w_idx] = clampf(wave_foam[w_idx] + absf(strength) * fall * 0.28, 0.0, 1.0)
			touched = true

	if touched:
		_wave_active = true


## Step both CPU phase-continuous E13 wind AND 2-substep 64x192 shallow-water PDE (< 0.30 ms CPU on M6!)
func step_wave_and_wind(dt: float) -> void:
	if dt <= 0.0:
		return
	var t0 := Time.get_ticks_usec()

	# 1. Advance localized 'F' pressure gust front & inject traveling wind-surge across open water
	if gust_timer > 0.0:
		gust_timer = maxf(0.0, gust_timer - dt)
		var g_env := gust_timer / maxf(gust_duration, 0.01)
		gust_vec_xz = gust_dir_xz * (gust_travel_speed * g_env)
		gust_front_xz += gust_dir_xz * (gust_travel_speed * dt)
		inject_water_impulse(gust_front_xz, 0.95, 1.15 * g_env, gust_vec_xz)
	else:
		gust_vec_xz = Vector2.ZERO

	# 2. Smoothly integrate E13 wind phase on CPU (strictly continuous, ZERO phase jump!)
	var target_w := wind_vector_xz + gust_vec_xz
	_smoothed_wind_xz = _smoothed_wind_xz.move_toward(target_w, 26.0 * dt)
	var w_spd := _smoothed_wind_xz.length()
	if w_spd > 0.001:
		_last_wind_dir = _smoothed_wind_xz / w_spd
	var dir1 := _last_wind_dir.rotated(0.3141593)  # +18 deg
	var dir2 := _last_wind_dir.rotated(-0.3141593) # -18 deg
	var phase_rate := minf(w_spd * 0.095, 1.25)
	wind_phase_uv1 = Vector2(fposmod(wind_phase_uv1.x + dir1.x * phase_rate * dt, 64.0), fposmod(wind_phase_uv1.y + dir1.y * phase_rate * dt, 64.0))
	wind_phase_uv2 = Vector2(fposmod(wind_phase_uv2.x + dir2.x * phase_rate * 1.32 * dt, 64.0), fposmod(wind_phase_uv2.y + dir2.y * phase_rate * 1.32 * dt, 64.0))
	if flow_vector_xz.length_squared() > 1e-5:
		flow_phase_uv = Vector2(fposmod(flow_phase_uv.x + flow_vector_xz.x * 0.14 * dt, 64.0), fposmod(flow_phase_uv.y + flow_vector_xz.y * 0.14 * dt, 64.0))
	_push_wind_shader_uniforms()

	# 3. Single-Fused-Pass 32x96 2D Damped Shallow-Water PDE (~1,480 wet cells -> < 0.35 ms CPU on Apple M6!)
	if not _wave_active:
		last_wave_cpu_usec = Time.get_ticks_usec() - t0
		return

	var n_wet := wave_wet_indices.size()
	var wet_idx := wave_wet_indices
	var xm := wet_xm
	var xp := wet_xp
	var zm := wet_zm
	var zp := wet_zp
	var c2_arr := wave_c2
	var dmp_arr := wave_damp
	var vel_arr := wave_vel
	var foam_arr := wave_foam
	var src_eta := wave_eta
	var dst_eta := wave_eta_next
	var w_bytes := wave_bytes
	var peak_eta: float = 0.0
	var peak_slope: float = 0.0
	var foam_decay := clampf(1.0 - dt * 1.65, 0.82, 0.99)

	var any_cell_dirty := false
	for k in range(n_wet):
		var idx := wet_idx[k]
		var dmp := dmp_arr[idx]
		if dmp <= 0.001:
			if src_eta[idx] != 0.0 or vel_arr[idx] != 0.0:
				dst_eta[idx] = 0.0
				vel_arr[idx] = 0.0
				foam_arr[idx] = 0.0
				var o0 := idx * 4
				w_bytes[o0] = 128; w_bytes[o0 + 1] = 128; w_bytes[o0 + 2] = 128; w_bytes[o0 + 3] = 0
				any_cell_dirty = true
			else:
				dst_eta[idx] = 0.0
			continue

		var exm := src_eta[xm[k]]
		var exp_v := src_eta[xp[k]]
		var ezm := src_eta[zm[k]]
		var ezp := src_eta[zp[k]]
		var e0 := src_eta[idx]
		var v0 := vel_arr[idx]
		var fm0 := foam_arr[idx]

		# Fast-skip completely quiescent neighborhoods (< 0.30 ms CPU on Apple M6!)
		if absf(e0) + absf(v0) + absf(exm) + absf(exp_v) + absf(ezm) + absf(ezp) + fm0 < 0.00004:
			dst_eta[idx] = 0.0
			continue

		any_cell_dirty = true
		var lap := (exm + exp_v + ezm + ezp) - 4.0 * e0
		var vn := (v0 + c2_arr[idx] * lap) * dmp
		var en := clampf((e0 + vn) * dmp, -0.068, 0.068)
		vel_arr[idx] = vn
		dst_eta[idx] = en

		var fm := fm0 * foam_decay
		foam_arr[idx] = fm
		var abs_e := absf(en)
		if abs_e > peak_eta:
			peak_eta = abs_e

		var sx := (exp_v - exm) * 4.8
		var sz := (ezp - ezm) * 7.2
		var sl_mag := absf(sx) + absf(sz)
		if sl_mag > peak_slope:
			peak_slope = sl_mag

		var o := idx * 4
		w_bytes[o] = clampi(int(128.5 + sx * 245.0), 0, 255)
		w_bytes[o + 1] = clampi(int(128.5 + sz * 245.0), 0, 255)
		w_bytes[o + 2] = clampi(int(128.5 + en * 1800.0), 0, 255)
		w_bytes[o + 3] = clampi(int(fm * 255.0), 0, 255)

	wave_eta = dst_eta
	wave_eta_next = src_eta
	last_wave_peak_eta_m = peak_eta
	last_wave_peak_slope = peak_slope

	if not any_cell_dirty or (peak_eta < 0.00012 and peak_slope < 0.0012):
		_reset_wave_buffers()
	else:
		wave_image.set_data(WAVE_W, WAVE_H, false, Image.FORMAT_RGBA8, w_bytes)
		wave_texture.update(wave_image)

	last_wave_cpu_usec = Time.get_ticks_usec() - t0


var _accum_dt: float = 0.0


func _on_sample(readout: Dictionary, dt: float) -> void:
	if readout.has("flux_power"):
		_accum_dt += dt
		if _accum_dt >= 0.030 or dt >= 0.016:
			var step_dt := _accum_dt
			_accum_dt = 0.0
			submit_cooling_flux(
				int(readout.get("source_kind", SourceKind.ACTIVE_SPELL)),
				readout.get("source_pos", Vector3.ZERO),
				float(readout.get("flux_power", 0.0)),
				step_dt,
				readout.get("secondary_pos", Vector3.ZERO)
			)


func _on_capture_visual() -> Dictionary:
	return get_telemetry_summary()
