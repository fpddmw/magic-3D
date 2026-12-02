extends Resource
## Presentation data. Carrier IDs bind visual instances to receipt-producing
## operations; emitter roles select how each volume follows its anchor.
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

func copy() -> Resource:
	return duplicate(true)
