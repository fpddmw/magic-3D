extends RefCounted
## One advance measured from a basal face. All lengths are metres.
## The section is a rectangle with four clipped corners. Along the local
## y-axis both transverse lengths are piecewise linear. A shear carries the tip
## in the xz plane, without changing any volume.
const CUT := .60
const FILL := 1. - .5*CUT*CUT
const SMALL := .000001

## Lateral faces and faster terminating faces meet at a local shoulder.
## (fraction of height, fraction of basal side). Directional incidence
## controls the relative exposure of the two families, not a clock.
static func shoulder(slope: Vector2, cap: float) -> Vector2:
	var incidence := absf(slope.x)/(1.+slope.length())
	var level_y := .11+.77*incidence
	return Vector2(level_y,1.-.16*level_y*(1.-cap))


static func side(t: float, cap: float, ridge: Vector2) -> float:
	if not ridge.x: return lerpf(1.,cap,t)
	return lerpf(1.,ridge.y,t/ridge.x) if t < ridge.x \
		else lerpf(ridge.y,cap,(t-ridge.x)/(1.-ridge.x))


static func section(a: float,b: float,ridge: Vector2,base: float) -> Vector2:
	if ridge.x <= a or ridge.x >= b: return Vector2.ZERO
	var position := (ridge.x-a)/(b-a)
	if position <= SMALL or position >= 1.-SMALL: return Vector2.ZERO
	return Vector2(position,minf(1.,ridge.y/base))


static func _integral(a: float, b: float) -> float:
	return FILL*(a*a+a*b+b*b)/3.


static func area_factor(cap: float,ridge := Vector2.ZERO) -> float:
	if not ridge.x: return _integral(1.,cap)
	return ridge.x*_integral(1.,ridge.y)+(1.-ridge.x)*_integral(ridge.y,cap)


## Return basal width and depth, penetration and end/basal length ratio.
## Spread follows the square root of penetration. Once the footprint
## fills, the same additional volume advances only the terminal planes.
## A finite stop is pre-admitted against area_factor by the caller.
static func advance(volume: float, aperture: Vector2, lateral_ratio: float,
		cap: float, ridge: Vector2, stop_m := INF) -> Vector4:
	if volume <= 0. or stop_m <= 0.: return Vector4.ZERO
	var area := aperture.x*aperture.y
	var height := volume / (area * area_factor(cap,ridge))
	var full := sqrt(area)/maxf(SMALL,lateral_ratio)
	var reach := minf(stop_m,maxf(height,sqrt(full*height)))
	var scale := sqrt(height/reach)
	return Vector4(aperture.x*scale,aperture.y*scale,reach,cap)


## Invert the area integral on the segment containing this mass share.
## Adjacent slices agree at the cut regardless of their sample budgets.
static func _level(share: float, cap: float) -> float:
	if cap > .99999: return share
	# Factored difference of cubes stays stable for short, wide cuts.
	var size := pow(1.-share*(1.-cap*cap*cap),1./3.)
	return share*(1.+cap+cap*cap)/(1.+size+size*size)


static func level(share: float, cap: float, ridge: Vector2) -> float:
	if share <= 0. or share >= 1.: return share
	if not ridge.x: return _level(share,cap)
	var start := ridge.x*_integral(1.,ridge.y)/area_factor(cap,ridge)
	if share < start: return ridge.x*_level(share/start,ridge.y)
	return ridge.x+(1.-ridge.x)*_level((share-start)/(1.-start),cap/ridge.y)


static func offset(height: float, lean: Vector2) -> Vector3:
	return Vector3(lean.x*height,height,lean.y*height)


## Distance to the outermost face in a given direction. Bounds,
## "is there material here?" and the readout share this same section.
static func support(n: Vector3, span: Vector3, slope: Vector2, cap: float, ridge: Vector2) -> float:
	var x := absf(n.x)*span.x
	var z := absf(n.z)*span.z
	var rim := x+z-CUT*minf(x,z)
	var end := (n.y+n.x*slope.x+n.z*slope.y)*span.y
	var far := maxf(rim-end,rim*cap+end)
	if ridge.x: far = maxf(far,rim*ridge.y+end*(2.*ridge.x-1.))
	return .5*far


static func bound(span: Vector3, slope: Vector2) -> float:
	return .5*(span+Vector3(absf(slope.x),0.,absf(slope.y))*span.y).length()


## Evaluate the side planes and both end faces, returning the maximum
## signed clearance and its outward normal in the material frame.
static func surface(v: Vector3, span: Vector3, slope: Vector2, cap: float, ridge: Vector2) -> Vector4:
	var half := span*.5
	var best := Vector4(0.,1. if v.y >= 0. else -1.,0.,absf(v.y)-half.y)
	if ridge.x:
		var g1 := (ridge.y-1.)/(span.y*ridge.x)
		var g2 := (cap-ridge.y)/(span.y*(1.-ridge.x))
		best = _planes(v,half,slope,g1,1.+g1*(v.y+half.y),best)
		return _planes(v,half,slope,g2,cap+g2*(v.y-half.y),best)
	var gradient := (cap-1.)/span.y
	return _planes(v,half,slope,gradient,1.+gradient*(v.y+half.y),best)


static func _planes(v: Vector3, half: Vector3, slope: Vector2,
		gradient: float, t: float, best: Vector4) -> Vector4:
	var u := (v.x-slope.x*v.y)/half.x
	var w := (v.z-slope.y*v.y)/half.z
	var ax := (1. if u >= 0. else -1.)/half.x
	var az := (1. if w >= 0. else -1.)/half.z
	var nx := Vector3(ax,-ax*slope.x-gradient,0.)
	var nz := Vector3(0.,-az*slope.y-gradient,az)
	var d := (absf(u)-t)/nx.length()
	if d > best.w:
		nx = nx.normalized()
		best = Vector4(nx.x,nx.y,nx.z,d)
	d = (absf(w)-t)/nz.length()
	if d > best.w:
		nz = nz.normalized()
		best = Vector4(nz.x,nz.y,nz.z,d)
	var corner := Vector3(ax,-ax*slope.x-az*slope.y-(2.-CUT)*gradient,az)
	d = (absf(u)+absf(w)-(2.-CUT)*t)/corner.length()
	if d > best.w:
		corner = corner.normalized()
		best = Vector4(corner.x,corner.y,corner.z,d)
	return best


## Physical hull for a custody transfer only. The material record and
## readout continue to own the surface throughout the handoff.
static func vertices(span: Vector3, slope: Vector2, cap: float, ridge: Vector2) -> PackedVector3Array:
	var points := PackedVector3Array()
	var cuts := [0.,ridge.x,1.] if ridge.x else [0.,1.]
	for t: float in cuts:
		var origin := offset(span.y*(t-.5),slope)
		var radius := .5*side(t,cap,ridge)
		for sx: float in [-1.,1.]:
			for sz: float in [-1.,1.]:
				var rim := Vector3(sx*span.x,0.,sz*span.z)*radius
				points.append(origin+rim*Vector3(1.,1.,1.-CUT))
				points.append(origin+rim*Vector3(1.-CUT,1.,1.))
	return points
