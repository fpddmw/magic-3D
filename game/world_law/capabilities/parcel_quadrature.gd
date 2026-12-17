extends RefCounted
## Optional spatial refinement of a single LiquidParcels lot. This buffer
## replaces its centre integration. A row holds the extensive totals of all
## material points on one transfer serial. Do not integrate those totals.
const NATIVE := "res://world_law/capabilities/quadrature/subcells.gdextension"
const HEADER := 88
const ROW := 80
const WORK := 40
const MAGIC := 0x49493409
const PROCESS = preload("res://data/magic_v0_5/flow/process_contract.json")
const PhaseChange = preload("res://world_law/capabilities/phase_change.gd")
const Field = preload("res://world_law/capabilities/fluid_influence.gd")
var pitch := 0.
var footprint := Rect2()
var state := PackedByteArray()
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
var _boundary_revision := PackedByteArray()
var _boundary := PackedByteArray()
var _exposed_faces := PackedByteArray()
var _survey := PackedByteArray()
var _survey_revision := -1
var _sample := {}
var formation_fields: Array[Dictionary] = []


func configure(w, accuracy: int, refining := false) -> bool:
	if (w.issued and not refining) or not w.parcel_mg or accuracy < 256 or accuracy > 12288: return false
	if not ClassDB.class_exists(&"MaterialQuadrature"):
		if GDExtensionManager.load_extension(NATIVE) != GDExtensionManager.LOAD_STATUS_OK:
			return false
	var capacity: int = w.flow.cell(w.flow.ledger.world(w.world_id)).capacity_mg
	pitch = pow(capacity/(1.e6*w.material.density_kg_m3*accuracy),1./3.)
	_unit_mg = float(capacity)/accuracy
	return pitch >= .0001 and pitch <= 1.


func initialize(w) -> bool:
	if not footprint.has_area(): return true
	if not state.is_empty() or _count or not w.serials.size(): return false
	var cmd := _params(w,6)
	cmd.append_array(PackedFloat64Array([footprint.position.x,footprint.position.y,
		footprint.size.x,footprint.size.y,w.serials.size()]))
	for i in w.serials.size():
		cmd.append(w.serials[i])
		cmd.append(w.sample_mg[i])
	var next := _evaluate(cmd)
	if not _valid(w,next): return false
	state = next
	return _summarize(w)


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
	if state.is_empty():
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
	var profile = w.material
	var law = w.phase.law
	return PackedFloat64Array([operation,_dt,pitch,w.bed_y,w.gravity.x,w.gravity.y,w.gravity.z,
		profile.density_kg_m3,law.solid_density,law.sensible(law.inlet_k),law.fusion_j_kg,
		profile.pressure_speed_m_s,profile.cohesion_m_s2,profile.shear_rate,profile.compression_rate,
		profile.bed_drag,profile.restitution,law.contact_rate_s,law.film_pull_m_s2,law.film_drag_s])


func _evaluate(cmd: PackedFloat64Array) -> PackedByteArray:
	return ClassDB.class_call_static(&"MaterialQuadrature",&"evaluate",state,cmd.to_byte_array())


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


func _summarize(w) -> bool:
	if not _valid(w,state) or state.decode_s64(24)!=w.phase.solid_mg: return false
	lower = _point(state,48)
	upper = _point(state,60)
	islands = state.decode_u32(72)
	points = state.decode_u32(4)
	for i in w.serials.size():
		var offset: int = HEADER+i*ROW
		var serial: int = w.serials[i]
		if serial!=state.decode_s64(offset) or w.sample_mg[i]!=state.decode_s64(offset+8): return false
		var bound := state.decode_s64(offset+16)
		if bound: w.phase.frozen[serial] = bound
		else: w.phase.frozen.erase(serial)
		w.phase.energy[serial] = state.decode_s64(offset+24)
		w.position[i] = _point(state,offset+32)
		w.velocity[i] = _point(state,offset+44)
		w.contact[i] = int(w.position[i].y <= w.bed_y+pitch*.52)
	return true


static func _phase(key: String) -> int:
	return 1 if key=="liquid" else (2 if key=="solid" else 0)


func exchange(w, requests: Dictionary, dt: float) -> bool:
	_dt = dt
	if _count:
		var birth := _params(w,0)
		birth.append(_count)
		birth.append_array(_births)
		var next := _evaluate(birth)
		if not _valid(w,next): return false
		state = next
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
		var command := _params(w,1)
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
		if not _valid(w,next): return false
		var cost := next.decode_s64(40)
		var after := next.decode_s64(24)
		var before: int = phase.solid_mg
		var previous := state.decode_s64(32) if not state.is_empty() else 0
		if cost<0 or cost>amount or next.decode_s64(32)-previous!=(-cost if cooling else cost):
			return false
		if cost:
			var tx := "%s/%d/front/%d/%s" % [w.world_id,w.generation,w.revision,id]
			if not PhaseChange.commit_mobile(w.flow,w.world_id,w.lot,before,after,phase.air.holder,0,account,tx,cost,peer):
				return false
			phase.solid_mg = after
			if cooling: phase.extracted_uj += cost
			else: phase.supplied_uj += cost
			var changes := {"signed_micro_J":-cost if cooling else cost,"ice_delta_mg":after-before,"evaporated_mg":0}
			var facts := {"lot":w.lot,"via":region.via,"selection":"material" if region.attached else "region"}
			if peer:
				facts.peer = peer.world
				changes.peer_micro_J = -changes.signed_micro_J
			else: facts.account = account
			w.flow.publish(peer.get("world",id),w.world_id,"exchange_heat","thermal",
				{"position":region.pose.origin},facts,changes,account)
		state = next
		if mark: _captured[region.token] = tag
	return true


func integrate(w, fields: Array) -> bool:
	formation_fields.clear()
	var cmd := _params(w,2)
	cmd.append(fields.size())
	var keep := {}
	for field in fields:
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
	var result := _evaluate(cmd)
	if not _valid(w,result) or result.decode_u32(12)!=fields.size(): return false
	if result.decode_s64(32)!=(state.decode_s64(32) if not state.is_empty() else 0): return false
	var before: int = w.phase.solid_mg
	var after := result.decode_s64(24)
	if after<0 or after>before: return false
	if before!=after: w.phase.commit_contact(w,before,after)
	state = result
	_elapsed += _dt
	for i in fields.size():
		var offset: int = HEADER + w.serials.size()*ROW + i*WORK
		fields[i].requested_ns = state.decode_double(offset)
		fields[i].applied_ns = state.decode_double(offset+8)
		fields[i].work_j = state.decode_double(offset+16)
		fields[i].slip = _point(state,offset+24)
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
		var liquid: int = w.sample_mg[i]-state.decode_s64(offset+16)
		var point := _point(state,offset+32)*liquid
		var momentum := _point(state,offset+44)*liquid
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
	w.phase.exported_uj += state.decode_s64(32)-next.decode_s64(32)-moved*w.phase._warm
	for k in range(retired.size()-1,-1,-1):
		w.sample_mg.remove_at(retired[k])
		w.carried_mg.remove_at(retired[k])
	w._remove_samples(retired,false)
	w.mass_mg -= moved
	state = next
	_summarize(w)
	w.flow.refresh_profile(w.flow.ledger.world(w.world_id))
	w.flow.refresh_profile(w.flow.ledger.world(target_id))
	return hits


func snapshot(w) -> Dictionary:
	# Read-only comparison with the previous complete world step. A
	# second reader receives precisely the same immutable observations.
	if _survey_revision!=w.revision:
		var structural := is_instance_valid(w.solids)
		var observation := _params(w,3)
		observation.append(int(structural))
		observation.append(int(w.revision==_survey_revision+1 or (_survey_revision<0 and w.revision<=1)))
		var bytes := observation.to_byte_array()
		bytes.append_array(_survey)
		var output: PackedByteArray = ClassDB.class_call_static(&"MaterialQuadrature",&"evaluate",state,bytes)
		var end := points*64
		var marks := end+(points*32 if structural and islands else 0)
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
			"count":points, "spacing_m":pitch, "lower":lower, "upper":upper,
			"density_kg_m3":w.material.density_kg_m3, "solid_density":w.phase.law.solid_density, "islands":islands,
			"capacity_j_kg_k":w.phase.law.specific_j_kg_k,"fusion_j_kg":w.phase.law.fusion_j_kg}
		if marks>end: _sample.damage_field = output.slice(end,marks)
		var impacts: Array[Dictionary] = []
		if structural:
			for hit: Dictionary in w.solids.contacts:
				if hit.impulse.length_squared()>0.:
					impacts.append({"position":hit.at,"impulse":hit.impulse})
		_sample.impacts = impacts
		_survey = output.slice(next,tail)
		_survey_revision = w.revision
	var packet := _sample.duplicate()
	if not state.is_empty() and state.decode_u32(76)>1:
		if _boundary_revision!=state:
			_boundary_revision = state
			var parameters := _params(w,8)
			parameters.append(1.) # request the local face cache, including on the first exposure
			var request := parameters.to_byte_array()
			request.append_array(_exposed_faces)
			_boundary = ClassDB.class_call_static(&"MaterialQuadrature",&"evaluate",state,request)
			if _boundary.size()<16: return {}
			var end := 16+512*_boundary.decode_u32(0)+40*(_boundary.decode_u32(4)+_boundary.decode_u32(12))
			if end>_boundary.size(): return {}
			_exposed_faces = _boundary.slice(end)
			_boundary.resize(end)
		if _boundary.size()<16 or _boundary.decode_u32(0)!=(state.decode_u32(76)>>1): return {}
		var offset := 16+512*_boundary.decode_u32(0)+40*_boundary.decode_u32(4)
		if _boundary.size()!=offset+40*_boundary.decode_u32(12): return {}
		packet.facets = _boundary.slice(0,offset)
		packet.sections = _boundary.slice(offset)
	else:
		_boundary_revision.clear()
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
	if not w.phase or not w.phase.solid_mg or not w.current() or segment.is_zero_approx():
		return PackedVector3Array()
	var cmd := _params(w,9)
	_put(cmd,origin)
	_put(cmd,segment)
	return _evaluate(cmd).to_vector3_array()


## Physical surface point, normal and carrier velocity per free segment.
## A miss leaves a zero normal. The query never changes the solid.
func sweep(w, start: PackedVector3Array, finish: PackedVector3Array) -> PackedVector3Array:
	if not w.phase or not w.phase.solid_mg or not w.current() or start.is_empty() or start.size()!=finish.size():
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
	var sum := state.decode_s64(32) if not state.is_empty() else 0
	if accepted<1 or accepted>due or next.decode_s64(16)!=w.mass_mg+accepted \
			or next.decode_s64(24)!=w.phase.solid_mg+accepted or next.decode_s64(32)!=sum-accepted*w.phase.law.fusion_j_kg:
		return 0
	var offset := HEADER+index*ROW
	if next.decode_u32(8)!=maxi(w.serials.size(),index+1) or next.decode_s64(offset)!=serial: return 0
	var prior := state.decode_s64(offset+16) if index<w.serials.size() else 0
	var arm := _point(next,offset+56)
	var v := _point(next,offset+68)
	if prior:
		arm += (arm-_point(state,offset+56))*(float(prior)/accepted)
		v += (v-_point(state,offset+68))*(float(prior)/accepted)
	node.slices.append({"mg":accepted,"at":arm,"velocity":v,"carried":v,
		"next":next,"serial":serial,"index":index,"revision":w.revision})
	return accepted


func deposit(w, source: String, node: Dictionary, drawn: bool) -> bool:
	var part: Dictionary = node.slices[0]
	var next: PackedByteArray = part.next
	var mg: int = part.mg
	var index: int = part.index
	var book = w.flow.ledger
	var dest = book.world(w.world_id)
	if mg!=node.due_mg or w.revision!=part.revision or not w.current() or w.active_mg()+mg>w.flow.cell(dest).capacity_mg \
			or w.mass_mg+mg!=next.decode_s64(16) or w.phase.solid_mg+mg!=next.decode_s64(24): return false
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
	state = next
	part.erase("next")
	return _summarize(w)


func _retire_selections(w) -> bool:
	if _captured.is_empty(): return true
	var retired := 0
	var keys := _captured.keys()
	for key in keys:
		if not w.phase._owners.has(key): retired |= int(_captured[key])
	if not retired: return true
	var cmd := _params(w,18)
	cmd.append(retired)
	var next := _evaluate(cmd)
	if not _valid(w,next) or next.decode_s64(24)!=w.phase.solid_mg \
			or next.decode_s64(32)!=state.decode_s64(32): return false
	state = next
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


func measure(w, pose: Transform3D, geometry: Dictionary, token: int, mark: bool, clear: bool) -> Dictionary:
	var bit := _slot(w.phase,token)
	if token and not bit: return {}
	var cmd := _params(w,16)
	_region(cmd,pose,geometry)
	cmd.append_array(PackedFloat64Array([bit,int(mark),int(clear)]))
	var received := _evaluate(cmd)
	var at := received.size()-64
	if at<0: return {}
	if mark or clear:
		var next := received.slice(0,at)
		if not _valid(w,next) or next.decode_s64(24)!=w.phase.solid_mg: return {}
		state = next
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
	state = next
	return _summarize(w)
