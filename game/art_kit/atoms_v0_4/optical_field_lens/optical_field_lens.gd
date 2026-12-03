extends Node3D
## Metre-space source, no renderable or shadow caster. The camera's opaque and
## transparent receivers have both been drawn when the field reads radiance.
const FieldPass = preload("field_pass.gd")
@export var dust_gain := 1.
var gm := 0.
var horizon := 0.
var chi := 0.
var extent := 0.
var dye := Color.WHITE
var clock := 0.
var wave := -1.
var wave_signed := 0.
var extinction := 0.
var effect: FieldPass
var _host: Camera3D
var _chain: Dictionary
var _pressure_slot:=false
const SLOT := &"_v04_optical_fields"

func set_field_state(field_gm: float, horizon_radius_m: float, horizon_ratio: float, lens_extent_m: float, tint := Color(.55,.72,.96,1.)) -> void:
	gm = maxf(0.,field_gm)
	horizon = maxf(0.,horizon_radius_m)
	chi = maxf(0.,horizon_ratio)
	extent = maxf(0.,lens_extent_m)
	dye = tint
	wave = -1.
	extinction = 0.
	sync_camera()

## A moving pressure front uses the same depth-safe transport of radiance.
func set_wave_state(radius: float, reach: float, impulse: float, optical_depth := 0.) -> void:
	wave = maxf(0.,radius)
	extent = maxf(0.,reach)
	wave_signed = impulse
	extinction = maxf(0., optical_depth)
	horizon = 0.
	gm = 0.
	chi = 0.
	sync_camera()

func _process(dt: float) -> void:
	clock += dt
	sync_camera()

func _exit_tree() -> void:
	_detach()

func _detach() -> void:
	if effect == null: return
	var stack: Compositor = _chain.stack
	if _pressure_slot:
		_chain.fronts.erase(get_instance_id())
		effect.submit_fronts(_chain.fronts.values())
	else:effect.submit(PackedFloat32Array())
	if not _pressure_slot or _chain.fronts.is_empty():
		var effects := stack.compositor_effects
		effects.erase(effect)
		stack.compositor_effects = effects
		if _pressure_slot:_chain.pressure_effect=null
	_chain.count -= 1
	if is_instance_valid(_host) and _chain.count == 0:
		if _host.compositor == stack: _host.compositor = _chain.prior
		if _host.has_meta(SLOT) and _host.get_meta(SLOT).stack == stack: _host.remove_meta(SLOT)
	effect = null
	_host = null
	_chain = {}

func sync_camera() -> void:
	if not is_inside_tree() or DisplayServer.get_name()=="headless": return
	var eye := get_viewport().get_camera_3d()
	if not is_visible_in_tree() or not eye or extent<=0. or (gm<=0. and (chi<=.96 or horizon<=0.) and (wave<0. or (absf(wave_signed)<.00001 and extinction<=0.))) or eye.is_position_behind(global_position):
		_detach()
		return
	if _host != eye or not effect or eye.compositor != _chain.stack or _pressure_slot!=(wave>=0.):
		_detach()
		_host = eye
		var prior := eye.compositor
		_chain = eye.get_meta(SLOT) if eye.has_meta(SLOT) else {}
		if _chain.is_empty() or _chain.stack != prior:
			var stack := Compositor.new()
			var inherited := prior
			if not inherited:
				# Godot 4.5 WorldEnvironment selects the first member of this
				# scenario group when it installs its compositor.
				var group := "_world_compositor_%d" % eye.get_world_3d().scenario.get_id()
				var env := get_tree().get_first_node_in_group(group) as WorldEnvironment
				if env: inherited = env.compositor
			if inherited: stack.compositor_effects = inherited.compositor_effects.duplicate()
			_chain={"prior":prior,"stack":stack,"count":0,"fronts":{},"pressure_effect":null}
			eye.set_meta(SLOT,_chain)
			eye.compositor=stack
		_pressure_slot=wave>=0.
		effect=_chain.pressure_effect if _pressure_slot else null
		if not effect:
			effect=FieldPass.new()
			var effects := eye.compositor.compositor_effects
			effects.append(effect)
			eye.compositor.compositor_effects=effects
			if _pressure_slot:_chain.pressure_effect=effect
		_chain.count+=1
	var size:=get_viewport().get_visible_rect().size
	var centre:=eye.unproject_position(global_position)
	var pixels_m:=centre.distance_to(eye.unproject_position(global_position+eye.global_basis.x.normalized()))
	var tint_linear:=dye.srgb_to_linear()
	var state:=PackedFloat32Array([centre.x/size.x, centre.y/size.y, pixels_m/size.y, extent,
		-eye.to_local(global_position).z,eye.near,eye.far,gm, horizon,chi,clock,dust_gain,
		tint_linear.r,tint_linear.g,tint_linear.b,wave,wave_signed,extinction])
	if _pressure_slot:
		_chain.fronts[get_instance_id()]=state
		effect.submit_fronts(_chain.fronts.values())
	else:effect.submit(state)

func _notification(what:int)->void:
	if what==NOTIFICATION_VISIBILITY_CHANGED and is_inside_tree():sync_camera()
