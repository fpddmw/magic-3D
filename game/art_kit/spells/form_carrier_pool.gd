extends RefCounted
## Fixed carrier leases with lease_id + lease_generation isolation (P0-T04),
## phenomenon_id/world_id concurrency (P0-T01/T03), and the 5-interface
## bind / sample / capture_visual / transition / settle lifecycle (zero 0.46s scale shrink).
const Arc = preload("res://art_kit/families/F03_arc_blade/F03_arc_blade.tscn")
const Wave = preload("res://art_kit/families/F04_wave/F04_wave.tscn")
const Floe = preload("res://art_kit/families/F11_ice_pillar/F11_ice_pillar.tscn")
const Core = preload("res://art_kit/families/F01_core/F01_core.tscn")
const Veil = preload("res://art_kit/families/F08_open_veil/F08_open_veil.tscn")
const FieldPass = preload("res://art_kit/atoms_v0_4/optical_field_lens/field_pass.gd")
const Layout = preload("res://art_kit/families/F10_array/layout.gd")
const Media = preload("medium_material_library.gd")
const WakeShader = preload("crescent_wash.gdshader")

# Total pre-warmed slots == 40 (4+4+5+6+4+4+4+6+3 = 40).
const CAPACITY := {
	&"arc_front": 4, &"radial_wave": 4, &"body_cluster": 5, &"surface_sheet": 6,
	&"core_orb": 4, &"open_veil": 4, &"branch_filament": 4, &"optical_lens": 6,
	&"solid_accretion": 3,
}
const SEGMENTS := 16

class Slot:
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
	var paint: ShaderMaterial
	var marker_paint: StandardMaterial3D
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
	var ring := TorusMesh.new()
	ring.inner_radius = .466
	ring.outer_radius = .5
	ring.rings = 24
	ring.ring_segments = 20
	var disc := BoxMesh.new()
	disc.size = Vector3.ONE
	var beam := CylinderMesh.new()
	beam.top_radius = .5
	beam.bottom_radius = .5
	beam.height = 1.0
	beam.radial_segments = 6
	beam.rings = 1
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in 24:
		var a := float(index) / 24.0
		var b := float(index + 1) / 24.0
		for uv in [Vector2(a, 0), Vector2(a, 1), Vector2(b, 1), Vector2(a, 0), Vector2(b, 1), Vector2(b, 0)]:
			var x: float = uv.x - .5
			tool.set_uv(uv)
			tool.add_vertex(Vector3(x, .12 * sin(uv.y * PI), .6 * x * x + uv.y))
	units = {"unit_guide_ring": ring, "unit_umbrella_disc": disc, "unit_crescent_wake": tool.commit(), "unit_filament": beam}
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
			slot.body.configure({"form": "wide_crescent", "launch_voice": false, "weight": 0.0, "distortion": .005}, .5, .7)
			var wake := _mesh(slot.root, units.unit_crescent_wake)
			var material := ShaderMaterial.new()
			material.shader = WakeShader
			wake.material_override = material
			slot.guides.append(wake)
			slot.sections.resize(SEGMENTS)
		&"radial_wave":
			slot.body = Wave.instantiate()
			slot.root.add_child(slot.body)
			slot.sections.resize(SEGMENTS)
		&"surface_sheet":
			slot.body = Floe.instantiate()
			slot.body.surface = Media.Ice
			slot.body.form = "FrozenPanel"
			slot.root.add_child(slot.body)
		&"core_orb":
			slot.body = Core.instantiate()
			slot.root.add_child(slot.body)
			slot.body.set_eclipse_presentation(Color("#120b20"), Color("#d2e2ff"), 2.2)
			slot.body.limb.get_child(0).light_energy = 0.0
		&"open_veil":
			slot.body = Veil.instantiate()
			slot.root.add_child(slot.body)
		&"body_cluster", &"branch_filament":
			slot.marker_paint = StandardMaterial3D.new()
			slot.marker_paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			slot.marker_paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			slot.marker_paint.emission_enabled = true
			for i in SEGMENTS:
				var shape: Mesh = units.unit_filament if kind == &"branch_filament" else units.unit_guide_ring
				var marker := _mesh(slot.root, shape)
				marker.material_override = slot.marker_paint
				slot.markers.append(marker)
				if kind == &"body_cluster":
					var guide := _mesh(slot.root, units.unit_guide_ring)
					guide.material_override = slot.marker_paint
					slot.guides.append(guide)
		&"solid_accretion":
			slot.marker_paint = StandardMaterial3D.new()
			slot.marker_paint.roughness = 0.36
			slot.marker_paint.albedo_color = Color("#d2fafd")
			var envelope := _mesh(slot.root, units.unit_umbrella_disc)
			envelope.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			envelope.material_override = slot.marker_paint
			slot.markers.append(envelope)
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
			if slot.world_id == world_id and (key.is_empty() or slot.key == key):
				return slot
			continue
		if slot.key != key:
			continue
		if not owner_phenomenon_id.is_empty() and not slot.owner_phenomenon_id.is_empty() \
				and slot.owner_phenomenon_id != owner_phenomenon_id and not slot.settled:
			continue
		if slot.settled and not (slot.kind == &"surface_sheet" and sheet_at is Vector3 \
				and slot.root.global_position.is_equal_approx(sheet_at)):
			continue
		if slot.kind == &"surface_sheet" and sheet_at is Vector3 and not slot.root.global_position.is_equal_approx(sheet_at):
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
		if slot.settled and slot.kind == &"surface_sheet" and slot.root.global_position.is_equal_approx(at):
			candidate = slot
			break
		if not slot.leased and candidate == null:
			candidate = slot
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
	elif slot.kind == &"solid_accretion" and not slot.markers.is_empty():
		slot.markers[0].position = Vector3.ZERO
		slot.markers[0].scale = Vector3.ONE * 0.001
		slot.markers[0].hide()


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
		&"surface_sheet":
			if readout_kind == &"phase_fraction":
				slot.root.global_position = packet.bed
				var waterline_h := float(packet.footprint.y) * 0.85
				if packet.has("waterline_y"):
					waterline_h = maxf(0.001, float(packet.waterline_y) - float(packet.bed.y))
				slot.body.install_waterline_sheet(packet.footprint, waterline_h)
				slot.body.set_phase_fraction(packet.fraction)
				slot.body.visible = not bool(packet.get("subgrid_spatial", false))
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
			var at: Vector3 = packet.get("position", slot.root.global_position)
			slot.root.global_position = at
			var absorption := float(packet.get("horizon_closure", 0.0))
			var size := float(packet.get("radius_m", 0.5)) * float(packet.get("compaction_progress", 0.0)) * (1.0 - absorption)
			slot.root.visible = size > 0.0
			slot.body.scale = Vector3.ONE * maxf(.001, size)
		&"optical_lens":
			var l_at: Vector3 = packet.get("center", packet.get("position", slot.root.global_position))
			slot.root.global_position = l_at
			optics(slot, packet, medium.core, float(extra.get("radius_m", packet.get("radius_m", 1.5))))
		&"solid_accretion":
			solid_envelope(slot, packet, medium)
	return true


## Five-Interface Step 3: capture_visual
func capture_visual(target: Variant) -> Dictionary:
	var slot: Slot = target as Slot if target is Slot else validate_lease(target if target is Dictionary else {})
	if slot == null:
		return {}
	return {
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
	if slot.kind == &"surface_sheet" and slot.body.phase_fraction > 0.0 and exit_mode != &"melt_clear":
		slot.settled = true
		slot.atom_state = &"world_settled"
		return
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
		&"core_orb":
			slot.body.begin(5, slot.transition_duration)
		&"body_cluster":
			# C09 custody release: hide guide rings immediately, fade control tether markers cleanly without scaling root.
			for guide in slot.guides:
				guide.hide()


## Five-Interface Step 5: settle
func settle_lease(token: Dictionary) -> bool:
	var slot := validate_lease(token)
	if slot == null:
		return false
	_release(slot)
	return true


func has_sheet_at(at: Vector3) -> bool:
	for slot in slots:
		if slot.kind == &"surface_sheet" and slot.leased and slot.root.global_position.is_equal_approx(at):
			return true
	return false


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
	if slot.kind == &"arc_front":
		var wash: ShaderMaterial = slot.guides[0].material_override
		wash.set_shader_parameter("gas_map", medium.atlas)
		wash.set_shader_parameter("dye", medium.dye)
		wash.set_shader_parameter("rim_dye", medium.core)
		wash.set_shader_parameter("tail", 1.0)
	elif slot.kind == &"open_veil":
		slot.body.silk_material.set_shader_parameter("silk_dye", medium.dye)
		slot.body.silk_material.set_shader_parameter("selvage", medium.core)
	elif slot.kind == &"core_orb":
		slot.body.materials[0].set_shader_parameter("umbra_color", medium.shade)
		slot.body.materials[0].set_shader_parameter("corona_color", medium.core)
		slot.body.limb.material_override.set_shader_parameter("silver", medium.core)


func solid_envelope(slot: Slot, packet: Dictionary, medium: Dictionary) -> void:
	if slot.markers.is_empty():
		return
	paint(slot, medium)
	var pose: Transform3D = packet.get("pose", Transform3D(Basis.IDENTITY, packet.get("base_position", slot.root.global_position)))
	slot.root.global_transform = pose
	slot.root.scale = Vector3.ONE
	var env_mesh := slot.markers[0]
	var mass_mg := int(packet.get("mass_mg", 0))
	if mass_mg <= 0:
		env_mesh.hide()
		return
	var env_min: Vector3 = packet.get("envelope_min", Vector3.ZERO)
	var env_max: Vector3 = packet.get("envelope_max", Vector3.ZERO)
	var span := (env_max - env_min).abs()
	var center := (env_min + env_max) * 0.5
	env_mesh.position = center
	env_mesh.scale = Vector3(maxf(0.0005, span.x), maxf(0.0005, span.y), maxf(0.0005, span.z))
	env_mesh.show()


func solid_local_aabb(slot: Slot) -> AABB:
	if slot == null or slot.kind != &"solid_accretion" or slot.markers.is_empty() or not slot.markers[0].visible:
		return AABB(Vector3.ZERO, Vector3.ZERO)
	var m := slot.markers[0]
	return AABB(m.position - m.scale * 0.5, m.scale)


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
		slot.body.blade.visible = true
		slot.body.blade.scale = Vector3.ONE * radius
		slot.body.blade.set_blend_shape_value(slot.body.shape_indices.arc_open, arc)
		slot.body.blade.set_blend_shape_value(slot.body.shape_indices.unfold_root_to_tip, 0.0)
		slot.body.blade.set_blend_shape_value(slot.body.shape_indices.sweep_bend, 0.0)
		slot.paint.set_shader_parameter("windup_envelope", 0.0)
		slot.paint.set_shader_parameter("reveal", 1.035)
		slot.guides[0].scale = Vector3.ONE * radius * 2.0


func bodies(slot: Slot, packet: Dictionary, layout_key: String, extent: float) -> void:
	slot.root.global_position = packet.locus
	slot.root.scale = Vector3.ONE
	var heading: Vector3 = (packet.aim - packet.locus).slide(Vector3.UP).normalized()
	var rotation := Basis.looking_at(heading if not heading.is_zero_approx() else Vector3.FORWARD)
	var count := mini(packet.bodies.size(), SEGMENTS)
	for i in SEGMENTS:
		slot.markers[i].visible = i < count
		slot.guides[i].visible = i < count and packet.phase in ["windup", "held", "active", "guided", "forming", "acquire", "hover"]
		if i < count:
			slot.markers[i].global_position = packet.bodies[i] - Vector3.UP * .16
			slot.markers[i].scale = Vector3(.58, 1.0, .58)
			slot.guides[i].position = rotation * Layout.offset(layout_key, i, count, slot.age, extent, .22, .30)
			slot.guides[i].scale = Vector3(.38, .7, .38)


func filament(slot: Slot, packet: Dictionary) -> void:
	slot.root.scale = Vector3.ONE
	var first: Variant = null
	var used := 0
	for edge in packet.route:
		if used >= slot.markers.size():
			break
		var a: Variant = null
		var b: Variant = null
		if edge is Dictionary:
			a = packet.nodes.get(edge.get("from"))
			b = packet.nodes.get(edge.get("to"))
		elif edge is Array and edge.size() == 2:
			a = packet.nodes.get(edge[0])
			b = packet.nodes.get(edge[1])
		elif edge is String or edge is StringName:
			a = first
			b = packet.nodes.get(edge)
			first = b
		if a is Dictionary: a = a.get("position")
		if b is Dictionary: b = b.get("position")
		if not a is Vector3 or not b is Vector3 or a.is_equal_approx(b):
			continue
		var line := slot.markers[used]
		var direction: Vector3 = b - a
		var axis := direction.normalized()
		line.global_position = a.lerp(b, .5)
		line.global_basis = Basis(Quaternion(Vector3.UP, axis)).scaled(Vector3(.055, direction.length(), .055))
		line.show()
		used += 1
	for i in range(used, slot.markers.size()):
		slot.markers[i].hide()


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
		slot.age += dt
		if slot.kind == &"surface_sheet":
			slot.body.advance_sheet(dt)
			if slot.atom_state == &"transitioning" or (slot.body.phase_fraction <= 0.0 and slot.body.sheet_fill <= 0.002 and slot.age > 0.05):
				if slot.body.phase_fraction <= 0.0 and slot.body.sheet_fill <= 0.002:
					_release(slot)
					continue
		elif slot.paint:
			slot.paint.set_shader_parameter("art_clock", slot.age)
			if slot.kind == &"arc_front" and not slot.guides.is_empty():
				var wash := slot.guides[0].material_override as ShaderMaterial
				if wash:
					wash.set_shader_parameter("clock", slot.age)
		elif slot.kind == &"open_veil":
			slot.body.advance(dt)
		elif slot.kind == &"core_orb":
			slot.body.advance(dt)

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
				&"body_cluster", &"branch_filament":
					if slot.marker_paint:
						var col := slot.marker_paint.albedo_color
						col.a = 0.67 * (1.0 - t)
						slot.marker_paint.albedo_color = col
						slot.marker_paint.emission_energy_multiplier = 0.72 * (1.0 - t)
				&"optical_lens":
					if slot.pass_effect and slot.optical.size() > 11:
						slot.optical[11] = 1.0 - t
						slot.pass_effect.submit(slot.optical)
				&"surface_sheet":
					slot.body.set_phase_fraction(0.0)
			if t >= 1.0:
				_release(slot)


func _release(slot: Slot) -> void:
	slot.leased = false
	slot.settled = false
	slot.atom_state = &"idle"
	slot.captured_visual = {}
	slot.transition_elapsed = 0.0
	slot.transition_duration = 0.0
	slot.key = &""
	slot.owner = &""
	slot.owner_phenomenon_id = &""
	slot.owner_generation = 0
	slot.world_id = &""
	slot.world_generation = 0
	slot.root.scale = Vector3.ONE
	slot.root.hide()
	if slot.pass_effect:
		slot.pass_effect.enabled = false
	if slot.kind == &"surface_sheet":
		slot.body.visible = true
		slot.body.reset_waterline_sheet()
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
