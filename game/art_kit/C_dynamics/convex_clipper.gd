class_name ConvexClipper
extends RefCounted
## Convex source extraction, tagged half-space clipping, and cut-face sealing.


static func extract_convex_parts(mesh: Mesh) -> Dictionary:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs_tmp := PackedVector2Array()
	var c0s_tmp := PackedVector4Array()
	var c1s_tmp := PackedVector4Array()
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
		var s_uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV] if arr[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
		var s_c0: PackedFloat32Array = arr[Mesh.ARRAY_CUSTOM0] if arr[Mesh.ARRAY_CUSTOM0] is PackedFloat32Array else PackedFloat32Array()
		var s_c1: PackedFloat32Array = arr[Mesh.ARRAY_CUSTOM1] if arr[Mesh.ARRAY_CUSTOM1] is PackedFloat32Array else PackedFloat32Array()
		var s_idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()

		var tri_count := (s_idx.size() / 3) if not s_idx.is_empty() else (s_verts.size() / 3)
		var slot_byte := clampi(s, 0, 1)
		var has_uvs := not s_uvs.is_empty()
		var has_c0 := s_c0.size() >= s_verts.size() * 4
		var has_c1 := s_c1.size() >= s_verts.size() * 4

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
			if has_uvs:
				uvs_tmp.append(s_uvs[i0] if i0 < s_uvs.size() else Vector2(v0.x, v0.y))
				uvs_tmp.append(s_uvs[i1] if i1 < s_uvs.size() else Vector2(v1.x, v1.y))
				uvs_tmp.append(s_uvs[i2] if i2 < s_uvs.size() else Vector2(v2.x, v2.y))
			else:
				uvs_tmp.append(Vector2.ZERO); uvs_tmp.append(Vector2.ZERO); uvs_tmp.append(Vector2.ZERO)
			if has_c0:
				c0s_tmp.append(Vector4(s_c0[i0 * 4], s_c0[i0 * 4 + 1], s_c0[i0 * 4 + 2], s_c0[i0 * 4 + 3]))
				c0s_tmp.append(Vector4(s_c0[i1 * 4], s_c0[i1 * 4 + 1], s_c0[i1 * 4 + 2], s_c0[i1 * 4 + 3]))
				c0s_tmp.append(Vector4(s_c0[i2 * 4], s_c0[i2 * 4 + 1], s_c0[i2 * 4 + 2], s_c0[i2 * 4 + 3]))
			else:
				c0s_tmp.append(Vector4.ZERO); c0s_tmp.append(Vector4.ZERO); c0s_tmp.append(Vector4.ZERO)
			if has_c1:
				c1s_tmp.append(Vector4(s_c1[i0 * 4], s_c1[i0 * 4 + 1], s_c1[i0 * 4 + 2], s_c1[i0 * 4 + 3]))
				c1s_tmp.append(Vector4(s_c1[i1 * 4], s_c1[i1 * 4 + 1], s_c1[i1 * 4 + 2], s_c1[i1 * 4 + 3]))
				c1s_tmp.append(Vector4(s_c1[i2 * 4], s_c1[i2 * 4 + 1], s_c1[i2 * 4 + 2], s_c1[i2 * 4 + 3]))
			else:
				c1s_tmp.append(Vector4(n0.x, n0.y, n0.z, 1.0))
				c1s_tmp.append(Vector4(n1.x, n1.y, n1.z, 1.0))
				c1s_tmp.append(Vector4(n2.x, n2.y, n2.z, 1.0))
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

		var s0_v := PackedVector3Array(); var s0_n := PackedVector3Array(); var s0_c := PackedColorArray(); var s0_uv := PackedVector2Array(); var s0_c0 := PackedVector4Array(); var s0_c1 := PackedVector4Array()
		var s1_v := PackedVector3Array(); var s1_n := PackedVector3Array(); var s1_c := PackedColorArray(); var s1_uv := PackedVector2Array(); var s1_c0 := PackedVector4Array(); var s1_c1 := PackedVector4Array()
		for idx_q in range(queue.size()):
			var tri := queue[idx_q]
			var sb := tri * 3
			if surf[tri] == 0:
				s0_v.append(verts[sb]); s0_v.append(verts[sb + 1]); s0_v.append(verts[sb + 2])
				s0_n.append(norms[sb]); s0_n.append(norms[sb + 1]); s0_n.append(norms[sb + 2])
				s0_c.append(cols[sb]); s0_c.append(cols[sb + 1]); s0_c.append(cols[sb + 2])
				s0_uv.append(uvs_tmp[sb]); s0_uv.append(uvs_tmp[sb + 1]); s0_uv.append(uvs_tmp[sb + 2])
				s0_c0.append(c0s_tmp[sb]); s0_c0.append(c0s_tmp[sb + 1]); s0_c0.append(c0s_tmp[sb + 2])
				s0_c1.append(c1s_tmp[sb]); s0_c1.append(c1s_tmp[sb + 1]); s0_c1.append(c1s_tmp[sb + 2])
			else:
				s1_v.append(verts[sb]); s1_v.append(verts[sb + 1]); s1_v.append(verts[sb + 2])
				s1_n.append(norms[sb]); s1_n.append(norms[sb + 1]); s1_n.append(norms[sb + 2])
				s1_c.append(cols[sb]); s1_c.append(cols[sb + 1]); s1_c.append(cols[sb + 2])
				s1_uv.append(uvs_tmp[sb]); s1_uv.append(uvs_tmp[sb + 1]); s1_uv.append(uvs_tmp[sb + 2])
				s1_c0.append(c0s_tmp[sb]); s1_c0.append(c0s_tmp[sb + 1]); s1_c0.append(c0s_tmp[sb + 2])
				s1_c1.append(c1s_tmp[sb]); s1_c1.append(c1s_tmp[sb + 1]); s1_c1.append(c1s_tmp[sb + 2])

		parts_out.append(_make_part(s0_v, s0_n, s0_c, s1_v, s1_n, s1_c, s0_uv, s1_uv, s0_c0, s0_c1, s1_c0, s1_c1))

	return {
		"parts": parts_out,
		"winding_sign": winding_sign,
	}


static func _make_part(
	s0_v: PackedVector3Array, s0_n: PackedVector3Array, s0_c: PackedColorArray,
	s1_v: PackedVector3Array, s1_n: PackedVector3Array, s1_c: PackedColorArray,
	s0_uv: PackedVector2Array = PackedVector2Array(), s1_uv: PackedVector2Array = PackedVector2Array(),
	s0_c0: PackedVector4Array = PackedVector4Array(), s0_c1: PackedVector4Array = PackedVector4Array(),
	s1_c0: PackedVector4Array = PackedVector4Array(), s1_c1: PackedVector4Array = PackedVector4Array()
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
		"s0_v": s0_v, "s0_n": s0_n, "s0_c": s0_c, "s0_uv": s0_uv, "s0_c0": s0_c0, "s0_c1": s0_c1,
		"s1_v": s1_v, "s1_n": s1_n, "s1_c": s1_c, "s1_uv": s1_uv, "s1_c0": s1_c0, "s1_c1": s1_c1,
		"tri_count": (n0 + n1) / 3,
		"aabb_min": vmin,
		"aabb_max": vmax,
	}


static func clip_tagged_fracture_component(component: Dictionary, planes: Array[Plane], seam: Plane,
		faces: Array[PackedVector3Array], slots: PackedInt32Array, out_faces: Array[PackedVector3Array],
		out_slots: PackedInt32Array, keep_source_face := true) -> int:
	var bounds: AABB = component.bounds
	var center := bounds.get_center()
	var half := bounds.size * 0.5
	var first_cut := 0
	var severity := -INF
	for i in planes.size():
		var plane := planes[i]
		var distance := plane.distance_to(center)
		var spread := plane.normal.abs().dot(half)
		if distance > spread + 0.00002:
			return 0
		if plane != seam and distance > severity * spread:
			first_cut = i
			severity = distance / maxf(spread, 0.000001)
	faces.assign(component.faces)
	var source_slots: PackedByteArray = component.slots
	var first_cap := faces.size() if keep_source_face else 2
	for i in faces.size():
		slots[i] = i if keep_source_face else source_slots[i]
	var swapped := false
	var read_faces := faces
	var write_faces := out_faces
	var read_slots := slots
	var write_slots := out_slots
	for step in planes.size():
		# Reject most of this particular cluster before subsequent cuts. The
		# original plane index still identifies the cap on the way out.
		var index := first_cut if step == 0 else (step - 1 if step <= first_cut else step)
		var plane := planes[index]
		var spread := plane.normal.abs().dot(half)
		var distance := plane.distance_to(center)
		if distance < -spread - 0.00002:
			continue
		write_faces.clear()
		var edges := PackedVector3Array()
		for i in read_faces.size():
			var face := read_faces[i]
			var inside := 0
			if face.size() == 3:
				inside = int(plane.distance_to(face[0]) <= 0.000002) \
					+ int(plane.distance_to(face[1]) <= 0.000002) + int(plane.distance_to(face[2]) <= 0.000002)
			else:
				for p in face:
					inside += int(plane.distance_to(p) <= 0.000002)
			if inside == 0:
				continue
			if inside < face.size():
				face = Geometry3D.clip_polygon(face, plane)
				if face.size() < 3:
					continue
				if plane != seam:
					var previous := face[face.size() - 1]
					for p in face:
						if absf(plane.distance_to(p)) < 0.00002 and absf(plane.distance_to(previous)) < 0.00002 \
								and previous.distance_squared_to(p) > 0.0000000001:
							edges.append(previous)
							edges.append(p)
						previous = p
			write_slots[write_faces.size()] = read_slots[i]
			write_faces.append(face)
		# Convex shoulder cells share this internal divider. Their two open
		# cross sections coincide, so the assembled stump needs no visible cap.
		if plane != seam:
			_cap_fracture_edges(plane, edges, write_faces, write_slots, component.convex, index + first_cap)
		if write_faces.is_empty():
			return 0
		swapped = not swapped
		read_faces = out_faces if swapped else faces
		write_faces = faces if swapped else out_faces
		read_slots = out_slots if swapped else slots
		write_slots = slots if swapped else out_slots
	return -read_faces.size() if swapped else read_faces.size()


static func _cap_fracture_edges(plane: Plane, edges: PackedVector3Array,
		faces: Array[PackedVector3Array], slots: PackedInt32Array, convex: bool, cap: int) -> void:
	if edges.size() < 6:
		return
	var u := plane.normal.cross(Vector3.UP if absf(plane.normal.y) < 0.85 else Vector3.RIGHT).normalized()
	var v := plane.normal.cross(u)
	if convex:
		var projected := PackedVector2Array()
		for p in edges:
			projected.append(Vector2(u.dot(p), v.dot(p)))
		var border := Geometry2D.convex_hull(projected)
		if border.size() > 3:
			var ring := PackedVector3Array()
			var origin := plane.get_center()
			for i in range(border.size() - 2, -1, -1):
				ring.append(origin + u * border[i].x + v * border[i].y)
			slots[faces.size()] = cap
			faces.append(ring)
		return
	while edges.size() >= 6:
		var ring := PackedVector3Array([edges[0], edges[1]])
		edges.remove_at(0)
		edges.remove_at(0)
		while not ring[0].is_equal_approx(ring[ring.size() - 1]):
			var tail := ring[ring.size() - 1]
			var found := false
			for i in range(0, edges.size(), 2):
				if not tail.is_equal_approx(edges[i]) and not tail.is_equal_approx(edges[i + 1]):
					continue
				ring.append(edges[i + 1] if tail.is_equal_approx(edges[i]) else edges[i])
				edges.remove_at(i)
				edges.remove_at(i)
				found = true
				break
			if not found:
				break
		if ring.size() < 4 or not ring[0].is_equal_approx(ring[ring.size() - 1]):
			continue
		ring.resize(ring.size() - 1)
		var projected := PackedVector2Array()
		for p in ring:
			projected.append(Vector2(u.dot(p), v.dot(p)))
		var positive := false
		var negative := false
		var previous := projected[projected.size() - 1] - projected[projected.size() - 2]
		for i in projected.size():
			var direction := projected[i] - projected[i - 1]
			var cross := previous.cross(direction)
			positive = positive or cross > 0.00000001
			negative = negative or cross < -0.00000001
			if positive and negative:
				break
			previous = direction
		if positive != negative:
			if positive:
				ring.reverse()
			slots[faces.size()] = cap
			faces.append(ring)
			continue
		var triangles := Geometry2D.triangulate_polygon(projected)
		for i in range(0, triangles.size(), 3):
			var a := ring[triangles[i]]
			var b := ring[triangles[i + 1]]
			var c := ring[triangles[i + 2]]
			slots[faces.size()] = cap
			faces.append(PackedVector3Array([a, c, b]) if (b - a).cross(c - a).dot(plane.normal) > 0.0
				else PackedVector3Array([a, b, c]))


## Build a closed convex prism part compatible with _split_parts_list (used by 60° wall/core cleavage).
