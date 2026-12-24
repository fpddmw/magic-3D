extends RefCounted
## One buffer per material owner (solid stock or phase-capable parcels).
## Shared contact never transfers ownership. Rows summarize all material
## points on one transfer serial. Never integrate those totals a second time.
const NATIVE := "res://world_law/capabilities/quadrature/subcells.gdextension"
const HEADER := 88
const ROW := 80
const WORK := 96
const MAGIC := 0x49493415
const PROCESS = preload("res://data/magic_v0_5/flow/process_contract.json")
const PhaseChange = preload("res://world_law/capabilities/phase_change.gd")
const Field = preload("res://world_law/capabilities/fluid_influence.gd")
var pitch := 0.
var footprint := Rect2()
var _owner: RefCounted
var _peers := []
var air_volume: Node3D
var air_contact := {}
var _coordinator: WeakRef


func coordinator():
	return _coordinator.get_ref() if _coordinator else null


# Stable, physical traversal for shared reductions and iterative constraints.
# Freeze the initial occupied box so moving through a neighbour cannot flip
# the order. The ledger key only breaks a tie between coincident grids.
var _initial_box := AABB()
var _placed := false


static func _before(a,b) -> bool:
	var x = a.quadrature
	var y = b.quadrature
	if x.pitch!=y.pitch: return x.pitch<y.pitch
	if x._initial_box.position!=y._initial_box.position: return x._initial_box.position<y._initial_box.position
	if x._initial_box.size!=y._initial_box.size: return x._initial_box.size<y._initial_box.size
	return a.world_id<b.world_id


func _ordered(primary) -> Array:
	var members := [primary]+_peers
	members.sort_custom(_before)
	return members


func air_owners(primary) -> Array:
	var owners := []
	for member in _ordered(primary): owners.append(member.quadrature._owner)
	return owners

var _totals := PackedByteArray()
var _edition := 0
## Full snapshots are explicit. Queries and normal steps read the same
## native owner without unpacking all material cells into engine arrays.
var state: PackedByteArray:
	get:
		if not _owner or _totals.is_empty(): return PackedByteArray()
		return _request(PackedFloat64Array([21.]).to_byte_array())
var _births := PackedFloat64Array()
var _count := 0
var _dt := 1./60.
var _elapsed := 0.
var _queued_points := 0
var _unit_mg := 0.
var _captured := {}
var _wall_bits := {}
var lower := Vector3.ZERO
var upper := Vector3.ZERO
var islands := 0
var points := 0
var front_rows := {} # a continuing, finite supply can span many local regions
var _boundary_revision := -1
var _boundary := PackedByteArray()
var _corners := PackedByteArray()
var _exposed_faces := PackedByteArray()
var _survey := PackedByteArray()
var _survey_revision := -1
var _sample := {}
var formation_fields: Array[Dictionary] = []
var _loads := {}


## Never broadcast a drive to the rest of a contact group. A missed
## physics interval expires even when this lot is temporarily inactive.
func queue_load(load_step) -> void:
	_loads[load_step.token] = load_step


## Contact samples of the committed interval only. Reducing the readout
## does not reduce the number of physical constraints or impulse budget.
func tractions(w, count: int) -> PackedByteArray:
	var cmd := _params(w,32)
	cmd.append(count)
	return _evaluate(cmd)


func _inputs(w, fields: Array) -> Array:
	if _loads.is_empty(): return fields
	var batch: Array = []
	batch.append_array(fields)
	var keys := _loads.keys()
	keys.sort()
	for key in keys:
		var load_step = _loads[key]
		if load_step.valid_for(w,_dt): batch.append(load_step)
	_loads.clear()
	return batch


func configure(w, accuracy: int, refining := false) -> bool:
	if (w.issued and not refining) or not w.parcel_mg or accuracy < 256 or accuracy > 12288: return false
	if not _bind(): return false
	var capacity: int = w.flow.cell(w.flow.ledger.world(w.world_id)).capacity_mg
	pitch = pow(capacity/(1.e6*w.material.density_kg_m3*accuracy),1./3.)
	_unit_mg = float(capacity)/accuracy
	return pitch >= .0001 and pitch <= 1.


func initialize(w) -> bool:
	if not footprint.has_area(): return true
	if not _totals.is_empty() or _count or not w.serials.size(): return false
	var cmd := _params(w,6)
	cmd.append_array(PackedFloat64Array([footprint.position.x,footprint.position.y,
		footprint.size.x,footprint.size.y,w.serials.size()]))
	for i in w.serials.size():
		cmd.append(w.serials[i])
		cmd.append(w.sample_mg[i])
	var next := _evaluate(cmd)
	if not _valid(w,next): return false
	if not _accept(next): return false
	return _summarize(w)


## Occupancy is admitted once, independently of transfer and freezing.
## The engine binding may supply a known mass or ask for volume*density.
func prepare_stock(w, frame: Transform3D, triangles: PackedVector3Array, temperature_k: float,
		known_mg: int, velocity: Vector3, spin: Vector3) -> PackedByteArray:
	if not _totals.is_empty() or triangles.is_empty() or triangles.size()%3 or not _bind():
		return PackedByteArray()
	if not w.phase: pitch = w.solid_law().structure_m
	var cmd := _params(w,24)
	var serial: int = w.serials[0] if w.serials.size() else w.issued+1
	cmd.append_array(PackedFloat64Array([serial,known_mg,temperature_k,w.solid_law().structure_m]))
	_put(cmd,frame.origin)
	_basis(cmd,frame.basis)
	_put(cmd,velocity)
	_put(cmd,spin)
	cmd.append(triangles.size()/3.)
	for v in triangles: _put(cmd,v)
	var proposal := _evaluate(cmd)
	if proposal.size()<HEADER+ROW or proposal.decode_u32(0)!=MAGIC or proposal.decode_u32(8)!=1 \
			or proposal.decode_s64(16)<=0 or proposal.decode_s64(16)!=proposal.decode_s64(24) \
			or (known_mg and proposal.decode_s64(16)!=known_mg): return PackedByteArray()
	return proposal


## Adopt an already acquired mass as an initial, measured solid. Only
## the owner of the ledger may issue it or split the upstream lot. No
## freezing, fresh intake or heat is inferred from the visible geometry.
func open_solid(w, proposal: PackedByteArray) -> bool:
	if not w.phase or w.issued or w.mass_mg or not _totals.is_empty() or proposal.size()<HEADER+ROW:
		return false
	var mg := proposal.decode_s64(16)
	var holder = w.flow.ledger.world(w.world_id)
	if mg<1 or mg!=proposal.decode_s64(24) or proposal.decode_s64(HEADER)!=1 \
			or mg!=w.flow.mobile_mg(holder,w.lot) or mg>w.flow.cell(holder).capacity_mg: return false
	if not _accept(proposal): return false
	w.add_sample(_point(proposal,HEADER+56),_point(proposal,HEADER+68),0,float(mg)/w.nominal_mg)
	w.sample_mg.append(mg)
	w.carried_mg.append(mg)
	w.mass_mg = mg
	w.phase.solid_mg = mg
	w.phase.inlet_uj += enthalpy_uj()-w.phase._warm*mg
	front_rows[w.issued] = true
	w.flow.solids(holder)[w.lot] = mg
	w.flow.refresh_profile(holder)
	w.revision += 1
	return _summarize(w) and w.current()


func has_space(slices: Array) -> bool:
	var total := points+_queued_points
	for part: Dictionary in slices:
		total += int(part.get("points",maxi(1,ceili(part.mg/_unit_mg))))
	return total<=32768


static func _put(out: PackedFloat64Array, v: Vector3) -> void:
	out.append(v.x)
	out.append(v.y)
	out.append(v.z)


static func _basis(out: PackedFloat64Array, axes: Basis) -> void:
	_put(out,axes.x)
	_put(out,axes.y)
	_put(out,axes.z)


static func _point(data: PackedByteArray, offset: int) -> Vector3:
	return Vector3(data.decode_float(offset),data.decode_float(offset+4),data.decode_float(offset+8))


static func _shape(cmd: PackedFloat64Array, kind: int, half: Vector3, path: PackedVector3Array, round_m := 0.) -> void:
	# One path query for mechanical, thermal and material operations.
	# The additional wire tag only announces the optional radius.
	cmd.append(Field.PATH+1 if kind==Field.PATH and round_m>0. else kind)
	_put(cmd,half)
	if kind==Field.PATH:
		cmd.append(path.size())
		for p in path: _put(cmd,p)
		if round_m>0.: cmd.append(round_m)


static func _region(cmd: PackedFloat64Array, pose: Transform3D, geo: Dictionary) -> void:
	_put(cmd,pose.origin)
	_basis(cmd,pose.basis)
	var kind := ["sphere","box","plane","cylinder","path"].find(geo.shape)
	var half: Vector3
	var path := PackedVector3Array()
	if geo.has("half_m"):
		half = Vector3(geo.half_m[0],geo.half_m[1],geo.half_m[2])
	else:
		half = Vector3.ONE*geo.radius_m
		if kind==Field.CYLINDER: half.y = geo.half_length_m
		if kind==Field.PATH:
			for p in geo.points_m: path.append(Vector3(p[0],p[1],p[2]))
	_shape(cmd,kind,half,path,geo.get("round_m",0.))


static func _bias(cmd: PackedFloat64Array, fields: Array, law) -> void:
	cmd.append(fields.size())
	for f: Dictionary in fields:
		_region(cmd,f.pose,f.geometry)
		_put(cmd,f.direction)
		cmd.append(f.strength*law.directional_response)
		cmd.append(["fixed","radial_in","radial_out","tangent","normal"].find(f.get("alignment","fixed")))


## Keep only a local chart and a persistent cell id in the active runner.
## A lost reference cannot acquire another host until the next invocation.
func follow(w, frame: Transform3D, ref: Dictionary, cursor: Dictionary) -> Dictionary:
	if cursor.get("lost",false): return {}
	if _totals.is_empty():
		cursor.lost = cursor.has("uid")
		return {}
	var cmd := _params(w,10)
	cmd.append(["material","surface","leading","occupied"].find(ref.track))
	_put(cmd,frame.origin)
	_basis(cmd,frame.basis)
	cmd.append(ref.seek_m)
	cmd.append(cursor.get("uid",0))
	if cursor.has("local"):
		_put(cmd,cursor.local.origin)
		_basis(cmd,cursor.local.basis)
	var reply := _evaluate(cmd)
	if reply.size()!=100:
		cursor.lost = cursor.has("uid")
		return {}
	var point := _point(reply,4)
	var axes := Basis(_point(reply,16),_point(reply,28),_point(reply,40))
	cursor.uid = reply.decode_u32(0)
	cursor.local = Transform3D(Basis(_point(reply,64),_point(reply,76),_point(reply,88)),_point(reply,52))
	return {"position":point,"frame":axes.orthonormalized()}


func _params(w, operation: int) -> PackedFloat64Array:
	var law = w.solid_law()
	if not w.phase:
		return PackedFloat64Array([operation,_dt,pitch,w.bed_y,w.gravity.x,w.gravity.y,w.gravity.z,
			0.,law.solid_density,law.solid_specific_j_kg_k,law.diffusivity_m2_s,w.restitution])
	var profile = w.material
	return PackedFloat64Array([operation,_dt,pitch,w.bed_y,w.gravity.x,w.gravity.y,w.gravity.z,
		profile.density_kg_m3,law.solid_density,law.sensible(law.inlet_k),law.fusion_j_kg,
		profile.pressure_speed_m_s,profile.cohesion_m_s2,profile.shear_rate,profile.compression_rate,
		profile.bed_drag,profile.restitution,law.contact_rate_s,law.film_tension_n_m,law.film_drag_s,
		law.specific_j_kg_k,law.solid_specific_j_kg_k,law.melting_k,law.boiling_k,law.diffusivity_m2_s])


func _evaluate(cmd: PackedFloat64Array) -> PackedByteArray:
	return _request(cmd.to_byte_array())


func _bind() -> bool:
	if not ClassDB.class_exists(&"MaterialQuadrature"):
		if GDExtensionManager.load_extension(NATIVE) != GDExtensionManager.LOAD_STATUS_OK:
			return false
	if not _owner: _owner = ClassDB.instantiate(&"MaterialQuadrature") as RefCounted
	return _owner != null and _owner.has_method(&"transact")


func _request(command: PackedByteArray, payload := PackedByteArray()) -> PackedByteArray:
	return _owner.call(&"transact",payload,command)


func enthalpy_uj() -> int:
	return _totals.decode_s64(32) if not _totals.is_empty() else 0


func _pending(packet: PackedByteArray) -> bool:
	return packet.size()>=HEADER+40 and _request(PackedFloat64Array([29.]).to_byte_array(),packet).size()==1


func _accept(packet: PackedByteArray) -> bool:
	# Check all published sums and the single-use native ticket together.
	if packet.size()<HEADER+40 or _request(PackedFloat64Array([22.]).to_byte_array(),packet).size()!=1: return false
	_totals = packet
	_edition += 1
	return true


## Re-create the native owner from a checkpoint of this same commit.
## Never use byte restoration to rewind a debit, a lease or a world lot.
func recover(w, snapshot: PackedByteArray) -> bool:
	if _totals.is_empty() or _count or not w.current() or not _valid(w,snapshot): return false
	if snapshot.decode_s64(24)!=w.solid_mass() or snapshot.decode_s64(32)!=enthalpy_uj(): return false
	if snapshot!=state: return false
	var before := _owner
	_owner = null
	if _bind():
		var restored := _request(_params(w,23).to_byte_array(),snapshot)
		if _accept(restored): return _summarize(w)
	_owner = before
	return false


func sync_sensible(w, total_uj: int) -> bool:
	if w.phase or not w.current() or total_uj<0 or total_uj>=9000000000000000: return false
	var cmd := _params(w,28)
	cmd.append(total_uj)
	var offer := _evaluate(cmd)
	return _valid(w,offer) and offer.decode_s64(24)==w.mass_mg and offer.decode_s64(32)==total_uj \
		and _accept(offer) and _summarize(w)


static func _aperture(cmd: PackedFloat64Array, aperture: Dictionary) -> void:
	if aperture.is_empty():
		cmd.append(0)
		return
	cmd.append(1 if aperture.shape=="ellipse" else 2)
	cmd.append(["uniform","center","rim"].find(aperture.weight))
	cmd.append(aperture.size_m[0])
	cmd.append(aperture.size_m[1])


## Spatial query for positions outside the resolved material samples.
## The caller has already bound the corresponding native domain.
static func region_mask(pose: Transform3D, geometry: Dictionary, points: PackedVector3Array) -> PackedByteArray:
	var cmd := PackedFloat64Array([19])
	_region(cmd,pose,geometry)
	for point in points: _put(cmd,point)
	return ClassDB.class_call_static(&"MaterialQuadrature",&"evaluate",PackedByteArray(),cmd.to_byte_array())


## Query the same native region used by heat, motion and solid deposition.
## Quoting a liquid opening needs no copy of the current material state.
static func fits_opening(op: Dictionary, target: Dictionary, at: Vector3, socket: Basis) -> bool:
	var cmd := PackedFloat64Array([11])
	_region(cmd,Transform3D(target.get("frame",Basis.IDENTITY),target.position),op.subject.spatial.geometry)
	_put(cmd,at)
	_basis(cmd,socket)
	_aperture(cmd,op.aperture)
	var result: PackedByteArray = ClassDB.class_call_static(&"MaterialQuadrature",&"evaluate",PackedByteArray(),cmd.to_byte_array())
	return result.size()==1 and result[0]==1


func _slice(cmd: PackedFloat64Array, serial: int, interval: Dictionary) -> void:
	var offered: Dictionary = interval.get("offered",interval)
	cmd.append(serial)
	cmd.append(interval.get("seed_serial",serial))
	cmd.append(interval.mg)
	cmd.append(offered.mg)
	_put(cmd,offered.centroid)
	_put(cmd,offered.velocity)
	cmd.append(interval.duration)
	_put(cmd,interval.get("width",Vector3.ZERO))
	cmd.append(interval.get("delay",0.))
	_put(cmd,interval.get("angular",Vector3.ZERO))
	cmd.append(_elapsed)
	cmd.append(interval.get("selection_mask",0))
	_aperture(cmd,interval.get("aperture",{}))
	if interval.has("aperture"): _basis(cmd,interval.socket)


## Read-only preflight on the same committed boundary. Keep incident
## coordinates for the native replay even when the aperture is only
## partly open. Only accepted mass and momentum go into the ledger.
func open_slices(w, slices: Array) -> int:
	var cmd := _params(w,20)
	cmd.append(slices.size())
	for i in slices.size():
		_slice(cmd,w.issued+i+1,slices[i])
	var shares := _evaluate(cmd)
	if shares.size()!=24*slices.size(): return -1
	var total := 0
	var kept := 0
	for i in slices.size():
		var mg := shares.decode_s64(i*24)
		if mg==0: continue
		var part: Dictionary = slices[i]
		if mg<0 or mg>part.mg: return -1
		part.seed_serial = w.issued+i+1
		part.points = shares.decode_u32(i*24+20)
		if mg<part.mg:
			var offset := _point(shares,i*24+8)
			var spin: Vector3 = part.get("angular",Vector3.ZERO)
			part.offered = {"mg":part.mg,"centroid":part.centroid,"velocity":part.velocity}
			part.at = part.get("at",part.centroid)+offset
			part.centroid += offset-spin.cross(offset)*part.get("delay",0.)
			part.velocity += spin.cross(offset)
			part.carried = part.get("carried",Vector3.ZERO)+spin.cross(offset)
			part.mg = mg
		slices[kept] = part
		kept += 1
		total += mg
	slices.resize(kept)
	return total


func admit(serial: int, interval: Dictionary) -> void:
	_slice(_births,serial,interval)
	_count += 1
	_queued_points += int(interval.get("points",maxi(1,ceili(interval.mg/_unit_mg))))


func _valid(w, data: PackedByteArray) -> bool:
	return data.size() >= HEADER and data.decode_u32(0)==MAGIC and data.decode_u32(8)==w.serials.size() \
		and data.decode_s64(16)==w.mass_mg


## A domain without collision proxies has no object axes or leased pose.
## Its solid and liquid centres still exist on the committed source rows.
func bulk_motion(w) -> Dictionary:
	if not _valid(w,_totals) or _totals.size()<HEADER+ROW*w.serials.size(): return {}
	var p := Vector3.ZERO
	var v := Vector3.ZERO
	var mg := 0
	for i in w.serials.size():
		var pos: int = HEADER+i*ROW
		if w.serials[i]!=_totals.decode_s64(pos): return {}
		var row := _totals.decode_s64(pos+8)
		var solid := _totals.decode_s64(pos+16)
		for k in 2:
			var share := solid if k else row-solid
			if share<=0: continue
			mg += share
			p += (_point(_totals,pos+32+24*k)-p)*(float(share)/mg)
			v += (_point(_totals,pos+44+24*k)-v)*(float(share)/mg)
	if mg!=w.mass_mg: return {}
	return {"p":p,"basis":Basis.IDENTITY,"v":v,"omega":Vector3.ZERO,"kg":mg*1.e-6,
		"gravity":w.gravity,"material":w,"oriented":false,"parts":{}}


## Read-only mechanical observations. Numbers describe the last solved
## step at material resolution, independent of the number of Jolt shapes.
func structure_observation() -> Dictionary:
	var offset := _totals.size()-32
	if offset<HEADER or _totals.decode_u32(0)!=MAGIC: return {}
	return {"cut_events":_totals.decode_u32(offset),"open_faces":_totals.decode_u32(offset+4),
		"history":_totals.decode_u32(offset+8),"active_regions":_totals.decode_u32(offset+12),
		"active_sections":_totals.decode_u32(offset+16),"strain_j":_totals.decode_float(offset+20),
		"fracture_j":_totals.decode_float(offset+24),"peak_flex_m":_totals.decode_float(offset+28)}


func _summarize(w) -> bool:
	if not _valid(w,_totals) or _totals.decode_s64(24)!=w.solid_mass(): return false
	lower = _point(_totals,48)
	upper = _point(_totals,60)
	islands = _totals.decode_u32(72)
	points = _totals.decode_u32(4)
	if points and not _placed:
		_initial_box = AABB(lower,upper-lower)
		_placed = true
	if not w.phase: return w.update_stock(_totals)
	for i in w.serials.size():
		var offset: int = HEADER+i*ROW
		var serial: int = w.serials[i]
		if serial!=_totals.decode_s64(offset) or w.sample_mg[i]!=_totals.decode_s64(offset+8): return false
		var bound := _totals.decode_s64(offset+16)
		if bound: w.phase.frozen[serial] = bound
		else: w.phase.frozen.erase(serial)
		w.phase.energy[serial] = _totals.decode_s64(offset+24)
		w.position[i] = _point(_totals,offset+32)
		w.velocity[i] = _point(_totals,offset+44)
		w.contact[i] = int(w.position[i].y <= w.bed_y+pitch*.52)
	return true


static func _phase(key: String) -> int:
	return 1 if key=="liquid" else (2 if key=="solid" else 0)


# Transaction sidecar from the same native stencil as melting. Verify the
# remaining source rows and all outgoing moments before the thermal debit.
func _boil_plan(w, packet: PackedByteArray, joint := false) -> Dictionary:
	if packet.size()<HEADER+44: return {}
	var count := packet.decode_u32(packet.size()-4)
	var cut := packet.size()-4-36*count
	if cut<HEADER+40 or count>w.phase.air.TRANSFER_LIMIT: return {}
	var next := packet.slice(0,cut)
	# Joint proposals are checked against the vector of motion tickets.
	# A gas-only addressed front uses its independent material ticket.
	if not joint and not _pending(next): return {}
	var outgoing := []
	var moved := 0
	for i in count:
		var pos := cut+i*36
		var mg := packet.decode_s64(pos+24)
		var p := _point(packet,pos)
		var v := _point(packet,pos+12)
		if mg<=0 or not p.is_finite() or not v.is_finite(): return {}
		var mask := packet.decode_u32(pos+32)
		var tags := []
		for token in _captured:
			if mask & int(_captured[token]): tags.append(token)
		tags.sort()
		outgoing.append([p,v,mg,tags])
		moved += mg
	if next.decode_s64(16)!=w.mass_mg-moved or (not joint and next.decode_s64(24)!=w.phase.solid_mg): return {}
	if HEADER+next.decode_u32(8)*ROW+40>next.size(): return {}
	var remaining := PackedInt64Array()
	var j := 0
	var check := 0
	for i in w.serials.size():
		var at := HEADER+j*ROW
		var keep: bool = j<next.decode_u32(8) and next.decode_s64(at)==w.serials[i]
		var left := next.decode_s64(at+8) if keep else 0
		if left<0 or left>w.sample_mg[i]: return {}
		remaining.append(left)
		check += w.sample_mg[i]-left
		if keep: j += 1
	if j!=next.decode_u32(8) or moved!=check: return {}
	return {"packet":next,"mg":moved,"remaining":remaining,"outgoing":outgoing}


func _release_rows(w, remaining: PackedInt64Array, moved: int) -> void:
	var retired := PackedInt32Array()
	for i in remaining.size():
		var taken: int = w.sample_mg[i]-remaining[i]
		if not taken: continue
		w.carried_mg[i] -= taken
		w.sample_mg[i] -= taken
		if remaining[i]:
			w.set_mass_ratio(i,float(remaining[i])/w.nominal_mg)
		else:
			retired.append(i)
			front_rows.erase(w.serials[i])
			w.phase.energy.erase(w.serials[i])
			w.phase.tags.erase(w.serials[i])
	for k in range(retired.size()-1,-1,-1):
		w.sample_mg.remove_at(retired[k])
		w.carried_mg.remove_at(retired[k])
	w._remove_samples(retired,false)
	w.mass_mg -= moved


func _transfer_vapour(w, vapor: Dictionary) -> void:
	_release_rows(w,vapor.remaining,vapor.mg)
	for part in vapor.outgoing:
		var source: Vector3 = part[0]
		w.phase.air.feed(source,part[1],part[2],part[3],pitch)
		w.phase.vents.append(Vector4(source.x,source.y,source.z,part[2]*1.e-6))
		w.phase.vent_velocity.append(part[1])


func exchange(w, requests: Dictionary, dt: float) -> bool:
	_dt = dt
	if _count:
		var birth := _params(w,0)
		birth.append(_count)
		birth.append_array(_births)
		var next := _evaluate(birth)
		if not _valid(w,next): return false
		if not _accept(next): return false
		_count = 0
		_queued_points = 0
		_births.clear()
	var phase = w.phase
	# A retired bit must stop separating otherwise compatible samples even
	# when no later selector ever reuses its slot. Outstanding paid requests
	# and downstream consumers still hold their owners through this commit.
	if not _retire_selections(w): return false
	var order := requests.keys()
	order.sort()
	for id: String in order:
		var o: Dictionary = requests[id]
		if not w.Selection.within(w,o.limit,o.claim): continue
		var region = o.region
		var cooling: bool = region.signed_w < 0.
		var peer: Dictionary = o.get("peer",{})
		var account: String = ""
		var amount: int
		if peer:
			amount = mini(peer.limit,8_000_000_000_000_000)
		else:
			account = phase._sink if cooling else phase._supply
			amount = mini(w.flow.ledger.account(account).available_micro,
				floori(absf(region.signed_w)*o.power*minf(o.dt,dt)*1.e6))
		if amount<=0: continue
		var evaporating: bool = not cooling and peer.is_empty() and region.phase=="liquid" and phase.law.can_vaporize
		if cooling and region.phase.is_empty() and region.via=="volume" and (phase.air.mg or not phase.air.condensate.is_empty()) and peer.is_empty():
			# An explicit gas overlap shares the same allowance. Only the
			# unspent portion can proceed to the solid/liquid front.
			var used: int = phase.cool_cloud(w,id,region,amount)
			if used<0: return false
			amount -= used
			used = phase.freeze_suspension(w,id,region,amount)
			if used<0: return false
			amount -= used
			if not amount: continue
		var command := _params(w,41 if evaporating else 1)
		if evaporating:
			command.append(phase._hot)
			command.append(phase.law.vaporization_j_kg)
			command.append(phase.air.TRANSFER_LIMIT)
		_region(command,region.pose,region.geometry)
		command.append(float(cooling))
		command.append(_phase(region.phase))
		var mark: bool = region.attached and not _captured.has(region.token)
		var tag: int = _captured.get(region.token,0)
		if mark:
			tag = _slot(phase,region.token)
			if not tag: return false
		command.append(tag)
		command.append(region.selection_reach)
		command.append(amount)
		_bias(command,formation_fields,phase.law)
		command.append(float(mark))
		if mark: command.append(o.issued)
		if region.via!="volume":
			var route: int = PROCESS.data.interfaces.find(region.via)
			if route<1 or region.flux_w_m2<=0.: return false
			command.append(route)
			command.append(region.flux_w_m2*o.power*minf(o.dt,dt)*1.e6)
			command.append(phase.law.shell_resistance_per_m)
			if region.via=="contact":
				if not is_instance_valid(w.solids) or region.contact.is_empty(): continue
				var patch: Dictionary = w.solids.interfaces.get(region.contact.body_id,{})
				if patch.is_empty() or patch.epoch!=region.contact.epoch: continue
				if not peer and patch.position.distance_to(region.contact.anchor)>region.contact.reach: continue
				_put(command,patch.start)
				_put(command,patch.position)
				_put(command,patch.frame.y)
				command.append(patch.radius)
				command.append(patch.curvature)
				if peer: command.append(peer.equilibrium)
		var next := _evaluate(command)
		var vapor := {}
		var boiled := 0
		if evaporating:
			vapor = _boil_plan(w,next)
			if vapor.is_empty(): return false
			next = vapor.packet
			boiled = vapor.mg
		elif not _valid(w,next): return false
		var cost := next.decode_s64(40)
		var after := next.decode_s64(24)
		var before: int = phase.solid_mg
		var previous := _totals.decode_s64(32) if not _totals.is_empty() else 0
		if cost<0 or cost>amount or next.decode_s64(32)+boiled*phase._gas-previous!=(-cost if cooling else cost):
			return false
		if cost:
			var tx := "%s/%d/front/%d/%s" % [w.world_id,w.generation,w.revision,id]
			if not PhaseChange.commit_mobile(w.flow,w.world_id,w.lot,before,after,phase.air.holder,boiled,account,tx,cost,peer):
				return false
			if boiled:
				_transfer_vapour(w,vapor)
			phase.solid_mg = after
			if cooling: phase.extracted_uj += cost
			else: phase.supplied_uj += cost
			var changes := {"signed_micro_J":-cost if cooling else cost,"ice_delta_mg":after-before,"evaporated_mg":boiled}
			var facts := {"lot":w.lot,"via":region.via,"selection":"material" if region.attached else "region"}
			if peer:
				facts.peer = peer.world
				changes.peer_micro_J = -changes.signed_micro_J
			else: facts.account = account
			w.flow.publish(peer.get("world",id),w.world_id,"exchange_heat","thermal",
				{"position":region.pose.origin},facts,changes,account)
		if not _accept(next): return false
		if mark: _captured[region.token] = tag
	return true


func _motion_input(w, fields: Array) -> PackedFloat64Array:
	formation_fields.clear()
	var cmd := _params(w,2)
	cmd.append(fields.size())
	var keep := {}
	for field in fields:
		if field.action==4:
			var span: Dictionary = field.sample.get("span",{})
			cmd.append_array(PackedFloat64Array([4.,span.get("phase",0),int(not span.is_empty())]))
			cmd.append_array(field.packet)
			if span:
				cmd.append(span.bit)
				cmd.append(span.chart)
				_put(cmd,span.local)
			continue
		var mode := 0
		match field.action:
			Field.DRIVE: mode = 2 if field.tapered else int(field.divergent)
			Field.LIMIT: mode = int(field.polarity<0.)
			Field.GUIDE:
				if field.swirl: mode = 6
				elif field.along: mode = 5
				elif field.entrain: mode = 4
				elif field.circulate: mode = 3
				elif field.align: mode = 2
				else: mode = int(field.slide_only)
		cmd.append_array(PackedFloat64Array([field.action,_phase(field.phase),mode]))
		_put(cmd,field.frame.origin)
		_basis(cmd,field.frame.basis)
		_shape(cmd,field.shape,field.half,field.path,field.round_m)
		_put(cmd,field.linear)
		_put(cmd,field.angular)
		_put(cmd,field.direction)
		_put(cmd,field.slip)
		var bit := 0
		if field.action==Field.LIMIT:
			var key: int = field.get_instance_id()
			bit = _wall_bits.get(key,0) if field.continuous else 0
			if not bit:
				bit = 1
				while bit in _wall_bits.values() or bit in keep.values(): bit <<= 1
			keep[key] = bit
		cmd.append_array(PackedFloat64Array([field.acceleration,field.force_n,field.guide_speed,
			field.response,field.reach,field.strength,bit,field.selection_mask,field.selection_reach]))
	_wall_bits = keep
	cmd.append(w.obstacles.size())
	for box in w.obstacles:
		_put(cmd,box.position)
		_put(cmd,box.end)
	if is_instance_valid(w.solids): w.solids.describe(w,cmd)
	return cmd


# Observe the same pressure and heat between two independent lots.
# A broad-phase candidate, a material label, or a high temperature on
# its own cannot produce a receipt.
const EXCHANGE_BYTES := 52
var interfaces: Array[Dictionary] = []


func _together(w, members: Array,drives: Dictionary) -> bool:
	var others := []
	var solver: RefCounted = members[0].quadrature._owner
	var coupled := is_instance_valid(air_volume)
	var call := PackedFloat64Array([29. if coupled else 26.,members.size()])
	for m in members:
		var q = m.quadrature
		if not m.current() or not is_instance_valid(m.solids) or not q or q._dt!=_dt: return false
		var rate: float = m.solid_law().conductance_w_m2_k if m.phase else m.conductance()
		if m!=members[0]: others.append(q._owner)
		var command: PackedFloat64Array = q._motion_input(m,drives[m])
		call.append(rate)
		call.append(command.size())
		call.append_array(command)
	if coupled: others.append(air_volume.solver)
	var gas = air_volume.reaction if coupled else null
	if gas and not gas.pack(call,members): return false
	var data: PackedByteArray = solver.call(&"together",others,call.to_byte_array())
	var packets: Array[PackedByteArray] = []
	var accept := PackedFloat64Array([30. if coupled else 27.,members.size()])
	var offset := 0
	var exported := PackedInt64Array()
	exported.resize(members.size())
	var vapours := {}
	var boiled := PackedInt64Array()
	boiled.resize(members.size())
	for i in members.size():
		var m = members[i]
		if data.size()<offset+4: return false
		var size := data.decode_u32(offset)
		offset += 4
		if size<HEADER+40 or data.size()<offset+size: return false
		var block := data.slice(offset,offset+size)
		offset += size
		var count: int = drives[m].size()
		var held := block.decode_s64(16)
		if gas and m.phase and m.phase.law.can_vaporize:
			var plan: Dictionary = m.quadrature._boil_plan(m,block,true)
			if plan.is_empty(): return false
			block = plan.packet
			size = block.size()
			boiled[i] = plan.mg
			if boiled[i]:
				if not m.flow.ledger.can_split_lot(m.world_id,m.phase.air.holder,m.lot,boiled[i]): return false
				vapours[i] = plan
		var rows := block.decode_u32(8)
		if block.decode_u32(0)!=MAGIC or block.decode_u32(12)!=count \
				or block.decode_s64(24)<0 or block.decode_s64(24)>held or held>m.mass_mg \
				or size!=HEADER+ROW*rows+WORK*count+40: return false
		if held!=m.mass_mg and (not gas or (m.phase and not boiled[i]) or (not m.phase and held<=0)): return false
		if not m.phase and (block.decode_s64(24)!=held or block.decode_s64(32)<0): return false
		# _boil_plan has already matched the surviving serials after compaction.
		if not boiled[i] and rows!=m.serials.size(): return false
		for j in (0 if boiled[i] else m.serials.size()):
			if block.decode_s64(HEADER+j*ROW)!=m.serials[j] or \
					block.decode_s64(HEADER+j*ROW+8)!=(m.sample_mg[j] if m.phase else held): return false
		packets.append(block)
		accept.append(block.decode_u64(size-40))
	var exchanges: Array[Dictionary] = []
	for j in members.size():
		for i in j:
			if data.size()<offset+EXCHANGE_BYTES: return false
			var heat := data.decode_s64(offset+4)
			exported[i] += heat
			exported[j] -= heat
			var samples := data.decode_u32(offset)
			var ns := data.decode_double(offset+36)
			var area := data.decode_double(offset+44)/_dt
			if samples or heat or ns>0. or area>0.:
				exchanges.append({"a":members[i].world_id,"b":members[j].world_id,"samples":samples,
					"impulse":_point(data,offset+12),"moment":_point(data,offset+24),
					"through_ns":ns,"area_m2":area,"micro_j":heat})
			offset += EXCHANGE_BYTES
	var reactions: Array[Dictionary] = []
	if coupled:
		for m in members:
			if data.size()<offset+76: return false
			var edge := {"impulse":_point(data,offset),"moment":_point(data,offset+12),
				"through_ns":data.decode_float(offset+28),"work_j":data.decode_float(offset+32),
				"liquid_ns":data.decode_float(offset+36),"area_m2":data.decode_float(offset+40),
				"shear_ns":data.decode_float(offset+44),"normal_ns":data.decode_float(offset+48),
				"lifted_mg":data.decode_s64(offset+52),"airborne_mg":data.decode_s64(offset+60),
				"landed_mg":data.decode_s64(offset+68)}
			if not edge.impulse.is_finite() or not edge.moment.is_finite() or not is_finite(edge.through_ns): return false
			reactions.append(edge)
			offset += 76
	if gas:
		if not gas.audit(members,packets,data,offset,exported,boiled): return false
	elif offset!=data.size(): return false
	for i in members.size():
		var carried: int = boiled[i]*members[i].phase._gas if members[i].phase else 0
		if packets[i].decode_s64(32)+carried+exported[i]!=members[i].quadrature.enthalpy_uj(): return false
	# No publication or script callback between validation and the
	# all-owner swap. A stale component rejects the entire proposal.
	var ack: PackedByteArray = solver.call(&"together",others,accept.to_byte_array())
	if ack.size()!=1: return false
	for i in vapours:
		var source = members[i]
		var plume = source.phase.air
		if not source.flow.ledger.split_lot(source.world_id,plume.holder,source.lot,boiled[i]): return false
		source.quadrature._transfer_vapour(source,vapours[i])
	if gas and not gas.commit(members): return false
	for i in members.size():
		var m = members[i]
		var q = m.quadrature
		# A front can freeze or vaporize detached mass between two
		# transport solves. Account for this change independently of
		# aerodynamic re-entry. All amounts remain in the original lot.
		if coupled:
			var entry: int = reactions[i].airborne_mg + reactions[i].landed_mg - reactions[i].lifted_mg
			reactions[i].between_steps_mg = entry - int(q.air_contact.get("airborne_mg",0))
		q.air_contact = reactions[i] if coupled else {}
		if coupled and (reactions[i].through_ns>0. or reactions[i].between_steps_mg \
				or reactions[i].landed_mg or reactions[i].lifted_mg):
			m.flow.publish(air_volume.world_id,m.world_id,"air_contact","mechanical",{},
				{"dt_s":_dt,"contact_m2":reactions[i].area_m2},reactions[i])
		q._totals = packets[i]
		q._edition += 1
		q.interfaces.clear()
		if m.phase:
			m.phase.extracted_uj += maxi(0,exported[i])
			m.phase.supplied_uj += maxi(0,-exported[i])
			m.phase.commit_contact(m,m.solid_mass(),packets[i].decode_s64(24))
			if boiled[i]:
				m.flow.refresh_profile(m.flow.ledger.world(m.world_id))
				m.flow.publish(m.world_id,m.phase.air.holder,"phase_transfer","thermal",{},
					{"lot":m.lot},{"evaporated_mg":boiled[i],"carried_micro_J":boiled[i]*m.phase._gas})
		else: m.exchange_sensible(-exported[i])
	for edge in exchanges:
		for member in members:
			if member.world_id==edge.a or member.world_id==edge.b:
				member.quadrature.interfaces.append(edge)
		var facts := {"contact_m2":edge.area_m2,"samples":edge.samples,"dt_s":_dt}
		if edge.micro_j:
			w.flow.publish(edge.a,edge.b,"thermal_contact","thermal",{},facts,
				{"signed_micro_J":edge.micro_j,"peer_micro_J":-edge.micro_j})
		if edge.through_ns>0.:
			w.flow.publish(edge.a,edge.b,"material_contact","mechanical",{},facts,
				{"impulse":edge.impulse,"opposite":-edge.impulse,"angular_impulse":edge.moment})
	for member in members:
		if not member.quadrature._finish_motion(member,drives[member]): return false
	return true


## Keep body registration local. A joined member borrows the current
## mechanical observations only for the duration of its participation.
func motion_visitors(primary) -> Dictionary:
	var observed: Dictionary = primary.solids._visitors
	if _peers.is_empty(): return observed
	observed = observed.duplicate()
	for peer in _peers:
		if is_instance_valid(peer.solids): observed.merge(peer.solids._visitors)
	return observed


func join(w, body) -> bool:
	if coordinator() or not body or body==w or _peers.size()>=16 or not body.quadrature: return false
	var q = body.quadrature
	if not w.current() or not body.current() or w.flow.ledger!=body.flow.ledger \
			or not is_instance_valid(w.solids) or not is_instance_valid(body.solids) \
			or w.solids.get_world_3d()!=body.solids.get_world_3d() or body.world_id==w.world_id \
			or not q._peers.is_empty() or q.coordinator() or is_instance_valid(q.air_volume) \
			or (body.phase and body.custody): return false
	for peer in _peers:
		if peer.world_id==body.world_id: return false
	q._coordinator = weakref(w)
	_peers.append(body)
	return true


func leave(w, body) -> void:
	if body in _peers and body.quadrature.coordinator()==w:
		body.quadrature._coordinator = null
		body.quadrature.interfaces.clear()
		body.quadrature.air_contact.clear()
		_peers.erase(body)


## Read every member in stable order before issuing the joint proposal.
## No first-member privilege for a finite shared grant or condensation.
func advance(w, dt: float, fields := []) -> bool:
	if coordinator(): return false
	if _peers.is_empty() and not is_instance_valid(air_volume):
		if not w.begin_motion(dt): return false
		return _alone(w,_inputs(w,w.take_fields() if w.phase else fields)) and w.finish_motion()
	var members := _ordered(w)
	var drives := {}
	for m in members:
		if m!=w and (m.flow.ledger!=w.flow.ledger or m.quadrature.coordinator()!=w): return false
		if not m.begin_motion(dt): return false
		var requests: Array = m.take_fields() if m.phase else (fields if m==w else [])
		drives[m] = m.quadrature._inputs(m,requests)
	if not _together(w,members,drives): return false
	for m in members:
		if not m.finish_motion(): return false
	return true


func _alone(w, fields: Array) -> bool:
	interfaces.clear()
	var cmd := _motion_input(w,fields)
	var result := _evaluate(cmd)
	if not _valid(w,result) or result.decode_u32(12)!=fields.size(): return false
	if result.decode_s64(32)!=(_totals.decode_s64(32) if not _totals.is_empty() else 0): return false
	var before: int = w.solid_mass()
	var after := result.decode_s64(24)
	if after<0 or after>w.mass_mg: return false
	if before!=after and not w.phase: return false
	if not _accept(result): return false
	if before!=after: w.phase.commit_contact(w,before,after)
	return _finish_motion(w,fields)


func _finish_motion(w, fields: Array) -> bool:
	_elapsed += _dt
	for i in fields.size():
		var offset: int = HEADER + w.serials.size()*ROW + i*WORK
		fields[i].requested_ns = _totals.decode_double(offset)
		fields[i].applied_ns = _totals.decode_double(offset+8)
		fields[i].work_j = _totals.decode_double(offset+16)
		fields[i].liquid_ns = clampf(_totals.decode_float(offset+36),0.,fields[i].applied_ns)
		if fields[i].action==4:
			fields[i].impulse = _point(_totals,offset+40)
			fields[i].moment = _point(_totals,offset+52)
			if fields[i].sample.has("span"):
				fields[i].retained_mg = _totals.decode_s64(offset+64)
				fields[i].eligible_mg = _totals.decode_s64(offset+72)
				fields[i].witness = _totals.decode_u32(offset+92)
			if fields[i].applied_ns>0.:
				fields[i].at = _point(_totals,offset+80)/fields[i].applied_ns
			fields[i].settle()
		else: fields[i].slip = _point(_totals,offset+24)
	return _summarize(w)


# A single transfer serial can straddle both edges of the receiver and
# also hold ice. Subtract only the mobile moments that actually left.
func collect(w, target_id: String, receiver: AABB, room: int) -> Array[Dictionary]:
	var hits: Array[Dictionary] = []
	if room<1 or not points or _count or not receiver.intersects(AABB(lower,upper-lower).grow(.00001)):
		return hits
	var cmd := _params(w,5)
	_put(cmd,receiver.position)
	_put(cmd,receiver.end)
	cmd.append(room)
	var next := _evaluate(cmd)
	if next.size()<HEADER: return hits
	var moved := next.decode_s64(40)
	if moved<=0 or moved>room or next.decode_s64(24)!=w.phase.solid_mg or next.decode_s64(16)!=w.mass_mg-moved:
		return hits
	var remaining := PackedInt64Array()
	var j := 0
	for i in w.serials.size():
		var offset: int = HEADER+i*ROW
		var dest := HEADER+j*ROW
		var keep: bool = j<next.decode_u32(8) and next.decode_s64(dest)==w.serials[i]
		var mg := next.decode_s64(dest+8) if keep else 0
		remaining.append(mg)
		if keep: j += 1
		var taken: int = w.sample_mg[i]-mg
		if not taken: continue
		var liquid: int = w.sample_mg[i]-_totals.decode_s64(offset+16)
		var point := _point(_totals,offset+32)*liquid
		var momentum := _point(_totals,offset+44)*liquid
		if liquid>taken:
			point -= _point(next,dest+32)*(liquid-taken)
			momentum -= _point(next,dest+44)*(liquid-taken)
		point /= taken
		point.y = receiver.end.y
		hits.append({"receiver_id":target_id, "position":point, "velocity":momentum/taken,
			"speed_m_s":-momentum.y/taken, "mass_mg":taken, "impulse_Ns":-momentum.y*1.e-6})
	if j!=next.decode_u32(8) or not w.flow.ledger.split_lot(w.world_id,target_id,w.lot,moved):
		hits.clear()
		return hits
	w.phase.exported_uj += _totals.decode_s64(32)-next.decode_s64(32)-moved*w.phase._warm
	_release_rows(w,remaining,moved)
	if not _accept(next): return []
	_summarize(w)
	w.flow.refresh_profile(w.flow.ledger.world(w.world_id))
	w.flow.refresh_profile(w.flow.ledger.world(target_id))
	return hits


func snapshot(w) -> Dictionary:
	# Read-only comparison with the previous complete world step. A
	# second reader receives precisely the same immutable observations.
	var poses := PackedByteArray()
	if _survey_revision!=w.revision:
		var structural := is_instance_valid(w.solids)
		if structural and w.solids.delegated_count:
			poses = w.solids.observed_poses(w)
			if poses.is_empty(): return {}
		var observation := _params(w,3)
		observation.append(int(structural))
		observation.append(int(w.revision==_survey_revision+1 or (_survey_revision<0 and w.revision<=1)))
		var bytes := observation.to_byte_array()
		bytes.append_array(_survey)
		var output: PackedByteArray = _request(bytes,poses)
		var low := lower
		var high := upper
		if not poses.is_empty():
			if output.size()<24: return {}
			low = _point(output,output.size()-24)
			high = _point(output,output.size()-12)
			output.resize(output.size()-24)
		var end := points*64
		var begin := end
		var marks := end
		if structural and islands:
			if output.size()<end+4: return {}
			var length := output.decode_u32(end)
			begin += 4
			if length<points*48 or length>32768*240 or (length-points*48)%32: return {}
			marks = begin+length
		var next := marks+points*32
		if output.size()<next+12: return {}
		# A memo record exists for each solid. The signed mass in a Trace
		# need not be decoded here. A fixed footer carries the three counts.
		var footer := output.size()-12
		var tail := next+24*output.decode_u32(footer)
		var windows := tail+48*output.decode_u32(footer+4)
		if windows>footer or windows+12*output.decode_u32(footer+8)!=footer: return {}
		_sample = {"samples":output.slice(0,end),"survey":output.slice(marks,next),
			"changes":output.slice(tail,windows),"bounds":output.slice(windows,footer).to_vector3_array(),"dt_s":w.step_s,"gravity":w.gravity,
			"count":points, "spacing_m":pitch, "lower":low, "upper":high,
			"density_kg_m3":w.material.density_kg_m3, "solid_density":w.phase.law.solid_density, "islands":islands,
			"capacity_j_kg_k":w.phase.law.specific_j_kg_k,"solid_capacity_j_kg_k":w.phase.law.solid_specific_j_kg_k,
			"fusion_j_kg":w.phase.law.fusion_j_kg}
		if marks>end: _sample.damage_field = output.slice(begin,marks)
		var impacts: Array[Dictionary] = []
		if structural:
			for hit: Dictionary in w.solids.contacts:
				if hit.incident:
					impacts.append({"position":hit.at,"impulse":hit.impulse,
						"normal":hit.normal,"velocity":hit.surface_velocity})
		_sample.impacts = impacts
		_survey = output.slice(next,tail)
		_survey_revision = w.revision
	var packet := _sample.duplicate()
	if not _totals.is_empty() and _totals.decode_u32(76)>1:
		if _boundary_revision!=_edition:
			_boundary_revision = _edition
			var parameters := _params(w,8)
			parameters.append(2.) # local face cache plus optional shared temperatures
			var request := parameters.to_byte_array()
			request.append_array(_exposed_faces)
			_boundary = _request(request,poses)
			if _boundary.size()<16: return {}
			var end := 16+512*_boundary.decode_u32(0)+40*(_boundary.decode_u32(4)+_boundary.decode_u32(12))
			if end+4>_boundary.size(): return {}
			var count := _boundary.decode_u32(end)
			if (count!=0 and count!=_boundary.decode_u32(4)) or end+4+4*count>_boundary.size(): return {}
			_corners = _boundary.slice(end+4,end+4+4*count)
			_exposed_faces = _boundary.slice(end+4+4*count)
			_boundary.resize(end)
		if _boundary.size()<16 or _boundary.decode_u32(0)!=(_totals.decode_u32(76)>>1): return {}
		var offset := 16+512*_boundary.decode_u32(0)+40*_boundary.decode_u32(4)
		if _boundary.size()!=offset+40*_boundary.decode_u32(12): return {}
		packet.facets = _boundary.slice(0,offset)
		if not _corners.is_empty(): packet.corner_k = _corners
		packet.sections = _boundary.slice(offset)
	else:
		_boundary_revision = -1
		_boundary.clear()
		_exposed_faces.clear()
	return packet


func distance_m(w, positions: PackedVector3Array) -> PackedFloat32Array:
	var cmd := _params(w,4)
	cmd.append(positions.size())
	for p in positions: _put(cmd,p)
	return _evaluate(cmd).to_float32_array()


## The first solid point and outward normal in this lot. A query cannot
## open a supply, change the lot or keep a material point alive.
func solid_hit(w, origin: Vector3, segment: Vector3) -> PackedVector3Array:
	if not w.solid_mass() or not w.current() or segment.is_zero_approx():
		return PackedVector3Array()
	var cmd := _params(w,9)
	_put(cmd,origin)
	_put(cmd,segment)
	return _evaluate(cmd).to_vector3_array()


## Physical surface point, normal and carrier velocity per free segment.
## A miss leaves a zero normal. The query never changes the solid.
func sweep(w, start: PackedVector3Array, finish: PackedVector3Array) -> PackedVector3Array:
	if not w.solid_mass() or not w.current() or start.is_empty() or start.size()!=finish.size():
		return PackedVector3Array()
	var cmd := _params(w,15)
	cmd.append(start.size())
	for i in start.size():
		_put(cmd,start[i])
		_put(cmd,finish[i])
	return _evaluate(cmd).to_vector3_array()


## Resolve the clipped volume before the runner allocates creation credit.
## One accounting row follows the inlet for its lifetime. It can contain
## many grains and, later, warm liquid from those same grains.
func plan_deposit(w, node: Dictionary, op: Dictionary, target: Dictionary, due: int, speed_limit: float, bias: Array) -> int:
	if _count or due<1 or not w.phase or not w.current(): return 0
	var serial: int = node.get("front_serial",0)
	var index: int = w.serials.find(serial)
	if index<0:
		if w.serials.size()>=w.MAX_SAMPLES: return 0
		serial = w.issued+1
		index = w.serials.size()
	var frame = node.mouth
	var cmd := _params(w,7)
	cmd.append(serial)
	cmd.append(due)
	_put(cmd,frame.pose.origin)
	_basis(cmd,frame.pose.basis)
	_put(cmd,frame.linear)
	_put(cmd,frame.angular)
	_region(cmd,Transform3D(target.get("frame",Basis.IDENTITY),target.position),op.subject.spatial.geometry)
	_aperture(cmd,op.get("aperture",{}))
	cmd.append_array(PackedFloat64Array([speed_limit,w.phase.law.nucleation_m,
		w.phase.law.orientation_spread,w.phase.law.wetting,
		int(op.attachment=="solid")]))
	_bias(cmd,bias,w.phase.law)
	cmd.append(w.obstacles.size())
	for obstacle in w.obstacles:
		_put(cmd,obstacle.position)
		_put(cmd,obstacle.end)
	var next := _evaluate(cmd)
	if next.size()<HEADER or next.decode_u32(0)!=MAGIC: return 0
	var accepted := next.decode_s64(40)
	var sum := _totals.decode_s64(32) if not _totals.is_empty() else 0
	if accepted<1 or accepted>due or next.decode_s64(16)!=w.mass_mg+accepted \
			or next.decode_s64(24)!=w.phase.solid_mg+accepted or next.decode_s64(32)!=sum-accepted*w.phase.law.fusion_j_kg:
		return 0
	var offset := HEADER+index*ROW
	if next.decode_u32(8)!=maxi(w.serials.size(),index+1) or next.decode_s64(offset)!=serial: return 0
	var prior := _totals.decode_s64(offset+16) if index<w.serials.size() else 0
	var arm := _point(next,offset+56)
	var v := _point(next,offset+68)
	if prior:
		arm += (arm-_point(_totals,offset+56))*(float(prior)/accepted)
		v += (v-_point(_totals,offset+68))*(float(prior)/accepted)
	node.slices.append({"mg":accepted,"at":arm,"velocity":v,"carried":v,
		"next":next,"serial":serial,"index":index,"revision":w.revision})
	return accepted


func can_deposit(w, node: Dictionary) -> bool:
	if node.slices.size()!=1 or not w.current(): return false
	var part: Dictionary = node.slices[0]
	if not part.has("next") or part.revision!=w.revision or part.mg!=node.due_mg or part.mg<1: return false
	var next: PackedByteArray = part.next
	var index: int = part.index
	if index<0 or index>w.serials.size() or not _pending(next) \
			or next.decode_u32(8)!=maxi(w.serials.size(),index+1) \
			or next.decode_s64(HEADER+ROW*index)!=part.serial: return false
	var dest = w.flow.ledger.world(w.world_id)
	return w.active_mg()+part.mg<=w.flow.cell(dest).capacity_mg and w.mass_mg+part.mg==next.decode_s64(16) \
		and w.phase.solid_mg+part.mg==next.decode_s64(24)


func deposit(w, source: String, node: Dictionary, drawn: bool) -> bool:
	if source==w.world_id or not can_deposit(w,node): return false
	var part: Dictionary = node.slices[0]
	var next: PackedByteArray = part.next
	var mg: int = part.mg
	var index: int = part.index
	var book = w.flow.ledger
	var dest = book.world(w.world_id)
	var energy: int = mg*(w.phase.law.fusion_j_kg+w.phase._warm)
	if drawn:
		# No callback between the dry run, the thermal debit and split.
		# Scarcity never changes lot identity or creates the missing mass.
		var from = book.world(source)
		if not from or source==w.world_id or w.flow.liquid_mg(from,w.lot)<mg: return false
		var operation := "%s/%d/inlet/%d/%d" % [w.world_id,w.generation,w.revision,part.serial]
		if not book.account(w.phase._sink).spend(operation,"thermal_J",energy): return false
	if not book.split_lot(source,w.world_id,w.lot,mg): return false
	if index==w.serials.size():
		w.add_sample(part.at,part.velocity,0,float(mg)/w.nominal_mg)
		w.sample_mg.append(mg)
		w.carried_mg.append(mg)
		w.transferred_count += 1
		front_rows[part.serial] = true
	else:
		w.sample_mg[index] += mg
		w.carried_mg[index] += mg
		w.set_mass_ratio(index,float(w.sample_mg[index])/w.nominal_mg)
	node.front_serial = part.serial
	w.mass_mg += mg
	w.phase.solid_mg += mg
	if drawn:
		w.phase.extracted_uj += energy
		w.flow.refresh_profile(book.world(source))
	else: w.phase.inlet_uj -= energy
	w.flow.solids(dest)[w.lot] = w.phase.solid_mg
	w.flow.refresh_profile(dest)
	if not _accept(next): return false
	part.erase("next")
	return _summarize(w)


func _retire_selections(w) -> bool:
	if _captured.is_empty(): return true
	var retired := 0
	var keys := _captured.keys()
	var registry = w.phase if w.phase else w
	for key in keys:
		if not registry._owners.has(key): retired |= int(_captured[key])
	if not retired: return true
	var cmd := _params(w,18)
	cmd.append(retired)
	var next := _evaluate(cmd)
	if not _valid(w,next) or next.decode_s64(24)!=w.solid_mass() \
			or next.decode_s64(32)!=_totals.decode_s64(32): return false
	if not _accept(next): return false
	for key in keys:
		if retired & int(_captured[key]): _captured.erase(key)
	return true


## All material selectors share one slot pool with attached heat probes.
## A slot is valid for the lifetime of its owner, not the lifetime of a cast id.
func _slot(phase, token: int) -> int:
	if not token: return 0
	if _captured.has(token): return _captured[token]
	if not phase._owners.has(token) or not phase._owners[token].get_ref(): return 0
	var bit := 1
	while bit in _captured.values(): bit <<= 1
	if bit>0xffffffff: return 0
	_captured[token] = bit
	return bit


## Read the committed membership in the latest pose. A point address
## is (lot, chart, local position), independent of the collision proxy.
func material_span(w, span: Dictionary, probe: Vector3, seek: float, observation: Dictionary) -> Dictionary:
	var cmd := _params(w,31)
	cmd.append_array(PackedFloat64Array([span.phase,span.bit,span.chart]))
	_put(cmd,span.local)
	_put(cmd,probe)
	cmd.append(seek)
	if is_instance_valid(w.solids) and w.solids.delegated_count:
		if not observation.has("lease_poses"):
			var poses := PackedFloat64Array()
			if not w.solids.append_leases(w,poses): return {}
			observation.lease_poses = poses
		cmd.append_array(observation.lease_poses)
	var data := _evaluate(cmd)
	if data.size()!=80: return {}
	return {"retained":data.decode_s64(0),"eligible":data.decode_s64(8),"solid":data.decode_s64(16),
		"chart":data.decode_u32(24),"body":data.decode_u32(28),"p":_point(data,32),
		"v":_point(data,44),"point":_point(data,56),"local":_point(data,68)}


func measure(w, pose: Transform3D, geometry: Dictionary, token: int, mark: bool, clear: bool, component := -1) -> Dictionary:
	var bit := _slot(w.phase if w.phase else w,token)
	if token and not bit: return {}
	var cmd := _params(w,16)
	if component<0: _region(cmd,pose,geometry)
	cmd.append_array(PackedFloat64Array([bit,int(mark),int(clear)]))
	if component>=0: cmd.append(component)
	var received := _evaluate(cmd)
	var at := received.size()-64
	if at<0: return {}
	if mark or clear:
		var next := received.slice(0,at)
		if not _valid(w,next) or next.decode_s64(24)!=w.solid_mass(): return {}
		if not _accept(next): return {}
	return {"mg":received.decode_s64(at),"solid_mg":received.decode_s64(at+8),
		"inside_mg":received.decode_s64(at+16),"position":_point(received,at+24),
		"velocity":_point(received,at+36),"inside":_point(received,at+48),"bit":bit,"specific_j_kg":received.decode_float(at+60)}


## Preflight a change of representation. Do not mutate the old owner or
## the ledger while constructing the replacement. No mass crosses a port.
func refine_mobile(w, accuracy: int) -> bool:
	if not configure(w,accuracy,true) or not w.mass_mg or w.phase.solid_mg or w.phase.air.mg: return false
	var cmd := _params(w,17)
	cmd.append(w.serials.size())
	var total := 0
	for i in w.serials.size():
		var serial: int = w.serials[i]
		var energy: int = w.phase.energy.get(serial,w.sample_mg[i]*w.phase._warm)
		if energy<0: return false
		total += energy
		var mask := 0
		for token: int in w.phase.tags.get(serial,[]):
			if not w.phase._owners.has(token) or not w.phase._owners[token].get_ref(): continue
			var bit := _slot(w.phase,token)
			if not bit: return false
			mask |= bit
		cmd.append_array(PackedFloat64Array([serial,w.sample_mg[i],energy]))
		_put(cmd,w.position[i])
		_put(cmd,w.velocity[i])
		cmd.append(mask)
	var next := _evaluate(cmd)
	if not _valid(w,next) or next.decode_s64(32)!=total or next.decode_s64(24)!=0: return false
	for i in w.serials.size():
		var at: int = HEADER+i*ROW
		if next.decode_s64(at)!=w.serials[i] or next.decode_s64(at+8)!=w.sample_mg[i] \
				or _point(next,at+32).distance_to(w.position[i])>.0001 \
				or _point(next,at+44).distance_to(w.velocity[i])>.0001: return false
	if not _accept(next): return false
	return _summarize(w)

## Sub-grid droplets are still live cells in the resolved inventory.
## This read-only view must never be counted as an inlet or spare mass.
func dispersed_view() -> Dictionary:
	if not air_contact.get("airborne_mg",0) or not _owner: return {}
	var packed := _request(PackedFloat64Array([40.]).to_byte_array())
	if packed.size()%36: return {}
	var pos := PackedVector3Array()
	var speed := PackedVector3Array()
	var mg := PackedInt64Array()
	var size := PackedFloat32Array()
	var ids := PackedInt64Array()
	var total := 0
	for k in range(0,packed.size(),36):
		var mass := packed.decode_u32(k+4)
		ids.append((1<<40)+packed.decode_u32(k))
		mg.append(mass)
		total += mass
		pos.append(_point(packed,k+8))
		speed.append(_point(packed,k+20))
		size.append(packed.decode_float(k+32))
	if total==0: return {}
	return {"position":pos,"previous":pos,"earlier":pos,"velocity":speed,"seeds":ids,
		"masses_mg":mg,"radii_m":size,"mass_mg":total}
