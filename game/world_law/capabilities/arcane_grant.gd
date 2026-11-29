extends Node
## One externally supplied capability per relation. A capacity account lends N;
## a mana account (caster or stored reserve) pays the declared upkeep.
const Ledger = preload("res://world_law/world_ledger.gd")
signal availability_changed(available: bool)

var ledger: Ledger
var relation: Ledger.RelationRecord
var holder: Ledger.WorldRecord
var capability: String
var receipts: ChannelReceipt.TickQueue
var _account: Ledger.AccountRecord
var _operation: String
var _upkeep: int
var _fraction := 0.
var _sequence := 0
var _closed := false
var _has_provider := false


## A different cast can resolve the holder's grant ID through the shared ledger.
static func from_relation(book: Ledger, id: String) -> Node:
	var link := book.relation(id)
	return link.get_meta("arcane_grant") if link and link.has_meta("arcane_grant") else null


func grant_capability(book: Ledger, id: String, source_id: String, holder_id: String,
		ability: String, capacity_N: float, account: Ledger.AccountRecord,
		upkeep_micro_per_s: int, queue: ChannelReceipt.TickQueue, subject_id := "", live_supply := false) -> bool:
	if relation or not is_inside_tree() or not book or not queue or ability.is_empty():
		return false
	if not is_finite(capacity_N) or capacity_N <= 0. or not account or book.account(account.account_id) != account:
		return false
	var capacity_micro := roundi(capacity_N * 1000000.)
	if capacity_micro <= 0 or not book.world(holder_id):
		return false
	var supplier: Node3D
	if live_supply:
		var source := book.world(source_id)
		if not source or not is_instance_valid(source.engine_binding) or not source.engine_binding.is_inside_tree():
			return false
		supplier = source.engine_binding
	var endpoints: Dictionary[String, String] = {"source": source_id, "holder": holder_id}
	var beneficiary: PhysicsBody3D
	if not subject_id.is_empty():
		var subject := book.world(subject_id)
		if not subject or not is_instance_valid(subject.engine_binding) or not subject.engine_binding is PhysicsBody3D:
			return false
		beneficiary = subject.engine_binding
		endpoints["subject"] = subject_id
	match account.unit:
		"support_capacity":
			if upkeep_micro_per_s != 0 or account.available_micro < capacity_micro:
				return false
		"mana":
			if upkeep_micro_per_s <= 0 or account.available_micro <= 0:
				return false
		_: return false
	var conditions: Array[String] = [ability, "account/" + account.account_id, "live_supply" if live_supply else "reserve_supply"]
	var link := book.create_relation(id, endpoints, "arcane", "support_capacity", capacity_micro, conditions, [source_id])
	if not link:
		return false
	_operation = "%s/%d" % [id, get_instance_id()]
	if account.unit == "support_capacity" and not account.reserve(_operation, account.unit, capacity_micro):
		book.remove_relation(id)
		return false
	ledger = book
	holder = book.world(holder_id)
	relation = link
	relation.set_meta("arcane_grant", self)
	relation.supplied = true
	capability = ability
	receipts = queue
	_account = account
	_upkeep = upkeep_micro_per_s
	holder.grants.append(id)
	if supplier:
		supplier.tree_exiting.connect(sever_relation.bind("supply_lost"), CONNECT_ONE_SHOT)
	if beneficiary:
		beneficiary.tree_exiting.connect(sever_relation.bind("subject_lost"), CONNECT_ONE_SHOT)
	process_physics_priority = -100
	_publish({"grant_added": true}, "funded")
	return true


func is_active() -> bool:
	return (relation != null and not _closed and ledger.relation(relation.relation_id) == relation
		and relation.supplied and not relation.suppressed and relation.relation_id in holder.grants)


## This grant's entire force ceiling belongs to a single solver.
func bind_provider(provider: Node) -> bool:
	if not is_active() or _has_provider or not is_instance_valid(provider) or not provider.is_inside_tree() or provider.get_tree() != get_tree():
		return false
	_has_provider = true
	provider.tree_exiting.connect(sever_relation.bind("provider_released"), CONNECT_ONE_SHOT)
	return true


func _publish(changes: Dictionary, reason: String, actor_id := "") -> void:
	var receipt := ChannelReceipt.committed("%s/%d" % [_operation, _sequence],
		relation.endpoints.source if actor_id.is_empty() else actor_id, holder.world_id, capability, "arcane",
		{"relation_id": relation.relation_id}, {"reason": reason, "supplier": relation.endpoints.source}, changes)
	_sequence += 1
	receipt.account_refs.append(_account.account_id)
	receipts.enqueue(receipt)


func suppress_relation(suppressed := true, actor_id := "") -> bool:
	if not relation or _closed or not relation.supplied or ledger.relation(relation.relation_id) != relation or relation.suppressed == suppressed:
		return false
	if not actor_id.is_empty() and not (ledger.world(actor_id) or ledger.effect(actor_id)):
		return false
	relation.suppressed = suppressed
	if suppressed:
		holder.grants.erase(relation.relation_id)
		_publish({"grant_revoked": true, "suppressed": true}, "suppressed", actor_id)
	else:
		holder.grants.append(relation.relation_id)
		_publish({"grant_added": true}, "resumed", actor_id)
	availability_changed.emit(is_active())
	return true


func sever_relation(reason := "severed", actor_id := "") -> bool:
	if not relation or _closed:
		return false
	if not actor_id.is_empty() and not (ledger.world(actor_id) or ledger.effect(actor_id)):
		return false
	_closed = true
	relation.supplied = false
	relation.remove_meta("arcane_grant")
	if ledger.relation(relation.relation_id) == relation:
		ledger.remove_relation(relation.relation_id)
	if _account.unit == "support_capacity":
		_account.release(_operation)
	_publish({"grant_revoked": true}, reason, actor_id)
	availability_changed.emit(false)
	set_physics_process(false)
	return true


func _physics_process(dt: float) -> void:
	if not relation or _closed:
		return
	if ledger.relation(relation.relation_id) != relation or not relation.supplied:
		sever_relation("supply_lost")
		return
	if not is_active() or _upkeep == 0:
		return
	var due := _fraction + dt * _upkeep
	var whole := floori(due + 1e-9)
	_fraction = maxf(0., due - whole)
	if whole > 0:
		var tick_id := "%s/upkeep/%d" % [_operation, Engine.get_physics_frames()]
		if not _account.spend(tick_id, "mana", whole):
			sever_relation("depleted")


func _exit_tree() -> void:
	sever_relation("source_released")
