extends RefCounted
## Only author the site's inventory, thermal reservoir and weather inputs.
## The support, transfers, suspended mass and melt live in the shared world.
const Snow = preload("res://world_law/capabilities/snow_field.gd")
const Drift = preload("res://world_law/capabilities/loose_snow.gd")
const Ledger = preload("res://world_law/world_ledger.gd")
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


static func point(x: Array) -> Vector3:
	return Vector3(x[0],x[1],x[2])


func open(bench, source: Dictionary) -> bool:
	settings = source
	var book: Ledger = bench.flow.ledger
	var stock := book.create_world(STOCK,"weather")
	var initial := roundi(source.ground_kg*1.e6)
	var total := initial+roundi(source.reserve_kg*1.e6)
	if not stock or initial<1 or not book.issue_lot(STOCK,LOT,"water",total): return false
	stock.components.medium_profile = "snow"
	var placed := snow.deposit_precipitated(book,bench.get_world_3d().direct_space_state,[STOCK],
		point(source.center),source.radius_m,initial,source.porosity,[],point(source.get("stock_wind",source.wind)),source.get("spread",1.9))
	if placed.is_empty() or not drift.bind(snow,book,placed.world_id,STOCK,LOT): return false
	drift.wind = point(source.wind)
	drift.sky = point(source.sky)
	power = source.get("heater_w",0.)
	heat = book.open_account("winter/heat","thermal_J",roundi(source.get("reserve_j",0.)*1.e6))
	return heat!=null


func step(bench, dt: float) -> bool:
	drift.aero_fields.clear()
	if local_enabled and gust>0.:
		drift.aero_fields["local"] = {"center":bench.focus.global_position,"radius":settings.reach_m,
			"wind_vec":point(settings.local_wind)*gust,"swirl_mps":settings.swirl_mps*gust}
	drift.fall_mg_s = settings.fall_kg_s*1.e6*fall
	if not drift.advance(dt,bench.water.gravity,bench.water): return false
	var budget := floori(power*thaw*dt*1.e6)
	var delta := 0
	if bench.thermal_enabled and budget>0 and heat.available_micro>0:
		for result: Dictionary in snow.melt(bench.flow.ledger,heat,"melt/%d"%drift.revision,
				bench.heater.global_position,settings.heater_range_m,budget,Snow.FUSION_UJ_PER_MG):
			delta += int(result.melted_mg)
	melted += delta
	return drift.publish(bench.bus,dt,bench.water.generation,delta)

