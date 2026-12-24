extends RefCounted
## Finite sources queue extensive quantities. Ambient ignition, mixing and
## heat exchange continue after all casts stop. One per coupled AirVolume.
const Q = preload("res://world_law/capabilities/parcel_quadrature.gd")
const GAS = preload("res://data/magic_v0_5/flow/mixture_contract.json")
const TARIFF = preload("res://data/magic_v0_5/flow/tariff.json")
var _grants := {}
const KEYS := [&"direct_j",&"extracted_j",&"reaction_j",&"char_j",&"radiated_out_j",&"lost_j",
	&"fed_mg",&"burned_mg",&"water_mg",&"latent_j",&"reference_j",
	&"fuel_mg",&"soot_mg",&"heat_j",&"steam_mg",&"ventilation",
	&"peak_k",&"peak_w",&"settled_mg",&"ember_mg",&"ember_j",&"vent_mg",&"loss_j",&"vent_fuel_mg",
	&"live_j",&"released_j"]
var _loads: Array = []
var _leases: Array[WeakRef] = []
var outside := 1.
var initial := 1.
var mixing := .006
var observed := {}
var _air: WeakRef
var _flow
const ENTRY := 10
const EXCITE := 1
const RESERVE := 2
const CREATE := 4
var _entries := PackedFloat64Array()
var _offers: Array[Dictionary] = []
var _conditional := 0
var _last := 0
var _products := ""
var _material := {}
var _pending: Array[Dictionary] = []
var _report := {}


func bind(air,flow) -> bool:
	if _air or not air.current() or air.reaction or not flow or flow.ledger!=air.ledger: return false
	_flow = flow
	_products = air.world_id+"/effluent"
	if not air.ledger.create_world(_products,"world"): return false
	_air = weakref(air)
	air.reaction = self
	return true


## The selector addresses the hosting domain, not a particular flame.
## Each admitted delivery requests exactly one kind of permission.
func delivery_channel(op: Dictionary) -> String:
	if op.ability=="metered_dispersion": return "flame" if op.has("power_w") else "volatile"
	return "excitation" if op.get("transfer")=="excitation" else op.direction


## Named grants are independent. Multiple energy grants may refer to the
## same finite wallet without giving its owner access to another channel.
func authorize(actor: String,mana: String,rights: Dictionary) -> bool:
	var air = _air.get_ref()
	if not air or not air.current() or actor.is_empty() or _grants.has(actor): return false
	var book = air.ledger
	if not book.account(mana) or book.account(mana).unit!="mana" or rights.is_empty(): return false
	var channels := rights.duplicate()
	for key in channels:
		var id = channels[key]
		match key:
			"supply","extract","excitation","flame":
				if not id is String or not book.account(id) or book.account(id).unit!="thermal_J": return false
			"volatile","control":
				if not id is bool or not id: return false
			_: return false
	if channels.has("volatile"):
		var lot: String = air.world_id+"/volatile/"+actor
		if not book.reserve_creation_lot(air.world_id,lot,"volatile",mana,int(TARIFF.data.creation_micro_per_mg)):
			return false
		channels.volatile=lot
	_grants[actor] = {"mana":mana,"channels":channels}
	return true


func allows(actor: String,channel: String) -> bool:
	return _grants.has(actor) and _grants[actor].channels.has(channel)


func permitted(actor: String,mana: String,ticket: Dictionary) -> bool:
	var air = _air.get_ref()
	return air and air.current() and _grants.get(actor,{}).get("mana")==mana and ticket.get("actor")==actor \
			and air.ledger.control_ticket(air.world_id)==ticket


func contains(points: PackedVector3Array,radius: float,velocity: Vector3) -> bool:
	if points.is_empty() or _entries.size()+points.size()*ENTRY>ENTRY*512: return false
	for p in points:
		if not accepts(p,radius,velocity): return false
	return true


func _distribute(points: PackedVector3Array,radius: float,velocity: Vector3,uj: int,mg: int,
		cumulative := PackedFloat64Array([1.]),flags := 0) -> void:
	var n := points.size()
	var prev_q := 0
	var prev_m := 0
	for k in n:
		var q := roundi(float(uj)*cumulative[k])
		var m := roundi(float(mg)*cumulative[k])
		if q!=prev_q or m!=prev_m:
			Q._put(_entries,points[k])
			_entries.append_array(PackedFloat64Array([radius,(q-prev_q)*1.e-6,m-prev_m]))
			Q._put(_entries,velocity)
			_entries.append(flags)
		prev_q=q
		prev_m=m


func accept(job: Dictionary,r,node: Dictionary) -> bool:
	var air = _air.get_ref()
	if not permitted(r._actor,r._mana_id,job.ticket) or not contains(job.measure.points,job.measure.radius,job.v): return false
	if not allows(r._actor,job.channel): return false
	var grant: Dictionary = _grants[r._actor].channels
	var flags := 0
	if job.channel=="volatile":
		if job.uj!=0 or job.mg<=0 or not r.issue_flow(node,air.world_id,grant.volatile,job.mg): return false
		if not air.ledger.split_lot(air.world_id,_products,grant.volatile,job.mg): return false
	else:
		if job.mg or not job.uj or (job.uj<0)!=(job.channel=="extract") or job.channel=="control": return false
		var wallet = air.ledger.account(grant[job.channel])
		var key := "%s/%s/energy/%d" % [r.cast_id,node.id,air.step]
		if not wallet.spend(key,"thermal_J",absi(job.uj)): return false
		if job.channel=="flame": flags=CREATE
		elif job.channel=="excitation": flags=EXCITE
	_distribute(job.measure.points,job.measure.radius,job.v,job.uj,job.mg,job.measure.cumulative,flags)
	return true


## Reuse the normal exchange kernel. Its input is a finite credited
## effect instead of another withdrawal from the original energy account.
func release_share(share,actor: String,mana: String,ticket: Dictionary,measure,uj: int,excite: bool) -> bool:
	if not permitted(actor,mana,ticket) or not allows(actor,"excitation" if excite else "supply") or uj<=0 \
			or not contains(measure.points,measure.radius,Vector3.ZERO): return false
	if not share.reserve(_air.get_ref(),actor,ticket,"thermal_J",uj): return false
	var first := _entries.size()
	_distribute(measure.points,measure.radius,Vector3.ZERO,uj,0,measure.cumulative,RESERVE | (EXCITE if excite else 0))
	_offers.append({"owner":share,"first":first,"end":_entries.size(),"offered":uj})
	_conditional+=(_entries.size()-first)/ENTRY
	return true


## Port for metered energy or issued mass. The live address, issuer and
## account are checked before a source is admitted to a world interval.
func accepts(p: Vector3,radius: float,velocity: Vector3) -> bool:
	var air = _air.get_ref()
	return air and air.current() and air.bounds.has_point(p) and p.is_finite() and radius>=.002 \
		and radius<=10. and velocity.is_finite() and velocity.length()<=120. and _entries.size()<ENTRY*512


## Conventional inlet. Only actual stored heat or existing compatible
## lots can enter here. Created gas requires the admitted runner above.
func deliver(p: Vector3,radius: float,uj: int,mg: int,v: Vector3,origin: String,account: String,
		operation: String,lot := "") -> bool:
	if not accepts(p,radius,v) or absi(uj)>10_000_000_000_000 or mg<0 or mg>1_000_000 or (uj!=0)==(mg!=0): return false
	var book = _air.get_ref().ledger
	if not book.is_alive(origin): return false
	if mg:
		if book.lot_origin(lot).get("medium_profile")!="volatile" or not book.split_lot(origin,_products,lot,mg): return false
	else:
		var wallet = book.account(account)
		if not wallet or wallet.unit!="thermal_J" or operation.is_empty() or wallet.transaction(operation) \
				or not wallet.spend(operation,"thermal_J",absi(uj)): return false
	_distribute(PackedVector3Array([p]),radius,v,uj,mg)
	return true


## Membership belongs to a paid motion occurrence. No geometric feature
## ID is followed. A weak lease keeps a closed input from re-acquiring.
func motion_permitted(actor: String,mana: String) -> bool:
	var grant: Dictionary = _grants.get(actor,{})
	return grant.get("mana")==mana and allows(actor,"control")


func queue_load(request) -> void:
	_loads.append(request)


func _slot(owner: RefCounted) -> int:
	if not owner: return 0
	var free_slot := _leases.size()
	for i in _leases.size():
		var current = _leases[i].get_ref()
		if current==owner: return i+1
		if not current: free_slot=i
	if free_slot>=32: return -1
	if free_slot==_leases.size(): _leases.append(weakref(owner))
	else: _leases[free_slot]=weakref(owner)
	return 33+free_slot


func advance_air() -> bool:
	var air = _air.get_ref()
	var call := PackedFloat64Array([32.,0.])
	if not pack(call,[]): return false
	var data: PackedByteArray = air.solver.call(&"together",[],call.to_byte_array())
	if not audit([],[],data,0,PackedInt64Array()): return false
	var accepted: PackedByteArray = air.solver.call(&"together",[],PackedFloat64Array([33.,0.]).to_byte_array())
	if accepted.size()!=1: return false
	return commit([])


func pack(call: PackedFloat64Array,members: Array) -> bool:
	var air = _air.get_ref()
	if not air.current() or air.step==_last or not air.ledger.world(_products): return false
	call.append_array(PackedFloat64Array([GAS.data.volatile_j_kg,outside,initial,mixing]))
	for m in members:
		var law = m.solid_law()
		var wet: float = m.bound_moisture if not m.phase else 0.
		call.append_array(PackedFloat64Array([law.fuel_fraction,law.carbon_yield,law.decomposition_k,
				law.mass_flux_kg_m2_s,wet]))
		# Steam leaving each mobile inventory stays in its own history.
		# Bound moisture of dry stock is part of its admitted opening mass.
		var phase = m.phase
		if phase and phase.law.can_vaporize:
			if not phase.air.current(m): return false
			call.append_array(PackedFloat64Array([phase._hot,phase.law.vaporization_j_kg,
				phase.air.TRANSFER_LIMIT]))
		else: call.append_array(PackedFloat64Array([0.,0.,0.]))
	call.append(_entries.size()/ENTRY)
	call.append_array(_entries)
	if _loads.size()>32: return false
	var head := call.size()
	call.append_array(PackedFloat64Array([0,0,_loads.size()]))
	for request in _loads:
		var s: Dictionary = request.sample
		if not air.valid_load(request,air.interval) or not motion_permitted(s.actor,request.account): return false
		if not s.has("slot"): s.slot = _slot(s.get("lease"))
		if s.slot<0: return false
		call.append(s.slot)
		call.append_array(request.packet)
	var mask := 0
	for i in _leases.size():
		if _leases[i].get_ref(): mask |= 1<<i
	call[head]=mask&65535
	call[head+1]=mask>>16
	return true


func audit(members: Array, packets: Array[PackedByteArray], data: PackedByteArray,
		at: int,exported: PackedInt64Array,boiled_mg := PackedInt64Array()) -> bool:
	if boiled_mg.size()!=members.size() or data.size()!=at+members.size()*48+KEYS.size()*8+36*_loads.size()+_conditional: return false
	_pending.clear()
	for i in members.size():
		var m = members[i]
		var row := {"expelled_mg":data.decode_s64(at),"signed_micro_J":data.decode_s64(at+8),
			"released_mg":data.decode_s64(at+16),"char_mg":data.decode_s64(at+24),
			"drying_mg":data.decode_s64(at+32),"raw_mg":data.decode_s64(at+40)}
		at+=48
		var moved := boiled_mg[i]
		if row.expelled_mg<0 or row.expelled_mg+moved!=m.mass_mg-packets[i].decode_s64(16) or \
				(row.expelled_mg>0 and (m.phase or m.solid_law().fuel_fraction<=0. or not m.current())): return false
		if row.expelled_mg and not m.flow.ledger.can_split_lot(m.world_id,_products,m.lot,row.expelled_mg):
			return false
		exported[i]-=row.signed_micro_J
		_pending.append(row)
	_report = {}
	for key in KEYS:
		var value := data.decode_double(at)
		if not is_finite(value): return false
		_report[key]=value
		at+=8
	if _loads:
		var impulses := data.slice(at,at+36*_loads.size()).to_float32_array()
		var air = _air.get_ref()
		for i in _loads.size():
			if not air.read_load(_loads[i],impulses,9*i): return false
		at+=36*_loads.size()
	# The receipt has one bit-valued byte per conditional site. Reuse the
	# integral microjoules supplied to the solver, even for partial cover.
	for offer in _offers:
		var delivered := 0
		for k in range(offer.first,offer.end,ENTRY):
			if data[at]>1: return false
			if data[at]: delivered+=roundi(_entries[k+4]*1.e6)
			at+=1
		if delivered<0 or delivered>offer.offered: return false
		offer.delivered=delivered
	var mass_delta: float = _report.vent_mg+_report.settled_mg-_report.fed_mg
	var de: float = _report.loss_j+_report.radiated_out_j+_report.lost_j+_report.extracted_j+_report.latent_j \
			+_report.reference_j-_report.direct_j-_report.reaction_j-_report.char_j
	for row in _pending:
		mass_delta -= row.expelled_mg
		de += row.signed_micro_J*1.e-6
	for name in [&"fuel_mg",&"steam_mg",&"soot_mg",&"ember_mg"]:
		mass_delta += _report[name]-observed.get(name,0.)
	for name in [&"heat_j",&"ember_j",&"live_j"]:
		de += _report[name]-observed.get(name,0.)
	_report.residual_mg = mass_delta
	_report.residual_j = de
	return true


func commit(members: Array) -> bool:
	var air = _air.get_ref()
	_last = air.step
	_entries.clear()
	observed = _report
	_material.clear()
	for i in members.size():
		var m = members[i]
		var row := _pending[i]
		if row.expelled_mg:
			var ok: bool = air.ledger.split_lot(m.world_id,_products,m.lot,row.expelled_mg)
			assert(ok)
			m.mass_mg-=row.expelled_mg
			var thermal: Dictionary = air.ledger.world(m.world_id).components.thermal
			thermal.heat_capacity_J_per_K = m.solid_law().solid_specific_j_kg_k*m.mass_mg*1.e-6
		if row.signed_micro_J!=0 or row.expelled_mg:
			m.flow.publish(air.world_id,m.world_id,"gas_exchange","thermal",{},{"outlet":_products},row)
		_material[m.world_id]=row
	observed.materials = _material.duplicate()
	for request in _loads: request.settle()
	_loads.clear()
	for offer in _offers: offer.owner.settle_energy(air,offer.delivered)
	_offers.clear()
	_conditional=0
	if not air.settle_draws(): return false
	if observed.reaction_j or observed.char_j or observed.direct_j or observed.fed_mg or observed.extracted_j or observed.released_j:
		_flow.publish(air.world_id,_products,"local_release","thermal",{},
				{"air_step":air.step},observed)
	return true


func sample() -> PackedByteArray:
	var air = _air.get_ref()
	if not air or air.step!=_last or not _last: return PackedByteArray()
	return air.solver.call(&"together",[],PackedFloat64Array([31,0]).to_byte_array())


## Optional unfiltered observation of the committed stock. Two vec4 per
## portion: position / remaining J, velocity / carries any one-shot lease.
func motion_sample() -> PackedByteArray:
	var air = _air.get_ref()
	if not air or air.step!=_last or not _last: return PackedByteArray()
	return air.solver.call(&"together",[],PackedFloat64Array([31,0,1]).to_byte_array())


## Per-cell spans of releases before stock compaction, not a new receipt.
## Empty on a dark step. Shares the dense field's x-fast ordering.
func release_sample() -> PackedByteArray:
	var air = _air.get_ref()
	if not air or air.step!=_last or not _last: return PackedByteArray()
	return air.solver.call(&"together",[],PackedFloat64Array([31,0,2]).to_byte_array())


func publish(bus,dt: float) -> bool:
	var air = _air.get_ref()
	var raw := sample()
	if raw.size()<4: return false
	var n: Vector3 = (air.bounds.size/air.h).round()
	var end := raw.size()-4
	var lights := int(n.x*n.y*n.z)*64
	var bits := end-raw.decode_u32(end)*32
	if bits<lights: return false
	return bus.publish(&"gas_release",{"world_id":air.world_id,"world_generation":air.pin.generation,
		"bounds":air.bounds,"ground":air.ground,"pitch":air.h,"step":_last,"dt":dt,"field":raw.slice(0,lights),
		"thermal_j":observed.heat_j,"soot_mg":observed.soot_mg,"steam_mg":observed.steam_mg,
		"peak_m_s":air.observed.get("peak_m_s",1.),
		"emissions":release_sample(),"lights":raw.slice(lights,bits),"fragments":raw.slice(bits,end)})
