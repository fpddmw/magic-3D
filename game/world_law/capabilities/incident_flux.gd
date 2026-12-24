extends "res://world_law/capabilities/water_inlet.gd"
## A distributed source of physical parcels already moving through the
## world. The inlet holds only material in flight, not its upstream reserve.
const Cloud = preload("res://world_law/capabilities/dispersed_liquid.gd")
var airborne := Cloud.new()
var upstream: Ledger.WorldRecord
var _reserve_pin: Dictionary
var _site_pin: Dictionary
var batch := ""
var radius_m := 0.
var rate_mm_h := 0.
var initial_velocity := Vector3(0., -6.2, 0.)
var _residue := 0.
var _sample_phase := 0.
var _serial := 0
var released_mg := 0


func connect_supply(reservoir: Ledger.WorldRecord, lot: String, footprint_radius_m: float) -> bool:
	if upstream or not reservoir or not is_finite(footprint_radius_m) or footprint_radius_m <= 0. \
			or reservoir == holder or flow.ledger.world(reservoir.world_id) != reservoir \
			or flow.ledger.lot_origin(lot).get("medium_profile") != "water": return false
	_reserve_pin = flow.ledger.world_address(reservoir.world_id)
	_site_pin = flow.ledger.world_address(holder.world_id)
	if _reserve_pin.is_empty() or _site_pin.is_empty(): return false
	upstream = reservoir
	batch = lot
	radius_m = footprint_radius_m
	return true


func allows_flow(book: Ledger, key: String, lot: String, right: String) -> bool:
	return book == flow.ledger and holder.world_id == key and holder == book.world(key) \
		and right == "intercept" and book.is_alive(key) and lot == batch and current()


func current() -> bool:
	return upstream and flow.ledger.world(upstream.world_id) == upstream \
		and flow.ledger.live_body(_reserve_pin) != null and flow.ledger.live_body(_site_pin) != null \
		and Flow.total_mg(holder.content.lot) == airborne.mass_mg and flow.liquid_mg(holder, batch) == airborne.mass_mg


func emit(dt: float, density: float) -> bool:
	if not current() or not is_finite(rate_mm_h) or rate_mm_h < 0. or not initial_velocity.is_finite() \
			or dt <= 0. or dt > .1 or not is_finite(dt) or not is_finite(density) or density <= 0. \
			or not is_instance_valid(holder.engine_binding): return false
	var stock := flow.liquid_mg(upstream, batch)
	if not stock or not rate_mm_h or not airborne.room(): return true
	# Horizontal mm/h multiplied by m² gives litres/hour. Do not infer
	# reservoir draw from the density or number of visible drops.
	var rate := rate_mm_h * PI * radius_m * radius_m * density * (1000. / 3600.)
	var request := _residue + rate * dt
	var amount := mini(stock, _headroom(floori(request + 1.e-7)))
	_residue = maxf(0., request - floori(request + 1.e-7))
	if amount <= 0: return true
	var origin: Vector3 = holder.engine_binding.global_position
	if not origin.is_finite() or not flow.ledger.split_lot(upstream.world_id, holder.world_id, batch, amount):
		return false
	released_mg += amount
	# A footprint larger than a wind cell cannot resolve both sides
	# of a shear layer. Refine the incident quadrature, with unchanged
	# paid inflow and a fixed number of in-flight rows. Reserve room
	# for slow, recirculating parcels; never retire an old one early.
	var frequency := Cloud.MAX_BIRTHS_PER_S
	if is_instance_valid(airborne.air_volume):
		var pitch: float = airborne.air_volume.h
		var refinement := clampf(2.*radius_m*Cloud.FOOTPRINT_SCALE/pitch,1.,3.)
		var headroom := smoothstep(.12,.38,float(airborne.room())/Cloud.LIMIT)
		frequency *= lerpf(1.,refinement,headroom)
	_sample_phase += frequency * dt
	var count := mini(mini(airborne.room(), amount), maxi(1, floori(_sample_phase + 1.e-7)))
	_sample_phase = maxf(0., _sample_phase - floori(_sample_phase + 1.e-7))
	var left := amount
	for i in count:
		var disc := Cloud.disk(_serial) * radius_m
		var offset := dt * ((i + .5) / count)
		var p := origin + Vector3(disc.x, 0., disc.y)
		var mg := ceili(float(left) / (count-i))
		_serial += 1
		airborne.append_part({"at": p, "delay": offset, "velocity": initial_velocity,
			"mg": mg, "radius": radius_m * Cloud.FOOTPRINT_SCALE, "seed_id": 2 * _serial}, _serial)
		left -= mg
	flow.publish(holder.world_id, holder.world_id, "material_flow", "material",
		{"position": origin}, {"source_id": upstream.world_id, "lot": batch}, {"transferred_mg": amount})
	return current()


func advance(gravity: Vector3, dt: float) -> void:
	airborne.advance_free(gravity, dt)
