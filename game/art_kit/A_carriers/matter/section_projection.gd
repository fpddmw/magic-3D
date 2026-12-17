extends RefCounted
## The row order follows material serials. A section gets only its live
## mitres. Each free support carries a small local stencil, independent
## of the island, array slots, first grain and number of fragments.
const REACH := 3.15
const STRIDE := 36 # nine vec4s, shared with support_field.glsl
var _width := 0
var _previous := {}
var _following := {}
var _direction := PackedVector3Array()
var _touch := {}
var _row := {}
var order := PackedInt32Array()
var _runs := {}
var _shoulders := {}
# A read-only index into these planes goes through occupancy.b, unused
# by the solid shader. Store only the active runs, up to 128 x 4 vec4s.
var planes := PackedVector4Array()
var _omitted := {}


## Coalesce only consecutive slices of the very same unbroken crystal.
## These are partitions of a common linear face, not a hull per island.
## A cut, partial thaw or air gap makes a new run with its own end faces.
func _compress(f: Dictionary) -> void:
	var roots := {}
	for i in order:
		if not f.grain_ids[i]: continue
		var a: Vector3 = f.section_m[i]
		var profile: Vector3 = f.profiles[i]
		var ridge: Vector2 = f.shoulders[i]
		var j: int = _previous.get(i,-1)
		if j >= 0 and roots.has(j) and f.grain_ids[i] == f.grain_ids[j] \
				and f.bound_fraction[i] == 1. and f.bound_fraction[j] == 1. \
				and absf(f.orientation[i].dot(f.orientation[j])) > .999999 \
				and f.fracture[i] == f.fracture[j]:
			var root: int = roots[j]
			var span: Vector4 = _runs[root]
			var last: Vector3 = f.section_m[j]
			var q: Vector4 = f.orientation[i]
			var delta: Vector3 = Quaternion(q.x,q.y,q.z,q.w)*(f.position[i]-f.position[j])
			var along := Vector3(profile.x,1.,profile.z)*(.5*(last.y+a.y))
			if delta.distance_squared_to(along) < 1.e-8 and absf(span.x*span.w-a.x)<.0001 \
					and absf(span.z*span.w-a.z)<.0001:
				var existing: Vector2 = _shoulders[root]
				if ridge.x:
					existing = Vector2((span.y+a.y*ridge.x)/(span.y+a.y),span.w*ridge.y)
				elif existing.x:
					existing.x *= span.y/(span.y+a.y)
				elif absf((1.-span.w)*a.y-span.w*(1.-profile.y)*span.y) > .0000001:
					# The cut is exactly on the meeting plane.
					existing = Vector2(span.y/(span.y+a.y),span.w)
				_shoulders[root] = existing
				roots[i] = root
				_runs[root] = Vector4(span.x,span.y+a.y,span.z,span.w*profile.y)
				_omitted[i] = true
				continue
		_shoulders[i] = ridge
		roots[i] = i
		_runs[i] = Vector4(a.x,a.y,a.z,profile.y)


func centre(f: Dictionary,i: int) -> Vector3:
	if not _runs.has(i): return f.position[i]
	var q: Vector4 = f.orientation[i]
	var diff: float = (_runs[i].y-f.section_m[i].y)*.5
	var profile: Vector3 = f.profiles[i]
	var v: Vector3 = f.offsets[i]+Vector3(profile.x,1.,profile.z)*diff
	return f.position[i]+Quaternion(-q.x,-q.y,-q.z,q.w)*v


func measure(f: Dictionary) -> void:
	var map := {}
	var serials: PackedInt64Array = f.serials.duplicate()
	for i in serials.size():
		map[serials[i]] = i
		_touch[i] = {}
		var q: Vector4 = f.orientation[i]
		_direction.append(Quaternion(-q.x,-q.y,-q.z,q.w) * Vector3.UP)
	serials.sort()
	for s: int in serials:
		var i: int = map[s]
		_row[i] = order.size()
		order.append(i)
		var prior: int = map.get(f.predecessors[i],-1)
		if prior >= 0:
			_previous[i] = prior
			_following[prior] = i
	_compress(f)
	for e in f.seams.size():
		var edge: int = f.seams[e]
		var a: int = map[edge >> 32]
		var b: int = map[edge & 0xffffffff]
		var r := minf(f.radii[a],f.radii[b])
		# Normalised section of a neck relative to its smaller support.
		# The first trace of frost cannot smooth two entire neighbours.
		var blend := smoothstep(0.,.11*PI*r*r,f.seam_m2[e])
		_touch[a][b] = blend
		_touch[b][a] = blend
	for i in order:
		if f.section_m[i].y <= 0.:
			_width = (order.size()+3) & ~3
			break


func row_floats() -> int:
	return STRIDE+_width


## The free cell uses the two spare mitres as a bitset and stores its
## weights after the fixed rows. Walk only two physical neighbours deep.
## A second possible route does not double the available cross section.
func _stencil(f: Dictionary, data: PackedFloat32Array, at: int, i: int) -> void:
	var base: int = 8+STRIDE*order.size()+_row[i]*_width
	data[at+32] = (base-8)>>2
	for j: int in _touch[i]:
		if f.section_m[j].y > 0.: continue
		var r: int = _row[j]
		var weight: float = _touch[i][j]
		data[base+r] = maxf(data[base+r],weight)
		data[at+24+(r>>4)] = int(data[at+24+(r>>4)]) | (1 << (r & 15))
		for k: int in _touch[j]:
			if k == i or f.section_m[k].y > 0.: continue
			r = _row[k]
			var via: float = weight*_touch[j][k]
			if via <= data[base+r]: continue
			data[base+r] = via
			data[at+24+(r>>4)] = int(data[at+24+(r>>4)]) | (1 << (r & 15))


func encode(f: Dictionary, i: int, data: PackedFloat32Array, at: int) -> Vector3:
	if _omitted.has(i):
		data[at+3] = 0.
		return Vector3.ZERO
	var section: Vector3 = f.section_m[i]*.5
	var r: float = f.radii[i]
	for k in 4: data[at+16+k] = f.orientation[i][k]
	data[at+11] = f.bound_fraction[i]
	if _runs.has(i):
		var span: Vector4 = _runs[i]
		var profile: Vector3 = f.profiles[i]
		section = .5*Vector3(span.x,span.y,span.z)
		for j in 3: data[at+20+j] = section[j]
		data[at+23] = span.w
		data[at+24] = profile.x
		data[at+25] = profile.z
		var ridge: Vector2 = _shoulders[i]
		data[at+26] = ridge.x
		data[at+27] = ridge.y
		var local_q: Vector4 = f.orientation[i]
		data[at+9] = -float(planes.size()+1)
		planes.append(Vector4(data[at],data[at+1],data[at+2],span.w))
		planes.append(local_q)
		planes.append(Vector4(section.x,section.y,section.z,profile.x))
		planes.append(Vector4(profile.z,ridge.x,ridge.y,0.))
		var grain_basis := Basis(Quaternion(-local_q.x,-local_q.y,-local_q.z,local_q.w))
		var margin := maxf(.001,.055*minf(section.x,section.z))
		var direction := grain_basis*Vector3(profile.x,1.,profile.z)
		var half := grain_basis.x.abs()*section.x+grain_basis.z.abs()*section.z+direction.abs()*section.y
		data[at+3] = (section+Vector3(profile.x,0.,profile.z).abs()*section.y).length()+margin
		return half+Vector3.ONE*margin
	if not section.y:
		var axes: Vector3 = f.stretch[i]*r
		var h := REACH*maxf(axes.x,maxf(axes.y,axes.z))
		data[at+3] = h
		data[at+7] = 1./(REACH*REACH)
		data[at+20] = 1./axes.x
		data[at+22] = 1./axes.z
		data[at+23] = 1./axes.y
		_stencil(f,data,at,i)
		return Vector3.ONE*h
	for k in 3: data[at+20+k] = section[k]
	var axis := _direction[i]
	var q: Vector4 = f.orientation[i]
	var inverse := Quaternion(q.x,q.y,q.z,q.w)
	var lateral := maxf(section.x,section.z)
	var along := section.y
	# Suppress the bevel only on a face covered by a coplanar neighbour.
	var flanks := 0
	for j: int in _touch[i]:
		if f.section_m[j].y <= 0. or _direction[j].dot(axis)<.995: continue
		var v: Vector3 = inverse*(f.position[j]-f.position[i])
		var other: Vector3 = f.section_m[j]*.5
		if absf(v.y) < .85*(section.y+other.y) and absf(v.z)<.32*section.z \
				and absf(v.x) > section.x and absf(v.x)<section.x+other.x:
			flanks |= 1 if v.x < 0. else 2
	data[at+10] = flanks
	for side in 2:
		var sign_y := 1. if side else -1.
		var neighbour: int = (_following if side else _previous).get(i,-1)
		var plane := Vector3.UP*sign_y
		var pad := 0.
		if neighbour >= 0:
			plane = inverse * (axis+_direction[neighbour]).normalized() * sign_y
			pad = minf(lateral*.55,f.section_m[neighbour].y*.98)
			along = maxf(along,section.y+pad+lateral*(absf(plane.x)+absf(plane.z)))
			var diff: Vector3 = f.section_m[neighbour]*.5-section
			var slope: Vector2 = Vector2(diff.x,diff.z)*sign_y/(section.y+.5*f.section_m[neighbour].y)
			data[at+32+2*side] = slope.x
			data[at+33+2*side] = slope.y
		var index := at+24+side*4
		for j in 3: data[index+j] = plane[j]
		data[index+3] = pad
	var real_size := Vector3(section.x,along,section.z)
	var basis := Basis(inverse.inverse())
	var border := maxf(.002,.55*r)
	data[at+3] = real_size.length()+2.*border
	return basis.x.abs()*real_size.x + basis.y.abs()*real_size.y + basis.z.abs()*real_size.z + Vector3.ONE*border
