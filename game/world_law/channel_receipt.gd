class_name ChannelReceipt
extends RefCounted
## A description of an already committed change. Reading or draining it applies no forces.
var receipt_id: String
var commit_tick := -1
var source: String
var receivers: Array[String]
var capability: String
var channel: String
var locality: Dictionary
var facts: Dictionary
var changes: Dictionary
var account_refs: Array[String]


func is_valid() -> bool:
	return (
		not receipt_id.is_empty() and commit_tick >= 0 and not source.is_empty()
		and not capability.is_empty() and not channel.is_empty()
		and not receivers.is_empty() and "" not in receivers and "" not in account_refs
	)


func snapshot() -> ChannelReceipt:
	var copy := ChannelReceipt.new()
	copy.receipt_id = receipt_id
	copy.commit_tick = commit_tick
	copy.source = source
	copy.receivers = receivers.duplicate()
	copy.capability = capability
	copy.channel = channel
	copy.locality = locality.duplicate(true)
	copy.facts = facts.duplicate(true)
	copy.changes = changes.duplicate(true)
	copy.account_refs = account_refs.duplicate()
	return copy


class TickQueue:
	var _tick := -1
	var _seen: Dictionary[String, bool]
	var _pending: Array[ChannelReceipt]

	func enqueue(receipt: ChannelReceipt) -> bool:
		if receipt == null or not receipt.is_valid() or receipt.commit_tick < _tick:
			return false
		if receipt.commit_tick > _tick:
			_tick = receipt.commit_tick
			_seen.clear()
		if _seen.has(receipt.receipt_id):
			return false
		_seen[receipt.receipt_id] = true
		_pending.append(receipt.snapshot())
		return true

	func drain() -> Array[ChannelReceipt]:
		var committed := _pending
		_pending = []
		return committed
