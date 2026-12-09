extends RefCounted
## Convex polygon recovery shared by physical partitioning and the art mesh fallback.
const EPS := 0.00001


static func face(points: PackedVector3Array, plane: Plane) -> PackedVector3Array:
	var face: Array[Vector3] = []
	var center := Vector3.ZERO
	for point in points:
		if absf(plane.distance_to(point)) <= EPS:
			face.append(point)
			center += point
	if face.size() < 3:
		return PackedVector3Array()
	center /= face.size()
	var u := (face[0] - center).normalized()
	var v := plane.normal.cross(u)
	face.sort_custom(func(a: Vector3, b: Vector3) -> bool:
		return atan2((a - center).dot(v), (a - center).dot(u)) < atan2((b - center).dot(v), (b - center).dot(u)))
	return PackedVector3Array(face)


## Recover outward-wound faces from collider points without creating a mesh.
static func convex_faces(points: PackedVector3Array, planes: Array[Plane] = []) -> Array[PackedVector3Array]:
	var faces: Array[PackedVector3Array] = []
	if points.size() < 4:
		return faces
	for plane in (hull_planes(points) if planes.is_empty() else planes):
		var face := face(points, plane)
		if face.size() >= 3:
			face.reverse()
			faces.append(face)
	return faces


static func hull_planes(points: PackedVector3Array) -> Array[Plane]:
	var b := 1
	for i in range(2, points.size()):
		if points[0].distance_squared_to(points[i]) > points[0].distance_squared_to(points[b]):
			b = i
	var c := -1
	var best := EPS * EPS
	for i in range(1, points.size()):
		var area := (points[b] - points[0]).cross(points[i] - points[0]).length_squared()
		if area > best:
			best = area
			c = i
	if c < 0:
		return []
	var base := Plane(points[0], points[b], points[c])
	var d := -1
	best = EPS
	for i in range(1, points.size()):
		var distance := absf(base.distance_to(points[i]))
		if distance > best:
			best = distance
			d = i
	if d < 0:
		return []
	var inside := (points[0] + points[b] + points[c] + points[d]) * 0.25
	var faces: Array[Vector3i] = [Vector3i(0, b, c), Vector3i(0, b, d), Vector3i(0, c, d), Vector3i(b, c, d)]
	for i in range(1, points.size()):
		if i in [b, c, d]:
			continue
		var kept: Array[Vector3i] = []
		var horizon := {}
		for face in faces:
			if _outward_plane(points, face, inside).distance_to(points[i]) <= EPS:
				kept.append(face)
				continue
			for edge in [Vector2i(face.x, face.y), Vector2i(face.y, face.z), Vector2i(face.z, face.x)]:
				var key := Vector2i(mini(edge.x, edge.y), maxi(edge.x, edge.y))
				if not horizon.erase(key):
					horizon[key] = true
		for edge: Vector2i in horizon:
			kept.append(Vector3i(edge.x, edge.y, i))
		faces = kept
	var planes: Array[Plane] = []
	for face in faces:
		var plane := _outward_plane(points, face, inside)
		if plane.normal.is_zero_approx() or planes.any(func(old: Plane):
			return old.normal.distance_squared_to(plane.normal) < EPS * EPS and absf(old.d - plane.d) < EPS):
			continue
		planes.append(plane)
	return planes


static func _outward_plane(points: PackedVector3Array, face: Vector3i, inside: Vector3) -> Plane:
	var plane := Plane(points[face.x], points[face.y], points[face.z])
	return -plane if plane.distance_to(inside) > 0.0 else plane


