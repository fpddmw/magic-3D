class_name IceAtomContractV2
extends Node3D
## GS1 Ice v2 Five-Interface Presentation Contract (bind / sample / capture_visual / transition / settle).
## Strictly decoupled from cast_lifecycle: A/B/C/D atoms NEVER require cast_id!

var phenomenon_id: StringName = &""
var phenomenon_generation: int = 1
var world_id: StringName = &""
var world_generation: int = 1
var lease_id: int = 0
var lease_generation: int = 1
var bound_cast_id: StringName = &"" # Optional diagnostic tag ONLY; empty ("") for aura & climate!
var provenance_tag: StringName = &"SYNTHETIC_SAMPLE"
var active_state: StringName = &"idle"


func bind(context: Dictionary) -> void:
	# Forbidden check: A/B/C/D atoms must work identically when cast_id is absent/empty!
	phenomenon_id = StringName(context.get("phenomenon_id", &"phenom_unnamed"))
	phenomenon_generation = int(context.get("phenomenon_generation", 1))
	world_id = StringName(context.get("world_id", &""))
	world_generation = int(context.get("world_generation", 1))
	lease_id = int(context.get("lease_id", 0))
	lease_generation = int(context.get("lease_generation", lease_generation))
	bound_cast_id = StringName(context.get("cast_id", &""))
	provenance_tag = StringName(context.get("provenance_tag", &"JOLT_LIVE"))
	active_state = &"bound"
	_on_bind(context)


func sample(readout: Dictionary, dt: float) -> void:
	var incoming_lease_gen := int(readout.get("lease_generation", lease_generation))
	if incoming_lease_gen != lease_generation:
		# Stale delayed event from an old lease generation -> safely drop (P0-T04)!
		return
	_on_sample(readout, dt)


func capture_visual() -> Dictionary:
	var snap := _on_capture_visual()
	snap["phenomenon_id"] = phenomenon_id
	snap["world_id"] = world_id
	snap["lease_generation"] = lease_generation
	snap["active_state"] = active_state
	snap.make_read_only()
	return snap


func transition(next_mode: StringName, payload: Dictionary = {}) -> void:
	var prev_state := active_state
	_on_transition(next_mode, payload)
	if active_state == prev_state:
		active_state = next_mode


func settle() -> bool:
	var done := _on_settle()
	if done and active_state != &"settled":
		active_state = &"settled"
		lease_generation += 1
	return done


func _on_bind(_context: Dictionary) -> void:
	pass


func _on_sample(_readout: Dictionary, _dt: float) -> void:
	pass


func _on_capture_visual() -> Dictionary:
	return {}


func _on_transition(_next_mode: StringName, _payload: Dictionary) -> void:
	pass


func _on_settle() -> bool:
	return true
