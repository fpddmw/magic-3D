extends RefCounted
## One ledger per world. All material transfers keep the original lot ID.
## Quantities are integers: mass in mg and accounts in millionths of their named unit.
signal world_bound(body: Node3D)

const ACCOUNT_UNITS = ["mana", "material_kg", "kinetic", "thermal_J", "electric", "info", "support_capacity"]


class WorldRecord:
	var world_id: String
	var origin: String
	var _ledger_ref: WeakRef
	var _bound_instance := 0
	var engine_binding: Node3D:
		set(value):
			engine_binding = value
			var owner: Object = _ledger_ref.get_ref() if _ledger_ref else null
			if owner:
				owner._index_binding(self, value)
	var geometry: Dictionary
	var components: Dictionary
	var natural_capabilities: Array[String]
	var grants: Array[String]
	var relations: Array[String]
	# lot_id -> mg. Only the owning ledger issues or moves shares.
	var _lots: Dictionary[String, int]
	var content: Dictionary:
		get: return {"lot": _lots.duplicate()}


class EffectRecord:
	var effect_id: String
	var origin: String
	var channel: String
	var unit: String
	var remaining_micro: int
	var geometry: Dictionary
	var relations: Array[String]


class RelationRecord:
	var relation_id: String
	var endpoints: Dictionary[String, String]  # Role -> world/effect ID.
	var channel: String
	var capacity_unit: String
	var capacity_micro: int
	var conditions: Array[String]
	var controllers: Array[String]
	var supplied := false
	var suppressed := false


class AccountRecord:
	var account_id: String
	var _unit: String
	var unit: String:
		get: return _unit
	var _available_micro: int
	var available_micro: int:
		get: return _available_micro
	var _operations: Dictionary[String, Dictionary]

	func transaction(operation: String) -> Dictionary:
		return _operations.get(operation, {}).duplicate()

	func reserve(operation: String, requested_unit: String, amount_micro: int) -> bool:
		if requested_unit != unit or amount_micro <= 0 or amount_micro > _available_micro:
			return false
		if operation.is_empty() or _operations.has(operation):
			return false
		_available_micro -= amount_micro
		_operations[operation] = {"state": "reserved", "amount_micro": amount_micro}
		return true

	func commit(operation: String) -> bool:
		var entry: Dictionary = _operations.get(operation, {})
		if entry.get("state") != "reserved":
			return false
		entry.state = "committed"
		return true

	func release(operation: String) -> bool:
		var entry: Dictionary = _operations.get(operation, {})
		if entry.get("state") != "reserved":
			return false
		_available_micro += entry.amount_micro
		entry.state = "released"
		return true

	func spend(operation: String, requested_unit: String, amount_micro: int) -> bool:
		return reserve(operation, requested_unit, amount_micro) and commit(operation)


var _worlds: Dictionary[String, WorldRecord]
var _bound_records: Dictionary[int, Array]
var _issued: Dictionary  # Stable provenance, even when the original holder is empty.
var _effects: Dictionary[String, EffectRecord]
var _relations: Dictionary[String, RelationRecord]
var _accounts: Dictionary[String, AccountRecord]


func create_world(id: String, origin: String, binding: Node3D = null) -> WorldRecord:
	if id.is_empty() or origin.is_empty() or _worlds.has(id) or _effects.has(id):
		return null
	var record := WorldRecord.new()
	record.world_id = id
	record.origin = origin
	_worlds[id] = record
	record._ledger_ref = weakref(self)
	record.engine_binding = binding
	return record


func _index_binding(record: WorldRecord, body: Node3D) -> void:
	if _bound_records.has(record._bound_instance):
		var previous: Array = _bound_records[record._bound_instance]
		previous.erase(record)
		if previous.is_empty():
			_bound_records.erase(record._bound_instance)
	record._bound_instance = body.get_instance_id() if is_instance_valid(body) else 0
	if record._bound_instance == 0:
		return
	(_bound_records.get_or_add(record._bound_instance, []) as Array).append(record)
	if body.is_inside_tree():
		world_bound.emit(body)
	else:
		body.tree_entered.connect(_announce_binding.bind(record, record._bound_instance), CONNECT_ONE_SHOT)


func _announce_binding(record: WorldRecord, instance: int) -> void:
	if record._bound_instance == instance and is_instance_valid(record.engine_binding) and record.engine_binding.is_inside_tree():
		world_bound.emit(record.engine_binding)


## Resolve a contact without requiring gameplay metadata or scanning the world.
func record_for_body(body: Node3D) -> WorldRecord:
	if not is_instance_valid(body):
		return null
	if body is CollisionObject3D:
		var record := world(ChannelReceipt.body_id(body))
		if record and is_instance_valid(record.engine_binding) and (
				record.engine_binding == body or record.engine_binding.is_ancestor_of(body)):
			return record
	for record: WorldRecord in _bound_records.get(body.get_instance_id(), []):
		if record.engine_binding == body:
			return record
	var parent := body.get_parent_node_3d()
	if parent:
		for record: WorldRecord in _bound_records.get(parent.get_instance_id(), []):
			if record.engine_binding == parent:
				return record
	return null


## Registry iteration for a bounded cast acquisition or regional capability.
func bound_worlds() -> Array[WorldRecord]:
	var records: Array[WorldRecord] = []
	for record in _worlds.values():
		if is_instance_valid(record.engine_binding) and record.engine_binding.is_inside_tree() \
				and not record.engine_binding.is_queued_for_deletion():
			records.append(record)
	return records


func issue_lot(holder: String, lot_id: String, medium_profile: String, mass_mg: int) -> bool:
	if not _worlds.has(holder) or lot_id.is_empty() or _issued.has(lot_id):
		return false
	if medium_profile.is_empty() or mass_mg <= 0:
		return false
	_issued[lot_id] = {"source": holder, "medium_profile": medium_profile, "issued_mg": mass_mg}
	_worlds[holder]._lots[lot_id] = mass_mg
	return true


## Allocate provenance, not mass. The permit is pinned to a real issuer
## and its paying account. An ordinary inventory can never be upgraded.
func reserve_creation_lot(holder: String, lot_id: String, medium: String, payer: String, unit_cost: int) -> bool:
	var wallet := account(payer)
	if not is_alive(holder) or lot_id.is_empty() or _issued.has(lot_id) or medium.is_empty() \
			or not wallet or wallet.unit != "mana" or unit_cost <= 0:
		return false
	_issued[lot_id] = {"source": holder, "medium_profile": medium, "issued_mg": 0,
		"payer": payer, "micro_per_mg": unit_cost}
	return true


func lot_origin(lot_id: String) -> Dictionary:
	return _issued.get(lot_id, {}).duplicate()


func can_split_lot(source: String, receiver: String, lot_id: String, mass_mg: int) -> bool:
	return source!=receiver and _worlds.has(source) and _worlds.has(receiver) \
		and mass_mg>0 and mass_mg<=_worlds[source]._lots.get(lot_id,0)


func split_lot(source: String, receiver: String, lot_id: String, mass_mg: int) -> bool:
	if not can_split_lot(source,receiver,lot_id,mass_mg): return false
	var held := _worlds[source]._lots
	var available: int = held[lot_id]
	if mass_mg == available:
		held.erase(lot_id)
	else:
		held[lot_id] -= mass_mg
	var received := _worlds[receiver]._lots
	received[lot_id] = received.get(lot_id, 0) + mass_mg
	return true


func merge_lots(source: String, receiver: String) -> bool:
	if source == receiver or not _worlds.has(source) or not _worlds.has(receiver):
		return false
	var held := _worlds[source]._lots
	if held.is_empty():
		return false
	for lot_id in held.keys():
		split_lot(source, receiver, lot_id, held[lot_id])
	return true


func open_account(id: String, unit: String, opening_micro: int) -> AccountRecord:
	if id.is_empty() or _accounts.has(id) or unit not in ACCOUNT_UNITS or opening_micro < 0:
		return null
	var account := AccountRecord.new()
	account.account_id = id
	account._unit = unit
	account._available_micro = opening_micro
	_accounts[id] = account
	return account


func create_effect(id: String, origin: String, channel: String, unit: String, amount_micro: int) -> EffectRecord:
	if id.is_empty() or origin.is_empty() or channel.is_empty() or amount_micro <= 0:
		return null
	if _worlds.has(id) or _effects.has(id) or unit not in ACCOUNT_UNITS or unit == "material_kg":
		return null
	var effect := EffectRecord.new()
	effect.effect_id = id
	effect.origin = origin
	effect.channel = channel
	effect.unit = unit
	effect.remaining_micro = amount_micro
	_effects[id] = effect
	return effect


func create_relation(
	id: String, endpoints: Dictionary[String, String], channel: String, unit: String,
	capacity_micro: int, conditions: Array[String], controllers: Array[String]
) -> RelationRecord:
	if id.is_empty() or _relations.has(id) or channel.is_empty() or endpoints.size() < 2:
		return null
	if unit not in ACCOUNT_UNITS or capacity_micro < 0 or "" in conditions or "" in controllers:
		return null
	for role in endpoints:
		var target := endpoints[role]
		if role.is_empty() or not (_worlds.has(target) or _effects.has(target)):
			return null
	# The older rigid-body control grant uses these two endpoints. It cannot
	# install a competing controller while a v0.5 ticket owns that body.
	var body_id: String = endpoints.get("body", "")
	if channel == "mechanical" and endpoints.has("controller") and _control.has(body_id) \
			and not control_ticket(body_id).is_empty():
		return null
	var relation := RelationRecord.new()
	relation.relation_id = id
	relation.endpoints = endpoints.duplicate()
	relation.channel = channel
	relation.capacity_unit = unit
	relation.capacity_micro = capacity_micro
	relation.conditions = conditions.duplicate()
	relation.controllers = controllers.duplicate()
	_relations[id] = relation
	for target in endpoints.values():
		var entity = _worlds.get(target, _effects.get(target))
		if id not in entity.relations:
			entity.relations.append(id)
	return relation


func world(id: String) -> WorldRecord:
	return _worlds.get(id)


func effect(id: String) -> EffectRecord:
	return _effects.get(id)


func relation(id: String) -> RelationRecord:
	return _relations.get(id)


func account(id: String) -> AccountRecord:
	return _accounts.get(id)


## Grants backed by a relation use its ID as their handle. A sever never touches motion or lots.
func remove_relation(id: String) -> bool:
	var link := relation(id)
	if link == null:
		return false
	for endpoint in link.endpoints.values():
		if _worlds.has(endpoint):
			_worlds[endpoint].relations.erase(id)
			_worlds[endpoint].grants.erase(id)
		else:
			_effects[endpoint].relations.erase(id)
	_relations.erase(id)
	var pin: RuntimeHandle = _handles.get("relation:" + id)
	if pin:
		_retire_runtime_handle(pin)
	return true


## Detached custody snapshot, including issued lots whose original holder is empty.
func lot_balances() -> Dictionary:
	var result := {}
	for lot in _issued:
		result[lot] = {"issued_mg": _issued[lot].issued_mg, "holders_mg": {}, "balance_mg": 0}
	for holder in _worlds.values():
		for lot in holder.content.lot:
			var mg: int = holder.content.lot[lot]
			result[lot].holders_mg[holder.world_id] = mg
			result[lot].balance_mg += mg
	return result


# v0.5 runtime custody. These leases neither issue lots nor delete the records
# that hold them. A generation pins identity, and a ticket pins current control.
const HANDLE_TYPES := {"flow": "FlowHandle", "body_set": "BodySet", "field": "FieldHandle", "relation": "RelationHandle", "reserve": "ReserveHandle"}


class RuntimeHandle:
	var kind: String
	var key: String
	var generation: int
	var controller: String
	var members: Array[Dictionary]
	var position: Variant
	var signature: String
	var backing: RefCounted
	var lot := ""
	var right := ""
	var endpoint: WeakRef
	var _flow_writer := ""
	var active := true
	var _references: Dictionary[String, int]
	var _endpoint_pins: Array[Dictionary]


var _body_versions: Dictionary
var _control: Dictionary[String, Dictionary]
var _handles: Dictionary[String, RuntimeHandle]
var _knots: Dictionary[String, Dictionary]
var _mutable_knots: Dictionary[String, bool]
var _handoff_leases: Dictionary[String, Dictionary]
var _runtime_serial := 0
var _casts: Dictionary[String, bool]


func is_alive(id: String) -> bool:
	var record := world(id)
	return record != null and is_instance_valid(record.engine_binding) \
		and record.engine_binding.is_inside_tree() and not record.engine_binding.is_queued_for_deletion()


func world_address(id: String, view := "handle") -> Dictionary:
	if not is_alive(id) or view not in ["handle", "position"]:
		return {}
	var instance := world(id).engine_binding.get_instance_id()
	var version: Dictionary = _body_versions.get(id, {"instance": 0, "generation": 0})
	if version.instance != instance:
		version = {"instance": instance, "generation": int(version.generation) + 1}
		_body_versions[id] = version
		_control.erase(id)
	return {"kind": "world", "key": id, "generation": version.generation, "view": view}


func live_body(pin: Dictionary) -> Node3D:
	var id: String = pin.get("key", "")
	if pin.get("kind") != "world":
		return null
	var current := world_address(id)
	if current.is_empty() or pin.get("generation") != current.generation:
		return null
	return world(id).engine_binding


func control_ticket(id: String) -> Dictionary:
	var pin := world_address(id)
	if pin.is_empty():
		return {}
	if _control.has(id):
		return _control[id].duplicate()
	# Respect controllers vested through the older rigid-body grant port.
	for grant_id in world(id).grants:
		var grant := relation(grant_id)
		if grant and not grant.suppressed and grant.endpoints.get("body") == id and not grant.controllers.is_empty():
			return {"actor": grant.controllers[0], "holder": grant_id, "legacy": grant, "generation": pin.generation}
	return {}


## The expected ticket is empty for an unowned body. Preflight the entire set
## before any handoff so a rejected member cannot leave half a set transferred.
func transfer_control(expected: Dictionary, actor: String, holder: String, previous_actor := "") -> Dictionary:
	if expected.is_empty() or actor.is_empty() or holder.is_empty():
		return {}
	var authorized_actor := actor if previous_actor.is_empty() else previous_actor
	for id in expected:
		if not is_alive(id):
			return {}
		var current := control_ticket(id)
		if current != expected[id] or (not current.is_empty() and current.actor != authorized_actor):
			return {}
	var issued := {}
	for id in expected:
		var previous: Dictionary = expected[id]
		if previous.has("legacy"):
			remove_relation(previous.holder)
		_runtime_serial += 1
		var ticket := {"actor": actor, "holder": holder, "generation": world_address(id).generation,
			"version": _runtime_serial}
		_invalidate_flow(id)
		_control[id] = ticket
		issued[id] = ticket.duplicate()
	return issued


func revoke_control(id: String, ticket: Dictionary) -> bool:
	if ticket.is_empty():
		return false
	var revoked: bool = control_ticket(id) == ticket and remove_relation(ticket.holder) if ticket.has("legacy") \
		else _control.get(id) == ticket and _control.erase(id)
	if revoked: _invalidate_flow(id)
	return revoked


func _invalidate_flow(key: String) -> void:
	var prior: RuntimeHandle = _handles.get("flow:" + key)
	if prior and prior.active: _retire_runtime_handle(prior)


## The live endpoint owns the material. The pin carries authority only. A weak
## reference avoids linking the lifetime of a reservoir back to its ledger.
func open_flow(key: String, controller: String, endpoint: RefCounted, lot: String, right: String) -> Dictionary:
	if not endpoint or not endpoint.has_method("allows_flow") or not endpoint.allows_flow(self, key, lot, right):
		return {}
	var holder := world_address(key)
	var medium := String(lot_origin(lot).get("medium_profile", ""))
	if holder.is_empty() or medium.is_empty() or controller.is_empty():
		return {}
	var authority := control_ticket(key)
	if not authority.is_empty() and authority.actor != controller: return {}
	var slot := "flow:" + key
	var previous: RuntimeHandle = _handles.get(slot)
	if previous and (previous.active or not previous._references.is_empty()):
		return {}
	var handle := RuntimeHandle.new()
	handle.kind = "flow"
	handle.key = key
	handle.controller = controller
	handle.right = right
	handle.lot = lot
	handle.signature = medium
	handle.endpoint = weakref(endpoint)
	handle._endpoint_pins.append(holder)
	_runtime_serial += 1
	handle.generation = _runtime_serial
	_handles[slot] = handle
	return {"kind": "flow", "key": key, "generation": handle.generation, "view": "handle"}


func open_handle(kind: String, key: String, controller: String, members: Array = [],
		position: Variant = null, signature := "") -> Dictionary:
	if kind == "flow" or not HANDLE_TYPES.has(kind) or key.is_empty() or controller.is_empty():
		return {}
	var slot := kind + ":" + key
	var previous: RuntimeHandle = _handles.get(slot)
	if previous and (previous.active or not previous._references.is_empty()):
		return {}
	var backing: RefCounted
	var endpoints: Array[Dictionary] = []
	match kind:
		"relation":
			var link := relation(key)
			if not link or link.suppressed or not link.supplied or controller not in link.controllers:
				return {}
			backing = link
			signature = link.channel
			for id in link.endpoints.values():
				var endpoint := world(id)
				if endpoint and endpoint.engine_binding != null:
					var endpoint_pin := world_address(id)
					if endpoint_pin.is_empty():
						return {}
					endpoints.append(endpoint_pin)
		"reserve":
			backing = account(key)
			if not backing or not members.is_empty() or position != null:
				return {}
		"body_set":
			if members.is_empty():
				return {}
		"field":
			backing = world(key) if world(key) else effect(key)
			if backing is WorldRecord:
				var field_pin := world_address(key)
				if field_pin.is_empty():
					return {}
				endpoints.append(field_pin)
	for member in members:
		if not member is Dictionary or member.get("view", "handle") != "handle" or not live_body(member) \
				or control_ticket(member.key).get("actor") != controller:
			return {}
	if position != null and (not position is Vector3 or not position.is_finite()):
		return {}
	var handle := RuntimeHandle.new()
	_runtime_serial += 1
	handle.kind = kind
	handle.key = key
	handle.generation = _runtime_serial
	handle.controller = controller
	handle.members.assign(members.duplicate(true))
	handle.position = position
	handle.signature = signature
	handle.backing = backing
	handle._endpoint_pins = endpoints
	_handles[slot] = handle
	return {"kind": kind, "key": key, "generation": handle.generation, "view": "handle"}


func _pinned_handle(pin: Dictionary) -> RuntimeHandle:
	var key: String = pin.get("key", "")
	var kind: String = pin.get("kind", "")
	var handle: RuntimeHandle = _handles.get(kind + ":" + key)
	return handle if handle and pin.get("generation") == handle.generation else null


## During rigid custody the old domain cannot execute a flow operation.
## Revalidate its original return address without reviving the handle.
func owns_flow_destination(pin: Dictionary, actor: String, domain: RefCounted, lot: String) -> bool:
	var h := _pinned_handle(pin)
	return h != null and h.kind == "flow" and h.active and h.controller == actor \
		and h.right == "act" and h.lot == lot and h.endpoint.get_ref() == domain \
		and live_body(h._endpoint_pins[0]) != null


## A mechanical selection cannot turn an open inlet, a remote controller
## or a retired flow grant into a claimable object. Inspect the live pin
## without invalidating or transferring the flow handle.
func motion_access(key: String, actor: String) -> Dictionary:
	var flow: RuntimeHandle = _handles.get("flow:"+key)
	if flow and flow.active:
		var pin := {"kind":"flow","key":key,"view":"handle","generation":flow.generation}
		if flow.right!="act" or live_handle(pin,actor)!=flow: return {}
		return {"flow_pin":pin,"material":flow.endpoint.get_ref()}
	var record := world(key)
	if not record: return {}
	var volume: WeakRef = record.components.get("air_volume")
	if volume:
		var air = volume.get_ref()
		if air and air.current() and air.world_id==key: return {"air":air}
		return {}
	var ref: WeakRef = record.components.get("material_owner")
	if ref:
		var owner = ref.get_ref()
		if owner and owner.current() and owner.world_id==key: return {"material":owner}
		return {}
	if record.components.has("solid_motion"): return {}
	if record.engine_binding is RigidBody3D:
		# A second name cannot lend a contested body its own control ticket.
		var body := record.engine_binding
		if _bound_records.get(body.get_instance_id(),[]).size()!=1 or body.has_meta("material_claim"): return {}
		return {"rigid":body}
	return {}


func live_handle(pin: Dictionary, actor: String) -> RuntimeHandle:
	var handle := _pinned_handle(pin)
	if not handle or not handle.active or handle.controller != actor:
		return null
	match handle.kind:
		"flow":
			var endpoint: Variant = handle.endpoint.get_ref()
			if not endpoint or not live_body(handle._endpoint_pins[0]) or not endpoint.allows_flow(
					self, handle.key, handle.lot, handle.right):
				return null
		"relation":
			var link := relation(handle.key)
			if link != handle.backing or link.suppressed or not link.supplied or actor not in link.controllers:
				return null
			for endpoint in handle._endpoint_pins:
				if not live_body(endpoint):
					return null
		"field":
			if handle.backing is WorldRecord:
				var provider := live_body(handle._endpoint_pins[0])
				if not provider or provider.get("active") == false \
						or not world(handle.key).components.get("gravity", {}).get("active", true):
					return null
			elif handle.backing is EffectRecord and handle.backing.remaining_micro <= 0:
				return null
		"reserve":
			if account(handle.key) != handle.backing:
				return null
	for member in handle.members:
		if not live_body(member) or control_ticket(member.key).get("actor") != actor:
			return null
	return handle


func retain_handle(pin: Dictionary, actor: String, holder: String) -> bool:
	var handle := live_handle(pin, actor)
	if not handle or holder.is_empty():
		return false
	handle._references[holder] = handle._references.get(holder, 0) + 1
	return true


## A pump may retain both endpoints for this rule. Concurrent influences
## do not transfer mass and may share its act endpoint.
func claim_flow_transfer(pins: Array, actor: String, holder: String) -> bool:
	if pins.size() != 2 or holder.is_empty(): return false
	var handles: Array[RuntimeHandle] = []
	for pin in pins:
		var endpoint := live_handle(pin, actor)
		if not endpoint or endpoint.kind != "flow" or not endpoint._references.has(holder) \
				or not endpoint._flow_writer.is_empty(): return false
		handles.append(endpoint)
	var rights := [handles[0].right, handles[1].right]
	if "act" not in rights or ("draw" not in rights and "create" not in rights and "intercept" not in rights) \
			or handles[0].lot != handles[1].lot: return false
	for endpoint in handles: endpoint._flow_writer = holder
	return true


func release_handle(pin: Dictionary, holder: String) -> bool:
	var handle := _pinned_handle(pin)
	if not handle or not handle._references.has(holder):
		return false
	handle._references[holder] -= 1
	if handle._references[holder] == 0:
		handle._references.erase(holder)
		if handle._flow_writer == holder: handle._flow_writer = ""
	if not handle.active and handle._references.is_empty():
		_handles.erase(handle.kind + ":" + handle.key)
	return true


func handle_ref_count(pin: Dictionary) -> int:
	var handle := _pinned_handle(pin)
	var count := 0
	if handle:
		for holds in handle._references.values():
			count += holds
	return count


func retire_handle(pin: Dictionary, actor: String) -> bool:
	var handle := _pinned_handle(pin)
	if not handle or not handle.active or handle.controller != actor:
		return false
	_retire_runtime_handle(handle)
	return true


func _retire_runtime_handle(handle: RuntimeHandle) -> void:
	handle.active = false
	if handle._references.is_empty():
		_handles.erase(handle.kind + ":" + handle.key)


## Knots are immutable pins. A destroyed endpoint stays stale, even if a new
## engine node is later bound to the same world ID.
func bind_knot(id: String, pin: Dictionary) -> bool:
	if id.is_empty() or _knots.has(id):
		return false
	if pin.has("xyz"):
		var xyz: Variant = pin.xyz
		if not xyz is Vector3 or not xyz.is_finite():
			return false
	elif pin.get("kind") == "world":
		if not live_body(pin):
			return false
	else:
		var handle := _pinned_handle(pin)
		if not handle or not live_handle(pin, handle.controller):
			return false
	_knots[id] = pin.duplicate()
	return true


func knot(id: String) -> Dictionary:
	return _knots.get(id, {}).duplicate()


## Rebind a session-mutable positional/custody knot (e.g. held_ice centroid).
func rebind_knot(id: String, pin: Dictionary) -> bool:
	if id.is_empty():
		return false
	if pin.has("xyz"):
		var xyz: Variant = pin.xyz
		if not xyz is Vector3 or not xyz.is_finite():
			return false
	elif pin.get("kind") == "world":
		if not live_body(pin):
			return false
	else:
		var handle := _pinned_handle(pin)
		if not handle or not live_handle(pin, handle.controller):
			return false
	_knots[id] = pin.duplicate()
	_mutable_knots[id] = true
	return true


func is_mutable_knot(id: String) -> bool:
	return _mutable_knots.get(id, false)


## Stage an exact BodySet custody handoff (e.g. held_ice) with a bounded TTL lease.
## Never fakes entity identity with a centroid Locus.
func stage_body_set_handoff(knot_id: String, actor: String, body_pins: Array,
		ttl_s := 0.45, existing_tickets: Dictionary = {}) -> Dictionary:
	if knot_id.is_empty() or actor.is_empty():
		return {}
	clear_knot(knot_id)
	var live_pins: Array[Dictionary] = []
	var expected := {}
	for raw_pin in body_pins:
		if not raw_pin is Dictionary or not live_body(raw_pin):
			continue
		var body_id := String(raw_pin.get("key", ""))
		var ticket: Dictionary = existing_tickets[body_id] if existing_tickets.has(body_id) else control_ticket(body_id)
		if ticket.is_empty() or ticket.get("actor") != actor:
			continue
		var norm_pin: Dictionary = (raw_pin as Dictionary).duplicate(true)
		norm_pin.view = "handle"
		live_pins.append(norm_pin)
		expected[body_id] = ticket.duplicate()
	if live_pins.is_empty():
		return {}
	var issued := transfer_control(expected, actor, "handoff:" + knot_id)
	if issued.is_empty():
		return {}
	_runtime_serial += 1
	var handle_key := "handoff/%s/%d" % [knot_id, _runtime_serial]
	var h_pin := open_handle("body_set", handle_key, actor, live_pins)
	if h_pin.is_empty():
		for body_id: String in issued:
			revoke_control(body_id, issued[body_id])
		return {}
	h_pin.view = "members"
	_knots[knot_id] = h_pin.duplicate()
	_mutable_knots[knot_id] = true
	# A lease reserves authority. Motion requires a separate admitted
	# intervention, including any arrest or support during windup.
	_handoff_leases[knot_id] = {
		"actor": actor,
		"pin": h_pin.duplicate(),
		"tickets": issued,
		"ttl_s": maxf(0.05, ttl_s),
	}
	return h_pin


func reserve_handoff_windup(knot_id: String, actor: String, min_ttl_s := 0.90) -> bool:
	if not _handoff_leases.has(knot_id):
		return false
	var lease: Dictionary = _handoff_leases[knot_id]
	if String(lease.get("actor", "")) != actor or float(lease.get("ttl_s", 0.0)) <= 0.0:
		return false
	lease.ttl_s = maxf(float(lease.get("ttl_s", 0.0)), min_ttl_s)
	return true


func consume_handoff_lease(knot_id: String, actor: String) -> bool:
	if not _handoff_leases.has(knot_id):
		return false
	var lease: Dictionary = _handoff_leases[knot_id]
	if String(lease.get("actor", "")) != actor:
		return false
	_handoff_leases.erase(knot_id)
	return true


func advance_handoff_leases(dt: float) -> void:
	if dt <= 0.0 or _handoff_leases.is_empty():
		return
	for knot_id: String in _handoff_leases.keys():
		var lease: Dictionary = _handoff_leases[knot_id]
		var rem := float(lease.get("ttl_s", 0.0)) - dt
		lease.ttl_s = rem
		if rem > 0.0:
			continue
		var tickets: Dictionary = lease.get("tickets", {})
		for body_id: String in tickets:
			revoke_control(body_id, tickets[body_id])
		var h_pin: Dictionary = lease.get("pin", {})
		if not h_pin.is_empty():
			retire_handle(h_pin, String(lease.get("actor", "")))
		if _knots.get(knot_id) == h_pin:
			_knots.erase(knot_id)
			_mutable_knots.erase(knot_id)
		_handoff_leases.erase(knot_id)


func clear_knot(id: String) -> void:
	if _handoff_leases.has(id):
		var lease: Dictionary = _handoff_leases[id]
		var tickets: Dictionary = lease.get("tickets", {})
		for body_id: String in tickets:
			revoke_control(body_id, tickets[body_id])
		var h_pin: Dictionary = lease.get("pin", {})
		if not h_pin.is_empty():
			retire_handle(h_pin, String(lease.get("actor", "")))
		_handoff_leases.erase(id)
	_knots.erase(id)
	_mutable_knots.erase(id)


func claim_cast(id: String) -> bool:
	if id.is_empty() or _casts.has(id):
		return false
	_casts[id] = true
	return true


func current_world_generation(id: String) -> int:
	var pin := world_address(id)
	return int(pin.get("generation", 0)) if not pin.is_empty() else int(_body_versions.get(id, {}).get("generation", 0))


## Deducts real liquid water shares from connected source world records into target_id
## without creating or losing a single milligram. Stops immediately when sources run dry.
func commit_advected_gather(sources: Array, target_id: String, requested_mg: int,
		flow_helper: Object = null) -> Dictionary:
	if requested_mg <= 0 or not _worlds.has(target_id) or sources.is_empty():
		return {"transferred_mg": 0, "lots": {}, "per_source_mg": {}, "source_exhausted": requested_mg > 0}
	var remaining := requested_mg
	var moved_lots := {}
	var per_source := {}
	for raw_id in sources:
		if remaining <= 0:
			break
		var src_id := String(raw_id)
		if src_id.is_empty() or src_id == target_id or not _worlds.has(src_id):
			continue
		var src := _worlds[src_id]
		var lot_keys := src._lots.keys()
		lot_keys.sort()
		var deducted_from_src := 0
		for lot_id: String in lot_keys:
			if remaining <= 0:
				break
			var avail := 0
			if flow_helper and flow_helper.has_method("liquid_mg"):
				avail = int(flow_helper.liquid_mg(src, lot_id))
			elif _issued.get(lot_id, {}).get("medium_profile") == "water":
				var frozen: int = src.components.get("water_cell", {}).get("ice_lots", {}).get(lot_id, 0)
				var film: int = src.components.get("surface", {}).get("layers", {}).get("water", {}).get("lot", {}).get(lot_id, 0)
				avail = maxi(0, int(src._lots.get(lot_id, 0)) - frozen - film)
			var take := mini(remaining, avail)
			if take > 0 and split_lot(src_id, target_id, lot_id, take):
				moved_lots[lot_id] = int(moved_lots.get(lot_id, 0)) + take
				deducted_from_src += take
				remaining -= take
		if deducted_from_src > 0:
			per_source[src_id] = deducted_from_src
			if is_instance_valid(src.engine_binding) and src.engine_binding.has_method("on_advected_water_deducted"):
				src.engine_binding.on_advected_water_deducted(deducted_from_src)
			elif flow_helper and flow_helper.has_method("refresh_profile"):
				flow_helper.refresh_profile(src)
	var actual := requested_mg - remaining
	return {"transferred_mg": actual, "lots": moved_lots, "per_source_mg": per_source,
		"source_exhausted": actual < requested_mg}


## Explicitly creates paid material shares up to the available creation budget.
## 0 mg can ever be issued beyond what account_id pays for.
func commit_arcane_creation(account_id: String, operation: String, target_id: String,
		lot_id: String, medium_profile: String, requested_mg: int, micro_per_mg: int = 1) -> Dictionary:
	if requested_mg <= 0 or micro_per_mg <= 0 or operation.is_empty() or lot_id.is_empty() \
			or medium_profile.is_empty() or not _worlds.has(target_id):
		return {"created_mg": 0, "lot_id": lot_id, "spent_micro": 0, "quota_exhausted": true}
	var source := account(account_id)
	if not source or source.unit not in ["material_kg", "mana"] or not source.transaction(operation).is_empty():
		return {"created_mg": 0, "lot_id": lot_id, "spent_micro": 0, "quota_exhausted": true}
	if _issued.has(lot_id):
		var meta: Dictionary = _issued[lot_id]
		if meta.get("medium_profile") != medium_profile or meta.get("source") != target_id \
				or meta.get("payer", account_id) != account_id or meta.get("micro_per_mg", micro_per_mg) != micro_per_mg:
			return {"created_mg": 0, "lot_id": lot_id, "spent_micro": 0, "quota_exhausted": true}
	@warning_ignore("integer_division")
	var affordable := source.available_micro / micro_per_mg
	var actual := mini(requested_mg, affordable)
	if actual <= 0:
		return {"created_mg": 0, "lot_id": lot_id, "spent_micro": 0, "quota_exhausted": true}
	var cost := actual * micro_per_mg
	if not source.spend(operation, source.unit, cost):
		return {"created_mg": 0, "lot_id": lot_id, "spent_micro": 0, "quota_exhausted": true}
	if not _issued.has(lot_id):
		_issued[lot_id] = {"source": target_id, "medium_profile": medium_profile, "issued_mg": actual}
	else:
		_issued[lot_id].issued_mg += actual
	_worlds[target_id]._lots[lot_id] = int(_worlds[target_id]._lots.get(lot_id, 0)) + actual
	return {"created_mg": actual, "lot_id": lot_id, "spent_micro": cost, "quota_exhausted": actual < requested_mg}


## Charge all accounts together. Existing AccountRecord operations retain their
## original typed, idempotent contract.
func spend_runtime_batch(operation: String, charges: Dictionary) -> bool:
	if operation.is_empty():
		return false
	var ids := charges.keys()
	ids.sort()
	for id in ids:
		var source := account(id)
		if not source or not charges[id] is int or charges[id] <= 0 or charges[id] > source.available_micro \
				or not source.transaction(operation).is_empty():
			return false
	# The ledger runs synchronously. AccountRecord emits no callbacks between
	# preflight and commit, so no other consumer can interleave a withdrawal.
	for id in ids:
		var source := account(id)
		source.spend(operation, source.unit, charges[id])
	return true
