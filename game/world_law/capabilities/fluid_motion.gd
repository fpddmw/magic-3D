extends RefCounted
## Local samples of one fluid. Contact, pressure, external forces and
## transport share the same positions. No ledger, renderer or spell dependency.
const Dispersed = preload("res://world_law/capabilities/dispersed_liquid.gd")
const Constitution = preload("res://world_law/capabilities/fluid_constitution.gd")
const CONTACT_RADII := 1.35
const SUPPORT := 1.90
const W0 := 315. / (64. * PI * SUPPORT * SUPPORT * SUPPORT)
const GRAD := 6. * W0 / (SUPPORT * SUPPORT)
# Resolve a pressure gradient inside the wet footprint. Using the wider
# volumetric support here made static layers spread past their contact radius.
const HEIGHT_SUPPORT := 1.44
const HEIGHT_GRAD := 24. / (PI * HEIGHT_SUPPORT * HEIGHT_SUPPORT * HEIGHT_SUPPORT * HEIGHT_SUPPORT)

const Network = preload("res://world_law/capabilities/solid_network.gd")
var structure: Network
var sections := {} # measured, oriented load sections keyed by stable serial
var dispersed := Dispersed.new()
var material: Constitution
var gravity := Vector3(0., -9.81, 0.)
var spacing: float
var bed_y: float
var unit_kg: float
var weights := PackedFloat32Array() # current mass / nominal mass
var support_y := PackedFloat32Array()
var impacts: Array[Dictionary] = []
var serials := PackedInt64Array()
var parents := PackedInt64Array() # numerical subdivision only, zero for a transfer
var issued := 0
# The caller supplies world-space bounds for static, axis-aligned masonry.
var obstacles: Array[AABB] = []
var position := PackedVector3Array()
var velocity := PackedVector3Array()
var links := PackedInt64Array()
var contact := PackedByteArray()
# An interval is a piece of supplied liquid, not a point moving through
# empty space. A disconnected free body has no through-flow interval.
var intervals := PackedFloat32Array()
var _diameter := PackedFloat32Array()
var _walls := AABB()
var through := PackedInt64Array() # preceding serial in an uninterrupted flux
var _order := PackedInt64Array()
var _pairs := PackedInt64Array()
var _neighbours := PackedInt64Array()
var _density := PackedFloat32Array()
var _pressure := PackedFloat32Array()
var _dv := PackedVector3Array()

const Influence = preload("res://world_law/capabilities/fluid_influence.gd")
# One integration consumes the offered fields, even if the fluid is empty.
# Retaining a stale paid force across steps is never implicit.
var _offered: Array[Influence] = []
var _free := PackedVector3Array()
var _applied := PackedInt64Array()


func offer(field: Influence) -> void:
	if field and field not in _offered:
		_offered.append(field)


func configure(substance: Constitution, unit_volume_m3: float, ground_y: float) -> bool:
	if not position.is_empty() or substance == null or unit_volume_m3 <= 0. \
			or not is_finite(unit_volume_m3) or not is_finite(ground_y):
		return false
	if not substance.valid() or not is_finite(unit_volume_m3 * substance.density_kg_m3):
		return false
	material = substance
	unit_kg = unit_volume_m3 * substance.density_kg_m3
	spacing = pow(unit_volume_m3, 1. / 3.)
	bed_y = ground_y
	return true


func add_sample(where: Vector3, motion: Vector3, parent := 0, share := 1.) -> void:
	if not material or not where.is_finite() or not motion.is_finite() or not is_finite(share) or share <= 0.:
		return
	var scale := pow(share,1./3.)
	var bottom := bed_y + spacing * .47 * scale
	issued += 1
	serials.append(issued)
	parents.append(parent)
	weights.append(share)
	intervals.append(0.)
	_diameter.append(pow(weights[-1], 1./3.))
	through.append(0)
	support_y.append(bed_y)
	contact.append(int(where.y <= bottom))
	position.append(Vector3(where.x, maxf(where.y, bottom), where.z))
	velocity.append(motion)
	_density.append(0.)
	_pressure.append(0.)
	_dv.append(Vector3.ZERO)
	_neighbours.clear()


func set_mass_ratio(index: int, ratio: float) -> void:
	weights[index] = ratio
	_diameter[index] = pow(weights[index],1./3.)


func _remove_samples(indices: PackedInt32Array, reconnect := true) -> void:
	for k in range(indices.size()-1, -1, -1):
		var i := indices[k]
		serials.remove_at(i)
		parents.remove_at(i)
		weights.remove_at(i)
		intervals.remove_at(i)
		_diameter.remove_at(i)
		through.remove_at(i)
		support_y.remove_at(i)
		contact.remove_at(i)
		position.remove_at(i)
		velocity.remove_at(i)
		_density.remove_at(i)
		_pressure.remove_at(i)
		_dv.remove_at(i)
	if reconnect: _connect()
	else: _neighbours.clear()


func integrate(dt: float) -> void:
	impacts.clear()
	var fields := _offered
	_offered = []
	var air := dispersed.position.size()
	if (position.is_empty() and air == 0) or not is_finite(dt) or dt <= 0.:
		return
	# Free droplets do not see bulk pressure. Use the identical analytic
	# flight as the upstream domain until a field actually acts.
	if air and fields.is_empty():
		dispersed.advance_free(gravity, dt)
		if position.is_empty(): return
		air = 0
	if _neighbours.is_empty():
		_connect(false)
	# A distant masonry cluster can be skipped for the whole flight.
	# Test the horizontal footprint too, since support below still matters.
	if not obstacles.is_empty():
		_walls = obstacles[0]
		for index in range(1, obstacles.size()):
			_walls = _walls.merge(obstacles[index])
	var peak_speed2 := 0.
	for v in velocity:
		peak_speed2 = maxf(peak_speed2, v.length_squared())
	# Bound acoustic propagation and advection independently. Neither the
	# visual surface nor a target shape limits the particle velocities.
	var speed := maxf(material.pressure_speed_m_s, sqrt(peak_speed2))
	var steps := clampi(ceili(dt * maxf(120., speed / (.36 * spacing)) - 1.e-5), 1, 48)
	var h := dt / steps
	var bulk := position.size()
	var ids := serials.duplicate() if air else serials
	var shares := weights.duplicate() if air else weights
	var strain := PackedFloat32Array()
	if air:
		dispersed.begin(gravity, h)
		strain.resize(air)
		ids.append_array(dispersed.serials)
		for mg in dispersed.masses: shares.append(mg / (unit_kg * 1.e6))
	if not fields.is_empty():
		_free.resize(bulk)
		_applied.resize(3 * (bulk + air))
	for substep in steps:
		_dv.fill(gravity * h)
		# An entirely connected set has no free pair. Keep all external
		# forces and contacts, restore pairs immediately after a break.
		if not structure or not structure.one_island(bulk): _stress(h)
		if air: dispersed.free_motion(h)
		if not fields.is_empty():
			_applied.fill(0)
			for i in position.size():
				_free[i] = velocity[i] + _dv[i]
			# One force cap, evaluated against every share before applying it.
			var points := position.duplicate() if air else position
			var free_v := _free.duplicate() if air else _free
			var initial := velocity.duplicate() if air else velocity
			if air:
				points.append_array(dispersed.position)
				free_v.append_array(dispersed.free_velocity)
				initial.append_array(dispersed.velocity)
				strain.fill(0.)
			for field in fields:
				field.contribute(points, free_v, ids, gravity, unit_kg, spacing,
					h, dt - h * substep, _applied, shares, strain, dispersed.participation)
			# Rounding after each provider made the outcome depend on the
			# alphabetical order of clause names. Commit a single vector.
			for i in position.size():
				_dv[i] += Vector3(_applied[3*i], _applied[3*i+1], _applied[3*i+2]) / Influence.UNITS_PER_M_S
			var delta := _dv.duplicate() if air else _dv
			for k in air:
				var j := 3 * (bulk + k)
				delta.append(free_v[bulk+k] - initial[bulk+k] + Vector3(_applied[j], _applied[j+1], _applied[j+2]) / Influence.UNITS_PER_M_S)
			for field in fields:
				field.account(free_v, initial, delta, shares, unit_kg)
		if air: dispersed.move(h, _applied, bulk, strain)
		if structure: structure.predict(self,h)
		_move(h)
		if structure: structure.support(self,h)
		if substep == steps-1 or not structure or not structure.one_island(bulk):
			_connect(substep == steps-1)


# Weakly compressible pressure with a compact normalized poly6 kernel.
# Pressure is unilateral at the free surface. The gradient, cohesion and
# viscous exchange are pair impulses, never a per-particle drag to rest.
func _stress(dt: float) -> void:
	var c2 := material.pressure_speed_m_s * material.pressure_speed_m_s
	var inv_h2 := 1. / (SUPPORT * SUPPORT * spacing * spacing)
	var pressure_gradient := c2 / spacing
	var onset := .400 * material.pressure_speed_m_s
	var shear := material.shear_rate
	var compression := material.compression_rate
	var cohesion := material.cohesion_m_s2
	for i in position.size():
		var rho := _density[i]
		_pressure[i] = c2 * maxf(0., rho - .92) / maxf(.8464, rho*rho)
	# Most pairs inside an already rigid cluster require no pair solve.
	# Keep the same pressure kernel for the still-mobile fraction.
	var bound := PackedFloat32Array()
	var group := PackedInt32Array()
	var range_m := PackedFloat32Array()
	if structure:
		bound = structure.fraction
		group = structure.components
		range_m = structure.contact_bound
	for pair: int in _neighbours:
		var i := pair >> 32
		var j := pair & 0xffffffff
		var both := false
		if structure:
			both = bound[i] > 0. and bound[j] > 0.
			if both and group[i] == group[j]: continue
		var d := position[j] - position[i]
		var r2 := d.length_squared()
		var distance := sqrt(maxf(.00000001, r2))
		var direction := d / distance
		if structure and (bound[i] > 0. or bound[j] > 0.):
			if distance <= range_m[i]+range_m[j]:
				structure.resist(self,i,j,direction,distance,dt)
			if both or bound[i] == 1. or bound[j] == 1.: continue
		if r2*inv_h2 >= 1.: continue
		var q := distance / spacing
		var fall := 1. - r2 * inv_h2
		var grad := GRAD * fall * fall * q / spacing
		var push := (_pressure[i] + _pressure[j]) * grad
		# Finite core prevents isolated particles in a dilute jet from crossing
		# without interaction. No rest-length bonds are created.
		var core := .50
		# Two adjacent slices in a wide jet can be thinner than the
		# volumetric core. Do not bounce them apart just for filling the
		# inlet. A collision or the end of continuity restores the core.
		if intervals[i] > 0. and intervals[j] > 0. \
				and (through[i] == serials[j] or through[j] == serials[i]):
			var travel := velocity[i].length()*intervals[i] + velocity[j].length()*intervals[j]
			core = minf(core, .39 * travel / spacing)
		if core > q: push += pressure_gradient * (core - q) * 2.6
		var weight := fall * fall
		# A layer thinner than one sample cannot express a hydrostatic
		# gradient by vertical stacking. Use -g grad(h) in the contact
		# plane, only between neighbours resting on the same support.
		if q < HEIGHT_SUPPORT and contact[i] and contact[j] and support_y[i] == support_y[j]:
			var layer := 1. - q*q / (HEIGHT_SUPPORT * HEIGHT_SUPPORT)
			push += maxf(0., -gravity.y) * HEIGHT_GRAD * layer * layer * q
		var v := velocity[j] - velocity[i]
		var closing := minf(0., v.dot(direction))

		# Quadratic artificial viscosity absorbs unresolved normal impact
		# energy, without applying viscosity to the tangential flow.
		var impact := maxf(0., -closing - onset)
		# Dissipation at a closing front scales with crossing time. An
		# unresolved oblique impact exchanges some tangential momentum too.
		# Parallel transport and rigid spin have zero normal approach.
		var approach := maxf(0., -closing / spacing - 3.8)
		var damp := compression + .82 * approach + 0.72 * impact / spacing
		var stress := direction * (cohesion * weight - push + damp * weight * closing)
		var mixing := shear + .22 * approach + .225 * maxf(0., v.length() / spacing - 2.6)
		var impulse := (stress + mixing * weight * v) * dt
		if structure:
			impulse *= (1.-bound[i])*(1.-bound[j])
		_dv[i] += impulse * weights[j]
		_dv[j] -= impulse * weights[i]


func _move(dt: float) -> void:
	var wall_slip := exp(-material.bed_drag * dt)
	var lo := _walls.position
	var hi := _walls.end
	var empty: Array[AABB] = []
	for i in position.size():
		var radius := spacing * .47 * _diameter[i]
		if structure: radius = structure.contact_radius(self,i,Vector3.DOWN,radius)
		var v := velocity[i] + _dv[i]
		var pt := position[i] + v * dt
		var floor_level := bed_y
		var grounded := false
		var nearby := pt.x + radius >= lo.x and pt.x - radius <= hi.x \
				and pt.z + radius >= lo.z and pt.z - radius <= hi.z
		for box in (obstacles if nearby else empty):
			# Sphere against the closest point. A square expansion of a
			# box would leave beads hovering beyond its upper edges.
			var offset := pt - pt.clamp(box.position, box.end)
			var d2 := offset.length_squared()
			if d2 < radius * radius:
				var outward := Vector3.ZERO
				if d2 < 1.e-10:
					var low := pt - box.position
					var high := box.end - pt
					var side := low.min(high).min_axis_index()
					outward[side] = -1. if low[side] < high[side] else 1.
					pt[side] = box.position[side] if outward[side] < 0. else box.end[side]
				else:
					outward = offset.normalized()
				pt += (radius - sqrt(d2)) * outward
				var vn := v.dot(outward)
				if vn < 0.:
					if outward.y > .8:
						_record_contact(i, pt - outward*radius, v, -vn)
					v = v.slide(outward)*wall_slip - material.restitution*vn*outward
				grounded = grounded or outward.y > .999
			if pt.x >= box.position.x and pt.x <= box.end.x and pt.z >= box.position.z \
					and pt.z <= box.end.z and pt.y > box.end.y:
				floor_level = maxf(floor_level, box.end.y)
		if pt.y <= bed_y + radius:
			grounded = true
			pt.y = bed_y + radius
			# Never cancel a separating velocity at a near-bed source.
			if v.y < 0.:
				_record_contact(i, pt - Vector3.UP*radius, v, -v.y)
				v.x *= wall_slip
				v.z *= wall_slip
				v.y *= -material.restitution
		support_y[i] = floor_level
		contact[i] = int(grounded)
		position[i] = pt
		velocity[i] = v


func _record_contact(i: int, point: Vector3, incoming: Vector3, speed: float) -> void:
	if contact[i] == 0 and speed > 0. and (not structure or structure.fraction[i] == 0.):
		impacts.append({"position": point, "velocity": incoming, "speed_m_s": speed,
			"serial": serials[i], "mass_mg": roundi(weights[i] * unit_kg * 1.e6),
			"impulse_Ns": (1.+material.restitution)*speed*unit_kg*weights[i]})


# Sort along the longest axis. Quantization only enlarges the candidate
# set by one bin. Evaluate real pair distances and emit canonical (i,j)
# order to the bus. No need to build a presentation graph at each substep.
func _connect(final := true) -> void:
	_neighbours.clear()
	if final:
		links.clear()
		_pairs.clear()
	var n := position.size()
	if not n: return
	var bounds := AABB(position[0], Vector3.ZERO)
	for i in n:
		_density[i] = W0 * weights[i]
		bounds = bounds.expand(position[i])
	var axis := bounds.size.max_axis_index()
	var cutoff := spacing * SUPPORT
	var cutoff2 := cutoff * cutoff
	var contact2 := (spacing * CONTACT_RADII) ** 2
	var film2 := (spacing * 1.74) ** 2
	# A cross-section may be wider than a fluid kernel. Enlarge the
	# contact search only. Additional pairs carry no pressure or flux.
	var search := cutoff
	var reach := PackedFloat32Array()
	if not sections.is_empty():
		reach.resize(n)
		for i in n:
			var s: Dictionary = sections.get(serials[i],{})
			reach[i] = Network.Faces.bound(Vector3(s.width,s.length,s.depth),s.get("slope",Vector2.ZERO)) if not s.is_empty() else spacing*_diameter[i]
			search = maxf(search,2.*reach[i])
	var factor := 4096. / search
	# Keep the original row in the low bits, including for negative x/y/z.
	var stride := nearest_po2(n)
	var mask := stride-1
	var bin_limit := 4097 * stride
	_order.resize(n)
	for i in n:
		_order[i] = floori(position[i][axis] * factor) * stride + i
	_order.sort()
	for a in n:
		var code := _order[a]
		var i := code & mask
		var p := position[i]
		for b in range(a+1, n):
			var next := _order[b]
			if next - code >= bin_limit: break
			var j := next & mask
			var d2 := p.distance_squared_to(position[j])
			if d2 >= cutoff2:
				if not reach.is_empty() and d2 < (reach[i]+reach[j])**2:
					_neighbours.append((i << 32) | j)
				continue
			_neighbours.append((i << 32) | j)
			var f := 1. - d2 / cutoff2
			var amount := W0 * f * f * f
			_density[i] += amount * weights[j]
			_density[j] += amount * weights[i]
			if not final: continue
			var footprint := .5 * (_diameter[i]+_diameter[j])
			var reach2 := contact2 * footprint * footprint
			var connected := d2 < reach2
			if not connected and d2 < film2 and support_y[i] == support_y[j]:
				var top := (maxf(p.y, position[j].y) - support_y[i]) / spacing
				var height := absf(p.y - position[j].y) / spacing
				var flat := 1. - smoothstep(.14, .56, height)
				var layer := flat * (1. - smoothstep(.53, 1.88, top))
				connected = d2 < lerpf(reach2, film2, layer)
			if connected: _pairs.append(maxi(i,j)*n+mini(i,j))
	if not final: return
	# Test the facing ends of successive slices as well. A narrow jet
	# can travel several kernel widths per tick. A closed tap, an impact,
	# or an actual gap ends continuity, even if the ids are consecutive.
	for i in n:
		if intervals[i] <= 0.: continue
		if contact[i] or _density[i] > .47:
			intervals[i] = 0.
			through[i] = 0
			continue
		if not i or through[i] != serials[i-1] or intervals[i-1] <= 0.:
			through[i] = 0
			continue
		var gap := position[i-1] - position[i]
		var segment := .5 * (velocity[i]*intervals[i] + velocity[i-1]*intervals[i-1])
		if (gap-segment).length_squared() > .34*spacing*spacing or gap.dot(segment) <= 0.:
			through[i] = 0
		else:
			_pairs.append(i*n+i-1)
	_pairs.sort()
	var previous := -1
	for key in _pairs:
		if key == previous: continue
		previous = key
		@warning_ignore("integer_division")
		links.append(key / n)
		links.append(key % n)
