extends Node3D
## Sample only the committed solid fraction. A fully frozen carrier needs no ticking.

const BLOCK_CHUNKS := "res://art_kit/chunks/H01_block_chunks/manifest.json"
const PANEL_CHUNKS := "res://art_kit/chunks/F08_panel_chunks/manifest.json"
const SEED_HEIGHT_RATIO := 0.015

@export var surface: Material
@export var front_material: ShaderMaterial
@export_enum("Column", "FrozenPanel") var form := "Column":
	set(value):
		form = value
		if is_node_ready():
			_select_form()

@export_range(0.0, 1.0) var phase_fraction := 1.0:
	set(value):
		phase_fraction = clampf(value, 0.0, 1.0)
		if skin:
			_sample_front()

var skin: MeshInstance3D
var front: ShaderMaterial
var growth_key := -1
var freeze_key := -1


func _ready() -> void:
	front = front_material.duplicate()
	front.set_shader_parameter("growing_carrier", true)
	_select_form()


func _select_form() -> void:
	for node in $Carrier.find_children("*", "MeshInstance3D", true, false):
		var piece := node as MeshInstance3D
		piece.visible = piece.name == form
		if piece.visible:
			skin = piece
			piece.material_override = surface
			piece.material_overlay = front
	growth_key = skin.find_blend_shape_by_name("grow_from_base")
	freeze_key = skin.find_blend_shape_by_name("freeze_front")
	_sample_front()


func set_phase_fraction(fraction: float) -> void:
	phase_fraction = fraction


func _sample_front() -> void:
	skin.visible = phase_fraction >= SEED_HEIGHT_RATIO
	var folded := clampf((1.0 - phase_fraction) / (1.0 - SEED_HEIGHT_RATIO), 0.0, 1.0)
	skin.set_blend_shape_value(growth_key, folded)
	skin.set_blend_shape_value(freeze_key, 1.0 - phase_fraction)
	front.set_shader_parameter("phase_fraction", phase_fraction)


## Rest-pose template -> carrier-local. Apply the same transform to meshes, COMs and hulls.
func chunk_reference() -> Dictionary:
	if form == "FrozenPanel":
		return {"manifest": PANEL_CHUNKS, "carrier_from_template": $PanelChunks.transform}
	return {"manifest": BLOCK_CHUNKS, "carrier_from_template": $BlockChunks.transform}
