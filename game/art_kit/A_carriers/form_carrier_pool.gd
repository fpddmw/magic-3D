extends RefCounted
## Fixed carrier leases with lease_id + lease_generation isolation (P0-T04),
## phenomenon_id/world_id concurrency (P0-T01/T03), and the 5-interface
## bind / sample / capture_visual / transition / settle lifecycle (zero 0.46s scale shrink).
const Arc = preload("res://art_kit/A_carriers/F03_arc_blade/F03_arc_blade.tscn")
const Wave = preload("res://art_kit/A_carriers/F04_wave/F04_wave.tscn")
const Core = preload("res://art_kit/A_carriers/atoms_v0_4/compressed_matter_core/CompressedMatterCore.tscn")
const Veil = preload("res://art_kit/A_carriers/F08_open_veil/F08_open_veil.tscn")
const WaterStream = preload("res://art_kit/A_carriers/water_volumetric_stream_v2.gd")
const FieldPass = preload("res://art_kit/A_carriers/atoms_v0_4/optical_field_lens/field_pass.gd")
const Bus = preload("res://art_kit/stage/spell_readout_bus.gd")
const Media = preload("res://art_kit/B_media/medium_material_library.gd")
const Fracture = preload("res://art_kit/C_dynamics/medium_fracture_presenter.gd")

# Fixed slots for standalone form carriers (canal/terrain phase fields are independent A_carriers assets).
const CAPACITY := {
	&"arc_front": 4, &"radial_wave": 4, &"fluid_arch": 4,
	&"core_orb": 4, &"open_veil": 4, &"optical_lens": 3,
	&"solid_accretion": 6,
}
const SEGMENTS := 16

class Slot:
	var body_mount: WeakRef
	var lease_id := 0
	var lease_generation := 1
	var key: StringName
	var owner: StringName
	var owner_phenomenon_id: StringName
	var owner_generation := 0
	var world_id: StringName
	var world_generation := 0
	var kind: StringName
	var root: Node3D
	var body: Node3D
	var stream: WaterVolumetricStreamV2
	var paint: ShaderMaterial
	var marker_paint: StandardMaterial3D
	var custody_paint: ShaderMaterial
	var pressure_paint: ShaderMaterial
	var ice_ext_mat: ShaderMaterial
	var ice_kit_mat: ShaderMaterial
	var ice_cut_mat: ShaderMaterial
	var active_ice_materials: Array[ShaderMaterial] = []
	var last_compression_state: Dictionary = {}
	var pressure_elapsed := -1.0
	var pressure_radius := 0.0
	var pressure_gain := 0.0
	var next_splash_s := 0.0
	var local_envelope_aabb := AABB(Vector3.ZERO, Vector3.ZERO)
	var markers: Array[MeshInstance3D] = []
	var guides: Array[MeshInstance3D] = []
	var particles: Array[GPUParticles3D] = []
	var sections := PackedVector2Array()
	var pass_effect: CompositorEffect
	var optical := PackedFloat32Array()
	var leased := false
	var settled := false
	var atom_state: StringName = &"idle"
	var exit_mode: StringName = &"dissipate"
	var captured_visual: Dictionary = {}
	var transition_elapsed := 0.0
	var transition_duration := 0.0
	var age := 0.0
	var load_ratio := 0.0

	func lease_token() -> Dictionary:
		return {
			"pool": &"form_carrier",
			"lease_id": lease_id,
			"lease_generation": lease_generation,
			"kind": kind,
			"key": key,
			"owner_phenomenon_id": owner_phenomenon_id,
			"owner_generation": owner_generation,
			"world_id": world_id,
			"world_generation": world_generation,
		}

var units: Dictionary
var slots: Array[Slot] = []
var pool_misses := 0
var dropped_stale_events := 0
var allocated_slots := 0
var degradation_log: Array[Dictionary] = []
var _camera: Camera3D
var _compositor: Compositor
var _prior: Compositor


func warmup(host: Node3D, camera: Camera3D) -> void:
	if not slots.is_empty():
		return
	_build_units()
	_camera = camera
	if is_instance_valid(camera) and RenderingServer.get_rendering_device() != null:
		_prior = camera.compositor
		var inherited := _prior
		if not inherited:
			var environment := host.get_tree().get_first_node_in_group(
				"_world_compositor_%d" % camera.get_world_3d().scenario.get_id()) as WorldEnvironment
			if environment:
				inherited = environment.compositor
		_compositor = Compositor.new()
		if inherited:
			_compositor.compositor_effects = inherited.compositor_effects
		camera.compositor = _compositor
	for kind in CAPACITY:
		for index in CAPACITY[kind]:
			_build_slot(host, kind, index)


func _build_units() -> void:
	Fracture.warmup_solid_geometry()
	units = {
		"unit_rock_crest": Fracture.solid_mesh("ground_rooted", "rock"),
	}
	units.make_read_only()


func _build_slot(host: Node3D, kind: StringName, index: int) -> void:
	var slot := Slot.new()
	slot.lease_id = slots.size()
	slot.lease_generation = 1
	slot.kind = kind
	slot.root = Node3D.new()
	slot.root.name = "%s_%d" % [kind, index]
	slot.root.process_mode = Node.PROCESS_MODE_DISABLED
	slot.root.hide()
	host.add_child(slot.root)
	match kind:
		&"arc_front":
			slot.body = Arc.instantiate()
			slot.root.add_child(slot.body)
			slot.body.configure({"form": "wide_crescent", "distortion": .005}, .5, .7)
			slot.sections.resize(SEGMENTS)
		&"radial_wave":
			slot.body = Wave.instantiate()
			slot.root.add_child(slot.body)
			slot.sections.resize(SEGMENTS)
		&"fluid_arch":
			slot.stream = WaterStream.new()
			slot.stream.name = "VolumetricStream_%d" % index
			slot.root.add_child(slot.stream)
			slot.stream.warmup()
			slot.body = slot.stream
		&"core_orb":
			slot.body = Core.instantiate()
			slot.root.add_child(slot.body)
			slot.body.set_compression_state({})
		&"open_veil":
			slot.body = Veil.instantiate()
			slot.root.add_child(slot.body)
		&"solid_accretion":
			var envelope := _mesh(slot.root, units.unit_rock_crest)
			envelope.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			slot.markers.append(envelope)
			slot.ice_ext_mat = Media.build_stylized_ice_material(false, false)
			slot.ice_kit_mat = Media.build_stylized_ice_material(false, true)
			slot.ice_cut_mat = Media.build_stylized_ice_material(true, false)
			Bus.warm_modulation(slot.ice_ext_mat)
			Bus.warm_modulation(slot.ice_kit_mat)
			Bus.warm_modulation(slot.ice_cut_mat)
		&"optical_lens":
			slot.optical.resize(18)
			if _compositor:
				slot.pass_effect = FieldPass.new()
				slot.pass_effect.enabled = false
				var passes := _compositor.compositor_effects
				passes.append(slot.pass_effect)
				_compositor.compositor_effects = passes
	if slot.body == null:
		slot.body = slot.root
	if kind in [&"arc_front", &"radial_wave"]:
		slot.paint = slot.body.skin
	slot.particles.assign(slot.root.find_children("*", "GPUParticles3D", true, false))
	slots.append(slot)
	allocated_slots += 1


func _mesh(parent: Node3D, mesh: Mesh) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance


func find(key: StringName, sheet_at: Variant = null, owner_phenomenon_id := StringName(),
		world_id := StringName(), expected_kind := StringName()) -> Slot:
	for slot in slots:
		if not slot.leased or slot.atom_state == &"transitioning":
			continue
		if not expected_kind.is_empty() and slot.kind != expected_kind:
			continue
		if not world_id.is_empty():
			if slot.world_id == world_id and (slot.kind == &"solid_accretion" or key.is_empty() or slot.key == key):
				return slot
			continue
		if slot.key != key:
			continue
		if not owner_phenomenon_id.is_empty() and not slot.owner_phenomenon_id.is_empty() \
				and slot.owner_phenomenon_id != owner_phenomenon_id and not slot.settled:
			continue
		if slot.settled:
			continue
		return slot
	return null


## Five-Interface Step 1: bind
func bind_lease(kind: StringName, key: StringName, owner: StringName, at: Vector3,
		owner_phenomenon_id := StringName(), owner_generation := 0,
		world_id := StringName(), world_generation := 0) -> Dictionary:
	var slot := borrow(kind, key, owner, at, owner_phenomenon_id, owner_generation, world_id, world_generation)
	return slot.lease_token() if slot else {}


func borrow(kind: StringName, key: StringName, owner: StringName, at: Vector3,
		owner_phenomenon_id := StringName(), owner_generation := 0,
		world_id := StringName(), world_generation := 0) -> Slot:
	var existing := find(key, at, owner_phenomenon_id, world_id, kind)
	if existing:
		if not owner_phenomenon_id.is_empty():
			existing.owner_phenomenon_id = owner_phenomenon_id
			existing.owner_generation = owner_generation
		if not world_id.is_empty():
			existing.world_id = world_id
			existing.world_generation = world_generation
		existing.settled = false
		existing.atom_state = &"active"
		return existing
	var candidate: Slot
	for slot in slots:
		if slot.kind != kind:
			continue
		if not slot.leased and candidate == null:
			candidate = slot
			break
	if candidate == null:
		pool_misses += 1
		degradation_log.append({
			"pool": &"form_carrier",
			"kind": kind,
			"key": key,
			"owner_phenomenon_id": owner_phenomenon_id,
			"world_id": world_id,
		})
		return null
	candidate.leased = true
	candidate.settled = false
	candidate.atom_state = &"bound"
	candidate.exit_mode = &"dissipate"
	candidate.captured_visual = {}
	candidate.transition_elapsed = 0.0
	candidate.transition_duration = 0.0
	candidate.key = key
	candidate.owner = owner
	candidate.owner_phenomenon_id = owner_phenomenon_id
	candidate.owner_generation = owner_generation
	candidate.world_id = world_id
	candidate.world_generation = world_generation
	candidate.age = 0.0
	candidate.root.scale = Vector3.ONE
	candidate.root.global_transform = Transform3D(Basis.IDENTITY, at)
	_reset_slot_visuals(candidate)
	candidate.root.show()
	return candidate


func _reset_slot_visuals(slot: Slot) -> void:
	if slot.paint:
		slot.paint.set_shader_parameter("erosion", -0.035)
		slot.paint.set_shader_parameter("retreat", 0.0)
	if slot.kind == &"arc_front" and not slot.guides.is_empty():
		var wash := slot.guides[0].material_override as ShaderMaterial
		if wash:
			wash.set_shader_parameter("tail", 1.0)
		slot.body.blade.material_override = slot.paint
		slot.guides[0].show()
		slot.pressure_elapsed = -1.0
		slot.next_splash_s = 0.0
	elif slot.kind == &"body_cluster":
		for marker in slot.markers:
			marker.hide()
	elif slot.kind == &"solid_accretion" and not slot.markers.is_empty():
		slot.local_envelope_aabb = AABB(Vector3.ZERO, Vector3.ZERO)
		slot.active_ice_materials.clear()
		for sm: ShaderMaterial in [slot.ice_ext_mat, slot.ice_kit_mat, slot.ice_cut_mat]:
			if sm:
				sm.set_shader_parameter("load_stress_ratio", 0.0)
				sm.set_shader_parameter("melt_progress", 0.0)
				sm.set_shader_parameter("melt_rate", 0.0)
				sm.set_shader_parameter("slump_progress", 0.0)
				sm.set_shader_parameter("rime_coat_weight", 0.0)
				sm.set_shader_parameter("freeze_front_progress", 1.0)
		slot.markers[0].position = Vector3.ZERO
		slot.markers[0].scale = Vector3.ONE * 0.001
		slot.markers[0].hide()
	elif slot.kind == &"fluid_arch" and slot.stream:
		slot.stream.clear_stream()


func validate_lease(token: Dictionary) -> Slot:
	var id := int(token.get("lease_id", -1))
	var gen := int(token.get("lease_generation", -1))
	if id < 0 or id >= slots.size():
		dropped_stale_events += 1
		return null
	var slot := slots[id]
	if not slot.leased or slot.lease_generation != gen:
		dropped_stale_events += 1
		return null
	return slot


## Five-Interface Step 2: sample
func sample_lease(token: Dictionary, readout_kind: StringName, packet: Dictionary,
		medium: Dictionary, extra := {}) -> bool:
	var slot := validate_lease(token)
	if slot == null:
		return false
	slot.atom_state = &"active"
	paint(slot, medium)
	match slot.kind:
		&"arc_front", &"radial_wave":
			var pose: Transform3D = packet.get("pose", extra.get("pose", slot.root.global_transform))
			var radius := float(packet.get("radius_m", extra.get("radius_m", 1.0)))
			var arc_val := float(packet.get("arc_mix", extra.get("arc_mix", 0.6)))
			var segs: Array = packet.get("segment_states", [])
			front(slot, pose, radius, arc_val, segs)
		&"fluid_arch":
			fluid_arch(slot, packet)
		&"body_cluster":
			bodies(slot, packet, String(extra.get("layout", "arc")), float(extra.get("width_m", 1.5)))
		&"open_veil":
			var v_pose: Transform3D = extra.get("pose", slot.root.global_transform)
			slot.root.global_transform = v_pose
			if bool(extra.get("first", false)):
				slot.body.enter("F08-01", .38, null, true)
			slot.body.set_support_state(packet.get("active", true), float(packet.get("load_ratio", 0.0)))
		&"branch_filament":
			filament(slot, packet)
		&"core_orb":
			core_orb(slot, packet)
		&"optical_lens":
			var l_at: Vector3 = packet.get("center", packet.get("position", slot.root.global_position))
			slot.root.global_position = l_at
			optics(slot, packet, medium.core, float(extra.get("radius_m", packet.get("radius_m", 1.5))))
		&"solid_accretion":
			solid_envelope(slot, packet, medium)
	return true


## Scene-owned atoms use the same generation fence as a pooled lease.
## They already have a visual host. Do not allocate a parallel form here.
static func visual_identity(token: Dictionary) -> Dictionary:
	var identity := {}
	for k in ["lease_id","lease_generation","owner_phenomenon_id","owner_generation","world_id","world_generation"]:
		identity[k] = token[k]
	return identity


## Five-Interface Step 3: capture_visual
func capture_visual(target: Variant) -> Dictionary:
	var slot: Slot = target as Slot if target is Slot else validate_lease(target if target is Dictionary else {})
	if slot == null:
		return {}
	return {
		"identity": visual_identity(slot.lease_token()),
		"lease_id": slot.lease_id,
		"lease_generation": slot.lease_generation,
		"kind": slot.kind,
		"pose": slot.root.global_transform if slot.root.is_inside_tree() else slot.root.transform,
		"root_scale": slot.root.scale,
		"erosion": slot.paint.get_shader_parameter("erosion") if slot.paint else 0.0,
		"retreat": slot.paint.get_shader_parameter("retreat") if slot.paint else 0.0,
		"optical_weight": slot.optical[11] if slot.optical.size() > 11 else 0.0,
		"envelope_aabb": solid_local_aabb(slot) if slot.kind == &"solid_accretion" else AABB(),
	}


## Five-Interface Step 4: transition (atom-specific non-scaling exit; GPU particles stop emitting & finish tail)
func retire_solid_shell(world_id: StringName, phenomenon: StringName, generation: int) -> void:
	for slot in slots:
		if not slot.leased or slot.kind != &"solid_accretion":
			continue
		if not world_id.is_empty():
			if slot.world_id != world_id:
				continue
		elif phenomenon.is_empty() or slot.owner_phenomenon_id != phenomenon or slot.owner_generation != generation:
			continue
		_release(slot)


func load_solid_shell(world_id: StringName, ratio: float) -> bool:
	if world_id.is_empty():
		return false
	var matched := false
	for slot in slots:
		if slot.leased and slot.kind == &"solid_accretion" and slot.world_id == world_id:
			slot.load_ratio = maxf(slot.load_ratio, clampf(ratio, 0.0, 1.0))
			matched = true
	return matched


func transition_lease(token: Dictionary, exit_mode := &"dissipate") -> bool:
	var slot := validate_lease(token)
	if slot == null:
		return false
	_begin_slot_transition(slot, exit_mode)
	return true


func _begin_slot_transition(slot: Slot, exit_mode := &"dissipate") -> void:
	if not slot.leased or slot.atom_state == &"transitioning":
		return
	for emitter in slot.particles:
		if is_instance_valid(emitter):
			emitter.emitting = false
	if slot.kind == &"solid_accretion" and not slot.world_id.is_empty() and exit_mode != &"destroy":
		slot.settled = true
		slot.atom_state = &"world_settled"
		return
	slot.captured_visual = capture_visual(slot)
	slot.atom_state = &"transitioning"
	slot.exit_mode = exit_mode
	slot.transition_elapsed = 0.0
	slot.transition_duration = 0.36
	match slot.kind:
		&"open_veil":
			slot.body.enter("F08-06", slot.transition_duration, null, false)
		&"fluid_arch":
			if slot.stream:
				slot.stream.clear_stream()
		&"body_cluster":
			for guide in slot.guides:
				guide.hide()
			for marker in slot.markers:
				marker.hide()


## Five-Interface Step 5: settle
func settle_lease(token: Dictionary) -> bool:
	var slot := validate_lease(token)
	if slot == null:
		return false
	_release(slot)
	return true


func paint(slot: Slot, medium: Dictionary) -> void:
	if slot.paint:
		slot.paint.set_shader_parameter("family_core", medium.core)
		slot.paint.set_shader_parameter("core_hdr", 2.35)
	if slot.marker_paint:
		if slot.kind == &"solid_accretion":
			slot.marker_paint.albedo_color = Color("#d2fafd") if medium.get("medium") == "ice" else medium.dye
		else:
			slot.marker_paint.albedo_color = Color(medium.dye, .67)
			slot.marker_paint.emission = medium.core
			slot.marker_paint.emission_energy_multiplier = .72
	if slot.kind == &"open_veil":
		slot.body.silk_material.set_shader_parameter("silk_dye", medium.dye)
		slot.body.silk_material.set_shader_parameter("selvage", medium.core)


func core_orb(slot: Slot, packet: Dictionary) -> float:
	var at: Vector3 = packet.get("position", slot.root.global_position)
	slot.root.global_position = at
	slot.last_compression_state = packet.duplicate()
	slot.body.set_compression_state(packet)
	var absorption := float(packet.get("horizon_closure", 0.0))
	var size := float(packet.get("radius_m", 0.0)) * float(packet.get("compaction_progress", 0.0)) * (1.0 - absorption)
	slot.root.visible = size > 0.0
	return size


func fluid_arch(slot: Slot, packet: Dictionary) -> void:
	if not slot.stream:
		return
	slot.root.global_transform = Transform3D.IDENTITY
	slot.stream.apply_flow_packet(packet)
	if not slot.stream._active:
		slot.root.hide()
	else:
		slot.root.show()


func solid_envelope(slot: Slot, packet: Dictionary, medium: Dictionary) -> void:
	var body := instance_from_id(int(packet.get("body_mount", 0))) as Node3D
	if is_instance_valid(body):
		slot.body_mount = weakref(body)
	var envelope := slot.markers[0]
	if packet.get("carrier_handed_off", false) or int(packet.get("mass_mg", 0)) <= 0:
		slot.local_envelope_aabb = AABB()
		slot.active_ice_materials.clear()
		envelope.hide()
		return
	var at: Vector3 = packet.get("base_position", slot.root.global_position)
	slot.root.global_transform = packet.get("pose", Transform3D(Basis.IDENTITY, at))
	var anchor_mode: String = packet.get("anchor_mode", "ground_rooted")
	var lower: Vector3 = packet.envelope_min
	var upper: Vector3 = packet.envelope_max
	var span := (upper - lower).max(Vector3.ONE * .000001)
	slot.local_envelope_aabb = AABB(lower, span)
	var medium_name: String = packet.get("medium", medium.get("medium", "rock"))
	envelope.mesh = Fracture.solid_mesh(anchor_mode, medium_name, span)
	envelope.transform = Fracture.solid_source_frame(lower, lower + span, anchor_mode, medium_name)
	slot.active_ice_materials.clear()
	if Media.key_for(medium_name) == "ice":
		var use_kit := Fracture.is_baked_kit_source(anchor_mode, medium_name, span)
		var ext_mat := slot.ice_kit_mat if use_kit else slot.ice_ext_mat
		var mod: Dictionary = packet.get("modulation", {})
		var stress := maxf(slot.load_ratio, float(packet.get("load_stress_ratio", 0.0)))
		var front_prog := float(packet.get("freeze_front_progress", 1.0))
		for sm: ShaderMaterial in [ext_mat, slot.ice_cut_mat]:
			if sm:
				if not mod.is_empty():
					Bus.forward_modulation(sm, mod)
				sm.set_shader_parameter("load_stress_ratio", stress)
				sm.set_shader_parameter("freeze_front_progress", front_prog)
				if packet.has("porosity_air"):
					sm.set_shader_parameter("porosity_air", float(packet.porosity_air))
				slot.active_ice_materials.append(sm)
		if envelope.mesh and envelope.mesh.get_surface_count() > 0:
			envelope.set_surface_override_material(0, ext_mat)
		if envelope.mesh and envelope.mesh.get_surface_count() > 1:
			envelope.set_surface_override_material(1, slot.ice_cut_mat)
	else:
		if envelope.mesh:
			for s in envelope.mesh.get_surface_count():
				envelope.set_surface_override_material(s, null)
	envelope.show()


func solid_local_aabb(slot: Slot) -> AABB:
	if slot == null or slot.kind != &"solid_accretion" or slot.markers.is_empty() or not slot.markers[0].visible:
		return AABB(Vector3.ZERO, Vector3.ZERO)
	return slot.local_envelope_aabb


func front(slot: Slot, pose: Transform3D, radius: float, arc: float, samples: Array) -> void:
	slot.root.global_transform = pose
	slot.root.scale = Vector3.ONE
	for i in SEGMENTS:
		slot.sections[i] = Vector2(float(samples[i].alive), clampf(samples[i].disturbed, 0.0, 1.0)) if i < samples.size() else Vector2(1, 0)
	slot.paint.set_shader_parameter("segment_count", mini(samples.size(), SEGMENTS))
	slot.paint.set_shader_parameter("segment_states", slot.sections)
	slot.paint.set_shader_parameter("erosion", -.035)
	slot.paint.set_shader_parameter("retreat", 0.0)
	if slot.kind == &"radial_wave":
		slot.body.realized(radius, .94, .52)
	else:
		if slot.body and slot.body.has_method("apply_segment_states"):
			var alive := PackedFloat32Array()
			var disturb := PackedFloat32Array()
			alive.resize(mini(samples.size(), SEGMENTS))
			disturb.resize(alive.size())
			for idx in alive.size():
				alive[idx] = float(samples[idx].alive)
				disturb[idx] = clampf(float(samples[idx].disturbed), 0.0, 1.0)
			slot.body.apply_segment_states(alive, disturb)
		slot.body.blade.visible = true
		slot.body.blade.scale = Vector3.ONE * radius
		slot.body.blade.set_blend_shape_value(slot.body.shape_indices.arc_open, arc)
		slot.body.blade.set_blend_shape_value(slot.body.shape_indices.unfold_root_to_tip, 0.0)
		slot.body.blade.set_blend_shape_value(slot.body.shape_indices.sweep_bend, 0.0)
		slot.paint.set_shader_parameter("windup_envelope", 0.0)
		slot.paint.set_shader_parameter("reveal", 1.035)


func pressure_launch(slot: Slot, pose: Transform3D, radius: float, arc: float, samples: Array, wind: Vector3) -> void:
	front(slot, pose, radius, arc, samples)
	slot.pressure_gain = clampf(wind.length() / 11.0, 0.0, 1.0)
	slot.pressure_radius = radius
	slot.pressure_elapsed = 0.0


func _advance_pressure(slot: Slot, dt: float) -> void:
	slot.pressure_elapsed += dt
	var progress := clampf(slot.pressure_elapsed / 0.30, 0.0, 1.0)
	slot.body.blade.scale = Vector3.ONE * slot.pressure_radius * lerpf(0.52, 1.0, progress)
	if progress >= 1.0:
		slot.body.blade.hide()
		slot.pressure_elapsed = -1.0


func bodies(_slot: Slot, _packet: Dictionary, _layout_key: String, _extent: float) -> void:
	pass


func filament(_slot: Slot, _packet: Dictionary) -> void:
	pass


func optics(slot: Slot, packet: Dictionary, tint: Color, radius: float) -> void:
	if slot.pass_effect == null or not is_instance_valid(_camera):
		return
	var at := slot.root.global_position
	slot.pass_effect.enabled = radius > 0.0 and not _camera.is_position_behind(at)
	if not slot.pass_effect.enabled:
		return
	var viewport := _camera.get_viewport().get_visible_rect().size
	var center := _camera.unproject_position(at)
	var pixels := center.distance_to(_camera.unproject_position(at + _camera.global_basis.x.normalized()))
	var dye := tint.srgb_to_linear()
	slot.optical[0] = center.x / viewport.x
	slot.optical[1] = center.y / viewport.y
	slot.optical[2] = pixels / viewport.y
	slot.optical[3] = radius
	slot.optical[4] = -_camera.to_local(at).z
	slot.optical[5] = _camera.near
	slot.optical[6] = _camera.far
	slot.optical[7] = packet.get("field_GM", 0.0)
	slot.optical[8] = packet.get("horizon_radius_m", 0.0)
	slot.optical[9] = packet.get("horizon_ratio", 0.0)
	slot.optical[10] = slot.age
	slot.optical[11] = 1.0
	slot.optical[12] = dye.r
	slot.optical[13] = dye.g
	slot.optical[14] = dye.b
	slot.optical[15] = radius if packet.has("delta_g_m_s2") else -1.0
	slot.optical[16] = packet.get("delta_g_m_s2", 0.0)
	slot.optical[17] = 0.0
	slot.pass_effect.submit(slot.optical)


func retire(owner := StringName(), owner_phenomenon_id := StringName(), owner_generation := -1) -> void:
	for slot in slots:
		if not slot.leased or slot.settled or slot.atom_state == &"transitioning":
			continue
		if not owner_phenomenon_id.is_empty() and slot.owner_phenomenon_id != owner_phenomenon_id:
			continue
		if owner_generation >= 0 and slot.owner_generation != owner_generation:
			continue
		if not owner.is_empty() and slot.owner != owner:
			continue
		_begin_slot_transition(slot, &"dissipate")


func advance(dt: float) -> void:
	for slot in slots:
		if not slot.leased:
			continue
		if slot.body_mount:
			var body: Node3D = slot.body_mount.get_ref()
			if not is_instance_valid(body) or not body.is_inside_tree() or not body.visible:
				_release(slot)
				continue
			slot.root.global_transform = body.global_transform
		slot.age += dt
		if slot.kind == &"solid_accretion" and slot.load_ratio > 0.0:
			slot.load_ratio = move_toward(slot.load_ratio, 0.0, dt * 3.0)
			for sm: ShaderMaterial in slot.active_ice_materials:
				if is_instance_valid(sm):
					sm.set_shader_parameter("load_stress_ratio", slot.load_ratio)
		if slot.kind == &"arc_front" and slot.pressure_elapsed >= 0.0:
			_advance_pressure(slot, dt)
		if slot.paint:
			slot.paint.set_shader_parameter("art_clock", slot.age)
			if slot.kind == &"arc_front" and not slot.guides.is_empty():
				var wash := slot.guides[0].material_override as ShaderMaterial
				if wash:
					wash.set_shader_parameter("clock", slot.age)
		elif slot.kind == &"open_veil":
			slot.body.advance(dt)
		elif slot.kind == &"core_orb" and slot.root.visible:
			slot.body._process(dt)

		if slot.atom_state == &"transitioning":
			slot.transition_elapsed += dt
			var t := clampf(slot.transition_elapsed / maxf(0.001, slot.transition_duration), 0.0, 1.0)
			match slot.kind:
				&"arc_front", &"radial_wave":
					if slot.paint:
						slot.paint.set_shader_parameter("erosion", lerpf(-0.035, 1.055, t))
						slot.paint.set_shader_parameter("retreat", smoothstep(0.0, 1.0, t))
					if slot.kind == &"arc_front" and not slot.guides.is_empty():
						var wash := slot.guides[0].material_override as ShaderMaterial
						if wash:
							wash.set_shader_parameter("tail", 1.0 - t)
				&"branch_filament":
					if slot.marker_paint:
						var col := slot.marker_paint.albedo_color
						col.a = 0.67 * (1.0 - t)
						slot.marker_paint.albedo_color = col
						slot.marker_paint.emission_energy_multiplier = 0.72 * (1.0 - t)
				&"optical_lens":
					if slot.pass_effect and slot.optical.size() > 11:
						slot.optical[11] = 1.0 - t
						slot.pass_effect.submit(slot.optical)
				&"core_orb":
					if not slot.last_compression_state.is_empty():
						var faded := slot.last_compression_state.duplicate()
						faded.compaction_progress = float(faded.get("compaction_progress", 0.0)) * (1.0 - t)
						faded.radiative_power_W = float(faded.get("radiative_power_W", 0.0)) * (1.0 - t)
						slot.body.set_compression_state(faded)
			if t >= 1.0:
				_release(slot)


func _release(slot: Slot) -> void:
	slot.body_mount = null
	slot.leased = false
	slot.settled = false
	slot.atom_state = &"idle"
	slot.captured_visual = {}
	slot.active_ice_materials.clear()
	slot.last_compression_state.clear()
	slot.transition_elapsed = 0.0
	slot.transition_duration = 0.0
	slot.key = &""
	slot.owner = &""
	slot.owner_phenomenon_id = &""
	slot.owner_generation = 0
	slot.world_id = &""
	slot.world_generation = 0
	slot.load_ratio = 0.0
	slot.root.scale = Vector3.ONE
	slot.root.hide()
	if slot.pass_effect:
		slot.pass_effect.enabled = false
	if slot.kind == &"fluid_arch" and slot.stream:
		slot.stream.clear_stream()
	elif slot.kind == &"core_orb":
		slot.body.set_compression_state({})
	for emitter in slot.particles:
		if is_instance_valid(emitter):
			emitter.emitting = false
	slot.lease_generation += 1


func shutdown() -> void:
	if is_instance_valid(_camera) and _camera.compositor == _compositor and _compositor:
		_camera.compositor = _prior
	for slot in slots:
		if slot.pass_effect:
			slot.pass_effect.enabled = false
	slots.clear()
	_compositor = null
	_prior = null
