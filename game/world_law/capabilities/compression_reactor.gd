class_name CompressionReactor
extends RefCounted
## Owns material custody and energy settlement for both a well and a closed chamber.
const Ledger = preload("res://world_law/world_ledger.gd")
const Flow = preload("res://world_law/capabilities/material_flow.gd")
const Thermal = preload("res://world_law/capabilities/thermal_exchange.gd")
const ShardSurface = preload("res://world_law/capabilities/shard_surface.gd")

const MICRO_PER_J := 1_000_000.0
const AMBIENT_K := 293.15
const MIN_COLLIDER_M := 0.14
const MIN_CONTACT_M := 0.075
const COLD_RELEASE_MAX_K := 899.0
# Effective compression work per kg at G=1 and time to approach the well's
# finite equilibrium work. The frozen EOS determines phase from the work done.
const WELL_SPECIFIC_WORK_J_KG := 280.0
const WELL_COMPRESSION_TIME_S := 1.25

var core: Ledger.WorldRecord
var state: Dictionary:
	get:
		return _state.duplicate()
var ingested_mass_mg: int:
	get:
		return Flow.total_mg(core.content.lot) if core else 0
var compression_work_J: float:
	get:
		return (_radial_micro_J + _field_micro_J + _chamber_micro_J) / MICRO_PER_J
var light_power_W := 0.0
var horizon_release_mode := "residue"

var _ledger: Ledger
var _queue: ChannelReceipt.TickQueue
var _thermal: Thermal
var _state: Dictionary
var _center: Vector3
var _field_G: float
var _radius_m: float
var _radial_micro_J := 0
var _field_micro_J := 0
var _chamber_micro_J := 0
var _carried_heat_micro_J := 0
var _core_heat_micro_J := 0
var _external_heat_micro_J := 0
var _product_heat_micro_J := 0
var _shock_micro_J := 0
var _receipt_serial := 0
var _radiation_serial := 0
var _receivers: Array[Ledger.WorldRecord]
var _outcome: Dictionary


func attach(book: Ledger, well_id: String, center: Vector3, field_G: float, radius_m: float,
		queue: ChannelReceipt.TickQueue, thermal_receivers: Array = []) -> bool:
	if core or not book or not queue or well_id.is_empty() or not center.is_finite():
		return false
	if not is_finite(field_G) or field_G < 0.0 or not is_finite(radius_m) or radius_m <= 0.0:
		return false
	core = book.create_world(well_id + "/core", "compression")
	if not core:
		return false
	_ledger = book
	_queue = queue
	_thermal = Thermal.new(Flow.new(book, queue))
	_center = center
	_field_G = field_G
	_radius_m = radius_m
	for receiver in thermal_receivers:
		if receiver is Ledger.WorldRecord and book.world(receiver.world_id) == receiver and receiver not in _receivers:
			_receivers.append(receiver)
	_receivers.sort_custom(func(a: Ledger.WorldRecord, b: Ledger.WorldRecord): return a.world_id < b.world_id)
	core.geometry = {"carrier": "Region", "position": center}
	evaluate()
	return true


## Only a real, live, ledger-backed rigid body can contribute mantle mass.
func can_absorb(record: Ledger.WorldRecord) -> bool:
	if not core or not _outcome.is_empty() or not record or record == core:
		return false
	if _ledger.world(record.world_id) != record or record.content.lot.is_empty():
		return false
	var body := record.engine_binding as RigidBody3D
	if not is_instance_valid(body) or not body.is_inside_tree() or body.is_queued_for_deletion() or body.freeze:
		return false
	if record.components.get("medium_profile", "") in ["rock", "stone", "ice"]:
		return true
	for lot_id in record.content.lot:
		if _ledger.lot_origin(lot_id).medium_profile not in ["rock", "stone", "ice"]:
			return false
	return true


func absorb(record: Ledger.WorldRecord, radial_heat_J := 0.0) -> bool:
	if not can_absorb(record) or not is_finite(radial_heat_J) or radial_heat_J < 0.0:
		return false
	var lots: Dictionary = record.content.lot
	var body := record.engine_binding as RigidBody3D
	if not _ledger.merge_lots(record.world_id, core.world_id):
		return false
	var radial_heat := roundi(radial_heat_J * MICRO_PER_J)
	_radial_micro_J += radial_heat
	_core_heat_micro_J += radial_heat
	body.freeze = true
	body.sleeping = true
	body.collision_layer = 0
	body.collision_mask = 0
	body.hide()
	record.engine_binding = null
	record.components.absorbed_by = core.world_id
	# Any local material ports are closed when their backing lot changes custody.
	for part in ["surface", "water_cell"]:
		record.components.erase(part)
	body.queue_free()
	_publish(record.world_id, core.world_id, "compression_capture", "material",
		{"settled_radial_work_J": radial_heat_J},
		{"lot": lots, "transferred_mg": Flow.total_mg(lots), "ingested_mass_mg": ingested_mass_mg})
	return true


## The well consumes ledger-backed grit only on arrival. The legacy rigid-body
## absorb() port remains available to closed chambers that already hold a load.
func ingest_ablation_mg(packet: Ledger.WorldRecord) -> bool:
	if not core or not _outcome.is_empty() or not packet or _ledger.world(packet.world_id) != packet:
		return false
	if not packet.components.get("ablation_packet", false) or not packet.components.get("ablation_arrived", false):
		return false
	var lots: Dictionary = packet.content.lot
	var mg := Flow.total_mg(lots)
	var work_uJ: int = packet.components.get("radial_work_micro_J", 0)
	var carried_uJ: int = packet.components.get("thermal", {}).get("sensible_micro_J", 0)
	if mg <= 0 or work_uJ < 0 or carried_uJ < 0 or not _ledger.merge_lots(packet.world_id, core.world_id):
		return false
	_radial_micro_J += work_uJ
	_carried_heat_micro_J += carried_uJ
	_core_heat_micro_J += work_uJ + carried_uJ
	packet.components.erase("thermal")
	packet.components.absorbed_by = core.world_id
	_publish(packet.world_id, core.world_id, "compression_capture", "material",
		{"settled_radial_work_J": work_uJ / MICRO_PER_J, "carried_heat_micro_J": carried_uJ,
			"comminution_root": packet.components.comminution_root},
		{"lot": lots, "transferred_mg": mg, "ingested_mass_mg": ingested_mass_mg})
	return true


func compress_in_well(dt: float) -> void:
	if not core or not _outcome.is_empty() or not is_finite(dt) or dt <= 0.0:
		return
	var kg := ingested_mass_mg / MICRO_PER_J
	var equilibrium_J := kg * WELL_SPECIFIC_WORK_J_KG * pow(_field_G, 1.3)
	var remaining_J := maxf(0.0, equilibrium_J - _field_micro_J / MICRO_PER_J)
	var amount := roundi(remaining_J * (1.0 - exp(-dt / WELL_COMPRESSION_TIME_S)) * MICRO_PER_J)
	_field_micro_J += amount
	_core_heat_micro_J += amount


## A chamber must have already done this positive mechanical work on its load.
func chamber_squeeze(work_J: float) -> bool:
	if not core or not _outcome.is_empty() or ingested_mass_mg == 0 or not is_finite(work_J) or work_J <= 0.0:
		return false
	var exact_micro_J := work_J * MICRO_PER_J
	var credited := _radial_micro_J + _field_micro_J + _chamber_micro_J
	if exact_micro_J >= float(Thermal.MAX_MICRO_J - credited):
		return false
	var amount := roundi(exact_micro_J)
	if amount <= 0:
		return false
	_chamber_micro_J += amount
	_core_heat_micro_J += amount
	return true


func evaluate() -> void:
	var previous := String(_state.get("phase", ""))
	_state = PhysicsScalesV04.evaluate_compression_state(ingested_mass_mg, _field_G, compression_work_J)
	core.components.compression_state = state
	if _state.phase_index == 4:
		light_power_W = 0.0
	if previous != String(_state.phase):
		_publish(core.world_id, core.world_id, "compression_phase", "mechanical",
			{"field_G": _field_G, "compression_work_J": compression_work_J},
			{"previous_phase": previous, "phase": _state.phase, "phase_index": _state.phase_index,
				"ingested_mass_mg": ingested_mass_mg, "state": state})


func radiate(dt: float) -> void:
	light_power_W = 0.0
	if _state.phase_index == 4 or _state.radiative_power_W <= 0.0 or dt <= 0.0:
		return
	var budget := mini(_core_heat_micro_J, roundi(float(_state.radiative_power_W) * dt * MICRO_PER_J))
	light_power_W = budget / (dt * MICRO_PER_J)
	var exported := _export_heat(core, _center, budget)
	_core_heat_micro_J -= exported


func energy_audit() -> Dictionary:
	return {
		"radial_work_micro_J": _radial_micro_J, "field_work_micro_J": _field_micro_J,
		"chamber_work_micro_J": _chamber_micro_J, "carried_heat_micro_J": _carried_heat_micro_J,
		"core_heat_micro_J": _core_heat_micro_J,
		"exported_heat_micro_J": _external_heat_micro_J, "product_heat_micro_J": _product_heat_micro_J,
		"shock_micro_J": _shock_micro_J,
		"balance_error_micro_J": _radial_micro_J + _field_micro_J + _chamber_micro_J + _carried_heat_micro_J
			- _core_heat_micro_J - _external_heat_micro_J - _product_heat_micro_J - _shock_micro_J,
	}


func release(reason: String, parent: Node3D) -> Dictionary:
	if not _outcome.is_empty():
		return _outcome.duplicate()
	if not core or not is_instance_valid(parent) or not parent.is_inside_tree():
		return {}
	evaluate()
	var mass_mg := ingested_mass_mg
	var id := core.world_id + "/product"
	var suffix := 0
	while _ledger.world(id) or _ledger.effect(id):
		suffix += 1
		id = "%s/product/%d" % [core.world_id, suffix]
	var product: Ledger.WorldRecord
	var body: RigidBody3D
	# The EOS labels sub-kilogram loads bare. Any real crumbs still leave custody.
	if mass_mg > 0:
		var vaporize: bool = _state.phase_index == 4 and horizon_release_mode == "vapor"
		product = _ledger.create_world(id, "released:" + core.world_id)
		if not _ledger.merge_lots(core.world_id, id):
			return {}
		if _state.phase_index == 4:
			_settle_shock()
		if vaporize:
			product.geometry = {"carrier": "Region", "position": _center, "radius_m": _state.radius_m}
			product.components.medium_profile = "high_energy_vapor"
		else:
			body = _make_residue(product, parent, mass_mg)
		_product_heat_micro_J = _core_heat_micro_J
		product.components.compression_work_heat_micro_J = _product_heat_micro_J
		_core_heat_micro_J = 0
	light_power_W = 0.0
	_outcome = {"reason": reason, "phase": _state.phase, "mass_mg": mass_mg, "body": body,
		"product_id": product.world_id if product else "", "heat_micro_J": _product_heat_micro_J,
		"shock_micro_J": _shock_micro_J}
	_publish(core.world_id, product.world_id if product else core.world_id, "compression_release", "mechanical",
		{"reason": reason, "phase": _state.phase}, {"field_ended": true,
			"body_count": int(body != null), "returned_mg": mass_mg, "heat_micro_J": _product_heat_micro_J})
	return _outcome.duplicate()


func _make_residue(product: Ledger.WorldRecord, parent: Node3D, mass_mg: int) -> RigidBody3D:
	var body := Residue.new()
	body.name = "CompressionResidue"
	body.mass = mass_mg / MICRO_PER_J
	body.continuous_cd = true
	body.set_meta("world_id", product.world_id)
	body.add_to_group("world_body")
	var shape := SphereShape3D.new()
	shape.radius = maxf(MIN_COLLIDER_M, _state.radius_m)
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	var contact_radius := maxf(MIN_CONTACT_M, _state.radius_m)
	body.set_meta("contact_radius_m", contact_radius)
	product.engine_binding = body
	product.geometry = {"carrier": "Body", "radius_m": _state.radius_m, "collider_radius_m": shape.radius}
	product.components.merge({"medium_profile": "rock", "motion": "jolt",
		"compression_phase": _state.phase, "contact_radius_m": contact_radius})
	var temperature_K := float(_state.temperature_K)
	if _state.phase_index == 1:
		temperature_K = minf(temperature_K, COLD_RELEASE_MAX_K)
	var capacity := body.mass * 380.0
	if _core_heat_micro_J > 0 and temperature_K > AMBIENT_K:
		# Preserve the release temperature and the exact work-derived heat above ambient.
		capacity = (_core_heat_micro_J / MICRO_PER_J) / (temperature_K - AMBIENT_K)
	else:
		temperature_K = AMBIENT_K
	if Thermal.configure(product, temperature_K, capacity):
		var baseline := roundi(AMBIENT_K * capacity * MICRO_PER_J)
		var heat: Dictionary = product.components.thermal
		Thermal.add_sensible(heat, baseline + _core_heat_micro_J - int(heat.sensible_micro_J))
		if _state.phase_index in [2, 3] and _state.radiative_power_W > 0.0:
			body.reactor = self
			body.holder = product
			body.opening_excess_K = heat.temperature_K - AMBIENT_K
			body.opening_power_W = _state.radiative_power_W
	body.position = parent.to_local(_center)
	parent.add_child(body, true)
	ShardSurface.apply(body)
	return body


func cool_residue(holder: Ledger.WorldRecord, at: Vector3, dt: float, power_W: float) -> void:
	var budget := mini(_product_heat_micro_J, roundi(power_W * dt * MICRO_PER_J))
	var exported := _export_heat(holder, at, budget)
	_product_heat_micro_J -= exported
	holder.components.compression_work_heat_micro_J = _product_heat_micro_J
	Thermal.add_sensible(holder.components.thermal, -exported)


func _export_heat(source: Ledger.WorldRecord, at: Vector3, budget: int) -> int:
	if budget <= 0:
		return 0
	var targets: Array[Ledger.WorldRecord] = []
	var weights: Array[float] = []
	var total_weight := 0.0
	for receiver in _receivers:
		var binding := receiver.engine_binding
		if receiver == source or not receiver.components.has("thermal") or receiver.components.has("absorbed_by"):
			continue
		var point: Vector3
		if is_instance_valid(binding) and binding.is_inside_tree() and not binding.is_queued_for_deletion():
			point = binding.global_position
		elif receiver.geometry.get("carrier") == "Region" and receiver.geometry.get("position") is Vector3:
			point = receiver.geometry.position
		else:
			continue
		var distance_sq := at.distance_squared_to(point)
		if distance_sq > _radius_m * _radius_m:
			continue
		var weight := 1.0 / (1.0 + distance_sq)
		targets.append(receiver)
		weights.append(weight)
		total_weight += weight
	if targets.is_empty():
		return 0
	_radiation_serial += 1
	var id := "%s/thermal/%d" % [source.world_id, _radiation_serial]
	var account := _ledger.open_account(id, "thermal_J", budget)
	if not account:
		return 0
	var weight_sum := 0.0
	var previous := 0
	var exported := 0
	for i in targets.size():
		weight_sum += weights[i]
		var boundary := budget if i == targets.size() - 1 else roundi(budget * weight_sum / total_weight)
		var share := boundary - previous
		previous = boundary
		if share > 0 and _thermal.exchange(targets[i].world_id, id, targets[i].world_id, share) == "committed":
			exported += share
	# Close unused credit and leave that energy with its source.
	if account.available_micro > 0:
		account.spend(id + "/return", "thermal_J", account.available_micro)
	_external_heat_micro_J += exported
	return exported


func _settle_shock() -> void:
	var budget := roundi(_core_heat_micro_J * 0.20)
	var id := core.world_id + "/collapse"
	var effect := _ledger.create_effect(id, core.world_id, "mechanical", "kinetic", budget)
	if effect:
		effect.geometry = {"carrier": "Region", "position": _center, "radius_m": _radius_m,
			"direction": "radial_out"}
		_shock_micro_J = budget
		_core_heat_micro_J -= budget
	_publish(core.world_id, id if effect else core.world_id, "gravity_collapse_shock", "mechanical",
		{"horizon_ratio": _state.horizon_ratio},
		{"direction": "radial_out", "radius_m": _radius_m, "kinetic_micro_J": _shock_micro_J})


func _publish(source: String, receiver: String, capability: String, channel: String,
		facts: Dictionary, changes: Dictionary) -> void:
	_receipt_serial += 1
	var receipt := ChannelReceipt.committed("%s/%d" % [core.world_id, _receipt_serial],
		source, receiver, capability, channel, {"region_key": core.world_id, "position": _center}, facts, changes)
	_queue.enqueue(receipt)


class Residue extends RigidBody3D:
	var reactor: CompressionReactor
	var holder: Ledger.WorldRecord
	var opening_excess_K := 0.0
	var opening_power_W := 0.0

	func _physics_process(dt: float) -> void:
		if not reactor:
			return
		var excess_K := maxf(0.0, holder.components.thermal.temperature_K - AMBIENT_K)
		if excess_K > 0.0:
			var power := opening_power_W * pow(excess_K / opening_excess_K, 4.0)
			reactor.cool_residue(holder, global_position, dt, power)
