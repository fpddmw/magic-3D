extends Node
## A surface consumer, independent of the flowing liquid and of the caster.
## Bind local material instances of the receiver only, never a shared library.
const FilmRows = preload("res://art_kit/stage/film_rows.gd")
@export var receiver_id := ""
var _rows := FilmRows.new()
var _pixels := PackedByteArray()
var _receivers: Array[ShaderMaterial] = []
var _mask: ImageTexture
var _origin := Vector3.ZERO
var _extent := Vector2.ONE
var _scale := 0.
var _generation := 0
var _visible := true
var _wet := false


func reset_source() -> void:
	_rows = FilmRows.new()
	_generation = 0
	_wet = false
	for surface in _receivers: _sync(surface)


func bind(surface: ShaderMaterial) -> void:
	if not surface or surface in _receivers: return
	_receivers.append(surface)
	_sync(surface)


func set_enabled(value: bool) -> void:
	if value == _visible: return
	_visible = value
	for surface in _receivers: surface.set_shader_parameter("film_enabled", _visible and _wet)


func _sync(surface: ShaderMaterial) -> void:
	surface.set_shader_parameter("film_enabled", _visible and _wet)
	if not _mask: return
	surface.set_shader_parameter("film_cells", _mask)
	surface.set_shader_parameter("film_origin", _origin)
	surface.set_shader_parameter("film_extent", _extent)
	surface.set_shader_parameter("film_max_mm", _scale)


func read(kind: StringName, p: Dictionary) -> void:
	if kind != &"surface_deposit" or p.world_id != receiver_id or not p.has("film_grid"): return
	var generation: int = p.get("world_generation", 0)
	if generation < _generation: return
	_generation = generation
	var grid: Dictionary = p.film_grid
	var dims: Vector2i = grid.dims
	var cells: PackedInt32Array = grid.cells_mg
	_wet = p.mass_mg > 0
	_origin = grid.origin
	_extent = Vector2(dims)*grid.pitch_m
	_scale = grid.capacity_mg / (1000. * grid.density_kg_m3 * grid.pitch_m * grid.pitch_m)
	# Retain an independent snapshot. An atom may have missed any number
	# of publications while detached. A capacity change invalidates all rows.
	var dirty := _rows.changed(grid)
	if dirty.is_empty():
		for surface in _receivers: _sync(surface)
		return
	_pixels.resize(cells.size())
	var ratio: float = 255. / grid.capacity_mg
	for z in dirty:
		var start := z * dims.x
		for i in range(start, start + dims.x): _pixels[i] = roundi(cells[i]*ratio)
	_rows.remember(grid, p.mass_mg)
	var img := Image.create_from_data(dims.x,dims.y,false,Image.FORMAT_R8,_pixels)
	if not _mask or _mask.get_size() != Vector2(dims):
		_mask = ImageTexture.create_from_image(img)
	else:
		_mask.update(img)
	for surface in _receivers: _sync(surface)
