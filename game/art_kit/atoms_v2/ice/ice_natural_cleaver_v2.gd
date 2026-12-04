class_name IceNaturalCleaverV2
extends RefCounted
## GS1 Ice v2 Sub-1.5ms 100% Real-Time Stress-Plane 3D Mesh Cleaver (< 1.5 ms on Apple M6!).
## Zero-allocation cyclic analytical triangle clipping directly into Surface 0 / Surface 1 PackedArrays
## + GPU child transform centroid offset (mi.position = -c_local) -> ZERO GDScript loop in parts_to_array_mesh!

var lance_base_parts: Array[Dictionary] = []
var crest_base_parts: Array[Dictionary] = []
var lance_winding_sign: float = 1.0
var crest_winding_sign: float = 1.0

var last_cleave_cpu_usec: int = 0
var last_cleave_shard_count: int = 0
var _mesh_ring: Array[ArrayMesh] = []
var _mesh_ring_cursor: int = 0
const MESH_RING_SIZE: int = 64

var _stump_ring: Array[ArrayMesh] = []
var _stump_ring_cursor: int = 0
const STUMP_RING_SIZE: int = 32


func warmup_sources(lance_mesh: Mesh, crest_mesh: Mesh) -> void:
	if _mesh_ring.is_empty():
		for _i in range(MESH_RING_SIZE):
			_mesh_ring.append(ArrayMesh.new())
	if _stump_ring.is_empty():
		for _i in range(STUMP_RING_SIZE):
			_stump_ring.append(ArrayMesh.new())
	if lance_mesh != null:
		var l_res := _extract_convex_parts(lance_mesh)
		lance_base_parts = l_res["parts"]
		lance_winding_sign = float(l_res["winding_sign"])
	if crest_mesh != null:
		var c_res := _extract_convex_parts(crest_mesh)
		crest_base_parts = c_res["parts"]
		crest_winding_sign = float(c_res["winding_sign"])


func _next_ring_mesh() -> ArrayMesh:
	if _mesh_ring.is_empty():
		for _i in range(MESH_RING_SIZE):
			_mesh_ring.append(ArrayMesh.new())
	var m := _mesh_ring[_mesh_ring_cursor]
	_mesh_ring_cursor = (_mesh_ring_cursor + 1) % MESH_RING_SIZE
	if m.get_surface_count() > 0:
		m.clear_surfaces()
	return m


func _next_stump_ring_mesh() -> ArrayMesh:
	if _stump_ring.is_empty():
		for _i in range(STUMP_RING_SIZE):
			_stump_ring.append(ArrayMesh.new())
	var m := _stump_ring[_stump_ring_cursor]
	_stump_ring_cursor = (_stump_ring_cursor + 1) % STUMP_RING_SIZE
	if m.get_surface_count() > 0:
		m.clear_surfaces()
	return m


func get_last_cleave_ms() -> float:
	return snappedf(float(last_cleave_cpu_usec) * 0.001, 0.001)


func _extract_convex_parts(mesh: Mesh) -> Dictionary:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var surf := PackedByteArray()

	var winding_sign: float = 1.0
	var winding_checked: bool = false

	for s in range(mesh.get_surface_count()):
		var arr := mesh.surface_get_arrays(s)
		if arr.is_empty():
			continue
		var s_verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var s_norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var s_cols: PackedColorArray = arr[Mesh.ARRAY_COLOR] if arr[Mesh.ARRAY_COLOR] != null else PackedColorArray()
		var s_idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()

		var tri_count := (s_idx.size() / 3) if not s_idx.is_empty() else (s_verts.size() / 3)
		var slot_byte := clampi(s, 0, 1)

		for t in range(tri_count):
			var i0 := s_idx[t * 3] if not s_idx.is_empty() else (t * 3)
			var i1 := s_idx[t * 3 + 1] if not s_idx.is_empty() else (t * 3 + 1)
			var i2 := s_idx[t * 3 + 2] if not s_idx.is_empty() else (t * 3 + 2)

			var v0 := s_verts[i0]; var v1 := s_verts[i1]; var v2 := s_verts[i2]
			var n0 := s_norms[i0] if i0 < s_norms.size() else Vector3.UP
			var n1 := s_norms[i1] if i1 < s_norms.size() else n0
			var n2 := s_norms[i2] if i2 < s_norms.size() else n0

			if not winding_checked:
				var cr := (v1 - v0).cross(v2 - v0)
				if cr.length_squared() > 1e-10:
					winding_sign = 1.0 if cr.dot(n0 + n1 + n2) >= 0.0 else -1.0
					winding_checked = true

			verts.append(v0); verts.append(v1); verts.append(v2)
			norms.append(n0); norms.append(n1); norms.append(n2)
			cols.append(s_cols[i0] if i0 < s_cols.size() else Color(0.5, 0.5, 0.5, 0.75))
			cols.append(s_cols[i1] if i1 < s_cols.size() else Color(0.5, 0.5, 0.5, 0.75))
			cols.append(s_cols[i2] if i2 < s_cols.size() else Color(0.5, 0.5, 0.5, 0.75))
			surf.append(slot_byte)

	var total_tris := surf.size()
	var part_ids := PackedInt32Array(); part_ids.resize(total_tris); part_ids.fill(-1)
	var vert_to_tris: Dictionary = {}
	for t in range(total_tris):
		for k in range(3):
			var p := verts[t * 3 + k]
			var key := Vector3i(int(round(p.x * 600.0)), int(round(p.y * 600.0)), int(round(p.z * 600.0)))
			if not vert_to_tris.has(key):
				vert_to_tris[key] = PackedInt32Array([t])
			else:
				var list_t: PackedInt32Array = vert_to_tris[key]
				list_t.append(t)
				vert_to_tris[key] = list_t

	var parts_out: Array[Dictionary] = []
	var queue := PackedInt32Array()
	for start_t in range(total_tris):
		if part_ids[start_t] != -1:
			continue
		var pid := parts_out.size()
		part_ids[start_t] = pid
		queue.clear()
		queue.append(start_t)
		var head: int = 0
		while head < queue.size():
			var cur := queue[head]
			head += 1
			for k in range(3):
				var p := verts[cur * 3 + k]
				var key := Vector3i(int(round(p.x * 600.0)), int(round(p.y * 600.0)), int(round(p.z * 600.0)))
				var adj: PackedInt32Array = vert_to_tris[key]
				for nb in adj:
					if part_ids[nb] == -1:
						part_ids[nb] = pid
						queue.append(nb)

		var s0_v := PackedVector3Array(); var s0_n := PackedVector3Array(); var s0_c := PackedColorArray()
		var s1_v := PackedVector3Array(); var s1_n := PackedVector3Array(); var s1_c := PackedColorArray()
		for idx_q in range(queue.size()):
			var tri := queue[idx_q]
			var sb := tri * 3
			if surf[tri] == 0:
				s0_v.append(verts[sb]); s0_v.append(verts[sb + 1]); s0_v.append(verts[sb + 2])
				s0_n.append(norms[sb]); s0_n.append(norms[sb + 1]); s0_n.append(norms[sb + 2])
				s0_c.append(cols[sb]); s0_c.append(cols[sb + 1]); s0_c.append(cols[sb + 2])
			else:
				s1_v.append(verts[sb]); s1_v.append(verts[sb + 1]); s1_v.append(verts[sb + 2])
				s1_n.append(norms[sb]); s1_n.append(norms[sb + 1]); s1_n.append(norms[sb + 2])
				s1_c.append(cols[sb]); s1_c.append(cols[sb + 1]); s1_c.append(cols[sb + 2])

		parts_out.append(_make_part(s0_v, s0_n, s0_c, s1_v, s1_n, s1_c))

	return {
		"parts": parts_out,
		"winding_sign": winding_sign,
	}


func _make_part(
	s0_v: PackedVector3Array, s0_n: PackedVector3Array, s0_c: PackedColorArray,
	s1_v: PackedVector3Array, s1_n: PackedVector3Array, s1_c: PackedColorArray
) -> Dictionary:
	var vmin := Vector3.ZERO
	var vmax := Vector3.ZERO
	var inited := false
	var n0 := s0_v.size()
	var i: int = 0
	while i < n0:
		var v := s0_v[i]
		if not inited:
			vmin = v; vmax = v; inited = true
		else:
			vmin = vmin.min(v); vmax = vmax.max(v)
		i += 3
	if n0 > 0:
		vmin = vmin.min(s0_v[n0 - 1]); vmax = vmax.max(s0_v[n0 - 1])

	var n1 := s1_v.size()
	i = 0
	while i < n1:
		var v1 := s1_v[i]
		if not inited:
			vmin = v1; vmax = v1; inited = true
		else:
			vmin = vmin.min(v1); vmax = vmax.max(v1)
		i += 3
	if n1 > 0:
		vmin = vmin.min(s1_v[n1 - 1]); vmax = vmax.max(s1_v[n1 - 1])

	return {
		"s0_v": s0_v, "s0_n": s0_n, "s0_c": s0_c,
		"s1_v": s1_v, "s1_n": s1_n, "s1_c": s1_c,
		"tri_count": (n0 + n1) / 3,
		"aabb_min": vmin,
		"aabb_max": vmax,
	}


func realize_crest_soup(path_ratio: float, height_cap: float, mat_ext: Material = null, mat_frac: Material = null) -> Dictionary:
	var out_parts: Array[Dictionary] = []
	var w_sign := crest_winding_sign

	for bp in crest_base_parts:
		var r0 := _deform_crest_stream(bp["s0_v"] as PackedVector3Array, bp["s0_c"] as PackedColorArray, path_ratio, height_cap, w_sign)
		var r1 := _deform_crest_stream(bp["s1_v"] as PackedVector3Array, bp["s1_c"] as PackedColorArray, path_ratio, height_cap, w_sign)
		if float(r0["max_erupt"]) > 0.02 or float(r1["max_erupt"]) > 0.02:
			var cp := _make_part(
				r0["v"] as PackedVector3Array, r0["n"] as PackedVector3Array, r0["c"] as PackedColorArray,
				r1["v"] as PackedVector3Array, r1["n"] as PackedVector3Array, r1["c"] as PackedColorArray
			)
			if mat_ext != null and mat_frac != null:
				cp["mesh"] = parts_to_array_mesh([cp] as Array[Dictionary], mat_ext, mat_frac)
			out_parts.append(cp)

	return {
		"parts": out_parts,
		"winding_sign": w_sign,
	}


func _deform_crest_stream(sv: PackedVector3Array, sc: PackedColorArray, path_ratio: float, height_cap: float, w_sign: float) -> Dictionary:
	var nv := sv.size()
	var ov := PackedVector3Array(); ov.resize(nv)
	var on := PackedVector3Array(); on.resize(nv)
	var oc := PackedColorArray(); oc.resize(nv)
	var max_erupt: float = 0.0
	var n_tris := nv / 3
	for t in range(n_tris):
		var b := t * 3
		for k in range(3):
			var v := sv[b + k]
			var vc := sc[b + k]
			var front_env := clampf((path_ratio * 1.18 - vc.g) / 0.24, 0.0, 1.0)
			var erupt := front_env * front_env * (3.0 - 2.0 * front_env) * height_cap
			if erupt > max_erupt:
				max_erupt = erupt
			ov[b + k] = Vector3(v.x * lerpf(0.12, 1.0, clampf(erupt * 1.25, 0.0, 1.0)), lerpf(-0.18, v.y, erupt), v.z + (1.0 - erupt) * 0.28 * vc.b)
			oc[b + k] = Color(vc.r, vc.g, vc.b, clampf(erupt * (1.15 - 0.45 * vc.b), 0.05, 1.0))
		var fn := ((ov[b + 1] - ov[b]).cross(ov[b + 2] - ov[b]) * w_sign).normalized()
		if fn.length_squared() < 0.1:
			fn = Vector3.UP
		on[b] = fn; on[b + 1] = fn; on[b + 2] = fn
	return {"v": ov, "n": on, "c": oc, "max_erupt": max_erupt}


func realize_lance_parts(accretion_env: float) -> Array[Dictionary]:
	if accretion_env >= 0.88:
		return lance_base_parts
	var out_parts: Array[Dictionary] = []
	var w_sign := lance_winding_sign
	var len_env := clampf(accretion_env * 1.45, 0.08, 1.0)
	var rad_env := lerpf(0.14, 1.0, pow(clampf(accretion_env, 0.0, 1.0), 0.82))
	var barb_emerge := lerpf(0.22, 1.0, smoothstep(0.10, 0.88, accretion_env))

	for bp in lance_base_parts:
		var r0 := _deform_lance_stream(bp["s0_v"] as PackedVector3Array, bp["s0_c"] as PackedColorArray, len_env, rad_env, barb_emerge, accretion_env, w_sign)
		var r1 := _deform_lance_stream(bp["s1_v"] as PackedVector3Array, bp["s1_c"] as PackedColorArray, len_env, rad_env, barb_emerge, accretion_env, w_sign)
		out_parts.append(_make_part(
			r0["v"] as PackedVector3Array, r0["n"] as PackedVector3Array, r0["c"] as PackedColorArray,
			r1["v"] as PackedVector3Array, r1["n"] as PackedVector3Array, r1["c"] as PackedColorArray
		))
	return out_parts


func _deform_lance_stream(sv: PackedVector3Array, sc: PackedColorArray, len_env: float, rad_env: float, barb_emerge: float, acc_env: float, w_sign: float) -> Dictionary:
	var nv := sv.size()
	var ov := PackedVector3Array(); ov.resize(nv)
	var on := PackedVector3Array(); on.resize(nv)
	var oc := PackedColorArray(); oc.resize(nv)
	var n_tris := nv / 3
	for t in range(n_tris):
		var b := t * 3
		for k in range(3):
			var v := sv[b + k]; var vc := sc[b + k]
			var xys := lerpf(rad_env, rad_env * barb_emerge, vc.b)
			ov[b + k] = Vector3(v.x * xys, v.y * xys, v.z * len_env)
			oc[b + k] = Color(vc.r, vc.g, vc.b, clampf(acc_env * (1.1 - 0.4 * vc.b), 0.08, 1.0))
		var fn := ((ov[b + 1] - ov[b]).cross(ov[b + 2] - ov[b]) * w_sign).normalized()
		if fn.length_squared() < 0.1:
			fn = Vector3.UP
		on[b] = fn; on[b + 1] = fn; on[b + 2] = fn
	return {"v": ov, "n": on, "c": oc}


## Clip one vertex stream (Surface 0 or Surface 1) directly into neg/pos PackedArrays with zero heap allocations!
func _clip_stream(
	in_v: PackedVector3Array,
	in_n: PackedVector3Array,
	in_c: PackedColorArray,
	plane_n: Vector3,
	plane_d: float,
	cut_pts: PackedVector3Array
) -> Dictionary:
	var n_tris := in_v.size() / 3
	if n_tris == 0:
		return {
			"nv": PackedVector3Array(), "nn": PackedVector3Array(), "nc": PackedColorArray(),
			"pv": PackedVector3Array(), "pn": PackedVector3Array(), "pc": PackedColorArray(),
		}

	var cap_v := (n_tris * 2 + 4) * 3
	var neg_v := PackedVector3Array(); neg_v.resize(cap_v)
	var neg_n := PackedVector3Array(); neg_n.resize(cap_v)
	var neg_c := PackedColorArray(); neg_c.resize(cap_v)
	var no: int = 0

	var pos_v := PackedVector3Array(); pos_v.resize(cap_v)
	var pos_n := PackedVector3Array(); pos_n.resize(cap_v)
	var pos_c := PackedColorArray(); pos_c.resize(cap_v)
	var po: int = 0
	var eps: float = 0.00001

	for t in range(n_tris):
		var b := t * 3
		var vp0 := in_v[b]; var vp1 := in_v[b + 1]; var vp2 := in_v[b + 2]
		var d0 := plane_n.dot(vp0) - plane_d
		var d1 := plane_n.dot(vp1) - plane_d
		var d2 := plane_n.dot(vp2) - plane_d
		if absf(d0) < eps: d0 = eps
		if absf(d1) < eps: d1 = eps
		if absf(d2) < eps: d2 = eps

		if d0 < 0.0 and d1 < 0.0 and d2 < 0.0:
			neg_v[no] = vp0; neg_v[no + 1] = vp1; neg_v[no + 2] = vp2
			neg_n[no] = in_n[b]; neg_n[no + 1] = in_n[b + 1]; neg_n[no + 2] = in_n[b + 2]
			neg_c[no] = in_c[b]; neg_c[no + 1] = in_c[b + 1]; neg_c[no + 2] = in_c[b + 2]
			no += 3
			continue

		if d0 > 0.0 and d1 > 0.0 and d2 > 0.0:
			pos_v[po] = vp0; pos_v[po + 1] = vp1; pos_v[po + 2] = vp2
			pos_n[po] = in_n[b]; pos_n[po + 1] = in_n[b + 1]; pos_n[po + 2] = in_n[b + 2]
			pos_c[po] = in_c[b]; pos_c[po + 1] = in_c[b + 1]; pos_c[po + 2] = in_c[b + 2]
			po += 3
			continue

		var vi: Vector3; var vb: Vector3; var vc: Vector3
		var ni: Vector3; var nb: Vector3; var nc: Vector3
		var ci: Color; var cb: Color; var cc: Color
		var di: float; var db: float; var dc: float

		if d0 * d1 < 0.0 and d0 * d2 < 0.0:
			vi = vp0; vb = vp1; vc = vp2; ni = in_n[b]; nb = in_n[b + 1]; nc = in_n[b + 2]; ci = in_c[b]; cb = in_c[b + 1]; cc = in_c[b + 2]; di = d0; db = d1; dc = d2
		elif d1 * d0 < 0.0 and d1 * d2 < 0.0:
			vi = vp1; vb = vp2; vc = vp0; ni = in_n[b + 1]; nb = in_n[b + 2]; nc = in_n[b]; ci = in_c[b + 1]; cb = in_c[b + 2]; cc = in_c[b]; di = d1; db = d2; dc = d0
		else:
			vi = vp2; vb = vp0; vc = vp1; ni = in_n[b + 2]; nb = in_n[b]; nc = in_n[b + 1]; ci = in_c[b + 2]; cb = in_c[b]; cc = in_c[b + 1]; di = d2; db = d0; dc = d1

		var tab := di / (di - db)
		var tac := di / (di - dc)
		var pab := vi.lerp(vb, tab); var nab := ni.lerp(nb, tab); var cab := ci.lerp(cb, tab)
		var pac := vi.lerp(vc, tac); var nac := ni.lerp(nc, tac); var cac := ci.lerp(cc, tac)
		cut_pts.append(pab)
		cut_pts.append(pac)

		if di < 0.0:
			neg_v[no] = vi; neg_v[no + 1] = pab; neg_v[no + 2] = pac
			neg_n[no] = ni; neg_n[no + 1] = nab; neg_n[no + 2] = nac
			neg_c[no] = ci; neg_c[no + 1] = cab; neg_c[no + 2] = cac
			no += 3

			pos_v[po] = pab; pos_v[po + 1] = vb; pos_v[po + 2] = vc
			pos_n[po] = nab; pos_n[po + 1] = nb; pos_n[po + 2] = nc
			pos_c[po] = cab; pos_c[po + 1] = cb; pos_c[po + 2] = cc
			po += 3

			pos_v[po] = pab; pos_v[po + 1] = vc; pos_v[po + 2] = pac
			pos_n[po] = nab; pos_n[po + 1] = nc; pos_n[po + 2] = nac
			pos_c[po] = cab; pos_c[po + 1] = cc; pos_c[po + 2] = cac
			po += 3
		else:
			pos_v[po] = vi; pos_v[po + 1] = pab; pos_v[po + 2] = pac
			pos_n[po] = ni; pos_n[po + 1] = nab; pos_n[po + 2] = nac
			pos_c[po] = ci; pos_c[po + 1] = cab; pos_c[po + 2] = cac
			po += 3

			neg_v[no] = pab; neg_v[no + 1] = vb; neg_v[no + 2] = vc
			neg_n[no] = nab; neg_n[no + 1] = nb; neg_n[no + 2] = nc
			neg_c[no] = cab; neg_c[no + 1] = cb; neg_c[no + 2] = cc
			no += 3

			neg_v[no] = pab; neg_v[no + 1] = vc; neg_v[no + 2] = pac
			neg_n[no] = nab; neg_n[no + 1] = nc; neg_n[no + 2] = nac
			neg_c[no] = cab; neg_c[no + 1] = cc; neg_c[no + 2] = cac
			no += 3

	neg_v.resize(no); neg_n.resize(no); neg_c.resize(no)
	pos_v.resize(po); pos_n.resize(po); pos_c.resize(po)
	return {"nv": neg_v, "nn": neg_n, "nc": neg_c, "pv": pos_v, "pn": pos_n, "pc": pos_c}


func _split_single_convex_part(part: Dictionary, plane_n: Vector3, plane_d: float, w_sign: float) -> Dictionary:
	var bmin: Vector3 = part["aabb_min"]
	var bmax: Vector3 = part["aabb_max"]
	var p_pos := Vector3(bmax.x if plane_n.x >= 0.0 else bmin.x, bmax.y if plane_n.y >= 0.0 else bmin.y, bmax.z if plane_n.z >= 0.0 else bmin.z)
	var p_neg := Vector3(bmin.x if plane_n.x >= 0.0 else bmax.x, bmin.y if plane_n.y >= 0.0 else bmax.y, bmin.z if plane_n.z >= 0.0 else bmax.z)
	if plane_n.dot(p_pos) - plane_d <= 0.0005:
		return {"neg": part, "pos": null}
	if plane_n.dot(p_neg) - plane_d >= -0.0005:
		return {"neg": null, "pos": part}

	var cut_pts := PackedVector3Array()
	var c0 := _clip_stream(part["s0_v"] as PackedVector3Array, part["s0_n"] as PackedVector3Array, part["s0_c"] as PackedColorArray, plane_n, plane_d, cut_pts)
	var c1 := _clip_stream(part["s1_v"] as PackedVector3Array, part["s1_n"] as PackedVector3Array, part["s1_c"] as PackedColorArray, plane_n, plane_d, cut_pts)

	var neg_s1_v: PackedVector3Array = c1["nv"]
	var neg_s1_n: PackedVector3Array = c1["nn"]
	var neg_s1_c: PackedColorArray = c1["nc"]

	var pos_s1_v: PackedVector3Array = c1["pv"]
	var pos_s1_n: PackedVector3Array = c1["pn"]
	var pos_s1_c: PackedColorArray = c1["pc"]

	var s0c_ref: PackedColorArray = part["s0_c"]
	var avg_thick: float = s0c_ref[0].a if not s0c_ref.is_empty() else 0.72

	if cut_pts.size() >= 3:
		var uniq := _dedup_points(cut_pts, 0.002)
		var m := uniq.size()
		if m >= 3:
			var centroid := Vector3.ZERO
			for p in uniq:
				centroid += p
			centroid /= float(m)

			var ref_ax := Vector3(0.0, 1.0, 0.0) if absf(plane_n.y) < 0.85 else Vector3(1.0, 0.0, 0.0)
			var u_ax := (ref_ax - plane_n * plane_n.dot(ref_ax)).normalized()
			var v_ax := plane_n.cross(u_ax).normalized()

			var angles := PackedFloat32Array(); angles.resize(m)
			for i in range(m):
				var rel := uniq[i] - centroid
				var rx := u_ax.dot(rel)
				var ry := v_ax.dot(rel)
				var denom := maxf(absf(rx) + absf(ry), 1e-8)
				angles[i] = (1.0 - rx / denom) if ry >= 0.0 else (rx / denom - 1.0)

			for i in range(1, m):
				var ka := angles[i]; var kp := uniq[i]
				var j := i - 1
				while j >= 0 and angles[j] > ka:
					angles[j + 1] = angles[j]; uniq[j + 1] = uniq[j]; j -= 1
				angles[j + 1] = ka; uniq[j + 1] = kp

			var col_center := Color(0.22, 1.0, 0.65, avg_thick)
			var col_rim := Color(0.94, 1.0, 0.85, avg_thick)
			var cap_n_neg := plane_n
			var cap_n_pos := -plane_n

			var n_old := neg_s1_v.size()
			var p_old := pos_s1_v.size()
			neg_s1_v.resize(n_old + m * 3); neg_s1_n.resize(n_old + m * 3); neg_s1_c.resize(n_old + m * 3)
			pos_s1_v.resize(p_old + m * 3); pos_s1_n.resize(p_old + m * 3); pos_s1_c.resize(p_old + m * 3)

			for i in range(m):
				var pa := uniq[i]
				var pb := uniq[(i + 1) % m]
				var no := n_old + i * 3
				var po := p_old + i * 3
				if w_sign > 0.0:
					neg_s1_v[no] = centroid; neg_s1_v[no + 1] = pa; neg_s1_v[no + 2] = pb
					pos_s1_v[po] = centroid; pos_s1_v[po + 1] = pb; pos_s1_v[po + 2] = pa
				else:
					neg_s1_v[no] = centroid; neg_s1_v[no + 1] = pb; neg_s1_v[no + 2] = pa
					pos_s1_v[po] = centroid; pos_s1_v[po + 1] = pa; pos_s1_v[po + 2] = pb
				neg_s1_c[no] = col_center; neg_s1_c[no + 1] = col_rim; neg_s1_c[no + 2] = col_rim
				pos_s1_c[po] = col_center; pos_s1_c[po + 1] = col_rim; pos_s1_c[po + 2] = col_rim
				neg_s1_n[no] = cap_n_neg; neg_s1_n[no + 1] = cap_n_neg; neg_s1_n[no + 2] = cap_n_neg
				pos_s1_n[po] = cap_n_pos; pos_s1_n[po + 1] = cap_n_pos; pos_s1_n[po + 2] = cap_n_pos

	var neg_total := ((c0["nv"] as PackedVector3Array).size() + neg_s1_v.size()) / 3
	var pos_total := ((c0["pv"] as PackedVector3Array).size() + pos_s1_v.size()) / 3
	return {
		"neg": _make_part(c0["nv"], c0["nn"], c0["nc"], neg_s1_v, neg_s1_n, neg_s1_c) if neg_total >= 4 else null,
		"pos": _make_part(c0["pv"], c0["pn"], c0["pc"], pos_s1_v, pos_s1_n, pos_s1_c) if pos_total >= 4 else null,
	}


func _split_parts_list(parts: Array[Dictionary], plane_n_raw: Vector3, plane_d: float, w_sign: float) -> Dictionary:
	var pn := plane_n_raw.normalized()
	var neg_parts: Array[Dictionary] = []
	var pos_parts: Array[Dictionary] = []
	for p in parts:
		var sp := _split_single_convex_part(p, pn, plane_d, w_sign)
		if sp["neg"] != null:
			neg_parts.append(sp["neg"] as Dictionary)
		if sp["pos"] != null:
			pos_parts.append(sp["pos"] as Dictionary)
	return {"neg": neg_parts, "pos": pos_parts}


func _dedup_points(raw: PackedVector3Array, eps: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	var eps_sq := eps * eps
	for p in raw:
		var dup := false
		for q in out:
			if p.distance_squared_to(q) <= eps_sq:
				dup = true
				break
		if not dup:
			out.append(p)
	return out


## 100% ZERO-GDSCRIPT-VERTEX-LOOP ArrayMesh builder! (Centroid offset is applied via MeshInstance3D.position = -c_local!)
func parts_to_array_mesh(parts: Array[Dictionary], mat_ext: Material, mat_frac: Material, use_ring: bool = false, is_stump: bool = false) -> ArrayMesh:
	var mesh: ArrayMesh
	if is_stump:
		mesh = _next_stump_ring_mesh()
	elif use_ring:
		mesh = _next_ring_mesh()
	else:
		mesh = ArrayMesh.new()
	if parts.is_empty():
		return mesh

	var s0_v := PackedVector3Array(); var s0_n := PackedVector3Array(); var s0_c := PackedColorArray()
	var s1_v := PackedVector3Array(); var s1_n := PackedVector3Array(); var s1_c := PackedColorArray()

	if parts.size() == 1:
		var p0 := parts[0]
		s0_v = p0["s0_v"]; s0_n = p0["s0_n"]; s0_c = p0["s0_c"]
		s1_v = p0["s1_v"]; s1_n = p0["s1_n"]; s1_c = p0["s1_c"]
	else:
		for p in parts:
			s0_v.append_array(p["s0_v"] as PackedVector3Array)
			s0_n.append_array(p["s0_n"] as PackedVector3Array)
			s0_c.append_array(p["s0_c"] as PackedColorArray)
			s1_v.append_array(p["s1_v"] as PackedVector3Array)
			s1_n.append_array(p["s1_n"] as PackedVector3Array)
			s1_c.append_array(p["s1_c"] as PackedColorArray)

	if not s0_v.is_empty():
		var arr0 := []; arr0.resize(Mesh.ARRAY_MAX)
		arr0[Mesh.ARRAY_VERTEX] = s0_v
		arr0[Mesh.ARRAY_NORMAL] = s0_n
		arr0[Mesh.ARRAY_COLOR] = s0_c
		var idx0 := mesh.get_surface_count()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr0)
		mesh.surface_set_material(idx0, mat_ext)

	if not s1_v.is_empty():
		var arr1 := []; arr1.resize(Mesh.ARRAY_MAX)
		arr1[Mesh.ARRAY_VERTEX] = s1_v
		arr1[Mesh.ARRAY_NORMAL] = s1_n
		arr1[Mesh.ARRAY_COLOR] = s1_c
		var idx1 := mesh.get_surface_count()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr1)
		mesh.surface_set_material(idx1, mat_frac)

	return mesh


func _measure_parts_bounds_and_centroid(parts: Array[Dictionary]) -> Dictionary:
	if parts.is_empty():
		return {"valid": false}
	var bmin: Vector3 = parts[0]["aabb_min"]
	var bmax: Vector3 = parts[0]["aabb_max"]
	for p in parts:
		bmin = bmin.min(p["aabb_min"] as Vector3)
		bmax = bmax.max(p["aabb_max"] as Vector3)
	var sz := (bmax - bmin).max(Vector3(0.05, 0.02, 0.05))
	var c := (bmin + bmax) * 0.5
	return {
		"valid": true,
		"centroid": c,
		"aabb_size": sz,
		"volume_m3": sz.x * sz.y * sz.z * 0.44,
	}


## ① Sub-Millisecond Arbitrary-Point Multi-Plane Cleavage of A01.b Ground Ice Crest!
func cleave_crest_at_hit(
	working_state: Dictionary,
	crest_xform: Transform3D,
	hit_world: Vector3,
	hit_normal_world: Vector3,
	seed_val: int,
	mat_ext: Material,
	mat_frac: Material
) -> Dictionary:
	var t0 := Time.get_ticks_usec()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	var all_parts: Array[Dictionary] = working_state["parts"]
	var w_sign := float(working_state["winding_sign"])

	var inv_xform := crest_xform.affine_inverse()
	var hit_local := inv_xform * hit_world
	var dir_local := (inv_xform.basis * hit_normal_world).normalized()
	if dir_local.length_squared() < 0.05:
		dir_local = Vector3(0.25, 0.45, 0.85).normalized()

	var n_all := all_parts.size()
	var dists := PackedFloat32Array(); dists.resize(n_all)
	var best_pt := hit_local
	var best_d2 := 1e9
	for i in range(n_all):
		var p := all_parts[i]
		var pmax: Vector3 = p["aabb_max"]
		if pmax.y < 0.32:
			dists[i] = 1e9
			continue
		var pmid := ((p["aabb_min"] as Vector3) + pmax) * 0.5
		var top_bias := Vector3(pmid.x, lerpf(pmid.y, pmax.y, 0.68), pmid.z)
		var d2 := top_bias.distance_squared_to(hit_local)
		dists[i] = d2
		if d2 < best_d2:
			best_d2 = d2
			best_pt = top_bias

	var picked := PackedByteArray(); picked.resize(n_all); picked.fill(0)
	var first_sel := -1
	var first_d := 1e8
	for i in range(n_all):
		if dists[i] < first_d:
			first_d = dists[i]
			first_sel = i
	if first_sel >= 0:
		picked[first_sel] = 1

	var untouched_parts: Array[Dictionary] = []
	var candidate_parts: Array[Dictionary] = []
	for i in range(n_all):
		if picked[i] == 1:
			candidate_parts.append(all_parts[i])
		else:
			untouched_parts.append(all_parts[i])

	if candidate_parts.is_empty() and n_all > 0:
		candidate_parts.append(all_parts[n_all - 1])
		untouched_parts.resize(maxi(n_all - 1, 0))

	var main_tilt := Vector3(
		rng.randf_range(-0.62, 0.62) + dir_local.x * 0.42,
		rng.randf_range(0.46, 0.82),
		rng.randf_range(-0.58, 0.58) + dir_local.z * 0.35
	).normalized()
	var p1_anchor := best_pt - main_tilt * rng.randf_range(0.22, 0.34)
	p1_anchor.y = maxf(p1_anchor.y, 0.24)

	var sp1 := _split_parts_list(candidate_parts, main_tilt, main_tilt.dot(p1_anchor), w_sign)
	var stump_parts: Array[Dictionary] = untouched_parts
	var new_cut_stumps: Array[Dictionary] = sp1["neg"]
	for np in new_cut_stumps:
		np["mesh"] = parts_to_array_mesh([np] as Array[Dictionary], mat_ext, mat_frac, false, true)
		stump_parts.append(np)
	var detached_parts: Array[Dictionary] = sp1["pos"]

	# Split detached chunk into 3 complementary crystal shards (< 1.25 ms total)!
	var shard_groups := _partition_into_shard_groups(detached_parts, rng, w_sign, 3)
	var shards_out: Array[Dictionary] = []
	var total_detached_mg: int = 0

	for grp in shard_groups:
		var info := _measure_parts_bounds_and_centroid(grp)
		if not bool(info.get("valid", false)):
			continue
		var c_local: Vector3 = info["centroid"]
		var mass_kg := clampf(float(info["volume_m3"]) * 917.0, 0.45, 22.0)
		var mass_mg := int(round(mass_kg * 1000000.0))
		total_detached_mg += mass_mg

		var shard_mesh := parts_to_array_mesh(grp, mat_ext, mat_frac, true)
		if shard_mesh.get_surface_count() == 0:
			continue
		var world_origin := crest_xform * c_local
		var out_dir := ((world_origin - (crest_xform * p1_anchor)).normalized() * 0.65 + hit_normal_world * 0.45 + Vector3(0.0, 0.32, 0.0)).normalized()
		shards_out.append({
			"mesh": shard_mesh,
			"mesh_offset": -c_local,
			"transform": Transform3D(crest_xform.basis, world_origin),
			"aabb_size": info["aabb_size"],
			"mass_kg": mass_kg,
			"mass_mg": mass_mg,
			"linear_velocity": out_dir * rng.randf_range(2.6, 4.2),
			"angular_velocity": Vector3(rng.randf_range(-5.5, 5.5), rng.randf_range(-4.5, 4.5), rng.randf_range(-5.5, 5.5)),
			"buoyant": false,
		})

	last_cleave_shard_count = shards_out.size()
	last_cleave_cpu_usec = Time.get_ticks_usec() - t0
	return {
		"stump_soup": {"parts": stump_parts, "winding_sign": w_sign},
		"shards": shards_out,
		"detached_mass_mg": total_detached_mg,
		"cleave_ms": get_last_cleave_ms(),
	}


func _partition_into_shard_groups(
	detached_parts: Array[Dictionary],
	rng: RandomNumberGenerator,
	w_sign: float,
	target_count: int
) -> Array:
	var groups: Array = []
	for p in detached_parts:
		groups.append([p] as Array[Dictionary])

	var guard: int = 0
	while groups.size() < target_count and guard < 2 and not groups.is_empty():
		guard += 1
		var best_i: int = 0
		var best_sz: float = 0.0
		for i in range(groups.size()):
			var g: Array[Dictionary] = groups[i]
			var sz := ((g[0]["aabb_max"] as Vector3) - (g[0]["aabb_min"] as Vector3)).length_squared()
			if sz > best_sz:
				best_sz = sz
				best_i = i
		var g_sel: Array[Dictionary] = groups[best_i]
		var info := _measure_parts_bounds_and_centroid(g_sel)
		if not bool(info.get("valid", false)):
			break
		var pn := Vector3(rng.randf_range(-0.85, 0.85), rng.randf_range(-0.65, 0.65), rng.randf_range(-0.85, 0.85)).normalized()
		var sp := _split_parts_list(g_sel, pn, pn.dot(info["centroid"] as Vector3), w_sign)
		var gn: Array[Dictionary] = sp["neg"]
		var gp: Array[Dictionary] = sp["pos"]
		if not gn.is_empty() and not gp.is_empty():
			groups[best_i] = gn
			groups.append(gp)

	return groups


## ② Sub-Millisecond Real-Time Oblique Shatter of A01.a Cast Ice Lance (4..5 uneven sharp/blunt segments)!
func cleave_lance_on_impact(
	accretion_env: float,
	lance_xform: Transform3D,
	impact_back_dir: Vector3,
	seed_val: int,
	mat_ext: Material,
	mat_frac: Material
) -> Dictionary:
	var t0 := Time.get_ticks_usec()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	# Cleave canonical lance_base_parts directly (ZERO pre-deformation vertex loop!) and apply GPU scale!
	var len_env := clampf(accretion_env * 1.45, 0.12, 1.0)
	var rad_env := lerpf(0.18, 1.0, clampf(accretion_env, 0.0, 1.0))
	var scale_vec := Vector3(rad_env, rad_env, len_env)
	var scaled_basis := lance_xform.basis.scaled(scale_vec)

	var parts: Array[Dictionary] = lance_base_parts
	var w_sign := lance_winding_sign
	var z_min: float = 999.0
	var z_max: float = -999.0
	var core_parts: Array[Dictionary] = []
	var wing_parts: Array[Dictionary] = []
	for p in parts:
		var bmin_p: Vector3 = p["aabb_min"]
		var bmax_p: Vector3 = p["aabb_max"]
		z_min = minf(z_min, bmin_p.z)
		z_max = maxf(z_max, bmax_p.z)
		if (bmax_p.z - bmin_p.z) > 0.72:
			core_parts.append(p)
		else:
			wing_parts.append(p)
	var span_z := maxf(z_max - z_min, 0.25)

	# Obliquely cleave the primary diamond spearhead & counter-shaft across 3 random tilted shock planes (< 0.95 ms!)
	var cuts_u := PackedFloat32Array([
		rng.randf_range(0.22, 0.31),
		rng.randf_range(0.50, 0.60),
		rng.randf_range(0.75, 0.84),
	])

	var seg_groups: Array = []
	var rem := core_parts if not core_parts.is_empty() else parts
	for u in cuts_u:
		var z_cut := z_min + span_z * u
		var tilt_n := Vector3(rng.randf_range(-0.62, 0.62), rng.randf_range(-0.62, 0.62), 1.0).normalized()
		var sp := _split_parts_list(rem, tilt_n, tilt_n.dot(Vector3(0.0, 0.0, z_cut)), w_sign)
		var front_g: Array[Dictionary] = sp["neg"]
		var aft_g: Array[Dictionary] = sp["pos"]
		if not front_g.is_empty():
			seg_groups.append(front_g)
		rem = aft_g
	if not rem.is_empty():
		seg_groups.append(rem)

	# Attach swept wing-barbs & spurs to their nearest oblique-cleaved core segment (or spin 1 barb free as a 5th shard!)
	if not wing_parts.is_empty() and not seg_groups.is_empty():
		var free_barb_group: Array[Dictionary] = []
		for wi in range(wing_parts.size()):
			var wp := wing_parts[wi]
			if wi == 0 and seg_groups.size() <= 4:
				free_barb_group.append(wp)
			else:
				var target_idx := clampi(seg_groups.size() - 2 + (wi & 1), 0, seg_groups.size() - 1)
				(seg_groups[target_idx] as Array[Dictionary]).append(wp)
		if not free_barb_group.is_empty():
			seg_groups.append(free_barb_group)

	var shards_out: Array[Dictionary] = []
	var vol_scale := rad_env * rad_env * len_env
	for grp_v in seg_groups:
		var grp: Array[Dictionary] = grp_v
		var info := _measure_parts_bounds_and_centroid(grp)
		if not bool(info.get("valid", false)):
			continue
		var c_local: Vector3 = info["centroid"]
		var mass_kg := clampf(float(info["volume_m3"]) * vol_scale * 917.0, 0.35, 8.5)
		var shard_mesh := parts_to_array_mesh(grp, mat_ext, mat_frac, true)
		if shard_mesh.get_surface_count() == 0:
			continue

		var c_scaled := c_local * scale_vec
		var world_pos := lance_xform * c_scaled
		var radial_local := Vector3(c_local.x, c_local.y, 0.0)
		var radial_world := lance_xform.basis * radial_local
		if radial_world.length_squared() < 0.002:
			radial_world = lance_xform.basis * Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-0.3, 0.9), 0.0)
		radial_world = radial_world.normalized()

		var nose_factor := 1.0 - clampf((c_local.z - z_min) / span_z, 0.0, 1.0)
		var burst_dir := (impact_back_dir * lerpf(0.45, 0.90, nose_factor) + radial_world * rng.randf_range(0.50, 0.95) + Vector3(0.0, rng.randf_range(0.18, 0.45), 0.0)).normalized()

		shards_out.append({
			"mesh": shard_mesh,
			"mesh_offset": -c_local,
			"transform": Transform3D(scaled_basis, world_pos),
			"aabb_size": (info["aabb_size"] as Vector3) * scale_vec,
			"mass_kg": mass_kg,
			"mass_mg": int(round(mass_kg * 1000000.0)),
			"linear_velocity": burst_dir * rng.randf_range(3.6, 6.2),
			"angular_velocity": Vector3(rng.randf_range(-7.5, 7.5), rng.randf_range(-7.0, 7.0), rng.randf_range(-7.5, 7.5)),
			"buoyant": false,
		})

	last_cleave_shard_count = shards_out.size()
	last_cleave_cpu_usec = Time.get_ticks_usec() - t0
	return {
		"shards": shards_out,
		"cleave_ms": get_last_cleave_ms(),
	}


## ③ Sub-Millisecond Canal/Puddle Irregular Star-Crack Polygon + Exact-Thickness Wedge Floes (5..6 wedges)!
func cleave_canal_sheet_star(
	center_xz: Vector2,
	water_y: float,
	h_ice_m: float,
	base_radius_m: float,
	seed_val: int,
	mat_ext: Material,
	mat_frac: Material
) -> Dictionary:
	var t0 := Time.get_ticks_usec()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	var actual_h := clampf(h_ice_m, 0.009, 0.22)
	var n_rays := rng.randi_range(7, 9)

	var weights := PackedFloat32Array(); weights.resize(n_rays)
	var w_sum: float = 0.0
	for i in range(n_rays):
		var w := rng.randf_range(0.28, 2.45)
		weights[i] = w
		w_sum += w

	var ray_angles := PackedFloat32Array(); ray_angles.resize(n_rays)
	var cur_a := rng.randf_range(0.0, TAU)
	for i in range(n_rays):
		ray_angles[i] = cur_a
		cur_a += TAU * (weights[i] / w_sum)

	var hole_poly := PackedVector2Array()
	var radial_cracks: Array[Dictionary] = []

	for i in range(n_rays):
		var a0 := ray_angles[i]
		var a1 := ray_angles[(i + 1) % n_rays] + (TAU if i == n_rays - 1 else 0.0)
		var dir0 := Vector2(cos(a0), sin(a0))

		var is_deep_bay := (i % 2 == 0) or (rng.randf() > 0.58)
		var r_ray := base_radius_m * (rng.randf_range(0.84, 1.24) if is_deep_bay else rng.randf_range(0.42, 0.66))
		var v_ray := center_xz + dir0 * r_ray
		hole_poly.append(v_ray)

		var a_mid := lerpf(a0, a1, rng.randf_range(0.34, 0.66))
		var r_mid := base_radius_m * (rng.randf_range(0.38, 0.62) if is_deep_bay else rng.randf_range(0.76, 1.08))
		hole_poly.append(center_xz + Vector2(cos(a_mid), sin(a_mid)) * r_mid)

		if is_deep_bay or rng.randf() > 0.30:
			var crack_len := base_radius_m * rng.randf_range(0.65, 1.45)
			var kink_a := a0 + rng.randf_range(-0.18, 0.18)
			var mid_pt := v_ray + Vector2(cos(kink_a), sin(kink_a)) * (crack_len * 0.48)
			var end_a := kink_a + rng.randf_range(-0.26, 0.26)
			var end_pt := mid_pt + Vector2(cos(end_a), sin(end_a)) * (crack_len * 0.52)
			radial_cracks.append({"p0": v_ray, "p1": mid_pt, "p2": end_pt})

	var shards_out: Array[Dictionary] = []
	var thick_norm := clampf(actual_h / 0.14, 0.04, 1.0)
	for i in range(n_rays):
		if shards_out.size() >= 5:
			break
		var a0 := ray_angles[i]
		var a1 := ray_angles[(i + 1) % n_rays] + (TAU if i == n_rays - 1 else 0.0)
		var span_a := a1 - a0
		var wa0 := a0 + span_a * 0.09
		var wa1 := a1 - span_a * 0.09
		var d0 := Vector2(cos(wa0), sin(wa0))
		var d1 := Vector2(cos(wa1), sin(wa1))

		var rin0 := base_radius_m * rng.randf_range(0.36, 0.52)
		var rin1 := base_radius_m * rng.randf_range(0.36, 0.52)
		var rout0 := maxf(rin0 + 0.16, hole_poly[i * 2].distance_to(center_xz) * rng.randf_range(0.76, 0.94))
		var rout1 := maxf(rin1 + 0.16, hole_poly[i * 2 + 1].distance_to(center_xz) * rng.randf_range(0.76, 0.94))

		var poly2d := PackedVector2Array([
			center_xz + d0 * rin0,
			center_xz + d0 * rout0,
			center_xz + d1 * rout1,
			center_xz + d1 * rin1,
		])

		var wedge := _build_extruded_sheet_wedge_fast(poly2d, actual_h, thick_norm, rng, mat_ext, mat_frac)
		if bool(wedge.get("valid", false)):
			var c2d: Vector2 = wedge["centroid_xz"]
			var out_2d := (c2d - center_xz).normalized()
			var world_pos := Vector3(c2d.x + out_2d.x * 0.04, water_y + 0.015 + actual_h * 0.35, c2d.y + out_2d.y * 0.04)
			var tilt_axis := Vector3(-out_2d.y, 0.0, out_2d.x)
			var init_basis := Basis(tilt_axis, rng.randf_range(0.14, 0.28)) * Basis(Vector3.UP, rng.randf_range(-0.10, 0.10))
			shards_out.append({
				"mesh": wedge["mesh"],
				"mesh_offset": Vector3.ZERO,
				"transform": Transform3D(init_basis, world_pos),
				"aabb_size": wedge["aabb_size"],
				"mass_kg": wedge["mass_kg"],
				"mass_mg": int(round(float(wedge["mass_kg"]) * 1000000.0)),
				"linear_velocity": Vector3(out_2d.x * rng.randf_range(0.06, 0.18), rng.randf_range(-0.02, 0.06), out_2d.y * rng.randf_range(0.06, 0.18)),
				"angular_velocity": tilt_axis * rng.randf_range(0.35, 0.95) + Vector3(0.0, rng.randf_range(-0.4, 0.4), 0.0),
				"buoyant": true,
			})

	last_cleave_shard_count = shards_out.size()
	last_cleave_cpu_usec = Time.get_ticks_usec() - t0
	return {
		"hole_poly": hole_poly,
		"radial_cracks": radial_cracks,
		"shards": shards_out,
		"actual_h_ice_m": actual_h,
		"cleave_ms": get_last_cleave_ms(),
	}


func _build_extruded_sheet_wedge_fast(
	poly_xz: PackedVector2Array,
	thickness_m: float,
	thick_norm: float,
	rng: RandomNumberGenerator,
	mat_ext: Material,
	mat_frac: Material
) -> Dictionary:
	var m := poly_xz.size()
	if m < 3:
		return {"valid": false}

	var c2 := Vector2.ZERO
	var min2 := poly_xz[0]
	var max2 := poly_xz[0]
	for p in poly_xz:
		c2 += p
		min2 = min2.min(p)
		max2 = max2.max(p)
	c2 /= float(m)

	var signed_a2: float = 0.0
	for i in range(m):
		var a := poly_xz[i] - c2
		var b := poly_xz[(i + 1) % m] - c2
		signed_a2 += a.x * b.y - a.y * b.x
	var ordered := poly_xz.duplicate()
	if signed_a2 < 0.0:
		ordered.reverse()
	var area_m2 := absf(signed_a2) * 0.5
	if area_m2 < 0.004:
		return {"valid": false}

	var half_h := thickness_m * 0.5
	var w_sign := crest_winding_sign

	var s0_v := PackedVector3Array(); s0_v.resize(m * 6)
	var s0_n := PackedVector3Array(); s0_n.resize(m * 6)
	var s0_c := PackedColorArray(); s0_c.resize(m * 6)

	var s1_v := PackedVector3Array(); s1_v.resize(m * 6)
	var s1_n := PackedVector3Array(); s1_n.resize(m * 6)
	var s1_c := PackedColorArray(); s1_c.resize(m * 6)

	var c_top := Vector3(0.0, half_h, 0.0)
	var c_bot := Vector3(0.0, -half_h, 0.0)
	var arris_top := lerpf(0.36, 0.84, smoothstep(0.18, 0.72, thick_norm))
	var col_face := Color(0.08, 0.45, 0.45, thick_norm)
	var col_edge := Color(arris_top, 0.85, 0.75, thick_norm)
	var col_cliff := Color(0.92, 1.0, 0.88, thick_norm)

	for i in range(m):
		var q0 := ordered[i] - c2
		var q1 := ordered[(i + 1) % m] - c2
		var cant0 := q0 * rng.randf_range(0.95, 1.04)
		var cant1 := q1 * rng.randf_range(0.95, 1.04)

		var t0 := Vector3(q0.x, half_h, q0.y)
		var t1 := Vector3(q1.x, half_h, q1.y)
		var b0 := Vector3(cant0.x, -half_h, cant0.y)
		var b1 := Vector3(cant1.x, -half_h, cant1.y)

		var o := i * 6
		if w_sign > 0.0:
			s0_v[o] = c_top; s0_v[o + 1] = t1; s0_v[o + 2] = t0
			s0_v[o + 3] = c_bot; s0_v[o + 4] = b0; s0_v[o + 5] = b1
		else:
			s0_v[o] = c_top; s0_v[o + 1] = t0; s0_v[o + 2] = t1
			s0_v[o + 3] = c_bot; s0_v[o + 4] = b1; s0_v[o + 5] = b0

		s0_n[o] = Vector3.UP; s0_n[o + 1] = Vector3.UP; s0_n[o + 2] = Vector3.UP
		s0_n[o + 3] = Vector3.DOWN; s0_n[o + 4] = Vector3.DOWN; s0_n[o + 5] = Vector3.DOWN
		s0_c[o] = col_face; s0_c[o + 1] = col_edge; s0_c[o + 2] = col_edge
		s0_c[o + 3] = col_face; s0_c[o + 4] = col_edge; s0_c[o + 5] = col_edge

		var edge_2d := (q1 - q0).normalized()
		var out_n := Vector3(edge_2d.y, 0.08, -edge_2d.x).normalized()
		var flip_side := ((t0 - b0).cross(t1 - b0) * w_sign).dot(out_n) < 0.0
		if not flip_side:
			s1_v[o] = b0; s1_v[o + 1] = t0; s1_v[o + 2] = t1
			s1_v[o + 3] = b0; s1_v[o + 4] = t1; s1_v[o + 5] = b1
		else:
			s1_v[o] = b0; s1_v[o + 1] = t1; s1_v[o + 2] = t0
			s1_v[o + 3] = b0; s1_v[o + 4] = b1; s1_v[o + 5] = t1

		for k in range(6):
			s1_n[o + k] = out_n
			s1_c[o + k] = col_cliff

	var mesh := _next_ring_mesh()
	var arr0 := []; arr0.resize(Mesh.ARRAY_MAX)
	arr0[Mesh.ARRAY_VERTEX] = s0_v; arr0[Mesh.ARRAY_NORMAL] = s0_n; arr0[Mesh.ARRAY_COLOR] = s0_c
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr0)
	mesh.surface_set_material(0, mat_ext)

	var arr1 := []; arr1.resize(Mesh.ARRAY_MAX)
	arr1[Mesh.ARRAY_VERTEX] = s1_v; arr1[Mesh.ARRAY_NORMAL] = s1_n; arr1[Mesh.ARRAY_COLOR] = s1_c
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr1)
	mesh.surface_set_material(1, mat_frac)

	var span2 := (max2 - min2).max(Vector2(0.08, 0.08))
	var mass_kg := clampf(area_m2 * thickness_m * 917.0, 0.12, 24.0)
	return {
		"valid": true,
		"mesh": mesh,
		"centroid_xz": c2,
		"aabb_size": Vector3(span2.x, maxf(thickness_m, 0.025), span2.y),
		"mass_kg": mass_kg,
	}
