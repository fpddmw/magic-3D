extends Node3D
## Presentation listens after Jolt settlement. World-owned tails outlive the sender.
const MOUNT = preload("res://art_kit/effects/mount.gd")
# Keep each finite medium's clips and emitters resident across successive hits.
# Contact settlement can then mount the same packed resources immediately.
static var kits := {}
var behavior: Dictionary

func bind(body: RigidBody3D, profile: Dictionary) -> void:
	if not kits.has(profile.id):
		var resources := {"particles": {}, "audio": {}}
		for group in resources:
			for key in profile[group]:
				resources[group][key] = load(profile[group][key])
		kits[profile.id] = resources
	behavior = kits[profile.id]
	body.contact_committed.connect(_contact)
	body.tree_exiting.connect(queue_free)
	if behavior.particles.has("trail"):
		var emitter = behavior.particles.trail.instantiate()
		get_parent().add_child(emitter)
		emitter.bind_to(body)

func _contact(hit: Dictionary, partition: bool) -> void:
	var parent := get_parent_node_3d()
	var locus: Vector3 = hit.get("cavity_locus", hit.position)
	if partition:
		MOUNT.at_contact(parent, {"scene": behavior.particles.burst}, locus, hit.normal)
	var scrape: bool = not partition and hit.deflected and hit.tangent_m_s > .4
	if scrape and behavior.particles.has("attach"):
		var receiver := instance_from_id(hit.collider_instance) as Node3D
		if receiver:
			var frost = MOUNT.at_contact(receiver, {"scene": behavior.particles.attach, "offset_m": .012}, hit.position, hit.normal)
			frost.create_tween().tween_callback(frost.queue_free).set_delay(2.4)
	if partition or scrape or hit.v_n > .8:
		var key := "fracture" if partition else ("scrape" if scrape else "impact")
		var voice := AudioStreamPlayer3D.new()
		voice.stream = behavior.audio[key]
		voice.unit_size = 6.
		parent.add_child(voice)
		voice.global_position = locus
		voice.finished.connect(voice.queue_free)
		if DisplayServer.get_name() == "headless":
			voice.queue_free()
		else:
			voice.play()
