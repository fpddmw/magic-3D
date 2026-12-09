extends RefCounted
## Join static geometry by material and baked atlas slice. Each source UV2 is
## transformed with the native lightmapper's rectangle. Probes and EXRs stay shared.

enum FloorUnit { NONE, SOLID, BROKEN_EDGE }

static func empty_surface() -> Array:
	var surface := []
	surface.resize(Mesh.ARRAY_MAX)
	surface[Mesh.ARRAY_VERTEX] = PackedVector3Array()
	surface[Mesh.ARRAY_NORMAL] = PackedVector3Array()
	surface[Mesh.ARRAY_TANGENT] = PackedFloat32Array()
	surface[Mesh.ARRAY_COLOR] = PackedColorArray()
	surface[Mesh.ARRAY_TEX_UV] = PackedVector2Array()
	surface[Mesh.ARRAY_TEX_UV2] = PackedVector2Array()
	surface[Mesh.ARRAY_INDEX] = PackedInt32Array()
	return surface


static func append_surface(dest: Array, source: Array, xf: Transform3D, rect: Rect2, floor_unit: FloorUnit) -> int:
	var offset: int = dest[Mesh.ARRAY_VERTEX].size()
	var vertices: PackedVector3Array = source[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = source[Mesh.ARRAY_NORMAL]
	var tangents: PackedFloat32Array = source[Mesh.ARRAY_TANGENT]
	var uv2: PackedVector2Array = source[Mesh.ARRAY_TEX_UV2]
	var indices: PackedInt32Array = source[Mesh.ARRAY_INDEX]
	if floor_unit != FloorUnit.NONE:
		indices = exposed_floor_indices(vertices, indices, floor_unit == FloorUnit.BROKEN_EDGE)
	# Kit modules have rigid transforms (including all four floor orientations).
	for i in vertices.size():
		normals[i] = xf.basis * normals[i]
		var t := xf.basis * Vector3(tangents[4*i], tangents[4*i+1], tangents[4*i+2])
		tangents[4*i] = t.x
		tangents[4*i+1] = t.y
		tangents[4*i+2] = t.z
		uv2[i] = rect.position + uv2[i] * rect.size
	for i in indices.size():
		indices[i] += offset
	dest[Mesh.ARRAY_VERTEX].append_array(xf * vertices)
	dest[Mesh.ARRAY_NORMAL].append_array(normals)
	dest[Mesh.ARRAY_TANGENT].append_array(tangents)
	dest[Mesh.ARRAY_TEX_UV2].append_array(uv2)
	dest[Mesh.ARRAY_INDEX].append_array(indices)
	for slot in [Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV]:
		dest[slot].append_array(source[slot])
	return indices.size()


static func exposed_floor_indices(points: PackedVector3Array, indices: PackedInt32Array, broken: bool) -> PackedInt32Array:
	# The GLB's continuous backing occupies [-2,2] in X/Z from -0.245 to
	# -0.112 m. Mortar extends it to -0.016 m except in the broken pocket.
	# Keep every contact face on the envelope and protect the exposed recess.
	var exterior := PackedInt32Array()
	for i in range(0, indices.size(), 3):
		var a := points[indices[i]]
		var b := points[indices[i+1]]
		var c := points[indices[i+2]]
		var low := a.min(b).min(c)
		var high := a.max(b).max(c)
		var reaches_pocket := broken and high.x >= -0.98 and low.x <= 0.72 and high.z >= 0.96 and low.z <= 1.94
		var ceiling := -0.112 if reaches_pocket else -0.016
		var buried := low.x > -1.9999 and high.x < 1.9999 and low.z > -1.9999 and high.z < 1.9999
		buried = buried and low.y > -0.2449 and high.y < ceiling - 0.0001
		if not buried:
			exterior.append(indices[i])
			exterior.append(indices[i+1])
			exterior.append(indices[i+2])
	return exterior


static func depth_mesh(source: Array) -> ArrayMesh:
	# The depth passes need positions only. Weld UV seams and hard normals while
	# retaining the exact index sequence of every full-resolution triangle.
	var points: PackedVector3Array = source[Mesh.ARRAY_VERTEX]
	var original: PackedInt32Array = source[Mesh.ARRAY_INDEX]
	var lookup := {}
	var remap := PackedInt32Array()
	var joined := PackedVector3Array()
	remap.resize(points.size())
	for i in points.size():
		var p := points[i]
		if not lookup.has(p):
			lookup[p] = joined.size()
			joined.append(p)
		remap[i] = lookup[p]
	var indexed := PackedInt32Array()
	indexed.resize(original.size())
	for i in original.size():
		indexed[i] = remap[original[i]]
	var depth := []
	depth.resize(Mesh.ARRAY_MAX)
	depth[Mesh.ARRAY_VERTEX] = joined
	depth[Mesh.ARRAY_INDEX] = indexed
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, depth)
	return mesh


static func bind(gi: LightmapGI, masonry: Node3D, original: LightmapGIData) -> LightmapGIData:
	var packed := original.duplicate(false) as LightmapGIData
	var users: Array = original.get("user_data")
	var new_users := []
	var groups := {}
	var original_indices := 0
	var retained_indices := 0
	var submitted_indices := 0
	var inv := masonry.global_transform.affine_inverse()
	for i in range(0, users.size(), 4):
		var part := gi.get_node(users[i]) as MeshInstance3D
		# The standalone doorway is also the live shadow-toggle specimen.
		var source_path := str(users[i])
		if source_path.contains("arch_doorway_ruined"):
			new_users.append_array(users.slice(i, i+4))
			continue
		var floor_unit := FloorUnit.NONE
		if source_path.contains("floor_flagstone_broken_edge"):
			floor_unit = FloorUnit.BROKEN_EDGE
		elif source_path.contains("floor_flagstone_cluster"):
			floor_unit = FloorUnit.SOLID
		var rect: Rect2 = users[i+1]
		var slice: int = users[i+2]
		for s in part.mesh.get_surface_count():
			var mat := part.get_active_material(s)
			# Separate the elevated vault from the floor. A combined AABB stretching
			# from the court to the roof needlessly covers several shadow cascades.
			var tier := "Vault" if source_path.contains("roof_breach_beam") else "Deck"
			var key := "%s_%s_%s" % [mat.resource_path.get_file().get_basename(), slice, tier]
			if not groups.has(key):
				groups[key] = {"array":empty_surface(), "material":mat, "slice":slice}
			var src := part.mesh.surface_get_arrays(s)
			original_indices += part.mesh.surface_get_array_index_len(s)
			retained_indices += append_surface(groups[key].array, src, inv * part.global_transform, rect, floor_unit)
		part.visible = false
	for key in groups:
		var group: Dictionary = groups[key]
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, group.array)
		mesh.surface_set_material(0, group.material)
		mesh.shadow_mesh = depth_mesh(group.array)
		submitted_indices += mesh.surface_get_array_index_len(0)
		var draw := MeshInstance3D.new()
		draw.name = "Baked_" + str(key)
		draw.mesh = mesh
		draw.gi_mode = GeometryInstance3D.GI_MODE_STATIC
		masonry.add_child(draw)
		new_users.append_array([gi.get_path_to(draw), Rect2(0,0,1,1), group.slice, -1])
	assert(retained_indices == submitted_indices)
	packed.set("user_data", new_users)
	packed.set_meta("bake_source", original.resource_path)
	packed.set_meta("source_mesh_count", original.get_user_count())
	packed.set_meta("submitted_batch_triangles", submitted_indices / 3)
	packed.set_meta("buried_floor_triangles_removed", (original_indices - retained_indices) / 3)
	return packed
