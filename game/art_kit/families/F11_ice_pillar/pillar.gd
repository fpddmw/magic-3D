extends Node3D
## Sample only the committed solid fraction. A fully frozen carrier needs no ticking.

const BLOCK_CHUNKS := "res://art_kit/chunks/H01_block_chunks/manifest.json"
const PANEL_CHUNKS := "res://art_kit/chunks/F08_panel_chunks/manifest.json"
const SEED_HEIGHT_RATIO := 0.015
const IceFloe = preload("ice_floe.gd")
const SheetSurface = preload("res://art_kit/media/ice/ice_surface_stylized.tres")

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
var _sheet_optics: ShaderMaterial
var _sheet_installed := false
var sheet_extent: Vector3
var sheet_waterline: float
var sheet_fill := 0.0
var growth_key := -1
var freeze_key := -1


func _ready() -> void:
	front = front_material.duplicate()
	front.set_shader_parameter("growing_carrier", true)
	_select_form()
	var template := surface as ShaderMaterial
	_sheet_optics = (SheetSurface if template == null else template).duplicate()
	_sheet_optics.render_priority = 2
	_sheet_optics.set_shader_parameter("edge_frost_gain", .64)
	_sheet_optics.set_shader_parameter("transmission", .73)
	sheet = MeshInstance3D.new()
	sheet.name = "WaterlineSheet"
	sheet.mesh = IceFloe.warmup()
	sheet.material_override = _sheet_optics
	sheet.hide()
	add_child(sheet)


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
	if _sheet_installed: return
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
	if sheet == null or extent.x <= 0.0 or extent.y <= 0.0 or extent.z <= 0.0:
		return
	if _sheet_installed and sheet_extent.is_equal_approx(extent) and is_equal_approx(sheet_waterline, waterline):
		return
	$Carrier.hide()
	if not _sheet_installed:
		sheet_fill = 0.0
		sheet.hide()
		for key in 8:
			sheet.set_blend_shape_value(key, 0.0)
	_sheet_installed = true
	sheet_extent = extent
	sheet_waterline = waterline
	sheet.scale = extent
	sheet.position.y = lerpf(waterline, extent.y - .028, sheet_fill)
	_sheet_optics.set_shader_parameter("slab_thickness_m", extent.y * .84)


func reset_waterline_sheet() -> void:
	_sheet_installed = false
	sheet.hide()
	sheet_fill = 0.0
	$Carrier.show()
	phase_fraction = 0.0


func advance_sheet(delta: float) -> void:
	if not _sheet_installed:
		return
	sheet_fill = move_toward(sheet_fill, phase_fraction, delta * 4.8)
	sheet.visible = sheet_fill > .001
	for key in 8:
		sheet.set_blend_shape_value(key, maxf(0.0, 1.0 - absf(8.0 * sheet_fill - key)))
	sheet.position.y = lerpf(sheet_waterline, sheet_extent.y - .028, sheet_fill)
