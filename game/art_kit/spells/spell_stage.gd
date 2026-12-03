extends Node3D
## Converts animation beats and committed receipts into eight presentation layers.
## Providers own mass, work, heat, collision and gameplay outcomes.

const Spec = preload("spell_presentation_spec.gd")
const Palette = preload("spell_palette.gd")
const Track = preload("spell_atom_track.gd")
const AtomAssets = preload("spell_atom_assets.gd")
const AtomTail = preload("spell_atom_tail.gd")
const ReadoutBus = preload("spell_readout_bus.gd")
const ReadoutPresenter = preload("spell_readout_presenter.gd")
const SpellAudio = preload("spell_audio_player.gd")
const SigilScene = preload("res://art_kit/families/F16_sigil/F16_sigil.tscn")
const FluidShader = preload("spell_fluid_volume.gdshader")
const GroundShader = preload("spell_ground_decal.gdshader")
const GuideShader = preload("sigil_guides.gdshader")

signal cast_omen(spec: Spec)
signal cast_release(spec: Spec)
signal audio_cue(stage: StringName, family: StringName, position: Vector3)
signal beat_observed(beat: StringName)
signal interrupted
signal authored_audio(cue: StringName, event: StringName, position: Vector3)
signal authored_pose(beat: StringName, gesture: StringName)
signal channel_ended(reason: StringName)
signal front_launched(pose: Transform3D, heading: Vector3)
signal actor_contact(position: Vector3)

@onready var ground: Node3D = $Ground
@onready var shapes: Node3D = $Shapes
@onready var volume: Node3D = $Volume
@onready var fragments: Node3D = $Fragments
var rig
var lights
var lens
var spec: Spec
var track: Track
var aim_ground := Vector3.ZERO
var carrier_nodes: Dictionary[String, Node3D]
var camera_managed := false
var gate_preview := false
var routes_front_voice := false
var camera_progress := 0.0
var ground_anchor := Vector3.ZERO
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
# Room-specific paint dimensions are applied before the mesh reaches Metal.
var wake_stretch := 1.0
var ribbon_scale := Vector2.ONE
var ribbon_offset := Vector3.ZERO
var ribbon_density := -1.0
var _loaded_scenes: Dictionary[String, PackedScene] = {}
var _ready_bodies: Dictionary[PackedScene, Node3D] = {}
var _guide_meshes := {}
var _wake_meshes := {}
var _ribbon_sheets := {}
var _fluid_cards: Array[MeshInstance3D] = []
var _impact_sparks: Array[GPUParticles3D] = []
var _edge_sparks: Array[GPUParticles3D] = []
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
var _recovery_seen := false
var _tail: Node3D
var _channels: Dictionary
var _windup_fx: Dictionary[Node, String]
var _previews: Dictionary[String, Node3D]
var _stream_sources: Dictionary
var _cracks: Dictionary[String, Node]
var _fractured: Dictionary
var atom_events: Dictionary
var readout_bus := ReadoutBus.new()
var _readout_presenter := ReadoutPresenter.new()
var _channel_open := false
var _channel_clocked := false
var _channel_committed := false
var _channel_beats: Dictionary
var _channel_end_reason := ""


func _ready() -> void:
	readout_bus.published.connect(_receive_readout)


func bind_clock(clock, shared_lights, shared_camera) -> void:
	rig = clock
	lights = shared_lights
	lens = shared_camera
	_previous_v_offset = lens.camera.v_offset
	home_attenuation = lights.spell_light.omni_attenuation
	for beat in rig.BEATS:
		rig.connect(beat, _beat.bind(beat))


func begin(recipe: Spec, origin: Vector3, heading: Vector3, locus: Vector3, aim := Vector3.INF) -> bool:
	if spec or not recipe or not recipe.valid() or not origin.is_finite() or not locus.is_finite() \
			or not heading.is_finite() or heading.slide(Vector3.UP).is_zero_approx():
		return false
	spec = recipe
	track = recipe.resolved_atoms()
	_readout_presenter.begin(self)
	readout_bus.clear()
	_channel_open = false
	_channel_clocked = false
	_channel_committed = false
	_channel_beats.clear()
	_channel_end_reason = ""
	if not gate_preview:
		track.camera_cue.erase("tilt_to_deg")
	if gate_preview and not track.preview_camera.is_empty():
		track.camera_cue.merge(track.preview_camera, true)
		track.ground_sigil.anchor = "caster"
		track.tether_veils["anchor"] = "caster"
		track.light_takeover.anchor = "caster"
		track.light_takeover.height_m = 1.7
	direction = heading.slide(Vector3.UP).normalized()
	ground_origin = origin
	center = locus
	aim_ground = aim if aim.is_finite() else Vector3(locus.x, 0.0, locus.z)
	ground_anchor = anchor_point(track.ground_sigil.get("anchor", "caster"))
	camera_progress = 0.0
	_ending = false
	_recovery_seen = false
	atom_events.clear()
	age = 0.0
	_time_of_tail = -1.0
	_luminous_contact = false
	if is_instance_valid(rig):
		_slow_rate = rig.animation_player.speed_scale
		rig.animation_player.speed_scale = recipe.cast_rate
	return true


func begin_channel(recipe: Spec, origin: Vector3, heading: Vector3, aim: Vector3, clocked := false) -> bool:
	if not recipe or not aim.is_finite(): return false
	# The bound provider can replace this authoring pose with its first AnchorPose.
	var locus := aim
	for atom in recipe.resolved_atoms().carrier_atoms:
		if atom.get("anchor") == "locus":
			locus += Vector3.UP * float(atom.get("hover_height_m", 0.0))
			break
	if not begin(recipe, origin, heading, locus, aim): return false
	_channel_open = true
	_channel_clocked = clocked
	if (not clocked or recipe.has_capability("compression_field")) \
			and track.readout_bindings.any(func(binding): return binding.renderer == "radiation"):
		track.light_takeover.clear()
	push_readout(&"anchor_pose", {"caster":origin, "aim_ground":aim, "locus":locus, "heading":heading})
	_beat(&"windup_start")
	if not clocked and recipe.sustain_mode != "charge_release": _commit_channel()
	return true


func push_readout(kind: StringName, payload: Dictionary) -> void:
	if spec and not _ending:
		readout_bus.publish(kind, payload)


func readout_presentation() -> Dictionary:
	return _readout_presenter.snapshot()


func channel_status() -> Dictionary:
	return {"open":_channel_open, "committed":_channel_committed, "seconds":age, "end_reason":_channel_end_reason}


func _receive_readout(kind: StringName, packet: Dictionary) -> void:
	if not spec or _ending: return
	if kind == &"anchor_pose":
		var caster = packet.caster
		ground_origin = caster.origin if caster is Transform3D else caster
		aim_ground = packet.aim_ground
		center = packet.locus
		var facing: Vector3 = packet.heading.slide(Vector3.UP).normalized()
		if not facing.is_zero_approx(): direction = facing
		ground_anchor = anchor_point(track.ground_sigil.get("anchor", "caster"))
		if is_instance_valid(sigil): sigil.global_position = ground_anchor + Vector3.UP * .021
		if is_instance_valid(guides): guides.global_position = ground_anchor + Vector3.UP * .034
		_readout_presenter.move_anchors()
	if _channel_open and (kind == &"stored_release" or (not _channel_committed and kind != &"anchor_pose")):
		return
	_readout_presenter.apply(kind, packet)


func _commit_channel() -> void:
	if _channel_committed: return
	_channel_committed = true
	_beat(&"omen_peak")
	_beat(&"commit_release")
	_apply_buffered_readouts()


func _apply_buffered_readouts() -> void:
	for kind in ReadoutBus.KINDS:
		if kind in [&"anchor_pose", &"stored_release"]: continue
		for packet in readout_bus.samples(kind): _readout_presenter.apply(kind, packet)


func end_channel(reason := "released") -> void:
	if not _channel_open or not spec or _ending: return
	var release_allowed := reason in ["released", "completed", "depleted"]
	if release_allowed and spec.sustain_mode != "instant" and age + .000001 < spec.min_commit_s:
		reason = "interrupted"
		release_allowed = false
	if release_allowed:
		if not _channel_clocked: _commit_channel()
		_play_stored_releases()
	_channel_end_reason = reason
	_channel_open = false
	# Interrupted loops have no recovery markers to retire the presentation.
	var has_animation: bool = is_instance_valid(rig) and rig.animation_player.is_playing()
	if not release_allowed or (not _channel_clocked and not has_animation):
		_recovery_seen = true
	finish(reason)
	channel_ended.emit(StringName(reason))


func _play_stored_releases() -> void:
	var settled := {}
	for bill in readout_bus.samples(&"stored_release"):
		settled[bill.get("step_id", "")] = true
		_readout_presenter.apply(&"stored_release", bill)
	for state in readout_bus.samples(&"compression_phase"):
		var source: String = state.get("step_id", "")
		if not state.has("stored_release") or settled.has(source): continue
		var offer: Dictionary = state.stored_release.duplicate()
		offer.mode = track.release_modes.get(String(state.phase), offer.mode)
		if not source.is_empty(): offer.step_id = source
		var bill := ReadoutBus.pack(&"stored_release", offer)
		if not bill.is_empty(): _readout_presenter.apply(&"stored_release", bill)


func anchor_point(anchor: String) -> Vector3:
	match anchor:
		"caster": return ground_origin
		"locus": return center
		"midpoint": return ground_origin.lerp(aim_ground, 0.5)
	return aim_ground


func atom_for(renderer: String, id := "") -> Dictionary:
	if track:
		for atom in track.carrier_atoms:
			if atom.renderer == renderer and (id.is_empty() or atom.id == id):
				return atom
	return {}


func emitter(role: String) -> Dictionary:
	for atom in track.fluid_volumes:
		if atom.get("role", "emitter") == role:
			return atom
	return {}


func _beat(which: StringName) -> void:
	if not spec:
		return
	var clock_commit := false
	if _channel_open and which in [&"windup_start", &"omen_peak", &"commit_release"]:
		if _channel_beats.has(which): return
		if which != &"windup_start" and not _channel_committed:
			if not _channel_clocked or not is_instance_valid(rig) or spec.sustain_mode != "charge_release" \
					or rig.animation_player.current_animation != &"channel_release":
				return
			clock_commit = which == &"commit_release"
			if clock_commit: _channel_committed = true
		_channel_beats[which] = true
	# A sustained effect has already submitted its commit while holding.
	if _ending and _channel_clocked and which in [&"windup_start", &"omen_peak", &"commit_release"]:
		return
	beat_observed.emit(which)
	if which == &"recovery_end":
		if track.audio.has(String(which)):
			authored_audio.emit(which, StringName(track.audio[String(which)]), aim_ground)
		_recovery_seen = true
		if is_instance_valid(rig): rig.animation_player.speed_scale = _slow_rate
		if _ending:
			_retire_cast()
	if _ending:
		return
	if track.pose.has(String(which)):
		authored_pose.emit(which, StringName(track.pose[String(which)]))
	if which != &"recovery_end" and track.audio.has(String(which)):
		authored_audio.emit(which, StringName(track.audio[String(which)]), anchor_point("aim_point"))
	_start_atoms(String(which))
	match which:
		&"windup_start":
			_start_floor()
			_audio(&"draw", ground_origin)
		&"omen_peak":
			if is_instance_valid(sigil):
				sigil.reserve(1.0)
			if not spec.is_readout_only():
				cast_omen.emit(spec)
		&"commit_release":
			if not spec.is_readout_only():
				cast_release.emit(spec)
			if clock_commit: _apply_buffered_readouts()
		&"recovery_start":
			if not _channel_open and is_instance_valid(sigil) and not _performance and track.ground_sigil.get("release_tail", true):
				sigil.enter("F16-04", 0.70)


func _audio(cue: StringName, at: Vector3) -> void:
	audio_cue.emit(cue, spec.family, at)
	if track.audio.has(String(cue)):
		authored_audio.emit(cue, StringName(track.audio[String(cue)]), at)


func _take_light(at: Vector3) -> void:
	var light := track.light_takeover
	if not is_instance_valid(lights) or light.is_empty() or light.energy <= 0.0:
		return
	_owns_light = true
	var attenuation: float = light.get("attenuation", 0.0)
	lights.spell_light.omni_attenuation = attenuation if attenuation > 0.0 else home_attenuation
	lights.begin_takeover(at, light.color, light.energy, light.radius_m, light.moon_factor)


func light_position() -> Vector3:
	var light := track.light_takeover
	return anchor_point(light.get("anchor", "aim_point")) + Vector3.UP * float(light.get("height_m", 0.0))


func _start_atoms(beat: String) -> void:
	var camera := track.camera_cue
	if gate_preview and is_instance_valid(lens) and camera.has("tilt_to_deg") and beat == camera.get("beat", "omen_peak"):
		_follow_omen = true
		if not camera_managed:
			lens.set_omen_active(true)
	if beat == track.light_takeover.get("beat", ""):
		_take_light(light_position())
	for atom in track.carrier_atoms:
		if _channel_open and not _channel_clocked and atom.get("clock_only", false): continue
		if atom.get("beat", "receipt") == beat:
			_mount_stationary(atom)
		if beat == "windup_start" and not gate_preview and atom.renderer == "crescent" and atom.get("windup_preview", false):
			var preview := _mount(atom)
			preview.global_transform = Transform3D(Basis.looking_at(direction), ground_origin + direction * .95 + Vector3.UP * .88)
			_paint_crescent(preview, atom, .55)
			_previews[atom.id] = preview
	for effect in _windup_fx.keys():
		if _windup_fx[effect] == beat:
			if is_instance_valid(effect): effect.queue_free()
			_windup_fx.erase(effect)
	for atom in track.windup_atoms:
		if gate_preview and atom.get("runtime_only",false): continue
		if atom.get("beat", "windup_start") == beat and atom.kind != "array" and atom.get("anchor") != "receivers":
			var effect := _spawn_atom(atom, volume, _atom_position(atom))
			if effect and atom.has("handoff"):
				_windup_fx[effect] = atom.handoff
	for atom in track.active_atoms + track.stream_atoms:
		if gate_preview and atom.get("runtime_only",false): continue
		if _channel_open and not _channel_clocked and atom.get("clock_only", false): continue
		if atom.get("beat", "commit_release") == beat and atom.get("kind") not in ["path_pulse", "dust_ring"]:
			var effect := _spawn_atom(atom, volume, _atom_position(atom))
			if effect:
				_channels[_channel_key(atom.kind, atom.get("source", "main"))] = effect
				if effect.has_method("field_reading"):
					effect.field_reading(effect.global_position, atom.get("radius_m",2.0), ground_origin.y, 1.0)
	for atom in track.fluid_volumes:
		if atom.get("role", "emitter") == "emitter" and atom.get("beat", "commit_release") == beat:
			_emit_volume(atom, anchor_point(atom.get("anchor", "aim_point")))
	if track.particles.get("enabled", false) and track.particles.get("beat", "") == beat:
		_sparks(anchor_point(track.particles.get("anchor", "aim_point")), Vector3.UP, track.particles.color)


func _emit_volume(atom: Dictionary, at: Vector3) -> MeshInstance3D:
	return fluid(atom.atlas, at + Vector3.UP * float(atom.get("height_m", 0.14)), direction, Vector3.UP,
		atom.get("size_m", Vector2(2.7, 1.8)), atom.hue, atom.motion_signature,
		atom.get("density", 1.5), atom.get("hdr", 1.0), atom.get("life_s", 1.25))


func _packed_carrier(atom: Dictionary) -> PackedScene:
	var packed: PackedScene = atom.get("scene")
	var path: String = atom.get("scene_path", "")
	if packed or path.is_empty():
		return packed
	if not _loaded_scenes.has(path) and ResourceLoader.exists(path, "PackedScene"):
		_loaded_scenes[path] = load(path) as PackedScene
	return _loaded_scenes.get(path)


func _reserve_body(packed: PackedScene, parent: Node3D) -> void:
	if not packed or _ready_bodies.has(packed): return
	var body := packed.instantiate() as Node3D
	body.hide()
	body.process_mode = Node.PROCESS_MODE_DISABLED
	parent.add_child(body)
	_ready_bodies[packed] = body


func _take_body(packed: PackedScene, parent: Node3D) -> Node3D:
	var body: Node3D = _ready_bodies.get(packed) if packed else null
	if is_instance_valid(body):
		_ready_bodies.erase(packed)
		body.process_mode = Node.PROCESS_MODE_INHERIT
		body.show()
		return body
	body = packed.instantiate() if packed else Node3D.new()
	parent.add_child(body)
	return body


func prepare_presentation(recipes: Array) -> void:
	# Allocate at room load. No beats, receipts, sound, or light takeover here.
	if DisplayServer.get_name() == "headless": return
	_reserve_body(SigilScene, ground)
	for recipe: Spec in recipes:
		var descriptors := recipe.resolved_atoms()
		if descriptors.ground_sigil.get("kind") == "guide_geo":
			_guide_mesh(descriptors.ground_sigil.width_m * .38)
		for atom in descriptors.carrier_atoms:
			if atom.get("clock_only", false) and not gate_preview: continue
			_reserve_body(_packed_carrier(atom), shapes)
			if atom.renderer == "crescent":
				var form := preload("res://world_law/proxies/front_form.gd").new()
				form.half_width = atom.width_m * .5
				form.arc_mix = inverse_lerp(45.0, 160.0, atom.get("visual_span_deg", 126.0))
				_wake_mesh(form)
		for emitter_info in descriptors.fluid_volumes:
			if emitter_info.get("role") == "front_ribbons":
				var count := int(emitter_info.get("count", 12))
				if count <= 0: continue
				for index in count:
					_ribbon_sheet(index)
				while _fluid_cards.size() < count + 2:
					var card := _new_fluid_card()
					card.mesh = _ribbon_sheet(_fluid_cards.size() % count)
					volume.add_child(card)
					card.hide()
					_fluid_cards.append(card)
		if descriptors.particles.get("enabled", false) and _impact_sparks.is_empty():
			for i in 2:
				_impact_sparks.append(_new_sparks(false))
				_edge_sparks.append(_new_sparks(true))
		for atom in descriptors.receipt_atoms:
			var path: String = atom.get("path", AtomAssets.SCENES.get(atom.kind, ""))
			if not path.is_empty() and not _loaded_scenes.has(path) and ResourceLoader.exists(path):
				_loaded_scenes[path] = AtomAssets.resolve(path)


func prepare_readout_atoms(assets: Dictionary) -> void:
	for kind in assets:
		var path: String = AtomAssets.SCENES[kind]
		var packed := AtomAssets.resolve(path)
		if not packed: continue
		_loaded_scenes[path] = packed
		if assets[kind]: _reserve_body(packed, shapes)


func _mount(atom: Dictionary) -> Node3D:
	if carrier_nodes.has(atom.id) and is_instance_valid(carrier_nodes[atom.id]):
		return carrier_nodes[atom.id]
	var body := _take_body(_packed_carrier(atom), shapes)
	carrier_nodes[atom.id] = body
	if not is_instance_valid(carrier):
		carrier = body
	return body


func _mount_stationary(atom: Dictionary) -> void:
	var body := _mount(atom)
	body.global_position = anchor_point(atom.anchor)
	if atom.anchor != "locus":
		body.global_position += Vector3.UP * float(atom.hover_height_m)
	body.scale = Vector3.ONE * float(atom.scale_m)
	match atom.renderer:
		"core":
			if body.has_method("set_pack"):
				body.set_pack("P03" if gate_preview else atom.get("pack", "P03+P04/Corona"))
				body.set_eclipse_presentation(atom.umbra_color, atom.core_color, atom.core_hdr)
				body.begin(1, 0.57)
			_start_tethers(body.global_position)
		"veil":
			body.configure("P19", atom.get("form", "ArcVeil"))
			body.silk_material.set_shader_parameter("silk_dye", atom.primary_color)
			body.silk_material.set_shader_parameter("selvage", atom.core_color)
			body.silk_material.set_shader_parameter("edge_gain", atom.core_hdr * 0.55)
			body.look_at(body.global_position + direction)
			body.enter("F08-01", 0.45, null, true)
		"branch":
			body.appearance(atom.get("pack", "P18"), atom.get("form", "filament"))
			body.hide()
		"anchor":
			body.field_reading(body.global_position, atom.width_m * .5, ground_origin.y, 1.0)
		"thermal_core":
			if body.has_method("set_pack"):
				body.set_pack("P12")
				body.begin(1, .5)


func _channel_key(kind: String, source: String) -> String:
	return "%s:%s" % [kind, source]


func _atom_position(atom: Dictionary) -> Vector3:
	return anchor_point(atom.get("anchor", "aim_point")) + Vector3.UP * float(atom.get("hover_height_m", 0.0))


func _spawn_atom(atom: Dictionary, parent: Node, at: Vector3, normal := Vector3.UP) -> Node:
	var path: String = atom.get("path", AtomAssets.SCENES.get(atom.kind, ""))
	var packed: PackedScene = _loaded_scenes.get(path)
	var result: Node
	if packed and parent == shapes and _ready_bodies.has(packed) and not atom.has("properties") and not atom.has("life_s") and not atom.has("scale_m"):
		var body := _take_body(packed, shapes)
		body.global_position = at
		result = body
	else:
		result = AtomAssets.spawn(parent, atom, at, normal, packed)
	if result:
		var kind: String = atom.kind
		atom_events[kind] = int(atom_events.get(kind, 0)) + 1
	return result


func emit_receipt_atoms(atoms: Array[Dictionary], at: Vector3, normal := Vector3.UP) -> void:
	for atom in atoms:
		var point := at + normal * float(atom.get("offset_m", 0.0))
		_spawn_atom(atom, _residuals(), point, normal)


func _residuals() -> Node3D:
	if not is_instance_valid(_tail):
		_tail = AtomTail.new()
		_tail.name = "SpellResidue"
		add_child(_tail)
	return _tail


func _start_floor() -> void:
	var atom := track.ground_sigil
	if atom.is_empty():
		return
	sigil = _take_body(SigilScene, ground)
	sigil.observe("H08-01", Transform3D(Basis.IDENTITY, ground_anchor + Vector3.UP * 0.021))
	sigil.set_presentation(atom.color, atom.hdr, atom.motion_signature)
	sigil.enter("F16-01", 0.33)
	guides = MeshInstance3D.new()
	guides.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ground.add_child(guides)
	guides.global_position = ground_anchor + Vector3.UP * .035
	match atom.kind:
		"umbra_disc":
			guides.mesh = BoxMesh.new()
			var width: float = atom.width_m * 1.03
			guides.scale = Vector3(width, .18, width)
			guides.material_override = _material(preload("umbra_projection.gdshader"), {
				"tint": atom.color, "sharp": atom.core_color, "umbra": atom.get("umbra_color", atom.secondary),
				"hdr": atom.hdr, "size_m": guides.scale, "mist_ring": preload("textures/fluid_ring_8x8.png"),
			})
			guides.material_override.render_priority = 1
			_umbra_mark = guides
		"ring_ink":
			var disc := PlaneMesh.new()
			disc.size = Vector2.ONE * float(atom.width_m) * .93
			guides.mesh = disc
			guides.material_override = _material(preload("ink_circle.gdshader"), {
				"tint": atom.color, "sharp": atom.core_color, "hdr": atom.hdr,
				"mist_ring": preload("textures/fluid_ring_8x8.png"),
			})
			guides.material_override.render_priority = 1
		_:
			guides.mesh = _guide_mesh(atom.width_m * .38)
			guides.material_override = _material(GuideShader, {
				"tint": atom.color, "hdr": atom.hdr, "motion": atom.motion_signature,
			})


func _guide_mesh(radius: float) -> ArrayMesh:
	if _guide_meshes.has(radius): return _guide_meshes[radius]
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
	var result := surface.commit()
	if _guide_meshes.size() < 16: _guide_meshes[radius] = result
	return result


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


func project_mark(at: Vector3, width: float, kind: int, strength: float = 0.75, height := 0.18, color_override: Variant = null) -> MeshInstance3D:
	var mark := MeshInstance3D.new()
	mark.mesh = BoxMesh.new()
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pigment: Color = color_override if color_override is Color else Palette.mark(kind)
	var paint := _material(GroundShader, {"pigment": pigment, "mark_kind": kind, "strength": strength})
	paint.render_priority = -12
	mark.material_override = paint
	ground.add_child(mark)
	mark.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3(width, height, width)), at)
	paint.set_shader_parameter("world_to_decal", mark.global_transform.affine_inverse())
	return mark


func _new_fluid_card() -> MeshInstance3D:
	var card := MeshInstance3D.new()
	card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	card.material_override = _material(FluidShader, {})
	return card


func _ribbon_sheet(index: int) -> QuadMesh:
	var size := Vector2(1.15 + .39 * cos(index * 1.71), .85 + .22 * sin(index * 1.83)) * ribbon_scale
	var key := Vector4(size.x, size.y, ribbon_offset.x, ribbon_offset.y)
	if not _ribbon_sheets.has(key):
		var sheet := QuadMesh.new()
		sheet.size = size
		sheet.center_offset = ribbon_offset
		sheet.subdivide_width = 6
		_ribbon_sheets[key] = sheet
	return _ribbon_sheets[key]


func fluid(texture: Texture2D, at: Vector3, axis: Vector3, normal_hint: Vector3, size: Vector2,
		hue: Color, signature: int, density: float, hdr: float, life := -1.0,
		offset := 0.0, prepared_sheet: QuadMesh = null) -> MeshInstance3D:
	var card: MeshInstance3D
	if _fluid_cards.is_empty():
		card = _new_fluid_card()
		volume.add_child(card)
	else:
		card = _fluid_cards.pop_back()
	var sheet := prepared_sheet
	if not sheet:
		sheet = QuadMesh.new()
		sheet.size = size
		sheet.subdivide_width = 6
	card.mesh = sheet
	var paint := card.material_override as ShaderMaterial
	paint.set_shader_parameter("density_atlas", texture)
	paint.set_shader_parameter("family_color", hue)
	paint.set_shader_parameter("motion_signature", signature)
	paint.set_shader_parameter("density_gain", density)
	paint.set_shader_parameter("hdr_gain", hdr)
	paint.set_shader_parameter("ribbon_bend_m", 0.0)
	paint.set_shader_parameter("filament_taper", 0.0)
	card.show()
	var x := axis.normalized()
	var z := x.cross(normal_hint).normalized()
	var y := z.cross(x)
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


func front_started(pose: Transform3D, arc_mix: float, id := "") -> void:
	var atom := atom_for("crescent", id)
	if atom.is_empty():
		atom = atom_for("wave", id)
	if atom.is_empty():
		return
	var front := _mount(atom)
	front.global_transform = pose
	if atom.renderer == "wave":
		_paint_wave(front, atom)
		front.realized(float(atom.width_m) * 0.45, 0.94, 0.55)
		_attach_front_dust(front, atom.id, atom.width_m * .45)
		front_launched.emit(pose, direction)
		return
	if _previews.erase(atom.id):
		front.blade.set_blend_shape_value(front.shape_indices.arc_open, arc_mix)
	else:
		_paint_crescent(front, atom, arc_mix)
	front.skin.render_priority=2
	front.launch()
	front_launched.emit(pose, direction)
	var wake := emitter("front_ribbons")
	if wake.is_empty():
		return
	var count: int = wake.get("count", 12)
	for i in count:
		var u:=(i+.5)/count
		var lateral:=pose.basis.x
		var side:=u*2.-1.
		var sweep:=(-direction*(.90-.22*absf(side))+lateral*(side*.78+.15*sin(i*2.4))).normalized()
		var bank:=Vector3.UP.rotated(sweep, .72+.43*sin(i*2.34))
		var tongue:=fluid(wake.atlas,pose.origin,sweep,bank,
			Vector2(1.15+.39*cos(i*1.71), .85+.22*sin(i*1.83)),
			wake.hue,wake.motion_signature,wake.density,wake.hdr,-1.,i*.161+.55,_ribbon_sheet(i))
		if ribbon_density >= 0.0: tongue.material_override.set_shader_parameter("density_gain", ribbon_density)
		tongue.material_override.set_shader_parameter("ribbon_bend_m",.20*sin(i*1.43))
		tongue.material_override.set_shader_parameter("filament_taper",.72)
		ribbons.append(tongue)
	# A continuous wake shares the exact normalized segment addresses of the pressure front.
	var form:=preload("res://world_law/proxies/front_form.gd").new()
	form.half_width=atom.width_m*.5
	form.arc_mix=arc_mix
	sweep_wash=MeshInstance3D.new()
	sweep_wash.mesh=_wake_mesh(form)
	sweep_wash.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ink:=_material(preload("crescent_wash.gdshader"),{"gas_map":atom.atlas, "dye":wake.hue, "rim_dye":atom.core_color})
	ink.render_priority=1
	sweep_wash.material_override=ink
	front.bind_segment_material(ink)
	volume.add_child(sweep_wash)
	sweep_wash.global_transform=pose
	for sign_x:float in [-1.,1.]:
		_sparks(pose*form.arc_point(.5+sign_x*.31),pose.basis.x*sign_x,atom.core_color,true)



func _wake_mesh(form) -> ArrayMesh:
	var key := Vector3(form.half_width, form.arc_mix, wake_stretch)
	if _wake_meshes.has(key): return _wake_meshes[key]
	var sheet:=SurfaceTool.new()
	sheet.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 65:
		var u:=i/64.
		var p: Vector3 = form.arc_point(u)
		var spread:=(u*2.-1.)
		for k in 7:
			var v:=k/6.
			var extent:=.93+.27*sin(u*18.)+.30*sin(u*PI)
			var fold:=Vector3(spread*(.55+.14*sin(u*16.))*v, (.18*sin(v*TAU+u*17.)+.08)*v,extent*v)
			sheet.set_uv(Vector2(u,v))
			sheet.add_vertex(p+fold*wake_stretch)
		if i==64: continue
		for k in 6:
			var j:=7*i+k
			for idx in [j,j+1,j+7,j+1,j+8,j+7]: sheet.add_index(idx)
	var mesh := sheet.commit()
	# A continuously edited authoring recipe may request arbitrary front spans.
	if _wake_meshes.size() < 16: _wake_meshes[key] = mesh
	return mesh


func _paint_crescent(front: Node3D, atom: Dictionary, arc_mix: float) -> void:
	front.configure({"family_core":atom.core_color, "core_hdr":atom.core_hdr, "density":1.05,
		"form":"wide_crescent", "wake_map":atom.atlas, "distortion":.005, "launch_voice":not routes_front_voice},
		atom.width_m * .5, arc_mix)


func _attach_front_dust(front: Node3D, id: String, radius: float) -> void:
	for descriptor in track.stream_atoms:
		if descriptor.kind != "dust_ring" or descriptor.get("source", id) != id:
			continue
		var dust := _spawn_atom(descriptor, front, front.global_position)
		if not dust: continue
		for material in dust.segment_materials():
			front.bind_segment_material(material)
		dust.realized(radius, 1.0)
		_channels[_channel_key("dust_ring",id)] = dust


func _paint_wave(wave: Node3D, atom: Dictionary) -> void:
	wave.configure("P01")
	wave.skin.set_shader_parameter("family_core", atom.core_color)
	wave.skin.set_shader_parameter("core_hdr", atom.core_hdr)


func front_sample(pose: Transform3D, sections: Array[Dictionary], id := "") -> void:
	var atom := atom_for("crescent", id)
	if atom.is_empty():
		atom = atom_for("wave", id)
	var front: Node3D = carrier_nodes.get(atom.get("id", "main"))
	if not is_instance_valid(front): return
	front.global_transform=pose
	front.set_segment_states(sections)
	if not is_instance_valid(sweep_wash) or front != carrier: return
	sweep_wash.global_transform=pose
	for speck in fragments.get_children():
		if speck.has_meta("front_offset"): speck.global_position=pose*Vector3(speck.get_meta("front_offset"))
	for i in mini(ribbons.size(),sections.size()):
		var state:=sections[i]
		ribbons[i].visible=state.alive
		var p:Vector3=state.position if state.position!=Vector3.ZERO else pose.origin
		ribbons[i].global_position=p+ribbons[i].global_basis.x*.29+Vector3.UP*(.08+.10*sin(i*2.4))



func guide_started(at: Vector3, id := "main") -> void:
	for atom in track.windup_atoms:
		if atom.kind == "dust_ring" and atom.get("anchor") == "receivers" and atom.get("source",id) == id:
			for rock in stone_sources:
				_spawn_atom(atom, _residuals(), Vector3(rock.global_position.x, ground_origin.y + .02, rock.global_position.z))
	var cloud := emitter("guide_cloud")
	if not cloud.is_empty() and not stone_sources.is_empty():
		for motion in [cloud.motion_signature, Spec.Motion.DIRECT]:
			fluid(cloud.atlas, at + Vector3.UP * (0.12 if motion == cloud.motion_signature else 0.33),
				direction, Vector3.UP, cloud.get("size_m", Vector2(4.4, 3.2)),
				cloud.hue, motion, cloud.density, cloud.hdr, cloud.life_s)
	var wake := emitter("receiver_wake")
	if wake.is_empty():
		return
	for i in stone_sources.size():
		var body := stone_sources[i]
		_mark(Vector3(body.global_position.x, .024, body.global_position.z), 1.10, .95)
		var dust := fluid(wake.atlas, body.global_position, -direction, Vector3.UP.rotated(direction,.6+i*.34),
			wake.get("size_m", Vector2(1.18,.77)), wake.hue, wake.motion_signature, wake.density, wake.hdr, wake.life_s, .06*i)
		stone_dust.append(dust)


func freeze_sample(fraction: float, bed: Vector3, footprint: Vector3, existing: Node3D = null, id := "") -> Node3D:
	var atom := atom_for("floe", id)
	if atom.is_empty():
		return null
	var sheet: Node3D = existing if is_instance_valid(existing) else carrier_nodes.get(atom.id)
	if not is_instance_valid(sheet):
		sheet = atom.scene.instantiate()
		sheet.form = "FrozenPanel"
		sheet.surface = atom.surface
		sheet.phase_fraction = 0.0
		shapes.add_child(sheet)
		sheet.global_position = bed
		sheet.install_waterline_sheet(footprint,footprint.y*.85)
		_add_frost_edges(bed, footprint)
		emit_receipt_atoms(track.effects_for("phase_freeze",id), bed + Vector3.UP * footprint.y)
		if track.decal_mark.has("wet_kind"):
			project_mark(bed + Vector3.UP * (footprint.y + .04), track.decal_mark.width_m,
				track.decal_mark.wet_kind, track.decal_mark.strength)
	carrier_nodes[atom.id] = sheet
	if not is_instance_valid(carrier):
		carrier = sheet
	sheet.set_phase_fraction(fraction)
	_sample_phase_front(atom.id, fraction, bed, footprint)
	return sheet


func _sample_phase_front(source: String, fraction: float, bed: Vector3, footprint: Vector3) -> void:
	for atom in track.carrier_atoms:
		if atom.renderer != "wave" or atom.get("receipt_source", "") != source:
			continue
		var wave: Node3D = carrier_nodes.get(atom.id)
		if not is_instance_valid(wave):
			wave = _mount(atom)
			_paint_wave(wave, atom)
			_attach_front_dust(wave, atom.id, footprint.x * .42)
		var edge := clampf(aim_ground.z - bed.z, -footprint.z * .38, footprint.z * .38)
		wave.global_position = bed + Vector3(0.0, footprint.y + .035, lerpf(edge, -edge, fraction))
		wave.realized(lerpf(.2, footprint.x * .42, fraction), .94, .23)
		if fraction >= .999:
			wave.finish("completed")


func _add_frost_edges(bed: Vector3, footprint: Vector3) -> void:
	var mist := emitter("phase_mist")
	if mist.is_empty():
		return
	freezing_mist = fluid(mist.atlas, bed+Vector3.UP*(footprint.y+.105), Vector3.RIGHT, Vector3.FORWARD,
		Vector2(footprint.x*1.12,footprint.z*1.28), mist.hue, mist.motion_signature, mist.density,mist.hdr,mist.life_s)
	freezing_mist.material_override.render_priority = 4
	for side in [-1., 1.]:
		var edge := fluid(mist.atlas, bed+Vector3.UP*(footprint.y+.096), Vector3.FORWARD, Vector3.RIGHT,
			Vector2(footprint.z*1.2,footprint.x*.29), mist.hue, Spec.Motion.DIRECT, .76, 1.05, 1.82, .47+.08*float(side))
		edge.set_meta("shore",float(side)*footprint.x*.5)
		edge.material_override.render_priority = 4
		frost_edges.append(edge)


func dry_phase(at: Vector3, id := "main") -> void:
	var mist := emitter("phase_mist")
	if not mist.is_empty():
		var dry := mist.duplicate()
		dry.size_m = dry.get("size_m", Vector2(2.30, 1.65))
		_emit_volume(dry, at).set_meta("dry_phase", true)
	var mark := track.decal_mark
	if mark.has("dry_kind"):
		project_mark(at + Vector3.UP * .035, mark.width_m, mark.dry_kind, mark.strength)
	else:
		_mark(at + Vector3.UP * .035)
	emit_receipt_atoms(track.effects_for("phase_dry",id), at)
	committed_contact(at, Vector3.UP, false, false)


func _start_tethers(locus: Vector3) -> void:
	var tether := track.tether_veils
	if not tether.get("enabled", false):
		return
	var foot := anchor_point(tether.get("anchor", "aim_point")) + Vector3.UP * .065
	var count := clampi(tether.get("count", 0), 0, 12)
	for i in count:
		var veil := preload("gather_veil.gd").new()
		volume.add_child(veil)
		veil.global_position = foot
		var dye: Color = tether.dye_color
		veil.build(locus-foot, tether.radius_m*(1.0+.0625*i), TAU*i/maxi(1,count)+.24,
			1.0 if i%2==0 else -.78, dye if i%2==0 else dye.darkened(.24), tether.trim_color, tether.atlas)
		veils.append(veil)
	var fleck_count := clampi(tether.get("fleck_count", 0), 0, 128)
	if count == 0 or fleck_count == 0:
		return
	var flecks := MultiMesh.new()
	flecks.transform_format = MultiMesh.TRANSFORM_3D
	flecks.mesh = PrismMesh.new()
	flecks.instance_count = fleck_count
	grains = MultiMeshInstance3D.new()
	grains.multimesh = flecks
	var mineral := StandardMaterial3D.new()
	mineral.albedo_color = tether.fleck_color
	mineral.roughness = .82
	mineral.emission_enabled = true
	mineral.emission = tether.fleck_color
	mineral.emission_energy_multiplier = .18
	grains.material_override = mineral
	fragments.add_child(grains)
	grains.global_position = foot


func _mark(at: Vector3, width := -1.0, strength := -1.0) -> void:
	var mark := track.decal_mark
	if mark.get("enabled", false):
		project_mark(at, width if width > 0.0 else mark.width_m, mark.kind,
			strength if strength > 0.0 else mark.strength, .18, mark.get("color_override"))


func committed_contact(at: Vector3, normal: Vector3, actor_hit: bool, mark := true, event := "", id := "main") -> void:
	if not spec:
		return
	if actor_hit:
		actor_contact.emit(at)
	var burst := emitter("impact")
	if not burst.is_empty():
		var hue: Color = track.particles.get("color", burst.hue) if actor_hit else burst.hue
		var span := 2.25 if actor_hit else 2.64
		fluid(burst.atlas, at+normal*.10, lens.camera.global_basis.x, Vector3.UP,
			burst.get("size_m", Vector2(span, span*.83)), hue, burst.motion_signature, burst.density, burst.hdr, burst.life_s)
	if mark:
		_mark(Vector3(at.x, ground_origin.y + .04, at.z))
	if not event.is_empty():
		emit_receipt_atoms(track.effects_for(event, id), at, normal)
	if not _luminous_contact or (burst.is_empty() and not track.particles.get("enabled", false)):
		_audio(&"impact", at)
		_luminous_contact = true
	if track.particles.get("enabled", false):
		_sparks(at, normal, track.particles.color)
	var shake: float = track.camera_cue.get("local_impact_shake", 0.0)
	if actor_hit and shake > 0.0:
		rig.hold_animation(.05)
		_shake = shake
		if not _ending:
			_take_light(at + Vector3.UP * .35)


func _new_sparks(shaving: bool) -> GPUParticles3D:
	var sparks := GPUParticles3D.new()
	sparks.amount = 22 if shaving else 30
	sparks.lifetime = .66
	sparks.emitting = false
	sparks.one_shot = true
	sparks.explosiveness = .49 if shaving else .78
	sparks.visibility_aabb = AABB(Vector3.ONE * -3.0, Vector3.ONE * 6.0)
	var process := ParticleProcessMaterial.new()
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
	burnt.roughness = 0.84
	burnt.emission_enabled = true
	burnt.emission_energy_multiplier = 1.65
	pass_mesh.material = burnt
	sparks.draw_pass_1 = pass_mesh
	sparks.hide()
	fragments.add_child(sparks)
	sparks.finished.connect(_park_sparks.bind(sparks, shaving))
	return sparks


func _park_sparks(sparks: GPUParticles3D, shaving: bool) -> void:
	var pool := _edge_sparks if shaving else _impact_sparks
	sparks.hide()
	if sparks.has_meta("front_offset"): sparks.remove_meta("front_offset")
	if pool.size() < 4:
		pool.append(sparks)
	else:
		sparks.queue_free()


func _sparks(at: Vector3, normal: Vector3, color: Color, shaving := false) -> void:
	if DisplayServer.get_name() == "headless": return
	var pool := _edge_sparks if shaving else _impact_sparks
	var sparks: GPUParticles3D = _new_sparks(shaving) if pool.is_empty() else pool.pop_back()
	var paint := sparks.draw_pass_1.material as StandardMaterial3D
	paint.albedo_color = color
	paint.emission = color
	sparks.process_material.direction = (normal + Vector3.UP * .6).normalized()
	sparks.global_position = at
	sparks.one_shot = not _performance
	if shaving: sparks.set_meta("front_offset", carrier.to_local(at))
	sparks.show()
	sparks.restart()


func accretion_sample(ratio: float, lens_gain: float, captured_bodies: Array[RigidBody3D], id := "main") -> void:
	var core: Node3D = carrier_nodes.get(id)
	if is_instance_valid(core) and core.has_method("set_accretion_state"):
		core.call("set_accretion_state", ratio, lens_gain)
	var stream: Node = _channels.get(_channel_key("infall_stream",id))
	if not is_instance_valid(stream) or not stream.has_method("attach_sources"):
		return
	var added: Array[RigidBody3D] = []
	for body in captured_bodies:
		if is_instance_valid(body) and not _stream_sources.has(body.get_instance_id()) and body.get_child_count() > 0 \
				and body.get_child(0) is MeshInstance3D and body.get_child(0).mesh \
				and not body.get_child(0).mesh.get_faces().is_empty():
			_stream_sources[body.get_instance_id()] = true
			added.append(body)
	if not added.is_empty(): stream.call("attach_sources", added)


func support_sample(active: bool, load_ratio: float, contact_point: Vector3, normal: Vector3, step_id: String) -> void:
	var veil: Node3D = carrier_nodes.get(step_id)
	if not is_instance_valid(veil) and active and spec and spec.is_readout_only():
		var atom := atom_for("veil", step_id)
		if not atom.is_empty():
			_mount_stationary(atom)
			veil = carrier_nodes.get(atom.id)
	if not is_instance_valid(veil) or not veil.has_method("set_support_state"):
		return
	veil.set_support_state(active, load_ratio)
	var crack: Node = _cracks.get(step_id)
	if load_ratio > .05:
		if not is_instance_valid(crack) and is_instance_valid(veil.cloth):
			for atom in track.effects_for("support_load",step_id):
				crack = _spawn_atom(atom, veil.cloth, contact_point, normal)
				if crack: _cracks[step_id] = crack
		if is_instance_valid(crack):
			crack.apply_receipt({"load_ratio":load_ratio,"contact_point":contact_point,"normal":normal}, 1.0 / Engine.physics_ticks_per_second)
	elif is_instance_valid(crack):
		crack.release()
	if not active and load_ratio > 1.0 and not _fractured.has(step_id):
		_fractured[step_id] = true
		veil.enter("F08-05", .52)


func conduction_sample(step_id: String, nodes: Dictionary, route: Array, payload: Dictionary) -> void:
	var branch: Node3D = carrier_nodes.get(step_id)
	if not is_instance_valid(branch) and not route.is_empty() and spec and spec.is_readout_only():
		var atom := atom_for("branch", step_id)
		if not atom.is_empty():
			_mount_stationary(atom)
			branch = carrier_nodes.get(atom.id)
	if not is_instance_valid(branch) or not branch.has_method("path_channels"):
		return
	branch.show()
	for key in nodes: branch.track_anchor(key, nodes[key])
	var key := _channel_key("path_pulse",step_id)
	var pulse: Node = _channels.get(key)
	for edge in route:
		if not branch.powered(edge):
			branch.receive({"kind":"H06-01","edge":edge,"qualified":true,"supply":true})
			branch.draw_edge(edge,.16)
	if not is_instance_valid(pulse):
		for atom in track.effects_for("conduct",step_id):
			pulse = _spawn_atom(atom, branch, branch.global_position)
			if pulse: _channels[key] = pulse
	if is_instance_valid(pulse):
		var pending := {"node":pulse,"route":route,"payload":payload}
		var queue: Array = _channels.get("pulses", [])
		queue.append(pending)
		_channels["pulses"] = queue


func finish(reason := "completed") -> void:
	if not spec or _ending:
		return
	if _channel_open:
		end_channel(reason)
		return
	_ending = true
	_readout_presenter.finish()
	_time_of_tail = age
	_audio(&"tail", center)
	if is_instance_valid(sigil):
		sigil.enter("F16-04", 0.56)
	for atom in track.carrier_atoms:
		var body: Node3D = carrier_nodes.get(atom.id)
		if not is_instance_valid(body): continue
		match atom.renderer:
			"crescent", "wave": body.finish(reason)
			"core", "thermal_core":
				if body.has_method("begin"): body.begin(5, .58)
			"veil":
				if not _fractured.has(atom.id): body.enter("F08-06", .52)
			"branch":
				for edge in body.path_channels():
					body.receive({"kind":"H06-03","edge":edge,"at":1.0,"duration":.48})
	for atom in track.exit_atoms:
		if atom.get("event", "completed") != reason or (gate_preview and atom.get("runtime_only",false)):
			continue
		var effect := _spawn_atom(atom, _residuals(), _atom_position(atom))
		if effect and effect.has_method("trigger"): effect.call("trigger")
		_shake = maxf(_shake, float(atom.get("shake", 0.0)))
	for item in _flies:
		if item.duration < 0.0:
			item.age = 0.0
			item.duration = 0.62
	if _follow_omen:
		if not camera_managed:
			lens.set_omen_active(false)
		_follow_omen = false
	if _owns_light:
		lights.end_takeover()
		lights.spell_light.omni_attenuation=home_attenuation
		_owns_light = false
	if _recovery_seen or reason in ["cancelled", "interrupted"]:
		_retire_cast()


func interrupt() -> void:
	if spec and not _ending:
		if _channel_open:
			interrupted.emit()
			end_channel("interrupted")
			return
		var speed := _slow_rate
		interrupted.emit()
		finish("cancelled")
		if is_instance_valid(rig): rig.animation_player.speed_scale = speed
		if spec: _retire_cast()


func advance(delta: float) -> void:
	camera_progress = move_toward(camera_progress, 1.0 if _follow_omen else 0.0, delta / 0.38)
	for preview in _previews.values():
		var release := spec.min_commit_s
		if not _channel_clocked and is_instance_valid(rig):
			var clock: AnimationPlayer = rig.animation_player
			if not clock.current_animation.is_empty():
				var clip := clock.get_animation(clock.current_animation)
				if clip.has_marker(&"commit_release"):
					release = clip.get_marker_time(&"commit_release") / spec.cast_rate
		var charge := clampf(age / maxf(.05, release), 0.0, 1.0)
		preview.prepare(charge, smoothstep(.58, .94, charge))
	if is_instance_valid(sweep_wash):
		sweep_wash.material_override.set_shader_parameter("clock",age)
		if _ending: sweep_wash.material_override.set_shader_parameter("tail",1.-smoothstep(.0,.39,age-_time_of_tail))
	for i in stone_dust.size():
		if is_instance_valid(stone_dust[i]) and is_instance_valid(stone_sources[i]):
			var body:=stone_sources[i]
			stone_dust[i].global_position=body.global_position-Vector3.UP*.12-body.linear_velocity.limit_length(6.)*.06
	if track:
		for atom in track.carrier_atoms:
			var body: Node3D = carrier_nodes.get(atom.id)
			if not is_instance_valid(body): continue
			if atom.renderer == "floe":
				body.advance_sheet(delta)
				if is_instance_valid(freezing_mist):
					freezing_mist.scale=Vector3.ONE*maxf(.08,body.sheet_fill)
				for film in frost_edges:
					if is_instance_valid(film):
						film.global_position.x=body.global_position.x+float(film.get_meta("shore"))*body.sheet_fill*.97
						film.scale=Vector3.ONE*maxf(.08,body.sheet_fill)
			elif atom.renderer in ["core", "thermal_core", "branch"] and body.has_method("advance"):
				body.advance(delta)
	var pulses: Array = _channels.get("pulses", [])
	for i in range(pulses.size() - 1, -1, -1):
		var pending: Dictionary = pulses[i]
		if not is_instance_valid(pending.node) or pending.node.launch(pending.route, 3.25, pending.payload):
			pulses.remove_at(i)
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
	var i := _flies.size() - 1
	while i >= 0:
		var entry := _flies[i]
		_sample_fluid(entry, delta)
		if not _performance and entry.duration > 0.0 and entry.age >= entry.duration:
			if _fluid_cards.size() < 16:
				entry.node.hide()
				if entry.node.has_meta("dry_phase"): entry.node.remove_meta("dry_phase")
				_fluid_cards.append(entry.node)
			else:
				entry.node.queue_free()
			_flies.remove_at(i)
		i -= 1
	if _shake > 0.0 and is_instance_valid(lens):
		_shake = maxf(0.0, _shake-delta)
		lens.camera.v_offset = _previous_v_offset + sin(_shake*121.0) * _shake * .16
	if _ending and is_instance_valid(_umbra_mark):
		_umbra_mark.material_override.set_shader_parameter("strength",
			1.0 - smoothstep(0.0, .56, age - _time_of_tail))
	if _channel_open:
		if _channel_clocked:
			if spec.sustain_mode == "sustained_channel" and age + .000001 >= spec.min_commit_s:
				_commit_channel()
		elif age >= spec.max_channel_s:
			end_channel("completed")


func _retire_cast() -> void:
	if not spec: return
	if is_instance_valid(rig): rig.animation_player.speed_scale = _slow_rate
	var tail := _residuals()
	for atom in track.carrier_atoms:
		var body: Node3D = carrier_nodes.get(atom.id)
		if not is_instance_valid(body) or atom.get("persistent", false): continue
		var length: float = atom.get("tail_s", .68)
		if atom.renderer in ["core", "thermal_core", "branch"] and body.has_method("advance"):
			tail.keep(body, length, func(_time): body.advance(get_process_delta_time()))
		else:
			tail.keep(body, length)
	if is_instance_valid(sigil):
		var glyph: Node3D = sigil
		tail.keep(glyph, .56, func(_time): glyph.advance(get_process_delta_time()))
		if is_instance_valid(guides): tail.keep(guides, .56)
	if is_instance_valid(sweep_wash):
		var paint: ShaderMaterial = sweep_wash.material_override
		tail.keep(sweep_wash, .39, func(t): paint.set_shader_parameter("tail",1.0-smoothstep(0.0,.39,t)))
	if is_instance_valid(_umbra_mark):
		var paint: ShaderMaterial = _umbra_mark.material_override
		tail.keep(_umbra_mark, .56, func(t): paint.set_shader_parameter("strength",1.0-smoothstep(0.0,.56,t)))
	for veil in veils:
		var paint: ShaderMaterial = veil.material_override
		tail.keep(veil, .55, func(t): paint.set_shader_parameter("opacity",1.0-smoothstep(0.0,.55,t)))
	if is_instance_valid(grains): tail.keep(grains, .33)
	for item in _channels.values():
		if item is Node3D and is_instance_valid(item) and item.get_parent() == volume:
			if item.has_method("set_active"): item.set_active(false)
			item.queue_free()
	for effect in _windup_fx.keys():
		if is_instance_valid(effect): effect.queue_free()
	_channels.clear()
	_windup_fx.clear()
	_previews.clear()
	_stream_sources.clear()
	_cracks.clear()
	_fractured.clear()
	carrier_nodes.clear()
	sigil = null
	guides = null
	_umbra_mark = null
	carrier = null
	sweep_wash = null
	grains = null
	freezing_mist = null
	veils.clear()
	ribbons.clear()
	stone_dust.clear()
	stone_sources.clear()
	frost_edges.clear()
	spec = null
	track = null


func set_profile_layers(ground_lit: bool, spell_body: bool) -> void:
	ground.visible = ground_lit
	shapes.visible = spell_body
	volume.visible = spell_body
	fragments.visible = spell_body
	for particles in fragments.get_children():
		if not particles is GPUParticles3D or not particles.visible: continue
		particles.emitting = spell_body
		particles.speed_scale = 1.0 if spell_body else 0.0
	if ground_lit and not _owns_light:
		_take_light(light_position())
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
	for atom in track.carrier_atoms:
		match atom.renderer:
			"crescent", "wave":
				var pose := Transform3D(Basis.looking_at(facing, Vector3.UP), locus)
				front_started(pose, .73, atom.id)
				var bins: Array[Dictionary] = []
				for i in 12:
					var s := (i - 5.5) / 5.5
					bins.append({"alive": i < 9, "disturbed": 0.0, "position": pose * Vector3(s*atom.width_m*.5, 0.0,
						-.72*(1.0-s*s)), "normal": Vector3.ZERO})
				front_sample(pose, bins, atom.id)
			"floe": freeze_sample(.92, pool_bed, pool_extent, null, atom.id)
			_: _mount_stationary(atom)
	if track.camera_cue.has("tilt_to_deg"):
		lens.set_omen_active(true, 0.0)
	if not emitter("guide_cloud").is_empty():
		guide_started(origin + direction * .80)
	var impacts := 1 if emitter("impact").is_empty() else 2
	for i in impacts:
		committed_contact(locus + Vector3(.16*i,0,.57*i), Vector3.UP, false)
	advance(.36)


func _exit_tree() -> void:
	# Authored carriers may own voices outside the courtyard cue router.
	var needs_mix := false
	for player_class in ["AudioStreamPlayer", "AudioStreamPlayer2D", "AudioStreamPlayer3D"]:
		for voice in find_children("*", player_class, true, false):
			if voice.stream == null:
				continue
			needs_mix = needs_mix or voice.has_stream_playback()
			voice.stop()
			voice.stream = null
	if needs_mix:
		SpellAudio.drain_stopped_playback()
	if _owns_light and is_instance_valid(lights) and is_instance_valid(lights.spell_light):
		lights.end_takeover()
		lights.spell_light.omni_attenuation = home_attenuation
