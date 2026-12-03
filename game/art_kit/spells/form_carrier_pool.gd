extends RefCounted
## Fixed carrier leases. Each slot owns its mutable paint and shader buffers.
const Arc = preload("res://art_kit/families/F03_arc_blade/F03_arc_blade.tscn")
const Wave = preload("res://art_kit/families/F04_wave/F04_wave.tscn")
const Floe = preload("res://art_kit/families/F11_ice_pillar/F11_ice_pillar.tscn")
const Core = preload("res://art_kit/families/F01_core/F01_core.tscn")
const Veil = preload("res://art_kit/families/F08_open_veil/F08_open_veil.tscn")
const FieldPass = preload("res://art_kit/atoms_v0_4/optical_field_lens/field_pass.gd")
const Layout = preload("res://art_kit/families/F10_array/layout.gd")
const Media = preload("medium_material_library.gd")
const WakeShader = preload("crescent_wash.gdshader")

const CAPACITY := {
	&"arc_front":4, &"radial_wave":4, &"body_cluster":6, &"surface_sheet":6,
	&"core_orb":4, &"open_veil":4, &"branch_filament":4, &"optical_lens":8,
}
const SEGMENTS := 16

class Slot:
	var key: StringName
	var owner: StringName
	var kind: StringName
	var root: Node3D
	var body: Node3D
	var paint: ShaderMaterial
	var marker_paint: StandardMaterial3D
	var markers: Array[MeshInstance3D] = []
	var guides: Array[MeshInstance3D] = []
	var sections := PackedVector2Array()
	var pass_effect: CompositorEffect
	var optical := PackedFloat32Array()
	var leased := false
	var settled := false
	var tail_s := -1.0
	var tail_scale := Vector3.ONE
	var age := 0.0

var units: Dictionary
var slots: Array[Slot] = []
var pool_misses := 0
var allocated_slots := 0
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
	units = {"unit_guide_ring":ring, "unit_umbrella_disc":disc, "unit_crescent_wake":tool.commit(), "unit_filament":beam}
	units.make_read_only()


func _build_slot(host: Node3D, kind: StringName, index: int) -> void:
	var slot := Slot.new()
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
			slot.body.configure({"form":"wide_crescent", "launch_voice":false, "weight":0.0, "distortion":.005}, .5, .7)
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
	slots.append(slot)
	allocated_slots += 1


func _mesh(parent: Node3D, mesh: Mesh) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance


func find(key: StringName, sheet_at: Variant = null) -> Slot:
	for slot in slots:
		if slot.leased and slot.key == key and slot.tail_s < 0.0 and not slot.settled:
			if slot.kind == &"surface_sheet" and sheet_at is Vector3 and not slot.root.global_position.is_equal_approx(sheet_at):
				continue
			return slot
	return null


func borrow(kind: StringName, key: StringName, owner: StringName, at: Vector3) -> Slot:
	var existing := find(key, at)
	if existing:
		return existing
	var candidate: Slot
	for slot in slots:
		if slot.kind != kind:
			continue
		if slot.settled and slot.root.global_position.is_equal_approx(at):
			candidate = slot
			break
		if not slot.leased and candidate == null:
			candidate = slot
	if candidate == null:
		pool_misses += 1
		return null
	candidate.leased = true
	candidate.settled = false
	candidate.key = key
	candidate.owner = owner
	candidate.tail_s = -1.0
	candidate.age = 0.0
	candidate.root.global_transform = Transform3D(Basis.IDENTITY, at)
	candidate.root.show()
	return candidate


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
		slot.marker_paint.albedo_color = Color(medium.dye, .67)
		slot.marker_paint.emission = medium.core
		slot.marker_paint.emission_energy_multiplier = .72
	if slot.kind == &"arc_front":
		var wash: ShaderMaterial = slot.guides[0].material_override
		wash.set_shader_parameter("gas_map", medium.atlas)
		wash.set_shader_parameter("dye", medium.dye)
		wash.set_shader_parameter("rim_dye", medium.core)
	elif slot.kind == &"open_veil":
		slot.body.silk_material.set_shader_parameter("silk_dye", medium.dye)
		slot.body.silk_material.set_shader_parameter("selvage", medium.core)
	elif slot.kind == &"core_orb":
		slot.body.materials[0].set_shader_parameter("umbra_color", medium.shade)
		slot.body.materials[0].set_shader_parameter("corona_color", medium.core)
		slot.body.limb.material_override.set_shader_parameter("silver", medium.core)


func front(slot: Slot, pose: Transform3D, radius: float, arc: float, samples: Array) -> void:
	slot.root.global_transform = pose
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
	var heading: Vector3 = (packet.aim - packet.locus).slide(Vector3.UP).normalized()
	var rotation := Basis.looking_at(heading if not heading.is_zero_approx() else Vector3.FORWARD)
	var count := mini(packet.bodies.size(), SEGMENTS)
	for i in SEGMENTS:
		slot.markers[i].visible = i < count
		slot.guides[i].visible = i < count and packet.phase in ["windup", "held", "active", "guided", "forming"]
		if i < count:
			slot.markers[i].global_position = packet.bodies[i] - Vector3.UP * .16
			slot.markers[i].scale = Vector3(.58, 1.0, .58)
			slot.guides[i].position = rotation * Layout.offset(layout_key, i, count, slot.age, extent, .22, .30)
			slot.guides[i].scale = Vector3(.38, .7, .38)


func filament(slot: Slot, packet: Dictionary) -> void:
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


func retire(owner := StringName()) -> void:
	for slot in slots:
		if not slot.leased or slot.settled or slot.tail_s >= 0.0 or (not owner.is_empty() and slot.owner != owner):
			continue
		if slot.kind == &"surface_sheet" and slot.body.phase_fraction > 0.0:
			slot.settled = true
		else:
			slot.tail_scale = slot.root.scale
			slot.tail_s = .46
			if slot.pass_effect:
				slot.pass_effect.enabled = false


func advance(dt: float) -> void:
	for slot in slots:
		if not slot.leased:
			continue
		slot.age += dt
		if slot.kind == &"surface_sheet":
			slot.body.advance_sheet(dt)
		elif slot.paint:
			slot.paint.set_shader_parameter("art_clock", slot.age)
		elif slot.kind == &"open_veil":
			slot.body.advance(dt)
		elif slot.kind == &"core_orb":
			slot.body.advance(dt)
		if slot.tail_s >= 0.0:
			slot.tail_s -= dt
			slot.root.scale = slot.tail_scale * maxf(.001, smoothstep(0.0, .46, slot.tail_s))
			if slot.tail_s <= 0.0:
				_release(slot)


func _release(slot: Slot) -> void:
	slot.leased = false
	slot.settled = false
	slot.key = &""
	slot.owner = &""
	slot.root.hide()
	if slot.pass_effect:
		slot.pass_effect.enabled = false
	if slot.kind == &"surface_sheet":
		slot.body.reset_waterline_sheet()


func shutdown() -> void:
	if is_instance_valid(_camera) and _camera.compositor == _compositor and _compositor:
		_camera.compositor = _prior
	for slot in slots:
		if slot.pass_effect: slot.pass_effect.enabled = false
	slots.clear()
	_compositor = null
	_prior = null
