extends RefCounted
## World-space quadrature of an admitted moving Region. The same measure
## can distribute mass, energy or mechanical support. It carries no rate,
## material, target selection, timing policy or rendering information.
const Frame = preload("res://world_law/capabilities/fluid_frame.gd")
const Q = preload("res://world_law/capabilities/parcel_quadrature.gd")
const MAX_SITES := 48
var points := PackedVector3Array()
var cumulative := PackedFloat64Array()
var radius := 0.


## Integral from the first vertex to distance s. Linear density between
## adjacent vertices makes subdivision of a straight edge immaterial.
static func _integral(s: float, edge: int, arc: PackedFloat64Array,
		mass: PackedFloat64Array, density: Array) -> float:
	if density.is_empty(): return s
	var offset := s-arc[edge-1]
	var v := lerpf(density[edge-1],density[edge],offset/(arc[edge]-arc[edge-1]))
	return mass[edge-1]+offset*.5*(density[edge-1]+v)


static func _intervals(frame: Frame, span: Vector2, extent: float, width: float) -> int:
	var travel := frame.pose.origin.distance_to(frame.previous.origin)
	travel += extent*frame.pose.basis.get_rotation_quaternion().angle_to(frame.previous.basis.get_rotation_quaternion())
	return clampi(ceili(travel*(span.y-span.x)/width),1,5)


## Use exactly the same path and fillets as the material solver.
## Zero sites tags a local direction query instead of weighted inlets.
static func append_path(packet: PackedFloat64Array, geometry: Dictionary, frame: Frame,
		pitch: float, span: Vector2) -> void:
	var extent := 0.
	for p: Array in geometry.points_m:
		extent=maxf(extent,Vector3(p[0],p[1],p[2]).length())
	var count := _intervals(frame,span,extent,maxf(.62*pitch,.35*geometry.radius_m))
	packet.append(0.)
	packet.append(count)
	for k in count:
		Q._region(packet,frame.at(lerpf(span.x,span.y,(k+.5)/count)),geometry)


func sample(geometry: Dictionary, frame: Frame, pitch: float, density: Array, span: Vector2) -> void:
	points.clear()
	cumulative.clear()
	radius = geometry.radius_m
	var curve := PackedVector3Array()
	var arc := PackedFloat64Array([0.])
	var mass := PackedFloat64Array([0.])
	var extent := 0.
	for v: Array in geometry.get("points_m",[]):
		var p := Vector3(v[0],v[1],v[2])
		extent = maxf(extent,p.length())
		var i := curve.size()
		if i:
			var length := p.distance_to(curve[-1])
			arc.append(arc[-1]+length)
			if density: mass.append(mass[-1]+length*.5*(density[i-1]+density[i]))
		curve.append(p)
	var width := maxf(.62*pitch,.70*radius)
	var intervals := _intervals(frame,span,extent,width)
	var length := arc[-1]
	var pieces := clampi(ceili(length/width),1,MAX_SITES/intervals)
	var shape := PackedVector3Array()
	var prefix := PackedFloat64Array()
	var edge := 1
	for i in pieces:
		var local := Vector3.ZERO
		var weight := 1.
		if curve:
			var d := (i+.5)*length/pieces
			while edge<arc.size()-1 and arc[edge]<d: edge+=1
			local = curve[edge-1].lerp(curve[edge],inverse_lerp(arc[edge-1],arc[edge],d))
			var end := (i+1)*length/pieces
			while edge<arc.size()-1 and arc[edge]<end: edge+=1
			weight = _integral(end,edge,arc,mass,density)/(mass[-1] if density else length)
		if prefix and weight<=prefix[-1] or weight<=0.: continue
		shape.append(local)
		prefix.append(minf(weight,1.))
	prefix[-1] = 1.
	for k in intervals:
		var pose := frame.at(lerpf(span.x,span.y,(k+.5)/intervals))
		for i in shape.size():
			points.append(pose*shape[i])
			cumulative.append((k+prefix[i])/intervals)


func append_support(packet: PackedFloat64Array) -> void:
	packet.append(points.size())
	var last := 0.
	for k in points.size():
		var p := points[k]
		packet.append_array(PackedFloat64Array([p.x,p.y,p.z,cumulative[k]-last]))
		last = cumulative[k]
