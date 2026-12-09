class_name ShardPartitioner
extends RefCounted
## A convex partition in source-local space. Each split keeps both sides of
## the same plane, so it neither overlaps material nor cuts it out of the ledger.

const Ledger = preload("res://world_law/world_ledger.gd")
const Flow = preload("res://world_law/capabilities/material_flow.gd")
const ConvexFaces = preload("res://geometry/convex_faces.gd")
const EPS := 0.00001
const HULL_BOUNDS := &"_partition_collider_bounds"
# ConvexHullInternal::compute/get_coordinates, Godot 4.5. Other versions use
# the engine's own shape bounds until their hull representation is verified.
static var _godot_45_hull := int(Engine.get_version_info().hex) >> 8 == 0x0405


## The returned offsets are in source space. Vertices and planes are relative
## to their own volume centroid, in metres, ready for a rigid body's origin.
static func partition(size_m: Vector3, total_mass_mg: int, locus_local: Vector3,
		stress_dir: Vector3, shard_count: int, seed_val: int, medium := "rock") -> Array[Dictionary]:
	return _partition_domain(size_m, Vector3.ZERO, _box_planes(), total_mass_mg,
		locus_local, stress_dir, shard_count, seed_val, medium)


static func _box_planes() -> Array[Plane]:
	return [Plane(Vector3.RIGHT, 0.5), Plane(Vector3.LEFT, 0.5), Plane(Vector3.UP, 0.5),
		Plane(Vector3.DOWN, 0.5), Plane(Vector3.BACK, 0.5), Plane(Vector3.FORWARD, 0.5)]


## Clip in the caller's box-local frame. A count of one describes the whole
## clipped cell (used for each convex shoulder of a compound stump).
static func clip_box_planes(size: Vector3, cuts: Array[Plane], mass_mg: int,
		locus: Vector3, stress: Vector3, count: int, seed: int, medium: String) -> Array[Dictionary]:
	var box := BoxShape3D.new()
	box.size = size
	return clip_shape_planes(box, cuts, mass_mg, locus, stress, count, seed, medium)


static func clip_shape_planes(shape: Shape3D, cuts: Array[Plane], mass_mg: int,
		locus: Vector3, stress: Vector3, count: int, seed: int, medium: String) -> Array[Dictionary]:
	var domain := _shape_domain(shape, [])
	if domain.is_empty() or mass_mg < count:
		return []
	var size: Vector3 = domain.size
	var center: Vector3 = domain.center
	var exterior: Array[Plane] = domain.planes
	var planes := exterior.duplicate()
	for cut in cuts:
		var normal := cut.normal * size
		planes.append(Plane(normal.normalized(), (cut.d - cut.normal.dot(center)) / normal.length()))
	if count == 1:
		var cell := _cell(planes)
		if cell.is_empty():
			return []
		var piece := _describe(cell, size, center, exterior)
		piece.mass_mg = mass_mg
		return [piece]
	return _partition_domain(size, center, planes, mass_mg, locus, stress, count, seed, medium, [], exterior)


static func _aspect(extent: Vector3) -> float:
	return extent[extent.max_axis_index()] / maxf(EPS, extent[extent.min_axis_index()])


static func _partition_domain(size_m: Vector3, domain_center: Vector3, planes: Array[Plane],
		total_mg: int, locus_local: Vector3, stress_dir: Vector3, count: int, seed_val: int,
		medium: String, quotas: Array[int] = [], paint_exterior: Array[Plane] = []) -> Array[Dictionary]:
	if not size_m.is_finite() or size_m[size_m.min_axis_index()] <= 0.0 or count < 2 or count > 5:
		return []
	if total_mg < count or not locus_local.is_finite() or not stress_dir.is_finite() or stress_dir.is_zero_approx():
		return []
	if not quotas.is_empty():
		var quota_sum := 0
		for share in quotas:
			if share <= 0:
				return []
			quota_sum += share
		if quotas.size() != count or quota_sum != total_mg:
			return []
	# Work in a unit box so an embedded tile and a long beam use the same tolerances.
	var stress_axis := stress_dir.normalized()
	var stress := (stress_axis * size_m).normalized()
	var locus := ((locus_local - domain_center) / size_m).clamp(-Vector3.ONE * 0.5, Vector3.ONE * 0.5)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var source := _cell(planes)
	if source.is_empty():
		return []
	var cells: Array[Dictionary] = [source]
	var aspect_limit := 3.8 if medium == "ice" else (2.0 if medium == "rock" else INF)
	var source_aspect := _aspect(source.extent * size_m)
	if medium != "ice" and source_aspect > 4.0:
		aspect_limit = INF
	elif source_aspect > aspect_limit:
		aspect_limit = source_aspect * 1.001
	var quota_mg := total_mg
	while cells.size() < count:
		var index := 0
		for i in range(1, cells.size()):
			if cells[i].volume > cells[index].volume:
				index = i
		if not quotas.is_empty():
			index = cells.size() - 1
		var parent := cells[index]
		var accepted := false
		for attempt in (128 if medium == "ice" else 64):
			var metric_extent: Vector3 = parent.extent * size_m
			var normal := _cut_normal(rng, stress_axis if medium == "ice" else stress, size_m, metric_extent, medium, attempt)
			var axial := normal.abs()
			if normal.is_zero_approx() or (medium != "ice" and axial[axial.max_axis_index()] > 0.999):
				continue
			var low := INF
			var high := -INF
			for point: Vector3 in parent.points:
				var projection := normal.dot(point)
				low = minf(low, projection)
				high = maxf(high, projection)
			var contact := clampf(inverse_lerp(low, high, normal.dot(locus)), 0.0, 1.0)
			var fraction := lerpf(rng.randf_range(0.29, 0.71), contact, 0.26)
			var cut := Plane(normal, lerpf(low, high, fraction))
			if not quotas.is_empty():
				# Recover an authored section's mass ratio from a new oblique cut
				# by solving its offset, preserving both volume and lot custody.
				var target := float(parent.volume) * float(quotas[index]) / quota_mg
				for step in 20:
					cut.d = (low + high) * 0.5
					if float(_cut(parent.planes, cut).get("volume", 0.0)) < target:
						low = cut.d
					else:
						high = cut.d
			var a := _cut(parent.planes, cut)
			var b := _cut(parent.planes, -cut)
			if a.is_empty() or b.is_empty() or (quotas.is_empty() and minf(a.volume, b.volume) < parent.volume * 0.12):
				continue
			if maxf(_aspect(a.extent * size_m), _aspect(b.extent * size_m)) > aspect_limit:
				continue
			if not _distinct_extents(a, b, cells, index):
				continue
			cells[index] = a
			cells.insert(index + 1, b)
			if not quotas.is_empty():
				quota_mg -= quotas[index]
			accepted = true
			break
		if not accepted:
			return []
	var volume_sum := 0.0
	for cell in cells:
		volume_sum += cell.volume
	if absf(volume_sum - float(source.volume)) > float(source.volume) * 0.0002:
		return []
	var shards: Array[Dictionary] = []
	var cumulative := 0.0
	var assigned := 0
	for i in cells.size():
		var ratio: float = cells[i].volume / volume_sum
		cumulative += ratio
		var boundary := total_mg
		if i < cells.size() - 1:
			boundary = clampi(roundi(float(total_mg) * cumulative), assigned + 1, total_mg - (count - 1 - i))
		if not quotas.is_empty():
			boundary = assigned + quotas[i]
		var shard := _describe(cells[i], size_m, domain_center, planes if paint_exterior.is_empty() else paint_exterior)
		shard.mass_mg = boundary - assigned
		shard.volume_ratio = ratio
		shard.stress_axis = stress_axis
		shards.append(shard)
		assigned = boundary
	return shards


static func _cut_normal(rng: RandomNumberGenerator, stress: Vector3, size: Vector3,
		extent: Vector3, medium: String, attempt: int) -> Vector3:
	if medium == "ice":
		# Generate the hexagonal cleavage cone in metres, before the domain
		# is rescaled to a unit box. Test the actual Jolt plane's inclination.
		var reference := Vector3.UP if absf(stress.y) < 0.8 else Vector3.RIGHT
		var spoke := stress.cross(reference).normalized()
		var azimuth := float(attempt % 6) * TAU / 6.0 + rng.randf_range(-PI / 6.0, PI / 6.0)
		var opening := PI / 3.0
		var inclined := (spoke.rotated(stress, azimuth) * sin(opening) + stress * cos(opening)).normalized()
		var axes := inclined.abs()
		if axes[axes.max_axis_index()] > 0.88 or (absf(stress.y) < 0.72 and (axes.y < 0.24 or axes.y > 0.82)):
			return Vector3.ZERO
		return (inclined * size).normalized()
	var jitter := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized()
	if size[size.max_axis_index()] / maxf(EPS, size[size.min_axis_index()]) > 4.0:
		var slab_normal := stress * rng.randf_range(0.40, 0.95) + jitter
		if medium == "wood":
			slab_normal[size.max_axis_index()] *= 0.20
		return slab_normal.normalized()
	var reference := Vector3.UP if absf(stress.y) < 0.8 else Vector3.RIGHT
	var radial := stress.cross(reference).normalized().rotated(stress, rng.randf_range(-PI, PI))
	var longest := Vector3.ZERO
	longest[extent.max_axis_index()] = 1.0
	var cross_cut := (longest * size).normalized()
	var normal := radial + stress * rng.randf_range(0.18, 0.65) + jitter * 0.45
	if attempt % 2 == 1:
		if normal.dot(cross_cut) < 0.0:
			cross_cut = -cross_cut
		normal = normal.lerp(cross_cut, 0.56)
	if medium == "wood":
		var grain := size.max_axis_index()
		normal[grain] *= 0.20
	return normal.normalized()


static func _cut(planes: Array[Plane], plane: Plane) -> Dictionary:
	var clipped := planes.duplicate()
	clipped.append(plane)
	return _cell(clipped)


static func _distinct_extents(a: Dictionary, b: Dictionary, cells: Array[Dictionary], index: int) -> bool:
	var extent_a: Vector3 = a.extent
	var extent_b: Vector3 = b.extent
	if extent_a.distance_to(extent_b) < EPS * 4.0:
		return false
	for i in cells.size():
		if i != index and minf(extent_a.distance_to(cells[i].extent), extent_b.distance_to(cells[i].extent)) < EPS * 4.0:
			return false
	return true


static func _inside_planes(point: Vector3, planes: Array[Plane]) -> bool:
	for plane in planes:
		if plane.distance_to(point) > EPS:
			return false
	return true


static func _cell(planes: Array[Plane]) -> Dictionary:
	var points := PackedVector3Array()
	var interior := Vector3.ZERO
	for a in range(planes.size() - 2):
		for b in range(a + 1, planes.size() - 1):
			for c in range(b + 1, planes.size()):
				var intersection: Variant = planes[a].intersect_3(planes[b], planes[c])
				if intersection == null or not _inside_planes(intersection, planes):
					continue
				var point: Vector3 = intersection
				if _has_point(points, point):
					continue
				points.append(point)
				interior += point
	if points.size() < 4:
		return {}
	interior /= points.size()
	var bounds := AABB(points[0], Vector3.ZERO)
	for point in points:
		bounds = bounds.expand(point)
	var faces: Array[PackedVector3Array] = []
	var active_planes: Array[Plane] = []
	var volume := 0.0
	var centroid := Vector3.ZERO
	for plane in planes:
		var face := ConvexFaces.face(points, plane)
		if face.size() < 3:
			continue
		faces.append(face)
		active_planes.append(plane)
		for j in range(1, face.size() - 1):
			var tetra := absf((face[0] - interior).dot((face[j] - interior).cross(face[j + 1] - interior))) / 6.0
			volume += tetra
			centroid += (interior + face[0] + face[j] + face[j + 1]) * (tetra * 0.25)
	if volume <= EPS * EPS:
		return {}
	return {"planes": active_planes, "faces": faces, "points": points, "extent": bounds.size,
		"volume": volume, "centroid": centroid / volume}


static func _has_point(points: PackedVector3Array, candidate: Vector3) -> bool:
	for point in points:
		if point.distance_squared_to(candidate) < EPS * EPS:
			return true
	return false


static func _describe(cell: Dictionary, size_m: Vector3, domain_center: Vector3, exterior: Array[Plane]) -> Dictionary:
	var center: Vector3 = cell.centroid
	var points := PackedVector3Array()
	for point: Vector3 in cell.points:
		points.append((point - center) * size_m)
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uv := PackedVector2Array()
	var tangents := PackedFloat32Array()
	var colors := PackedColorArray()
	var clip_planes: Array[Plane] = []
	var domain_planes: Array[Plane] = []
	var split_planes: Array[Plane] = []
	for i in cell.faces.size():
		var plane: Plane = cell.planes[i]
		var scaled_normal := plane.normal / size_m
		var normal := scaled_normal.normalized()
		var axis := normal.abs().max_axis_index()
		var u := Vector3.BACK if axis == Vector3.AXIS_X else Vector3.RIGHT
		var v := Vector3.BACK if axis == Vector3.AXIS_Y else Vector3.UP
		var tangent := v.cross(normal).normalized()
		if tangent.dot(u) < 0.0:
			tangent = -tangent
		var handedness := 1.0 if normal.cross(tangent).dot(v) >= 0.0 else -1.0
		var color := Color(0.44, 0.45, 0.47) if not exterior.has(plane) else Color.WHITE
		clip_planes.append(Plane(normal, (plane.d - plane.normal.dot(center)) / scaled_normal.length()))
		var domain_plane := Plane(normal, plane.d / scaled_normal.length() + normal.dot(domain_center))
		domain_planes.append(domain_plane)
		if not exterior.has(plane):
			split_planes.append(domain_plane)
		var face: PackedVector3Array = cell.faces[i]
		for j in range(1, face.size() - 1):
			# ArrayMesh uses clockwise front faces.
			for point in [face[0], face[j + 1], face[j]]:
				vertices.append((point - center) * size_m)
				normals.append(normal)
				var source_point: Vector3 = point * size_m + domain_center
				uv.append(Vector2(u.dot(source_point), v.dot(source_point)))
				tangents.append_array([tangent.x, tangent.y, tangent.z, handedness])
				colors.append(color)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	return {"mesh": mesh, "shape": shape, "vertices": points, "clip_planes": clip_planes,
		"cut_planes_domain_local": domain_planes, "split_planes_domain_local": split_planes,
		"offset_local": domain_center + center * size_m, "size_m": mesh.get_aabb().size,
		"volume_m3": float(cell.volume) * size_m.x * size_m.y * size_m.z}


## Split an intact box collider or a convex shard produced by this function.
## force_vec is one physics tick of force, in world space. Context lets a
## caller publish its own capability and host snapshot through the same commit.
static func shatter_body(ledger: Ledger, queue: ChannelReceipt.TickQueue, source_record: Ledger.WorldRecord,
		force_vec: Vector3, locus_world: Vector3, shard_count: int, seed_val: int, context := {}) -> Dictionary:
	if not ledger or not queue or not source_record or ledger.world(source_record.world_id) != source_record:
		return {"error": "invalid_world_record"}
	var source := source_record.engine_binding as PhysicsBody3D
	if not is_instance_valid(source) or not source.is_inside_tree() or not locus_world.is_finite():
		return {"error": "inactive_body"}
	var collider := _single_collider(source)
	if not collider:
		return {"error": "missing_convex_domain"}
	var world_pose := collider.global_transform
	var frame := world_pose.orthonormalized()
	var scale := world_pose.basis.get_scale().abs()
	var local_force := frame.basis.transposed() * force_vec
	var local_contact := frame.affine_inverse() * locus_world
	var lots: Dictionary = source_record.content.lot
	var total_mg := Flow.total_mg(lots)
	var medium: String = source_record.components.get("medium_profile", "")
	if medium.is_empty() and not lots.is_empty():
		medium = ledger.lot_origin(lots.keys()[0]).get("medium_profile", "rock")
	var pieces := _body_partition(collider.shape, source_record.geometry, scale, total_mg,
		local_contact, local_force, shard_count, seed_val, medium)
	if pieces.is_empty():
		return {"error": "invalid_partition"}
	var ids: Array[String] = []
	for i in pieces.size():
		var id := "dynamic_piece_%s_shard_%d" % [source_record.world_id, i]
		if ledger.world(id) or ledger.effect(id):
			return {"error": "ledger_conflict"}
		ids.append(id)
	var provider: String = context.get("source_id", source_record.world_id)
	var ability: String = context.get("capability", "shard_partition")
	var impulse: Vector3 = context.get("impulse_Ns", force_vec / Engine.physics_ticks_per_second)
	if provider.is_empty() or ability.is_empty() or not impulse.is_finite():
		return {"error": "invalid_shatter_commit"}
	var masses: Array[int] = []
	for piece in pieces:
		masses.append(piece.mass_mg)
	var transfers := apportion_lots(lots, masses, total_mg)
	var thermal: Dictionary = source_record.components.get("thermal", {})
	var planes_by_id := {}
	var centers_by_id := {}
	var first: Vector3 = pieces[0].vertices[0] + pieces[0].offset_local
	var envelope := AABB(first, Vector3.ZERO)
	for i in pieces.size():
		var piece := pieces[i]
		planes_by_id[ids[i]] = piece.cut_planes_domain_local
		centers_by_id[ids[i]] = piece.offset_local
		for point: Vector3 in piece.vertices:
			envelope = envelope.expand(point + piece.offset_local)
	var fracture_geometry := {"parent_world_id": source_record.world_id, "parent_pose": frame,
		"parent_envelope_min": envelope.position, "parent_envelope_max": envelope.end,
		"medium_profile": medium, "shard_ids": ids, "shard_cut_planes": planes_by_id,
		"shard_centroids_local": centers_by_id, "anchor_mode": source_record.geometry.get("anchor_mode", "")}
	var bodies: Array[RigidBody3D] = []
	var source_material := _material(source)
	var mass_cursor := 0
	for i in pieces.size():
		var piece := pieces[i]
		var body := _make_body(piece, ids[i], source, frame, source_material)
		bodies.append(body)
		var shard_record := ledger.create_world(ids[i], ability, body)
		shard_record.geometry = {"carrier": "Body", "size_m": piece.size_m, "clip_planes": piece.clip_planes,
			"volume_m3": piece.volume_m3, "offset_local": piece.offset_local, "source_body": source_record.world_id,
			"fracture_geometry": fracture_geometry}
		shard_record.components = {"motion": "jolt", "medium_profile": medium}
		shard_record.natural_capabilities = ["rigid_contact"]
		for lot: String in transfers[i]:
			ledger.split_lot(source_record.world_id, ids[i], lot, transfers[i][lot])
		if not thermal.is_empty():
			_copy_thermal(thermal, shard_record, mass_cursor, masses[i], total_mg)
		mass_cursor += masses[i]
	if not thermal.is_empty():
		source_record.components.erase("thermal")
		source_record.natural_capabilities.erase("thermal_exchange")
	var changes: Dictionary = context.get("changes", {}).duplicate(true)
	changes.merge({"original_mass_mg": total_mg, "shard_ids": ids, "shard_masses_mg": masses,
		"impulse_Ns": impulse, "stress_axis": force_vec.normalized(), "irregular_seed": seed_val}, true)
	changes.merge(fracture_geometry)
	var receipt := ChannelReceipt.committed(ability + "/" + source_record.world_id, provider,
		source_record.world_id, ability, "mechanical", {"position": frame.origin, "contact_locus": locus_world},
		context.get("facts", {}), changes)
	var after_retire: Callable = context.get("after_retire", Callable())
	var root := source.get_parent()
	# Proxies can supply their host room so released bodies outlive the attachment.
	if context.has("shard_parent"):
		root = context.shard_parent
	var commands := _motion(source, bodies, masses, total_mg, impulse)
	if Engine.is_in_physics_frame() and not context.get("mount_immediately", false):
		_activate.call_deferred(source, collider, root, bodies, commands, queue, receipt, after_retire)
	else:
		_activate(source, collider, root, bodies, commands, queue, receipt, after_retire)
	return {"shard_ids": ids, "bodies": bodies, "shards": pieces, "original_mass_mg": total_mg}


static func _single_collider(body: PhysicsBody3D) -> CollisionShape3D:
	var collider: CollisionShape3D
	for child in body.get_children():
		if child is CollisionShape3D and not child.disabled and child.shape:
			if collider:
				return null
			collider = child
	return collider


static func _body_partition(shape: Shape3D, geometry: Dictionary, scale: Vector3, total_mg: int,
		locus: Vector3, force: Vector3, count: int, seed_val: int, medium: String) -> Array[Dictionary]:
	return partition_shape(shape, total_mg, locus, force, count, seed_val, medium, geometry.get("clip_planes", []), scale)


static func partition_shape(shape: Shape3D, total_mg: int, locus: Vector3, stress: Vector3,
		count: int, seed_val: int, medium: String, clip_planes: Array = [], scale := Vector3.ONE,
		quotas: Array[int] = []) -> Array[Dictionary]:
	var domain := _shape_domain(shape, clip_planes)
	if domain.is_empty():
		return []
	return _partition_domain(domain.size * scale, domain.center * scale, domain.planes, total_mg,
		locus, stress, count, seed_val, medium, quotas)


static func _shape_domain(shape: Shape3D, clip_planes: Array) -> Dictionary:
	if shape is BoxShape3D:
		return {"size": shape.size, "center": Vector3.ZERO, "planes": _box_planes()}
	if not shape is ConvexPolygonShape3D or shape.points.size() < 4:
		return {}
	var points: PackedVector3Array = shape.points
	var bounds := AABB(points[0], Vector3.ZERO)
	for point in points:
		bounds = bounds.expand(point)
	if bounds.size[bounds.size.min_axis_index()] <= 0.0:
		return {}
	var planes: Array[Plane] = []
	var center := bounds.get_center()
	if clip_planes.is_empty():
		for i in points.size():
			points[i] = (points[i] - center) / bounds.size
		planes = ConvexFaces.hull_planes(points)
	else:
		for plane: Plane in clip_planes:
			var normal := plane.normal * bounds.size
			planes.append(Plane(normal.normalized(), (plane.d - plane.normal.dot(center)) / normal.length()))
	return {"size": bounds.size, "center": center, "planes": planes} if planes.size() >= 4 else {}


## Remove a through-going, oblique cell. The disjoint outside cells remain
## bound to the host as a non-convex bearing surface.
static func puncture_shape(shape: Shape3D, mass_mg: int, locus: Vector3, stress: Vector3,
		radius: float, seed_val: int, medium: String, clip_planes: Array = []) -> Dictionary:
	var domain := _shape_domain(shape, clip_planes)
	if domain.is_empty() or mass_mg < 4 or not locus.is_finite() or not stress.is_finite() or stress.is_zero_approx():
		return {}
	if not is_finite(radius) or radius <= 0.0:
		return {}
	var size: Vector3 = domain.size
	var center: Vector3 = domain.center
	var source := _cell(domain.planes)
	if source.is_empty():
		return {}
	var core := source
	var retained: Array[Dictionary] = []
	var axis := stress.normalized()
	var u := axis.cross(Vector3.UP if absf(axis.y) < 0.8 else Vector3.RIGHT).normalized()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var yaw := rng.randf_range(-0.4, 0.4)
	for side in 4:
		var normal := u.rotated(axis, yaw + side * PI * 0.5 + rng.randf_range(-0.18, 0.18))
		var reach := radius * rng.randf_range(1.15, 1.55)
		var scaled := normal * size
		var plane := Plane(scaled.normalized(), (reach + normal.dot(locus - center)) / scaled.length())
		var edge := _cut(core.planes, -plane)
		if not edge.is_empty():
			retained.append(edge)
		core = _cut(core.planes, plane)
		if core.is_empty():
			return {}
	if retained.is_empty() or core.volume > source.volume * 0.45:
		return {}
	var removed_mg := roundi(float(mass_mg) * core.volume / source.volume)
	if removed_mg < 2 or mass_mg - removed_mg < retained.size():
		return {}
	var inside := _partition_domain(size, center, core.planes, removed_mg, locus, axis, 3 if removed_mg >= 3 else 2,
		seed_val ^ 5197, medium, [], domain.planes)
	if inside.is_empty():
		return {}
	var remaining := mass_mg - removed_mg
	var weight := 0.0
	var moved := 0
	var descriptors: Array[Dictionary] = []
	for i in retained.size():
		weight += retained[i].volume
		var end := remaining if i == retained.size() - 1 else clampi(
			roundi(float(remaining) * weight / (source.volume - core.volume)), moved + 1, remaining - (retained.size() - i - 1))
		var part := _describe(retained[i], size, center, domain.planes)
		part.mass_mg = end - moved
		descriptors.append(part)
		moved = end
	return {"shards": inside, "retained": descriptors, "removed_mg": removed_mg}


static func apportion_lots(lots: Dictionary, masses: Array[int], total_mg: int) -> Array[Dictionary]:
	var transfers: Array[Dictionary] = []
	for mass in masses:
		transfers.append({})
	var capacity := masses.duplicate()
	var available := total_mg
	var lot_ids := lots.keys()
	lot_ids.sort()
	for lot: String in lot_ids:
		var mg: int = lots[lot]
		var covered := 0
		var assigned := 0
		for i in masses.size():
			covered += capacity[i]
			var end := mg
			if covered < available:
				end = roundi(float(mg) * (float(covered) / float(available)))
			var share := clampi(end - assigned, maxi(0, mg - assigned - (available - covered)), mini(mg - assigned, capacity[i]))
			if share > 0:
				transfers[i][lot] = share
				capacity[i] -= share
				assigned += share
		available -= mg
	return transfers


static func _copy_thermal(thermal: Dictionary, recipient: Ledger.WorldRecord, start: int, mass: int, total: int) -> void:
	var state := thermal.duplicate(true)
	var ratio := float(mass) / float(total)
	for key in ["sensible_micro_J", "film_latent_micro_J"]:
		var energy: int = thermal[key]
		var before := roundi(float(energy) * (float(start) / float(total)))
		var after := energy if start + mass == total else roundi(float(energy) * (float(start + mass) / float(total)))
		state[key] = after - before
	state.heat_capacity_J_per_K *= ratio
	state.temperature_K = float(state.sensible_micro_J) / (state.heat_capacity_J_per_K * 1.0e6)
	recipient.components.thermal = state
	recipient.natural_capabilities.append("thermal_exchange")


static func _material(source: PhysicsBody3D) -> Material:
	for child in source.get_children():
		if child is MeshInstance3D and child.mesh and child.mesh.get_surface_count() > 0:
			return child.get_active_material(0)
	return null


static func _make_body(piece: Dictionary, id: String, source: PhysicsBody3D,
		frame: Transform3D, material: Material) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.name = "Shard"
	body.top_level = true
	body.transform = frame * Transform3D(Basis.IDENTITY, piece.offset_local)
	body.mass = float(piece.mass_mg) / Flow.MG_PER_KG
	body.continuous_cd = true
	body.collision_layer = source.collision_layer
	body.collision_mask = source.collision_mask
	if source is RigidBody3D or source is StaticBody3D:
		body.physics_material_override = source.physics_material_override
	if source is RigidBody3D:
		body.gravity_scale = source.gravity_scale
		body.linear_damp_mode = source.linear_damp_mode
		body.linear_damp = source.linear_damp
		body.angular_damp_mode = source.angular_damp_mode
		body.angular_damp = source.angular_damp
	body.set_meta("world_id", id)
	var collider := CollisionShape3D.new()
	collider.shape = piece.shape
	_cache_collider_bounds(piece.shape)
	body.add_child(collider)
	var visual := MeshInstance3D.new()
	visual.mesh = piece.mesh
	visual.material_override = material
	body.add_child(visual)
	return body


static func _cache_collider_bounds(shape: ConvexPolygonShape3D) -> void:
	if shape.has_meta(HULL_BOUNDS):
		return
	var points := shape.points
	var domain := AABB(points[0], Vector3.ZERO)
	var high := points[0]
	for point in points:
		domain = domain.expand(point)
		high = high.max(point)
	var bounds: AABB
	if _godot_45_hull and domain.size[domain.size.min_axis_index()] > EPS:
		# Axis extrema survive the convex hull. The native hull truncates
		# coordinates on a per-axis integer grid before returning its vertices.
		# Vector operations retain the engine's real_t rounding at each step.
		var cell := domain.size / 10216.0
		var grid_max := Vector3(Vector3i((high - domain.position) * cell.inverse()))
		var end := grid_max * cell + domain.position
		bounds = AABB(domain.position, (end - domain.position).max(Vector3.ONE * EPS))
	else:
		bounds = shape.get_debug_mesh().get_aabb()
	shape.set_meta(HULL_BOUNDS, bounds)
	shape.changed.connect(shape.remove_meta.bind(HULL_BOUNDS), CONNECT_ONE_SHOT)


static func _motion(source: PhysicsBody3D, bodies: Array[RigidBody3D], masses: Array[int],
		total: int, impulse: Vector3) -> Array[Dictionary]:
	var center := Vector3.ZERO
	for i in bodies.size():
		center += bodies[i].position * (float(masses[i]) / float(total))
	var span := 0.0
	for body in bodies:
		span = maxf(span, body.position.distance_to(center))
	var velocity := Vector3.ZERO
	var spin := Vector3.ZERO
	if source is RigidBody3D:
		velocity = source.linear_velocity
		spin = source.angular_velocity
	var bulk_speed := impulse.length() / (float(total) / Flow.MG_PER_KG)
	var opening_rate := bulk_speed * 0.45 / maxf(span, EPS)
	var commands: Array[Dictionary] = []
	for i in bodies.size():
		var offset := bodies[i].position - center
		# Mass-weighted radial opening sums to zero extra linear impulse.
		var share := impulse * (float(masses[i]) / float(total))
		share += offset * opening_rate * (float(masses[i]) / Flow.MG_PER_KG)
		commands.append({"velocity": velocity + spin.cross(offset), "spin": spin, "impulse": share})
	return commands


static func _activate(source: PhysicsBody3D, collider: CollisionShape3D, parent: Node,
		bodies: Array[RigidBody3D], commands: Array[Dictionary], queue: ChannelReceipt.TickQueue,
		receipt: ChannelReceipt, after_retire: Callable) -> void:
	if is_instance_valid(source):
		source.collision_layer = 0
		source.collision_mask = 0
		source.hide()
		if source.is_in_group("world_body"):
			source.remove_from_group("world_body")
		if is_instance_valid(collider):
			collider.disabled = true
		if source is RigidBody3D:
			source.freeze = true
	if after_retire.is_valid():
		after_retire.call()
	for i in bodies.size():
		var body := bodies[i]
		if not is_instance_valid(parent) or not parent.is_inside_tree():
			body.free()
			continue
		parent.add_child(body, true)
		body.add_to_group("world_body")
		body.linear_velocity = commands[i].velocity
		body.angular_velocity = commands[i].spin
		body.apply_central_impulse(commands[i].impulse)
	for body in bodies:
		if is_instance_valid(body):
			preload("res://world_law/capabilities/shard_surface.gd").apply(body)
	receipt.commit_tick = Engine.get_physics_frames()
	if not queue.enqueue(receipt):
		push_error("Rejected committed shatter receipt: " + receipt.receipt_id)
