extends RefCounted
## Resolves kept standalone atomic scenes cleanly at warmup or inspection time.
const SCENES := {
	"water_spray": "res://art_kit/D_events/D02_water_spray/D02_water_spray.tscn",
	"vapor_mist": "res://art_kit/D_events/D03_lit_vapor_mist/D03_lit_vapor_mist.tscn",
	"ice_flakes": "res://art_kit/D_events/D06_ice_flakes/D06_ice_flakes.tscn",
	"ice_cavity_rim": "res://art_kit/D_events/D08_ice_cavity_rim/D08_ice_cavity_rim.tscn",
	"optical_field_lens": "res://art_kit/A_carriers/atoms_v0_4/optical_field_lens/OpticalFieldLens.tscn",
	"compressed_matter_core": "res://art_kit/A_carriers/atoms_v0_4/compressed_matter_core/CompressedMatterCore.tscn",
	"structural_tear_puncture": "res://art_kit/C_dynamics/atoms_v0_4/structural_tear_puncture/StructuralTearPuncture.tscn",
	"irregular_cavity": "res://art_kit/C_dynamics/atoms_v0_4/irregular_fracture_cavity/IrregularFractureCavity.tscn",
	"clipped_shards": "res://art_kit/C_dynamics/atoms_v0_4/procedural_clipped_shards/ProceduralClippedShards.tscn",
	"comminution": "res://art_kit/C_dynamics/atoms_v0_4/comminution_gravel_stream/ComminutionGravelStream.tscn",
	"byproducts": "res://art_kit/C_dynamics/atoms_v0_4/interphase_byproducts/InterphaseByproducts.tscn",
}


static func resolve(path: String) -> PackedScene:
	if path.is_empty() or not ResourceLoader.exists(path, "PackedScene"):
		return null
	if path.contains("/atoms_v0_4/"):
		for entry in ResourceLoader.get_dependencies(path):
			var dependency := entry.get_slice("::", entry.get_slice_count("::") - 1)
			if not ResourceLoader.exists(dependency):
				return null
	return load(path) as PackedScene
