extends RefCounted
## First receiver along the swept flight. A roof, pool, film and drain
## compete for the SAME part. Flow leaving a full surface stays accounted.
const Cloud = preload("res://world_law/capabilities/dispersed_liquid.gd")
const Film = preload("res://world_law/capabilities/film_contact.gd")
const Flow = preload("res://world_law/capabilities/material_flow.gd")

var film: Film
var basin := AABB()
var pool := ""
var solid := ""
var drainage := ""
var supports: Array[AABB] = []
var hits: Array[Dictionary] = []
var pool_hits: Array[Dictionary] = []


func settle(flow: Flow, source: String, lot: String, cloud: Cloud) -> bool:
	if cloud.mass_mg == 0: return true
	var top := basin.end.y
	var receiver := flow.ledger.world(pool)
	if not receiver or not flow.ledger.is_alive(pool) or not receiver.components.has("water_cell") \
			or not flow.ledger.is_alive(solid) or not flow.ledger.is_alive(drainage): return false
	var left := maxi(0, receiver.components.water_cell.capacity_mg - Flow.total_mg(receiver.content.lot))
	for i in range(cloud.position.size()-1,-1,-1):
		var p := cloud.position[i]
		var start := cloud.previous[i]
		var d := p-start
		var at := p
		var sink := ""
		var first := INF
		if minf(p.y, start.y) <= film.origin.y:
			first = clampf((film.origin.y-start.y)/d.y, 0., 1.) if d.y != 0. else 0.
			at = start + d*first
			sink = film.receiver
		if basin.has_volume() and p.y <= top and start.y >= top and d.y < 0.:
			var t := (top-start.y)/d.y
			var q := start + d*t
			if t < first and q.x >= basin.position.x and q.x <= basin.end.x \
					and q.z >= basin.position.z and q.z <= basin.end.z:
				at = q
				first = t
				sink = pool
		for box in supports:
			if minf(start.y,p.y) > box.end.y or maxf(start.y,p.y) < box.position.y: continue
			var pt: Variant = box.intersects_segment(start, p)
			if pt == null: continue
			var t := start.distance_to(pt)/maxf(.000001,d.length())
			if t >= first: continue
			first = t
			at = pt
			sink = solid
		if sink.is_empty(): continue
		var amount := cloud.masses[i]
		var footprint := cloud.radii[i]
		var v := cloud.velocity[i]
		var speed := v.length()
		var accepted := 0
		if sink == film.receiver:
			accepted = film.deposit(flow, source, lot, amount, at, footprint, cloud.first_mg[i])
			if accepted < 0: return false
		else:
			accepted = mini(amount, left) if sink == pool else amount
			if accepted and not flow.ledger.split_lot(source, sink, lot, accepted): return false
			if sink == pool: left -= accepted
		if accepted < amount and not flow.ledger.split_lot(source, drainage, lot, amount-accepted): return false
		cloud.remove(i, amount)
		# Impact impulse includes overflow. A receiver only reports the
		# amount it could actually accept as an inventory transfer.
		var hit := {"receiver_id":sink, "position":at, "velocity":v, "mass_mg":amount,
			"accepted_mg":accepted, "footprint_m":footprint,
			"speed_m_s":speed, "impulse_Ns":speed * amount / 1.e6}
		if sink == pool:
			if accepted: flow.refresh_profile(receiver)
			pool_hits.append(hit)
		else: hits.append(hit)
		if sink != film.receiver and accepted:
			flow.publish(source, sink, "material_flow", "material", {"position":at},
				{"lot":lot}, {"transferred_mg":accepted})
		if accepted < amount:
			flow.publish(source, drainage, "material_flow", "material", {"position":at},
				{"lot":lot}, {"transferred_mg":amount-accepted})
	return true
