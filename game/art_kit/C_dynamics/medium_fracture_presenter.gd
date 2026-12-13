class_name MediumFracturePresenter
extends Node3D
## Visuals consume the physical partition in its original parent frame.
## A pool slot belongs to its live MeshInstance until it releases that mesh.

const Clipper = preload("res://art_kit/C_dynamics/convex_clipper.gd")
const ConvexFaces = preload("res://geometry/convex_faces.gd")
const Bus = preload("res://art_kit/stage/spell_readout_bus.gd")
const Media = preload("res://art_kit/B_media/medium_material_library.gd")
const IceKit = preload("res://art_kit/C_dynamics/ice_kit_mesh_library_v2.gd")
const IceLanceScene = preload("res://art_kit/A_carriers/ice/A01a_cast_ice_lance_v2.glb")
const IceCrestScene = preload("res://art_kit/A_carriers/ice/A01b_ground_ice_crest_v2.glb")
const SHARD_SLOTS := 64
const STUMP_SLOTS := 24
const EPS := 0.00002
const BATCH_WIDTH := 4
const MAX_CLIP_WORKERS := 6
const MAX_CELLS := SHARD_SLOTS + STUMP_SLOTS

var pool_overflow_count := 0
var last_commit_ms := 0.0
var _meshes: Array[ArrayMesh] = []
var _paints: Dictionary = {}
var _owners: Array[WeakRef] = []
var _cursor := PackedInt32Array([0, SHARD_SLOTS])
static var _sources: Dictionary
static var _live_presenters := 0


static func live_presenter_count() -> int:
	return _live_presenters


static func clear_static_caches() -> void:
	_sources = {}


func _init() -> void:
	_live_presenters += 1
	Media.acquire_cache_owner()
	Bus.acquire_cache_owner()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_live_presenters = maxi(0, _live_presenters - 1)
		if _live_presenters == 0:
			clear_static_caches()
		Media.release_cache_owner()
		Bus.release_cache_owner()
# One reusable job per possible piece, including both stump shoulders.
# Worker tasks touch only their own packed buffers and cached read-only source data.
var _jobs: Array[ClipJob] = []
var _target_bodies: Array[RigidBody3D] = []


class ClipJob extends RefCounted:
	var components: Array
	var planes: Array[Plane] = []
	var seam: Plane
	var frame: Transform3D
	var first_component := 0
	var component_step := 1
	var is_ice := false
	var _faces: Array[PackedVector3Array] = []
	var _next_faces: Array[PackedVector3Array] = []
	var _tags := PackedInt32Array()
	var _next_tags := PackedInt32Array()
	var _vertices: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
	var _normals: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
	var _uvs: Array[PackedVector2Array] = [PackedVector2Array(), PackedVector2Array()]
	var _indices: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array()]
	var _colors: Array[PackedColorArray] = [PackedColorArray(), PackedColorArray()]
	var _tangents: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array()]
	var _face_colors := PackedColorArray()
	var _normal_basis := Basis.IDENTITY
	var _defer_transform := false

	func _init() -> void:
		_tags.resize(4096)
		_next_tags.resize(4096)

	func run() -> void:
		clear()
		_defer_transform = true
		_normal_basis = frame.basis.inverse().transposed()
		for index in range(first_component, components.size(), component_step):
			var component: Dictionary = components[index]
			var classification := _classify(component.bounds)
			if classification < 0:
				continue
			if is_ice and classification > 0:
				emit_uncut_component(component)
				continue
			var count := Clipper.clip_tagged_fracture_component(component, planes, seam, _faces, _tags,
				_next_faces, _next_tags)
			var faces := _faces if count >= 0 else _next_faces
			var tags := _tags if count >= 0 else _next_tags
			if count == 0:
				continue
			var base_faces: Array[PackedVector3Array] = component.faces
			var base_normals: PackedVector3Array = component.normals
			var base_slots: PackedByteArray = component.slots
			var base_colors: Array[PackedColorArray] = component.colors
			var base_uvs: Array[PackedVector2Array] = component.uvs
			var gradients_u: PackedVector3Array = component.gradient_u
			var gradients_v: PackedVector3Array = component.gradient_v
			var first_cap := base_faces.size()
			for i in absi(count):
				var tag := tags[i]
				var face := faces[i]
				if tag >= first_cap:
					emit_cap(face, planes[tag - first_cap].normal)
					continue
				var colors := base_colors[tag]
				if is_ice and colors.size() < 3:
					colors = PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE])
				var source_face := base_faces[tag]
				if face == source_face:
					if is_ice and base_slots[tag] == 0:
						_vertices[0].append_array(face)
						var n := base_normals[tag]
						_normals[0].append(n)
						_normals[0].append(n)
						_normals[0].append(n)
						_uvs[0].append_array(base_uvs[tag])
						_colors[0].append_array(colors)
					else:
						emit_face(face, base_slots[tag], base_normals[tag], colors, base_uvs[tag])
				else:
					if is_ice:
						colors = _interpolate_colors(face, source_face[0], colors, gradients_u[tag], gradients_v[tag])
					var uv := PackedVector2Array()
					var source_uv := base_uvs[tag]
					for point in face:
						var at := point - source_face[0]
						uv.append(source_uv[0] + (source_uv[1] - source_uv[0]) * at.dot(gradients_u[tag])
							+ (source_uv[2] - source_uv[0]) * at.dot(gradients_v[tag]))
					emit_face(face, base_slots[tag], base_normals[tag], colors, uv)
		var normal_frame := Transform3D(_normal_basis, Vector3.ZERO)
		for slot in 2:
			_vertices[slot] = frame * _vertices[slot]
			# ArrayMesh's octahedral normal encoder preserves direction through
			# anisotropic scaling. Transform the packed stream as a single job.
			_normals[slot] = normal_frame * _normals[slot]
		_defer_transform = false

	func _classify(bounds: AABB) -> int:
		var center := bounds.get_center()
		var half := bounds.size * 0.5
		var inside := 1
		for plane in planes:
			var distance := plane.distance_to(center)
			var radius := plane.normal.abs().dot(half)
			if distance - radius > EPS:
				return -1
			if distance + radius > 0.0:
				inside = 0
		return inside


	func emit_uncut_component(component: Dictionary) -> void:
		for slot in 2:
			var baked: Array = component.streams[slot]
			var start := _vertices[slot].size()
			var points: PackedVector3Array = baked[Mesh.ARRAY_VERTEX]
			_vertices[slot].append_array(points)
			if slot == 1:
				for i in points.size():
					_indices[slot].append(start + i)
			_normals[slot].append_array(baked[Mesh.ARRAY_NORMAL])
			_uvs[slot].append_array(baked[Mesh.ARRAY_TEX_UV])
			_colors[slot].append_array(baked[Mesh.ARRAY_COLOR])

	func _interpolate_colors(face: PackedVector3Array, origin: Vector3, colors: PackedColorArray,
			gradient_u: Vector3, gradient_v: Vector3) -> PackedColorArray:
		_face_colors.resize(face.size())
		var base := colors[0]
		var delta_u := colors[1] - base
		var delta_v := colors[2] - base
		for i in face.size():
			var at := face[i] - origin
			_face_colors[i] = base + delta_u * at.dot(gradient_u) + delta_v * at.dot(gradient_v)
		return _face_colors

	func emit_cap(face: PackedVector3Array, source_normal: Vector3) -> void:
		if not is_ice:
			emit_face(face, 1, source_normal)
			return
		var center := Vector3.ZERO
		for vertex in face:
			center += vertex
		center /= face.size()
		var normal := source_normal if _defer_transform else (_normal_basis * source_normal).normalized()
		var vertices := _vertices[1]
		var normals := _normals[1]
		var uv := _uvs[1]
		var colors := _colors[1]
		var indices := _indices[1]
		var center_id := vertices.size()
		var axis := source_normal.abs().max_axis_index()
		var out_center := center if _defer_transform else frame * center
		var boundary: PackedVector3Array = face if _defer_transform else frame * face
		vertices.append(out_center)
		vertices.append_array(boundary)
		normals.append(normal)
		uv.append(_project(center, axis))
		colors.append(Color(.16, .50, .55, .68))
		for i in face.size():
			var next := (i + 1) % face.size()
			normals.append(normal)
			uv.append(_project(face[i], axis))
			colors.append(Color(.84, .50, .65, .85))
			indices.append(center_id)
			indices.append(center_id + i + 1)
			indices.append(center_id + next + 1)

	func combine(other: ClipJob) -> void:
		for slot in 2:
			var offset := _vertices[slot].size()
			for index in other._indices[slot]:
				_indices[slot].append(index + offset)
			_vertices[slot].append_array(other._vertices[slot])
			_normals[slot].append_array(other._normals[slot])
			_uvs[slot].append_array(other._uvs[slot])
			_colors[slot].append_array(other._colors[slot])
			_tangents[slot].append_array(other._tangents[slot])

	func clear() -> void:
		for slot in 2:
			_vertices[slot].clear()
			_normals[slot].clear()
			_uvs[slot].clear()
			_colors[slot].clear()
			_indices[slot].clear()
			_tangents[slot].clear()

	static func _project(point: Vector3, axis: int) -> Vector2:
		match axis:
			Vector3.AXIS_X: return Vector2(point.z, point.y)
			Vector3.AXIS_Y: return Vector2(point.x, point.z)
		return Vector2(point.x, point.y)

	func emit_face(face: PackedVector3Array, slot: int, source_normal: Vector3,
			colors := PackedColorArray(), source_uv := PackedVector2Array()) -> void:
		var normal := source_normal if _defer_transform else (_normal_basis * source_normal).normalized()
		if normal.is_zero_approx():
			return
		var vertices := _vertices[slot]
		var normals := _normals[slot]
		var uv := _uvs[slot]
		var output_colors := _colors[slot]
		var indices := _indices[slot]
		var start := vertices.size()
		var axis := source_normal.abs().max_axis_index()
		var points: PackedVector3Array = face if _defer_transform else frame * face
		if is_ice and slot == 0 and face.size() > 3:
			# Keep exterior streams unindexed so worker concatenation is a bulk
			# copy. Only clipped polygons need triangulation here.
			for i in range(1, face.size() - 1):
				for j in [0, i, i + 1]:
					vertices.append(points[j])
					normals.append(normal)
					uv.append(source_uv[j] if j < source_uv.size() else _project(face[j], axis))
					output_colors.append(colors[j] if j < colors.size() else Color(.22, .50, .50, .55))
			return
		vertices.append_array(points)
		for i in face.size():
			normals.append(normal)
		if not is_ice or slot == 1:
			for i in range(1, face.size() - 1):
				indices.append(start)
				indices.append(start + i)
				indices.append(start + i + 1)
		if not source_uv.is_empty():
			uv.append_array(source_uv)
		else:
			for point in face:
				uv.append(_project(point, axis))
		if not colors.is_empty():
			output_colors.append_array(colors)
		else:
			var material_color := Color(.28, .04, 0.0, 1.0) if slot == 0 else Color(.44, .45, .47)
			if is_ice:
				material_color = Color(.22, .50, .50, .55)
			for _i in face.size():
				output_colors.append(material_color)
		if not is_ice:
			normal = (_normal_basis * source_normal).normalized()
			var u := Vector3.BACK if axis == Vector3.AXIS_X else Vector3.RIGHT
			var v := Vector3.BACK if axis == Vector3.AXIS_Y else Vector3.UP
			var tangent := (_normal_basis * v).cross(normal).normalized()
			if tangent.dot(frame.basis * u) < 0.0:
				tangent = -tangent
			var handedness := 1.0 if normal.cross(tangent).dot(frame.basis * v) >= 0.0 else -1.0
			var attributes := PackedFloat32Array([tangent.x, tangent.y, tangent.z, handedness])
			for _i in face.size():
				_tangents[slot].append_array(attributes)

	func write_mesh(mesh: ArrayMesh, materials: Array) -> void:
		mesh.clear_surfaces()
		for slot in 2:
			if _vertices[slot].is_empty():
				continue
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = _vertices[slot]
			arrays[Mesh.ARRAY_NORMAL] = _normals[slot]
			arrays[Mesh.ARRAY_TEX_UV] = _uvs[slot]
			arrays[Mesh.ARRAY_COLOR] = _colors[slot]
			if not _indices[slot].is_empty():
				arrays[Mesh.ARRAY_INDEX] = _indices[slot]
			if not _tangents[slot].is_empty():
				arrays[Mesh.ARRAY_TANGENT] = _tangents[slot]
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			mesh.surface_set_material(mesh.get_surface_count() - 1, materials[slot])


var _followers: Array[MeshInstance3D] = []
var _follow_bodies: Array[WeakRef] = []
var _follow_scales: Array[Vector3] = []


func advance_mounts() -> void:
	for i in _followers.size():
		if not _follow_bodies[i]:
			continue
		var body: Node3D = _follow_bodies[i].get_ref()
		if not is_instance_valid(body) or not body.is_inside_tree():
			_follow_bodies[i] = null
			_followers[i].mesh = null
			_followers[i].hide()
		else:
			_followers[i].global_transform = body.global_transform.scaled_local(_follow_scales[i])


func sample_partition_phase(body_id: int, deformation: Vector3) -> void:
	for i in _follow_bodies.size():
		var body: Node3D = _follow_bodies[i].get_ref() if _follow_bodies[i] else null
		if not is_instance_valid(body) or body.get_instance_id() != body_id:
			continue
		_follow_scales[i] = deformation
		if deformation.is_zero_approx():
			_follow_bodies[i] = null
			_followers[i].mesh = null
			_followers[i].hide()
		return


func warmup(host: Node3D = null) -> void:
	if not _meshes.is_empty():
		return
	warmup_solid_geometry()
	for i in SHARD_SLOTS + STUMP_SLOTS:
		_meshes.append(ArrayMesh.new())
	# Keep each leased mesh's physical modulation independent. Every copy
	# comes from the existing solid pair and is created before any cast.
	for medium in ["ice", "rock"]:
		var base := Media.solid_pair(medium)
		var per_slot: Array = []
		for i in _meshes.size():
			var pair: Array[Material] = []
			for s_i in base.size():
				var material: Material = base[s_i]
				var paint: Material = material
				if medium == "ice":
					var vm := Media.build_stylized_ice_material(s_i == 1, false)
					paint = vm
					Bus.warm_modulation(paint)
				elif material is ShaderMaterial:
					paint = material.duplicate(false) as Material
					Bus.warm_modulation(paint)
				pair.append(paint)
			per_slot.append(pair)
		_paints[medium] = per_slot
	_owners.resize(_meshes.size())
	if is_instance_valid(host):
		_follow_bodies.resize(_meshes.size())
		_follow_scales.resize(_meshes.size())
		for i in _meshes.size():
			var view := MeshInstance3D.new()
			view.hide()
			host.add_child(view)
			_followers.append(view)
	for i in MAX_CELLS * BATCH_WIDTH:
		_jobs.append(ClipJob.new())
	var seed_job := _jobs[0]
	seed_job.is_ice = false
	seed_job.frame = Transform3D.IDENTITY
	seed_job.components = [_sources.rock.components[0]]
	seed_job.run()
	for i in mini(8, _meshes.size()):
		seed_job.write_mesh(_meshes[i], Media.solid_pair("ice"))
		_meshes[i].clear_surfaces()
	var source: Array = _sources.rock.components
	for i in MAX_CLIP_WORKERS:
		var clip := _jobs[i]
		clip.frame = Transform3D.IDENTITY
		clip.is_ice = false
		clip.components = [source[i % source.size()]]
		var normal := Vector3(0.60, 0.64, 0.48).normalized()
		var bounds: AABB = clip.components[0].bounds
		clip.planes.assign([Plane(normal, bounds.get_center())])
	var warm_batch := WorkerThreadPool.add_group_task(_warmup_worker, MAX_CLIP_WORKERS, MAX_CLIP_WORKERS, true)
	WorkerThreadPool.wait_for_group_task_completion(warm_batch)


func _warmup_worker(index: int) -> void:
	_jobs[index].run()


static func warmup_solid_geometry() -> void:
	if not _sources.is_empty():
		return
	Media.warmup_solid_pairs()
	IceKit.warmup_all()
	_sources = {
		"rock": _rock_source(),
		"ice_lance": _scene_source(IceLanceScene),
		"ice_crest": _scene_source(IceCrestScene),
		"ice_spire": _kit_spire_source(),
	}
	var job := ClipJob.new()
	for key: String in _sources:
		if _sources[key].is_empty() or _sources[key].get("components", []).is_empty():
			_sources[key] = _rock_source()
		job.is_ice = key.begins_with("ice")
		job.frame = Transform3D.IDENTITY
		job.components = _sources[key].components
		job.run()
		var mesh := ArrayMesh.new()
		job.write_mesh(mesh, Media.solid_pair("ice" if job.is_ice else "rock"))
		_sources[key].mesh = mesh
		if not _sources[key].has("intact_mesh"):
			_sources[key].intact_mesh = mesh


static func source_key(anchor_mode: String, medium: String, span := Vector3.ONE) -> String:
	if Media.key_for(medium) != "ice":
		return "rock"
	if anchor_mode.begins_with("airborne"):
		return "ice_lance"
	if span.y > maxf(span.x, span.z) * 1.15:
		return "ice_spire"
	return "ice_crest"


static func is_baked_kit_source(anchor_mode: String, medium: String, span := Vector3.ONE) -> bool:
	return source_key(anchor_mode, medium, span) == "ice_spire"


static func solid_mesh(anchor_mode: String, medium: String, span := Vector3.ONE) -> Mesh:
	warmup_solid_geometry()
	var entry: Dictionary = _sources.get(source_key(anchor_mode, medium, span), _sources.rock)
	return entry.get("intact_mesh", entry.mesh)


static func solid_source_frame(envelope_min: Vector3, envelope_max: Vector3,
		_anchor_mode: String, _medium: String) -> Transform3D:
	return Transform3D(Basis.from_scale(envelope_max - envelope_min), envelope_min)


static func _scene_source(scene: PackedScene) -> Dictionary:
	if scene == null:
		return {}
	var root := scene.instantiate()
	var meshes: Array[MeshInstance3D] = []
	if root is MeshInstance3D:
		meshes.append(root)
	for child in root.find_children("*", "MeshInstance3D", true, false):
		meshes.append(child as MeshInstance3D)
	var out := _normalized_meshes_source(meshes)
	root.free()
	return out


static func _kit_spire_source() -> Dictionary:
	var raw_mesh := IceKit.get_kit_mesh("spire")
	if raw_mesh == null or raw_mesh.get_surface_count() == 0:
		return {}
	var mi := MeshInstance3D.new()
	mi.mesh = raw_mesh
	var out := _normalized_meshes_source([mi])
	# Preserve welded CUSTOM0/CUSTOM1 melt deltas on the intact spire mesh normalized to [0,1]^3.
	var bounds := raw_mesh.get_aabb()
	var span := bounds.size.max(Vector3.ONE * 1.0e-5)
	var intact := ArrayMesh.new()
	for s in raw_mesh.get_surface_count():
		var arr := raw_mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var norm_verts := PackedVector3Array()
		norm_verts.resize(verts.size())
		for i in verts.size():
			var v := verts[i]
			norm_verts[i] = Vector3((v.x - bounds.position.x) / span.x, (v.y - bounds.position.y) / span.y, (v.z - bounds.position.z) / span.z)
		arr[Mesh.ARRAY_VERTEX] = norm_verts
		var fmt := raw_mesh.surface_get_format(s)
		if arr[Mesh.ARRAY_CUSTOM0] is PackedFloat32Array:
			var c0: PackedFloat32Array = arr[Mesh.ARRAY_CUSTOM0]
			var scaled_c0 := PackedFloat32Array()
			scaled_c0.resize(c0.size())
			for i in range(0, c0.size(), 4):
				scaled_c0[i] = c0[i] / span.x
				scaled_c0[i + 1] = c0[i + 1] / span.y
				scaled_c0[i + 2] = c0[i + 2] / span.z
				scaled_c0[i + 3] = c0[i + 3]
			arr[Mesh.ARRAY_CUSTOM0] = scaled_c0
		var flags := fmt & (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT | Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
		intact.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, flags)
		intact.surface_set_material(s, Media.build_stylized_ice_material(s > 0, true))
	out.intact_mesh = intact
	mi.free()
	return out


static func _normalized_meshes_source(meshes: Array[MeshInstance3D]) -> Dictionary:
	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)
	var collected: Array[Dictionary] = []
	for mi in meshes:
		if mi.mesh == null:
			continue
		var xform := mi.transform
		for s in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(s)
			if arrays.is_empty() or not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array:
				continue
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for v in verts:
				var p := xform * v
				lo = lo.min(p)
				hi = hi.max(p)
			collected.append({"arrays": arrays, "xform": xform, "slot": mini(s, 1)})
	if collected.is_empty() or not lo.is_finite() or not hi.is_finite():
		return {}
	var span := (hi - lo).max(Vector3.ONE * 1.0e-5)
	var faces: Array[PackedVector3Array] = []
	var colors: Array[PackedColorArray] = []
	var uvs: Array[PackedVector2Array] = []
	var slots := PackedByteArray()
	for entry in collected:
		var arrays: Array = entry.arrays
		var xform: Transform3D = entry.xform
		var slot: int = entry.slot
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var col_arr: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] is PackedColorArray else PackedColorArray()
		var uv_arr: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV] if arrays[Mesh.ARRAY_TEX_UV] is PackedVector2Array else PackedVector2Array()
		var idx_arr: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array else PackedInt32Array()
		var tri_count := (idx_arr.size() if not idx_arr.is_empty() else verts.size()) / 3
		for t in tri_count:
			var i0 := idx_arr[t * 3] if not idx_arr.is_empty() else t * 3
			var i1 := idx_arr[t * 3 + 1] if not idx_arr.is_empty() else t * 3 + 1
			var i2 := idx_arr[t * 3 + 2] if not idx_arr.is_empty() else t * 3 + 2
			var p0 := ((xform * verts[i0]) - lo) / span
			var p1 := ((xform * verts[i1]) - lo) / span
			var p2 := ((xform * verts[i2]) - lo) / span
			if (p2 - p0).cross(p1 - p0).length_squared() < 1.0e-12:
				continue
			faces.append(PackedVector3Array([p0, p1, p2]))
			var c0 := col_arr[i0] if i0 < col_arr.size() else Color.WHITE
			var c1 := col_arr[i1] if i1 < col_arr.size() else Color.WHITE
			var c2 := col_arr[i2] if i2 < col_arr.size() else Color.WHITE
			colors.append(PackedColorArray([c0, c1, c2]))
			var u0 := uv_arr[i0] if i0 < uv_arr.size() else Vector2(p0.x, p0.y)
			var u1 := uv_arr[i1] if i1 < uv_arr.size() else Vector2(p1.x, p1.y)
			var u2 := uv_arr[i2] if i2 < uv_arr.size() else Vector2(p2.x, p2.y)
			uvs.append(PackedVector2Array([u0, u1, u2]))
			slots.append(slot)
	return {"components": [_component(faces, slots, colors, uvs)]} if not faces.is_empty() else {}


static func _component(faces: Array[PackedVector3Array], slots: PackedByteArray,
		colors: Array[PackedColorArray] = [], source_uvs: Array[PackedVector2Array] = []) -> Dictionary:
	var bounds := AABB(faces[0][0], Vector3.ZERO)
	var unique := {}
	for face in faces:
		for point in face:
			bounds = bounds.expand(point)
			unique[point] = true
	var convex := true
	var normals := PackedVector3Array()
	var gradient_u := PackedVector3Array()
	var gradient_v := PackedVector3Array()
	var uvs: Array[PackedVector2Array] = []
	for face in faces:
		var u := face[1] - face[0]
		var v := face[2] - face[0]
		var cross := v.cross(u)
		var normal := cross.normalized()
		normals.append(normal)
		var axis := normal.abs().max_axis_index()
		var uv := PackedVector2Array()
		if source_uvs.is_empty():
			for point in face:
				uv.append(ClipJob._project(point, axis))
		else:
			uv = source_uvs[uvs.size()]
		uvs.append(uv)
		var area_squared := maxf(1.0e-20, cross.length_squared())
		gradient_u.append(cross.cross(v) / area_squared)
		gradient_v.append(u.cross(cross) / area_squared)
		if convex:
			var plane := Plane(normal, face[0])
			for point: Vector3 in unique:
				if plane.distance_to(point) > EPS:
					convex = false
					break
	if colors.is_empty():
		colors.resize(faces.size())
		colors.fill(PackedColorArray())
	var streams: Array[Array] = []
	for slot in 2:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		var vertices := PackedVector3Array()
		var vertex_normals := PackedVector3Array()
		var uv := PackedVector2Array()
		var vertex_colors := PackedColorArray()
		for i in faces.size():
			if slots[i] == slot:
				vertices.append_array(faces[i])
				uv.append_array(uvs[i])
				vertex_colors.append_array(colors[i])
				for _j in 3:
					vertex_normals.append(normals[i])
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = vertex_normals
		arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_COLOR] = vertex_colors
		streams.append(arrays)
	return {"bounds": bounds, "faces": faces, "slots": slots, "convex": convex, "colors": colors,
		"normals": normals, "uvs": uvs, "gradient_u": gradient_u, "gradient_v": gradient_v, "streams": streams}


static func _rock_source() -> Dictionary:
	var rim := PackedVector2Array([Vector2(.18, 0), Vector2(.79, .03), Vector2(1, .23),
		Vector2(.96, .79), Vector2(.77, 1), Vector2(.18, .95), Vector2(0, .72), Vector2(.03, .24)])
	var points := PackedVector3Array()
	for ring in 3:
		for i in rim.size():
			var p := rim[i]
			if ring == 0:
				p = p.lerp(Vector2(.5, .5), .085)
			elif ring == 2:
				p = p.lerp(Vector2(.49, .56), .27)
			var y := 0.0 if ring == 0 else (.21 + .04 * sin(i * 3.0) if ring == 1 else .87 + .13 * cos(i * .72))
			points.append(Vector3(p.x, y, p.y))
	var faces: Array[PackedVector3Array] = []
	var slots := PackedByteArray()
	for ring in 2:
		for i in rim.size():
			var j := (i + 1) % rim.size()
			var a := i + ring * rim.size()
			var b := j + ring * rim.size()
			_rock_face(faces, slots, points[a], points[b], points[b + rim.size()])
			_rock_face(faces, slots, points[a], points[b + rim.size()], points[a + rim.size()])
	for i in rim.size():
		var j := (i + 1) % rim.size()
		_rock_face(faces, slots, Vector3(.5, 0, .5), points[i], points[j])
		_rock_face(faces, slots, Vector3(.49, .97, .56), points[i + 16], points[j + 16])
	return {"components": [_component(faces, slots)]}


static func _rock_face(faces: Array[PackedVector3Array], slots: PackedByteArray,
		a: Vector3, b: Vector3, c: Vector3) -> void:
	var outward := (a + b + c) / 3.0 - Vector3.ONE * 0.5
	faces.append(PackedVector3Array([a, c, b] if (b - a).cross(c - a).dot(outward) > 0.0 else [a, b, c]))
	slots.append(0)


func dress_fracture_commit(parent_body: RigidBody3D, stump_body: RigidBody3D,
		shard_bodies: Array, detach_packet: Dictionary) -> bool:
	var start := Time.get_ticks_usec()
	var medium: String = detach_packet.get("medium_profile", detach_packet.get("medium", "ice"))
	if Media.solid_pair(medium).is_empty() or shard_bodies.size() > SHARD_SLOTS:
		return false
	if (not shard_bodies.is_empty() or is_instance_valid(stump_body)) \
			and (not is_instance_valid(stump_body) or stump_body.has_meta(&"medium_fracture_visual")) \
			and shard_bodies.all(func(shard): return is_instance_valid(shard) and shard.has_meta(&"medium_fracture_visual")):
		var modulation: Dictionary = detach_packet.get("modulation", {})
		_forward_mounted(stump_body, modulation)
		for shard: RigidBody3D in shard_bodies:
			_forward_mounted(shard, modulation)
		return true
	_target_bodies.clear()
	if is_instance_valid(stump_body):
		if not _prepare_jobs(stump_body, detach_packet, "", true):
			return false
	var stump_job_count := _target_bodies.size()
	for body: RigidBody3D in shard_bodies:
		if not _prepare_jobs(body, detach_packet, String(body.get_meta("world_id", "")), false):
			return false
	var job_count := _target_bodies.size()
	if job_count == 0:
		return false
	var tasks := job_count * BATCH_WIDTH
	var batch := WorkerThreadPool.add_group_task(_run_job.bind(tasks), tasks, mini(tasks, MAX_CLIP_WORKERS), true, "Fracture clip")
	WorkerThreadPool.wait_for_group_task_completion(batch)
	for i in job_count:
		var first := i * BATCH_WIDTH
		for offset in range(1, BATCH_WIDTH):
			_jobs[first].combine(_jobs[first + offset])
	var success := true
	if stump_job_count > 0:
		for i in range(1, stump_job_count):
			_jobs[0].combine(_jobs[i * BATCH_WIDTH])
		success = _mount(stump_body, medium, true, _jobs[0], detach_packet.get("modulation", {}))
	for i in range(stump_job_count, job_count):
		success = _mount(_target_bodies[i], medium, false, _jobs[i * BATCH_WIDTH], detach_packet.get("modulation", {})) and success
	if is_instance_valid(parent_body) and parent_body != stump_body and success:
		parent_body.hide()
	_target_bodies.clear()
	last_commit_ms = (Time.get_ticks_usec() - start) * 0.001
	return success


func _forward_mounted(body: RigidBody3D, modulation: Dictionary) -> void:
	if not is_instance_valid(body) or modulation.is_empty():
		return
	var view: MeshInstance3D = body.get_meta(&"medium_fracture_view", null)
	if is_instance_valid(view) and view.mesh:
		var slot_index: int = body.get_meta(&"medium_fracture_slot", -1)
		var medium: String = body.get_meta(&"medium_fracture_medium", "")
		if slot_index >= 0 and _meshes[slot_index] == view.mesh and _paints.has(medium):
			_apply_material_overrides(view, medium, slot_index, modulation)


func _run_job(index: int, tasks: int) -> void:
	# Start the shard jobs ahead of the shallow retained shoulders.
	_jobs[tasks - 1 - index].run()


## Clip the intact curved skin, once per partition, with the same planes
## that separated the convex colliders. Never fit a generic block to the arc.
func dress_cut_surface(surface: MeshInstance3D, shards: Array[RigidBody3D], packet: Dictionary) -> bool:
	var views: Array[MeshInstance3D] = [surface]
	var source := _normalized_meshes_source(views)
	if source.is_empty() or shards.is_empty():
		return false
	var bounds := surface.transform * surface.get_aabb()
	var local := packet.duplicate()
	local.parent_envelope_min = bounds.position
	local.parent_envelope_max = bounds.end
	for shard in shards:
		var id := String(shard.get_meta("world_id", ""))
		if not dress_shard_from_planes(shard, local, id, false, source):
			dress_collider(shard, String(packet.get("medium", "")))
	return true


func dress_shard_from_planes(body: RigidBody3D, packet: Dictionary, shard_id: String,
		stump := false, source: Dictionary = {}) -> bool:
	_target_bodies.clear()
	if not _prepare_jobs(body, packet, shard_id, stump, source):
		return false
	for i in _target_bodies.size():
		var job := _jobs[i * BATCH_WIDTH]
		job.component_step = 1
		job.run()
	if _target_bodies.size() == 2:
		_jobs[0].combine(_jobs[BATCH_WIDTH])
	_target_bodies.clear()
	return _mount(body, packet.get("medium_profile", packet.get("medium", "ice")), stump, _jobs[0], packet.get("modulation", {}))


func _prepare_jobs(body: RigidBody3D, packet: Dictionary, shard_id: String, stump: bool,
		source: Dictionary = {}) -> bool:
	if _meshes.is_empty() or not is_instance_valid(body):
		return false
	var medium: String = packet.get("medium_profile", packet.get("medium", "ice"))
	if Media.solid_pair(medium).is_empty():
		return false
	var first: Vector3 = packet.get("parent_envelope_min", Vector3.ZERO)
	var size: Vector3 = packet.get("parent_envelope_max", first) - first
	if size[size.min_axis_index()] <= EPS:
		return false
	var anchor_mode: String = packet.get("anchor_mode", "ground_rooted")
	if source.is_empty():
		source = _sources.get(source_key(anchor_mode, medium, size), _sources.rock)
	var source_frame := solid_source_frame(first, first + size, anchor_mode, medium)
	var source_bounds := AABB(Vector3.ZERO, Vector3.ONE)
	var centroid: Vector3 = packet.get("shard_centroids_local", {}).get(shard_id, Vector3.ZERO)
	var basis: Basis = packet.get("shard_bases_parent_local", {}).get(shard_id, Basis.IDENTITY)
	var to_body := Transform3D(basis, centroid).affine_inverse()
	var cells: Array
	if stump:
		cells = packet.get("stump_plane_cells", [])
		if cells.is_empty():
			cells = [packet.get("stump_cut_planes", [])]
	else:
		cells = [packet.get("shard_cut_planes", {}).get(shard_id, [])]
	if _target_bodies.size() + cells.size() > MAX_CELLS:
		return false
	for cell: Array in cells:
		if cell.is_empty():
			return false
		var first_job := _target_bodies.size() * BATCH_WIDTH
		var job := _jobs[first_job]
		job.planes.clear()
		job.seam = Plane()
		for p: Plane in cell:
			var n := source_frame.basis.transposed() * p.normal
			var cut := Plane(n, p.d - p.normal.dot(source_frame.origin)).normalized()
			# The aligned parent source already lies inside the six box faces.
			if cut.normal.dot(source_bounds.get_center()) + cut.normal.abs().dot(source_bounds.size * 0.5) <= cut.d + EPS:
				continue
			if stump and cells.size() > 1 and not _matches_plane(p, packet.stump_cut_planes):
				job.seam = cut
			else:
				job.planes.append(cut)
		job.planes.sort_custom(func(a: Plane, b: Plane) -> bool:
			return a.distance_to(source_bounds.get_center()) > b.distance_to(source_bounds.get_center()))
		if job.seam.normal != Vector3.ZERO:
			job.planes.append(job.seam)
		job.frame = to_body * source_frame
		job.components = source.components
		job.is_ice = Media.key_for(medium) == "ice"
		job.first_component = 0
		job.component_step = BATCH_WIDTH
		for offset in range(1, BATCH_WIDTH):
			var slice := _jobs[first_job + offset]
			slice.planes.assign(job.planes)
			slice.seam = job.seam
			slice.frame = job.frame
			slice.components = job.components
			slice.is_ice = job.is_ice
			slice.first_component = offset
			slice.component_step = BATCH_WIDTH
		_target_bodies.append(body)
	return true


static func _matches_plane(wanted: Plane, planes: Array) -> bool:
	for plane: Plane in planes:
		if plane.is_equal_approx(wanted):
			return true
	return false


func dress_partition_skin(body: RigidBody3D, geometry: Dictionary) -> bool:
	var job := _jobs[0]
	job.clear()
	job.is_ice = true
	var points: PackedVector3Array = geometry.vertices
	var tags: Array = geometry.tags
	for i in range(0, points.size(), 3):
		var face := PackedVector3Array([points[i], points[i + 1], points[i + 2]])
		_emit_collider_face(job, face, tags[i], Transform3D.IDENTITY)
	return _mount(body, "ice", false, job)


func dress_collider(body: RigidBody3D, medium: String, stump := false) -> bool:
	if _meshes.is_empty() or Media.solid_pair(medium).is_empty():
		return false
	var job := _jobs[0]
	job.clear()
	job.is_ice = medium == "ice"
	for shape_node in body.get_children():
		if not shape_node is CollisionShape3D or not shape_node.shape:
			continue
		var shape: Shape3D = shape_node.shape
		if shape is ConvexPolygonShape3D and _copy_partition_skin(body, shape_node.transform, job):
			continue
		var planes: Array[Plane] = []
		var points: PackedVector3Array
		if shape is ConvexPolygonShape3D:
			points = shape.points
		elif shape is BoxShape3D:
			planes = Geometry3D.build_box_planes(shape.size * 0.5)
			points = Geometry3D.compute_convex_mesh_points(planes)
		else:
			continue
		for face in ConvexFaces.convex_faces(points, planes):
			_emit_collider_face(job, face, 0, shape_node.transform)
	return _mount(body, medium, stump, job)


## Water-cell fracture already emits the original collider triangles with
## exterior/cut vertex colours. Preserve those exact faces in separate slots.
func _copy_partition_skin(body: RigidBody3D, pose: Transform3D, job: ClipJob) -> bool:
	for view in body.get_children():
		if not view is MeshInstance3D or not view.mesh is ArrayMesh or view.mesh.get_surface_count() != 1 \
				or not view.transform.is_equal_approx(pose):
			continue
		var arrays: Array = view.mesh.surface_get_arrays(0)
		if not arrays[Mesh.ARRAY_COLOR] is PackedColorArray or arrays[Mesh.ARRAY_INDEX] != null:
			continue
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		if points.size() != colors.size() or points.size() % 3 != 0:
			continue
		for i in range(0, points.size(), 3):
			_emit_collider_face(job, PackedVector3Array([points[i], points[i + 1], points[i + 2]]),
				int(colors[i].r < 0.5), pose)
		return true
	return false


static func _emit_collider_face(job: ClipJob, face: PackedVector3Array, slot: int, pose: Transform3D) -> void:
	job.frame = pose
	job._normal_basis = pose.basis.inverse().transposed()
	var normal := (face[2] - face[0]).cross(face[1] - face[0]).normalized()
	if slot == 1:
		job.emit_cap(face, normal)
	else:
		job.emit_face(face, 0, normal)


func _mount(body: RigidBody3D, medium: String, stump: bool, job: ClipJob, modulation := {}) -> bool:
	if job._vertices[0].is_empty() and job._vertices[1].is_empty():
		return false
	var view: MeshInstance3D
	for child in body.get_children():
		if child is MeshInstance3D:
			view = child
			break
	var index := -1
	if is_instance_valid(view):
		index = _acquire(view, stump)
	elif not _followers.is_empty():
		index = _acquire(null, stump)
		if index >= 0:
			view = _followers[index]
			_owners[index] = weakref(view)
			_follow_bodies[index] = weakref(body)
			_follow_scales[index] = Vector3.ONE
	if index < 0:
		return false
	var mesh := _meshes[index]
	var source_pair := Media.solid_pair(medium)
	job.write_mesh(mesh, source_pair)
	view.material_override = null
	view.mesh = mesh
	_apply_material_overrides(view, medium, index, modulation)
	if view.get_parent() == body:
		view.transform = Transform3D.IDENTITY
	else:
		view.global_transform = body.global_transform
	view.show()
	body.set_meta(&"medium_fracture_visual", true)
	body.set_meta(&"medium_fracture_view", view)
	body.set_meta(&"medium_fracture_slot", index)
	body.set_meta(&"medium_fracture_medium", medium)
	if stump:
		for child in body.get_children():
			if child is MeshInstance3D and child != view:
				child.hide()
	return true


func _apply_material_overrides(view: MeshInstance3D, medium: String, index: int, modulation: Dictionary) -> void:
	var source_pair := Media.solid_pair(medium)
	var paints: Array = _paints[medium][index]
	for slot in view.mesh.get_surface_count():
		var source_slot := 1 if view.mesh.surface_get_material(slot) == source_pair[1] else 0
		var paint: Material = paints[source_slot]
		if not modulation.is_empty() and paint != source_pair[source_slot]:
			Bus.forward_modulation(paint, modulation)
			view.set_surface_override_material(slot, paint)
		else:
			view.set_surface_override_material(slot, null)


func _acquire(view: MeshInstance3D, stump: bool) -> int:
	var ring := int(stump)
	var start := SHARD_SLOTS if stump else 0
	var capacity := STUMP_SLOTS if stump else SHARD_SLOTS
	for offset in capacity:
		var i := start + posmod(_cursor[ring] - start + offset, capacity)
		var owner: MeshInstance3D = _owners[i].get_ref() if _owners[i] else null
		if is_instance_valid(owner) and owner != view and owner.mesh == _meshes[i]:
			continue
		_owners[i] = weakref(view) if is_instance_valid(view) else null
		_cursor[ring] = i + 1
		return i
	pool_overflow_count += 1
	return -1
