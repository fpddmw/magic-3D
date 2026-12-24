extends "res://art_kit/A_carriers/hydric/part.gd"
## Each input is a directed, continuous polyline in world metres. Only
## consecutive points on that line are connected. Shared knots can fork.
## A list of recipients is not a path.
const MAX_LINES := 4
const MAX_EDGES := 24
var _bounds: MeshInstance3D


func _ready() -> void:
	super()
	top_level = true
	global_transform = Transform3D.IDENTITY
	_bounds = find_children("*", "MeshInstance3D", true, false)[0]
	_bounds.extra_cull_margin = 0.


func observe(lines: Array[PackedVector3Array], half_widths: PackedFloat32Array) -> bool:
	hide()
	if lines.size() != half_widths.size() or lines.size() > MAX_LINES:
		return false
	var starts := PackedVector4Array()
	var ends := PackedVector4Array()
	var strokes := PackedVector4Array()
	var owners: Dictionary[Vector3,int] = {}
	var box := AABB()
	var widest := 0.
	for i in lines.size():
		var points := lines[i]
		var width := half_widths[i]
		if not is_finite(width) or width < 0.:
			return false
		if points.size() < 2 or width == 0.:
			continue
		var run := 0.
		var first := starts.size()
		for j in range(1,points.size()):
			var a := points[j-1]
			var b := points[j]
			if not a.is_finite() or not b.is_finite():
				return false
			var step_m := a.distance_to(b)
			if step_m <= .000001:
				continue
			if starts.size() >= MAX_EDGES:
				return false
			owners[a] = owners.get(a,0) | (1 << i)
			owners[b] = owners.get(b,0) | (1 << i)
			box = AABB(a,Vector3.ZERO) if starts.is_empty() else box.expand(a)
			box = box.expand(b)
			starts.append(Vector4(a.x,a.y,a.z,run))
			run += step_m
			ends.append(Vector4(b.x,b.y,b.z,run))
		if starts.size() > first:
			width = minf(width,.17*run)
			strokes.append(Vector4(first,starts.size(),width,run))
			widest = maxf(widest,width)
	if strokes.is_empty():
		return true
	box = box.grow(1.55*widest)
	_bounds.custom_aabb = box
	paint.set_shader_parameter("lower",box.position)
	paint.set_shader_parameter("extent",box.size)
	paint.set_shader_parameter("line_count",strokes.size())
	# A shared vertex in the supplied lines pins the ink. A near miss
	# (or a crossing in projection) does not. Propagate distance along
	# the line, so inserting a collinear point won't change the falloff.
	var gaps := PackedVector2Array()
	gaps.resize(MAX_EDGES)
	for spec in strokes:
		var before := -spec.w
		var after := 2.*spec.w
		for i in range(int(spec.x),int(spec.y)):
			var a := starts[i]
			var mask := owners[Vector3(a.x,a.y,a.z)]
			if mask & (mask-1): before = a.w
			gaps[i].x = a.w-before
		for i in range(int(spec.y)-1,int(spec.x)-1,-1):
			var b := ends[i]
			var mask := owners[Vector3(b.x,b.y,b.z)]
			if mask & (mask-1): after = b.w
			gaps[i].y = after-b.w
	paint.set_shader_parameter("knot_distance",gaps)
	starts.resize(MAX_EDGES)
	ends.resize(MAX_EDGES)
	strokes.resize(MAX_LINES)
	paint.set_shader_parameter("edge_starts",starts)
	paint.set_shader_parameter("edge_ends",ends)
	paint.set_shader_parameter("strokes",strokes)
	show()
	return true


## Optional drawing of a measured trail, using the same arclength,
## occlusion and tapered profile as any other directed line.
func observe_travel(s: Dictionary) -> void:
	hide()
	var path: PackedVector3Array = s.get("path",PackedVector3Array())
	if path.size()<3: return
	var ink: Vector4 = s.ink
	var breadth := clampf(pow(s.kg/130.,.333),.28,1.28)
	var strength := .43*ink.x+.64*ink.y+1.45*ink.w
	if strength<.018: return
	paint.set_shader_parameter("light_level",strength*breadth)
	paint.set_shader_parameter("detail_weight",1.-ink.z)
	var paths: Array[PackedVector3Array] = [path]
	observe(paths,PackedFloat32Array([breadth*(.024+.049*ink.w)]))
