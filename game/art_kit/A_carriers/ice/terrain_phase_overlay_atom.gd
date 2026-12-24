class_name TerrainPhaseOverlayAtom
extends Node3D
## A14 + B02 standalone continuous ground frost, wet stone, glaze, and snow-burial overlay atom.
## Supports both packed field textures and single-atom orthogonal uniform previews. Zero child FX!

const TERRAIN_MATERIAL := preload("res://art_kit/B_media/ice/ice_terrain_phase.tres")
const Support := preload("res://art_kit/A_carriers/ice/surface_support.glb")
var subject := ""
var _measured: ImageTexture
const GRID_W := 160
const GRID_H := 160

var field_origin_xz := Vector2(-5.5, -5.5)
var field_size_xz := Vector2(11.0, 11.0)
var floor_y := 0.0
var support_rects_xz: Array[Vector4] = [Vector4(-5.5, -5.5, 5.5, 5.5)]

var wet_buf := PackedFloat32Array()
var glaze_buf := PackedFloat32Array()
var frost_buf := PackedFloat32Array()
var snow_buf := PackedFloat32Array()
var slush_buf := PackedFloat32Array()
var heat_buf := PackedFloat32Array()
var noise_seed := PackedFloat32Array()

var field_bytes := PackedByteArray()
var aux_bytes := PackedByteArray()
var field_image: Image
var field_texture: ImageTexture
var aux_image: Image
var aux_texture: ImageTexture

var mesh_inst: MeshInstance3D
var mat: ShaderMaterial
var _dirty := false
var _snow_patches: Dictionary = {}


func _ready() -> void:
	ensure_initialized()


func ensure_initialized() -> void:
	if is_instance_valid(mesh_inst):
		return
	var n := GRID_W * GRID_H
	wet_buf.resize(n); wet_buf.fill(0.0)
	glaze_buf.resize(n); glaze_buf.fill(0.0)
	frost_buf.resize(n); frost_buf.fill(0.0)
	snow_buf.resize(n); snow_buf.fill(0.0)
	slush_buf.resize(n); slush_buf.fill(0.0)
	heat_buf.resize(n); heat_buf.fill(0.0)
	noise_seed.resize(n)
	field_bytes.resize(n * 4)
	aux_bytes.resize(n * 4)
	if subject.is_empty(): _reseed_grid()

	field_image = Image.create_from_data(GRID_W, GRID_H, false, Image.FORMAT_RGBA8, field_bytes)
	field_texture = ImageTexture.create_from_image(field_image)
	aux_image = Image.create_from_data(GRID_W, GRID_H, false, Image.FORMAT_RGBA8, aux_bytes)
	aux_texture = ImageTexture.create_from_image(aux_image)

	mat = TERRAIN_MATERIAL.duplicate() as ShaderMaterial
	mat.set_shader_parameter("use_field_textures", true)
	mat.set_shader_parameter("phase_field_tex", field_texture)
	mat.set_shader_parameter("phase_aux_tex", aux_texture)
	mat.set_shader_parameter("field_origin_xz", field_origin_xz)
	mat.set_shader_parameter("field_size_xz", field_size_xz)

	var support := Support.instantiate()
	var pm: Mesh = support.find_children("*","MeshInstance3D",true,false)[0].mesh
	support.free()
	mesh_inst = MeshInstance3D.new()
	mesh_inst.name = "TerrainPhaseOverlayMesh"
	mesh_inst.mesh = pm
	mesh_inst.scale = Vector3(field_size_xz.x,1.,field_size_xz.y)
	mesh_inst.material_override = mat
	mesh_inst.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh_inst)
	var center_xz := field_origin_xz + field_size_xz * 0.5
	mesh_inst.global_position = Vector3(center_xz.x, floor_y + 0.004, center_xz.y)
	set_support_rects(support_rects_xz)


func configure_bounds(rects_xz: Array[Vector4], base_y := 0.0) -> void:
	if rects_xz.is_empty():
		return
	var low := Vector2(rects_xz[0].x, rects_xz[0].y)
	var high := Vector2(rects_xz[0].z, rects_xz[0].w)
	for r in rects_xz:
		low = low.min(Vector2(r.x, r.y))
		high = high.max(Vector2(r.z, r.w))
	field_origin_xz = low
	field_size_xz = (high - low).max(Vector2(0.5, 0.5))
	floor_y = base_y
	ensure_initialized()
	mesh_inst.scale = Vector3(field_size_xz.x,1.,field_size_xz.y)
	var center_xz := field_origin_xz + field_size_xz * 0.5
	var wp := Vector3(center_xz.x, floor_y + 0.004, center_xz.y)
	if mesh_inst.is_inside_tree():
		mesh_inst.global_position = wp
	else:
		mesh_inst.position = wp
	mat.set_shader_parameter("field_origin_xz", field_origin_xz)
	mat.set_shader_parameter("field_size_xz", field_size_xz)
	if subject.is_empty(): _reseed_grid()
	set_support_rects(rects_xz)
	clear_field()


func set_support_rects(rects_xz: Array[Vector4]) -> void:
	support_rects_xz = rects_xz.duplicate()
	if mat == null:
		return
	var cnt := mini(4, support_rects_xz.size())
	var padded: Array[Vector4] = []
	for i in 4:
		padded.append(support_rects_xz[i] if i < cnt else Vector4.ZERO)
	mat.set_shader_parameter("support_rect_count", cnt)
	mat.set_shader_parameter("support_rects_xz", padded)


## Direct orthogonal uniform mode for AtomicStudio single-atom inspection.
func set_patch_preview(center_world: Vector3, radius_m: float, dry_frost := 0.0, wet_puddle := 0.0,
		evap_progress := 0.0, glaze_ice := 0.0, glaze_melt_retract := 0.0, glaze_stress := 0.0,
		snow := 0.0, slush := 0.0) -> void:
	ensure_initialized()
	mat.set_shader_parameter("use_field_textures", false)
	mat.set_shader_parameter("patch_center_world", center_world)
	mat.set_shader_parameter("patch_radius_m", maxf(0.2, radius_m))
	mat.set_shader_parameter("dry_frost_amount", clampf(dry_frost, 0.0, 1.0))
	mat.set_shader_parameter("wet_puddle_amount", clampf(wet_puddle, 0.0, 1.0))
	mat.set_shader_parameter("evap_progress", clampf(evap_progress, 0.0, 1.0))
	mat.set_shader_parameter("glaze_ice_amount", clampf(glaze_ice, 0.0, 1.0))
	mat.set_shader_parameter("glaze_melt_retract", clampf(glaze_melt_retract, 0.0, 1.0))
	mat.set_shader_parameter("glaze_stress_ratio", clampf(glaze_stress, 0.0, 1.0))
	mat.set_shader_parameter("snow_amount", clampf(snow, 0.0, 1.0))
	mat.set_shader_parameter("slush_amount", clampf(slush, 0.0, 1.0))


## Distributed support in metres. Keep snow thickness and retained melt
## separate. No per-texel search over the list of all snow cells.
func read_bed(kind: StringName, packet: Dictionary) -> void:
	if kind!=&"surface_deposit" or packet.world_id!=subject or not packet.has("depth_grid"): return
	var g: Dictionary = packet.depth_grid
	var cols: Vector2i = g.shape
	var format := Image.FORMAT_RGBAF if g.get("channels",2)==4 else Image.FORMAT_RGF
	var bounds := Vector2(cols)*float(g.pitch)
	var start := Vector2(g.lower.x,g.lower.z)
	if not _measured or _measured.get_format()!=format or not field_origin_xz.is_equal_approx(start) or not field_size_xz.is_equal_approx(bounds) or not is_equal_approx(floor_y,g.lower.y):
		configure_bounds([Vector4(start.x,start.y,start.x+bounds.x,start.y+bounds.y)],g.lower.y)
		mesh_inst.position.y = floor_y+.0003
		var measured := Image.create(cols.x,cols.y,false,format)
		_measured = ImageTexture.create_from_image(measured)
		mat.set_shader_parameter("depths",_measured)
		mat.set_shader_parameter("measured",true)
	var image := Image.create_from_data(cols.x,cols.y,false,format,g.depths.to_byte_array())
	_measured.update(image)


func clear_field() -> void:
	ensure_initialized()
	_measured = null
	mat.set_shader_parameter("measured",false)
	mat.set_shader_parameter("use_field_textures", true)
	_snow_patches.clear()
	wet_buf.fill(0.0)
	glaze_buf.fill(0.0)
	frost_buf.fill(0.0)
	snow_buf.fill(0.0)
	slush_buf.fill(0.0)
	heat_buf.fill(0.0)
	_dirty = true
	upload_textures()


func paint_wet_water(from_xz: Vector2, to_xz: Vector2, radius_m: float, amount: float) -> void:
	ensure_initialized()
	mat.set_shader_parameter("use_field_textures", true)
	var r := maxf(0.18, radius_m)
	var b := _capsule_bounds(from_xz, to_xz, r * 1.35)
	var dx := field_size_xz.x / float(GRID_W)
	var dz := field_size_xz.y / float(GRID_H)
	for iz in range(b[2], b[3] + 1):
		var wz := field_origin_xz.y + (float(iz) + 0.5) * dz
		for ix in range(b[0], b[1] + 1):
			var wx := field_origin_xz.x + (float(ix) + 0.5) * dx
			if not _inside_support(wx, wz):
				continue
			var idx := iz * GRID_W + ix
			var organic_d := _dist_point_segment_xz(Vector2(wx, wz), from_xz, to_xz) / r + (noise_seed[idx] - 0.5) * 0.42
			if organic_d < 1.0:
				wet_buf[idx] = clampf(maxf(wet_buf[idx], amount * smoothstep(1.0, 0.22, organic_d)), 0.0, 1.0)
				_dirty = true
	upload_textures()


func apply_dry_frost(pos_xz: Vector2, radius_m: float, coverage: float, from_xz := Vector2.INF) -> void:
	ensure_initialized()
	mat.set_shader_parameter("use_field_textures", true)
	var p0 := from_xz if from_xz.is_finite() else pos_xz
	var r := maxf(0.25, radius_m)
	var b := _capsule_bounds(p0, pos_xz, r * 1.35)
	var dx := field_size_xz.x / float(GRID_W)
	var dz := field_size_xz.y / float(GRID_H)
	for iz in range(b[2], b[3] + 1):
		var wz := field_origin_xz.y + (float(iz) + 0.5) * dz
		for ix in range(b[0], b[1] + 1):
			var wx := field_origin_xz.x + (float(ix) + 0.5) * dx
			if not _inside_support(wx, wz):
				continue
			var idx := iz * GRID_W + ix
			if wet_buf[idx] > 0.05 or glaze_buf[idx] > 0.05 or snow_buf[idx] > 0.05:
				continue
			var organic_d := _dist_point_segment_xz(Vector2(wx, wz), p0, pos_xz) / r + (noise_seed[idx] - 0.5) * 0.36
			if organic_d < 1.0:
				frost_buf[idx] = clampf(maxf(frost_buf[idx], coverage * smoothstep(1.0, 0.18, organic_d)), 0.0, 1.0)
				heat_buf[idx] = 0.0
				_dirty = true
	upload_textures()


func apply_frost_sublimation(pos_xz: Vector2, radius_m: float, remaining_cov: float, from_xz := Vector2.INF) -> void:
	ensure_initialized()
	mat.set_shader_parameter("use_field_textures", true)
	var p0 := from_xz if from_xz.is_finite() else pos_xz
	var r := maxf(0.25, radius_m)
	var b := _capsule_bounds(p0, pos_xz, r * 1.35)
	var dx := field_size_xz.x / float(GRID_W)
	var dz := field_size_xz.y / float(GRID_H)
	for iz in range(b[2], b[3] + 1):
		var wz := field_origin_xz.y + (float(iz) + 0.5) * dz
		for ix in range(b[0], b[1] + 1):
			var wx := field_origin_xz.x + (float(ix) + 0.5) * dx
			var idx := iz * GRID_W + ix
			if frost_buf[idx] <= 0.001:
				continue
			var organic_d := _dist_point_segment_xz(Vector2(wx, wz), p0, pos_xz) / r + (noise_seed[idx] - 0.5) * 0.28
			if organic_d < 1.0:
				var erase_w := smoothstep(1.0, 0.48, organic_d) * (1.0 - remaining_cov)
				frost_buf[idx] = maxf(0.0, minf(frost_buf[idx], lerpf(frost_buf[idx], remaining_cov, erase_w)) - 0.95 * erase_w)
				heat_buf[idx] = clampf(maxf(heat_buf[idx], erase_w), 0.0, 1.0)
				_dirty = true
	upload_textures()


func apply_glaze(pos_xz: Vector2, radius_m: float, is_freezing: bool, fraction: float, from_xz := Vector2.INF) -> void:
	ensure_initialized()
	mat.set_shader_parameter("use_field_textures", true)
	var p0 := from_xz if from_xz.is_finite() else pos_xz
	var r := maxf(0.25, radius_m)
	var b := _capsule_bounds(p0, pos_xz, r * 1.35)
	var dx := field_size_xz.x / float(GRID_W)
	var dz := field_size_xz.y / float(GRID_H)
	for iz in range(b[2], b[3] + 1):
		var wz := field_origin_xz.y + (float(iz) + 0.5) * dz
		for ix in range(b[0], b[1] + 1):
			var wx := field_origin_xz.x + (float(ix) + 0.5) * dx
			if not _inside_support(wx, wz):
				continue
			var idx := iz * GRID_W + ix
			var organic_d := _dist_point_segment_xz(Vector2(wx, wz), p0, pos_xz) / r + (noise_seed[idx] - 0.5) * 0.34
			if organic_d < 1.0:
				var fall := smoothstep(1.0, 0.20, organic_d)
				if is_freezing:
					if wet_buf[idx] > 0.04 or glaze_buf[idx] > 0.02:
						glaze_buf[idx] = clampf(maxf(glaze_buf[idx], fraction * fall * maxf(wet_buf[idx], glaze_buf[idx])), 0.0, 1.0)
					else:
						frost_buf[idx] = clampf(maxf(frost_buf[idx], 0.85 * fall), 0.0, 1.0)
				else:
					if glaze_buf[idx] > 0.01:
						glaze_buf[idx] = maxf(0.0, glaze_buf[idx] - minf(glaze_buf[idx], (1.0 - fraction + 0.25) * fall))
						wet_buf[idx] = clampf(maxf(wet_buf[idx], 0.85 * fall), 0.0, 1.0)
					if frost_buf[idx] > 0.01:
						frost_buf[idx] = maxf(0.0, frost_buf[idx] - smoothstep(1.0, 0.48, organic_d) * 1.85)
				_dirty = true
	upload_textures()


func sync_snow_deposit(support_cells: Array, h_snow_m: Array, melted_mg: int, pos_xz: Vector2, radius_m: float,
		patch_key := "default", wind_xz := Vector2.ZERO) -> void:
	ensure_initialized()
	mat.set_shader_parameter("use_field_textures", true)
	var eff_key := patch_key if not patch_key.is_empty() else "default"
	if eff_key.ends_with("/snow_yielding"):
		eff_key = eff_key.trim_suffix("_yielding")
	if not support_cells.is_empty() and support_cells.size() == h_snow_m.size():
		_snow_patches[eff_key] = {"cells": support_cells.duplicate(), "h": h_snow_m.duplicate(), "wind": wind_xz}
	elif melted_mg > 0:
		_snow_patches.erase(eff_key)

	var min_x := pos_xz.x; var max_x := pos_xz.x
	var min_z := pos_xz.y; var max_z := pos_xz.y
	for cp: Vector3 in support_cells:
		min_x = minf(min_x, cp.x); max_x = maxf(max_x, cp.x)
		min_z = minf(min_z, cp.z); max_z = maxf(max_z, cp.z)
	var pad_r := maxf(0.70, radius_m * 1.85) + wind_xz.length() * 0.12
	var b := _capsule_bounds(Vector2(min_x, min_z), Vector2(max_x, max_z), pad_r)
	var r := maxf(0.35, radius_m)
	var dx := field_size_xz.x / float(GRID_W)
	var dz := field_size_xz.y / float(GRID_H)
	const BASE_RK := 0.52

	for iz in range(b[2], b[3] + 1):
		var wz := field_origin_xz.y + (float(iz) + 0.5) * dz
		for ix in range(b[0], b[1] + 1):
			var wx := field_origin_xz.x + (float(ix) + 0.5) * dx
			if not _inside_support(wx, wz):
				continue
			var idx := iz * GRID_W + ix
			var sum_kh := 0.0
			for p_entry: Dictionary in _snow_patches.values():
				var p_cells: Array = p_entry.cells
				var p_h: Array = p_entry.h
				var p_wind: Vector2 = p_entry.wind
				var wspd := p_wind.length()
				var has_w := wspd > 0.5
				var wdir := p_wind / wspd if has_w else Vector2.ZERO
				var tail_inv := 1.0 / (1.0 + 0.55 * clampf(wspd / 7.0, 0.0, 1.0)) if has_w else 1.0
				for ci in p_cells.size():
					var cp: Vector3 = p_cells[ci]
					var delta_xz := Vector2(wx - cp.x, wz - cp.z)
					var eff_dc := delta_xz.length()
					if has_w and eff_dc > 1.0e-4:
						var along := delta_xz.dot(wdir)
						if along > 0.0:
							var perp := delta_xz - wdir * along
							eff_dc = sqrt((along * tail_inv) * (along * tail_inv) + perp.length_squared())
					if eff_dc < BASE_RK:
						var omt2 := 1.0 - (eff_dc / BASE_RK) * (eff_dc / BASE_RK)
						sum_kh += float(p_h[ci]) * (omt2 * omt2)
			var h_smooth := sum_kh / 6.85
			if h_smooth > 0.00008:
				snow_buf[idx] = clampf((1.0 - exp(-pow(h_smooth / 0.028, 0.78))) * (0.94 + 0.08 * noise_seed[idx]), 0.0, 0.98)
				_dirty = true
			elif melted_mg > 0:
				snow_buf[idx] = 0.0
				_dirty = true
			if melted_mg > 0:
				var dist := Vector2(wx - pos_xz.x, wz - pos_xz.y).length()
				var organic_d := dist / (r * 1.38) + (noise_seed[idx] - 0.5) * 0.34
				if organic_d < 1.0:
					slush_buf[idx] = clampf(maxf(slush_buf[idx], 0.78 * smoothstep(1.0, 0.14, organic_d)), 0.0, 1.0)
					wet_buf[idx] = clampf(maxf(wet_buf[idx], 0.90 * smoothstep(1.0, 0.16, organic_d)), 0.0, 1.0)
					_dirty = true
	upload_textures()


func upload_textures() -> void:
	if not _dirty:
		return
	_dirty = false
	for i in wet_buf.size():
		var o := i * 4
		field_bytes[o] = clampi(roundi(wet_buf[i] * 255.0), 0, 255)
		field_bytes[o + 1] = clampi(roundi(glaze_buf[i] * 255.0), 0, 255)
		field_bytes[o + 2] = clampi(roundi(frost_buf[i] * 255.0), 0, 255)
		field_bytes[o + 3] = clampi(roundi(snow_buf[i] * 255.0), 0, 255)
		aux_bytes[o] = clampi(roundi(slush_buf[i] * 255.0), 0, 255)
		aux_bytes[o + 1] = clampi(roundi(heat_buf[i] * 255.0), 0, 255)
	field_image.set_data(GRID_W, GRID_H, false, Image.FORMAT_RGBA8, field_bytes)
	field_texture.update(field_image)
	aux_image.set_data(GRID_W, GRID_H, false, Image.FORMAT_RGBA8, aux_bytes)
	aux_texture.update(aux_image)


func _reseed_grid() -> void:
	var dx := field_size_xz.x / float(GRID_W)
	var dz := field_size_xz.y / float(GRID_H)
	for iz in GRID_H:
		var wz := field_origin_xz.y + (float(iz) + 0.5) * dz
		for ix in GRID_W:
			var wx := field_origin_xz.x + (float(ix) + 0.5) * dx
			var idx := iz * GRID_W + ix
			noise_seed[idx] = _fbm2(wx * 1.15, wz * 1.15)
			var o := idx * 4
			field_bytes[o] = 0; field_bytes[o + 1] = 0; field_bytes[o + 2] = 0; field_bytes[o + 3] = 0
			aux_bytes[o] = 0; aux_bytes[o + 1] = 0
			aux_bytes[o + 2] = clampi(roundi(noise_seed[idx] * 255.0), 0, 255)
			aux_bytes[o + 3] = 255


func _capsule_bounds(a: Vector2, b: Vector2, r: float) -> Array[int]:
	var min_x := minf(a.x, b.x) - r
	var max_x := maxf(a.x, b.x) + r
	var min_z := minf(a.y, b.y) - r
	var max_z := maxf(a.y, b.y) + r
	var ix0 := clampi(floori((min_x - field_origin_xz.x) / field_size_xz.x * float(GRID_W)), 0, GRID_W - 1)
	var ix1 := clampi(ceili((max_x - field_origin_xz.x) / field_size_xz.x * float(GRID_W)), 0, GRID_W - 1)
	var iz0 := clampi(floori((min_z - field_origin_xz.y) / field_size_xz.y * float(GRID_H)), 0, GRID_H - 1)
	var iz1 := clampi(ceili((max_z - field_origin_xz.y) / field_size_xz.y * float(GRID_H)), 0, GRID_H - 1)
	return [ix0, ix1, iz0, iz1]


func _inside_support(wx: float, wz: float) -> bool:
	for rect: Vector4 in support_rects_xz:
		if wx >= rect.x and wx <= rect.z and wz >= rect.y and wz <= rect.w:
			return true
	return false


static func _dist_point_segment_xz(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 1e-6:
		return p.distance_to(a)
	return p.distance_to(a + ab * clampf((p - a).dot(ab) / l2, 0.0, 1.0))


static func _hash2(ix: int, iz: int) -> float:
	var n := float((ix * 374761393 + iz * 668265263) & 0x7fffffff)
	return fposmod(sin(n * 0.000173) * 43758.5453, 1.0)


static func _vnoise2(x: float, z: float) -> float:
	var ix := int(floor(x))
	var iz := int(floor(z))
	var fx := x - float(ix)
	var fz := z - float(iz)
	var ux := fx * fx * (3.0 - 2.0 * fx)
	var uz := fz * fz * (3.0 - 2.0 * fz)
	return lerpf(lerpf(_hash2(ix, iz), _hash2(ix + 1, iz), ux), lerpf(_hash2(ix, iz + 1), _hash2(ix + 1, iz + 1), ux), uz)


static func _fbm2(x: float, z: float) -> float:
	return _vnoise2(x, z) * 0.58 + _vnoise2(x * 2.13 + 3.7, z * 2.13 - 1.9) * 0.28 + _vnoise2(x * 4.41 - 5.1, z * 4.41 + 2.3) * 0.14
