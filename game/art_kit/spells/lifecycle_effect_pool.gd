extends RefCounted
## Transients have fixed leases and retire on the stage clock.
const Assets = preload("spell_atom_assets.gd")
const Palette = preload("spell_palette.gd")
const Fluid = preload("spell_fluid_volume.gdshader")
const DecalShader = preload("spell_ground_decal.gdshader")
const Sigil = preload("sigil_guides.gdshader")
const Umbra = preload("umbra_projection.gdshader")
const RingAtlas = preload("textures/fluid_ring_8x8.png")

const COUNTS := {&"fluid":48, &"mark":48, &"guide":16, &"umbra":8, &"spark":16, &"radiation":8}
# Family nodes that support repeated activation without creating descendants.
const REUSABLE_ATOMS := {&"birth":6, &"dust_ring":10, &"steam":6}

class Slot:
	var node: Node3D
	var paint: ShaderMaterial
	var kind: StringName
	var source: StringName
	var key: StringName
	var particles: Array[GPUParticles3D] = []
	var age := 0.0
	var duration := 0.0
	var fade := 1.0
	var active := false
	var epoch := 0

var slots: Array[Slot] = []
var allocated_slots := 0
var pool_misses := 0
var _epoch := 0


func warmup(host: Node3D, units: Dictionary) -> void:
	if not slots.is_empty():
		return
	var card := QuadMesh.new()
	card.size = Vector2.ONE
	var chip := PrismMesh.new()
	chip.size = Vector3(.11, .035, .042)
	for kind in COUNTS:
		for index in COUNTS[kind]:
			var node: Node3D
			var material: ShaderMaterial
			match kind:
				&"fluid", &"mark", &"guide", &"umbra":
					var mesh := MeshInstance3D.new()
					mesh.mesh = card if kind == &"fluid" else (units.unit_guide_ring if kind == &"guide" else units.unit_umbrella_disc)
					mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					material = ShaderMaterial.new()
					match kind:
						&"fluid": material.shader = Fluid
						&"mark": material.shader = DecalShader
						&"guide": material.shader = Sigil
						&"umbra":
							material.shader = Umbra
							material.set_shader_parameter("mist_ring", RingAtlas)
					mesh.material_override = material
					node = mesh
				&"radiation":
					var lamp := OmniLight3D.new()
					lamp.shadow_enabled = false
					node = lamp
				&"spark":
					var sparks := GPUParticles3D.new()
					var motion := ParticleProcessMaterial.new()
					motion.direction = Vector3.UP
					motion.spread = 60.0
					motion.initial_velocity_min = 1.5
					motion.initial_velocity_max = 4.8
					motion.gravity = Vector3.DOWN * 8.0
					sparks.process_material = motion
					var paint := StandardMaterial3D.new()
					paint.vertex_color_use_as_albedo = true
					paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
					sparks.material_override = paint
					sparks.draw_pass_1 = chip
					sparks.amount = 18
					sparks.one_shot = true
					sparks.explosiveness = .92
					sparks.lifetime = .48
					node = sparks
			_register(host, kind, node, material, index)
	for kind in REUSABLE_ATOMS:
		var scene := Assets.resolve(Assets.SCENES.get(String(kind), ""))
		if not scene:
			continue
		for index in REUSABLE_ATOMS[kind]:
			var atom := scene.instantiate() as Node3D
			if kind == &"birth":
				atom.autoplay = false
				atom.ground_kick = null
			elif kind == &"dust_ring":
				atom.autoplay = false
				atom.free_on_finish = false
			elif kind == &"steam" and atom.finished.is_connected(atom.queue_free):
				atom.finished.disconnect(atom.queue_free)
			_register(host, kind, atom, null, index)


func _register(host: Node3D, kind: StringName, node: Node3D, material: ShaderMaterial, index: int) -> void:
	var slot := Slot.new()
	slot.kind = kind
	slot.node = node
	slot.paint = material
	node.name = "%s_%d" % [kind, index]
	node.process_mode = Node.PROCESS_MODE_DISABLED
	node.hide()
	host.add_child(node)
	slot.particles.assign(node.find_children("*", "GPUParticles3D", true, false))
	if node is GPUParticles3D:
		slot.particles.append(node)
	for emitter in slot.particles:
		emitter.emitting = false
	slots.append(slot)
	allocated_slots += 1


func _lease(kind: StringName, at: Vector3, seconds: float, source := StringName(), key := StringName()) -> Slot:
	var available: Slot
	for slot in slots:
		if slot.kind != kind:
			continue
		if slot.active and slot.epoch == _epoch and not key.is_empty() and slot.key == key and slot.source == source:
			slot.node.global_position = at
			if slot.duration != seconds or seconds > 0.0:
				slot.age = 0.0
				slot.duration = seconds
			return slot
		if not slot.active and available == null:
			available = slot
	if available == null:
		pool_misses += 1
		return null
	available.active = true
	available.epoch = _epoch
	available.age = 0.0
	available.duration = seconds
	available.source = source
	available.key = key
	available.fade = 1.0
	available.node.global_transform = Transform3D(Basis.IDENTITY, at)
	available.node.show()
	return available


func begin_cast() -> void:
	_epoch += 1


func fluid(at: Vector3, width: float, medium: Dictionary, motion: int, seconds: float) -> void:
	var slot := _lease(&"fluid", at, seconds)
	if slot == null:
		return
	var normal := Vector3(.0, .78, .62).normalized()
	slot.node.global_basis = Basis.looking_at(-normal, Vector3.UP).scaled(Vector3(width, width * .72, 1.0))
	slot.paint.set_shader_parameter("density_atlas", medium.atlas)
	slot.paint.set_shader_parameter("family_color", medium.dye)
	slot.paint.set_shader_parameter("motion_signature", motion)
	slot.paint.set_shader_parameter("density_gain", 1.05)
	slot.paint.set_shader_parameter("hdr_gain", 1.4)
	slot.paint.set_shader_parameter("frame_index", 0.0)
	slot.paint.set_shader_parameter("frame_blend", 0.0)
	slot.paint.set_shader_parameter("motion_phase", 0.0)


func mark(at: Vector3, width: float, medium: Dictionary, strength: float) -> void:
	var slot := _lease(&"mark", at + Vector3.UP * .025, 26.0)
	if slot == null:
		return
	slot.node.scale = Vector3(width, .18, width)
	slot.paint.set_shader_parameter("world_to_decal", slot.node.global_transform.affine_inverse())
	slot.paint.set_shader_parameter("pigment", Palette.mark(medium.mark_kind))
	slot.paint.set_shader_parameter("mark_kind", medium.mark_kind)
	slot.paint.set_shader_parameter("strength", strength)
	slot.fade = strength


func guide(source: StringName, at: Vector3, width: float, medium: Dictionary, motion: int,
		progress: float, umbra: bool) -> void:
	var slot := _lease(&"umbra" if umbra else &"guide", at + Vector3.UP * .024, -1.0, source, &"cast_floor")
	if slot == null:
		return
	slot.node.scale = Vector3(width, .16 if umbra else 1.0, width)
	slot.paint.set_shader_parameter("tint", medium.dye)
	slot.paint.set_shader_parameter("hdr", 1.65)
	slot.paint.set_shader_parameter("reveal", progress)
	if umbra:
		slot.paint.set_shader_parameter("sharp", medium.core)
		slot.paint.set_shader_parameter("umbra", medium.shade)
		slot.paint.set_shader_parameter("size_m", slot.node.scale)
		slot.paint.set_shader_parameter("strength", 1.0)
	else:
		slot.paint.set_shader_parameter("motion", motion)


## Effects with self-deleting or allocating scripts are projected onto a
## reusable fluid, spark or decal instead of invoking the external script.
func atom(kind: StringName, at: Vector3, normal: Vector3, medium: Dictionary, size: float) -> void:
	if REUSABLE_ATOMS.has(kind):
		var slot := _lease(kind, at, 1.35 if kind == &"steam" else 1.05)
		if slot == null:
			return
		if kind == &"birth":
			slot.node.elapsed = -1.0
			slot.node.sample(0.0)
		elif kind == &"dust_ring":
			slot.node.realized(size, 1.0)
			slot.node.fire()
		else:
			for emitter in slot.particles:
				emitter.restart()
		return
	if kind in [&"fissure", &"scorch", &"load_cracks", &"irregular_cavity"]:
		mark(at, size, medium, .86)
	elif kind in [&"infall_stream", &"pressure_dissipate", &"comminution", &"byproducts"]:
		fluid(at, size, medium, 0 if kind == &"infall_stream" else 1, .85)
	else:
		var spark := _lease(&"spark", at, .58)
		if spark == null:
			return
		var emitter := spark.node as GPUParticles3D
		var motion := emitter.process_material as ParticleProcessMaterial
		motion.direction = normal
		motion.color = medium.core
		emitter.restart()


func radiation(source: StringName, at: Vector3, radius: float, color: Color, energy: float, seconds := -1.0) -> void:
	var slot := _lease(&"radiation", at, seconds, source, &"light")
	if slot == null:
		return
	var light := slot.node as OmniLight3D
	light.light_color = color
	light.omni_range = radius
	light.light_energy = energy
	light.visible = energy > 0.0
	slot.fade = energy


func retire(source := StringName()) -> void:
	for slot in slots:
		if slot.active and slot.epoch == _epoch and slot.duration < 0.0 and (source.is_empty() or slot.source == source):
			slot.age = 0.0
			slot.duration = .45


func advance(dt: float) -> void:
	for slot in slots:
		if not slot.active:
			continue
		slot.age += dt
		var remaining := 1.0 if slot.duration <= 0.0 else clampf(1.0 - slot.age / slot.duration, 0.0, 1.0)
		match slot.kind:
			&"fluid":
				var frame := minf(62.999, 63.0 * (1.0 - remaining))
				slot.paint.set_shader_parameter("frame_index", floorf(frame))
				slot.paint.set_shader_parameter("frame_blend", fposmod(frame, 1.0))
				slot.paint.set_shader_parameter("motion_phase", slot.age)
				slot.paint.set_shader_parameter("density_gain", smoothstep(0.0, .45, remaining))
			&"mark":
				slot.paint.set_shader_parameter("strength", slot.fade * smoothstep(0.0, .15, remaining))
			&"guide", &"umbra":
				if slot.duration > 0.0:
					slot.paint.set_shader_parameter("reveal", remaining)
			&"radiation":
				if slot.duration > 0.0:
					slot.node.light_energy = slot.fade * remaining
			&"birth":
				_sample_birth(slot, minf(1.05, slot.age))
		if slot.duration >= 0.0 and slot.age >= slot.duration:
			_release(slot)


func _release(slot: Slot) -> void:
	slot.active = false
	slot.source = &""
	slot.key = &""
	slot.node.hide()
	if slot.kind == &"birth":
		_sample_birth(slot, 1.05)
	for emitter in slot.particles:
		emitter.emitting = false


func _sample_birth(slot: Slot, seconds: float) -> void:
	# The stage owns playback. Skip the imported effect's standalone audio trigger.
	if slot.node.elapsed < slot.node.RELEASE and seconds >= slot.node.RELEASE:
		slot.node.elapsed = slot.node.RELEASE
	slot.node.sample(seconds)
