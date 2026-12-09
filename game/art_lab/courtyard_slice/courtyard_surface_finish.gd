extends RefCounted
## A visual finish for native bodies and their generated cut faces.
const STONE = preload("res://art_kit/B_media/rock/rock_stylized.tres")
const FLAGSTONE = preload("res://art_kit/architecture/flagstone.tres")
const WALNUT = preload("courtyard_walnut.tres")
const RIM = preload("courtyard_fracture_rim.tres")
const PAVING = preload("res://art_kit/architecture/meshes/floor_flagstone_broken_edge.glb")
const TIMBER = preload("res://art_kit/architecture/meshes/roof_breach_beam.glb")


static func template(scene: PackedScene) -> Mesh:
	var donor := scene.instantiate()
	var views := donor.find_children("*", "MeshInstance3D", true, false)
	var part := donor as MeshInstance3D if donor is MeshInstance3D else views.front() as MeshInstance3D
	var mesh := part.mesh
	donor.free()
	return mesh


static func fit(mesh: Mesh, size: Vector3, at: Vector3) -> Transform3D:
	var bounds := mesh.get_aabb()
	var scale := size / bounds.size.max(Vector3.ONE * .001)
	return Transform3D(Basis.from_scale(scale), at - bounds.get_center() * scale)


static func apply(view: MeshInstance3D, material: ShaderMaterial) -> void:
	view.material_override = material
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC


static func mounted(mesh: Mesh, material: ShaderMaterial, size: Vector3, at: Vector3, body: Node3D) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.transform = fit(mesh, size, at)
	apply(view, material)
	body.add_child(view)
	return view


static func fence(mesh: Mesh, size: Vector3) -> ArrayMesh:
	# Existing rough beam silhouette, rotated into three upright boards and a rail.
	var span := mesh.get_aabb().size
	var beam_axis := span.max_axis_index()
	var basis := Basis.IDENTITY
	if beam_axis == Vector3.AXIS_X:
		basis = Basis(Vector3.FORWARD, -PI * .5)
	elif beam_axis == Vector3.AXIS_Z:
		basis = Basis(Vector3.RIGHT, -PI * .5)
	var oriented := Transform3D(basis, Vector3.ZERO) * mesh.get_aabb()
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 3:
		var height := size.y * [1.0, .91, .95][i] as float
		var width := size.z / 3.
		var extent := Vector3(size.x * .63, height, width * .89)
		var at := Vector3(.01, (height - size.y) * .5, (i - 1) * width)
		var scale := extent / oriented.size.max(Vector3.ONE * .001)
		surface.append_from(mesh, 0, Transform3D(Basis.from_scale(scale) * basis, at - oriented.get_center() * scale))
	var rail_basis := Basis(Vector3.RIGHT, PI * .5) * basis
	var rail_bounds := Transform3D(rail_basis, Vector3.ZERO) * mesh.get_aabb()
	var rail_scale := Vector3(size.x * .32, size.y * .12, size.z) / rail_bounds.size.max(Vector3.ONE * .001)
	surface.append_from(mesh, 0, Transform3D(Basis.from_scale(rail_scale) * rail_basis,
		Vector3(-size.x * .30, -.14 * size.y, 0.) - rail_bounds.get_center() * rail_scale))
	return surface.commit()


# The cascade emits small flat, convex shards with matching render and
# collision hulls. Recover their triangles from the CPU points while admitting
# the body, avoiding a Metal buffer readback for every fragment of one strike.
static func _octahedral_faces(view: MeshInstance3D, collider: CollisionShape3D) -> Array:
	if not collider or not collider.shape is ConvexPolygonShape3D or not view.mesh is ArrayMesh:
		return []
	if view.get_parent() != collider.get_parent() or not view.transform.is_equal_approx(collider.transform):
		return []
	var source := view.mesh as ArrayMesh
	if source.get_surface_count() != 1 or source.surface_get_primitive_type(0) != Mesh.PRIMITIVE_TRIANGLES:
		return []
	var hull: PackedVector3Array = collider.shape.points
	if hull.size() != 6 or source.surface_get_array_len(0) != 24 or source.surface_get_array_index_len(0) > 0:
		return []
	var bounds := AABB(hull[0], Vector3.ZERO)
	for point in hull: bounds = bounds.expand(point)
	if not bounds.is_equal_approx(source.get_aabb()): return []
	var positions := PackedVector3Array()
	var normals := PackedVector3Array()
	var tolerance := bounds.size.length() * 0.00001
	for i in 4:
		for j in range(i + 1, 5):
			for k in range(j + 1, 6):
				var n := (hull[k] - hull[i]).cross(hull[j] - hull[i]).normalized()
				var side := 0
				for t in 6:
					if t == i or t == j or t == k: continue
					var distance := n.dot(hull[t] - hull[i])
					# A coplanar fourth point needs the provider's triangulation.
					if absf(distance) <= tolerance: return []
					var current := 1 if distance > 0.0 else -1
					if side != 0 and side != current:
						side = 0
						break
					side = current
				if side == 0: continue
				if side > 0: n = -n
				positions.append(hull[i])
				positions.append(hull[k] if side > 0 else hull[j])
				positions.append(hull[j] if side > 0 else hull[k])
				normals.append_array(PackedVector3Array([n,n,n]))
	if positions.size() != 24: return []
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = positions
	arrays[Mesh.ARRAY_NORMAL] = normals
	return arrays


static func cut_surface(view: MeshInstance3D, material: ShaderMaterial, collider: CollisionShape3D = null) -> void:
	if not view.mesh or view.has_meta("courtyard_cut_finish"):
		return
	var cpu_faces := _octahedral_faces(view, collider)
	var mesh := ArrayMesh.new()
	for surface_id in view.mesh.get_surface_count():
		var arrays := view.mesh.surface_get_arrays(surface_id) if cpu_faces.is_empty() else cpu_faces
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		if points.is_empty() or normals.size() != points.size():
			continue
		var uv := PackedVector2Array()
		var tangent := PackedFloat32Array()
		var color := PackedColorArray()
		for i in points.size():
			var p := points[i]
			var n := normals[i].normalized()
			var u := (Vector3.UP if absf(n.y) < .7 else Vector3.RIGHT).cross(n).normalized()
			var v := n.cross(u)
			uv.append(Vector2(p.dot(u), p.dot(v)) * 2.4 + Vector2(.43, .22))
			tangent.append_array(PackedFloat32Array([u.x, u.y, u.z, 1.]))
			var fleck := .5 + .5 * sin(p.dot(Vector3(21.6, 14.3, 32.7)))
			# The slate shader reads red as edge wear and green as moss.
			# White defaults mark every cut as a fully worn, polished edge.
			color.append(Color(.015 + .075 * fleck, .035 + .08 * (1. - absf(n.y)),
				.12 + .32 * fleck, 1.))
		arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_TANGENT] = tangent
		arrays[Mesh.ARRAY_COLOR] = color
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if mesh.get_surface_count() > 0:
		view.mesh = mesh
		view.set_meta("courtyard_cut_finish", true)
	apply(view, material)
