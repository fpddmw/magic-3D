class_name GravityCounteract
extends RefCounted
## Metered acceleration law. A proxy supplies the volume and native overlap;
## the account owns the mana and each funded step owns its transient forces.
const Ledger = preload("res://world_law/world_ledger.gd")
const Scales = preload("res://world_law/physics_scales_v0_4.gd")
const Contact = preload("res://world_law/capabilities/world_contact.gd")
const ABILITY := "gravity_counteract"

static var _claim_tick := -1
static var _claimed: Dictionary[int, bool]

var volume_m3: float:
	get: return _volume_m3
var delta_g_vec: Vector3:
	get: return _delta_g_vec
var mana_rate_micro_s: int:
	get: return _rate
var spent_micro: int:
	get: return _spent
var funded_steps: int:
	get: return _funded_steps
var active: bool:
	get: return _active

var _volume_m3: float
var _delta_g_vec: Vector3
var _rate: int
var _elapsed_s: float
var _spent: int
var _funded_steps: int
var _funded_tick := -1
var _funded_dt: float
var _active := false
var _account: Ledger.AccountRecord
var _region: Ledger.WorldRecord
var _queue: ChannelReceipt.TickQueue


func configure(book: Ledger, region: Ledger.WorldRecord, volume: float, delta_g: Vector3,
		account: Ledger.AccountRecord, queue: ChannelReceipt.TickQueue) -> bool:
	if _region or not book or not region or book.world(region.world_id) != region or not queue:
		return false
	if not account or account.unit != "mana" or book.account(account.account_id) != account:
		return false
	if not is_finite(volume) or volume <= 0. or not delta_g.is_finite() or not is_finite(delta_g.length()):
		return false
	_volume_m3 = volume
	_delta_g_vec = delta_g
	_rate = Scales.gravity_mana_rate_micro_s(volume, delta_g.length())
	_region = region
	_account = account
	_queue = queue
	_active = true
	return true


func fund_step(dt: float, admitted_payment_micro := -1) -> bool:
	if not _active or dt <= 0. or not is_finite(dt):
		return false
	var tick := Engine.get_physics_frames()
	if _funded_tick == tick:
		return true
	# Round the cumulative tariff, preserving fractional micro-units across ticks.
	var elapsed := _elapsed_s + dt
	var due := admitted_payment_micro if admitted_payment_micro >= 0 else roundi(_rate * elapsed) - _spent
	if admitted_payment_micro < 0 and (_account.available_micro == 0 or (due > 0 and not _account.spend(
			"gravity/%s/%d" % [_region.world_id, _funded_steps], "mana", due))):
		release("mana_exhausted" if _account.available_micro == 0 else "insufficient_mana")
		return false
	_elapsed_s = elapsed
	_spent += due
	_funded_steps += 1
	_funded_tick = tick
	_funded_dt = dt
	return true


func apply_to(body: PhysicsBody3D) -> void:
	var tick := Engine.get_physics_frames()
	if not _active or _funded_tick != tick or not is_instance_valid(body) or body.is_queued_for_deletion():
		return
	if body is RigidBody3D:
		if body.freeze:
			return
	elif not body is CharacterBody3D:
		return
	# The first funded zone visiting a body in a tick is its only settler.
	# This also deduplicates a single body's multiple intersecting shapes.
	if tick != _claim_tick:
		_claim_tick = tick
		_claimed.clear()
	var id := body.get_instance_id()
	if _claimed.has(id):
		return
	_claimed[id] = true
	if body is RigidBody3D:
		body.sleeping = false
		body.apply_central_force(body.mass * _delta_g_vec)
		Contact.record_input(body,body.mass*_delta_g_vec*_funded_dt,Vector3.ZERO,false)
	else:
		var character := body as CharacterBody3D
		character.velocity += _delta_g_vec * _funded_dt


func release(reason := "released") -> void:
	if not _active:
		return
	_active = false
	var id := _region.world_id
	var receipt := ChannelReceipt.committed(id + "/end", id, id, ABILITY, "mechanical",
		{"region_key": "gravity_zone", "position": _region.geometry.center},
		{"volume_m3": _volume_m3, "delta_g_m_s2": _delta_g_vec, "mana_rate_micro_s": _rate,
		"spent_micro": _spent, "funded_steps": _funded_steps, "reason": reason}, {"field_ended": true})
	receipt.account_refs.append(_account.account_id)
	_queue.enqueue(receipt)
