extends RefCounted
## A mixed pocket advects steam and its own entrained condensate. Once
## condensed, it returns to the standard airborne liquid solver. There is
## no magic origin, target or scene clock in this transport.
const LIMIT := 112
class Pocket:
	var position: Vector3
	var velocity: Vector3
	var mg := 0
	var removed := 0
	var id: int
	var radius: float
	var keys: Array
	var ref_volume := 0.
	var origin: Vector3

var pockets: Array[Pocket] = []
var holder := ""
var generation := 0
var mg := 0
var fog_mg := 0
var returned_mg := 0
var evaporated_mg := 0
var heat_per_mg: int
var specific_loss: float
var source_k: float
var _next := 0

func attach(w, profile) -> bool:
	holder = w.world_id + "/vapor/" + str(w.generation)
	var record = w.flow.ledger.create_world(holder, "phase:" + w.world_id, w.flow.ledger.world(w.world_id).engine_binding)
	if not record: return false
	generation = w.flow.ledger.current_world_generation(holder)
	record.components.medium_profile = "water_vapor"
	source_k = profile.boiling_k
	specific_loss = profile.ambient_sink_w_kg
	heat_per_mg = profile.sensible(profile.boiling_k) + profile.vaporization_j_kg - profile.sensible(profile.inlet_k)
	return true

func current(w) -> bool:
	var book = w.flow.ledger
	return book.is_alive(holder) and book.current_world_generation(holder) == generation \
		and book.world(holder).content.lot.get(w.lot, 0) == mg

## A short-range merge conserves both linear momentum and centre of mass.
## Only equally selected portions can share an unresolved parcel.
func feed(p: Vector3, v: Vector3, amount: int, tags: Array, pitch: float) -> void:
	var parcel: Pocket
	var d2 := pow(pitch * 1.65, 2.)
	for q in pockets:
		if q.keys != tags or q.removed > 0 and q.removed >= heat_per_mg * q.mg / 5.: continue
		var gap := q.position.distance_squared_to(p)
		if gap < d2:
			parcel = q
			d2 = gap
	if not parcel:
		parcel = Pocket.new()
		pockets.append(parcel)
		_next += 1
		parcel.id = _next
		parcel.keys = tags.duplicate()
	parcel.mg += amount
	var f := float(amount) / parcel.mg
	parcel.origin = parcel.origin.lerp(p,f)
	parcel.position = parcel.position.lerp(p, f)
	parcel.velocity = parcel.velocity.lerp(v, f)
	# Specific gas volume at the reference pressure. Newly evaporated
	# material starts at its issuer's footprint and expands by entrainment.
	parcel.ref_volume += amount * 1.67e-6
	parcel.radius = maxf(.52*pitch, parcel.radius)
	mg += amount
	evaporated_mg += amount

func ambient_cost(dt: float) -> int:
	var demand := 0
	for q in pockets:
		demand += mini(heat_per_mg*q.mg - q.removed, roundi(specific_loss*q.mg*dt))
	return demand

func advance(w, dt: float, absorbed: int, track: Dictionary) -> bool:
	fog_mg = 0
	var wind: Vector3 = w.dispersed.wind
	var record = w.flow.ledger.world(holder)
	var returning := PackedInt32Array()
	for i in pockets.size():
		var q := pockets[i]
		var limit := heat_per_mg * q.mg
		var cooling := mini(absorbed, mini(limit - q.removed, roundi(specific_loss*q.mg*dt)))
		absorbed -= cooling
		q.removed += cooling
		var wet := float(q.removed)/limit
		var target := pow(q.ref_volume * .23873, 1./3.)
		q.radius += maxf(0., target-q.radius) * (1.-exp(-dt*1.7))
		# Entrainment of neighbouring air breaks axial symmetry. This
		# mode samples the circulation across the pocket's own footprint.
		var swirl := Vector3(sin(3.8*q.position.y+q.id*1.73), .25*cos(4.3*q.position.x+q.id*.64),
			cos(3.3*q.position.y+q.id*2.19))
		var entrained := sqrt(w.gravity.length()*q.radius)*(.38+.28*wet)
		var slip := q.velocity - wind - swirl*entrained
		var buoyancy := .56 * (1. - wet) - .26 * wet
		q.velocity += (-w.gravity * buoyancy - slip * (1.28 + .55 * slip.length())) * dt
		q.position += q.velocity * dt
		if q.position.y < w.bed_y + .35*q.radius:
			q.position.y = w.bed_y + .35*q.radius
			q.velocity.y = maxf(0., q.velocity.y)
		for wall in w.obstacles:
			if wall.has_point(q.position):
				var low: Vector3 = q.position - wall.position
				var high: Vector3 = wall.end - q.position
				var side := low.min(high).min_axis_index()
				q.position[side] = wall.position[side] if low[side] < high[side] else wall.end[side]
				q.velocity[side] = 0.
		if q.removed == limit and w.dispersed.room() > 0:
			if not w.flow.ledger.split_lot(holder, w.world_id, w.lot, q.mg): return false
			w.issued += 1
			w.dispersed_count += 1
			# Newly separated drops start with the pocket's velocity, not
			# the velocity of an inlet. No second spell or authorization.
			w.dispersed.append_part({"at":q.position,"velocity":q.velocity,"mg":q.mg,
				"radius":maxf(.004,.34*q.radius),"seed_id": 2*w.dispersed_count+1}, w.issued)
			if not q.keys.is_empty(): track[w.issued] = q.keys
			mg -= q.mg
			returned_mg += q.mg
			returning.append(i)
		else:
			@warning_ignore("integer_division")
			fog_mg += q.removed / heat_per_mg
	for k in range(returning.size()-1,-1,-1): pockets.remove_at(returning[k])
	record.components.condensed_mg = fog_mg
	if not returning.is_empty(): w.flow.refresh_profile(w.flow.ledger.world(w.world_id))
	return absorbed == 0

func snapshot() -> Dictionary:
	var pos := PackedVector3Array()
	var rest := PackedVector3Array()
	var speed := PackedVector3Array()
	var masses := PackedInt64Array()
	var mist := PackedFloat32Array()
	var radii := PackedFloat32Array()
	var ids := PackedInt64Array()
	for q in pockets:
		pos.append(q.position)
		rest.append(q.origin)
		speed.append(q.velocity)
		ids.append(q.id)
		masses.append(q.mg)
		mist.append(float(q.removed)/(q.mg*heat_per_mg))
		radii.append(q.radius)
	return {"mass_mg":mg,"mist_mg":fog_mg,"position":pos,"rest":rest,"velocity":speed,"masses_mg":masses,
		"wet":mist,"radii":radii,"serials":ids}
