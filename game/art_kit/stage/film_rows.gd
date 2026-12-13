extends RefCounted
## Local, bounded cache for one full film grid. Compare the integer rows
## themselves, never a hash or a list of dirty cells supplied by the writer.
var _cells := PackedInt32Array()
var _dims := Vector2i.ZERO
var _cap := 0
var _total := 0


func changed(grid: Dictionary) -> PackedInt32Array:
	var dims: Vector2i = grid.dims
	var cells: PackedInt32Array = grid.cells_mg
	var rows := PackedInt32Array()
	var reset: bool = dims != _dims or grid.capacity_mg != _cap
	for z in dims.y:
		var a := z * dims.x
		var b := a + dims.x
		if reset or cells.slice(a, b) != _cells.slice(a, b):
			rows.append(z)
	return rows


func remember(grid: Dictionary, mass_mg: int) -> void:
	_dims = grid.dims
	_cap = grid.capacity_mg
	_cells = grid.cells_mg.duplicate()
	_total = mass_mg


func validate(grid: Dictionary, mass_mg: int) -> bool:
	var cells: PackedInt32Array = grid.cells_mg
	var cap: int = grid.capacity_mg
	var dims: Vector2i = grid.dims
	var same := dims == _dims and cap == _cap
	var sum := _total if same else 0
	for z in changed(grid):
		var a := z * dims.x
		var b := a + dims.x
		if same:
			for mg in _cells.slice(a, b): sum -= mg
		for mg in cells.slice(a, b):
			if mg < 0 or mg > cap: return false
			sum += mg
	if sum != mass_mg: return false
	remember(grid, mass_mg)
	return true
