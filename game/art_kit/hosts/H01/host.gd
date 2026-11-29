extends RigidBody3D
const HERE = "res://art_kit/hosts/H01/"
const MASK = preload("res://art_kit/families/F03_arc_blade/textures/erosion_mask.png")
var kind: Dictionary
var surface: MeshInstance3D
var overlay := ShaderMaterial.new()
const MOUNT = preload("res://art_kit/effects/mount.gd")
var atoms: Dictionary
var voice := AudioStreamPlayer3D.new()
var tone: AudioStream
var control_state := "world"
var controller: WeakRef
var play_stress_audio := true
var unloading := -1.
var shed_point := Vector3.ZERO
var last_load := 0.
var contact_count := 0
var lift_y := 0.
var lifted := false
var support_hit: Dictionary
var ground_marks := 0
var clock := 0.
var last_sound := -2.
var impact_speed := 0.


func build(definition: Dictionary, audible := true) -> void:
	kind = definition
	mass = kind.mass_kg
	var art = load(HERE + "models/" + kind.id + ".glb").instantiate()
	add_child(art)
	surface = art.find_children("*", "MeshInstance3D", true, false)[0]
	surface.layers = 4
	var collider := CollisionShape3D.new()
	collider.shape = surface.mesh.create_convex_shape(true, true)
	add_child(collider)
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 8
	physics_material_override = PhysicsMaterial.new()
	physics_material_override.friction = .69
	physics_material_override.bounce = .12
	overlay.shader = preload(HERE + "stress.gdshader")
	overlay.set_shader_parameter("vein", MASK)
	# Only overlay the material while a world force is actively loading this host.
	linear_damp = .12
	angular_damp = .36
	add_child(voice)
	voice.unit_size = 5.
	tone = (
		preload(HERE + "oak_strain.wav")
		if kind.medium == "timber"
		else preload(HERE + "S09_stone_drag.wav")
	)
	voice.stream = tone if audible else null
	body_entered.connect(on_contact)


func sound(db: float, pitch: float) -> void:
	if not play_stress_audio or DisplayServer.get_name() == "headless" or clock - last_sound < .35:
		return
	last_sound = clock
	voice.pitch_scale = pitch
	voice.volume_db = db
	voice.play()


func take_control(owner_ref: RefCounted, expression: Dictionary) -> void:
	atoms = expression
	play_stress_audio = voice.stream != null and expression.get("stone_audio", "") == "S09"
	controller = weakref(owner_ref)
	unloading = -1.
	control_state = "held"
	lifted = false
	lift_y = global_position.y
	var ray := PhysicsRayQueryParameters3D.create(
		global_position, global_position + Vector3.DOWN * 2.
	)
	ray.exclude = [get_rid()]
	support_hit = get_world_3d().direct_space_state.intersect_ray(ray)
	if not support_hit.is_empty() and not get_colliding_bodies().has(support_hit.collider):
		support_hit.clear()
	surface.material_overlay = overlay
	sleeping = false
	sound(-13., clampf(1.25 - mass * .012, .68, 1.22))


func load_surface(ratio: float) -> void:
	last_load = clampf(ratio, 0., 1.)
	overlay.set_shader_parameter("load_ratio", last_load)
	overlay.set_shader_parameter("art_clock", clock)
	if not lifted and global_position.y - lift_y > .09:
		lifted = true
		if not support_hit.is_empty() and support_hit.collider is StaticBody3D:
			var floor_body: Node3D = support_hit.collider
			if atoms.has("lift_atom"):
				MOUNT.at_contact(floor_body, atoms.lift_atom, support_hit.position, support_hit.normal)
			if atoms.has("support_mark"):
				var mark := MOUNT.at_contact(floor_body, atoms.support_mark, support_hit.position, support_hit.normal)
				mark.rotate_object_local(Vector3.UP, rotation.y)
				mark.scale *= clampf(.57 + mass * .025, .65, 1.5)
				ground_marks += 1
			support_hit.clear()


func handoff(next: String) -> void:
	controller = null
	control_state = next
	unloading = 0.
	# A few grains shed from the actual departing surface, retaining its position in space.
	var rim: Vector3 = surface.mesh.get_aabb().get_endpoint(0) * .50
	shed_point = to_global(rim)


func _physics_process(dt: float) -> void:
	clock += dt
	if unloading >= 0.:
		if unloading == 0. and atoms.has("shed_atom"):
			var grains: GPUParticles3D = MOUNT.at_contact(get_parent(), atoms.shed_atom, shed_point, Vector3.UP)
			grains.finished.connect(grains.queue_free)
		unloading += dt
		overlay.set_shader_parameter(
			"load_ratio", last_load * (1. - smoothstep(0., .27, unloading))
		)
		if unloading >= .27:
			surface.material_overlay = null
			unloading = -1.
	impact_speed = maxf(linear_velocity.length(), impact_speed * exp(-dt * 8.))


func on_contact(other: Node) -> void:
	if control_state not in ["dispatched", "released"] or impact_speed <= 1.25:
		return
	var state := PhysicsServer3D.body_get_direct_state(get_rid())
	for i in state.get_contact_count():
		if state.get_contact_collider_object(i) != other:
			continue
		var normal := state.get_contact_local_normal(i).normalized()
		var point := state.get_contact_collider_position(i)
		if atoms.has("contact_atom"):
			MOUNT.at_contact(get_parent(), atoms.contact_atom, point, normal)
		if other is StaticBody3D and normal.y > .65 and atoms.has("ground_atom"):
			MOUNT.at_contact(get_parent(), atoms.ground_atom, point, normal)
		contact_count += 1
		sound(-8., clampf(1.23 - mass * .011, .73, 1.3))
		break


func _exit_tree() -> void:
	voice.stop()
	voice.stream = null
