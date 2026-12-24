extends RefCounted
## Only author the site's inventory, thermal reservoir and weather inputs.
## The support, transfers, suspended mass and melt live in the shared world.
const Snow = preload("res://world_law/capabilities/snow_field.gd")
const Drift = preload("res://world_law/capabilities/loose_snow.gd")
const Ledger = preload("res://world_law/world_ledger.gd")
const Phase = preload("res://world_law/capabilities/phase_change.gd")
const STOCK := "winter"
const LOT := "winter/0"
var drift := Drift.new()
var snow := Snow.new()
var settings: Dictionary
var heat: Ledger.AccountRecord
var power := 0.
var fall := 1.
var gust := 0.
var local_enabled := true
var thaw := 0.
var melted := 0
var cooling := 0.
var sink: Ledger.AccountRecord
var face := {}
var chill := 0.
var reheat := 0.


func expose(bench,shape: CollisionShape3D) -> bool:
	if not (shape.shape is BoxShape3D) or not (shape.get_parent() is StaticBody3D): return false
	var body := shape.get_parent() as StaticBody3D
	var book: Ledger = bench.flow.ledger
	var host := book.record_for_body(body)
	if not host: host = book.create_world(ChannelReceipt.body_id(body),"support",body)
	if not host or not sink: return false
	var size: Vector3 = shape.shape.size
	var surface: Dictionary = host.components.get_or_add("surface",{})
	surface.area_m2 = 2.*(size.x*size.y+size.y*size.z+size.z*size.x)
	surface.contacts = {}
	surface.revision = 0
	var id := host.world_id+"/sink"
	var reserve := roundi(settings.get("cold_j",0.)*1.e6)
	if not book.open_account(id,"thermal_J",reserve): return false
	face = {"frame":shape.global_transform,"half":size*.5,"id":host.world_id,"sink":id,
		"cold":reserve>0,"surface":surface}
	bench.water.phase.air.collectors.append(face)
	if settings.get("dry_trace",false):
		Phase.apply_thermal_flux(bench.flow,host.world_id,id,"trace",-reserve,shape.global_position,.5)
	return true


static func point(x: Array) -> Vector3:
	return Vector3(x[0],x[1],x[2])


func open(bench, source: Dictionary) -> bool:
	settings = source
	var book: Ledger = bench.flow.ledger
	var local := bool(source.get("condensate",false))
	var stock := book.world(bench.water.world_id) if local else book.create_world(STOCK,"weather")
	var batch: String = bench.water.lot if local else LOT
	var initial := roundi(source.ground_kg*1.e6)
	var total := initial+roundi(source.reserve_kg*1.e6)
	if not stock or initial<0: return false
	if local:
		if total or source.fall_kg_s: return false
	else:
		if not book.issue_lot(STOCK,LOT,"water",total): return false
		stock.components.medium_profile = "snow"
	var placed := snow.deposit_precipitated(book,bench.get_world_3d().direct_space_state,[stock.world_id],
		point(source.center),source.radius_m,initial,source.porosity,[],point(source.get("stock_wind",source.wind)),source.get("spread",1.9),initial==0)
	if placed.is_empty() or not drift.bind(snow,book,placed.world_id,stock.world_id,batch): return false
	if source.get("wettable",false):
		if not drift.patch.has("host_id"): return false
		drift.patch.wettable = true
		var host := book.world(drift.patch.host_id)
		host.components.surface.snow_only = false
		host.components.surface.area_m2 = drift.patch.holder.geometry.area_m2
		sink = book.open_account("winter/sink","thermal_J",roundi(source.reserve_j*1.e6))
	if local: bench.water.phase.air.snow = drift
	drift.incoming.air_volume = bench.air
	drift.wind = point(source.wind)
	drift.sky = point(source.sky)
	power = source.get("heater_w",0.)
	heat = book.open_account("winter/heat","thermal_J",roundi(source.get("reserve_j",0.)*1.e6))
	return heat!=null


func step(bench, dt: float) -> bool:
	if face and bench.thermal_enabled and (chill>0. or reheat>0.):
		var cooling_face := chill>0.
		var energy := floori(power*(reheat if not cooling_face else -chill)*dt*1.e6)
		var at: Vector3 = bench.sink.global_position if cooling_face else bench.heater.global_position
		var spent := Phase.exchange_contacts(bench.water,face,sink if cooling_face else heat,energy,at,settings.heater_range_m)
		if spent<0: return false
	drift.aero_fields.clear()
	if local_enabled and gust>0.:
		drift.aero_fields["local"] = {"center":bench.focus.global_position,"radius":settings.reach_m,
			"wind_vec":point(settings.local_wind)*gust,"swirl_mps":settings.swirl_mps*gust}
	drift.fall_mg_s = settings.fall_kg_s*1.e6*fall
	if not drift.advance(dt,bench.water.gravity,bench.water): return false
	var budget := floori(power*thaw*dt*1.e6)
	var delta := 0
	if sink and bench.thermal_enabled and cooling>0.:
		drift.exchange_film(bench.flow,sink,"cool/%d"%drift.revision,bench.sink.global_position,
			settings.heater_range_m,-floori(power*cooling*dt*1.e6))
	if bench.thermal_enabled and budget>0 and heat.available_micro>0:
		for result: Dictionary in snow.melt(bench.flow.ledger,heat,"melt/%d"%drift.revision,
				bench.heater.global_position,settings.heater_range_m,budget,Snow.FUSION_UJ_PER_MG):
			delta += int(result.melted_mg)
		if sink:
			budget -= delta*Snow.FUSION_UJ_PER_MG
			drift.exchange_film(bench.flow,heat,"warm/%d"%drift.revision,bench.heater.global_position,
				settings.heater_range_m,budget)
	drift.sync_film()
	melted += delta
	return drift.publish(bench.bus,dt,bench.water.generation,delta)

