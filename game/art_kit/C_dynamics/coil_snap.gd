extends Resource
## Visual time only. Each caller owns its history. A dormant or cancelled
## drive can release its existing outline, but cannot start a snap.
@export var gather: Curve
@export var snap: Curve
@export var prepare_s := 2.30
@export var strike_s := .225
@export var lag_s := .092
@export var fade_s := .48


func bind(token: Dictionary) -> Dictionary:
	return {"token":token.duplicate(), "age":0., "released":false, "quiet":0.,
		"tail":0., "strength":0., "weight":0., "accent":0., "echo":0.,
		"direction":Vector3.ZERO, "phase":0., "tension":0., "suppression":0.}


func capture_visual(state: Dictionary) -> Dictionary:
	return state.duplicate(true)


func transition(state: Dictionary, prior: Dictionary) -> bool:
	if prior.get("token")!=state.token: return false
	state.merge(prior,true)
	return true


func _beat(t: float) -> float:
	if t<=0.: return 0.
	return snap.sample_baked(minf(1.,t/strike_s))*(1.-smoothstep(strike_s*.58,fade_s,t))


func sample(s: Dictionary, dt: float, held: bool, delivered: float, direction: Vector3) -> Vector4:
	if not s.released and delivered>0. and s.weight>0.:
		s.released = true
		s.strength = clampf(delivered,0.,1.)*(.32+.68*s.tension)*s.weight
	if not direction.is_zero_approx():
		s.direction = s.direction.lerp(direction.normalized(),1.-exp(-dt*30.))
	if held and not s.released:
		s.quiet = 0.
		s.age = minf(prepare_s,s.age+dt)
		s.phase = s.age/prepare_s
		s.weight = minf(1.,s.weight+dt/.12)
	else:
		s.quiet += dt
		s.weight = maxf(0.,s.weight-dt/(strike_s if s.released else fade_s))
		if s.quiet>=fade_s: settle(s)
	if s.released:
		s.tail += dt
		s.accent = s.strength*_beat(s.tail)
		s.echo = s.strength*_beat(s.tail-lag_s)
	s.tension = gather.sample_baked(s.phase)*s.weight
	s.suppression = clampf(.94*s.tension+.86*s.accent-.88*s.echo,0.,1.)
	return Vector4(s.tension,s.accent,s.suppression,s.echo)


func settle(s: Dictionary) -> void:
	if s.released and s.tail<fade_s+lag_s: return
	s.merge(bind(s.token),true)
