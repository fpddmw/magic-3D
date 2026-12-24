extends RefCounted
## Bounded quadrature of airborne liquid. A point represents a distribution,
## not a sphere of solid water. No pressure bonds between unrelated points.
## The owner moves ledger mass before appending or removing any shares.
const Influence = preload("res://world_law/capabilities/fluid_influence.gd")
const LIMIT := 256
const MAX_BIRTHS_PER_S := 120.
const FOOTPRINT_SCALE := .143
const DRAG := 1.52
var position := PackedVector3Array()
var previous := PackedVector3Array()
var earlier := PackedVector3Array()
var velocity := PackedVector3Array()
var radii := PackedFloat32Array()
var masses := PackedInt64Array()
# Offset of this share in the original packet. Splits must not restart
# integer rounding of the same footprint at every receiving surface.
var first_mg := PackedInt64Array()
var delays := PackedFloat32Array()
var participation := PackedFloat32Array()
var serials := PackedInt64Array()
var seeds := PackedInt64Array()
var mass_mg := 0
var wind := Vector3.ZERO
var air_volume: Node3D
var _carrier := PackedVector3Array()
var drag_s := DRAG:
	set(value):
		if is_finite(value) and value>0.: drag_s = value
var free_velocity := PackedVector3Array()
var _drag := 1.
var _travel := 0.
var _terminal := Vector3.ZERO


func room() -> int:
	return maxi(0,LIMIT-position.size())


func append_part(part: Dictionary, serial: int) -> void:
	position.append(part.at)
	previous.append(part.get("previous", part.at))
	earlier.append(part.get("earlier", part.at))
	velocity.append(part.velocity)
	radii.append(part.radius)
	masses.append(part.mg)
	first_mg.append(part.get("first_mg", 0))
	seeds.append(part.seed_id)
	serials.append(serial)
	delays.append(part.get("delay", 0.))
	mass_mg += int(part.mg)


## An unresolved flight can continue to gather from a coincident
## source. A receiving cut, a different selection or a wall separates
## them. The test does not depend on how many rows are already in use.
func overlapping(at: Vector3, speed: Vector3, reach: float, slip: float, keys: Array,
		selection: Dictionary, accepted: Variant = null, excluded: Variant = null) -> int:
	var slot := -1
	var best := reach*reach
	for i in range(position.size()-1,-1,-1):
		var gap := at.distance_squared_to(position[i])
		if gap>=best or first_mg[i] or delays[i]>0. or speed.distance_squared_to(velocity[i])>slip*slip: continue
		var key := serials[i]
		if accepted!=null and not accepted.has(key) or excluded!=null and excluded.has(key): continue
		if selection.get(key,[])!=keys: continue
		slot = i
		best = gap
	if slot>=0 and is_instance_valid(air_volume):
		var hit: PackedVector4Array = air_volume.transmission(PackedVector3Array([at]),PackedVector3Array([position[slot]]))
		if hit.is_empty() or hit[0].x<1.: return -1
	return slot


## Preserve mass, centre of mass, linear momentum and the second spatial
## moment. The new share has no incoming flight history at the old knots.
func gather(i: int, amount: int, at: Vector3, speed: Vector3, width: float) -> void:
	var f := float(amount)/(masses[i]+amount)
	var spread := at.distance_squared_to(position[i])*f*(1.-f)
	radii[i] = sqrt(lerpf(radii[i]*radii[i],width*width,f)+spread)
	position[i] = position[i].lerp(at,f)
	previous[i] = previous[i].lerp(at,f)
	earlier[i] = earlier[i].lerp(at,f)
	velocity[i] = velocity[i].lerp(speed,f)
	masses[i] += amount
	mass_mg += amount


func remove(i: int, mg: int) -> void:
	mass_mg -= mg
	masses[i] -= mg
	first_mg[i] += mg
	if masses[i] > 0: return
	position.remove_at(i)
	previous.remove_at(i)
	earlier.remove_at(i)
	velocity.remove_at(i)
	radii.remove_at(i)
	masses.remove_at(i)
	first_mg.remove_at(i)
	serials.remove_at(i)
	delays.remove_at(i)
	seeds.remove_at(i)


## Equal-area samples of a finite mouth. Independent of display density.
static func disk(index: int) -> Vector2:
	var angle := TAU * fposmod((index + .5) * .61803398875, 1.)
	var r := sqrt(fposmod((index + .5) * .754877666, 1.))
	return Vector2(cos(angle), sin(angle)) * r


## A receiver can only select live material now in its volume. Partial
## shares inherit the same velocity and width. No change to either owner.
func plan(pose: Transform3D, shape: Dictionary, limit_mg: int, slots: int, revision := 0, selected: Variant = null) -> Array:
	var parts := []
	if limit_mg < 1 or slots < 1: return parts
	var active := PackedInt32Array()
	var total := 0
	var inverse := pose.basis.transposed()
	var sphere: bool = shape.shape == "sphere"
	var half := Vector3.ZERO if sphere else Vector3(shape.half_m[0], shape.half_m[1], shape.half_m[2])
	var radius_sq := pow(float(shape.get("radius_m", 0.)), 2.)
	for i in position.size():
		if selected!=null and not selected.has(serials[i]): continue
		var q := position[i] - pose.origin
		if sphere:
			if q.length_squared() > radius_sq: continue
		else:
			q = inverse * q
			if q != q.clamp(-half, half): continue
		active.append(i)
		total += masses[i]
	if not total: return parts
	# A throttled window must not always take the oldest material. Sweep
	# the admitted interval over available MASS, not over packet count.
	# A moving low-discrepancy offset gives all parts of the window turns,
	# without consulting aim, height, render rate or a random generator.
	var due := mini(total, limit_mg)
	var limited := slots < active.size()
	var first := 0
	if due < total or limited:
		first = floori(total * fposmod((revision + .5) * .61803398875, 1.))
	var last := first + due
	# Clip slots from the same starting point, then commit in donor order.
	# Otherwise one vacant slot would favour the oldest share again.
	var start := 0
	var cursor := 0
	if limited:
		while cursor + masses[active[start]] <= first:
			cursor += masses[active[start]]
			start += 1
		cursor = 0
	for k in active.size():
		var i := active[k]
		var tail := cursor + masses[i]
		var mg := maxi(0, mini(last, tail) - maxi(first, cursor))
		# A single sample can intersect both ends of a wrapped interval.
		if last > total: mg += maxi(0, mini(last - total, tail) - cursor)
		cursor = tail
		if not mg or (limited and posmod(k - start, active.size()) >= slots): continue
		parts.append({"index": i, "partial": mg < masses[i], "serial": serials[i], "seed_id": seeds[i],
			"at": position[i], "previous": previous[i], "earlier": earlier[i],
			"velocity": velocity[i], "radius": radii[i], "mg": mg, "first_mg": first_mg[i], "delay": delays[i]})
		if parts.size() == slots: break
	return parts


func matches(parts: Array) -> bool:
	var last := -1
	for part: Dictionary in parts:
		var i: int = part.index
		if i <= last or i >= position.size() or serials[i] != part.serial or part.mg <= 0 or part.mg > masses[i] \
				or part.at != position[i] or part.velocity != velocity[i] or part.radius != radii[i] \
				or part.previous != previous[i] or part.earlier != earlier[i] or part.delay != delays[i] \
				or part.first_mg != first_mg[i] or part.seed_id != seeds[i] or part.partial != (part.mg < masses[i]): return false
		last = i
	return true


func withdraw(parts: Array) -> void:
	for j in range(parts.size()-1, -1, -1):
		remove(parts[j].index, parts[j].mg)


## Publish only live, uncollected mass. The observation never transfers
## ownership. Exact support/receiver tests precede this projection.
func contribute_kg(per_kg: Vector3) -> bool:
	if not is_instance_valid(air_volume) or not mass_mg: return true
	var parts := PackedVector3Array()
	for amount in masses: parts.append(per_kg*(amount*1.e-6))
	return air_volume.distribute(position,parts,radii)


func advance_free(gravity: Vector3, dt: float, gust := Callable()) -> void:
	if not mass_mg: return
	begin(gravity, dt)
	free_motion(dt)
	move(dt, PackedInt64Array(), 0, PackedFloat32Array())
	# Local increment over the background wind. Integrate the same drag
	# for terminal velocity and displacement, including partial births.
	if gust.is_valid():
		for i in position.size():
			var extra: Vector3 = gust.call(previous[i])
			var elapsed := dt * participation[i]
			var gain := 1.-exp(-drag_s*elapsed)
			velocity[i] += extra*gain
			position[i] += extra*(elapsed-gain/drag_s)


func begin(gravity: Vector3, h: float) -> void:
	earlier = previous
	previous = position.duplicate()
	free_velocity.resize(position.size())
	participation.resize(position.size())
	_drag = exp(-drag_s * h)
	_travel = (1. - _drag) / drag_s
	_terminal = wind + gravity / drag_s
	if is_instance_valid(air_volume) and not position.is_empty():
		_carrier = air_volume.exchange(self,gravity,h)
		for i in _carrier.size(): _carrier[i] += gravity/drag_s
	else: _carrier.clear()


func free_motion(h: float) -> void:
	for i in position.size():
		var fraction := 1. - minf(1., delays[i] / h)
		participation[i] = fraction
		var drag := _drag if fraction == 1. else exp(-drag_s * h * fraction)
		var terminal := _carrier[i] if not _carrier.is_empty() else _terminal
		free_velocity[i] = terminal + (velocity[i] - terminal) * drag


## Linear air drag is integrated analytically. The contribution paid by
## the same providers as the bulk is applied after the common free step.
func move(h: float, sum: PackedInt64Array, offset: int, strain: PackedFloat32Array) -> void:
	for i in position.size():
		var dv := Vector3.ZERO
		if not sum.is_empty():
			var j := 3 * (i + offset)
			dv = Vector3(sum[j], sum[j+1], sum[j+2]) / Influence.UNITS_PER_M_S
			if strain[i] > 0.:
				radii[i] = maxf(.002, radii[i] * exp(-strain[i]*h))
		var elapsed := h * participation[i]
		var travel := _travel if elapsed == h else (1. - exp(-drag_s * elapsed)) / drag_s
		var terminal := _carrier[i] if not _carrier.is_empty() else _terminal
		position[i] += terminal * elapsed + (velocity[i] - terminal) * travel + dv * elapsed
		delays[i] = maxf(0., delays[i]-h)
		velocity[i] = free_velocity[i] + dv


func snapshot() -> Dictionary:
	return {"position": position, "previous": previous, "earlier": earlier, "velocity": velocity,
		"radii_m": radii, "masses_mg": masses, "seeds": seeds, "mass_mg": mass_mg}
