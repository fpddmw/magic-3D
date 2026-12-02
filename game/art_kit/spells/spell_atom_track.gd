extends Resource
## Presentation data. Carrier IDs bind visual instances to receipt-producing
## operations; emitter roles select how each volume follows its anchor.
@export var windup_atoms: Array[Dictionary] = []
@export var active_atoms: Array[Dictionary] = []
@export var stream_atoms: Array[Dictionary] = []
@export var receipt_atoms: Array[Dictionary] = []
@export var exit_atoms: Array[Dictionary] = []
@export var readout_bindings: Array[Dictionary] = []
@export var release_modes: Dictionary
@export var ground_sigil: Dictionary
@export var carrier_atoms: Array[Dictionary] = []
@export var tether_veils: Dictionary
@export var fluid_volumes: Array[Dictionary] = []
@export var particles: Dictionary
@export var light_takeover: Dictionary
@export var camera_cue: Dictionary
@export var decal_mark: Dictionary
@export var audio: Dictionary
@export var pose: Dictionary
@export var preview_camera: Dictionary

func copy() -> Resource:
	return duplicate(true)


func effects_for(event: String, step_id := "") -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for atom in receipt_atoms:
		if atom.get("event", "") == event and atom.get("source", step_id) == step_id:
			result.append(atom)
	return result


func bindings_for(kind: StringName, step_id := "") -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for binding in readout_bindings:
		if StringName(binding.get("signal", "")) == kind and binding.get("source", step_id) == step_id:
			result.append(binding)
	return result
