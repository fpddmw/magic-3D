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
var sheet: MeshInstance3D
var sheet_extent: Vector3
var sheet_waterline: float
var sheet_fill := 0.0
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
	if is_instance_valid(sheet): return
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


## The bridge shares the cell's paid horizontal extent. The cap nucleates at the
## free surface, then the keel thickens. Other F11 carriers keep their morphs.
func install_waterline_sheet(extent: Vector3, waterline: float) -> void:
	$Carrier.hide()
	var optics:=surface.duplicate() as ShaderMaterial
	optics.render_priority=2
	optics.set_shader_parameter("slab_thickness_m",extent.y*.84)
	optics.set_shader_parameter("edge_frost_gain",.64)
	optics.set_shader_parameter("transmission",.73)
	var floe:=MeshInstance3D.new()
	floe.mesh=preload("ice_floe.gd").make(extent,optics)
	add_child(floe)
	sheet=floe
	sheet_extent=extent
	sheet_waterline=waterline
	sheet.visible=false
	sheet_fill=0.

func advance_sheet(delta:float)->void:
	if not is_instance_valid(sheet): return
	if is_equal_approx(sheet_fill,phase_fraction) and sheet.visible: return
	sheet_fill=move_toward(sheet_fill,phase_fraction,delta*4.8)
	sheet.visible=sheet_fill>.001
	var f:=maxf(.001,sheet_fill)
	for k in 8:
		sheet.set_blend_shape_value(k,maxf(0.,1.-absf(8.*f-k)))
	sheet.position.y=lerpf(sheet_waterline,sheet_extent.y-.028,f)
