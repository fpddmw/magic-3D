extends Node3D
## Converts animation beats and committed receipts into eight presentation layers.
## Providers own mass, work, heat, collision and gameplay outcomes.

const Spec = preload("spell_presentation_spec.gd")
const SigilScene = preload("res://art_kit/families/F16_sigil/F16_sigil.tscn")
const FluidShader = preload("spell_fluid_volume.gdshader")
const GroundShader = preload("spell_ground_decal.gdshader")
const GuideShader = preload("sigil_guides.gdshader")

signal cast_omen(spec: Spec)
signal cast_release(spec: Spec)
signal audio_cue(stage: StringName, family: StringName, position: Vector3)
signal beat_observed(beat: StringName)
signal interrupted

@onready var ground: Node3D = $Ground
@onready var shapes: Node3D = $Shapes
@onready var volume: Node3D = $Volume
@onready var fragments: Node3D = $Fragments
var rig
var lights
var lens
var spec: Spec
var sigil
var guides: MeshInstance3D
var carrier: Node3D
var ribbons: Array[MeshInstance3D] = []
var ground_origin := Vector3.ZERO
var center := Vector3.ZERO
var direction := Vector3.FORWARD
var age := 0.0
var _flies: Array[Dictionary] = []
var veils: Array[MeshInstance3D] = []
var grains: MultiMeshInstance3D
var stone_sources: Array[RigidBody3D] = []
var stone_dust: Array[MeshInstance3D] = []
var sweep_wash: MeshInstance3D
var freezing_mist: MeshInstance3D
var frost_edges: Array[MeshInstance3D] = []
var home_attenuation := 1.45
var _shake := 0.0
var _ending := false
var _time_of_tail := -1.0
var _owns_light := false
var _follow_omen := false
var _umbra_mark: MeshInstance3D
var _luminous_contact := false
var _performance := false
var _slow_rate := 1.0
var _previous_v_offset := 0.0


func bind_clock(clock, shared_lights, shared_camera) -> void:
	rig = clock
	lights = shared_lights
	lens = shared_camera
	_previous_v_offset = lens.camera.v_offset
	home_attenuation = lights.spell_light.omni_attenuation
	for beat in rig.BEATS:
		rig.connect(beat, _beat.bind(beat))


func begin(recipe: Spec, origin: Vector3, heading: Vector3, locus: Vector3) -> bool:
	if spec or not recipe or not recipe.valid() or heading.is_zero_approx():
		return false
	spec = recipe
	direction = heading.slide(Vector3.UP).normalized()
	ground_origin = origin
	center = locus
	_ending = false
	age = 0.0
	_time_of_tail = -1.0
	_luminous_contact = false
	_slow_rate = rig.animation_player.speed_scale
	rig.animation_player.speed_scale = recipe.cast_rate
	return true


func _beat(which: StringName) -> void:
	if not spec:
		return
	beat_observed.emit(which)
	if which == &"recovery_end":
		rig.animation_player.speed_scale = _slow_rate
	if _ending:
		return
	match which:
		&"windup_start":
			_start_floor()
			audio_cue.emit(&"draw", spec.family, ground_origin)
		&"omen_peak":
			if spec.tier == 3:
				_follow_omen = true
				lens.set_omen_active(true)
				_take_light(ground_origin + Vector3.UP * 1.7)
				_eclipse()
			if is_instance_valid(sigil):
				sigil.reserve(1.0)
			cast_omen.emit(spec)
		&"commit_release":
			if spec.tier == 2:
				_take_light(center + Vector3.UP * spec.light_height)
			cast_release.emit(spec)
		&"recovery_start":
			if is_instance_valid(sigil) and not _performance and spec.tier == 2:
				sigil.enter("F16-04", 0.70)


func _take_light(at: Vector3) -> void:
	_owns_light = true
	lights.spell_light.omni_attenuation = 1.23 if spec.operation == Spec.Operation.FRONT else home_attenuation
	lights.begin_takeover(at, spec.light_color, spec.light_energy, spec.light_radius, spec.moon_factor)


func _start_floor() -> void:
	sigil = SigilScene.instantiate()
	ground.add_child(sigil)
	sigil.observe("H08-01", Transform3D(Basis.IDENTITY, ground_origin + Vector3.UP * 0.021))
	sigil.set_presentation(spec.ground_color, spec.sigil_hdr, spec.motion_signature)
	sigil.enter("F16-01", 0.33)
	guides = MeshInstance3D.new()
	guides.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ground.add_child(guides)
	guides.global_position = ground_origin + Vector3.UP * .035
	if spec.operation == Spec.Operation.FIELD:
		# Project the field and its rim onto the same depth sample in one pass.
		var stamp := BoxMesh.new()
		guides.mesh = stamp
		var width := spec.width_m * 1.03
		guides.scale = Vector3(width, .18, width)
		guides.material_override = _material(preload("umbra_projection.gdshader"), {
			"tint": spec.ground_color, "sharp": spec.core_color, "umbra": spec.umbra_color,
			"hdr": spec.sigil_hdr, "size_m": guides.scale, "mist_ring": preload("textures/fluid_ring_8x8.png"),
		})
		guides.material_override.render_priority = 1
	elif spec.operation == Spec.Operation.FRONT:
		var disc := PlaneMesh.new()
		disc.size = Vector2.ONE * spec.width_m * .93
		guides.mesh = disc
		guides.material_override = _material(preload("ink_circle.gdshader"), {
			"tint": spec.ground_color, "sharp": spec.core_color, "hdr": spec.sigil_hdr,
			"mist_ring": preload("textures/fluid_ring_8x8.png"),
		})
		guides.material_override.render_priority = 1
	else:
		guides.mesh = _guide_mesh(spec.width_m * .38)
		guides.material_override = _material(GuideShader, {
			"tint": spec.ground_color, "hdr": spec.sigil_hdr, "motion": spec.motion_signature,
		})


func _guide_mesh(radius: float) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in [Vector2(1.0, 0.026), Vector2(0.89, 0.012), Vector2(0.64, 0.019), Vector2(0.49, 0.012)]:
		for i in 96:
			_guide_strip(surface, radius * row.x, row.y, i / 96.0, (i + 1) / 96.0)
	for side in 6:
		var u := float(side) / 6.0
		var a := Vector3(cos(TAU*u), 0.0, sin(TAU*u)) * radius * 0.89
		var b := Vector3(cos(TAU*(u+1.0/3.0)), 0.0, sin(TAU*(u+1.0/3.0))) * radius * 0.89
		_guide_quad(surface, a, b, (b-a).cross(Vector3.UP).normalized()*0.018, u, u+.14)
	return surface.commit()


func _guide_strip(surface: SurfaceTool, radius: float, thickness: float, u: float, v: float) -> void:
	var a := Vector3(cos(TAU*u), 0.0, sin(TAU*u)) * radius
	var b := Vector3(cos(TAU*v), 0.0, sin(TAU*v)) * radius
	_guide_quad(surface, a, b, (a+b).normalized()*thickness, u, v)


func _guide_quad(surface: SurfaceTool, a: Vector3, b: Vector3, width: Vector3, u: float, v: float) -> void:
	var points := [a-width, b-width, b+width, a+width]
	var uv := [Vector2(u,0), Vector2(v,0), Vector2(v,1), Vector2(u,1)]
	for index in [0,1,2,0,2,3]:
		surface.set_uv(uv[index])
		surface.add_vertex(points[index])


func _material(shader: Shader, parameters: Dictionary) -> ShaderMaterial:
	var result := ShaderMaterial.new()
	result.shader = shader
	for key in parameters:
		result.set_shader_parameter(key, parameters[key])
	return result


func project_mark(at: Vector3, width: float, kind: int, strength: float = 0.75, height := 0.18) -> MeshInstance3D:
	var mark := MeshInstance3D.new()
	mark.mesh = BoxMesh.new()
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var palette := [Color("#45372d"), Color("#292a2d"), Color("#a1cbd9"), Color("#56777d"), Color("#241a42")]
	var paint := _material(GroundShader, {"pigment": palette[kind], "mark_kind": kind, "strength": strength})
	paint.render_priority = -12
	mark.material_override = paint
	ground.add_child(mark)
	mark.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3(width, height, width)), at)
	paint.set_shader_parameter("world_to_decal", mark.global_transform.affine_inverse())
	return mark


func fluid(texture: Texture2D, at: Vector3, axis: Vector3, normal_hint: Vector3, size: Vector2,
		hue: Color, signature: int, density: float, hdr: float, life := -1.0,
		offset := 0.0) -> MeshInstance3D:
	var card := MeshInstance3D.new()
	var sheet := QuadMesh.new()
	sheet.size = size
	sheet.subdivide_width = 6
	card.mesh = sheet
	card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var paint := _material(FluidShader, {"density_atlas": texture, "family_color": hue,
		"motion_signature": signature, "density_gain": density, "hdr_gain": hdr})
	card.material_override = paint
	var x := axis.normalized()
	var z := x.cross(normal_hint).normalized()
	var y := z.cross(x)
	volume.add_child(card)
	card.global_transform = Transform3D(Basis(x, y, z), at)
	_flies.append({"node": card, "age": offset, "duration": life, "density": density,
		"reverse": signature == Spec.Motion.REVERSE})
	_sample_fluid(_flies.back(), 0.0)
	return card


func _sample_fluid(entry: Dictionary, delta: float) -> void:
	entry.age += delta
	var paint: ShaderMaterial = entry.node.material_override
	var life: float = entry.duration
	var f := fposmod(entry.age * 24.0, 52.0) + 10.0 if life < 0.0 else clampf(entry.age / life * 62.0 + 1.0, 1.0, 63.0)
	if _performance and life > 0.0:
		f = 7.0 + fposmod(entry.age * 20.0, 25.0)
	var phase := f / 63.0
	if entry.reverse:
		f = 63.0 - f
	paint.set_shader_parameter("frame_index", floorf(f))
	paint.set_shader_parameter("frame_blend", f - floorf(f))
	paint.set_shader_parameter("motion_phase", phase)
	if life > 0.0 and not _performance:
		paint.set_shader_parameter("density_gain", entry.density * (1.0 - smoothstep(life * 0.53, life, entry.age)))


func front_started(pose: Transform3D, arc_mix: float) -> void:
	carrier = spec.carrier.instantiate()
	shapes.add_child(carrier)
	carrier.global_transform = pose
	carrier.configure({"family_core": spec.core_color, "core_hdr": spec.core_hdr, "density": 1.05, "form": "wide_crescent", "wake_map": spec.main_atlas,
		"distortion": 0.005, "launch_voice": false}, spec.width_m * .5, arc_mix)
	carrier.skin.render_priority=2
	carrier.launch()
	for i in 12:
		var u:=(i+.5)/12.
		var lateral:=pose.basis.x
		var side:=u*2.-1.
		var sweep:=(-direction*(.90-.22*absf(side))+lateral*(side*.78+.15*sin(i*2.4))).normalized()
		var bank:=Vector3.UP.rotated(sweep, .72+.43*sin(i*2.34))
		var tongue:=fluid(spec.main_atlas,pose.origin,sweep,bank,
			Vector2(1.15+.39*cos(i*1.71), .85+.22*sin(i*1.83)),
			spec.fluid_color,Spec.Motion.DISPERSE,3.7,2.48,-1.,i*.161+.55)
		tongue.material_override.set_shader_parameter("ribbon_bend_m",.20*sin(i*1.43))
		tongue.material_override.set_shader_parameter("filament_taper",.72)
		ribbons.append(tongue)
	# A continuous wake shares the exact normalized segment addresses of the pressure front.
	var form:=preload("res://world_law/proxies/front_form.gd").new()
	form.half_width=spec.width_m*.5
	form.arc_mix=arc_mix
	var sheet:=SurfaceTool.new()
	sheet.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 65:
		var u:=i/64.
		var p:=form.arc_point(u)
		var spread:=(u*2.-1.)
		for k in 7:
			var v:=k/6.
			var extent:=.93+.27*sin(u*18.)+.30*sin(u*PI)
			var fold:=Vector3(spread*(.55+.14*sin(u*16.))*v, (.18*sin(v*TAU+u*17.)+.08)*v,extent*v)
			sheet.set_uv(Vector2(u,v))
			sheet.add_vertex(p+fold)
		if i==64: continue
		for k in 6:
			var j:=7*i+k
			for idx in [j,j+1,j+7,j+1,j+8,j+7]: sheet.add_index(idx)
	sweep_wash=MeshInstance3D.new()
	sweep_wash.mesh=sheet.commit()
	sweep_wash.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ink:=_material(preload("crescent_wash.gdshader"),{"gas_map":spec.main_atlas})
	ink.render_priority=1
	sweep_wash.material_override=ink
	carrier.bind_segment_material(ink)
	volume.add_child(sweep_wash)
	sweep_wash.global_transform=pose
	for sign_x:float in [-1.,1.]:
		_sparks(pose*form.arc_point(.5+sign_x*.31),pose.basis.x*sign_x,spec.core_color,true)



func front_sample(pose: Transform3D, sections: Array[Dictionary]) -> void:
	if not is_instance_valid(carrier): return
	carrier.global_transform=pose
	carrier.set_segment_states(sections)
	sweep_wash.global_transform=pose
	for speck in fragments.get_children():
		if speck.has_meta("front_offset"): speck.global_position=pose*Vector3(speck.get_meta("front_offset"))
	for i in mini(ribbons.size(),sections.size()):
		var state:=sections[i]
		ribbons[i].visible=state.alive
		var p:Vector3=state.position if state.position!=Vector3.ZERO else pose.origin
		ribbons[i].global_position=p+ribbons[i].global_basis.x*.29+Vector3.UP*(.08+.10*sin(i*2.4))



func guide_started(at: Vector3) -> void:
	for sign_flow in [spec.motion_signature, Spec.Motion.DIRECT]:
		fluid(spec.main_atlas, at + Vector3.UP * (0.12 if sign_flow == 0 else 0.33),
			direction, Vector3.FORWARD if absf(Vector3.FORWARD.dot(direction)) < 0.85 else Vector3.RIGHT,
			Vector2(4.4, 3.2), spec.fluid_color, sign_flow, 1.55, 1.10, 1.8)

	for i in stone_sources.size():
		var body:=stone_sources[i]
		project_mark(Vector3(body.position.x,ground_origin.y+.024,body.position.z),1.10,1,.95)
		var dust:=fluid(preload("textures/fluid_ribbon_8x8.png"),body.global_position,
			-direction,Vector3.UP.rotated(direction,.6+i*.34),Vector2(1.18,.77),
			Color("#b39169") if i%2==0 else Color("#89918d"), Spec.Motion.DIRECT,2.0,1.5,1.38,.06*i)
		stone_dust.append(dust)


func freeze_sample(fraction: float, bed: Vector3, footprint: Vector3) -> void:
	if not is_instance_valid(carrier):
		carrier = spec.carrier.instantiate()
		carrier.form = "FrozenPanel"
		carrier.surface = spec.material
		carrier.phase_fraction = 0.0
		shapes.add_child(carrier)
		carrier.global_position = bed
		carrier.install_waterline_sheet(footprint,footprint.y*.85)
		freezing_mist=fluid(spec.main_atlas,bed+Vector3.UP*(footprint.y+.105),Vector3.RIGHT,Vector3.FORWARD,
			Vector2(footprint.x*1.12,footprint.z*1.28),spec.fluid_color,Spec.Motion.HOLD,.40,.95,1.65)
		freezing_mist.material_override.render_priority=4
		for side in [-1.,1.]:
			var edge:=fluid(spec.main_atlas,bed+Vector3.UP*(footprint.y+.096),Vector3.FORWARD,Vector3.RIGHT,
				Vector2(footprint.z*1.2,footprint.x*.29),spec.fluid_color,Spec.Motion.DIRECT,.76,1.05,1.82,.47+.08*float(side))
			edge.set_meta("shore",float(side)*footprint.x*.5)
			edge.material_override.render_priority=4
			frost_edges.append(edge)
	carrier.set_phase_fraction(fraction)


func _eclipse() -> void:
	carrier = spec.carrier.instantiate()
	shapes.add_child(carrier)
	carrier.global_position = center
	carrier.scale = Vector3.ONE * 1.08
	carrier.set_pack("P03")
	carrier.set_eclipse_presentation(spec.umbra_color, spec.core_color, spec.core_hdr)
	carrier.begin(1, 0.57)
	_umbra_mark = guides
	var foot:=ground_origin+Vector3.UP*.065
	for i in 3:
		var veil:=preload("gather_veil.gd").new()
		volume.add_child(veil)
		veil.global_position=foot
		veil.build(center-foot,spec.width_m*(.40+.025*i),[.24,2.42,4.74][i],1. if i!=1 else -.78,
			Color("#463262") if i!=1 else Color("#37244c"),Color("#c4c4e1"),spec.main_atlas)
		veils.append(veil)
	# Fine entrained grit follows the fluid. Load-bearing rocks stay on their Jolt bodies.
	var flecks:=MultiMesh.new()
	flecks.transform_format=MultiMesh.TRANSFORM_3D
	flecks.mesh=PrismMesh.new()
	flecks.instance_count=14
	grains=MultiMeshInstance3D.new()
	grains.multimesh=flecks
	var mineral:=StandardMaterial3D.new()
	mineral.albedo_color=Color("#8c8b9c")
	mineral.roughness=.82
	mineral.emission_enabled=true
	mineral.emission=Color("#60627a")
	mineral.emission_energy_multiplier=.32
	grains.material_override=mineral
	fragments.add_child(grains)
	grains.global_position=foot



func committed_contact(at: Vector3, normal: Vector3, actor_hit: bool, mark := true) -> void:
	if not spec:
		return
	var hue := spec.fluid_color if not actor_hit else spec.core_color
	if spec.operation==Spec.Operation.FRONT and not actor_hit:
		hue=Color("#62acb4")
	if spec.operation in [Spec.Operation.FIELD,Spec.Operation.PHASE_CHANGE]:
		audio_cue.emit(&"impact",spec.family,at)
		_luminous_contact=true
		return
	var span := 2.25 if actor_hit else 2.64
	fluid(spec.impact_atlas, at + normal * .10, lens.camera.global_basis.x, Vector3.UP,
		Vector2(span, span*.83), hue, Spec.Motion.DISPERSE, 2.6, 1.85, 1.18)
	if mark:
		project_mark(Vector3(at.x, ground_origin.y + 0.04, at.z), 1.38, spec.mark_kind)
	if not _luminous_contact:
		audio_cue.emit(&"impact", spec.family, at)
		_luminous_contact = true
	_sparks(at, normal, hue)
	if actor_hit and spec.tier == 2:
		rig.hold_animation(0.05)
		_shake = 0.24
		if not _ending:
			_take_light(at + Vector3.UP * 0.35)


func _sparks(at: Vector3, normal: Vector3, color: Color, shaving:=false) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var sparks := GPUParticles3D.new()
	sparks.amount = 22 if shaving else 30
	sparks.lifetime = .66
	sparks.one_shot = not _performance
	sparks.explosiveness = .49 if shaving else .78
	sparks.visibility_aabb = AABB(Vector3.ONE * -3.0, Vector3.ONE * 6.0)
	var process := ParticleProcessMaterial.new()
	process.direction = (normal + Vector3.UP * 0.6).normalized()
	process.spread = 42. if shaving else 66.
	if shaving:
		process.emission_shape=ParticleProcessMaterial.EMISSION_SHAPE_BOX
		process.emission_box_extents=Vector3(.12,.08,.27)
	process.initial_velocity_min = 2.25
	process.initial_velocity_max = 6.8
	process.gravity = Vector3(0,-7.5,0)
	process.scale_min = 0.55
	process.scale_max = 1.45
	sparks.process_material = process
	var pass_mesh := BoxMesh.new()
	pass_mesh.size = Vector3(.012,.014,.07) if shaving else Vector3(.021,.022,.079)
	var burnt := StandardMaterial3D.new()
	burnt.albedo_color = color
	burnt.roughness = 0.84
	burnt.emission_enabled = true
	burnt.emission = color
	burnt.emission_energy_multiplier = 1.65
	pass_mesh.material = burnt
	sparks.draw_pass_1 = pass_mesh
	fragments.add_child(sparks)
	sparks.global_position = at
	if shaving:
		sparks.set_meta("front_offset",carrier.to_local(at))
	sparks.emitting = true
	if sparks.one_shot:
		sparks.finished.connect(sparks.queue_free)


func finish() -> void:
	if not spec or _ending:
		return
	_ending = true
	_time_of_tail = age
	audio_cue.emit(&"tail", spec.family, center)
	if is_instance_valid(sigil):
		sigil.enter("F16-04", 0.56)
	if is_instance_valid(carrier):
		if spec.operation == Spec.Operation.FRONT:
			carrier.finish("completed")
		elif spec.operation == Spec.Operation.FIELD:
			carrier.begin(5, 0.58)
	for item in _flies:
		if item.duration < 0.0:
			item.age = 0.0
			item.duration = 0.62
	if _follow_omen:
		lens.set_omen_active(false)
		_follow_omen = false
	if _owns_light:
		lights.end_takeover()
		lights.spell_light.omni_attenuation=home_attenuation
		_owns_light = false


func interrupt() -> void:
	if spec and not _ending:
		interrupted.emit()
		finish()
		rig.animation_player.speed_scale = _slow_rate


func advance(delta: float) -> void:
	if is_instance_valid(sweep_wash):
		sweep_wash.material_override.set_shader_parameter("clock",age)
		if _ending: sweep_wash.material_override.set_shader_parameter("tail",1.-smoothstep(.0,.39,age-_time_of_tail))
	for i in stone_dust.size():
		if is_instance_valid(stone_dust[i]) and is_instance_valid(stone_sources[i]):
			var body:=stone_sources[i]
			stone_dust[i].global_position=body.global_position-Vector3.UP*.12-body.linear_velocity.limit_length(6.)*.06
	if is_instance_valid(carrier) and carrier.has_method("advance_sheet"):
		carrier.advance_sheet(delta)
		if is_instance_valid(freezing_mist):
			freezing_mist.scale=Vector3.ONE*maxf(.08,carrier.sheet_fill)
		for film in frost_edges:
			if is_instance_valid(film):
				film.global_position.x=carrier.global_position.x+float(film.get_meta("shore"))*carrier.sheet_fill*.97
				film.scale=Vector3.ONE*maxf(.08,carrier.sheet_fill)
	for veil in veils:
		veil.material_override.set_shader_parameter("clock",age)
		veil.material_override.set_shader_parameter("opacity",1.-smoothstep(0.,.55,age-_time_of_tail) if _ending else 1.)
	if is_instance_valid(grains):
		for i in grains.multimesh.instance_count:
			var t:=fposmod(i*.618+age*(.24+.021*(i%3)),1.)
			var paper:MeshInstance3D=veils[i%veils.size()]
			var at:Vector3=paper.spine(t)
			at+=Vector3(.14*sin(i*2.7),.065*cos(i*.7),.10*sin(i*3.3))
			var size:=(.105+.061*(i%4))*sin(PI*t)*(1.-smoothstep(.0,.55,age-_time_of_tail) if _ending else 1.)
			var axes:=Basis.from_euler(Vector3(i*.69+age,i*.94+age*.65,i*.39))
			grains.multimesh.set_instance_transform(i,Transform3D(axes.scaled(Vector3(.79,1.53,.83)*maxf(.0001,size)),at))
	if spec:
		age += delta
	if is_instance_valid(sigil):
		sigil.advance(delta)
		guides.material_override.set_shader_parameter("reveal", sigil.written)
	if is_instance_valid(carrier) and spec and spec.operation == Spec.Operation.FIELD:
		carrier.advance(delta)
	var i := _flies.size() - 1
	while i >= 0:
		var entry := _flies[i]
		_sample_fluid(entry, delta)
		if not _performance and entry.duration > 0.0 and entry.age >= entry.duration:
			entry.node.queue_free()
			_flies.remove_at(i)
		i -= 1
	if _shake > 0.0:
		_shake = maxf(0.0, _shake-delta)
		lens.camera.v_offset = _previous_v_offset + sin(_shake*121.0) * _shake * .16
	if _ending and is_instance_valid(_umbra_mark):
		_umbra_mark.material_override.set_shader_parameter("strength",
			1.0 - smoothstep(0.0, .56, age - _time_of_tail))
	if spec and _ending and age - _time_of_tail > 0.73:
		if is_instance_valid(sigil):
			sigil.queue_free()
			guides.queue_free()
		if is_instance_valid(carrier) and spec.operation != Spec.Operation.PHASE_CHANGE:
			carrier.queue_free()
		_umbra_mark = null
		carrier = null
		ribbons.clear()
		if is_instance_valid(sweep_wash): sweep_wash.queue_free()
		sweep_wash=null
		for veil in veils: veil.queue_free()
		veils.clear()
		if is_instance_valid(grains): grains.queue_free()
		grains=null
		stone_dust.clear()
		frost_edges.clear()
		spec = null


func set_profile_layers(ground_lit: bool, spell_body: bool) -> void:
	ground.visible = ground_lit
	shapes.visible = spell_body
	volume.visible = spell_body
	fragments.visible = spell_body
	for particles in fragments.get_children():
		if not particles is GPUParticles3D: continue
		particles.emitting = spell_body
		particles.speed_scale = 1.0 if spell_body else 0.0
	if ground_lit and not _owns_light:
		_take_light(center + Vector3.UP * spec.light_height)
	elif not ground_lit and _owns_light:
		lights.end_takeover()
		lights.spell_light.omni_attenuation=home_attenuation
		_owns_light = false


func preview_live_profile(recipe: Spec, origin: Vector3, facing: Vector3, locus: Vector3,
		pool_bed: Vector3, pool_extent: Vector3) -> void:
	# Same mesh, shaders, particles and lighting at the worst simultaneous contact.
	_performance = true
	begin(recipe, origin, facing, locus)
	_start_floor()
	sigil.reserve(1.0)
	match spec.operation:
		Spec.Operation.FRONT:
			var pose := Transform3D(Basis.looking_at(facing, Vector3.UP), locus)
			front_started(pose, 0.73)
			var bins: Array[Dictionary] = []
			for i in 12:
				var s := (i - 5.5) / 5.5
				bins.append({"alive": i < 9, "disturbed": 0.0, "position": pose * Vector3(s*spec.width_m*.5, 0.0,
					-.72*(1.0-s*s)), "normal": Vector3.ZERO})
			front_sample(pose, bins)
		Spec.Operation.GUIDED_MOTION:
			guide_started(origin + direction * 0.80)
		Spec.Operation.PHASE_CHANGE:
			freeze_sample(.92, pool_bed, pool_extent)
		Spec.Operation.FIELD:
			lens.set_omen_active(true, 0.0)
			_eclipse()
	var impacts := 2 if spec.operation <= Spec.Operation.GUIDED_MOTION else 1
	for i in impacts:
		committed_contact(locus + Vector3(.16*i, 0.0, 0.57*i), Vector3.UP, false, spec.operation != Spec.Operation.FIELD)
	if spec.operation != Spec.Operation.FIELD:
		project_mark(Vector3(locus.x, 0.025, locus.z - .66), 1.28, 1, .80)
	advance(.36)


func _exit_tree() -> void:
	if _owns_light and is_instance_valid(lights) and is_instance_valid(lights.spell_light):
		lights.end_takeover()
		lights.spell_light.omni_attenuation = home_attenuation
