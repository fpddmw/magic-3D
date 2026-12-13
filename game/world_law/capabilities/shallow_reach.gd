extends "res://world_law/capabilities/open_water_reach.gd"
## An open, constant-width channel with removable sections of bed.
## Cells and airborne batches partition the same ledger holder. Face fluxes
## transport lots and momentum. A missing downstream face is a free overfall.
const Stream = preload("res://world_law/capabilities/advected_gather_stream.gd")
const G := Stream.G_M_S2
const RHO := Stream.WATER_MG_M3


class Cell:
	var floor_at: Vector3
	var direction: Vector3
	var length: float
	var lots := {}
	var wet := 0
	var momentum := 0.0  # mg m/s, oriented along the surveyed bed
	var supported := true
	var masonry := true
	var banks := Vector2.INF  # negative / positive lateral, above bed
	var coping_width := 0.
	var series := {}
	var lateral := Vector3.ZERO
	var overflow := Vector2.ZERO
	var speed := 0.0
	var depth := 0.0
	var distance := 0.0
	var signal_s := 0.0  # material label, transported, not an animation clock
	var foam := 0.0
	var bend := 0.0
	var bed_slope := 0.0

	func give(amount: int) -> Dictionary:
		var part := Stream._split_lots_dict(lots, amount)
		wet -= amount
		return part

	func receive(incoming: Dictionary, amount: int) -> void:
		Stream._merge_lots_dict(lots, incoming)
		wet += amount


var bed: Array[Cell] = []
var edges := PackedVector3Array()  # rest path, never used as a collision proxy
var width := 1.0
var drag := 0.013
var resistance_at := Vector3.INF
var resistance_radius := .58
var resistance_per_s := 38.
var throat_m_s := 1.8
var min_length := INF
var length_m := 0.0
var impacts: Array[Dictionary] = []
var floating: Array[Dictionary] = []
var loads: Array[RefCounted] = []
var hulls: Array[RefCounted] = []
var _front_id := 0
var _lips: Dictionary = {}
var _lowest := INF
var _faces: Array[Cell] = []
var wind_m_s := 0.
var _next_sheet := {}
var _last_step := 0.
var _serial := 0
var _eddies := FastNoiseLite.new()
var _runoff := {}
var _transport := PackedFloat64Array()
var _pressure := PackedFloat64Array()
var _changes := PackedInt64Array()
var _labels := PackedFloat64Array()


func survey(points: PackedVector3Array, breadth: float) -> void:
	assert(points.size() > 2 and breadth > 0. and bed.is_empty())
	edges = points.duplicate()
	width = breadth
	_eddies.frequency = 1.0
	_eddies.fractal_octaves = 2
	for i in edges.size() - 1:
		var c := Cell.new()
		c.floor_at = edges[i].lerp(edges[i + 1], .5)
		c.direction = edges[i].direction_to(edges[i + 1])
		c.length = edges[i].distance_to(edges[i + 1])
		c.lateral = c.direction.cross(Vector3.UP).normalized()
		assert(c.length > .01)
		c.distance = length_m + .5 * c.length
		c.bed_slope = -c.direction.y
		length_m += c.length
		min_length = minf(min_length, c.length)
		bed.append(c)
	for i in range(1, bed.size() - 1):
		var c := bed[i]
		c.bend = bed[i - 1].direction.cross(bed[i + 1].direction).y / (2. * c.length)
	_transport.resize(bed.size() + 1)
	_pressure.resize(bed.size() + 1)
	_changes.resize(bed.size() + 1)
	_labels.resize(bed.size())
	holder.geometry.merge({"carrier": "Path", "rest_path": edges, "width_m": width})
	holder.natural_capabilities.append("material_flow")


func _measure() -> void:
	for c in bed:
		c.depth = c.wet / (RHO * width * c.length)
		c.speed = clampf(c.momentum / maxi(1, c.wet), -6., 6.) if c.wet else 0.


# Local Lax-Friedrichs flux. Gravity along the bed and quadratic friction
# act on momentum only. A closed inlet reflects pressure, an open lip drains.
func _solve(dt: float) -> void:
	_measure()
	var n := bed.size()
	_transport.fill(0.)
	_pressure.fill(0.)
	_changes.fill(0)
	for j in range(n + 1):
		var a := bed[j - 1] if j > 0 and bed[j - 1].supported else null
		var b := bed[j] if j < n and bed[j].supported else null
		if not a and not b:
			continue
		var q := 0.0
		var stress := 0.0
		if not a:
			stress = .5 * G * b.depth * b.depth
		elif not b or not _connected(j - 1, j):
			var exit_speed := maxf(a.speed, sqrt(G * a.depth))
			q = a.depth * exit_speed
			stress = q * exit_speed + .5 * G * a.depth * a.depth
		else:
			var va := a.speed
			var vb := b.speed
			var ha := a.depth
			var hb := b.depth
			var s := maxf(absf(va) + sqrt(G * ha), absf(vb) + sqrt(G * hb))
			q = .5 * (ha * va + hb * vb + s * (ha - hb))
			stress = (
				.5 * (ha * va * va + hb * vb * vb + .5 * G * (ha * ha + hb * hb) + s * (ha * va - hb * vb))
			)
		_changes[j] = roundi(q * dt * width * RHO)
		_pressure[j] = stress * dt * width * RHO
		_transport[j] = q
	for j in range(1, n + 1):
		var dm := _changes[j]
		if dm == 0:
			continue
		var donor := j - 1 if dm > 0 else j
		var dest := j if dm > 0 else j - 1
		var a := bed[donor]
		var amount := mini(absi(dm), a.wet)
		if amount <= 0:
			continue
		var parts := a.give(amount)
		if dest < n and _connected(donor, dest):
			bed[dest].receive(parts, amount)
		else:
			var out: Dictionary = _runoff.get_or_add(j, {"lots": {}, "mass": 0, "momentum": 0.})
			Stream._merge_lots_dict(out.lots, parts)
			out.mass += amount
			out.momentum += amount * maxf(a.speed, sqrt(G * a.depth))
	for i in n:
		var c := bed[i]
		if not c.wet:
			c.momentum = 0.
			c.foam = 0.
			_labels[i] = 0.
			continue
		var inflow_stress := (
			_pressure[i]
			if i == 0 or _connected(i - 1, i)
			else .5 * G * c.depth * c.depth * dt * RHO * width
		)
		var v := (c.momentum + inflow_stress - _pressure[i + 1]) / c.wet + dt * G * c.bed_slope
		var resistance := drag * absf(v) / maxf(.022, c.depth)
		if resistance_at.is_finite():
			var d := c.floor_at.distance_to(resistance_at)
			resistance += resistance_per_s * (1. - smoothstep(0., resistance_radius, d))
		v /= 1. + dt * resistance
		c.momentum = clampf(v, -6., 6.) * c.wet
		var prev := i - 1 if v >= 0 else i + 1
		var incoming := elapsed if i == 0 else c.signal_s
		if prev >= 0 and prev < n and _connected(i, prev):
			incoming = bed[prev].signal_s
		_labels[i] = (
			incoming if c.depth < .002 else lerpf(c.signal_s, incoming, minf(1., dt * absf(v) / c.length))
		)
		var churn := absf(_transport[i] - _transport[i + 1]) / maxf(.1, c.depth)
		c.foam = maxf(c.foam * exp(-dt * 3.), minf(1., churn * .85 + absf(c.bend) * v * v * .083))
	for i in n:
		bed[i].signal_s = _labels[i]


func _lose_support() -> void:
	var prefix := ""
	for i in bed.size():
		var c := bed[i]
		if c.supported or c.wet <= 0:
			prefix = ""
			continue
		if prefix.is_empty():
			_serial += 1
			prefix = "spread" + str(_serial) + "_"
		# Hydrostatic release across the former width. Symmetric strips
		# preserve axial momentum. Each remains a distinct share of its lot.
		var side := c.lateral
		var bands := clampi(ceili(width / .24), 2, 7)
		for j in bands:
			var mass := ceili(float(c.wet) / (bands - j))
			if mass == 0:
				break
			var f := (j + .5) / bands - .5
			var head := sqrt(G * c.depth)
			var surface := _eddies.get_noise_2d(c.signal_s * 1.88, f * 2.5)
			var pos := c.floor_at + side * f * width + Vector3.UP * c.depth * (.5 + .10 * surface)
			var v := c.direction * c.speed + side * f * head * 1.48 + Vector3.UP * head * .22 * surface
			var breakup := _eddies.get_noise_2d(i * 2.74, j * 10.2 + .71)
			var spray := floori(mass * .025 * maxf(0., breakup + .05))
			if spray > 0:
				var extra: Vector3 = side * head * (breakup - .34) + Vector3.UP * head * (breakup + .24)
				_launch(
					"",
					pos,
					v + extra,
					c.give(spray),
					spray,
					c.length,
					c.depth,
					c.signal_s,
					c.direction,
					true
				)
				v -= extra * spray / (mass - spray)
				mass -= spray
			_launch(
				prefix + str(j),
				pos,
				v,
				c.give(mass),
				mass,
				c.length,
				c.depth,
				c.signal_s,
				c.direction,
				true
			)
			_batches.back().width = width / bands
			_batches.back().rank = i
		c.momentum = 0.


func _launch(
	id: String,
	start: Vector3,
	v: Vector3,
	parts: Dictionary,
	mass: int,
	dx: float,
	h: float,
	label: float,
	axis: Vector3,
	slab: bool
) -> void:
	_batches.append(
		{
			"group": id,
			"position": start,
			"velocity": v,
			"lots": parts,
			"mass_mg": mass,
			"dx": dx,
			"height": h,
			"width": width,
			"label": label,
			"axis": axis,
			"slab": slab,
			"age": 0.0,
			"hit": false
		}
	)


# A finite side wall cannot retain water higher than its crest. Accumulate
# sub-droplet quantities as a request, never as extra material.
func _overtop(dt: float) -> void:
	for c in bed:
		if not c.supported or not c.wet:
			c.series.clear()
			c.overflow = Vector2.ZERO
			continue
		var side := c.lateral
		for k in 2:
			var edge := k * 2 - 1
			var excess := c.depth + edge * _bank_rise(c) - c.banks[k]
			if excess <= 0.:
				c.series.erase(edge)
				c.overflow[k] = 0.
				continue
			var speed := sqrt(2. * G * excess)
			c.overflow[k] += .37 * c.length * excess * speed * RHO * dt
			var mass := mini(floori(c.overflow[k]), floori(excess * RHO * c.length * width * .5))
			if mass < 71000:
				c.series.erase(edge)
				continue
			c.overflow[k] -= mass
			var p := c.floor_at + Vector3.UP * c.banks[k] + side * edge * (width * .51 + c.coping_width)
			var deviation := (
				_eddies.get_noise_2d(c.distance * 13., c.signal_s * 11. + edge) if excess <= .054 else 0.
			)
			var v: Vector3 = (
				c.direction * (c.speed + speed * deviation)
				+ side * edge * speed * (.52 + deviation * .45)
				+ Vector3.UP * speed * deviation
			)
			# A sustained overflow forms a connected free sheet. Sparse
			# droplets never interpolate to the next emission.
			if excess > .054 and mass > 130000:
				if not c.series.has(edge):
					_serial += 1
					c.series[edge] = "edge" + str(_serial)
				var length := maxf(.001, v.length() * dt)
				var h := mass / (RHO * length * c.length)
				_launch(
					c.series[edge], p, v, c.give(mass), mass, length, h, c.signal_s, v.normalized(), false
				)
				_batches.back().width = c.length
			else:
				c.series.erase(edge)
				_launch("", p, v, c.give(mass), mass, c.length, excess, c.signal_s, c.direction, true)
			c.momentum -= c.speed * mass


func _emit(dt: float) -> void:
	for face: int in _runoff:
		var out: Dictionary = _runoff[face]
		var c := bed[face - 1]
		var v: float = out.momentum / out.mass
		var dx := maxf(.001, v * dt)
		var h := float(out.mass) / (RHO * dx * width)
		if not _next_sheet.has(face):
			_serial += 1
			_next_sheet[face] = "jet" + str(_serial)
		_launch(
			_next_sheet[face],
			c.floor_at + c.direction * c.length * .5 + Vector3.UP * h * .5,
			c.direction * v,
			out.lots,
			out.mass,
			dx,
			h,
			c.signal_s,
			c.direction,
			false
		)
	for face: int in _next_sheet.keys():
		if not _runoff.has(face):
			_next_sheet.erase(face)
	_runoff.clear()


func level() -> float:
	var pool := downstream.engine_binding as Stream.Pool
	return pool.global_position.y + pool.waterline_y_local()


# Resolve both the lip and the underside. A jet clearing the lip may
# re-enter on its way down. A low packet loses normal speed at masonry.
func _receive(part: Dictionary, previous: Vector3) -> bool:
	var p: Vector3 = part.position
	var v: Vector3 = part.velocity
	var candidates: Array = (
		_faces if previous.y < _lowest else _lips.get(Vector2i(floori(p.x), floori(p.z)), [])
	)
	for c: Cell in candidates:
		var side := c.lateral
		var a := c.floor_at - c.direction * c.length * .5
		var d := (p - a).dot(c.direction)
		if d < 0. or d > c.length or absf((p - a).dot(side)) > width * .5:
			continue
		var y: float = a.y + c.direction.y * d
		if previous.y >= y - .001 and p.y <= y and v.y < 0.:
			c.receive(part.lots, part.mass_mg)
			c.momentum += part.mass_mg * v.dot(c.direction)
			c.foam = 1.
			impacts.append(
				{
					"position": p,
					"velocity": v,
					"speed_m_s": absf(v.y),
					"mass_mg": part.mass_mg,
					"receiver_id": holder.world_id
				}
			)
			return true
		if (
			c.masonry
			and _faces.has(c)
			and p.y < y
			and (previous - a).dot(c.direction) < 0.
			and not part.hit
		):
			part.position = previous - c.direction * .006
			part.velocity = v - 1.19 * v.project(c.direction)
			part.hit = true
			part.slab = true
			part.group = ""
			impacts.append(
				{
					"position": previous,
					"velocity": v,
					"speed_m_s": absf(v.dot(c.direction)),
					"mass_mg": part.mass_mg,
					"receiver_id": holder.world_id
				}
			)
			return false
	return false


func _fly(dt: float) -> void:
	var surface := level()
	_lips.clear()
	_faces.clear()
	_lowest = INF
	for i in bed.size():
		var c := bed[i]
		if not c.supported:
			continue
		if c.masonry and (i == 0 or not _connected(i - 1, i)):
			_faces.append(c)
		var radius := (width + c.length) * .5
		_lowest = minf(_lowest, c.floor_at.y - c.length * absf(c.direction.y))
		for x in range(floori(c.floor_at.x - radius), floori(c.floor_at.x + radius) + 1):
			for z in range(floori(c.floor_at.z - radius), floori(c.floor_at.z + radius) + 1):
				_lips.get_or_add(Vector2i(x, z), []).append(c)
	var surviving: Array[Dictionary] = []
	for part in _batches:
		var v: Vector3 = part.velocity
		var p: Vector3 = part.position
		if part.slab:
			var area_to_mass := pow(1.e6 / maxf(part.mass_mg, 1.), 1. / 3.)
			v.x = lerpf(v.x, wind_m_s, 1. - exp(-dt * .042 * area_to_mass))
		part.position = p + v * dt + Vector3.DOWN * (.5 * G * dt * dt)
		part.velocity = v + Vector3.DOWN * G * dt
		part.age += dt
		if _receive(part, p):
			continue
		for load_node in loads:
			if not part.hit and load_node.exchange(part, dt):
				part.hit = true
				impacts.append(
					{
						"position": part.position,
						"speed_m_s": v.length(),
						"mass_mg": part.mass_mg,
						"velocity": part.velocity,
						"receiver_id": load_node.world_id
					}
				)
		if part.position.y > surface:
			surviving.append(part)
			continue
		var landed := 0
		for lot: String in part.lots:
			if flow.ledger.split_lot(holder.world_id, downstream.world_id, lot, part.lots[lot]):
				landed += part.lots[lot]
			else:
				push_error("Detached water lost custody of " + lot)
		arrived_mg += landed
		var at: Vector3 = part.position
		at.y = surface
		impacts.append(
			{
				"position": at,
				"speed_m_s": v.length(),
				"mass_mg": landed,
				"velocity": v,
				"receiver_id": downstream.world_id
			}
		)
	_batches = surviving
	if arrived_mg:
		downstream.engine_binding.on_advected_water_deducted(-arrived_mg)


func step(offered_mg: int, dt: float) -> int:
	if dt <= 0.:
		return 0
	_last_step = dt
	arrived_mg = 0
	elapsed += dt
	impacts.clear()
	for rotor in loads:
		rotor.begin_step()
	_fly(dt)
	_measure()
	_lose_support()
	for hull in hulls:
		hull.interact(self, dt)
	var max_depth := 1.
	for c in bed:
		max_depth = maxf(max_depth, c.depth)
	var substeps := maxi(1, ceili(dt * (6. + sqrt(G * max_depth)) / (.58 * min_length)))
	var left := offered_mg
	for k in substeps:
		if left > 0 and bed[0].supported:
			var amount := ceili(float(left) / (substeps - k))
			var moved := flow.ledger.commit_advected_gather(
				[upstream.world_id], holder.world_id, amount, flow
			)
			bed[0].receive(moved.lots, moved.transferred_mg)
			bed[0].momentum += moved.transferred_mg * throat_m_s
			left -= amount
		_solve(dt / substeps)
	_measure()
	_emit(dt)
	_overtop(dt)
	_measure()
	for rotor in loads:
		rotor.integrate(dt)
	_drift(dt)
	return arrived_mg


# Buoyant surface tracers have no volume. They follow measured velocity and
# retain it if the support or the channel underneath them ends.
func seed_tracer(at_m: float, lateral: float) -> bool:
	var i := 0
	while i < bed.size() - 1 and bed[i].distance + .5 * bed[i].length < at_m:
		i += 1
	var c := bed[i]
	if c.depth < .015 or not c.supported:
		return false
	_front_id += 1
	floating.append(
		{
			"id": _front_id,
			"cell": i,
			"s": at_m,
			"lateral": clampf(lateral, -.42, .42),
			"position": c.floor_at + Vector3.UP * c.depth,
			"velocity": c.direction * c.speed
		}
	)
	return true


func _drift(dt: float) -> void:
	var afloat: Array[Dictionary] = []
	for marker in floating:
		var i: int = marker.cell
		if i >= 0:
			var c := bed[i]
			marker.s += c.speed * dt
			var offset: float = marker.s - c.distance
			if absf(offset) > c.length * .5:
				var j := i + int(signf(offset))
				if j < 0 or j >= bed.size() or not _connected(i, j):
					marker.cell = -1
				else:
					c = bed[j]
					marker.cell = j
			if not c.supported or c.depth < .003:
				marker.cell = -1
			if marker.cell >= 0:
				var side := c.lateral
				marker.position = (
					c.floor_at
					+ c.direction * (marker.s - c.distance)
					+ Vector3.UP * (c.depth + .018)
					+ side * width * marker.lateral
				)
				marker.velocity = c.direction * c.speed
		if marker.cell < 0:
			marker.velocity += Vector3.DOWN * G * dt
			marker.position += marker.velocity * dt
			if marker.position.y <= level():
				continue
		afloat.append(marker)
	floating = afloat


func _connected(i: int, j: int) -> bool:
	var a := bed[i]
	var b := bed[j]
	return a.supported and b.supported and a.floor_at.distance_to(b.floor_at) < .6 * (a.length + b.length)


## A support field supplies bed reaction and finite banks, never forward speed.
## The interval is half-open. Withdrawal is local in world space, even on bends.
func set_support(
	span: Vector2i, active: bool, side_limit: float, except_at := Vector3.INF, radius := 0.
) -> void:
	for i in range(maxi(0, span.x), mini(bed.size(), span.y)):
		var c := bed[i]
		c.masonry = false
		c.banks = Vector2(side_limit, side_limit)
		c.coping_width = 0.
		c.supported = active and c.floor_at.distance_squared_to(except_at) > radius * radius


func translate_range(first: int, count: int, offset: Vector3) -> void:
	for i in range(first, first + count):
		bed[i].floor_at += offset


func _bank_rise(c: Cell) -> float:
	return clampf(.5 * width * c.speed * c.speed * c.bend / G, -.45 * c.depth, .45 * c.depth)


func _section(c: Cell, delta: float) -> Dictionary:
	var p := c.floor_at + c.direction * delta + Vector3.UP * .5 * c.depth
	return {
		"position": p,
		"axis": c.direction,
		"width": width,
		"depth": c.depth,
		"speed": c.speed,
		"signal_s": c.signal_s,
		"churn": c.foam,
		"bank_m": _bank_rise(c)
	}


func _profiles() -> Array:
	var sections: Array = []
	var strip: Array = []
	for i in bed.size():
		var c := bed[i]
		if not c.supported:
			continue
		if i == 0 or not _connected(i - 1, i):
			strip = []
			sections.append(strip)
			strip.append(_section(c, -.5 * c.length))
		strip.append(_section(c, 0.))
		if i == bed.size() - 1 or not _connected(i, i + 1):
			strip.append(_section(c, .5 * c.length))
	var jets := {}
	for part in _batches:
		if part.group.is_empty():
			continue
		var rows: Array = jets.get_or_add(part.group, [])
		if (
			not rows.is_empty()
			and (
				(part.slab and part.rank > rows.back().rank + 1)
				or part.position.distance_to(rows.back().position) > maxf(.19, part.dx * 2.4)
			)
		):
			if not part.slab:
				rows.reverse()
			sections.append(_cap(rows))
			rows = []
			jets[part.group] = rows
		var v: Vector3 = part.velocity
		var dx: float = part.dx
		var h: float = part.height
		var breadth: float = part.width
		var axis: Vector3 = part.axis
		if part.slab:
			# Project the advected strip onto its current cross section.
			var expansion: float = 1. + part.age * 1.48 * sqrt(G * h) / width
			breadth *= expansion
			h = part.mass_mg / (RHO * dx * breadth)
		else:
			axis = v.normalized()
			var stretch := clampf(v.length() / maxf(.16, part.dx / maxf(.001, _last_step)), 1., 8.)
			breadth /= pow(stretch, .28)
			h /= pow(stretch, .72)
			dx *= stretch
		var row := {
			"position": part.position,
			"axis": axis,
			"width": breadth,
			"depth": h,
			"speed": v.length(),
			"signal_s": part.label,
			"churn": minf(1., part.age * 1.66),
			"bank_m": 0.,
			"dx": dx,
			"air": true,
			"free": part.slab,
			"rank": part.get("rank", 0)
		}
		rows.append(row)
	for id in jets:
		var rows: Array = jets[id]
		if not rows[0].free:
			rows.reverse()
		sections.append(_cap(rows))
	return sections


func _cap(rows: Array) -> Array:
	# Free surfaces meet at measured edges. Never interpolate over a dry
	# cell just because two wet samples share a material.
	var start: Dictionary = rows.front().duplicate()
	var end: Dictionary = rows.back().duplicate()
	start.position -= start.axis * start.dx * .5
	end.position += end.axis * end.dx * .5
	rows.push_front(start)
	rows.append(end)
	return rows


func _airborne() -> Array:
	var free: Array = []
	for p in _batches:
		if p.group.is_empty():
			free.append(
				{
					"position": p.position,
					"velocity": p.velocity,
					"mass_mg": p.mass_mg,
					"radius_m": pow(.75 * p.mass_mg / (PI * RHO), 1. / 3.)
				}
			)
	return free


func publish(bus: Object, meta: Dictionary, dt: float) -> void:
	var packet := {
		"medium": "water",
		"source_id": upstream.world_id,
		"target_id": downstream.world_id,
		"stream_id": holder.world_id,
		"catchment_id": downstream.world_id,
		"transferred_mg": arrived_mg,
		"rate_mg_s": arrived_mg / dt,
		"in_flight_mg": Flow.total_mg(holder.content.lot),
		"sections": _profiles(),
		"ballistic_parcels": _airborne(),
		"surface_impacts": impacts.duplicate(true),
		"dt_s": dt,
		"receiving_level_m": level(),
		"drifters": floating.duplicate(true)
	}
	packet.merge(meta)
	if not bus.publish(&"flow_transfer", packet):
		push_error("Rejected open water readout")
