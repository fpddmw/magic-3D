extends "res://art_kit/A_carriers/hydric/part.gd"
## Sample local ice and liquid depths independently. Delta is measured here
## between physical field snapshots. Stopping the exchange clears the front.
@export_enum("Liquid", "Ice", "Freezing", "Thawing") var layer := 0
var image: Image
var field: ImageTexture
var _impulse := 0.
var _excitation := 0.
var _normal_velocity := 0.
var _rise := 0.
var _distance := 0.
var _impact := Vector3.ZERO
const MAX_IMPACTS := 20
var _pulses := PackedVector4Array()
var _pulse_count := 0
var _scales := PackedFloat32Array()


func reset_source() -> void:
	_impulse = 0.
	_excitation = 0.
	_normal_velocity = 0.
	_rise = 0.
	_distance = 0.
	_impact = Vector3.ZERO
	_pulse_count = 0
	paint.set_shader_parameter("pulse_count", 0)
	paint.set_shader_parameter("normal_speed", 0.)
	paint.set_shader_parameter("disturbance", Vector4.ZERO)
	hide()


# A spray of impacts is not one moving oscillator. Keep independent wave
# origins. Only combine very close arrivals on the same wavefront.
func _hit(point: Vector3, impulse: float, footprint: float) -> void:
	if _pulses.is_empty():
		_pulses.resize(MAX_IMPACTS)
		_scales.resize(MAX_IMPACTS)
	# Preserve the original scale as the pulse fades, or a dying
	# large wave will brighten into a short ripple on its way out.
	var scale := smoothstep(.32,5.,impulse) if footprint > 0. else 1.
	var site := Vector2(point.x, point.z)
	var weakest := 0
	for i in _pulse_count:
		var pulse := _pulses[i]
		if pulse.w < _pulses[weakest].w: weakest = i
		if pulse.z > .11 or absf(_scales[i]-scale) > .06: continue
		var old := Vector2(pulse.x, pulse.y)
		if site.distance_squared_to(old) < .22*.22:
			var fraction := impulse / (pulse.w + impulse)
			var xy := old.lerp(site, fraction)
			_pulses[i] = Vector4(xy.x, xy.y, pulse.z*(1.-fraction), pulse.w+impulse)
			return
	var slot := _pulse_count
	if _pulse_count == MAX_IMPACTS:
		if _pulses[weakest].w >= impulse: return
		slot = weakest
	else:
		_pulse_count += 1
	_pulses[slot] = Vector4(site.x, site.y, 0., impulse)
	_scales[slot] = scale


func _waves(dt: float, depth: float) -> void:
	if _pulse_count == 0: return
	var travel := dt * sqrt(9.81 * depth)
	var decay := exp(-2.75 * dt)
	var active := 0
	for i in _pulse_count:
		var pulse := _pulses[i]
		# A low-energy contact makes short capillary wakes.
		var broad := _scales[i]
		pulse.z += travel * lerpf(.26, 1., broad)
		pulse.w *= decay
		if pulse.w < lerpf(.004,.35,broad) or depth <= 0.: continue
		_scales[active] = broad
		_pulses[active] = pulse
		active += 1
	_pulse_count = active
	paint.set_shader_parameter("pulse_count", active)
	paint.set_shader_parameter("pulses", _pulses)
	paint.set_shader_parameter("impact_scale", _scales)


func read(kind: StringName, p: Dictionary) -> void:
	if p.get("world_id") != subject:
		return
	if kind == &"flow_transfer" and layer == 0:
		if p.has("surface_velocity"):
			_normal_velocity = p.surface_velocity.y
		for sink in p.get("suction_sinks", []):
			_impact = sink.world_pt
			_impulse = -minf(1., sink.flux_mg_s / 310e6)
		for touch in p.get("surface_impacts", []):
			var impulse: Variant = touch.get("impulse_Ns")
			if (impulse is float or impulse is int) and is_finite(impulse) and impulse > 0.:
				_hit(to_local(touch.position), impulse, touch.get("footprint_m",0.))
				continue
			_impact = touch.position
			_impulse = minf(1., touch.speed_m_s / 5.)
		return
	if kind != &"phase_fraction":
		return
	var dims: Vector2i = p.get("grid_dims", Vector2i.ONE)
	var area: Vector2
	var frozen: Array
	var liquid: Array
	if p.has("h_ice_field") and p.has("h_water_field"):
		area = Vector2(p.footprint.x, p.footprint.z)
		frozen = p.h_ice_field
		liquid = p.h_water_field
	elif p.has("liquid_m3") and layer == 0:
		area = Vector2(p.footprint.x,p.footprint.z)
		if minf(area.x, area.y) <= 0.:
			return
		frozen = [0.]
		liquid = [p.liquid_m3 / (area.x * area.y)]
	else:
		return
	if frozen.size() != dims.x * dims.y or liquid.size() != frozen.size():
		return
	var fresh := not image or image.get_size() != dims
	if fresh:
		image = Image.create(dims.x, dims.y, false, Image.FORMAT_RGBAF)
		field = ImageTexture.create_from_image(image)
		paint.set_shader_parameter("heights", field)
	global_position = p.bed
	var dt: float = p.get("dt_s", 0.)
	if layer == 0 and dt > 0.:
		_waves(dt, liquid.max())
		_excitation = lerpf(_excitation, _impulse, 1.-exp(-dt*6.))
		_impulse = 0.
		if _normal_velocity != 0. or _rise != 0.:
			_rise = lerpf(_rise, _normal_velocity, 1.-exp(-dt*6.))
			_normal_velocity = 0.
			if absf(_rise) < .0001: _rise = 0.
			paint.set_shader_parameter("normal_speed", _rise)
		if absf(_excitation) < .0001:
			_excitation = 0.
		else:
			_distance = fmod(_distance + dt * sqrt(9.81 * minf(.25, liquid.max())), TAU)
		var origin := to_local(_impact)
		paint.set_shader_parameter("disturbance", Vector4(origin.x, origin.z, _distance, _excitation))
	var active := false
	for z in dims.y:
		for x in dims.x:
			var i := z * dims.x + x
			var h := float(frozen[i])
			var w := float(liquid[i])
			var rate := 0.
			if not fresh and dt > 0. and p.get("delta_ice_mg", 0) != 0:
				rate = (h - image.get_pixel(x, z).r) / dt
			active = active or (layer == 0 and w > 0.) or (layer == 1 and h > 0.) \
				or (layer == 2 and rate > .00001) or (layer == 3 and rate < -.00001)
			image.set_pixel(x, z, Color(h, w, rate, 1. if w+h > 0. else 0.))
	visible = active
	if active:
		field.update(image)
		paint.set_shader_parameter("extent_m", area)
