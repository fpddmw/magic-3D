extends RefCounted
## One phase field per moving lot. Serial numbers survive storage compaction.
## At centre resolution mixed shares move together until release. Resolved
## intervals instead transfer their affected mass to mobile ice locally.
const Phase = preload("res://world_law/capabilities/phase_change.gd")
const Constitution = preload("res://world_law/capabilities/phase_constitution.gd")
const Region = preload("res://world_law/capabilities/thermal_region.gd")
const Plume = preload("res://world_law/capabilities/thermal_plume.gd")
var law: Constitution
var air := Plume.new()
var tags := {}
var energy := {} # microjoules relative to liquid at the melting point
var frozen := {} # integer milligrams per moving volume
var solid_mg := 0
var inlet_uj := 0 # signed initial state relative to inflowing liquid
var supplied_uj := 0
var extracted_uj := 0
var ambient_uj := 0
var exported_uj := 0 # sensible difference relative to inlet, received outside the domain
var _ambient: String
var _sink: String
var _supply: String
var _warm: int
var _hot: int
var _gas: int
var _next := 0
var _offers := {}
var _owners := {}
var _exposure := PackedFloat32Array()
# Only committed liquid-to-gas transfers of this step, before entrainment.
# xyz is the source position, w the transferred kilograms.
var vents := PackedVector4Array()
var vent_velocity := PackedVector3Array()

func attach(w, profile: Constitution, source: String, sink: String, environment: String) -> bool:
	if not profile or not profile.valid() or w.nominal_mg <= 0: return false
	for key in [source,sink,environment]:
		var a = w.flow.ledger.account(key)
		if not a or a.unit != "thermal_J": return false
	if profile.can_vaporize and not air.attach(w,profile): return false
	law = profile
	_supply = source
	_sink = sink
	_ambient = environment
	_warm = profile.sensible(profile.inlet_k)
	_hot = profile.sensible(profile.boiling_k)
	_gas = _hot + (profile.vaporization_j_kg if profile.can_vaporize else 0)
	return true

func register_selection(owner: RefCounted) -> int:
	_next += 1
	_owners[_next] = weakref(owner)
	return _next


func offer(w, id: String, region: Region, power: float, dt: float, limit: int, claim := {}) -> void:
	if power <= 0. or dt <= 0. or _offers.has(id) or not w.Selection.within(w,limit,claim): return
	# Even an ordinary world source cannot fall back to bulk heat
	# when its required boundary cannot be observed.
	if region.via!="volume" and not w.quadrature: return
	# Capture on first funded use, before admitting later material. Releasing
	# and recasting creates a fresh provider. Closing a valve doesn't.
	if region.attached and region.token == 0:
		region.token = register_selection(region)
		for i in w.position.size():
			if region.covers(w.position[i]): _mark(w.serials[i], _next)
		for q in air.pockets:
			if region.covers(q.position): q.keys.append(_next)
	_offers[id] = {"region":region,"power":power,"dt":dt,"limit":limit,"issued":w.issued,"claim":claim}

## A passive contact is an internal exchange. It contributes a live
## surface to the same ordered phase step, with no caster or heat grant.
func offer_contact(w, other, patch: Dictionary, specific: float, dt: float) -> void:
	var thermal: Dictionary = other.components.get("thermal",{})
	var k: float = thermal.get("contact_w_m2_k",0.)
	if k<=0. or dt<=0. or not w.quadrature or not w.flow.ledger.is_alive(other.world_id): return
	var id: String = "/contact/"+other.world_id
	if _offers.has(id): return
	var body_k: float = thermal.temperature_K
	var capacity: float = thermal.heat_capacity_J_per_K
	var limit_k := law.melting_k
	var target := -1.
	var difference := body_k-limit_k
	# Once unable to cross the phase boundary, equilibrate the two
	# finite sensible reservoirs. No boiling through the resolved port.
	if body_k>=law.melting_k and not patch.solid_mg:
		if not patch.liquid_mg: return
		var fluid_capacity: float = patch.liquid_mg*1.e-6*law.specific_j_kg_k
		var fluid_k := law.melting_k+specific/law.specific_j_kg_k
		difference = body_k-fluid_k
		limit_k = minf(law.boiling_k,body_k-difference*fluid_capacity/(capacity+fluid_capacity))
		target = maxf(0.,(limit_k-law.melting_k)*law.specific_j_kg_k)
	elif not patch.liquid_mg and patch.solid_mg and body_k<=law.melting_k:
		var frost_capacity: float = patch.solid_mg*1.e-6*law.solid_specific_j_kg_k
		var solid_k: float = law.melting_k+minf(0.,specific)/law.solid_specific_j_kg_k
		difference = body_k-solid_k
		limit_k = body_k-difference*frost_capacity/(capacity+frost_capacity)
		target = (limit_k-law.melting_k)*law.solid_specific_j_kg_k-law.fusion_j_kg
	elif (difference<0. and not patch.liquid_mg) or (difference>0. and not patch.solid_mg):
		return
	if not difference: return
	# Integer ceiling at equilibrium prevents repeating fractional credit.
	var endpoint := limit_k*capacity*1.e6
	if not is_finite(endpoint) or endpoint>=float(0x7fffffffffffffff): return
	var available := absi(roundi(endpoint)-int(thermal.sensible_micro_J))
	if not available: return
	var region := Region.new()
	region.via = "contact"
	region.contact = patch
	region.pose = Transform3D(patch.frame,patch.position)
	region.radius = patch.radius+2.*w.quadrature.pitch
	region.geometry = {"shape":"sphere","radius_m":region.radius}
	region.phase = "liquid" if target>=0. or (target==-1. and difference<0.) else "solid"
	region.signed_w = signf(difference)*float(available)/(dt*1.e6)
	region.flux_w_m2 = minf(k*absf(difference),8.e9/dt)
	var peer := {"world":other.world_id,"generation":w.flow.ledger.current_world_generation(other.world_id),
		"before":thermal.sensible_micro_J,"cooling":difference<0.,"limit":available,"equilibrium":target}
	_offers[id] = {"region":region,"power":1.,"dt":dt,"limit":w.active_mg(),"issued":w.issued,"claim":{},"peer":peer}


func _mark(serial: int, token: int) -> void:
	if not tags.has(serial): tags[serial] = []
	var members: Array = tags[serial]
	# The order in which overlapping regions met cannot alter coalescence.
	var at := members.bsearch(token)
	if at==members.size() or members[at]!=token: members.insert(at,token)

func may_merge(i: int, j: int) -> bool:
	return not frozen.get(i,0) and not frozen.get(j,0) and tags.get(i,[]) == tags.get(j,[])

func merge(a: int, b: int, from_mg: int, to_mg: int) -> void:
	energy[b] = int(energy.get(a,from_mg*_warm)) + int(energy.get(b,to_mg*_warm))
	energy.erase(a)
	tags.erase(a)

## Coalescence can consume only part of a dispersed packet. Keep the
## remainder's enthalpy and membership on the donor until the final debit.
func absorb(a: int, b: int, part: int, total: int, prior: int) -> void:
	var e: int = energy.get(a,total*_warm)
	var moved := roundi(float(e)*part/total) if part<total else e
	energy[b] = int(energy.get(b,prior*_warm))+moved
	if not prior and tags.has(a): tags[b] = tags[a].duplicate()
	if part<total: energy[a] = e-moved
	else:
		energy.erase(a)
		tags.erase(a)


func split(a: int, b: int, part: int, total: int) -> void:
	if tags.has(a): tags[b] = tags[a].duplicate()
	if energy.has(a):
		var moved := roundi(float(energy[a])*part/total)
		energy[a] -= moved
		energy[b] = moved

func leave(a: int, part: int, total: int) -> void:
	if energy.has(a):
		var out := roundi(float(energy[a])*part/total)
		exported_uj += out - part*_warm
		if part == total: energy.erase(a)
		else: energy[a] -= out
	if part == total: tags.erase(a)

func _sweep(w) -> void:
	var live := {}
	for k in w.serials: live[k] = true
	if not air.condensate.is_empty():
		var drops := {}
		for k in w.dispersed.serials:
			if air.condensate.has(k): drops[k] = air.condensate[k]
		air.condensate = drops
	for k in w.dispersed.serials: live[k] = true
	for k in tags.keys():
		if not live.has(k): tags.erase(k)
	for id in _owners.keys():
		if _owners[id].get_ref(): continue
		_owners.erase(id)
		for k in tags.keys():
			tags[k].erase(id)
			if tags[k].is_empty(): tags.erase(k)
		for q in air.pockets: q.keys.erase(id)

func _ice(e: int, mass: int) -> int:
	@warning_ignore("integer_division")
	return clampi(-e / law.fusion_j_kg, 0, mass)

## The missing neighbours measure exposed area. As the outer material
## solidifies, heat can leave through that adjacent solid. No centre, target
## radius or expected final outline is assumed.
func _surface(w, removing: bool) -> void:
	var n: int = w.position.size()
	_exposure.resize(n)
	_exposure.fill(0.)
	var align := PackedVector3Array()
	align.resize(n)
	var spacing: float = w.spacing
	for pair: int in w._neighbours:
		var i := pair >> 32
		var j := pair & 0xffffffff
		var d: Vector3 = (w.position[i] - w.position[j])/spacing
		var influence := maxf(0., 1. - d.length_squared()/3.61)
		influence *= influence
		var a: float = w.weights[i]
		var b: float = w.weights[j]
		if removing:
			a *= 1. - float(frozen.get(w.serials[i],0))/w.sample_mg[i]
			b *= 1. - float(frozen.get(w.serials[j],0))/w.sample_mg[j]
		_exposure[i] += influence*b
		_exposure[j] += influence*a
		align[i] += d*(influence*b)
		align[j] -= d*(influence*a)
	for i in n:
		var gap := 1.-smoothstep(.8, 3.3, _exposure[i])
		var normal := align[i].length() / maxf(.35,_exposure[i])
		_exposure[i] = .018 + gap*gap + 1.4*smoothstep(.18,.74,normal)

func _exchange(w, id: String, offer_data: Dictionary, dt: float) -> bool:
	var region: Region = offer_data.region
	var removing := region.signed_w < 0.
	var account: String = _sink if removing else _supply
	var available: int = w.flow.ledger.account(account).available_micro
	var watts: float = absf(region.signed_w) * offer_data.power
	var budget := mini(available, floori(watts * minf(dt, offer_data.dt)*1.e6))
	if budget <= 0 or not w.Selection.within(w,offer_data.limit,offer_data.claim): return true
	_surface(w,removing)
	var rows := []
	var total := 0.
	for i in w.position.size():
		var s: int = w.serials[i]
		if region.attached:
			if region.token not in tags.get(s,[]) or not region.in_reach(w.position[i]): continue
		elif not region.covers(w.position[i]): continue
		var mg: int = w.sample_mg[i]
		var bound: int = frozen.get(s,0)
		if (region.phase == "solid" and not bound) or (region.phase == "liquid" and bound == mg): continue
		var e: int = energy.get(s,mg*_warm)
		var room := (e+mg*law.fusion_j_kg) if removing else (mg*_gas-e)
		# A solid-only heater stops at liquid equilibrium. A liquid-only
		# heater cannot spend its work melting the bonded share.
		if not removing and region.phase == "solid": room = mini(room,-e)
		if not removing and region.phase == "liquid" and bound: continue
		if room <= 0: continue
		var area := pow(float(mg)/w.nominal_mg, 2./3.)*_exposure[i]
		rows.append({"index":i,"mg":mg,"s":s,"e":e,"area":area,"room":room})
		total += area
	if removing and region.phase.is_empty():
		for q in air.pockets:
			if region.attached:
				if region.token not in q.keys or not region.in_reach(q.position): continue
			elif not region.covers(q.position): continue
			var room := q.mg*air.heat_per_mg-q.removed
			if room < 1: continue
			var area := pow(q.radius/w.spacing,2.)
			rows.append({"pocket":q,"area":area,"room":room})
			total += area
	if total <= 0.: return true
	var cost := 0
	var boiled := 0
	var after := solid_mg
	var plans := []
	for entry: Dictionary in rows:
		var work := mini(budget-cost, mini(entry.room,roundi(budget * entry.area/total)))
		if work < 1: continue
		if entry.has("pocket"):
			plans.append({"pocket":entry.pocket,"work":work})
			cost += work
			continue
		var next: int = entry.e + (-work if removing else work)
		var mass: int = entry.mg
		var boil := 0
		if next > mass*_hot:
			@warning_ignore("integer_division")
			boil = (next - mass*_hot) / law.vaporization_j_kg
		if work == 0: continue
		next -= boil*_gas
		var ice := _ice(next,mass-boil)
		after += ice - int(frozen.get(entry.s,0))
		boiled += boil
		cost += work
		plans.append({"i":entry.index,"s":entry.s,"e":next,"ice":ice,"boil":boil})
	if not cost: return true
	var transaction := "%s/%s/%d/%d" % [id,w.world_id,w.generation,w.revision]
	if not Phase.commit_mobile(w.flow,w.world_id,w.lot,solid_mg,after,air.holder,boiled,account,transaction,cost):
		return false
	var remove := PackedInt32Array()
	for row: Dictionary in plans:
		if row.has("pocket"):
			row.pocket.removed += row.work
			continue
		var i: int = row.i
		var s: int = row.s
		var was: int = frozen.get(s,0)
		energy[s] = row.e
		if row.ice > 0:
			frozen[s] = row.ice
			w.through[i] = 0
			w.intervals[i] = 0.
			if row.ice < was: _release_melt(w,i,s,row.ice,region.pose.origin)
		else: _thaw(w,s)
		if row.boil > 0:
			air.feed(w.position[i],w.velocity[i],row.boil,tags.get(s,[]),w.spacing)
			w.mass_mg -= row.boil
			w.sample_mg[i] -= row.boil
			w.carried_mg[i] -= row.boil
			if w.sample_mg[i] == 0:
				remove.append(i)
				energy.erase(s)
				tags.erase(s)
			else: w.set_mass_ratio(i,float(w.sample_mg[i])/w.nominal_mg)
	if not remove.is_empty():
		for k in range(remove.size()-1,-1,-1):
			w.sample_mg.remove_at(remove[k])
			w.carried_mg.remove_at(remove[k])
		w._remove_samples(remove,false)
	if boiled: w._connect(false)
	if removing: extracted_uj += cost
	else: supplied_uj += cost
	var delta := after - solid_mg
	solid_mg = after
	w.flow.publish(id,w.world_id,"exchange_heat","thermal",{"position":region.pose.origin},
		{"lot":w.lot,"account":account,"selection":"material" if region.attached else "region"},
		{"signed_micro_J":-cost if removing else cost,"ice_delta_mg":delta,"evaporated_mg":boiled}, account)
	return true

## The same parcel can freeze again later in this very heat pass.
## Its serial identifies the material, not a surviving solid interface.
func _thaw(w, serial: int) -> void:
	if not frozen.erase(serial): return
	w.sections.erase(serial)
	if w.structure: w.structure.thaw(serial)


## Resolve a mobile share as soon as enough of a section has melted.
## Opposing portions preserve the centre and linear momentum. Their heat
## and material tags follow the actual split. Under pressure on the sample
## budget a mixed cell retains both shares; it never discards them.
func _release_melt(w, i: int, s: int, bonded: int, site: Vector3) -> void:
	var before: int = w.sample_mg[i]
	var amount := before-bonded
	if w.position.size()+2 > w.MAX_SAMPLES or amount < maxi(2,ceili(.25*w.nominal_mg)): return
	var center: Vector3 = w.position[i]
	var velocity: Vector3 = w.velocity[i]
	var normal := (site-center).normalized()
	var r := .62035*pow(bonded/(1.e6*law.solid_density),1./3.)
	var section: Dictionary = w.sections.get(s,{})
	var ratio := float(bonded)/before
	if not section.is_empty():
		var frame: Basis = w.structure.orientation(s) * section.frame
		var radial := normal.slide(frame.y)
		normal = radial.normalized() if radial.length_squared()>.04 else frame.z
		var local := (frame.transposed()*normal).abs()
		r = .5*sqrt(ratio)*(section.width*local.x+section.depth*local.z)
	elif normal.is_zero_approx():
		normal = Vector3.RIGHT
	var offset := normal * (r + .51*pow(.5*amount/(1.e6*w.material.density_kg_m3),1./3.))
	if center.y-absf(offset.y)<w.bed_y:
		if normal.slide(Vector3.UP).length_squared()<.01: return
		offset = normal.slide(Vector3.UP).normalized()*offset.length()
	if w._crosses_solid(center-offset,center+offset): return
	# The bonded cross-section shrinks; the length already reached is fixed.
	if not section.is_empty():
		section.width *= sqrt(ratio)
		section.depth *= sqrt(ratio)
		section.linear *= ratio
		section.capacity = bonded
		section.spent = true
	w.sample_mg[i] = bonded
	w.carried_mg[i] -= amount
	w.set_mass_ratio(i,float(bonded)/w.nominal_mg)
	var heat: int = energy[s]+bonded*law.fusion_j_kg
	energy[s] -= heat
	var first := floori(.5*amount)
	for side in 2:
		var part := first if side==0 else amount-first
		var share: float = float(part)/w.nominal_mg
		var p := center+offset*(1. if side==0 else -float(first)/part)
		w.add_sample(p,velocity,s,share)
		w.sample_mg.append(part)
		w.carried_mg.append(part)
		energy[w.issued] = heat if side==0 else 0
		if tags.has(s): tags[w.issued] = tags[s].duplicate()


## Pair heat flow inside the lot. A mixed cell stays at the melting
## temperature. The sensible part of a warm neighbour can melt its edge.
func _conduct(w,dt: float) -> void:
	if energy.is_empty() or law.contact_rate_s <= 0.: return
	var changed := false
	var dt_rate := minf(.08, dt * law.contact_rate_s)
	for pair: int in w._neighbours:
		var i := pair >> 32
		var j := pair & 0xffffffff
		if w.position[i].distance_squared_to(w.position[j]) > 1.82*w.spacing*w.spacing: continue
		var a: int = w.serials[i]
		var b: int = w.serials[j]
		var m: int = w.sample_mg[i]
		var n: int = w.sample_mg[j]
		var e: int = energy.get(a,m*_warm)
		var f: int = energy.get(b,n*_warm)
		var diff := clampf(float(f)/n,0.,_hot) - clampf(float(e)/m,0.,_hot)
		var u := roundi(diff * minf(m,n) * dt_rate)
		if not u: continue
		energy[a] = e+u
		energy[b] = f-u
		changed = true
	if not changed or not solid_mg: return
	var before := solid_mg
	solid_mg = 0
	for i in w.position.size():
		var key: int = w.serials[i]
		var part := _ice(energy.get(key,0),w.sample_mg[i])
		solid_mg += part
		if part: frozen[key] = part
		else: _thaw(w,key)
	commit_contact(w,before,solid_mg)

func commit_contact(w,before: int,after: int) -> void:
	solid_mg = after
	if solid_mg != before:
		var record = w.flow.ledger.world(w.world_id)
		if solid_mg: w.flow.solids(record)[w.lot] = solid_mg
		else: w.flow.solids(record).erase(w.lot)
		w.flow.refresh_profile(record)
		w.flow.publish(w.world_id,w.world_id,"thermal_contact","thermal",{},{"lot":w.lot},
			{"ice_delta_mg":solid_mg-before,"signed_micro_J":0})

## Condensation pays only to inlet temperature. A later volume grant
## cools through the remaining sensible interval and the heat of fusion.
func freeze_suspension(w,id: String,region: Region,allowance: int) -> int:
	if not air.snow or air.condensate.is_empty() or allowance<=0: return 0
	var drift = air.snow
	if drift.book!=w.flow.ledger or drift.lot!=w.lot: return -1
	var cloud = w.dispersed
	var selected := PackedInt32Array()
	var total := 0
	for i in range(cloud.serials.size()-1,-1,-1):
		var key: int = cloud.serials[i]
		if not air.condensate.has(key): continue
		if region.attached:
			if region.token not in tags.get(key,[]) or not region.in_reach(cloud.position[i]): continue
		elif not region.covers(cloud.position[i]): continue
		selected.append(i)
		total += cloud.masses[i]
	var unit := _warm+law.fusion_j_kg
	@warning_ignore("integer_division")
	var amount := mini(total,allowance/unit)
	if not amount: return 0
	var cost := unit*amount
	var book = w.flow.ledger
	if not book.can_split_lot(w.world_id,drift.air,w.lot,amount): return -1
	var tx := "%s/%d/suspension/%d/%s" % [w.world_id,w.generation,w.revision,id]
	if not book.account(_sink).spend(tx,"thermal_J",cost): return -1
	var left := amount
	for i in selected:
		var k: int = cloud.serials[i]
		var n: int = cloud.masses[i]
		var take := mini(n,roundi(float(n)*left/total))
		total -= n
		if not take: continue
		if not drift.receive(w.world_id,take,cloud.position[i],cloud.velocity[i],maxf(cloud.radii[i],air.condensate[k]),tags.get(k,[])): return -1
		cloud.remove(i,take)
		if take==n:
			tags.erase(k)
			air.condensate.erase(k)
		left -= take
	extracted_uj += cost
	exported_uj -= cost
	w.flow.publish(id,drift.air,"exchange_heat","thermal",{"position":region.pose.origin},
		{"lot":w.lot,"via":region.via},{"signed_micro_J":-cost,"ice_delta_mg":amount,"evaporated_mg":0},_sink)
	return cost


## A volume cooling contact can condense the fraction inside it. The
## remainder of the grant stays available for material at that location.
func cool_cloud(w, id: String, region: Region, allowance: int) -> int:
	var available := 0
	var touched := []
	for q in air.pockets:
		if region.attached:
			if region.token not in q.keys or not region.in_reach(q.position): continue
		elif not region.covers(q.position): continue
		var room: int = q.mg*air.heat_per_mg-q.removed
		if room<=0: continue
		available += room
		touched.append([q,room])
	var cost := mini(available,allowance)
	if cost<=0: return 0
	var tx := "%s/%d/condense/%d/%s" % [w.world_id,w.generation,w.revision,id]
	if not w.flow.ledger.account(_sink).spend(tx,"thermal_J",cost): return -1
	var left := cost
	for row in touched:
		var share := clampi(roundi(float(row[1])/available*left),0,mini(left,row[1]))
		row[0].removed += share
		left -= share
		available -= row[1]
	extracted_uj += cost
	w.flow.publish(id,air.holder,"exchange_heat","thermal",{"position":region.pose.origin},
		{"lot":w.lot,"via":region.via},{"signed_micro_J":-cost,"ice_delta_mg":0,"evaporated_mg":0},_sink)
	return cost


func advance(w,dt: float) -> bool:
	vents.clear()
	vent_velocity.clear()
	_sweep(w)
	var requests := _offers
	_offers = {}
	if w.quadrature:
		if not w.quadrature.exchange(w,requests,dt): return false
		return _condense(w,dt)
	# Contact geometry is needed at the start of the step. Finalizing an
	# inlet history here would compare a newborn slice with the previous
	# endpoint before the new slice has travelled its first interval.
	if w._neighbours.is_empty() or w._inlet_revision == w.revision: w._connect(false)
	_conduct(w,dt)
	var keys := requests.keys()
	keys.sort()
	for id: String in keys:
		if not _exchange(w,id,requests[id],dt): return false
	return _condense(w,dt)


func _condense(w,dt: float) -> bool:
	if air.mg:
		var account = w.flow.ledger.account(_ambient)
		var cost := mini(account.available_micro,air.ambient_cost(dt))
		var key := "%s/%d/ambient/%d" % [w.world_id,w.generation,w.revision]
		if cost and not account.spend(key,"thermal_J",cost): return false
		ambient_uj += cost
		var before := air.returned_mg
		if not air.advance(w,dt,cost,tags): return false
		if cost or before != air.returned_mg:
			w.flow.publish(air.holder,w.world_id,"condensation","thermal",{},{"lot":w.lot},
				{"returned_mg":air.returned_mg-before,"ambient_micro_J":cost},_ambient)
	return true

## Relative to incoming water. The result must match external sources less
## sinks, even when a hot parcel leaves for a pool or a film.
func enthalpy_uj(w) -> int:
	var total := exported_uj
	for i in w.position.size():
		var baseline: int = _warm*w.sample_mg[i]
		total += int(energy.get(w.serials[i],baseline)) - baseline
	for q in air.pockets: total += air.heat_per_mg*q.mg - q.removed
	return total

func temperatures(s: Dictionary) -> PackedFloat32Array:
	var kelvin := PackedFloat32Array()
	for i in s.serials.size():
		var mg: int = s.masses_mg[i]
		var sensible := clampf(float(energy.get(s.serials[i],mg*_warm))/mg,0.,_hot)
		kelvin.append(law.melting_k+sensible/law.specific_j_kg_k)
	return kelvin


func filter_liquid(s: Dictionary) -> void:
	# Reindex only the projection. The solver and selectors retain their
	# serials, including the portion no longer visible to the liquid skin.
	var slots := PackedInt32Array()
	slots.resize(s.serials.size())
	var count := 0
	for i in slots.size():
		var liquid: int = s.masses_mg[i] - int(frozen.get(s.serials[i],0))
		slots[i] = count if liquid > 0 else -1
		if liquid <= 0:
			s.bound_serials.append(s.serials[i])
			continue
		for key in ["serials","parent_serials","support_y","intervals_s","predecessors","position","velocity","contact"]:
			if count != i: s[key][count] = s[key][i]
		s.masses_mg[count] = liquid
		if not count or s.predecessors[count] != s.serials[count-1] or s.intervals_s[count-1] <= 0.:
			s.predecessors[count] = 0
		count += 1
	for key in ["serials","parent_serials","support_y","intervals_s","predecessors","position","velocity","contact","masses_mg"]:
		s[key].resize(count)
	var links := PackedInt64Array()
	for k in range(0,s.links.size(),2):
		var a := slots[s.links[k]]
		var b := slots[s.links[k+1]]
		if a >= 0 and b >= 0:
			links.append(a)
			links.append(b)
	s.links = links
	s.mass_mg -= solid_mg
	s.vacant = count == 0

func publish(w, bus: Object) -> bool:
	var solid: Dictionary = w.structure.snapshot(w,frozen,law.solid_density) if w.structure else {}
	var bounds := AABB()
	if not w.position.is_empty():
		bounds = AABB(w.position[0],Vector3.ZERO)
		for p in w.position: bounds = bounds.expand(p)
	var packet := {"world_id":w.world_id,"world_generation":w.generation,
		"phenomenon_id":w.world_id,"bed":bounds.position,"footprint":bounds.size,"dt_s":w.step_s,
		"ice_mass_mg":solid_mg,"fraction":float(solid_mg)/maxi(1,w.active_mg()),
		"moving_phase":{"melting_k":law.melting_k,"substance":w.substance,"revision":w.revision,"lot":w.lot,"solid":solid,"aerosol":air.snapshot(),
			"solid_mg":solid_mg,"liquid_mg":w.mass_mg-solid_mg,"bed_y":w.bed_y}}
	if w.quadrature:
		var resolved: Dictionary = w.quadrature.snapshot(w)
		if resolved.is_empty(): return false
		packet.moving_phase.resolved = resolved
		if not vents.is_empty():
			packet.moving_phase.vents = vents
			packet.moving_phase.vent_velocity = vent_velocity
		packet.bed = resolved.lower
		packet.footprint = resolved.upper-resolved.lower
	return bus.publish(&"phase_fraction",packet)
