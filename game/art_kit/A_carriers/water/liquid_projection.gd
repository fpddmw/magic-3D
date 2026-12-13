extends RefCounted
## Readout -> one spatial allocation. No knowledge of the controls, age of
## the effect or requested shape. The only input is a detached world sample.
const Stream = preload("res://world_law/capabilities/advected_gather_stream.gd")
const MAX_COUNT := 128
const STRIDE := 28
var span_a := PackedVector4Array()
var span_b := PackedVector4Array()
var has_spans := false
var lower: Vector3
var extent: Vector3
var shares: Vector3
var components: int
var allocation := PackedFloat32Array()
var spacing: float
# Read-only until the next project(). Both the field and the coat use this graph.
var neighbours: Array[PackedInt32Array] = []
var island_ids := PackedInt32Array()
# Survivor rows are remapped by the same serial table as the material
# charts. The vectors store strain and curvature in the world frame.
var _stretch := PackedVector3Array()
var _curve := PackedVector3Array()


func _init() -> void:
	span_a.resize(MAX_COUNT)
	span_b.resize(MAX_COUNT)


func retain(rows: PackedInt32Array) -> void:
	for i in rows.size():
		_stretch[i] = _stretch[rows[i]]
		_curve[i] = _curve[rows[i]]
	_stretch.resize(rows.size())
	_curve.resize(rows.size())


func reset() -> void:
	_stretch.clear()
	_curve.clear()


func _connect(points: PackedVector3Array, edges: PackedInt64Array) -> void:
	neighbours.clear()
	island_ids.resize(points.size())
	island_ids.fill(-1)
	for i in points.size():
		neighbours.append(PackedInt32Array())
	for k in range(0, edges.size(), 2):
		var i := edges[k]
		var j := edges[k + 1]
		neighbours[i].append(j)
		neighbours[j].append(i)
	components = 0
	for i in points.size():
		if island_ids[i] >= 0:
			continue
		var queue := [i]
		island_ids[i] = components
		while not queue.is_empty():
			var at: int = queue.pop_back()
			for j in neighbours[at]:
				if island_ids[j] < 0:
					island_ids[j] = components
					queue.append(j)
		components += 1


# A three-step power iteration on the immediate wet neighbourhood.
# Reuse the topology the world supplied. No all-pairs PCA, no connection
# to the far side of a fold or across the air gap of a split.
func _principal(moment: Basis) -> Vector3:
	var u := moment.x
	if moment.y.length_squared() > u.length_squared(): u = moment.y
	if moment.z.length_squared() > u.length_squared(): u = moment.z
	if u.length_squared() < 1.e-9: return Vector3.ZERO
	for k in 3:
		u = (moment * u).normalized()
	var trace := moment.x.x + moment.y.y + moment.z.z
	var l := u.dot(moment * u)
	var tr2 := moment.x.length_squared() + moment.y.length_squared() + moment.z.length_squared()
	var l2 := .5 * (trace - l + sqrt(maxf(0., 2. * (tr2 - l*l) - (trace-l)**2)))
	return u * smoothstep(1.6, 4.4, l / maxf(.0001, l2))


func project(s: Dictionary) -> void:
	var points: PackedVector3Array = s.position
	var speeds: PackedVector3Array = s.velocity
	var density: float = s.get("density_kg_m3", Stream.WATER_MG_M3 / 1.e6)
	var volume: float = s.mass_mg / (1.e6 * density * points.size())
	var masses: PackedInt64Array = s.get("masses_mg", PackedInt64Array())
	var floors: PackedFloat32Array = s.get("support_y", PackedFloat32Array())
	var intervals: PackedFloat32Array = s.get("intervals_s", PackedFloat32Array())
	var predecessors: PackedInt64Array = s.get("predecessors", PackedInt64Array())
	has_spans = false
	var dt: float = s.get("dt_s", 0.)
	var gravity: Vector3 = s.get("gravity_m_s2", Vector3.DOWN * 9.81)
	var acceleration := maxf(.01, gravity.length())
	spacing = pow(volume, 1./3.)
	var scale_speed := sqrt(spacing*acceleration)
	_connect(points, s.links)
	var old_count := _stretch.size()
	var parents: PackedInt64Array = s.get("parent_serials", PackedInt64Array())
	_stretch.resize(points.size())
	_curve.resize(points.size())
	for j in range(old_count, parents.size()):
		if parents[j] == 0: continue
		var owner: int = s.serials.find(parents[j])
		if owner >= 0:
			_stretch[j] = _stretch[owner]
			_curve[j] = _curve[owner]
	var bounds := AABB(points[0], Vector3.ZERO)
	shares = Vector3.ZERO
	allocation.resize(8 + MAX_COUNT * STRIDE)
	var inv := 1./spacing
	for i in points.size():
		var p := points[i]
		var v := speeds[i]
		var share: float = 1. if masses.is_empty() else float(masses[i]) * points.size() / s.mass_mg
		var size := pow(share, 1./3.)
		var support_level: float = s.bed_y if floors.is_empty() else floors[i]
		var bed_support := 0.
		var crowd := 0.
		var moment := Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)
		var center := Vector3.ZERO
		var pull := Vector3.ZERO
		var slip := Vector3.ZERO
		var rate := 0.
		for j in neighbours[i]:
			var d := (points[j] - p) * inv
			var r := d.length()
			var u := d / maxf(r,.0001)
			var adj := 1. - smoothstep(1.16, 1.75, r)
			var base := 1. - smoothstep(.47, .64, absf(points[j].y - support_level) * inv)
			if floors.is_empty() or floors[j] == floors[i]:
				bed_support = maxf(bed_support, base * adj)
			crowd += adj
			center += d * adj
			var delta := speeds[j] - v
			var opening := delta.dot(u)
			# Only the extension of an edge can draw out a neck. Translation
			# and rigid spin produce zero extension, even at high speed.
			var strain := maxf(0., opening) * smoothstep(.42, .98, r) * adj
			# A stretched end can separate very slowly. Measure the loss
			# of support as well as the instantaneous separation velocity.
			if opening > .0001*scale_speed:
				var tension := smoothstep(.0001, .018, opening/scale_speed)
				strain += smoothstep(.96, 1.35, r) * scale_speed * adj * tension
			if strain > rate:
				rate = strain
				pull = u
				slip = delta - u*opening
			if adj > 0.:
				var t := d * adj
				moment.x += t * d.x
				moment.y += t * d.y
				moment.z += t * d.z
		var principal := _principal(moment) if crowd < 6. else Vector3.ZERO
		var axis := principal.normalized()
		var span := Vector2.ZERO
		if not axis.is_zero_approx():
			for j in neighbours[i]:
				var t := clampf((points[j]-p).dot(axis)*inv, -1.4, 1.4)
				span.x = maxf(span.x, -t)
				span.y = maxf(span.y, t)
		var h0 := (p.y - support_level) * inv
		var settled := 1. - smoothstep(.12, 1.45, absf(v.y))
		var h := maxf(1. - smoothstep(.47, .64, h0),
			bed_support * settled * (1. - smoothstep(1.65, 2.18, h0)))
		if s.contact[i]: h = 1.
		var open := 1. - smoothstep(1., 6., crowd)
		var overlap := smoothstep(.07, 2.8, crowd)
		var radius := lerpf(1.23 * size, 1.79 * lerpf(1.,size,.55), overlap)
		var a := p - axis * (.5 * spacing * span.x)
		var b := p + axis * (.5 * spacing * span.y)
		var widths := Vector2.ONE * 1.39 * lerpf(1.,size,.72)
		var sweep := principal.length() * smoothstep(.36, 1.23, span.x+span.y) * open
		# A transported interval carries its own length and volume. Only
		# this measured flux can have a long footprint at constant velocity.
		var interval := 0. if intervals.is_empty() else intervals[i]
		var length := interval * v.length() * inv
		var jet := smoothstep(.57, 1.14, length / maxf(.0001,size)) * open
		var next := i+1 < predecessors.size() and predecessors[i+1] > 0
		var prev := not predecessors.is_empty() and predecessors[i] > 0
		var flowing := (next or prev) and jet >= .80 and h <= .001
		if flowing: jet = 1.
		if jet > 0.:
			var half := v * (.5 * interval)
			var left := -half
			var right := half
			var dir := v.normalized()
			if axis.dot(dir) < 0.:
				var tmp := a
				a = b
				b = tmp
			var best_l := .80 * size
			var best_r := best_l
			for j in neighbours[i]:
				var d := points[j] - p
				var t := d.dot(dir)
				if absf(t) < .74 * d.length(): continue
				var gap := (d - half*2.*signf(t)).length() * inv
				if t < 0. and gap < best_l:
					left = .5*d
					best_l = gap
				elif t > 0. and gap < best_r:
					right = .5*d
					best_r = gap
			if flowing:
				# One shared face, even when the two parcels have unequal durations.
				left = (points[i+1]-p)*.5 if next else -half
				right = (points[i-1]-p)*.5 if prev else half
			a = a.lerp(p+left, jet)
			b = b.lerp(p+right, jet)
			var width := sqrt(share / maxf(.0001, (right-left).length()*inv))
			widths = widths.lerp(Vector2.ONE * width, jet)
			sweep = lerpf(sweep, 1., jet)
		# Strain is advected by stable sample identity through loss of an
		# edge. At rest only the history decays, on a local inertial scale.
		var inertial := sqrt(maxf(.0001, size*spacing) / acceleration)
		var elongation := _stretch[i] * exp(-dt*(.245+2.65*overlap) / inertial)
		var curve := _curve[i] * exp(-dt*(.37+2.35*overlap) / inertial)
		var target := 1.76 * smoothstep(.05, 1.85, rate*inertial*1.92/spacing) * lerpf(.095,1.,open)
		if target > elongation.length():
			var response := 1.-exp(-dt * 14.0 / inertial)
			if pull.dot(elongation) < 0. and crowd > 1.5: pull = -pull
			elongation = elongation.lerp(pull * target, response)
			var bend := (slip * (.26 * inertial / spacing) + center.slide(pull) * .24).limit_length(.58)
			curve = curve.lerp(bend, response)
		_stretch[i] = elongation * (1.-h)
		_curve[i] = curve * (1.-h)
		var ratio := 1. + _stretch[i].length() * (1.-jet)
		var direction := _stretch[i].normalized()
		var taper := .305 * smoothstep(1., 2.25, ratio)
		sweep *= (1. - h) * (1. - .59*smoothstep(1.15,2.1,ratio))
		var w := Vector3(maxf(0., 1. - h - sweep), sweep, h) * share
		shares += w
		var row := 8 + i * STRIDE
		_store(row, p, radius*spacing)
		_store(row + 4, a, spacing * widths.x)
		_store(row + 8, b, spacing * widths.y)
		_store(row + 12, w, island_ids[i])
		_store(row + 16, direction, ratio)
		_store(row + 20, (_curve[i] - direction * _curve[i].dot(direction)), taper)
		# Volume / observed length = cross-section. Flag only uninterrupted,
		# dilute intervals. They retain their place in the same volume.
		var r := 0.
		if flowing and a.distance_squared_to(b) > 1.e-10:
			r = sqrt(volume * w.y / (PI * a.distance_to(b)))
			has_spans = true
		# Negative radius marks a free end. A positive value permits a
		# lookup of the adjacent row across this one shared face only.
		span_a[i] = Vector4(a.x, a.y, a.z, -r)
		span_b[i] = Vector4(b.x, b.y, b.z, -r)
		if prev and r > 0. and span_a[i-1].w < 0.:
			var joint := sqrt(.5 * (r*r + span_a[i-1].w*span_a[i-1].w))
			span_a[i-1].w = joint
			span_b[i].w = joint
		_store(row + 24, Vector3.ZERO, r)
		bounds = bounds.expand(a).expand(b)
		if ratio > 1.24:
			bounds = bounds.expand(p+direction*spacing*ratio).expand(p-direction*spacing*ratio)
	shares /= points.size()
	bounds = bounds.grow(spacing * 2.36)
	lower = bounds.position
	lower.y = maxf(s.bed_y, lower.y)
	extent = bounds.end - lower
	_store(0, lower, points.size())
	_store(4, extent, spacing)


func _store(index: int, xyz: Vector3, w: float) -> void:
	allocation[index] = xyz.x
	allocation[index+1] = xyz.y
	allocation[index+2] = xyz.z
	allocation[index+3] = w
