extends RefCounted
## Transport the local coordinates of a painted material on a detached sample.
## Only (world, generation, lot, serial) identifies an ink anchor.
## A change of projection or of connected component never re-seeds it.
var _previous := PackedVector3Array()
var _labels := PackedVector3Array()
var _neighbours: Array[PackedInt32Array] = []
var _basis: Array[Basis] = []
var _turn: Array[Basis] = []
var _centers := PackedVector4Array()
var _u := PackedVector4Array()
var _v := PackedVector4Array()
var _w := PackedVector4Array()
var _motion := PackedVector4Array()
var _geometry := PackedVector4Array()
const MAX_BOUNDARIES := 16


func _init(capacity: int) -> void:
	_geometry.resize(capacity + 1 + 2*MAX_BOUNDARIES)
	for a in [_centers, _u, _v, _w, _motion]:
		a.resize(capacity)


func reset() -> void:
	_previous.clear()
	_labels.clear()
	_basis.clear()
	_turn.clear()
	_neighbours.clear()


# A receiver can remove arbitrary entries. Compact the surviving history
# using stable ledger serials. The old neighbour list must be remapped too.
func retain(rows: PackedInt32Array) -> void:
	if rows.size() == _previous.size():
		return
	var table := PackedInt32Array()
	table.resize(_previous.size())
	table.fill(-1)
	for i in rows.size():
		table[rows[i]] = i
	for i in rows.size():
		var src := rows[i]
		_previous[i] = _previous[src]
		_labels[i] = _labels[src]
		_basis[i] = _basis[src]
		_turn[i] = _turn[src]
		var remaining := PackedInt32Array()
		for j in _neighbours[src]:
			if table[j] >= 0:
				remaining.append(table[j])
		_neighbours[i] = remaining
	_previous.resize(rows.size())
	_labels.resize(rows.size())
	_basis.resize(rows.size())
	_turn.resize(rows.size())
	_neighbours.resize(rows.size())


func _seed(points: PackedVector3Array, speeds: PackedVector3Array, pitch: float,
		serials: PackedInt64Array, parents: PackedInt64Array) -> void:
	var mean := Vector3.ZERO
	for p in points:
		mean += p
	mean /= points.size()
	for i in range(_labels.size(), points.size()):
		# A newly admitted parcel starts at the upstream edge of the
		# preceding chart. Existing material keeps all its coordinates.
		var q := points[i] - mean
		var parent := -1
		if not parents.is_empty() and parents[i] > 0:
			parent = serials.find(parents[i])
		if parent >= 0:
			# A finer numerical sample inherits the parent's material chart.
			q = _labels[parent] + _basis[parent].inverse() * (points[i]-points[parent])
		elif not _previous.is_empty():
			q = _labels[i - 1] - speeds[i].normalized() * pitch
		_labels.append(q)
		_basis.append(_basis[parent] if parent >= 0 else Basis.IDENTITY)
		_turn.append(_turn[parent] if parent >= 0 else Basis.IDENTITY)


func _add(a: Basis, b: Basis) -> Basis:
	return Basis(a.x+b.x, a.y+b.y, a.z+b.z)


# Fit incremental deformation in the common part of the two neighbourhoods.
# A rigid rotation prior fills in underdetermined axes on a thin sheet.
func _advect(i: int, points: PackedVector3Array, adjacent: PackedInt32Array, pitch: float) -> void:
	var gram := Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)
	var cross := gram
	var before := _previous[i]
	var after := points[i]
	for j in adjacent:
		if not _neighbours[i].has(j):
			continue
		var a := (_previous[j] - before) / pitch
		var b := (points[j] - after) / pitch
		var weight := 1. - smoothstep(1.14, 1.35, maxf(a.length(), b.length()))
		gram.x += a * (weight * a.x)
		gram.y += a * (weight * a.y)
		gram.z += a * (weight * a.z)
		cross.x += b * (weight * a.x)
		cross.y += b * (weight * a.y)
		cross.z += b * (weight * a.z)
	var trace := gram.x.x + gram.y.y + gram.z.z
	if trace < .0001:
		return
	# The skew part of the cross moment measures rotation still unaccounted
	# for. Refine once in the rotated frame to remove finite-step drift.
	var inverse_inertia := _add(Basis.IDENTITY * (trace + .0001), gram * -1.).inverse()
	var turn := Basis.IDENTITY
	for k in 2:
		var m := turn.transposed() * cross
		var spin := Vector3(m.y.z - m.z.y, m.z.x - m.x.z, m.x.y - m.y.x)
		var omega := inverse_inertia * spin
		if omega.length_squared() < 1.e-14:
			break
		turn = turn * Basis(omega.normalized(), asin(minf(1., omega.length())))
	var ridge := .035 * trace + .001
	var step := _add(cross, turn * ridge) * _add(gram, Basis.IDENTITY * ridge).inverse()
	var transported := step * _basis[i]
	# Keep accumulated shear finite. Limit only the non-rigid part so rigid
	# advection does not slowly wash the strokes back to the world axes.
	_turn[i] = (turn * _turn[i]).orthonormalized()
	var deformation := _add(transported, _turn[i] * -1.)
	var length2 := deformation.x.length_squared() + deformation.y.length_squared() + deformation.z.length_squared()
	var scale := minf(1., .72 / sqrt(maxf(length2, .000001)))
	_basis[i] = _add(_turn[i], deformation * scale)


func update(s: Dictionary, adjacent: Array[PackedInt32Array], groups: PackedInt32Array,
		pitch: float, prior_issued := 0) -> void:
	var points: PackedVector3Array = s.position
	var speeds: PackedVector3Array = s.velocity
	var serials: PackedInt64Array = s.get("serials", PackedInt64Array())
	var parents: PackedInt64Array = s.get("parent_serials", PackedInt64Array())
	var floors: PackedFloat32Array = s.get("support_y", PackedFloat32Array())
	var boxes: Array = s.get("boundaries", [])
	var base := _motion.size()
	_geometry[base] = Vector4(s.bed_y, boxes.size(), 0., 0.)
	for j in boxes.size():
		var lo: Vector3 = boxes[j].position
		var hi: Vector3 = boxes[j].end
		_geometry[base+1+2*j] = Vector4(lo.x, lo.y, lo.z, 0.)
		_geometry[base+2+2*j] = Vector4(hi.x, hi.y, hi.z, 0.)
	var initial := _previous.is_empty()
	var moved := not initial and _previous != points
	if points.size() > _labels.size():
		_seed(points, speeds, pitch, serials, parents)
	for i in points.size():
		if moved and i < _previous.size():
			_advect(i, points, adjacent[i], pitch)
		var strain := 0.
		var support := 0.
		for j in adjacent[i]:
			var delta := points[j] - points[i]
			var weight := 1. - smoothstep(1.14, 1.35, delta.length() / pitch)
			# Rigid translation and rigid spin have no normal strain.
			strain += absf((speeds[j] - speeds[i]).dot(delta.normalized())) * weight
			support += weight
		var g := _basis[i].inverse().transposed()
		var p := points[i]
		var speed := speeds[i]
		_centers[i] = Vector4(p.x, p.y, p.z, groups[i])
		_u[i] = Vector4(g.x.x, g.x.y, g.x.z, _labels[i].x)
		_v[i] = Vector4(g.y.x, g.y.y, g.y.z, _labels[i].y)
		_w[i] = Vector4(g.z.x, g.z.y, g.z.z, _labels[i].z)
		var serial := i if serials.is_empty() else (serials[i]-1) % 65536
		var incoming: bool = s.get("unit_mg", 0) > 0 and serials[i] > prior_issued and (parents.is_empty() or not parents[i])
		var t: float = s.temperature_k[i] if s.has("temperature_k") else 0.
		_geometry[i] = Vector4(serial, floors[i] if not floors.is_empty() else s.bed_y, t, float(incoming))
		_motion[i] = Vector4(speed.x, speed.y, speed.z, strain / maxf(1., support))
	_previous = points.duplicate()
	# Reuse the readout's graph. The projection rebuilds its arrays next tick.
	_neighbours = adjacent.duplicate()


func bind(material: ShaderMaterial) -> void:
	material.set_shader_parameter("ink_center", _centers)
	material.set_shader_parameter("ink_u", _u)
	material.set_shader_parameter("ink_v", _v)
	material.set_shader_parameter("ink_w", _w)
	material.set_shader_parameter("ink_motion", _motion)


func motion_data() -> PackedByteArray:
	var result := _motion.to_byte_array()
	result.append_array(_geometry.to_byte_array())
	return result
