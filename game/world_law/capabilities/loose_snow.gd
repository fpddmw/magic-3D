extends RefCounted
## A flat, fixed support sampled by SnowField. One winter stock, one lot.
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
var _cursor := 0
var _dirty := true
var _anchor: Transform3D


func bind(snow: Snow, ledger: Ledger, patch_id: String, source: String, batch: String) -> bool:
	if book or not snow.patches.has(patch_id): return false
	patch = snow.patches[patch_id]
	var support := patch.support.get_ref() as StaticBody3D
	stock = ledger.world(source)
	if not support or not stock or not patch.holder.content.lot.has(batch) \
			or ledger.lot_origin(batch).get("medium_profile")!="water" or patch.holder.content.lot.size()!=1 \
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
	if mass<1 or not incoming.room() or not book.split_lot(source,air,lot,mass): return false
	_serial += 1
	incoming.append_part({"at":at,"velocity":speed,"mg":mass,"radius":width,"seed_id":_serial},_serial)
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
	if wind.is_zero_approx() and aero_fields.is_empty(): return true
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
		var local := wind+wind_at(site)
		var damp := float(cell.get("wet_mg",0))/float(cell.mass_mg)
		var excess := maxf(0.,local.y)+local.slide(Vector3.UP).length()*.36-.38-damp*2.4
		if excess<=0.: continue
		var rate := minf(1.,excess*.56)*dt*cells.size()/scan
		var amount := mini(int(cell.mass_mg),roundi(cell.mass_mg*rate))
		if amount<1: continue
		var lift := Vector3.UP*(.31+minf(1.5,excess))
		if not _send(bed,amount,site,local*.65+lift,CELL*.56): return false
		cell.mass_mg -= amount
		lifted_mg += amount
		_dirty = true
	return true


func advance(dt: float, gravity: Vector3, host = null) -> bool:
	if not book or not is_finite(dt) or dt<=0. or dt>.1 or not gravity.is_finite() \
			or not is_finite(fall_mg_s) or not sky.is_finite() or not wind.is_finite(): return false
	var support := patch.support.get_ref() as StaticBody3D
	if not support or support.global_transform!=_anchor: return false
	if not _emit(dt) or not _entrain(dt): return false
	incoming.wind = wind
	incoming.advance_free(gravity,dt,wind_at if not aero_fields.is_empty() else Callable())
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
		incoming.remove(i,mg)
		if index>=0:
			cell.mass_mg += mg
			_dirty = true
	revision += 1
	return incoming.mass_mg==Flow.total_mg(book.world(air).content.lot)


func publish(bus: Object, dt: float, generation: int, melted_mg: int) -> bool:
	if not bus.publish(&"flow_transfer",{"world_id":air,"phenomenon_id":air,"lot":lot,"medium":"snow",
		"transferred_mg":0,"world_generation":generation,"revision":revision,"bed_y":_offset.y,
		"dt_s":dt,"dispersed":[incoming.snapshot()]}): return false
	if not _dirty and not melted_mg: return true
	var size := 2*_half+1
	var heights := PackedFloat32Array()
	heights.resize(size*size*2)
	var total := 0
	for key: Vector2i in _columns:
		var i := 2*((key.y+_half)*size+key.x+_half)
		var cell: Dictionary = patch.cells[_columns[key]]
		heights[i] = cell.mass_mg/(Snow.CELL_AREA*patch.density)
		heights[i+1] = cell.get("wet_mg",0)/(Snow.CELL_AREA*1.e9)
		total += int(cell.mass_mg)
	if total!=Flow.total_mg(book.world(bed).content.lot): return false
	var edge := (_half+.5)*CELL
	var footprint := {"lower":_offset-Vector3(edge,0.,edge),"pitch":CELL,"shape":Vector2i(size,size),"depths":heights}
	_dirty = false
	return bus.publish(&"surface_deposit",{"world_id":bed,"phenomenon_id":bed,"medium":"snow","mass_mg":total,
		"area_m2":patch.holder.geometry.area_m2,"thickness_m":total/(patch.holder.geometry.area_m2*patch.density),
		"position":_offset,"depth_grid":footprint,"melted_mg":melted_mg})

