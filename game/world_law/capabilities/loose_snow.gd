extends RefCounted
## One fixed support and one lot, initially stored or formed in flight.
## A flight is a dispersed share, not a flake. Wind moves the share. The
## renderer may sample it many times or never. Exports stay addressable.
const Snow = preload("res://world_law/capabilities/snow_field.gd")
const Ledger = preload("res://world_law/world_ledger.gd")
const Cloud = preload("res://world_law/capabilities/dispersed_liquid.gd")
const Flow = preload("res://world_law/capabilities/material_flow.gd")
const CELL := Snow.CELL_M
var field: Snow
var book: Ledger
var patch: Dictionary
var stock: Ledger.WorldRecord
var lot := ""
var incoming := Cloud.new()
var bed := ""
var air := ""
var outside := ""
var wind := Vector3.ZERO
## Same entries as HallWorld.aero_fields, or a local study volume.
var aero_fields: Dictionary = {}
var sky := Vector3.ZERO
var radius := 0.
var fall_mg_s := 0.
var lifted_mg := 0
var touched_mg := 0
var contacts := 0
var revision := 0
var _offset := Vector3.ZERO
var _half := 0
var _columns := {}
var _supply := 0.
var _shares := 0.
var _serial := 0
var formed_mg := 0
var _selection := {} # Preserve selection boundaries during in-flight coarsening.
var _cursor := 0
var _dirty := true
var _anchor: Transform3D


func bind(snow: Snow, ledger: Ledger, patch_id: String, source: String, batch: String) -> bool:
	if book or not snow.patches.has(patch_id): return false
	patch = snow.patches[patch_id]
	var support := patch.support.get_ref() as StaticBody3D
	stock = ledger.world(source)
	if not support or not stock or (not patch.holder.content.lot.is_empty() and not patch.holder.content.lot.has(batch)) \
			or ledger.lot_origin(batch).get("medium_profile")!="water" or patch.holder.content.lot.size()>1 \
			or ledger.world(patch_id)!=patch.holder or patch.get("open_supply",false): return false
	_anchor = support.global_transform
	_offset = (_anchor * patch.frame).origin
	for i in patch.cells.size():
		var point: Vector3 = patch.cells[i].point
		if absf(point.y)>.002: return false
		var key := Vector2i((Vector2(point.x,point.z)/CELL).round())
		_half = maxi(_half,maxi(absi(key.x),absi(key.y))+2)
		_columns[key] = i
	if _half>63: return false
	field = snow
	book = ledger
	bed = patch_id
	air = patch_id+"/loft"
	outside = patch_id+"/downwind"
	lot = batch
	if book.world(air) or book.world(outside): return false
	for id in [air,outside]:
		var record := book.create_world(id,stock.origin)
		record.components.medium_profile = "snow"
		record.components.porosity_air = patch.holder.components.porosity_air
	incoming.drag_s = 9.1
	patch.open_supply = true
	sky = _offset + Vector3.UP*1.5
	radius = float(_half-2)*CELL
	return true


func _send(source: String, mass: int, at: Vector3, speed: Vector3, width: float) -> bool:
	if mass<1 or not book.split_lot(source,air,lot,mass): return false
	_serial += 1
	incoming.append_part({"at":at,"velocity":speed,"mg":mass,"radius":width,"seed_id":_serial},_serial)
	return true


func receive(source: String, amount: int, at: Vector3, velocity: Vector3, width: float, keys: Array) -> bool:
	# Use the actual mixed footprint, even on an empty bed. Spreading a
	# single release over several thermal steps need not create a fresh
	# independent trajectory for every instalment.
	var slot := incoming.overlapping(at,velocity,clampf(width*.54,.036,.72*CELL),.67,keys,_selection)
	if slot<0:
		if not _send(source,amount,at,velocity,width): return false
		if not keys.is_empty(): _selection[_serial] = keys.duplicate()
	else:
		if not book.split_lot(source,air,lot,amount): return false
		incoming.gather(slot,amount,at,velocity,width)
	formed_mg += amount
	return true


func _emit(dt: float) -> bool:
	var stock_mg := int(stock.content.lot.get(lot,0))
	if fall_mg_s<=0. or not incoming.room() or not stock_mg:
		_supply = 0.
		return true
	_supply += fall_mg_s*dt
	_shares += Cloud.MAX_BIRTHS_PER_S*.56*dt
	var count := mini(floori(_shares),incoming.room())
	_shares -= count
	for i in count:
		var mg := mini(stock_mg,floori(_supply/(count-i)))
		if mg<1: break
		var p := Cloud.disk(_serial)*radius
		if not _send(stock.world_id,mg,sky+Vector3(p.x,0.,p.y),wind+Vector3.DOWN*.98,radius*.16): return false
		_supply -= mg
		stock_mg -= mg
	return true


func wind_at(point: Vector3) -> Vector3:
	var delta := Vector3.ZERO
	for volume: Dictionary in aero_fields.values():
		var rel: Vector3 = point-volume.center
		var outer: float = volume.radius
		if rel.length_squared()>=outer*outer: continue
		var shear := Vector3.UP.cross(rel)/outer
		var weight := 1.-smoothstep(.32,1.,rel.length()/outer)
		delta += (Vector3(volume.wind_vec)+shear*float(volume.swirl_mps)*2.)*weight
	return delta


func _entrain(dt: float) -> bool:
	if not is_instance_valid(incoming.air_volume) and wind.is_zero_approx() and aero_fields.is_empty(): return true
	# Scan an equal portion of the bed on every step. A calm or a
	# waterlogged column cannot launch a dry snow packet.
	var cells: Array = patch.cells
	var scan := maxi(1,ceili(cells.size()*dt*3.))
	for k in scan:
		if incoming.room()<64: break
		var cell: Dictionary = cells[_cursor]
		_cursor = (_cursor+1)%cells.size()
		if cell.mass_mg<1: continue
		var h: float = cell.mass_mg/(patch.density*Snow.CELL_AREA)
		var site: Vector3 = _offset+cell.point+Vector3.UP*h
		var local: Vector3 = incoming.air_volume.velocity(site) if is_instance_valid(incoming.air_volume) else wind+wind_at(site)
		var damp := float(cell.get("wet_mg",0))/float(cell.mass_mg)
		var excess := maxf(0.,local.y)+local.slide(Vector3.UP).length()*.36-.38-damp*2.4
		if excess<=0.: continue
		var rate := minf(1.,excess*.56)*dt*cells.size()/scan
		var amount := mini(int(cell.mass_mg),roundi(cell.mass_mg*rate))
		if amount<1: continue
		# With a resolved carrier the bed releases mass at rest. Its
		# first (reciprocal) drag impulse is paid in the ordinary flight.
		var v := Vector3.ZERO
		if not is_instance_valid(incoming.air_volume):
			v = local*.65+Vector3.UP*(.31+minf(1.5,excess))
		if not _send(bed,amount,site,v,CELL*.56): return false
		cell.mass_mg -= amount
		lifted_mg += amount
		_dirty = true
	return true


## Saltation on a rough bed redirects a fraction of the initial slip
## upwards. The bed receives the turn. It cannot increase kinetic energy.
func _lift(start: int, dt: float) -> void:
	for i in range(start,incoming.position.size()):
		var speed := incoming.velocity[i]
		var tangent := speed.slide(Vector3.UP)
		var over := tangent.length()*.38+minf(0.,speed.y)
		if over<=0.: continue
		var rise := maxf(0.,speed.y)+over
		var issued := tangent.normalized()*sqrt(maxf(0.,speed.length_squared()-rise*rise))
		issued.y = minf(speed.length(),rise)
		incoming.velocity[i] = issued
		incoming.position[i] = incoming.previous[i]+issued*(.5*dt)


func _barriers() -> bool:
	if not incoming.mass_mg: return true
	var air_field := incoming.air_volume
	var hits: PackedVector4Array = air_field.transmission(incoming.previous,incoming.position)
	if hits.size()!=incoming.position.size(): return false
	for i in hits.size():
		if hits[i].x>=1.: continue
		var p := incoming.previous[i]
		var q := incoming.position[i]
		# Let the actual deposit take the mass on ground contact.
		if hits[i].z>.999 and p.lerp(q,hits[i].x).y<=_offset.y+.0001: continue
		var slip: Array = air_field.retain(p,q,hits[i],incoming.velocity[i])
		incoming.position[i] = slip[0]
		incoming.velocity[i] = slip[1]
	return true


func advance(dt: float, gravity: Vector3, host = null) -> bool:
	if not book or not is_finite(dt) or dt<=0. or dt>.1 or not gravity.is_finite() \
			or not is_finite(fall_mg_s) or not sky.is_finite() or not wind.is_finite(): return false
	var support := patch.support.get_ref() as StaticBody3D
	if not support or support.global_transform!=_anchor: return false
	if not _emit(dt): return false
	var resting := incoming.position.size()
	if not _entrain(dt): return false
	incoming.wind = wind
	incoming.advance_free(gravity,dt,wind_at if not is_instance_valid(incoming.air_volume) and not aero_fields.is_empty() else Callable())
	if is_instance_valid(incoming.air_volume):
		_lift(resting,dt)
		if not _barriers(): return false
	touched_mg = 0
	if host and host.quadrature and host.phase and host.phase.solid_mg and incoming.mass_mg:
		var hits: PackedVector3Array = host.quadrature.sweep(host,incoming.previous,incoming.position)
		if hits.size()!=3*incoming.position.size(): return false
		for i in incoming.position.size():
			var normal := hits[i*3+1]
			if normal.is_zero_approx(): continue
			var surface := hits[i*3+2]
			var tangent := (incoming.velocity[i]-surface).slide(normal)
			incoming.velocity[i] = surface+tangent*exp(-dt*(1.2+12.*smoothstep(.55,.98,normal.y)))
			incoming.position[i] = hits[i*3]+normal*.0006
			if incoming.position[i].y<_offset.y: incoming.velocity[i].y = minf(0.,incoming.velocity[i].y)
			touched_mg += incoming.masses[i]
			contacts += 1
	for i in range(incoming.position.size()-1,-1,-1):
		var at := incoming.position[i]-_offset
		var key := Vector2i((Vector2(at.x,at.z)/CELL).round())
		var index := int(_columns.get(key,-1))
		var cell: Dictionary = patch.cells[index] if index>=0 else {}
		var top: float = cell.get("mass_mg",0)/(Snow.CELL_AREA*patch.density)
		if at.y>top or incoming.velocity[i].y>0.: continue
		var mg := incoming.masses[i]
		if not book.split_lot(air,bed if index>=0 else outside,lot,mg): return false
		_selection.erase(incoming.serials[i])
		if index>=0: _deposit(at,incoming.radii[i],mg,cell)
		incoming.remove(i,mg)
	revision += 1
	return incoming.mass_mg==Flow.total_mg(book.world(air).content.lot) and incoming.contribute_kg(Vector3.BACK)


## Integrate a moving footprint against the static support. Linear
## reconstruction for sub-cell contacts, compact falloff for wider ones.
func _deposit(at: Vector3, width: float, amount: int, center: Dictionary) -> void:
	var uv := Vector2(at.x,at.z)/CELL
	var reach := sqrt(1.+pow(width/CELL,2.))
	var lo := Vector2i((uv-Vector2.ONE*reach).ceil()).max(-Vector2i.ONE*_half)
	var hi := Vector2i((uv+Vector2.ONE*reach).floor()).min(Vector2i.ONE*_half)
	var parts := []
	var weight := 0.
	for x in range(lo.x,hi.x+1):
		for z in range(lo.y,hi.y+1):
			var key := Vector2i(x,z)
			if not _columns.has(key): continue
			var offset := (Vector2(key)-uv).abs()/reach
			var share := maxf(0.,1.-offset.x)*maxf(0.,1.-offset.y)
			if share<=0.: continue
			weight += share
			parts.append([patch.cells[_columns[key]],share])
	for part in parts:
		if amount<=0: break
		var delta := clampi(roundi(amount*part[1]/weight),0,amount)
		part[0].mass_mg += delta
		amount -= delta
		weight -= part[1]
	center.mass_mg += amount
	_dirty = true


## wet_mg and glaze_mg locate a host film, never issue another lot.
## Wetting, drainage and reheating all change which part can blow away.
func sync_film() -> void:
	if not patch.get("wettable",false): return
	var host := book.world(patch.host_id)
	var liquid := Flow.liquid_film_mg(host)
	var frozen := Flow.wet_mass_mg(host)-liquid
	if liquid==patch.get("last_wet",-1) and frozen==patch.get("last_ice",-1): return
	for pair in [["wet_mg",liquid],["glaze_mg",frozen]]:
		var total := 0
		for cell in patch.cells: total += int(cell.get(pair[0],0))
		var left := int(pair[1])
		if left>=total: continue
		for cell in patch.cells:
			var old := int(cell.get(pair[0],0))
			if old<=0: continue
			var keep := roundi(float(left)*old/total)
			cell[pair[0]] = keep
			total -= old
			left -= keep
	patch.last_wet = liquid
	patch.last_ice = frozen
	_dirty = true


func exchange_film(flow: Flow, account: Ledger.AccountRecord, operation: String, center: Vector3,
		reach: float, signed_uj: int) -> int:
	if not patch.get("wettable",false) or signed_uj==0: return 0
	const Phase = preload("res://world_law/capabilities/phase_change.gd")
	sync_film()
	var src := "wet_mg" if signed_uj<0 else "glaze_mg"
	var dst := "glaze_mg" if signed_uj<0 else "wet_mg"
	var total := 0
	var cells := []
	for cell in patch.cells:
		var share := int(cell.get(src,0))
		if share and center.distance_squared_to(_offset+cell.point)<=reach*reach:
			cells.append(cell)
			total += share
	if not total: return 0
	var budget := mini(absi(signed_uj),total*Snow.FUSION_UJ_PER_MG)*signi(signed_uj)
	var result := Phase.apply_thermal_flux(flow,patch.host_id,account.account_id,operation,budget,center,reach)
	var left := absi(int(result.delta_ice_mg))
	if left==0: return 0
	for cell in cells:
		var old := int(cell[src])
		var moved := roundi(float(left)*old/total)
		cell[src] -= moved
		cell[dst] = int(cell.get(dst,0))+moved
		total -= old
		left -= moved
	_dirty = true
	return int(result.spent_micro_J)


func publish(bus: Object, dt: float, generation: int, melted_mg: int) -> bool:
	if not bus.publish(&"flow_transfer",{"world_id":air,"phenomenon_id":air,"lot":lot,"medium":"snow",
		"transferred_mg":0,"world_generation":generation,"revision":revision,"bed_y":_offset.y,
		"dt_s":dt,"dispersed":[incoming.snapshot()]}): return false
	if not _dirty and not melted_mg: return true
	var size := 2*_half+1
	var heights := PackedFloat32Array()
	heights.resize(size*size*4)
	var total := 0
	for key: Vector2i in _columns:
		var i := 4*((key.y+_half)*size+key.x+_half)
		var cell: Dictionary = patch.cells[_columns[key]]
		heights[i] = cell.mass_mg/(Snow.CELL_AREA*patch.density)
		heights[i+1] = cell.get("wet_mg",0)/(Snow.CELL_AREA*1.e9)
		heights[i+2] = cell.get("glaze_mg",0)/(Snow.CELL_AREA*Snow.ICE_DENSITY)
		total += int(cell.mass_mg)
	if total!=Flow.total_mg(book.world(bed).content.lot): return false
	var edge := (_half+.5)*CELL
	var footprint := {"lower":_offset-Vector3(edge,0.,edge),"pitch":CELL,"shape":Vector2i(size,size),"depths":heights,"channels":4}
	_dirty = false
	return bus.publish(&"surface_deposit",{"world_id":bed,"phenomenon_id":bed,"medium":"snow","mass_mg":total,
		"area_m2":patch.holder.geometry.area_m2,"thickness_m":total/(patch.holder.geometry.area_m2*patch.density),
		"position":_offset,"depth_grid":footprint,"melted_mg":melted_mg})

