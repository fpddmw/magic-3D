extends RefCounted
## A one-step, finite contribution to a single fluid. A caller funds
## each step. Only contact history and bounded guide slip survive.
## Distances and normals are in the local orthonormal frame of the constraint.
const SPHERE := 0
const BOX := 1
const PLANE := 2
const CYLINDER := 3
const PATH := 4
const DRIVE := 0
const WEIGHT := 1
const GUIDE := 2
const LIMIT := 3
# A signed component is quantized once, far below the spatial resolution
# of the solver. Even 1,000 providers at 180 m/s² over .1 s fit in int64.
const UNITS_PER_M_S := 1099511627776.0 # 2^40

var action: int
var shape: int
var polarity := 1.
var half := Vector3.ONE
var _motion := preload("res://world_law/capabilities/fluid_frame.gd").new()
var frame: Transform3D:
	get: return _motion.pose
var linear: Vector3:
	get: return _motion.linear
var angular: Vector3:
	get: return _motion.angular
var acceleration := 0.
var force_n := 0.
var guide_speed := 0.
var response := 0.
var reach := 0.
var direction := Vector3.RIGHT
var divergent := false
var tapered := false
var slide_only := false
var align := false
var circulate := false
var entrain := false
var along := false
var swirl := false
var path := PackedVector3Array()
var round_m := 0.
var continuous := false
var slip := Vector3.ZERO
var strength := 1.
var phase := ""
var participation := {}
var selection_reach := 0.
var selection_mask := 0
var selection_token := 0
var membership := {}
var requested_ns := 0.
var applied_ns := 0.
var liquid_ns := 0.
var work_j := 0.
var _gain := 0.
var _history := {}
var _trial := PackedVector3Array()
var _origin := Vector3.ZERO
var _basis := Basis.IDENTITY
var _distance := 0.
var _normal := Vector3.UP


func configure(spatial: Dictionary, op: Dictionary) -> void:
	phase = op.get("phase","")
	var geo: Dictionary = spatial.geometry
	match geo.shape:
		"sphere":
			shape = SPHERE
			half = Vector3.ONE * float(geo.radius_m)
		"box", "plane":
			shape = BOX if geo.shape == "box" else PLANE
			half = Vector3(geo.half_m[0], geo.half_m[1], geo.half_m[2])
		"cylinder":
			shape = CYLINDER
			half = Vector3(geo.radius_m,geo.half_length_m,geo.radius_m)
		"path":
			shape = PATH
			half = Vector3.ONE*geo.radius_m
			round_m = geo.get("round_m",0.)
			for p in geo.points_m: path.append(Vector3(p[0],p[1],p[2]))
	acceleration = op.max_accel_m_s2
	force_n = op.max_force_n
	match op.ability:
		"counter_gravity":
			action = WEIGHT
		"accelerate":
			action = DRIVE
			direction = Vector3(op.direction[0], op.direction[1], op.direction[2]).normalized()
			divergent = op.distribution == "opposed"
			tapered = op.distribution == "tapered"
		"guide_velocity":
			action = GUIDE
			slide_only = op.mode == "slide"
			align = op.mode == "align"
			circulate = op.mode == "circulate"
			entrain = op.mode == "entrain"
			along = op.mode == "along"
			swirl = op.mode == "swirl"
			guide_speed = op.speed_m_s
			response = op.response_s
			reach = op.reach_m
		"normal_boundary":
			action = LIMIT
			polarity = 1. if op.allowed_side == "outside" else -1.


func offer(pose: Transform3D, gain: float, dt: float, oldest_serial: int) -> void:
	# Teleporting a reference cannot teleport its charges. A discontinuous
	# retarget acquires contacts afresh, including native contact bits.
	continuous = _motion.sample(pose, dt, 12., 8., gain > 0. and strength > 0.)
	if not continuous:
		_history.clear()
		slip = Vector3.ZERO
	for key: int in _history.keys():
		if key < oldest_serial: _history.erase(key)
	strength = clampf(gain, 0., 1.)
	requested_ns = 0.
	applied_ns = 0.
	liquid_ns = 0.
	work_j = 0.


func _sample(q: Vector3) -> bool:
	match shape:
		SPHERE:
			var r := q.length()
			_distance = r - half.x
			_normal = q / r if r > .00001 else Vector3.UP
		BOX:
			var delta := q - q.clamp(-half, half)
			if delta.length_squared() > 1.e-10:
				_distance = delta.length()
				_normal = delta / _distance
			else:
				var slack := half - q.abs()
				var axis := slack.min_axis_index()
				_distance = -slack[axis]
				_normal = Vector3.ZERO
				_normal[axis] = 1. if q[axis] >= 0. else -1.
		PLANE:
			# y bounds the working depth, xz are finite apertures. No
			# phantom side or back walls on a patch.
			if absf(q.x) > half.x or absf(q.z) > half.z or absf(q.y) > half.y:
				return false
			_distance = q.y
			_normal = Vector3.UP
	return true


func _request(q: Vector3, relative: Vector3, serial: int, spacing: float, dt: float) -> Vector3:
	if action == DRIVE:
		if _distance > 0. and shape != PLANE:
			return Vector3.ZERO
		var axis := _basis * direction
		var weight := tanh(q.dot(direction)/spacing) if divergent else 1.
		if tapered:
			var u := q.abs()/half
			weight = 1.-smoothstep(0.,1.,u.length()) if shape==SPHERE else (
				(1.-smoothstep(0.,1.,u.x))*(1.-smoothstep(0.,1.,u.y))*(1.-smoothstep(0.,1.,u.z)))
		return axis * (acceleration * dt * weight)
	var normal := _basis * _normal
	if entrain:
		var fade := 1.-smoothstep(0., reach, maxf(_distance,0.))
		var follow := relative + slip * (.25 / response)
		return (-follow * ((1.-exp(-dt/response))*fade)).limit_length(guide_speed*dt/response)
	if circulate:
		var radial := Vector2(q.x,q.y).length()
		if radial>half.x+reach or absf(q.z)>reach: return Vector3.ZERO
		var n := (_basis.x*q.x+_basis.y*q.y)/maxf(.04*half.x,radial)
		var weight := 1.-smoothstep(.35*reach,reach,absf(q.z))
		var tangent := guide_speed*(.48+.52*weight)*minf(1.,radial/half.x)
		var tangent_axis := _basis.z.cross(n)
		var turn := clampf(relative.dot(tangent_axis),0.,tangent)
		var desired := tangent_axis*tangent+n*(.31*(half.x-radial)/response-.69*response*turn*turn/maxf(half.x*.1,radial))
		var gain := (1.-exp(-dt/response))*weight*(1.-smoothstep(.5*reach,reach,radial-half.x))
		return ((desired.limit_length(guide_speed)-relative)*gain).limit_length(guide_speed*dt/response)
	if action == LIMIT:
		var gap := _distance * polarity
		# A keep-in surface admits the incident stream. Nothing is pulled
		# through the intervening air. If capacity is exceeded a leak escapes.
		if gap >= 0.:
			_history[serial] = true
		elif not _history.has(serial) or gap < -spacing * .75:
			_history.erase(serial)
			return Vector3.ZERO
		normal *= polarity
		var vn := relative.dot(normal)
		# A fast thread in a small aperture may need several substeps
		# to brake. Predict the stopping distance, still clamped by the
		# actual funded impulse. No position projection or tangential drag.
		var closing := maxf(-1.4, .19 * gap / dt)
		if gap > 0.:
			closing = minf(gap / dt, sqrt(2. * acceleration * strength * gap))
		return normal * maxf(0., -vn - closing)
	# Guide only the normal component towards a region or onto a tangent.
	# In the interior of a collection volume there is no invisible brake.
	var d := _distance
	if shape == PLANE:
		if d < 0.: normal = -normal
		d = absf(d)
	if absf(d) > reach or (not slide_only and d <= 0.):
		return Vector3.ZERO
	var inward := 0. if slide_only else minf(guide_speed, d / response)
	if align:
		# Follow the normal with finite full-velocity relaxation. Suppress
		# transverse speed only outside the region and pay for that impulse.
		return ((-inward * normal - relative) * (1. - exp(-dt / response))).limit_length(guide_speed * dt / response)
	var change := (-inward - relative.dot(normal)) * (1. - exp(-dt / response))
	# Match the requested normal speed from either side. An approaching
	# stream keeps all transverse motion while slowing down near the target.
	change = clampf(change, -guide_speed * dt / response, guide_speed * dt / response)
	return normal * change


## All providers see the same free velocity (including gravity and internal
## pressure). Contributions are accumulated separately and applied together.
func contribute(points: PackedVector3Array, free: PackedVector3Array, ids: PackedInt64Array,
		gravity: Vector3, unit_kg: float, spacing: float, dt: float, remaining_s: float,
		sum: PackedInt64Array, weights: PackedFloat32Array,
		strain := PackedFloat32Array(), active := PackedFloat32Array()) -> void:
	_gain = 0.
	if strength <= 0.: return
	# One rigid frame applies to every share, including newly admitted
	# dispersed samples. Read it once for this substep.
	var translation := linear
	var spin := angular
	_origin = frame.origin - translation * remaining_s
	_basis = frame.basis
	var inverse := _basis.transposed()
	var limit := acceleration * dt
	var demand := 0.
	var liquid := 0.
	var first_air := points.size() - strain.size()
	var gravity_delta := (-gravity * dt).limit_length(limit)
	var slip_sum := Vector3.ZERO
	var observed := 0.
	_trial.resize(points.size())
	for i in points.size():
		if selection_token and (selection_token not in membership.get(ids[i],[]) \
				or points[i].distance_squared_to(_origin)>selection_reach*selection_reach):
			_trial[i] = Vector3.ZERO
			continue
		var offset := points[i] - _origin
		var q := inverse * offset
		var impulse := Vector3.ZERO
		if action == WEIGHT:
			if (q.length_squared() <= half.x * half.x if shape == SPHERE else q.abs() == q.clamp(-half, half).abs()):
				impulse = gravity_delta
		elif _sample(q):
			var v := free[i] - translation - spin.cross(offset)
			# A damper follows the frame. The separately paid lift provider
			# is responsible for offsetting the impulse of gravity.
			if entrain:
				v -= gravity * dt
				var share := weights[i] * (1. - smoothstep(0.,reach,maxf(_distance,0.)))
				if not phase.is_empty():
					var fraction: float = participation.get(ids[i],0.)
					share *= fraction if phase=="solid" else (1.-fraction)
				observed += share
				slip_sum += v * share
			impulse = _request(q, v, ids[i], spacing, dt).limit_length(limit)
		elif action == LIMIT:
			_history.erase(ids[i])
		if i >= first_air: impulse *= active[i-first_air]
		var solid: float = participation.get(ids[i], 0.)
		if not phase.is_empty():
			impulse *= solid if phase == "solid" else 1.-solid
		_trial[i] = impulse
		var requested := impulse.length() * weights[i]
		demand += requested
		if phase != "solid": liquid += requested * (1.-solid if phase.is_empty() else 1.)
	if entrain:
		slip = (slip+slip_sum*(dt/observed)).limit_length(reach) if observed>0. else Vector3.ZERO
	if demand <= 0.: return
	_gain = strength * minf(1., force_n * dt / (unit_kg * demand))
	requested_ns += demand * strength * unit_kg
	applied_ns += demand * _gain * unit_kg
	liquid_ns += liquid * _gain * unit_kg
	var scale := _gain * UNITS_PER_M_S
	for i in points.size():
		var v := _trial[i]
		sum[3*i] += roundi(v.x * scale)
		sum[3*i+1] += roundi(v.y * scale)
		sum[3*i+2] += roundi(v.z * scale)
		# A packet subtends a smaller area along converging paths. Use
		# the actual relative inward speed, not a cast progress curve.
		if i >= first_air and action == GUIDE and shape == SPHERE and not slide_only:
			var r := points[i] - _origin
			var length := r.length()
			if length > half.x and length <= half.x + reach:
				var inward := -(free[i] - translation + v * _gain).dot(r / length)
				strain[i-first_air] += maxf(0., inward) * _gain * active[i-first_air] / length


# Allocate the actual change of kinetic energy at the common mid-step
# velocity. Signed work is diagnostic. Billing never nets opposing impulses.
func account(free: PackedVector3Array, start: PackedVector3Array, delta: PackedVector3Array,
		weights: PackedFloat32Array, unit_kg: float) -> void:
	if _gain <= 0.: return
	for i in free.size():
		var mid := .5 * (free[i] + start[i] + delta[i])
		work_j += unit_kg * weights[i] * _gain * _trial[i].dot(mid)
