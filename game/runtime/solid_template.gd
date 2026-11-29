extends RefCounted
## Assemble the imported convex/mesh pairs before a lot is issued. Shapes are
## baked to metres, so neither intact bodies nor their children carry Jolt scale.
const Solid = preload("res://world_law/proxies/rigid_proxy.gd")
const Feedback = preload("res://art_kit/effects/solid_feedback.gd")

static func spawn(world, id: String, origin: String, form: String, medium: String,
		frame: Transform3D, size := 1.) -> Solid:
	if size <= 0. or not is_finite(size) or not form.is_valid_identifier() or not medium.is_valid_identifier():
		return null
	var base := "res://art_kit/media/%s/" % medium
	var profile = JSON.parse_string(FileAccess.get_file_as_string(base + "profile.json"))
	var spec = JSON.parse_string(FileAccess.get_file_as_string("res://art_kit/chunks/%s/manifest.json" % form))
	if not profile is Dictionary or profile.get("kind") != "material" or not spec is Dictionary:
		return null
	var behavior = JSON.parse_string(FileAccess.get_file_as_string(base + "behavior.json"))
	var prepared := read_cuts(spec, behavior, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * size), Vector3.ZERO))
	if prepared.is_empty():
		return null
	var cuts: Array[Dictionary] = prepared.cuts
	var seams: Array[Vector2i] = prepared.seams
	var body := Solid.new()
	var mg := roundi(spec.volume_m3 * pow(size, 3) * profile.density_kg_m3 * 1000000.)
	if not body.register_solid(world.ledger, id, origin, medium, mg, cuts,
			int(behavior.mechanical.stiffness_grade), seams):
		body.free()
		return null
	body.record.geometry.template = form
	body.set_meta("phase", profile.state)
	body.failure_threshold = behavior.mechanical.brittle_reference.partition_onset
	body.transform = world.global_transform.affine_inverse() * frame
	world.add_child(body)
	var feedback := Feedback.new()
	world.add_child(feedback)
	feedback.bind(body, behavior)
	return body


## Bake the carrier registration into hull points and centers before binding Jolt.
static func read_cuts(spec: Dictionary, behavior: Dictionary, registration: Transform3D) -> Dictionary:
	var scene: Node3D = load(spec.mesh).instantiate()
	var cuts: Array[Dictionary] = []
	var seams: Array[Vector2i] = []
	var indices := {}
	for chunk in spec.chunks:
		var node := scene.find_child(chunk.mesh_node, true, false) as MeshInstance3D
		if not node or node.mesh.get_surface_count() != spec.material_slots.size():
			scene.free()
			return {}
		var mesh := node.mesh.duplicate() as ArrayMesh
		for i in mesh.get_surface_count():
			mesh.surface_set_material(i, load(behavior.materials[spec.material_slots[i]]))
		var hull: ConvexPolygonShape3D = load(chunk.collision_shape).duplicate()
		var points := hull.points
		for i in points.size():
			points[i] = registration.basis * points[i]
		hull.points = points
		var center: Array = chunk.center_of_mass
		var offset := registration * Vector3(center[0], center[1], center[2])
		indices[chunk.id] = cuts.size()
		cuts.append({"frame": Transform3D(Basis.IDENTITY, offset), "weight": chunk.mass_ratio,
			"mesh": mesh, "mesh_basis": registration.basis, "shape": hull})
	scene.free()
	for edge in spec.edges:
		seams.append(Vector2i(indices[edge.a], indices[edge.b]))
	return {"cuts": cuts, "seams": seams}
