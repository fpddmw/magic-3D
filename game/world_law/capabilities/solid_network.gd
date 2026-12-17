extends RefCounted
## A bonded material in the existing motion domain. A formation is owned
## by a live parcel serial. An interface is owned by a pair of serials.
## Connected components are temporary results of the force solve only.
const Faces = preload("res://world_law/capabilities/facet_growth.gd")
const BALL := .620350491 # cbrt(3 / (4 pi))
enum Join { FREEZE, DEPOSIT }

class Formation:
	var rest: Vector3
	var basis := Basis.IDENTITY
	var stretch := Vector3.ONE
	var mg := 0
	var slot := 0 # Last solve slot, before liquid-only receivers compact their arrays.
	var r := 0.
	var span := Vector3.ZERO
	var cap := 1.
	var slope := Vector2.ZERO
	var nucleus := 0
	var substrate := 0
	var foot := Vector3.ZERO # initial material-space origin of a wet contact
	var centre := Vector3.ZERO # local offset from the material sample
	var aperture := Vector2.ZERO
	var mobility := 0.
	var ridge := Vector2.ZERO
	# Local supporting planes are shared by all candidate contacts for
	# this parcel. Rebuild only after its measured shape changes.
	var planes := PackedVector3Array()
	var distances := PackedFloat64Array()

	func sides() -> void:
		var dx := 2./span.x
		var dz := 2./span.z
		var loss := (1.-ridge.y)/(span.y*ridge.x) if ridge.x else (1.-cap)/span.y
		for side in (16 if ridge.x else 8):
			if side == 8: loss = (ridge.y-cap)/(span.y*(1.-ridge.x))
			var face := side & 7
			var x := 0. if face == 2 or face == 3 else (dx if face&1 else -dx)
			var z := 0. if face < 2 else (dz if face == 3 or face >= 6 else -dz)
			var t := loss*((2.-Faces.CUT) if face >= 4 else 1.)
			var normal := Vector3(x,t-x*slope.x-z*slope.y,z).normalized()
			planes.append(normal)
			distances.append(Faces.support(normal,span,slope,cap,ridge))

	## Record the local free boundary once, in the material frame. The
	## gradient is from the liquid neighbourhood, including the still-wet
	## side of a front. Later impacts cannot re-stamp this grain.
	func _init(w, i: int, outward: Vector3) -> void:
		rest = w.position[i]
		var section: Dictionary = w.sections.get(w.serials[i],{})
		if not section.is_empty():
			basis = section.frame
			nucleus = section.get("grain",0)
			return
		var grounded: bool = w.contact[i] != 0
		var n := Vector3.UP if grounded or outward.is_zero_approx() else outward.normalized()
		var tangent: Vector3 = w.velocity[i].slide(n)
		if tangent.length_squared() < .000001:
			tangent = (Vector3.RIGHT if absf(n.x) < .8 else Vector3.BACK).slide(n)
		var along := tangent.normalized()
		basis = Basis(along,n,along.cross(n)).orthonormalized()
		# Anisotropy changes the contact support, never the volume.
		var thickness := .73 if grounded else lerpf(1.,.85,smoothstep(.2,1.35,outward.length()))
		var aspect := 1.+.12*smoothstep(.08,1.6,w.velocity[i].slide(n).length())
		var side := 1./sqrt(thickness)
		stretch = Vector3(side*aspect,thickness,side/aspect)


class Interface:
	var kind: Join
	var neck_m := 0.
	var area_m2 := 0.
	var force_n := 0.


var fraction := PackedFloat32Array()
var radius := PackedFloat32Array()
var contact_bound := PackedFloat32Array()
var _solid_bound := PackedFloat32Array()
var _inverse_motion: Array[Basis] = []
var components := PackedInt32Array()
var fragments := 0
var failures := 0
var frozen_contacts := 0
var load_n := 0.
var diverted_ns := 0.
var dry_contact_ns := 0.
var capacity_n := 0.
var _inverse := {}
var _rests: Dictionary[int,Interface] = {}
var _severed := {}
var _melted := {}
var _groups := {}
var _touch := {}
var _expected := PackedVector3Array()
var _incoming := PackedVector3Array()
var _parts := {}
var _damaged := {}
var _grain: Dictionary[int,Formation] = {}
var _frames := {}
var _delta := PackedFloat32Array()


func one_island(count: int) -> bool:
	return fragments == 1 and _grain.size() == count


func intact(a: int, b: int) -> bool:
	return _rests.has(_id(a,b))


func orientation(serial: int) -> Basis:
	return Basis(_frames.get(serial, Quaternion.IDENTITY))


func formation(serial: int) -> Formation:
	return _grain[serial]


func extend_rest(serial: int, shift: Vector3) -> void:
	if _grain.has(serial): _grain[serial].rest += orientation(serial).transposed()*shift


func contact_radius(w, i: int, normal: Vector3, liquid: float) -> float:
	if not fraction[i]: return liquid
	var s: int = w.serials[i]
	var grain := _grain[s]
	var v := grain.basis.transposed()*(_inverse_motion[i]*normal)
	if not grain.span.y:
		return maxf(radius[i]*(v*grain.stretch).length(),liquid*(1.-fraction[i]))
	return maxf(0.,Faces.support(v,grain.span,grain.slope,grain.cap,grain.ridge)+v.dot(grain.centre))


static func _id(i: int, j: int) -> int:
	return mini(i,j) << 32 | maxi(i,j)


func _root(k: int) -> int:
	while k != components[k]:
		components[k] = components[components[k]]
		k = components[k]
	return k


func thaw(serial: int) -> void:
	_grain.erase(serial)
	_frames.erase(serial)
	_damaged.erase(serial)
	_parts.erase(serial)
	_melted[serial] = true


## Find a wetted face among *earlier* solid neighbours. Search against
## the incident liquid volume, not the radius of its first solid trace.
## The contact is established before material is admitted into the new
## shape. Wetting does not pull unattached liquid through free space.
func _nucleate(w, births: Dictionary) -> Dictionary:
	var wet := {}
	if w.phase.law.wetting <= 0. or _grain.is_empty(): return wet
	for pair: int in w._neighbours:
		var a := pair >> 32
		var b := pair & 0xffffffff
		var i := a if births.has(a) else b
		if not births.has(i): continue
		var j := b if i == a else a
		var host: int = w.serials[j]
		var old: Formation = _grain.get(host)
		if not old or old.mg <= 0 or fraction[j] < .9999: continue
		var v: float = w.sample_mg[i]/(1.e6*w.material.density_kg_m3)
		var r := BALL*pow(v,1./3.)
		var hit: Vector4
		if old.span.y:
			hit = _nearest(w,j,i)
		else:
			if old.r < r*.75: continue
			var d: Vector3 = w.position[i]-w.position[j]
			var dir := d.normalized()
			var limit := old.r*(old.stretch*(old.basis.transposed()*(orientation(host).transposed()*dir))).length()
			hit = Vector4(dir.x,dir.y,dir.z,d.length()-limit)
		if hit.w > r or hit.w < -.4*r: continue
		if wet.has(i):
			var earlier: Vector4 = wet[i].hit
			if hit.w > earlier.w or (hit.w == earlier.w and host >= wet[i].host): continue
		if w._crosses_solid(w.position[i],w.position[j]): continue
		wet[i] = {"hit":hit,"host":host,"r":r}
	return wet


func _attach(w, i: int, grain: Formation, site: Dictionary) -> void:
	var host: int = site.host
	var old := _grain[host]
	var hit: Vector4 = site.hit
	var n := Vector3(hit.x,hit.y,hit.z)
	var frame := orientation(host)*old.basis
	var tangent := frame.y.slide(n)
	if tangent.length_squared() < .1: tangent = frame.x.slide(n)
	var along := tangent.normalized()
	var flow: Vector3 = w.velocity[i].slide(n)
	var speed := flow.length()
	var shear := flow/(.7+speed)
	# New lattice inherits the substrate's tangent. Only the advancing
	# end leans with the incident flow. No dependence on an emitter.
	grain.basis = Basis(along,n,along.cross(n)).orthonormalized()
	grain.substrate = host
	grain.nucleus = old.nucleus if old.nucleus else host
	grain.foot = Vector3.DOWN*hit.w
	var r: float = site.r
	var stretch := 1.+.55*absf(shear.dot(along))
	grain.mobility = w.phase.law.wetting
	# The contact length grows with the material's spreading ratio;
	# the footprint is bounded by the volume of the incident parcel.
	grain.aperture = Vector2(stretch,1./stretch)*r*sqrt(2.28*grain.mobility)
	grain.cap = clampf(.55-.24*speed/(.5+speed),.30,.85)
	grain.slope = .56*Vector2(shear.dot(along),shear.dot(grain.basis.z))
	grain.ridge = Faces.shoulder(grain.slope,grain.cap)


func _advance_wet(grain: Formation, v: float) -> void:
	var front := Faces.advance(v,grain.aperture,grain.mobility,grain.cap,grain.ridge)
	grain.span = Vector3(front.x,front.z,front.y)
	grain.centre = grain.foot+Faces.offset(.5*front.z,grain.slope)


func _form(w, shares: Dictionary, density: float) -> void:
	var n: int = w.position.size()
	var births := {}
	var active := {}
	_delta.resize(n)
	_solid_bound.resize(n)
	contact_bound.resize(n)
	_inverse_motion.resize(n)
	for i in n:
		var s: int = w.serials[i]
		var mg: int = shares.get(s,0)
		components[i] = i
		fraction[i] = float(mg)/w.sample_mg[i]
		radius[i] = BALL*pow(mg/(density*1.e6),1./3.)
		contact_bound[i] = .51*w.spacing*w._diameter[i]*(1.-fraction[i])
		if mg <= 0: continue
		active[s] = i
		if not _grain.has(s) and not w.sections.has(s): births[i] = Vector3.ZERO
	if not births.is_empty():
		for pair: int in w._neighbours:
			var i := pair >> 32
			var j := pair & 0xffffffff
			if not births.has(i) and not births.has(j): continue
			var dp: Vector3 = (w.position[i]-w.position[j])/w.spacing
			var weight := maxf(0.,1.-dp.length_squared()/(w.SUPPORT*w.SUPPORT))
			var grad := dp*weight*weight
			if births.has(i): births[i] += grad*w.weights[j]
			if births.has(j): births[j] -= grad*w.weights[i]
	var wet := _nucleate(w,births) if not births.is_empty() else {}
	for s: int in active:
		var i: int = active[s]
		if not _grain.has(s):
			_grain[s] = Formation.new(w,i,births.get(i,Vector3.ZERO))
			_frames[s] = Quaternion.IDENTITY
			if wet.has(i): _attach(w,i,_grain[s],wet[i])
		var grain := _grain[s]
		var section: Dictionary = w.sections.get(s,{})
		var before := grain.span
		var before_cap := grain.cap
		var before_ridge := grain.ridge
		var before_slope := grain.slope
		var r := radius[i]
		_delta[i] = r-grain.r
		if not section.is_empty():
			var side := sqrt(fraction[i])
			grain.cap = section.get("cap",1.)
			grain.ridge = section.get("ridge",Vector2.ZERO)
			grain.slope = section.get("slope",Vector2.ZERO)
			var span := Vector3(section.width*side,section.length,section.depth*side)
			# A new length deposits on the forward face. It does not
			# thicken remote side contacts. Shrinkage is transverse.
			_delta[i] = .5*(minf(span.x,span.z)-minf(grain.span.x,grain.span.z))
			grain.span = span
		elif grain.substrate:
			var last := grain.span.y
			_advance_wet(grain,shares[s]/(1.e6*density))
			_delta[i] = grain.span.y-last
		if grain.span != before or grain.cap != before_cap or grain.ridge != before_ridge or grain.slope != before_slope:
			grain.planes.clear()
			grain.distances.clear()
		if shares[s] <= grain.mg: _delta[i] = minf(0.,_delta[i])
		var axes := grain.stretch
		var bound := Faces.bound(grain.span,grain.slope)+grain.centre.length() if grain.span.y else r*maxf(axes.x,maxf(axes.y,axes.z))
		# Conservative outer radii only reject impossible contacts.
		_solid_bound[i] = bound+.000001
		contact_bound[i] = maxf(contact_bound[i],_solid_bound[i])+.000001
		_inverse_motion[i] = orientation(s).transposed()
		grain.r = r
		grain.mg = shares[s]
		grain.slot = i
	for s: int in _grain.keys():
		if active.has(s): continue
		thaw(s)
	for s in w.sections.keys():
		if not active.has(s): w.sections.erase(s)
	if not _melted.is_empty():
		for key: int in _severed.keys():
			if _melted.has(key >> 32) or _melted.has(key & 0xffffffff):
				_severed.erase(key)
		for key: int in _rests.keys():
			if _melted.has(key >> 32) or _melted.has(key & 0xffffffff):
				_rests.erase(key)
		_melted.clear()


## A volume colliding with a deposited slice sees its nearest face, not
## the sphere through the slice corners. This same signed measurement
## bounds ice deposited onto the slice. xyz points away from the slice.
func _nearest(w, i: int, j: int) -> Vector4:
	var serial: int = w.serials[i]
	var grain := _grain[serial]
	var frame := orientation(serial)*grain.basis
	var v: Vector3 = frame.transposed()*(w.position[j]-w.position[i])-grain.centre
	if grain.nucleus:
		var plane := Faces.surface(v,grain.span,grain.slope,grain.cap,grain.ridge)
		var n := frame*Vector3(plane.x,plane.y,plane.z)
		return Vector4(n.x,n.y,n.z,plane.w)
	var half := grain.span*.5
	var a := v.abs()
	var nearest := a.min(half)
	var bevel := .6*minf(half.x,half.z)
	var cut := half.x+half.z-bevel
	if nearest.x+nearest.z > cut:
		nearest.x = clampf(.5*(a.x-a.z+cut),half.x-bevel,half.x)
		nearest.z = cut-nearest.x
	var d := a-nearest
	var gap := d.length()
	if gap > .000001:
		d /= gap
	else:
		var sides := a-half
		var k := sides.max_axis_index()
		gap = sides[k]
		d = Vector3.ZERO
		d[k] = 1.
		var corner := .70710678*(a.x+a.z-cut)
		if corner > gap:
			gap = corner
			d = Vector3(.70710678,0.,.70710678)
	for k in 3:
		if v[k] < 0.: d[k] = -d[k]
	d = frame*d
	return Vector4(d.x,d.y,d.z,gap)


## A supporting plane can separate two growing volumes even if their
## circumscribed spheres overlap. Return the least face penetration and
## its outward direction. Both joining and the impulse solve use this.
func _contact(w, i: int, j: int) -> Vector4:
	var ga := _grain[w.serials[i]]
	var gb := _grain[w.serials[j]]
	var left := (ga.basis.transposed()*_inverse_motion[i]).transposed()
	var right := (gb.basis.transposed()*_inverse_motion[j]).transposed()
	var delta: Vector3 = w.position[j]+right*gb.centre-w.position[i]-left*ga.centre
	var best := Vector4(0.,1.,0.,INF)
	for pass_id in 2:
		var d := left.transposed()*delta
		var other := right.transposed()*left
		# Check the two caps first. In a stack of thin slices they
		# already separate almost every non-adjacent pair.
		var reach: float
		for cap_id in 2:
			var sign_y := 1. if not cap_id else -1.
			reach = .5*ga.span.y+Faces.support(other.y*(-sign_y),gb.span,gb.slope,gb.cap,gb.ridge)-sign_y*d.y
			if reach < best.w:
				var v := left.y*(sign_y if not pass_id else -sign_y)
				best = Vector4(v.x,v.y,v.z,reach)
				if reach < 0.: return best
		if ga.planes.is_empty(): ga.sides()
		for face in ga.planes.size():
			var normal := ga.planes[face]
			reach = ga.distances[face]+Faces.support(-(other*normal),gb.span,gb.slope,gb.cap,gb.ridge)-d.dot(normal)
			if reach < best.w:
				var v := left*normal*(1. if not pass_id else -1.)
				best = Vector4(v.x,v.y,v.z,reach)
				if reach < 0.: return best
		var swap := left
		left = right
		right = swap
		delta = -delta
		var temp := ga
		ga = gb
		gb = temp
	return best


## Only material arriving at this particular interface may make a neck.
## A direct deposit has two registered end faces. A freezing front has
## to reach across the remaining gap. Motion can close a gap but can't
## fund any area. Loss of material erodes the same neck first.
func _interface(w, i: int, j: int, key: int, strength: float) -> Interface:
	var a: int = w.serials[i]
	var b: int = w.serials[j]
	var edge: Interface = _rests.get(key)
	var delta := _delta[i]+_delta[j]
	if not edge and (delta <= 0. or w.velocity[i].distance_squared_to(w.velocity[j]) > 6.25):
		return null
	var sa: Dictionary = w.sections.get(a,{})
	var sb: Dictionary = w.sections.get(b,{})
	var path: bool = not sa.is_empty() and not sb.is_empty() and (sa.previous == b or sb.previous == a)
	var offset: Vector3 = w.position[i]-w.position[j]
	var distance := offset.length()
	var area := 0.
	var depth := 0.
	var ga := _grain[a]
	var gb := _grain[b]
	var footprint := ga.substrate == b or gb.substrate == a
	if footprint:
		var wet := ga if ga.substrate == b else gb
		var host := gb if ga.substrate == b else ga
		# The stored origin is history, not a permanent constraint. If
		# the old surface moves or recedes, require contact again.
		var foot: Vector3 = w.position[wet.slot]+orientation(w.serials[wet.slot])*wet.basis*wet.foot
		var rel: Vector3 = foot-w.position[host.slot]
		var basis: Basis = orientation(w.serials[host.slot])*host.basis
		if host.span.y:
			var local: Vector3 = basis.transposed()*rel-host.centre
			if Faces.surface(local,host.span,host.slope,host.cap,host.ridge).w > .0001: return null
		elif rel.length() > host.r*(host.stretch*(basis.transposed()*rel.normalized())).length()+.0001:
			return null
		area = Faces.FILL*wet.span.x*wet.span.z
		if host.span.y:
			area = minf(area,host.span.y*minf(host.span.x,host.span.z))
		else:
			area = minf(area,PI*host.r*host.r)
		depth = wet.span.y
	elif path:
		# Signed end faces coincide at deposition. Check both endpoints
		# again after motion so a missing span cannot become a strut.
		var va := _grain[a].span
		var vb := _grain[b].span
		var step := (orientation(a)*_grain[a].basis*Faces.offset(va.y,_grain[a].slope) \
				+ orientation(b)*_grain[b].basis*Faces.offset(vb.y,_grain[b].slope))*.5
		if (offset-(step if sa.previous == b else -step)).length_squared() > 1.e-8: return null
		var ca := 1. if sa.previous == b else _grain[a].cap
		var cb := 1. if sb.previous == a else _grain[b].cap
		area = Faces.FILL * minf(va.x*ca,vb.x*cb) * minf(va.z*ca,vb.z*cb)
	else:
		var dir := offset/distance if distance > .000001 else Vector3.UP
		var reach: float
		if ga.span.y and gb.span.y and (ga.nucleus or gb.nucleus):
			reach = _contact(w,i,j).w
		elif bool(ga.span.y) != bool(gb.span.y):
			var free := i if not ga.span.y else j
			var hit := _nearest(w,j if free == i else i,free)
			var support_m := contact_radius(w,free,Vector3(hit.x,hit.y,hit.z),0.)
			reach = support_m-hit.w
			delta += _delta[free]*(support_m/radius[free]-1.)
		else:
			var ri := contact_radius(w,i,-dir,0.)
			var rj := contact_radius(w,j,dir,0.)
			reach = ri+rj-distance
			if not ga.span.y:
				delta = _delta[i]*(ri/radius[i])+_delta[j]*(rj/radius[j])
		if reach <= 0.: return null
		depth = minf(reach,(edge.neck_m if edge else 0.)+delta)
		if depth <= 0.: return null
		var r := minf(radius[i],radius[j])
		area = PI*r*minf(depth,r)
		if not sa.is_empty() or not sb.is_empty():
			# A thin slice can only transfer through its actual side.
			for span: Vector3 in [_grain[a].span,_grain[b].span]:
				if span.y: area = minf(area,span.y*minf(span.x,span.z))
	if area <= 0. or w._crosses_solid(w.position[i],w.position[j]): return null
	if not edge:
		edge = Interface.new()
		var frozen_here: bool = (sa.is_empty() and _delta[i] > 0.) or (sb.is_empty() and _delta[j] > 0.)
		edge.kind = Join.FREEZE if frozen_here else Join.DEPOSIT
	edge.neck_m = depth
	edge.area_m2 = area
	edge.force_n = strength*area
	return edge


func prepare(w, shares: Dictionary, density: float, strength: float) -> void:
	load_n = 0.
	dry_contact_ns = 0.
	capacity_n = 0.
	_inverse.clear()
	var n: int = w.position.size()
	_groups.clear()
	_touch.clear()
	components.resize(n)
	fraction.resize(n)
	radius.resize(n)
	_expected.resize(n)
	_incoming.resize(n)
	_form(w,shares,density)
	frozen_contacts = 0
	var keep: Dictionary[int,Interface] = {}
	var contacts: PackedInt64Array = w._neighbours
	if not w.sections.is_empty():
		contacts = contacts.duplicate()
		for i in n:
			var sec: Dictionary = w.sections.get(w.serials[i],{})
			if sec.is_empty() or not sec.previous: continue
			var j: int = w.serials.find(sec.previous)
			if j >= 0: contacts.append(_id(i,j))
	for pair: int in contacts:
		var i := pair >> 32
		var j := pair & 0xffffffff
		if not fraction[i] or not fraction[j]: continue
		var reach := _solid_bound[i]+_solid_bound[j]
		if w.position[i].distance_squared_to(w.position[j]) > reach*reach: continue
		var key := _id(w.serials[i],w.serials[j])
		if _severed.has(key) or keep.has(key): continue
		var edge := _interface(w,i,j,key,strength)
		if not edge: continue
		_join(i,j)
		keep[key] = edge
		if edge.kind == Join.FREEZE: frozen_contacts += 1
		_touch[_id(i,j)] = edge.force_n
		capacity_n += edge.force_n
	_rests = keep
	for i in n:
		if fraction[i]: _register(i)
	fragments = _groups.size()


func _join(i: int, j: int) -> void:
	var left := _root(i)
	var right := _root(j)
	if left != right: components[maxi(left,right)] = mini(left,right)


func _register(i: int) -> void:
	var root := _root(i)
	components[i] = root
	if not _groups.has(root): _groups[root] = []
	_groups[root].append(i)


## Resolve normal contact against the real solid radii before advection.
## Tangential speed is free. Both sides receive the same impulse.
func resist(w,i: int,j: int,n: Vector3,d: float,h: float) -> void:
	var a := fraction[i]
	var b := fraction[j]
	var gap: float
	var ia: bool = a > 0. and _grain[w.serials[i]].span.y > 0.
	var ib: bool = b > 0. and _grain[w.serials[j]].span.y > 0.
	if ia and ib and (_grain[w.serials[i]].nucleus or _grain[w.serials[j]].nucleus):
		var hit := _contact(w,i,j)
		n = Vector3(hit.x,hit.y,hit.z)
		gap = hit.w
	elif ia != ib:
		var free := j if ia else i
		var hit := _nearest(w,i if ia else j,free)
		n = Vector3(hit.x,hit.y,hit.z) * (1. if ia else -1.)
		gap = contact_radius(w,free,n,.51*w.spacing*w._diameter[free])-hit.w
	else:
		var ri := contact_radius(w,i,n,.51*w.spacing*w._diameter[i])
		var rj := contact_radius(w,j,-n,.51*w.spacing*w._diameter[j])
		gap = ri+rj-d
	if gap <= 0.: return
	# Include the impulses already paid in this substep. Several thin
	# elements sharing a face must not each stop the same arrival.
	var closing: float = (w.velocity[i]+w._dv[i]-w.velocity[j]-w._dv[j]).dot(n)
	var change := clampf(closing + .34*gap/h,0.,18.) * minf(1.,(a+b)*2.5)
	var total: float = w.weights[i]+w.weights[j]
	var push := n*(change/total)
	w._dv[i] -= push*w.weights[j]
	w._dv[j] += push*w.weights[i]
	var impulse: float = change*w.unit_kg*w.weights[i]*w.weights[j]/total
	if a*b == 0.: diverted_ns += impulse
	elif a == 1. and b == 1.: dry_contact_ns += impulse

## Project the funded impulses onto translations and rotations, preserving
## linear and angular momentum. Exact finite rotations avoid gradual inflation.
func predict(w,dt: float) -> void:
	for members: Array in _groups.values():
		if members.size() < 2: continue
		var center := Vector3.ZERO
		var linear := Vector3.ZERO
		var total := 0.
		for i: int in members:
			total += w.weights[i]
			center += w.position[i]*w.weights[i]
			linear += (w.velocity[i]+w._dv[i])*w.weights[i]
		center /= total
		linear /= total
		var angular := Vector3.ZERO
		var diag := Vector3.ONE*1.e-10
		var off := Vector3.ZERO
		for i: int in members:
			var r: Vector3 = w.position[i]-center
			var v: Vector3 = w.velocity[i]+w._dv[i]-linear
			var m: float = w.weights[i]
			angular += r.cross(v)*m
			# A finite volume contributes rotational inertia of its own.
			# A chain of two point centres alone has a singular axis.
			diag += (Vector3.ONE*(r.length_squared()+.18*radius[i]*radius[i])-r*r)*m
			off -= Vector3(r.x*r.y,r.x*r.z,r.y*r.z)*m
		var inertia := Basis(Vector3(diag.x,off.x,off.y),Vector3(off.x,diag.y,off.z),Vector3(off.y,off.z,diag.z))
		var inverse := inertia.inverse()
		_inverse[members[0]] = inverse.scaled(Vector3.ONE / w.unit_kg)
		var spin := inverse*angular
		var rot := Basis(spin.normalized(),spin.length()*dt) if spin.length_squared() > 1.e-9 else Basis.IDENTITY
		var dq := rot.get_rotation_quaternion()
		for i: int in members:
			var s: int = w.serials[i]
			_frames[s] = (dq * _frames[s]).normalized()
			_inverse_motion[i] = orientation(s).transposed()
			var r: Vector3 = w.position[i]-center
			_expected[i] = center + linear*dt + rot*r
			_incoming[i] = linear+spin.cross(rot*r)
			w._dv[i] = (_expected[i]-w.position[i])/dt - w.velocity[i]

## Common support displacement keeps a resting body from compacting into a
## puddle. Fracture energy comes solely from the stopped normal velocity.
func support(w,dt: float) -> void:
	for members: Array in _groups.values():
		if members.size() < 2: continue
		var sep := Vector3.ZERO
		var touching := Vector3.ZERO
		var arriving := Vector3.ZERO
		var contact_sum := 0.
		var touch := -1
		var center := Vector3.ZERO
		var total := 0.
		var v := Vector3.ZERO
		for i: int in members:
			var gap: Vector3 = w.position[i]-_expected[i]
			if gap.length_squared() > 1.e-13:
				var depth := gap.length()
				touching += _expected[i]*depth
				arriving += _incoming[i]*depth
				contact_sum += depth
			if gap.length_squared() > sep.length_squared():
				sep = gap
				touch = i
			var kg: float = w.unit_kg*w.weights[i]
			center += kg*_expected[i]
			v += kg*_incoming[i]
			total += kg
		center /= total
		v /= total
		if touch < 0 or sep.length_squared() < 1.e-13:
			for i: int in members: w.velocity[i] = _incoming[i]
			continue
		var n := sep.normalized()
		var speed := maxf(0., -v.dot(n))
		var arm := touching/contact_sum-center
		var inv: Basis = _inverse[members[0]]
		var turn: Vector3 = inv*arm.cross(n)
		var approach := maxf(0.,-(arriving/contact_sum).dot(n))
		var impulse := approach/maxf(.00001,1./total+turn.cross(arm).dot(n))
		load_n += impulse/dt
		var rest := v.slide(n)*exp(-dt*7.) + n*(v.dot(n)+impulse/total)
		var original := failures
		for i: int in members:
			var spin := turn.cross(_expected[i]-center)*impulse
			w.position[i] = _expected[i]+sep
			w.velocity[i] = rest + (_incoming[i]-v+spin)*exp(-dt*8.)
		if speed > .6 and members.size() >= 3:
			_fracture(w,members,center,n,touch,.5*total*speed*speed)
		if failures != original:
			# Rebuild the disjoint components before another rotation
			# projection can cancel their equal-and-opposite impulses.
			_split_group(members)

## The cut has two sides but can leave more than two components.
## Resolve only the affected group, before the next impulse or handoff.
func _split_group(members: Array) -> void:
	_groups.erase(components[members[0]])
	var affected := {}
	for i: int in members:
		affected[i] = true
		components[i] = i
	for pair: int in _touch:
		var i := pair >> 32
		if affected.has(i): _join(i,pair & 0xffffffff)
	for i: int in members: _register(i)
	fragments = _groups.size()


func _fracture(w,members: Array,center: Vector3,normal: Vector3,touch: int,energy: float) -> void:
	# The crack runs across the loaded section in the plane of greatest
	# eccentricity. Only ligaments crossing this cut consume fracture work.
	var axis := (_expected[touch]-center).slide(normal)
	if axis.length_squared() < 1.e-8:
		for i: int in members:
			var r := (_expected[i]-center).slide(normal)
			if r.length_squared() > axis.length_squared(): axis = r
	if axis.length_squared() < 1.e-8: axis = normal
	axis = axis.normalized()
	var side := {}
	var mass := Vector2.ZERO
	for i: int in members:
		var k := int((_expected[i]-center).dot(axis) > 0.)
		mass[k] += w.weights[i]*w.unit_kg
		side[i] = k
	if mass.x <= 0. or mass.y <= 0.: return
	var broken := []
	var cost := 0.
	for pair: int in _touch:
		var i := pair >> 32
		var j := pair & 0xffffffff
		if not side.has(i) or not side.has(j) or side[i] == side[j]: continue
		cost += float(_touch[pair])*minf(radius[i],radius[j])*.32
		broken.append(pair)
	if broken.is_empty() or energy <= cost: return
	for pair: int in broken:
		_touch.erase(pair)
		var key := _id(w.serials[pair>>32],w.serials[pair&0xffffffff])
		if _rests[key].kind == Join.FREEZE: frozen_contacts -= 1
		capacity_n = maxf(0.,capacity_n-_rests[key].force_n)
		_rests.erase(key)
		_severed[key] = true
		_damaged[key>>32] = true
		_damaged[key&0xffffffff] = true
	# Prevent immediate re-welding when the fragments brush on separation.
	for i: int in members:
		for j: int in members:
			if side[i] == 0 and side[j] == 1:
				_severed[_id(w.serials[i],w.serials[j])] = true
	var transfer := sqrt(.24*(energy-cost) / (1./mass.x+1./mass.y))
	failures += 1
	for i: int in members:
		var sign_i: int = side[i]
		_parts[w.serials[i]] = 2*failures+sign_i
		# Dissipate the stopped normal component before using a portion
		# of that energy to open the cracks.
		w.velocity[i] = w.velocity[i].slide(normal)
		w.velocity[i] += axis * transfer * (-1./mass.x if sign_i == 0 else 1./mass.y)

func snapshot(w, shares: Dictionary, density: float) -> Dictionary:
	var points := PackedVector3Array()
	var speeds := PackedVector3Array()
	var rest := PackedVector3Array()
	var spins := PackedVector4Array()
	var radii := PackedFloat32Array()
	var mass := PackedInt64Array()
	var cracks := PackedByteArray()
	var pieces := PackedInt32Array()
	var keys := PackedInt64Array()
	var cross := PackedVector3Array()
	var frames := PackedVector4Array()
	var prior := PackedInt64Array()
	var islands := PackedInt32Array()
	var solid_share := PackedFloat32Array()
	var stretch := PackedVector3Array()
	var grain_ids := PackedInt64Array()
	var offsets := PackedVector3Array()
	var shoulders := PackedVector2Array()
	var profiles := PackedVector3Array()
	var seams := PackedInt64Array()
	var area := PackedFloat32Array()
	for key: int in _rests:
		seams.append(key)
		area.append(_rests[key].area_m2)
	for i in w.position.size():
		var s: int = w.serials[i]
		if not shares.has(s): continue
		points.append(w.position[i])
		speeds.append(w.velocity[i])
		var grain := _grain[s]
		rest.append(grain.rest)
		stretch.append(grain.stretch)
		grain_ids.append(grain.nucleus)
		offsets.append(grain.centre)
		shoulders.append(grain.ridge)
		profiles.append(Vector3(grain.slope.x,grain.cap,grain.slope.y))
		var q: Quaternion = _frames.get(s,Quaternion.IDENTITY)
		spins.append(Vector4(-q.x,-q.y,-q.z,q.w))
		radii.append(grain.r)
		mass.append(grain.mg)
		cracks.append(int(_damaged.has(s)))
		pieces.append(_parts.get(s,0))
		keys.append(s)
		islands.append(components[grain.slot])
		solid_share.append(fraction[grain.slot])
		var orient := q*grain.basis.get_rotation_quaternion()
		cross.append(grain.span)
		frames.append(Vector4(-orient.x,-orient.y,-orient.z,orient.w))
		var prev: int = w.sections.get(s,{}).get("previous",0)
		prior.append(prev if prev and _rests.has(_id(prev,s)) else 0)
	return {"shoulders":shoulders,"grain_ids":grain_ids,"offsets":offsets,"profiles":profiles,"stretch":stretch,"seams":seams,"seam_m2":area,
		"section_m":cross,"orientation":frames,"predecessors":prior,"island":islands,"bound_fraction":solid_share,
		"position":points,"rest":rest,"spin":spins,"velocity":speeds,"radii":radii,"masses_mg":mass,
		"fracture":cracks,"piece":pieces,"serials":keys,"load_n":load_n,"capacity_n":capacity_n,
		"dry_contact_Ns":dry_contact_ns,"frozen_contacts":frozen_contacts,
		"broken":failures,"components":fragments,"density_kg_m3":density}
