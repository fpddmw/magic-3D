class_name IceKitMeshLibraryV2
extends RefCounted
## Warmup loader for GS1 v2.3 modular sculpted ice kit GLBs.
## Converts Blender exported welded `melt_rounded` Shape Keys into vertex-welded
## Godot ARRAY_CUSTOM0 (delta_p.xyz, melt_priority) & ARRAY_CUSTOM1 (n_smooth.xyz, 1.0)
## so neither intact kit pieces nor 3D-cleaved stumps/shards tear along sharp normals during melt.

const KIT_PATHS := {
	"spire": "res://art_kit/A_carriers/ice/kit/kit_spire_primary.glb",
	"buttress": "res://art_kit/A_carriers/ice/kit/kit_buttress_chunk.glb",
	"blade": "res://art_kit/A_carriers/ice/kit/kit_crest_blade.glb",
	"arc": "res://art_kit/A_carriers/ice/kit/kit_arc_segment.glb",
	"bolus": "res://art_kit/A_carriers/ice/kit/kit_bolus_core.glb",
}

const SIDECAR_JSON_PATH := "res://art_kit/A_carriers/ice/kit/kit_melt_deltas_v2_3.json"

static var _cache: Dictionary = {}
static var _sidecar_cache: Dictionary = {}
static var _sidecar_loaded: bool = false


static func get_kit_mesh(kind: String) -> ArrayMesh:
	if _cache.has(kind):
		var cached: ArrayMesh = _cache[kind]
		if is_instance_valid(cached):
			return cached
	var path: String = KIT_PATHS.get(kind, "")
	if path.is_empty():
		return null
	var ps: PackedScene = load(path) as PackedScene
	if ps == null:
		return null
	var root_inst := ps.instantiate()
	var raw_mesh: Mesh = null
	for child in root_inst.find_children("*", "MeshInstance3D", true, false):
		raw_mesh = (child as MeshInstance3D).mesh
		if raw_mesh != null:
			break
	root_inst.free()
	if raw_mesh == null:
		return null
	var baked := build_welded_melt_mesh(raw_mesh, kind)
	_cache[kind] = baked
	return baked


static func clear_cache() -> void:
	_cache.clear()


static func warmup_all() -> Dictionary:
	var out: Dictionary = {}
	for k: String in KIT_PATHS:
		out[k] = get_kit_mesh(k)
	return out


static func _pos_key(p: Vector3) -> Vector3i:
	return Vector3i(int(roundi(p.x * 2000.0)), int(roundi(p.y * 2000.0)), int(roundi(p.z * 2000.0)))


static func _ensure_sidecar_loaded() -> void:
	if _sidecar_loaded:
		return
	_sidecar_loaded = true
	if not FileAccess.file_exists(SIDECAR_JSON_PATH):
		return
	var txt := FileAccess.get_file_as_string(SIDECAR_JSON_PATH)
	var parsed: Variant = JSON.parse_string(txt)
	if not parsed is Dictionary:
		return
	for kind_key: String in (parsed as Dictionary):
		var entry: Variant = parsed[kind_key]
		if not entry is Dictionary or not (entry as Dictionary).get("deltas") is Dictionary:
			continue
		var dmap := {}
		var raw_deltas: Dictionary = (entry as Dictionary)["deltas"]
		for k_str: String in raw_deltas:
			var parts := k_str.split(",")
			var arr: Array = raw_deltas[k_str]
			if parts.size() == 3 and arr.size() == 3:
				var vk := Vector3i(int(parts[0]), int(parts[1]), int(parts[2]))
				dmap[vk] = Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
		_sidecar_cache[kind_key] = dmap


static func _lookup_sidecar_deltas(kind: String, verts: PackedVector3Array) -> Dictionary:
	_ensure_sidecar_loaded()
	if _sidecar_cache.is_empty():
		return {}
	if not kind.is_empty() and _sidecar_cache.has(kind):
		return _sidecar_cache[kind]
	var best_map := {}
	var best_hits := 0
	for k_name: String in _sidecar_cache:
		var cand: Dictionary = _sidecar_cache[k_name]
		var hits := 0
		for i in range(mini(verts.size(), 24)):
			if cand.has(_pos_key(verts[i])):
				hits += 1
		if hits > best_hits:
			best_hits = hits
			best_map = cand
	return best_map if best_hits > 0 else {}


static func build_welded_melt_mesh(src_mesh: Mesh, kind: String = "") -> ArrayMesh:
	var out := ArrayMesh.new()
	if src_mesh == null or src_mesh.get_surface_count() == 0:
		return out

	var bs_idx: int = -1
	var bs_count: int = src_mesh.get_blend_shape_count()
	for i in range(bs_count):
		if String(src_mesh.get_blend_shape_name(i)).find("melt_rounded") >= 0:
			bs_idx = i
			break
	if bs_idx < 0 and bs_count > 0:
		bs_idx = 0

	var is_normalized := (src_mesh is ArrayMesh) and ((src_mesh as ArrayMesh).blend_shape_mode == Mesh.BLEND_SHAPE_MODE_NORMALIZED)
	var use_sidecar := (
		DisplayServer.get_name() == "headless"
		or RenderingServer.get_current_rendering_driver_name().to_lower().find("dummy") >= 0
	)
	var surf_count := src_mesh.get_surface_count()

	var surf_arrays: Array[Array] = []
	var surf_raw_deltas: Array[PackedVector3Array] = []
	var pos_delta_sum: Dictionary = {}
	var pos_delta_cnt: Dictionary = {}
	var max_y: float = -1e6
	var min_y: float = 1e6

	for s in range(surf_count):
		var arr := src_mesh.surface_get_arrays(s)
		surf_arrays.append(arr)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var nv := verts.size()
		for v in verts:
			min_y = minf(min_y, v.y)
			max_y = maxf(max_y, v.y)

		var deltas := PackedVector3Array()
		deltas.resize(nv)
		var has_bs := false
		if use_sidecar:
			var sc_map := _lookup_sidecar_deltas(kind, verts)
			if not sc_map.is_empty():
				has_bs = true
				for i in range(nv):
					deltas[i] = sc_map.get(_pos_key(verts[i]), Vector3.ZERO)
		elif bs_idx >= 0:
			var bs_all: Array = src_mesh.surface_get_blend_shape_arrays(s)
			if bs_idx < bs_all.size():
				var bs_arr: Array = bs_all[bs_idx]
				if bs_arr.size() > Mesh.ARRAY_VERTEX and bs_arr[Mesh.ARRAY_VERTEX] is PackedVector3Array:
					var bs_v: PackedVector3Array = bs_arr[Mesh.ARRAY_VERTEX]
					if bs_v.size() == nv:
						has_bs = true
						for i in range(nv):
							deltas[i] = (bs_v[i] - verts[i]) if is_normalized else bs_v[i]

		if not has_bs:
			var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			for i in range(nv):
				var n := norms[i] if i < norms.size() else Vector3.UP
				deltas[i] = -n * 0.04

		surf_raw_deltas.append(deltas)
		for i in range(nv):
			var key := _pos_key(verts[i])
			pos_delta_sum[key] = pos_delta_sum.get(key, Vector3.ZERO) + deltas[i]
			pos_delta_cnt[key] = int(pos_delta_cnt.get(key, 0)) + 1

	var welded_delta: Dictionary = {}
	for key: Vector3i in pos_delta_sum:
		welded_delta[key] = (pos_delta_sum[key] as Vector3) / float(pos_delta_cnt[key])

	var pos_nrm_sum: Dictionary = {}
	for s in range(surf_count):
		var arr := surf_arrays[s]
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idxs: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var tri_n := (idxs.size() / 3) if not idxs.is_empty() else (verts.size() / 3)
		for t in range(tri_n):
			var i0 := idxs[t * 3] if not idxs.is_empty() else (t * 3)
			var i1 := idxs[t * 3 + 1] if not idxs.is_empty() else (t * 3 + 1)
			var i2 := idxs[t * 3 + 2] if not idxs.is_empty() else (t * 3 + 2)
			var k0 := _pos_key(verts[i0]); var k1 := _pos_key(verts[i1]); var k2 := _pos_key(verts[i2])
			var p0 := verts[i0] + (welded_delta[k0] as Vector3)
			var p1 := verts[i1] + (welded_delta[k1] as Vector3)
			var p2 := verts[i2] + (welded_delta[k2] as Vector3)
			var fn := (p1 - p0).cross(p2 - p0)
			if fn.length_squared() > 1e-12:
				var base_norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
				if i0 < base_norms.size() and fn.dot(base_norms[i0]) < 0.0:
					fn = -fn
				pos_nrm_sum[k0] = pos_nrm_sum.get(k0, Vector3.ZERO) + fn
				pos_nrm_sum[k1] = pos_nrm_sum.get(k1, Vector3.ZERO) + fn
				pos_nrm_sum[k2] = pos_nrm_sum.get(k2, Vector3.ZERO) + fn

	var welded_smooth_nrm: Dictionary = {}
	for key: Vector3i in pos_nrm_sum:
		var ns := pos_nrm_sum[key] as Vector3
		welded_smooth_nrm[key] = ns.normalized() if ns.length_squared() > 1e-10 else Vector3.UP

	var custom_flags := (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
	var h_span := maxf(max_y - min_y, 0.1)

	for s in range(surf_count):
		var src_arr := surf_arrays[s]
		var verts: PackedVector3Array = src_arr[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = src_arr[Mesh.ARRAY_NORMAL]
		var cols: PackedColorArray = src_arr[Mesh.ARRAY_COLOR] if src_arr[Mesh.ARRAY_COLOR] != null else PackedColorArray()
		var nv := verts.size()

		var c0_floats := PackedFloat32Array(); c0_floats.resize(nv * 4)
		var c1_floats := PackedFloat32Array(); c1_floats.resize(nv * 4)

		for i in range(nv):
			var v := verts[i]
			var key := _pos_key(v)
			var dp: Vector3 = welded_delta.get(key, Vector3.ZERO)
			var ns: Vector3 = welded_smooth_nrm.get(key, norms[i] if i < norms.size() else Vector3.UP)
			var col := cols[i] if i < cols.size() else Color(0.5, clampf((v.y - min_y) / h_span, 0.0, 1.0), 0.5, 1.0)
			var w_prio := clampf(0.45 * col.g + 0.35 * col.r + 0.20 * clampf(dp.length() / 0.45, 0.0, 1.0), 0.05, 1.0)

			var b := i * 4
			c0_floats[b] = dp.x; c0_floats[b + 1] = dp.y; c0_floats[b + 2] = dp.z; c0_floats[b + 3] = w_prio
			c1_floats[b] = ns.x; c1_floats[b + 1] = ns.y; c1_floats[b + 2] = ns.z; c1_floats[b + 3] = 1.0

		var out_arr := src_arr.duplicate()
		out_arr[Mesh.ARRAY_CUSTOM0] = c0_floats
		out_arr[Mesh.ARRAY_CUSTOM1] = c1_floats
		var idx_new := out.get_surface_count()
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out_arr, [], {}, custom_flags)
		var mat := src_mesh.surface_get_material(s)
		if mat != null:
			out.surface_set_material(idx_new, mat)

	return out
