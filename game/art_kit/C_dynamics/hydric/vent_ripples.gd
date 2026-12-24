extends RefCounted
## Short optical rings on the outward surface, below the resolution of
## the mechanical capillary mode. Each stroke keeps its issuing motion.
const LIMIT := 16
var _rings := PackedVector4Array()
var _drift := PackedVector3Array()
var _strength := PackedFloat32Array()
var _next := 0
var _credit := 0.
var _rng := RandomNumberGenerator.new()


func clear() -> void:
	_rings.clear()
	_drift.clear()
	_strength.clear()
	_credit = 0.
	_next = 0
	_rng.seed = 7021


func advance(state: Dictionary) -> void:
	var dt: float = state.resolved.get("dt_s",0.)
	if dt<=0.: return
	var any := false
	for k in _rings.size():
		var a := _rings[k]
		var v := _drift[k]*dt
		a += Vector4(v.x,v.y,v.z,-dt)
		_rings[k] = a
		any = any or a.w>0.
	if not any and not _rings.is_empty():
		_rings.clear()
		_drift.clear()
		_strength.clear()
	if not state.has("vents") or state.liquid_mg<=0: return
	var sites: PackedVector4Array = state.vents
	var total := 0.
	for point in sites: total += point.w
	if not total: return
	var strength := 1.-exp(-total*2.7/dt)
	_credit += strength*dt*39.
	while _credit>=1.:
		_credit -= 1.
		var mass := total*_rng.randf()
		var k := 0
		while k<sites.size()-1 and mass>sites[k].w:
			mass -= sites[k].w
			k += 1
		var site := sites[k]
		var ring := Vector4(site.x,site.y,site.z,.39)
		var speed: Vector3 = state.vent_velocity[k]
		if _rings.is_empty():
			_rings.resize(LIMIT)
			_drift.resize(LIMIT)
			_strength.resize(LIMIT)
		_rings[_next] = ring
		_drift[_next] = speed
		_strength[_next] = .28+.72*strength
		_next = (_next+1)%LIMIT


func bind(paint: ShaderMaterial) -> void:
	paint.set_shader_parameter("has_vents",not _rings.is_empty())
	if not _rings.is_empty():
		paint.set_shader_parameter("ripples",_rings)
		paint.set_shader_parameter("vent_strength",_strength)
