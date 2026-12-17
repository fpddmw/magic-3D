extends RefCounted
## Distribution of the ledger's surface.water share on a fixed, planar bed.
## This is NOT a second reservoir. A contact commits one material transaction
## before either the local thicknesses or the donor masses may change.
const Flow = preload("res://world_law/capabilities/material_flow.gd")

var receiver := ""
var generation := 0
var origin: Vector3
var dims: Vector2i
var pitch: float
var capacity: int
var density: float
var cells := PackedInt32Array()
var deposited_mg := 0
var _dirty := false


func configure(flow: Flow, id: String, corner: Vector3, size: Vector2i, cell_m: float,
		depth_m: float, density_kg_m3: float) -> bool:
	var surface := flow.ledger.world(id)
	if receiver != "" or not surface or not flow.ledger.is_alive(id) or Flow.wet_mass_mg(surface) \
			or not surface.engine_binding is Node3D or not corner.is_finite() \
			or mini(size.x, size.y) < 1 or maxi(size.x, size.y) > 512 \
			or not is_finite(cell_m) or cell_m < .01 or cell_m > 1. \
			or not is_finite(depth_m) or depth_m <= 0. or depth_m > .002 \
			or not is_finite(density_kg_m3) or density_kg_m3 <= 0.:
		return false
	var mass := depth_m * density_kg_m3 * cell_m * cell_m * 1.e6
	if not is_finite(mass) or mass < 1. or mass > 2147483647.: return false
	capacity = floori(mass)
	if not Flow.set_film_capacity(surface, size.x*size.y*capacity): return false
	receiver = id
	generation = flow.ledger.current_world_generation(id)
	density = density_kg_m3
	pitch = cell_m
	dims = size
	origin = corner
	cells.resize(dims.x * dims.y)
	return true


# Called from the single-lot adapter after collection by the receiver.
# Plan deltas in stable material order. Contact area can grow but no part
# of the bed can absorb more than its actual capacity.
func settle(water) -> bool:
	var flow: Flow = water.flow
	var target := flow.ledger.world(receiver)
	if not target or not flow.ledger.is_alive(receiver) or flow.ledger.current_world_generation(receiver) != generation \
			or not is_equal_approx(water.bed_y, origin.y) or water.parcel_mg <= 0 \
			or not is_equal_approx(density, water.material.density_kg_m3):
		return false
	# A share removed elsewhere must also leave the field. This adapter
	# supports one depositing domain and well-mixed withdrawal.
	var actual := Flow.wet_mass_mg(target)
	if actual != deposited_mg:
		if actual > deposited_mg: return false
		var held := 0
		var allocated := 0
		for j in cells.size():
			held += cells[j]
			var part := roundi(held * (float(actual) / deposited_mg))
			cells[j] = part - allocated
			allocated = part
		deposited_mg = actual
		_dirty = true
	if not water.contact.has(1): return true
	var draws := {}
	var growth := {}
	var total := 0
	var moment := Vector3.ZERO
	var radius: float = water.spacing * .85
	var span := ceili(radius / pitch)
	for i in water.position.size():
		if water.phase and water.phase.frozen.has(water.serials[i]): continue
		if not water.contact[i] or not is_equal_approx(water.support_y[i], origin.y): continue
		# Residual-mass approximation: a kernel cannot shed more than five
		# percent of its received share without conservative resampling.
		var available: int = water.sample_mg[i] - ceili(water.carried_mg[i] * .95)
		if available <= 0: continue
		var r: Vector3 = water.position[i] - origin
		var uv := Vector2(r.x, r.z) / pitch
		var at := Vector2i(uv.floor())
		var debit := 0
		for z in range(maxi(0, at.y-span), mini(dims.y, at.y+span+1)):
			for x in range(maxi(0, at.x-span), mini(dims.x, at.x+span+1)):
				var k := z*dims.x + x
				if cells[k] == capacity: continue
				var d := uv.distance_to(Vector2(x+.5,z+.5)) * pitch / radius
				if d >= 1.: continue
				var desired := roundi(capacity * (1. - smoothstep(.49, 1., d)))
				var fresh := mini(available-debit, desired - cells[k] - int(growth.get(k,0)))
				if fresh <= 0: continue
				growth[k] = growth.get(k,0) + fresh
				debit += fresh
		if debit:
			draws[i] = debit
			total += debit
			moment += Vector3(r.x, 0., r.z) * debit
	if not total: return true
	var point := origin + moment / total
	if not flow.deposit_film(water.world_id, receiver, water.lot, total, point): return false
	for k: int in growth:
		cells[k] += growth[k]
	for i: int in draws:
		if water.phase: water.phase.leave(water.serials[i],int(draws[i]),water.sample_mg[i])
		water.sample_mg[i] -= int(draws[i])
		water.set_mass_ratio(i, float(water.sample_mg[i]) / water.nominal_mg)
	water.mass_mg -= total
	deposited_mg += total
	_dirty = true
	return true


## A scattered share impacts a small area. Allocate available film once,
## in cell order. Unabsorbed water belongs to the caller's runoff route.
func deposit(flow: Flow, source: String, lot: String, mg: int, at: Vector3, spread: float, first_mg := 0) -> int:
	var local := at - origin
	var uv := Vector2(local.x, local.z) / pitch
	var centre := Vector2i(uv.floor())
	if centre.x < 0 or centre.y < 0 or centre.x >= dims.x or centre.y >= dims.y: return 0
	var radius := clampf(spread / pitch, 1., 4.)
	var steps := ceili(radius)
	var near := PackedInt32Array()
	for z in range(maxi(0, centre.y - steps), mini(dims.y, centre.y + steps + 1)):
		for x in range(maxi(0, centre.x - steps), mini(dims.x, centre.x + steps + 1)):
			var index := z * dims.x + x
			if uv.distance_squared_to(Vector2(x+.5,z+.5)) <= radius * radius:
				near.append(index)
	if near.is_empty(): return 0
	# Distribute over the incident footprint before applying local caps.
	# Saturated patches shed their share, without redirecting it to a
	# different patch or biasing partial transfers towards the first cell.
	var count := near.size()
	@warning_ignore("integer_division")
	var base := mg / count
	var residue := mg % count
	var offset := first_mg % count
	var remaining := mg
	var shares := PackedInt32Array()
	for j in count:
		var due := base + int(posmod(j - offset, count) < residue)
		var part := mini(capacity - cells[near[j]], due)
		shares.append(part)
		remaining -= part
	if remaining == mg: return 0
	if not flow.deposit_film(source, receiver, lot, mg-remaining, at): return -1
	for j in near.size(): cells[near[j]] += shares[j]
	deposited_mg += mg-remaining
	_dirty = true
	return mg-remaining


func publish(bus: Object) -> bool:
	if not _dirty: return true
	var area := cells.size()*pitch*pitch
	var ok: bool = bus.publish(&"surface_deposit", {"world_id":receiver, "world_generation":generation,
		"medium":"water", "mass_mg":deposited_mg, "wet_mass_mg":deposited_mg, "area_m2":area,
		"thickness_m":deposited_mg / (1.e6*density*area), "position":origin,
		"film_grid":{"origin":origin, "dims":dims, "pitch_m":pitch, "capacity_mg":capacity,
			"density_kg_m3": density, "cells_mg":cells}})
	_dirty = not ok
	return ok
