extends Node3D
## Current exterior of a closed material volume. The surface is in its
## formation chart. A change of pose keeps all pigment and fracture detail.
@export var finish: Material:
	set(value):
		# A shared template cannot own a changing texture for several bodies.
		finish = value.duplicate() if value and value.get_meta("sample_stock",false) else value
var _parts := {}
var _known := PackedFloat64Array([0.])
var _inspection: Material
var _state: ImageTexture
var _ranges := {}


func inspect(override: Material) -> void:
	_inspection = override
	for key in _parts:
		var part: MeshInstance3D = _parts[key]
		part.material_override = _inspection if _inspection else finish
		if not _inspection and _ranges.has(key): part.set_instance_shader_parameter("chart_range",_ranges[key])


static func _point(raw: PackedByteArray, at: int) -> Vector3:
	return Vector3(raw.decode_float(at),raw.decode_float(at+4),raw.decode_float(at+8))


static func _surface(raw: PackedByteArray, at: int, n: int) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var edges := PackedVector2Array()
	vertices.resize(n*3)
	normals.resize(n*3)
	edges.resize(n*3)
	for k in n:
		var normal := _point(raw,at+36)
		var fresh := raw.decode_float(at+48)
		for j in 3:
			vertices[3*k+j] = _point(raw,at+j*12)
			normals[3*k+j] = normal
			edges[3*k+j] = Vector2(fresh,0.)
		at += 52
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV2] = edges
	var surface := ArrayMesh.new()
	surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return surface


func _surface_state(stock) -> bool:
	var raw: PackedByteArray = stock.sample_surface_state()
	if raw.size()<32 or raw.size()%32: return false
	var n := raw.size()>>5
	# Passive stone needs no per-vertex sampling before first incandescence.
	var minimum: float = finish.get_meta("min_glow_k",0.)
	if not _state and minimum>0.:
		var i := 0
		while i<n and raw.decode_float(i*32+16)<minimum: i+=1
		if i==n: return true
	var image := Image.create_from_data(2,n,false,Image.FORMAT_RGBAF,raw)
	if not _state or _state.get_height()!=n:
		_state = ImageTexture.create_from_image(image)
		finish.set_shader_parameter("measurements",_state)
	else: _state.update(image)
	_ranges.clear()
	var first := 0
	while first<n:
		var key := int(raw.decode_float(first*32+12))
		var end := first+1
		while end<n and int(raw.decode_float(end*32+12))==key: end+=1
		_ranges[key] = Vector2(first,end)
		first=end
	return true


func observe(stock) -> bool:
	if finish is ShaderMaterial and finish.get_meta("sample_stock",false) and not _surface_state(stock): return false
	var data: PackedByteArray = stock.read_surface(_known)
	if data.size()<4: return false
	var count := data.decode_u32(0)
	var cursor := 4
	var seen := {}
	var next := PackedFloat64Array([count])
	for i in count:
		if cursor+76>data.size(): return false
		var key := data.decode_u32(cursor)
		var stamp := data.decode_u32(cursor+4)
		var faces := data.decode_u32(cursor+72)
		next.append(key)
		next.append(stamp)
		var body := _parts.get(key) as MeshInstance3D
		if not body:
			if not faces: return false
			body = MeshInstance3D.new()
			body.top_level = true
			body.material_override = _inspection if _inspection else finish
			body.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
			add_child(body)
		var basis := Basis(_point(data,cursor+20),_point(data,cursor+32),_point(data,cursor+44))
		body.global_transform = Transform3D(basis,_point(data,cursor+8))
		cursor += 76
		if cursor+faces*52>data.size(): return false
		if faces: body.mesh = _surface(data,cursor,faces)
		cursor += 52*faces
		if _ranges.has(key) and not _inspection:
			body.set_instance_shader_parameter("chart_range",_ranges[key])
		seen[key] = body
	for key in _parts:
		if not seen.has(key): _parts[key].free()
	_known = next
	_parts = seen
	return cursor==data.size()
