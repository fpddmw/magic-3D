extends RefCounted
## Optional scenes resolve at use time so parallel art changes can land independently.
const SCENES := {
	"birth":"res://art_kit/effects/X01_X02_inflow_birth/X01_X02_inflow_birth.tscn",
	"fissure":"res://art_kit/effects/X03_ground_fissure/X03_ground_fissure.tscn",
	"contact_spark":"res://art_kit/effects/X06_contact_spark/X06_contact_spark.tscn",
	"dust_ring":"res://art_kit/effects/X07_pressure_dust_ring/X07_pressure_dust_ring.tscn",
	"load_cracks":"res://art_kit/effects/X13_load_cracks/X13_load_cracks.tscn",
	"infall_stream":"res://art_kit/effects/X_infall_stream/X_infall_stream.tscn",
	"path_pulse":"res://art_kit/effects/X_path_pulse/X_path_pulse.tscn",
	"optical_field_lens":"res://art_kit/atoms_v0_4/optical_field_lens/OpticalFieldLens.tscn",
	"compressed_matter_core":"res://art_kit/atoms_v0_4/compressed_matter_core/CompressedMatterCore.tscn",
	"structural_tear_puncture":"res://art_kit/atoms_v0_4/structural_tear_puncture/StructuralTearPuncture.tscn",
	"energy_release_shock":"res://art_kit/atoms_v0_4/energy_release_shock/EnergyReleaseShock.tscn",
	"irregular_cavity":"res://art_kit/atoms_v0_4/irregular_fracture_cavity/IrregularFractureCavity.tscn",
	"clipped_shards":"res://art_kit/atoms_v0_4/procedural_clipped_shards/ProceduralClippedShards.tscn",
	"comminution":"res://art_kit/atoms_v0_4/comminution_gravel_stream/ComminutionGravelStream.tscn",
	"byproducts":"res://art_kit/atoms_v0_4/interphase_byproducts/InterphaseByproducts.tscn",
	"pressure_dissipate":"res://art_kit/media/pressure/pressure_dissipate.tscn",
	"rock_chips":"res://art_kit/media/rock/rock_chip_burst.tscn",
	"ice_shatter":"res://art_kit/media/ice/ice_shatter_burst.tscn",
	"steam":"res://art_kit/media/thermal/steam_evaporate.tscn",
	"frost_attach":"res://art_kit/media/ice/frost_attach.tscn",
	"ember_ignite":"res://art_kit/media/thermal/ember_ignite.tscn",
	"scorch":"res://art_kit/media/thermal/scorch.tscn",
}


static func resolve(path: String) -> PackedScene:
	if path.is_empty() or not ResourceLoader.exists(path, "PackedScene"):
		return null
	if path.begins_with("res://art_kit/atoms_v0_4/"):
		for entry in ResourceLoader.get_dependencies(path):
			var dependency := entry.get_slice("::", entry.get_slice_count("::") - 1)
			if not ResourceLoader.exists(dependency): return null
	return load(path) as PackedScene


static func spawn(parent: Node, atom: Dictionary, at: Vector3, normal := Vector3.UP, prepared: PackedScene = null) -> Node:
	var kind: String = atom.get("kind", "")
	var path: String = atom.get("path", SCENES.get(kind, ""))
	var scene := prepared if prepared else resolve(path)
	if not scene or not scene.can_instantiate(): return null
	var effect := scene.instantiate()
	for property in atom.get("properties", {}):
		effect.set(property, atom.properties[property])
	if effect is Node3D:
		var up := normal.normalized() if not normal.is_zero_approx() else Vector3.UP
		var forward := Vector3.FORWARD.slide(up).normalized()
		if forward.is_zero_approx(): forward = Vector3.RIGHT
		var world := Transform3D(Basis.looking_at(forward, up), at)
		effect.transform = parent.global_transform.affine_inverse() * world if parent is Node3D else world
	parent.add_child(effect)
	if effect is Node3D:
		effect.scale *= float(atom.get("scale_m", 1.0))
	if effect is GPUParticles3D:
		effect.restart()
	var lifetime: float = atom.get("life_s", 0.0)
	if lifetime > 0.0:
		effect.create_tween().tween_callback(effect.queue_free).set_delay(lifetime)
	return effect
