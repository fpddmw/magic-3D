class_name SpellPresentationSpec
extends Resource
## Data crossing the presentation boundary. Operation selects a law provider port.
## A family tag is for diagnostics and audio routing.

enum Operation { FRONT, GUIDED_MOTION, PHASE_CHANGE, FIELD }
enum Motion { GATHER, DISPERSE, HOLD, REVERSE, DIRECT }

@export var family: StringName
@export var operation: Operation
@export var tier := 2
@export var ground_color := Color("#7bd3db")
@export var core_color := Color("#d2fafd")
@export var umbra_color := Color("#120b20")
@export var fluid_color := Color("#7bd3db")
@export var light_color := Color("#7bd3db")
@export var sigil_hdr := 1.1
@export var core_hdr := 4.2
@export var motion_signature: Motion = Motion.DIRECT
@export var main_atlas: Texture2D
@export var impact_atlas: Texture2D
@export var carrier: PackedScene
@export var material: Material
@export var mark_kind := 0
@export var width_m := 3.8
@export var light_energy := 3.0
@export var light_radius := 6.0
@export_range(0.1, 5.0) var light_height := 1.4
@export var moon_factor := 0.36
@export var cast_rate := 1.0
@export var ritual_hold_s := 0.0
@export var law: Dictionary

func valid() -> bool:
	return family != &"" and tier in [2, 3] and main_atlas != null and impact_atlas != null \
		and cast_rate > 0.0 and core_hdr > 1.5 and width_m > 0.0 and light_radius > 0.0 \
		and moon_factor >= 0.0 and moon_factor <= 1.0 and not law.is_empty()
