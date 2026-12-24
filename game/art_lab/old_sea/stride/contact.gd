extends RefCounted
## Moving support patches for the overlapping pieces of the 05 sample.
## The points and their local frames are those skinned by the cloth nodes,
## expressed in the same upright basis. There is no feedback to the body.

const CELL := .144
const CELLS := [Vector3i.ZERO, Vector3i(1,0,0), Vector3i(0,1,0), Vector3i(1,1,0),
		Vector3i(0,0,1), Vector3i(1,0,1), Vector3i(0,1,1), Vector3i(1,1,1)]
var cells := {}
var x := PackedVector3Array()
var normals := PackedVector3Array()
var fluted := false


func lay(points: PackedVector3Array, turns: Array, radial: PackedVector3Array, lining: bool) -> void:
	cells.clear()
	x=points
	fluted=lining
	normals.resize(x.size())
	for i in x.size():
		var address := Vector3i((x[i]/CELL).floor())
		if not cells.has(address): cells[address]=[]
		cells[address].append(i)
		var basis: Basis=turns[i]
		normals[i]=(basis*radial[i]).normalized()


# A turned-up portion of the skirt can lie almost flat. A seam sliding
# down that region has to approach it from above, even if the seam's own
# upright normal still points backwards. The envelope ends at the rim.
func beneath(p: Vector3) -> float:
	var address := Vector3i((p/CELL-Vector3.ONE*.5).floor())
	var lift := .0
	for step: Vector3i in CELLS:
		var near := address+step
		if not cells.has(near): continue
		for j: int in cells[near]:
			var r := p-x[j]
			if r.y>.025 or r.y<-.081: continue
			var d := r.x*r.x+r.z*r.z
			if d>.0044: continue
			var flat := smoothstep(.11,.66,normals[j].y)
			var edge := 1.-smoothstep(.00056,.0043,d)
			lift=maxf(lift,(.023-r.y-d*5.5)*edge*flat)
	return lift


func clearance(p: Vector3, normal: Vector3, gap: float) -> float:
	var address := Vector3i((p/CELL-Vector3.ONE*.5).floor())
	var press := 0.
	for step: Vector3i in CELLS:
		var near := address+step
		if not cells.has(near): continue
		for j: int in cells[near]:
			var r := p-x[j]
			var distance := r.length_squared()
			if distance>.0051: continue
			var axis := normals[j]
			var same_side := axis.dot(normal)
			if same_side<.16: continue
			var offset := axis.dot(r)
			if offset>=gap or offset<-.059: continue
			var width := distance-offset*offset
			var falloff := 1.-smoothstep(.00044,.00378,width)
			# A tangent plane leaves a convex ridge before its neighbour.
			# Ease over the rim without turning a valley into an obstacle.
			var lift := (gap-offset-width*(3.88 if fluted else 2.96))*falloff
			lift*=smoothstep(.16,.62,same_side)
			press=maxf(press,lift)
	return press
