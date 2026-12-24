extends RefCounted
## One compact upload for independent consumers of the same dispersed
## stream. The previous trajectories are indexed by lineage, never by row.
signal updated
const ROWS := 768 # incoming, mobile condensate, detached surface shares
const COLS := 7
const HISTORY := 8

var subject := ""
var texture: ImageTexture
var count := 0
var bounds := AABB()
var _generation := -1
var _revision := -1
var _ring: Array[Dictionary] = []
var _cursor := 0
var _source := ""
var _image := Image.create(COLS, ROWS, false, Image.FORMAT_RGBAF)


func _init(id: String) -> void:
	subject = id
	for i in HISTORY: _ring.append({})


func reset_source() -> void:
	count = 0
	_cursor = 0
	_generation = -1
	_revision = -1
	_source = ""
	for row in _ring: row.clear()
	updated.emit()


func read_flow(kind: StringName, packet: Dictionary) -> void:
	if kind != &"flow_transfer" or packet.get("world_id") != subject or not packet.has("dispersed"): return
	var generation: int = packet.world_generation
	var revision: int = packet.revision
	if generation < _generation or (generation == _generation and revision <= _revision): return
	# No ribbons across a replaced domain or a gap in observation.
	if _source != packet.lot or generation != _generation or revision != _revision + 1:
		reset_source()
		_source = packet.lot
	_generation = generation
	_revision = revision
	var row := 0
	var extent := AABB()
	var width := 0.
	var speed := 0.
	var recent := _ring[(_cursor + 7) % HISTORY]
	var before := _ring[(_cursor + 6) % HISTORY]
	var middle := _ring[(_cursor + 4) % HISTORY]
	var oldest := _ring[_cursor]
	var now := {}
	for group: Dictionary in packet.dispersed:
		var positions: PackedVector3Array = group.position
		var velocities: PackedVector3Array = group.velocity
		var seeds: PackedInt64Array = group.seeds
		var radii: PackedFloat32Array = group.radii_m
		var masses: PackedInt64Array = group.masses_mg
		for i in positions.size():
			var p := positions[i]
			var v := velocities[i]
			var id := seeds[i]
			var sample := Color(p.x,p.y,p.z,radii[i])
			var prior: Vector3 = group.previous[i]
			var older: Vector3 = group.earlier[i]
			var one: Color = recent.get(id, Color(prior.x,prior.y,prior.z,radii[i]))
			var two: Color = before.get(id, Color(older.x,older.y,older.z,radii[i]))
			var four: Color = middle.get(id, two)
			var eight: Color = oldest.get(id, four)
			# Include every trajectory knot and the spread of older, looser
			# samples. Culling must follow the water even outside the lab.
			if row == 0: extent = AABB(p,Vector3.ZERO)
			extent = extent.expand(p).expand(Vector3(one.r,one.g,one.b)).expand(Vector3(two.r,two.g,two.b))
			extent = extent.expand(Vector3(four.r,four.g,four.b)).expand(Vector3(eight.r,eight.g,eight.b))
			width = maxf(width, maxf(sample.a,maxf(maxf(one.a,two.a),maxf(four.a,eight.a))))
			speed = maxf(speed, v.length_squared())
			now[id] = sample
			_image.set_pixel(0,row,sample)
			_image.set_pixel(1,row,one)
			_image.set_pixel(2,row,two)
			_image.set_pixel(3,row,four)
			_image.set_pixel(4,row,eight)
			_image.set_pixel(5,row,Color(v.x,v.y,v.z,id % 65521))
			_image.set_pixel(6,row,Color(masses[i] / 1.e6,packet.dt_s,packet.bed_y,0.))
			row += 1
	_ring[_cursor] = now
	_cursor = (_cursor + 1) % HISTORY
	count = row
	if count:
		# Full brush width range and the velocity stretch of the near bead.
		bounds = extent.grow(width + .24 + .002 * sqrt(speed))
		if not texture: texture = ImageTexture.create_from_image(_image)
		else: texture.update(_image)
	updated.emit()
