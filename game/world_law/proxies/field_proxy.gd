extends Node3D
## A world-space Region with independently limited impulse, positive work and
## anchor reaction. The supplied law and budget are the already admitted inputs.
const Field = preload("res://world_law/finite_field.gd")
const Ledger = preload("res://world_law/world_ledger.gd")

var effect: Ledger.EffectRecord
## FiniteField collects world_body, then visits this optional extra mass port.
var player: CharacterBody3D:
	get:
		if is_instance_valid(_arena) and is_instance_valid(_arena.player) and not _arena.player.is_in_group("world_body"):
			return _arena.player
		return null
var _arena
var _law: Dictionary
var _balance: Dictionary
var _receipts: ChannelReceipt.TickQueue
var _active := false
var _funded_ratio: float


func attach(arena, id: String, law: Dictionary, impulse_Ns: float, work_J: float,
		reaction_Ns: float, queue: ChannelReceipt.TickQueue, funded_ratio := 1.) -> bool:
	if effect or not is_inside_tree() or not arena is Node3D or not arena.is_inside_tree() or arena.get_world_3d() != get_world_3d():
		return false
	if not queue or not law.get("Subjects") is Dictionary or not law.get("Relations") is Dictionary:
		return false
	var subjects: Dictionary = law.Subjects
	var rel: Dictionary = law.Relations
	if not subjects.has_all(["radius_m", "max_receivers"]) or not rel.has_all(["direction", "softening_m", "peak_m_s2"]):
		return false
	for amount in [subjects.radius_m, subjects.max_receivers, rel.softening_m, rel.peak_m_s2, impulse_Ns, work_J, reaction_Ns, funded_ratio]:
		if typeof(amount) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(amount) or amount <= 0.:
			return false
	if subjects.max_receivers != floor(subjects.max_receivers) or rel.direction not in ["radial_in", "radial_out"] or funded_ratio > 1.:
		return false
	var micro := floori(impulse_Ns * 1000000.)
	var ledger: Ledger = arena.world.ledger
	effect = ledger.create_effect(id, "funded_region", "mechanical", "kinetic", micro)
	if not effect:
		return false
	_arena = arena
	_funded_ratio = funded_ratio
	_receipts = queue
	_law = law.duplicate(true)
	_balance = {"impulse": micro / 1000000., "work": work_J, "reaction": reaction_Ns}
	effect.geometry = {"carrier": "Region", "center": global_position, "radius_m": subjects.radius_m}
	_active = true
	return true


func _physics_process(dt: float) -> void:
	if not _active:
		return
	if not is_instance_valid(_arena) or not _arena.is_inside_tree():
		release()
		return
	effect.geometry.center = global_position
	var outcome := Field.submit(self, _law, global_position, _funded_ratio, dt, _balance)
	effect.remaining_micro = floori(_balance.impulse * 1000000.)
	for sample in outcome.receipts:
		var body := _arena.get_node(sample.key) as PhysicsBody3D
		var receipt := ChannelReceipt.committed("%s/%d/%d" % [effect.effect_id, body.get_instance_id(), Engine.get_physics_frames()],
			effect.effect_id, ChannelReceipt.body_id(body), "field_acceleration", "mechanical",
			{"region_key": "field", "position": sample.point, "center": global_position},
			{"mass_kg": sample.mass, "requested_impulse_Ns": sample.requested},
			{"applied_impulse_Ns": sample.delivered})
		_receipts.enqueue(receipt)
	if effect.remaining_micro <= 0 or _balance.work <= 0.0000001 or _balance.reaction <= 0.0000001:
		release()


func release() -> void:
	if not _active:
		return
	_active = false
	var unused := effect.remaining_micro
	effect.remaining_micro = 0
	var receipt := ChannelReceipt.committed(effect.effect_id + "/end", effect.effect_id, effect.effect_id,
		"field_acceleration", "mechanical", {"region_key": "field", "position": effect.geometry.center},
		{"unused_impulse_micro": unused}, {"field_ended": true})
	_receipts.enqueue(receipt)


func _exit_tree() -> void:
	release()
