extends RefCounted
## Courtyard-only shadow batches. The native bake and camera draws keep their
## original UVs and materials. Only submit faces visible from the light,
## the interior camera path, or the native room reflection probe.
const KitBatch = preload("res://art_lab/kit_bench/baked_masonry.gd")

# Encloses every eye on the continuous 52.5–35 degree camera move.
const EYE_REGION := AABB(Vector3(.8, 10., 8.), Vector3(3., 6.5, 4.4))
var originals := {}
var lightmap: LightmapGI
var full_meshes := {}
var visible_meshes := {}
var interior_active := false
var shadows: Array[MeshInstance3D] = []
var moon_direction := Vector3.ZERO
var active := false
var sheltered_triangles := 0
var roofs: Array[Transform3D] = []
var sheltered_fixtures := {}

func build(masonry: Node3D, moon: DirectionalLight3D, probe: ReflectionProbe, baked: LightmapGI) -> void:
	lightmap = baked
	moon_direction = moon.global_basis.z.normalized()
	# Each closed flagstone eave contains a continuous backing square. A
	# receiver cannot see a deeper caster along a ray already inside that solid.
	for roof: Node3D in masonry.get_children():
		if String(roof.name).begins_with("canopy_"):
			roofs.append(roof.global_transform.affine_inverse())
	var groups := {}
	for part: MeshInstance3D in masonry.find_children("*", "MeshInstance3D", true, false):
		if not part.is_visible_in_tree() or not part.mesh or part.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			continue
		var module: Node3D = part
		while module.get_parent() != masonry:
			module = module.get_parent()
		var label := String(module.name)
		if label.begins_with("arch_doorway_ruined"):
			continue
		var centre := masonry.to_local(part.global_transform * part.mesh.get_aabb().get_center())
		var cell := Vector3i(floori(centre.x / 6.), floori(centre.y / 4.), floori(centre.z / 6.))
		if not groups.has(cell):
			groups[cell] = KitBatch.empty_surface()
		var to_local := masonry.global_transform.affine_inverse() * part.global_transform
		var local_light := (part.global_basis.inverse() * moon_direction).normalized()
		for s in part.mesh.get_surface_count():
			var arrays := part.mesh.surface_get_arrays(s)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var sheltered := cover_masks(part.global_transform * vertices, roofs)
			var target: Array = groups[cell]
			var offset: int = target[Mesh.ARRAY_VERTEX].size()
			target[Mesh.ARRAY_VERTEX].append_array(to_local * vertices)
			for i in range(0,indices.size(),3):
				var a := vertices[indices[i]]
				var b := vertices[indices[i+1]]
				var c := vertices[indices[i+2]]
				if (c-a).cross(b-a).dot(local_light) < -0.000001:
					continue
				if (sheltered[indices[i]] & sheltered[indices[i+1]] & sheltered[indices[i+2]]) != 0:
					sheltered_triangles += 1
					continue
				for j in 3:
					target[Mesh.ARRAY_INDEX].append(offset+indices[i+j])
		originals[part] = part.cast_shadow
	for cell: Vector3i in groups:
		if groups[cell][Mesh.ARRAY_INDEX].is_empty():
			continue
		var caster := MeshInstance3D.new()
		caster.name = "MoonDepth_%d_%d_%d" % [cell.x,cell.y,cell.z]
		caster.mesh = compact_depth(groups[cell])
		caster.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		caster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		masonry.add_child(caster)
		shadows.append(caster)
	set_active(true)
	for part: MeshInstance3D in masonry.find_children("*", "MeshInstance3D", true, false):
		if not part.is_visible_in_tree() or not part.mesh or part.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			continue
		if originals.get(part) == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			continue
		if part.get_parent().name == &"arch_doorway_ruined_Nave":
			continue
		var interior := inside_faces(part, probe.global_transform * probe.origin_offset)
		if interior:
			full_meshes[part] = part.mesh
			visible_meshes[part] = interior
	set_interior(true)

# Weld only referenced positions. Hidden stone courses often contribute many
# source vertices without contributing a single visible shadow triangle.
func compact_depth(arrays: Array) -> ArrayMesh:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX].duplicate()
	var used := {}
	var packed := PackedVector3Array()
	for i in indices.size():
		var p := points[indices[i]]
		if not used.has(p):
			used[p] = packed.size()
			packed.append(p)
		indices[i] = used[p]
	var depth := []
	depth.resize(Mesh.ARRAY_MAX)
	depth[Mesh.ARRAY_VERTEX] = packed
	depth[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,depth)
	return mesh

# A fixed opaque fixture wholly inside one roof shadow cannot change the
# moon depth seen by the room. Animated sheets keep their native policy.
func register_fixture(part: MeshInstance3D) -> void:
	if not part.mesh or part.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
		return
	var box := part.global_transform * part.get_aabb()
	var corners := PackedVector3Array()
	for i in 8:
		corners.append(box.get_endpoint(i))
	var common := -1
	for mask in cover_masks(corners,roofs):
		common &= mask
	if common == 0:
		return
	sheltered_fixtures[part] = part.global_transform
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func update_fixtures() -> void:
	for part: MeshInstance3D in sheltered_fixtures:
		var covered := active and part.global_transform.is_equal_approx(sheltered_fixtures[part])
		var mode := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if covered else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if part.cast_shadow != mode:
			part.cast_shadow = mode

func cover_masks(points: PackedVector3Array, roofs: Array[Transform3D]) -> PackedInt32Array:
	var masks := PackedInt32Array()
	masks.resize(points.size())
	for k in roofs.size():
		var inv := roofs[k]
		var toward_moon := inv.basis * moon_direction
		if toward_moon.y <= .001:
			continue
		for i in points.size():
			var local := inv * points[i]
			var t := (-.18 - local.y) / toward_moon.y
			if t <= .2:
				continue
			var hit := local + t * toward_moon
			# Retreat from the backing edges and allow for the native depth bias.
			if absf(hit.x) < 1.94 and absf(hit.z) < 1.94:
				masks[i] |= 1 << k
	return masks

# Plane support over the entire eye box is exact and conservative. Include
# the probe origin so all six cube faces see the original masonry detail.
func inside_faces(part: MeshInstance3D, probe_eye: Vector3) -> ArrayMesh:
	var out := ArrayMesh.new()
	var centre := EYE_REGION.get_center()
	var extent := EYE_REGION.size * .5
	var any_kept := false
	for surface in part.mesh.get_surface_count():
		var arrays := part.mesh.surface_get_arrays(surface)
		var world: PackedVector3Array = part.global_transform * arrays[Mesh.ARRAY_VERTEX]
		var ids: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var keep := PackedInt32Array()
		for i in range(0, ids.size(), 3):
			var a := world[ids[i]]
			var n := (world[ids[i+2]] - a).cross(world[ids[i+1]] - a)
			if n.dot(centre-a) + n.abs().dot(extent) < -.000001 and n.dot(probe_eye-a) < -.000001:
				continue
			keep.append(ids[i])
			keep.append(ids[i+1])
			keep.append(ids[i+2])
		if keep.is_empty():
			return null
		any_kept = any_kept or keep.size() < ids.size()
		arrays = compact_surface(arrays, keep)
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		out.surface_set_material(surface, part.mesh.surface_get_material(surface))
		if part.mesh.get_surface_count() == 1:
			out.shadow_mesh = compact_depth(arrays)
	return out if any_kept else null

# Preserve the bitwise vertex attributes of every retained corner. Compact
# the streams so the GPU never fetches orphaned UV seams or buried vertices.
func compact_surface(arrays: Array, kept: PackedInt32Array) -> Array:
	var used := PackedInt32Array()
	var remap := PackedInt32Array()
	remap.resize(arrays[Mesh.ARRAY_VERTEX].size())
	remap.fill(-1)
	for i in kept.size():
		var index := kept[i]
		if remap[index] < 0:
			remap[index] = used.size()
			used.append(index)
		kept[i] = remap[index]
	var packed := []
	packed.resize(Mesh.ARRAY_MAX)
	for slot in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_TANGENT,Mesh.ARRAY_COLOR,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_TEX_UV2]:
		var source = arrays[slot]
		if source == null or source.is_empty():
			continue
		var width := 4 if slot == Mesh.ARRAY_TANGENT else 1
		var dest = source.slice(0,0)
		dest.resize(used.size()*width)
		for i in used.size():
			for j in width:
				dest[i*width+j] = source[used[i]*width+j]
		packed[slot] = dest
	packed[Mesh.ARRAY_INDEX] = kept
	return packed

func set_interior(enabled: bool) -> void:
	if interior_active == enabled:
		return
	interior_active = enabled
	for part: MeshInstance3D in full_meshes:
		part.mesh = visible_meshes[part] if enabled else full_meshes[part]
	# Replacing a GeometryInstance base clears its renderer-side GI binding.
	# Reassign the native bake after every change of the display geometry.
	lightmap.light_data = lightmap.light_data

func set_active(enabled: bool) -> void:
	if enabled == active: return
	active = enabled
	for original: MeshInstance3D in originals:
		var previous: int = originals[original]
		if previous == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			original.visible = not enabled
		else:
			original.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if enabled else previous
	for caster in shadows:
		caster.visible = enabled
