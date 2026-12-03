extends SubViewport
## Exercise the same Forward+ draws that otherwise first occur at contact.
## The small private world has no clock, encounter, listeners or gameplay bodies.
const Stage = preload("res://art_kit/spells/spell_stage.gd")
const Spec = preload("res://art_kit/spells/spell_presentation_spec.gd")

class Eye extends Node3D:
	var camera: Camera3D

func prepare(recipes: Array, presentation: Camera3D, playable: bool) -> void:
	size = Vector2i(96, 96)
	world_3d = World3D.new()
	positional_shadow_atlas_size = 0
	audio_listener_enable_3d = false
	msaa_3d = presentation.get_viewport().msaa_3d
	render_target_update_mode = SubViewport.UPDATE_ONCE
	var eye := Eye.new()
	add_child(eye)
	eye.camera = Camera3D.new()
	eye.add_child(eye.camera)
	eye.camera.position = Vector3(0, 5, 8)
	eye.camera.look_at(Vector3.UP)
	eye.camera.current = true
	var light := DirectionalLight3D.new()
	add_child(light)
	light.shadow_enabled = true
	light.rotation.x = -1.0
	for recipe: Spec in recipes:
		var sample := Stage.new()
		for label in ["Ground", "Shapes", "Volume", "Fragments"]:
			var layer := Node3D.new()
			layer.name = label
			sample.add_child(layer)
		add_child(sample)
		sample.gate_preview = true
		sample.lens = eye
		sample.begin(recipe, Vector3.ZERO, Vector3.FORWARD, Vector3.UP * 2.15)
		sample._start_floor()
		for atom in sample.track.carrier_atoms:
			match atom.renderer:
				"crescent":
					sample.front_started(Transform3D(Basis.IDENTITY, Vector3.UP), .65, atom.id)
					sample.committed_contact(Vector3.ZERO, Vector3.UP, false)
				"core":
					sample._mount_stationary(atom)
	if playable:
		_prepare_fracture()
		var field := preload("res://art_kit/atoms_v0_4/optical_field_lens/OpticalFieldLens.tscn").instantiate()
		add_child(field)
		field.set_field_state(6.5, 0.0, 0.0, 2.0)
		var matter := preload("res://art_kit/atoms_v0_4/compressed_matter_core/CompressedMatterCore.tscn").instantiate()
		add_child(matter)
		matter.set_compression_state({"temperature_K":2200.0, "radius_m":.44,
			"compaction_progress":.7, "melt_nucleation":.52, "radiative_power_W":150.0})
	RenderingServer.frame_post_draw.connect(_finish, CONNECT_ONE_SHOT)

# Submit cut variants before the first detached slab or beam needs them.
func _prepare_fracture() -> void:
	const Finish = preload("courtyard_surface_finish.gd")
	var receivers: Array[MeshInstance3D] = []
	var box := BoxMesh.new()
	for skin in [Finish.FLAGSTONE, Finish.WALNUT, Finish.STONE, Finish.RIM]:
		var host := MeshInstance3D.new()
		host.mesh = box
		host.scale = Vector3(.85, .1, .85)
		host.position.x = receivers.size() - 1.5
		host.material_override = skin
		add_child(host)
		receivers.append(host)
	var scar := preload("res://art_kit/atoms_v0_4/energy_release_shock/mark.gd").new()
	add_child(scar)
	scar.configure(Vector2.ONE, 0)
	# The tear stamps its scar before the cavity clips the intersecting
	# receivers. That transparent scar is itself one of the receivers.
	receivers.append(scar)
	var cavity := preload("res://art_kit/atoms_v0_4/irregular_fracture_cavity/IrregularFractureCavity.tscn").instantiate()
	cavity.emit_tear_debris = false
	add_child(cavity)
	cavity.bind_surfaces(receivers)
	cavity.trigger_tear(Vector3.UP*.05, Vector3.ONE, "stone", Vector3.UP, 1)
	var cloud := preload("res://art_kit/atoms_v0_4/energy_release_shock/ejecta.gd").new()
	add_child(cloud)
	cloud.configure(0, 1.0, .94, 0.0, Color("#ae9777"), true)

func _finish() -> void:
	queue_free()
