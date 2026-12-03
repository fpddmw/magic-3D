extends RefCounted
## Turns immutable receipts into leases. Shape, material and cues meet at step IDs.
const Spec = preload("spell_presentation_spec.gd")
const Bus = preload("spell_readout_bus.gd")
const Media = preload("medium_material_library.gd")
const FormPool = preload("form_carrier_pool.gd")
const EffectPool = preload("lifecycle_effect_pool.gd")
const Audio = preload("spell_audio_player.gd")

var _host: WeakRef
var _forms: FormPool
var _effects: EffectPool
var _audio: Audio
var _lights: Node3D
var _owns_light := false
var light_scale := 1.0
var _camera: Camera3D
var _camera_base := 0.0
var _shake := 0.0
var _clock := 0.0
var _plan: Spec
var _cast_id: StringName
var _anchor := {}
var _anchors := {}
var _stages := {}
var _fields := {}
var _extents := {}
var _quench_sources := {}
var _contact_marks := {}
var _state := {}


func warmup(host: Node3D, forms: FormPool, effects: EffectPool, audio: Audio, camera: Camera3D) -> void:
	_host = weakref(host)
	_forms = forms
	_effects = effects
	_audio = audio
	_camera = camera
	if is_instance_valid(camera):
		_camera_base = camera.v_offset


func bind_environment(lights: Node3D, lens: Node3D) -> void:
	_restore_environment()
	_lights = lights
	if is_instance_valid(lens) and lens.get("camera") is Camera3D:
		_camera = lens.camera
		_camera_base = _camera.v_offset


func begin(plan: Spec, cast_id: StringName) -> void:
	_plan = plan
	_cast_id = cast_id
	_clock = 0.0
	_anchor = {}
	_anchors.clear()
	_stages.clear()
	_fields.clear()
	_extents.clear()
	_quench_sources.clear()
	_contact_marks.clear()
	_state = {"radiative_light_energy":0.0, "lens_absorption":0.0, "core_scale":0.0,
		"redshift_quench":0.0, "front_radius_m":0.0, "visible_segments":0,
		"visible_bodies":0, "release_events":0, "detach_events":0, "last_release":{},
		"radiative_light_color":Color.BLACK, "audio_cutoff_hz":Audio.cutoff_hz()}


func apply(kind: StringName, packet: Dictionary) -> bool:
	if not _cast_id.is_empty() and packet.has("cast_id") and packet.cast_id != _cast_id:
		return false
	var source := StringName(packet.get("step_id", Bus.CAST_SCOPE))
	var medium := _medium(source)
	match kind:
		&"anchor_pose":
			_anchors[source] = packet
			if source == Bus.CAST_SCOPE or _anchor.is_empty():
				_anchor = packet
		&"cast_lifecycle":
			return _lifecycle(source, packet, medium)
		&"contact_settlement":
			_contact(source, packet, medium)
		&"structural_detach":
			_state.detach_events += 1
			_effects.atom(&"irregular_cavity", packet.get("cavity_locus", packet.position), Vector3.UP, medium, 1.35)
			_effects.atom(medium.debris, packet.position, Vector3.UP, medium, 1.45)
		&"stored_release":
			_stored_release(source, packet, medium)
		&"comminution_stream":
			if packet.total_in_flight_mg > 0 and not _contact_marks.has(source):
				_contact_marks[source] = true
				_effects.fluid(packet.center, maxf(.45, packet.core_radius_m * 2.2), medium, Spec.Motion.GATHER, .90)
		&"realized_extent", &"compression_phase":
			if kind == &"realized_extent":
				_extents[source] = packet
			var field := _field_plan(source)
			if not field.is_empty() or packet.has("wind"):
				_fields[source] = packet
			if kind == &"compression_phase":
				_radiation(source, packet)
	for form in _plan.carrier_forms:
		if kind in form.readouts and (source == Bus.CAST_SCOPE or form.step_id == source or form.id == source):
			_sample_form(form, kind, packet, _medium(form.step_id, form.id))
	return false


func _medium(source: StringName, form_id := StringName()) -> Dictionary:
	var by_step := _plan.medium_appearance
	return by_step.get(form_id, by_step.get(source, by_step[Bus.CAST_SCOPE]))


func _origin(source: StringName, anchor: StringName) -> Vector3:
	var pose: Dictionary = _anchors.get(source, _anchor)
	match anchor:
		&"locus": return pose.get("locus", Vector3.ZERO)
		&"aim": return pose.get("aim_ground", Vector3.ZERO)
	var caster = pose.get("caster", Vector3.ZERO)
	return caster.origin if caster is Transform3D else caster


func _pose(source: StringName) -> Transform3D:
	var anchor: Dictionary = _anchors.get(source, _anchor)
	var heading: Vector3 = anchor.get("heading", Vector3.FORWARD)
	var up := Vector3.RIGHT if absf(heading.dot(Vector3.UP)) > .99 else Vector3.UP
	return Transform3D(Basis.looking_at(heading, up), anchor.get("locus", Vector3.ZERO))


func _lifecycle(source: StringName, packet: Dictionary, medium: Dictionary) -> bool:
	var previous: String = _stages.get(source, "")
	var phase: String = packet.stage
	_stages[source] = phase
	var origin := _origin(source, &"caster")
	var focus := not _field_plan(source).is_empty()
	var cue: Dictionary = _plan.lifecycle.get(source, _plan.lifecycle[Bus.CAST_SCOPE])
	var motion: int = cue.get("motion", Spec.Motion.HOLD)
	if phase in ["windup", "omen", "active"]:
		var floor := _origin(source, &"aim") if focus else origin
		_effects.guide(source, floor, cue.get("guide_width", 2.4), medium, motion, packet.progress, focus)
	if phase == "windup":
		for form in _plan.carrier_forms:
			if form.kind != &"arc_front" or (source != Bus.CAST_SCOPE and form.step_id != source \
					and form.step_id not in cue.get("preview_steps", [])):
				continue
			var silhouette := _pose(form.step_id)
			var at := origin - silhouette.basis.z * .83 + Vector3.UP * .90
			var preview := _forms.borrow(form.kind, form.id, form.step_id, at)
			if preview:
				_forms.paint(preview, _medium(form.step_id, form.id))
				_forms.front(preview, Transform3D(silhouette.basis, at), form.width_m * .5, form.arc_mix, [])
				preview.body.prepare(packet.reserve_ratio, packet.progress)
	if phase == previous:
		return false
	var at := _origin(source, &"locus")
	_cue_feedback(cue, phase, at, medium)
	var event_audio: Dictionary = cue.get("audio", {})
	var authored: StringName = event_audio.get(phase, &"")
	if not authored.is_empty():
		_host.get_ref().authored_audio.emit(StringName(phase), authored, at)
	match phase:
		"windup":
			_effects.atom(&"birth", origin, Vector3.UP, medium, 1.0)
			if authored.is_empty():
				_host.get_ref().audio_cue.emit(&"draw", medium.audio_family, origin)
		"omen":
			_effects.fluid(at, 1.35, medium, motion, .86)
		"release":
			if authored.is_empty():
				_host.get_ref().audio_cue.emit(&"launch", medium.audio_family, at)
		"completed", "interrupted", "tail":
			_forms.retire(source if source != Bus.CAST_SCOPE else &"")
			_effects.retire(source if source != Bus.CAST_SCOPE else &"")
			_fields.erase(source)
			_extents.erase(source)
			_quench_sources.erase(source)
			if authored.is_empty():
				_host.get_ref().audio_cue.emit(&"tail", medium.audio_family, at)
			if source == Bus.CAST_SCOPE:
				_restore_environment()
				return phase != "tail"
	return false


func _sample_form(form: Dictionary, kind: StringName, packet: Dictionary, medium: Dictionary) -> void:
	var at := _origin(form.step_id, &"locus")
	match kind:
		&"phase_fraction":
			if packet.fraction <= 0.0 and (form.kind != &"surface_sheet" or not _forms.has_sheet_at(packet.bed)):
				return
			at = packet.bed
		&"body_custody": at = packet.locus
		&"support_pressure":
			at = packet.contact_point
			if not packet.active and _forms.find(form.id) == null:
				return
		&"realized_extent":
			if packet.has("pose"):
				at = packet.pose.origin
			else:
				at = packet.get("center", at)
		&"compression_phase":
			if packet.get("position") is Vector3:
				at = packet.position
	var first := _forms.find(form.id, at) == null
	var slot := _forms.borrow(form.kind, form.id, form.step_id, at)
	if slot == null:
		return
	_forms.paint(slot, medium)
	match form.kind:
		&"arc_front", &"radial_wave":
			var pose := _pose(form.step_id)
			pose.origin = at
			if kind == &"phase_fraction":
				pose.origin.y += packet.footprint.y + .045
				var wet_radius := maxf(.12, packet.footprint.x * packet.fraction * .42)
				_forms.front(slot, pose, wet_radius, 1.0, [])
			else:
				pose = packet.get("pose", pose)
				_forms.front(slot, pose, packet.radius_m, packet.get("arc_mix", form.arc_mix), packet.segment_states)
				_state.front_radius_m = packet.radius_m
				var alive := 0
				for section in packet.segment_states:
					if section.alive: alive += 1
				_state.visible_segments = alive
		&"surface_sheet":
			slot.root.global_position = at
			slot.body.install_waterline_sheet(packet.footprint, packet.footprint.y * .85)
			slot.body.set_phase_fraction(packet.fraction)
			if first and packet.fraction > 0.0:
				var waterline: Vector3 = packet.bed + Vector3.UP * packet.footprint.y
				_effects.fluid(waterline, packet.footprint.x, medium, Spec.Motion.HOLD, 1.15)
				_effects.mark(waterline, packet.footprint.x, medium, .72)
		&"body_cluster":
			_forms.bodies(slot, packet, form.layout, form.width_m)
			_state.visible_bodies = mini(packet.bodies.size(), FormPool.SEGMENTS)
		&"open_veil":
			var pose := _pose(form.step_id)
			pose.origin = at
			slot.root.global_transform = pose
			if first: slot.body.enter("F08-01", .38, null, true)
			var load_ratio: float = packet.get("load_ratio", 0.0)
			slot.body.set_support_state(packet.get("active", true), load_ratio)
			if (packet.get("punctured", false) or load_ratio > .05) and not _contact_marks.has(form.id):
				_contact_marks[form.id] = true
				_effects.atom(&"load_cracks", at, packet.normal, medium, 1.25)
		&"branch_filament":
			_forms.filament(slot, packet)
		&"core_orb":
			slot.root.global_position = at
			var absorption: float = packet.horizon_closure
			var size: float = packet.radius_m * packet.compaction_progress * (1.0 - absorption)
			slot.root.visible = size > 0.0
			slot.root.scale = Vector3.ONE * maxf(.001, size)
			_state.core_scale = size
		&"optical_lens":
			var radius: float = packet.get("field_radius_m", _extents.get(form.step_id, {}).get("radius_m", form.width_m))
			slot.root.global_position = at
			_forms.optics(slot, packet, medium.core, radius)
			_state.lens_absorption = packet.get("horizon_closure", 0.0)


func _contact(source: StringName, packet: Dictionary, planned: Dictionary) -> void:
	var medium: Dictionary = planned if packet.medium.is_empty() else _contact_media.get(Media.key_for(packet.medium), planned)
	var impulse: float = packet.impulse_Ns.length() if packet.impulse_Ns is Vector3 else packet.impulse_Ns
	var size := clampf(.6 + sqrt(impulse) * .06, .6, 2.6)
	_effects.atom(medium.debris, packet.position, packet.normal, medium, size)
	if planned.medium == "fire" and medium.mist == &"steam":
		_effects.atom(medium.mist, packet.position, packet.normal, medium, size)
	_effects.fluid(packet.position + packet.normal * .1, size, medium, Spec.Motion.DISPERSE, .88)
	var cue: Dictionary = _plan.lifecycle.get(source, _plan.lifecycle[Bus.CAST_SCOPE])
	_cue_feedback(cue, "impact", packet.position, medium)
	if not packet.actor_hit:
		_effects.mark(packet.position, size, medium, .7)
	else:
		_shake = maxf(_shake, cue.get("shake", 0.0))
	var authored: StringName = cue.get("audio", {}).get("impact", &"")
	if authored.is_empty():
		_host.get_ref().audio_cue.emit(&"impact", medium.audio_family, packet.position)
	else:
		_host.get_ref().authored_audio.emit(&"impact", authored, packet.position)


func _cue_feedback(cue: Dictionary, phase: String, at: Vector3, medium: Dictionary) -> void:
	if cue.get("camera", {}).get(phase) == &"local_impact":
		_shake = maxf(_shake, .18)
	if cue.get("light", {}).has(phase):
		_effects.radiation(&"", at, 3.8, medium.core, 1.1, .32)
		_takeover(at, medium.core, 1.1, 3.8)


var _contact_media := {}


func prepare_media() -> void:
	for key in Media.PROFILES:
		_contact_media[key] = Media.appearance(key)


func _radiation(source: StringName, packet: Dictionary) -> void:
	var energy := 9.0 * (1.0 - exp(-float(packet.radiative_power_W) * .001 / 9.0))
	var warmth := smoothstep(880.0, 4600.0, packet.temperature_K)
	var color := Color("#a93415").lerp(Color("#ffdba6"), warmth * .45 + packet.melt_nucleation * .55)
	color = color.lerp(Color("#b9ddff"), packet.degenerate_crush).lerp(Color("#58201c"), packet.redshift_quench)
	var at: Vector3 = packet.get("position", _origin(source, &"locus"))
	if is_instance_valid(_lights):
		if energy > .001:
			_takeover(at, color, energy, 7.0)
		else:
			_restore_environment()
	else:
		_effects.radiation(source, at, 7.0, color, energy)
	_quench_sources[source] = packet.redshift_quench
	_state.radiative_light_energy = energy
	_state.radiative_light_color = color
	_state.redshift_quench = packet.redshift_quench


func _stored_release(source: StringName, packet: Dictionary, medium: Dictionary) -> void:
	var at: Vector3 = packet.get("position", _origin(source, &"locus"))
	var radius := maxf(.35, float(packet.radius_m))
	_effects.atom(&"dust_ring", at, Vector3.UP, medium, radius)
	_effects.fluid(at, radius * 1.4, medium, Spec.Motion.DISPERSE, 1.12)
	_effects.radiation(source, at, radius * 2.0, medium.core,
		clampf(sqrt(float(packet.thermal_J + packet.curvature_J)) * .07, 0.0, 3.2), .45)
	_state.release_events += 1
	_state.last_release = packet


func _takeover(at: Vector3, color: Color, energy: float, radius: float) -> void:
	if is_instance_valid(_lights) and _lights.has_method("begin_takeover") and light_scale > 0.0:
		_lights.begin_takeover(at, color, energy * light_scale, radius)
		_owns_light = true


func _restore_environment() -> void:
	if _owns_light and is_instance_valid(_lights):
		_lights.end_takeover()
	_owns_light = false


func _field_plan(source: StringName) -> Dictionary:
	for form in _plan.carrier_forms:
		if form.kind == &"optical_lens" and (source == Bus.CAST_SCOPE or form.step_id == source or form.id == source):
			return form
	return {}


func field_wind(at: Vector3) -> Vector3:
	if not at.is_finite():
		return Vector3.ZERO
	var result := Vector3.ZERO
	for source in _fields:
		var packet: Dictionary = _fields[source]
		var form := _field_plan(source)
		var center: Vector3 = packet.get("center", packet.get("position", _origin(source, &"locus")))
		var offset := center - at
		var reach: float = packet.get("field_radius_m", _extents.get(source, {}).get("radius_m", 0.0))
		if reach <= 0.0:
			continue
		var envelope := 1.0 - smoothstep(0.0, reach, offset.length())
		if packet.has("wind"):
			result += (packet.wind as Vector3) * envelope
		elif packet.has("delta_g_m_s2"):
			result += Vector3.UP * clampf(packet.delta_g_m_s2, -1.8, 1.8) * envelope
		elif packet.has("field_GM"):
			var axis: Vector3 = offset.normalized()
			match form.get("axis", ""):
				"up": axis = Vector3.UP
				"down": axis = Vector3.DOWN
				"radial_out": axis = -axis
				"tangential": axis = Vector3.UP.cross(axis)
			var gain: float = packet.field_GM / maxf(.5, offset.length_squared())
			result += axis * clampf(gain, -1.8, 1.8) * envelope
	return result.limit_length(1.8)


func observations() -> Dictionary:
	var report := {}
	report.assign(_state)
	report.make_read_only()
	return report


func advance(dt: float) -> void:
	_clock += dt
	var quench := 0.0
	for amount in _quench_sources.values():
		quench = maxf(quench, amount)
	_audio.advance_quench(quench, dt)
	if not _state.is_empty():
		_state.audio_cutoff_hz = Audio.cutoff_hz()
	if is_instance_valid(_camera):
		_shake = move_toward(_shake, 0.0, dt)
		_camera.v_offset = _camera_base + sin(_clock * 107.0) * _shake * .16


func retire() -> void:
	_restore_environment()
	_forms.retire()
	_effects.retire()
	_fields.clear()
	_extents.clear()
	_quench_sources.clear()
	_plan = null


func shutdown() -> void:
	_restore_environment()
	if is_instance_valid(_camera): _camera.v_offset = _camera_base
	_host = null
	_camera = null
	_audio = null
