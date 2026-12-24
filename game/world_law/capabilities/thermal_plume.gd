extends RefCounted
## A mixed pocket advects steam and its own entrained condensate. Once
## condensed, it returns to the standard airborne liquid solver. There is
## no magic origin, target or scene clock in this transport.
# Wire bound of one native transfer. Active pockets from earlier steps
# do not use up the current step's acceptance of heat.
const TRANSFER_LIMIT := 4096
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
	var stretch := Vector3.ZERO
	var mixed_m2 := 0.
	var ambient := 0
	var loading := Vector3.ZERO

var pockets: Array[Pocket] = []
var holder := ""
var generation := 0
var mg := 0
var fog_mg := 0
var returned_mg := 0
# Only airborne condensate has this formation history. Coalescence or
# deposition ends it, even when the water belongs to the same lot.
var condensate := {}
var snow: RefCounted
var collectors: Array[Dictionary] = []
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
func feed(p: Vector3, v: Vector3, amount: int, tags: Array, pitch: float, recycled := false) -> Pocket:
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
	if not recycled: evaporated_mg += amount
	return parcel

func ambient_cost(dt: float) -> int:
	var demand := 0
	for q in pockets:
		# Dilute, entrained edges cool faster than a hot, crowded core.
		# Sample the last distributed air content before the new air step.
		var mixed := q.mixed_m2/maxf(.00001,q.radius*q.radius+q.mixed_m2)
		var exposure := .63+.55*mixed+.23/(1.+2.*q.loading.x)
		# As liquid leaves, the remaining vapour is exposed to the same
		# entrained air. Exchange with that air still costs real heat.
		var volume := 4.*PI/3.*pow(q.radius*q.radius+q.mixed_m2,1.5)
		var entrained := maxf(0.,volume-q.ref_volume)
		q.ambient = mini(heat_per_mg*q.mg-q.removed,roundi(specific_loss*dt*(exposure*q.mg+9000.*entrained)))
		demand += q.ambient
	return demand

# Buoyancy is external work by the ambient fluid in gravity. The same
# drag computation that entrains raindrops transmits the slip back into
# the carrier. The measured velocity difference across each footprint
# stretches and mixes its unresolved distribution.
func _couple(volume, gravity: Vector3, dt: float) -> bool:
	const RATE := 4.3
	var acc := PackedVector3Array()
	var start := PackedVector3Array()
	var ends := PackedVector3Array()
	var probe := PackedVector3Array()
	for q in pockets:
		var wet := float(q.removed)/(q.mg*heat_per_mg)
		acc.append(-gravity*_lift(wet))
		start.append(q.position)
		var radius := maxf(.41*volume.h,q.radius)
		for axis in [Vector3.RIGHT,Vector3.UP,Vector3.BACK]:
			probe.append(q.position+axis*radius)
			probe.append(q.position-axis*radius)
	var speeds: PackedVector3Array = volume.sample(probe)
	var flow: PackedVector3Array = volume.buoyant(pockets,acc,RATE,dt)
	if flow.size()!=pockets.size() or speeds.size()!=probe.size(): return false
	var gain := 1.-exp(-RATE*dt)
	for i in pockets.size():
		var q := pockets[i]
		var terminal := flow[i]+acc[i]/RATE
		ends.append(q.position+terminal*dt+(q.velocity-terminal)*(gain/RATE))
		q.velocity = q.velocity.lerp(terminal,gain)
		# Velocity differences across a physical diameter. A rigid spin
		# turns a footprint but cannot stretch it or produce mixing. Use
		# the symmetric part for strain, excluding uniform compression.
		var k := i*6
		var x := speeds[k]-speeds[k+1]
		var y := speeds[k+2]-speeds[k+3]
		var z := speeds[k+4]-speeds[k+5]
		var mean := (x.x+y.y+z.z)/3.
		var shear := Basis(Vector3(x.x-mean,.5*(x.y+y.x),.5*(x.z+z.x)),
			Vector3(.5*(x.y+y.x),y.y-mean,.5*(y.z+z.y)),
			Vector3(.5*(x.z+z.x),.5*(y.z+z.y),z.z-mean))
		var spread := sqrt(.5*(shear.x.length_squared()+shear.y.length_squared()+shear.z.length_squared()))
		# A shifted strain tensor has the same extension axes. A single
		# power iteration from the transported axis avoids sign popping.
		var extent: float = maxf(.41*volume.h,q.radius)
		var spin := Vector3(y.z-z.y,z.x-x.z,x.y-y.x)*(.25/extent)
		var front: Vector3 = q.stretch
		if spin.length_squared()>1.e-10: front = front.rotated(spin.normalized(),spin.length()*dt)
		var axis := front.normalized()
		var dilation: float = 1.2*spread
		if axis.is_zero_approx():
			var a := Vector3(shear.x.x,shear.y.y,shear.z.z)
			axis[a.max_axis_index()] = 1.
		axis = (shear*axis+axis*dilation).normalized()
		q.stretch = front.lerp(axis*minf(3.,spread),1.-exp(-dt*6.))
		# Integrate the unresolved mixing length across the sample. This
		# spreads the same mass, including after it leaves the high shear.
		q.mixed_m2 += (minf(4.,spread)*.21*extent+.0018)*dt
	var hits: PackedVector4Array = volume.transmission(start,ends)
	if hits.size()!=pockets.size(): return false
	for i in pockets.size():
		var q := pockets[i]
		var clipped: Array = volume.retain(start[i],ends[i],hits[i],q.velocity)
		q.position = clipped[0]
		q.velocity = clipped[1]
	return true

# Lost heat removes the excess lift. Only separated drops and solid
# precipitation have a terminal fall speed relative to the carrier.
static func _lift(wet: float) -> float:
	return .56*pow(maxf(0.,1.-wet),1.55)


func _shed(w,q: Pocket,dt: float,track: Dictionary) -> int:
	@warning_ignore("integer_division")
	var available := q.removed/heat_per_mg
	if available<=0: return 0
	var wet := float(q.removed)/(q.mg*heat_per_mg)
	# Collision frequency rises with the local liquid loading. A fully
	# cooled cloud can still spend time suspended; a warm one can rain.
	var loading := q.loading.y/(.28+q.loading.y)
	var rate := (.7+3.6*loading)*smoothstep(.37,.89,wet)+11.*smoothstep(.83,1.,wet)
	if rate<=0.: return 0
	var take := mini(available,ceili(available*(1.-exp(-dt*rate))))
	var liquid = w.dispersed
	var spread := sqrt(q.radius*q.radius+q.mixed_m2)
	var width := maxf(.004,.78*spread)
	# Reuse a nearby freely falling distribution while its slip and
	# footprint still coincide. Never merge across an occluder, active
	# selection or an already sampled receiver footprint.
	var slot: int = liquid.overlapping(q.position,q.velocity,clampf(spread*1.08,.08,.25),1.54,
		q.keys,track,condensate,w.phase.energy)
	if slot>=0 and not is_instance_valid(liquid.air_volume):
		for wall: AABB in w.obstacles:
			if wall.intersects_segment(q.position,liquid.position[slot])!=null:
				slot = -1
				break
	if not w.flow.ledger.split_lot(holder,w.world_id,w.lot,take): return -1
	if slot<0:
		w.issued += 1
		w.dispersed_count += 1
		liquid.append_part({"at":q.position,"velocity":q.velocity,"mg":take,
			"radius":width,"seed_id":2*w.dispersed_count+1},w.issued)
		condensate[w.issued] = spread
		if not q.keys.is_empty(): track[w.issued] = q.keys.duplicate()
	else:
		var f := float(take)/(int(liquid.masses[slot])+take)
		var key: int = liquid.serials[slot]
		var moment := q.position.distance_squared_to(liquid.position[slot])*f*(1.-f)
		condensate[key] = sqrt(lerpf(pow(condensate[key],2.),spread*spread,f)+moment)
		liquid.gather(slot,take,q.position,q.velocity,width)
	returned_mg += take
	return take


func _retire(q: Pocket,amount: int) -> void:
	q.ref_volume *= float(q.mg-amount)/q.mg
	q.mg -= amount
	q.removed -= heat_per_mg*amount
	mg -= amount


func advance(w, dt: float, absorbed: int, track: Dictionary) -> bool:
	fog_mg = 0
	var wind: Vector3 = w.dispersed.wind
	var record = w.flow.ledger.world(holder)
	var returning := PackedInt32Array()
	var before := returned_mg
	var demand := 0
	for q in pockets: demand += q.ambient
	var volume: Node3D = w.dispersed.air_volume
	var shared := is_instance_valid(volume)
	var at := PackedVector3Array()
	var radii := PackedFloat32Array()
	var amounts := PackedVector3Array()
	if shared and not _couple(volume,w.gravity,dt): return false
	for i in pockets.size():
		var q := pockets[i]
		var limit := heat_per_mg * q.mg
		var cooling := mini(q.ambient,roundi(float(absorbed)*q.ambient/demand)) if demand else 0
		demand -= q.ambient
		absorbed -= cooling
		q.removed += cooling
		var wet := float(q.removed)/limit
		var target := pow(q.ref_volume * .23873, 1./3.)
		q.radius += maxf(0., target-q.radius) * (1.-exp(-dt*1.7))
		if not shared:
			var slip := q.velocity - wind
			var buoyancy := _lift(wet)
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
		# A face can intercept the wet share once. Recompute eligibility
		# after interception so the same water cannot fall or freeze twice.
		for face in collectors:
			if q.removed<heat_per_mg: break
			var caught := _intercept(w,face,q,dt)
			if caught<0: return false
			if caught: _retire(q,caught)
		if q.mg>0:
			var drops := _shed(w,q,dt,track)
			if drops<0: return false
			if drops: _retire(q,drops)
		if q.mg==0:
			returning.append(i)
			continue
		@warning_ignore("integer_division")
		fog_mg += q.removed/heat_per_mg
		if shared:
			wet = float(q.removed)/(q.mg*heat_per_mg)
			at.append(q.position)
			radii.append(sqrt(q.radius*q.radius+q.mixed_m2))
			amounts.append(Vector3(1.-wet,wet,0.)*(q.mg*1.e-6))
	for k in range(returning.size()-1,-1,-1): pockets.remove_at(returning[k])
	if shared and not at.is_empty():
		if not volume.distribute(at,amounts,radii): return false
		var loading: PackedVector3Array = volume.air_density_at(at)
		if loading.size()!=pockets.size(): return false
		for i in pockets.size(): pockets[i].loading = loading[i]
	record.components.condensed_mg = fog_mg
	if before!=returned_mg: w.flow.refresh_profile(w.flow.ledger.world(w.world_id))
	return absorbed == 0

func snapshot() -> Dictionary:
	var pos := PackedVector3Array()
	var rest := PackedVector3Array()
	var speed := PackedVector3Array()
	var masses := PackedInt64Array()
	var mist := PackedFloat32Array()
	var radii := PackedFloat32Array()
	var ids := PackedInt64Array()
	var strain := PackedVector3Array()
	for q in pockets:
		pos.append(q.position)
		rest.append(q.origin)
		speed.append(q.velocity)
		ids.append(q.id)
		masses.append(q.mg)
		mist.append(float(q.removed)/(q.mg*heat_per_mg))
		radii.append(sqrt(q.radius*q.radius+q.mixed_m2))
		strain.append(q.stretch)
	return {"mass_mg":mg,"mist_mg":fog_mg,"position":pos,"rest":rest,"velocity":speed,"masses_mg":masses,
		"wet":mist,"stretch":strain,"radii":radii,"serials":ids}


## One static, exposed box support. Use the mixed footprint and normal
## incoming flux, never an overlap test on the cold region alone.
func _intercept(w, face: Dictionary, q: Pocket, dt: float) -> int:
	var frame: Transform3D = face.frame
	var half: Vector3 = face.half
	var p := frame.affine_inverse()*q.position
	var near := p.clamp(-half,half)
	var offset := p-near
	var radius := sqrt(q.mixed_m2+q.radius*q.radius)
	if offset.length_squared()>=radius*radius or offset.is_zero_approx(): return 0
	var axis := offset.abs().max_axis_index()
	var n := Vector3.ZERO
	n[axis] = signf(offset[axis])
	var velocity := frame.basis.transposed()*q.velocity
	var incident := -velocity.dot(n)
	if incident<=0.: return 0
	var contact := 1.-offset.length_squared()/(radius*radius)
	@warning_ignore("integer_division")
	var wet := q.removed/heat_per_mg
	var take := mini(wet,roundi(wet*contact*(1.-exp(-incident*dt/radius))))
	if take<=0: return 0
	var book = w.flow.ledger
	var host = book.world(face.id)
	if not host or not book.can_split_lot(holder,face.id,w.lot,take): return -1
	var surface: Dictionary = host.components.surface
	var account = book.account(face.sink)
	var unit: int = w.phase._warm+w.phase.law.fusion_j_kg
	@warning_ignore("integer_division")
	var frozen := mini(take,int(account.available_micro)/unit) if face.cold else 0
	if frozen and not account.spend("contact/%s/%s/%s"%[holder,w.revision,q.id],"thermal_J",frozen*unit): return -1
	if not book.split_lot(holder,face.id,w.lot,take): return -1
	if frozen:
		var lots: Dictionary = surface.get_or_add("rime_lots",{})
		lots[w.lot] = int(lots.get(w.lot,0))+frozen
		surface.host_frost_mass_mg = int(surface.get("host_frost_mass_mg",0))+frozen
		surface.frost_mass_mg = int(surface.get("frost_mass_mg",0))+frozen
		surface.frost_thickness_m = surface.frost_mass_mg/(917.e6*surface.area_m2)
	if take>frozen:
		const Flow = preload("res://world_law/capabilities/material_flow.gd")
		Flow.set_film_capacity(host,Flow.wet_mass_mg(host)+take-frozen)
		Flow.adjust_film(host,{w.lot:take-frozen},1)
	# Contact footprints are local to the support. Keep opposite faces
	# separate, including where they meet along an edge.
	var key := Vector4i(roundi(near.x/.065),roundi(near.y/.065),roundi(near.z/.065),int(n[axis])*(axis+1))
	var patch: Dictionary = surface.contacts.get_or_add(key,{"at":near,"normal":n,"radius":radius,
		"rime":0,"film":0,"ice":0,"direction":Vector3.ZERO})
	var share: float = float(take)/(take+patch.rime+patch.film+patch.ice)
	patch.at = patch.at.lerp(near,share)
	patch.radius = lerpf(patch.radius,radius*sqrt(contact),share)
	if not patch.rime and frozen: patch.direction = velocity.slide(n).normalized()
	patch.rime += frozen
	patch.film += take-frozen
	surface.revision += 1
	w.flow.publish(holder,face.id,"material_flow","material",{"position":frame*near},
		{"lot":w.lot,"velocity":q.velocity},{"transferred_mg":take,"ice_delta_mg":frozen,
		"impulse_ns":q.velocity.length()*take/1.e6,"signed_micro_J":-unit*frozen},face.sink)
	return take
