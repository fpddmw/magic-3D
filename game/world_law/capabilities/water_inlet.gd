extends RefCounted
## Material port at a physical entry. No target shape, path, or phase policy.
## A port can hand its liquid to any existing advected-gather consumer.
const Flow = preload("res://world_law/capabilities/material_flow.gd")
const Ledger = preload("res://world_law/world_ledger.gd")

var flow: Flow
var holder: Ledger.WorldRecord
var capacity_mg: int
var substance := "water"
var _grant := ""
var _payer := ""
var _outlets: Array[Dictionary] = []


func _init(provider: Flow, id: String, limit_mg: int, medium := "water") -> void:
	flow = provider
	holder = flow.ledger.create_world(id, "inlet")
	capacity_mg = maxi(0, limit_mg)
	substance = medium
	if medium == "water":
		holder.components.water_cell = {"capacity_mg": capacity_mg, "ice_lots": {}, "outlets": []}
	else:
		holder.components.material_cell = {"capacity_mg": capacity_mg, "substance": medium, "solid_lots": {}}
	flow.refresh_profile(holder)
	holder.natural_capabilities.append("material_flow")


func _headroom(request_mg: int) -> int:
	return maxi(0, mini(request_mg, capacity_mg - Flow.total_mg(holder.content.lot)))


func borrow(source_ids: Array, request_mg: int) -> int:
	if substance != "water": return 0
	var move := flow.ledger.commit_advected_gather(source_ids, holder.world_id, _headroom(request_mg), flow)
	return move.transferred_mg


func manifest(account_id: String, operation: String, request_mg: int) -> int:
	if substance != "water": return 0
	var issue := flow.ledger.commit_arcane_creation(account_id, operation, holder.world_id,
		holder.world_id + "/water/" + account_id, "water", _headroom(request_mg))
	return issue.created_mg


## The host grants a payer, a fresh batch and a finite set of real sockets.
## A compiled recipe can select a pin, never invent a pose or move a pond.
func authorize_creation(payer: String, batch: String, unit_cost: int, ports: Array) -> bool:
	var book := flow.ledger
	if not _grant.is_empty() or ports.is_empty() or not holder.content.lot.is_empty() or capacity_mg <= 0:
		return false
	var pins: Array[Dictionary] = []
	for key in ports:
		if not key is String: return false
		var pin := book.world_address(key, "position")
		if pin.is_empty(): return false
		pins.append(pin)
	if Flow.Registry.pair(substance).is_empty() or not book.reserve_creation_lot(holder.world_id, batch, substance, payer, unit_cost):
		return false
	_grant = batch
	_payer = payer
	_outlets = pins
	return true


func authorized(payer: String, pin: Dictionary, unit_cost: int) -> bool:
	if _grant.is_empty() or payer != _payer or pin not in _outlets \
			or flow.ledger.lot_origin(_grant).get("micro_per_mg") != unit_cost:
		return false
	var body := flow.ledger.live_body(pin)
	if not body: return false
	var pose := body.global_transform
	return pose.is_finite() and pose.basis.determinant() > .000001


## First-order discharge of the actual working inventory. Round up to clear
## the last mg, including after closure. The reach still debits the real lots.
func discharge_mg(dt: float, residence_s: float) -> int:
	if dt <= 0.:
		return 0
	var stored := Flow.total_mg(holder.content.lot)
	return stored if residence_s <= 0. else ceili(stored * (1.-exp(-dt / residence_s)))


func publish(bus: Object, at: Vector3, dt: float) -> void:
	var held := Flow.total_mg(holder.content.lot)
	var volume := held / 998_000_000.
	var diameter := 2.*pow(3. * volume / (4. * PI), 1. / 3.)
	bus.publish(&"phase_fraction", {"world_id": holder.world_id, "phenomenon_id": holder.world_id,
		"bed": at, "footprint": Vector3.ONE * diameter, "fraction": 0., "total_mass_mg": held,
		"ice_mass_mg": 0, "liquid_m3": volume, "solid_m3": 0., "angle_rad": 0.,
		"angular_speed_rad_s": 0., "velocity": Vector3.ZERO, "dt_s": dt})


## Optional horizontal source. The binding locates the bed. Its moving
## free surface is computed from inventory, never from the launch curve.
var aperture_xz := Vector2.ZERO
var footprint_m := Vector2.ZERO


func allows_flow(book: Ledger, key: String, lot: String, right: String) -> bool:
	if book != flow.ledger or key != holder.world_id or book.world(key) != holder or not book.is_alive(key):
		return false
	if right == "create":
		return not _grant.is_empty() and lot == _grant and holder.content.lot.is_empty()
	if right != "draw" or not _grant.is_empty() or not footprint_m.is_finite() or not aperture_xz.is_finite() \
			or footprint_m.x <= 0. or footprint_m.y <= 0. or aperture_xz.abs() != aperture_xz.abs().min(footprint_m*.5):
		return false
	for other: String in holder.content.lot:
		if lot != other and flow.liquid_mg(holder, other) > 0:
			return false
	return book.lot_origin(lot).get("medium_profile") == "water"


func outlet(lot: String, density: float) -> Vector3:
	var depth := flow.liquid_mg(holder, lot) / (density * 1.e6 * footprint_m.x * footprint_m.y)
	return holder.engine_binding.global_position + Vector3(aperture_xz.x, depth, aperture_xz.y)


## Sample the finite outflow area Q/v on the source plane. Successive
## centre pairs are opposed, so the mouth adds no persistent handedness.
## Distribution depends on admitted mass, never on a render/animation clock.
func emission_point(lot: String, density: float, kg_s: float, speed: float, spacing: float, index: int) -> Vector3:
	var room := footprint_m*.5 - aperture_xz.abs()
	var offset := disk(density, kg_s, speed, spacing, index, minf(room.x, room.y))
	return outlet(lot, density) + Vector3(offset.x, 0., offset.y)


static func disk(density: float, kg_s: float, speed: float, spacing: float, index: int, limit: float) -> Vector2:
	if speed <= 0. or kg_s <= 0.: return Vector2.ZERO
	# A finite kernel already spans part of the area. Count that radius once.
	var radius := clampf(sqrt(kg_s / (density * PI * speed)) - .47*spacing, 0., limit)
	if radius == 0.: return Vector2.ZERO
	return disk_point(index) * radius


static func disk_point(index: int) -> Vector2:
	var pair := index >> 1
	var phase := fposmod((pair+.5)*.754877666,1.) * TAU
	var area := fposmod((pair+.5)*.569840296,1.)
	var offset := Vector2(cos(phase),sin(phase)) * sqrt(area)
	return offset if index%2 == 0 else -offset
