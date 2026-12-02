extends RefCounted
## A visual finish for native bodies and their generated cut faces.
const STONE = preload("res://art_kit/media/rock/rock_stylized.tres")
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


static func cut_surface(view: MeshInstance3D, material: ShaderMaterial) -> void:
	if not view.mesh or view.has_meta("courtyard_cut_finish"):
		return
	var mesh := ArrayMesh.new()
	for surface_id in view.mesh.get_surface_count():
		var arrays := view.mesh.surface_get_arrays(surface_id)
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
