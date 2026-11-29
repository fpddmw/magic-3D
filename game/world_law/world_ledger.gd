extends RefCounted
## One ledger per world. All material transfers keep the original lot ID.
## Quantities are integers: mass in mg and accounts in millionths of their named unit.
const ACCOUNT_UNITS = ["mana", "material_kg", "kinetic", "thermal_J", "electric", "info", "support_capacity"]


class WorldRecord:
	var world_id: String
	var origin: String
	var engine_binding: Node3D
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
	record.engine_binding = binding
	_worlds[id] = record
	return record


func issue_lot(holder: String, lot_id: String, medium_profile: String, mass_mg: int) -> bool:
	if not _worlds.has(holder) or lot_id.is_empty() or _issued.has(lot_id):
		return false
	if medium_profile.is_empty() or mass_mg <= 0:
		return false
	_issued[lot_id] = {"source": holder, "medium_profile": medium_profile, "issued_mg": mass_mg}
	_worlds[holder]._lots[lot_id] = mass_mg
	return true


func lot_origin(lot_id: String) -> Dictionary:
	return _issued.get(lot_id, {}).duplicate()


func split_lot(source: String, receiver: String, lot_id: String, mass_mg: int) -> bool:
	if source == receiver or not _worlds.has(source) or not _worlds.has(receiver):
		return false
	var held := _worlds[source]._lots
	var available: int = held.get(lot_id, 0)
	if mass_mg <= 0 or mass_mg > available:
		return false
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
