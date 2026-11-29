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
	var scene: Node3D = load(spec.mesh).instantiate()
	var cuts: Array[Dictionary] = []
	var seams: Array[Vector2i] = []
	var indices := {}
	for chunk in spec.chunks:
		var node := scene.find_child(chunk.mesh_node, true, false) as MeshInstance3D
		if not node or node.mesh.get_surface_count() != spec.material_slots.size():
			scene.free()
			return null
		var mesh := node.mesh.duplicate() as ArrayMesh
		for i in mesh.get_surface_count():
			mesh.surface_set_material(i, load(behavior.materials[spec.material_slots[i]]))
		var hull: ConvexPolygonShape3D = load(chunk.collision_shape).duplicate()
		var points := hull.points
		for i in points.size():
			points[i] *= size
		hull.points = points
		var center: Array = chunk.center_of_mass
		var offset := Vector3(center[0], center[1], center[2]) * size
		indices[chunk.id] = cuts.size()
		cuts.append({"frame": Transform3D(Basis.IDENTITY, offset), "weight": chunk.mass_ratio,
			"mesh": mesh, "mesh_scale": size, "shape": hull})
	scene.free()
	for edge in spec.edges:
		seams.append(Vector2i(indices[edge.a], indices[edge.b]))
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
