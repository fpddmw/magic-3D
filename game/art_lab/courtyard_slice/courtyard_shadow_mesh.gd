extends RefCounted
## Depth-only mesh simplification. The color pass keeps the imported mesh,
## skin, normal map and UVs. Positions and skin weights come from its vertices.
const MAX_OBJECT_ERROR_M := .007

static func simplify(source: Array, max_error_m: float) -> ArrayMesh:
	var import_mesh := ImporterMesh.new()
	var positions: PackedVector3Array = source[Mesh.ARRAY_VERTEX]
	var normals := PackedVector3Array()
	normals.resize(positions.size())
	normals.fill(Vector3.UP)
	# The optimizer needs a normal stream. UV seams and shading normals
	# are not silhouette constraints in the moon's depth-only pass.
	source[Mesh.ARRAY_NORMAL] = normals
	import_mesh.add_surface(Mesh.PRIMITIVE_TRIANGLES, source)
	import_mesh.generate_lods(180., 180., [])
	var kept: PackedInt32Array = source[Mesh.ARRAY_INDEX]
	for j in import_mesh.get_surface_lod_count(0):
		if import_mesh.get_surface_lod_size(0, j) <= max_error_m:
			kept = import_mesh.get_surface_lod_indices(0, j)
	# Godot skins the entire vertex stream of an animated MeshInstance.
	# Reindex the surviving corners so discarded vertices cost no skinning work.
	var remap := PackedInt32Array()
	remap.resize(positions.size())
	remap.fill(-1)
	var compact := PackedVector3Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var weighted := source[Mesh.ARRAY_BONES] != null
	for i in kept.size():
		var idx := kept[i]
		if remap[idx] < 0:
			remap[idx] = compact.size()
			compact.append(positions[idx])
			if weighted:
				bones.append_array(source[Mesh.ARRAY_BONES].slice(4*idx, 4*idx+4))
				weights.append_array(source[Mesh.ARRAY_WEIGHTS].slice(4*idx, 4*idx+4))
		kept[i] = remap[idx]
	source[Mesh.ARRAY_NORMAL] = null
	source[Mesh.ARRAY_VERTEX] = compact
	source[Mesh.ARRAY_INDEX] = kept
	if weighted:
		source[Mesh.ARRAY_BONES] = bones
		source[Mesh.ARRAY_WEIGHTS] = weights
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, source)
	return result

static func bind_actor(actor: Node3D) -> void:
	for part: MeshInstance3D in actor.find_children("*", "MeshInstance3D", true, false):
		if not part.is_visible_in_tree() or part.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
			continue
		if not part.mesh or part.mesh.get_surface_count() != 1 or part.get_blend_shape_count() > 0:
			continue
		var material := part.get_active_material(0) as BaseMaterial3D
		if not material or material.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			continue
		var arrays := part.mesh.surface_get_arrays(0)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var weighted := arrays[Mesh.ARRAY_BONES] != null
		if weighted and arrays[Mesh.ARRAY_BONES].size() != points.size() * 4:
			continue
		var weld := SurfaceTool.new()
		weld.begin(Mesh.PRIMITIVE_TRIANGLES)
		for idx in arrays[Mesh.ARRAY_INDEX]:
			if weighted:
				weld.set_bones(arrays[Mesh.ARRAY_BONES].slice(idx * 4, idx * 4 + 4))
				weld.set_weights(arrays[Mesh.ARRAY_WEIGHTS].slice(idx * 4, idx * 4 + 4))
			weld.add_vertex(points[idx])
		weld.index()
		var proxy := MeshInstance3D.new()
		proxy.name = "MoonSilhouette"
		var scale := part.global_basis.get_scale().abs()
		proxy.mesh = simplify(weld.commit_to_arrays(), MAX_OBJECT_ERROR_M / scale[scale.max_axis_index()])
		proxy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		proxy.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		proxy.layers = part.layers
		part.add_child(proxy)
		if part.skin:
			proxy.skeleton = proxy.get_path_to(part.get_node(part.skeleton))
			proxy.skin = part.skin
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
