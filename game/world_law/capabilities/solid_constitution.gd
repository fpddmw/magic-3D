extends Resource
## Effective structural and thermal properties of the resolved solid.
## No inlet, reservoir, melting curve or liquid phase is required.
@export var solid_density := 917.
@export var tensile_pa := 78000.
@export var shear_pa := 125000.
## Small-strain effective properties at the resolved scale, in SI. The
## correlation length is a material length, independent of parcel pitch.
@export var elastic_pa := 32_000_000.
@export var compressive_pa := 590_000.
@export var rupture_j_m2 := 46.
@export var structure_m := .11
@export_range(0.,1.) var cleavage_bias := .18
@export var solid_specific_j_kg_k := 2050.
## One side of a contact conductance. Two sides act in series.
@export var conductance_w_m2_k := 240000.
@export var diffusivity_m2_s := .00016
@export_range(0.,1.) var solid_friction := .18

## A nonzero yield strength enables permanent strain. The temperature
## interval belongs to the solid itself, independently of its fusion law.
@export var yield_pa := 0.
@export var softening_k := Vector2(0.,1.)
@export_range(.01,1.) var hot_fraction := 1.
@export var relaxation_s := .04
@export_range(.001,1.) var strain_limit := .24

## Mass fractions of the initial stock. Fuel and bound moisture are
## included in the original weight. A zero fraction admits no reaction.
@export_range(0.,.96) var fuel_fraction := 0.
@export_range(0.,.8) var carbon_yield := .18
@export var decomposition_k := 510.
@export var mass_flux_kg_m2_s := .18

func valid() -> bool:
	if not (fuel_fraction>=0. and fuel_fraction<=.96 and carbon_yield>=0. and carbon_yield<=.8 \
			and decomposition_k>=375. and decomposition_k<=2000. and mass_flux_kg_m2_s>0. and mass_flux_kg_m2_s<=5.): return false
	if not is_finite(conductance_w_m2_k) or conductance_w_m2_k<0. or conductance_w_m2_k>1.e9: return false
	if not is_finite(yield_pa) or yield_pa<0.: return false
	if yield_pa>0. and not (softening_k.is_finite() and softening_k.x>=0. and softening_k.y>softening_k.x \
		and hot_fraction>=.01 and hot_fraction<=1. and is_finite(relaxation_s) and relaxation_s>0. \
		and strain_limit>=.001 and strain_limit<=1.): return false
	return is_finite(solid_density) and solid_density>0. \
		and is_finite(tensile_pa) and tensile_pa > 0. and is_finite(shear_pa) and shear_pa>0. \
		and is_finite(elastic_pa) and elastic_pa>0. and is_finite(compressive_pa) and compressive_pa>0. \
		and is_finite(rupture_j_m2) and rupture_j_m2>0. and is_finite(structure_m) and structure_m>.0001 \
		and cleavage_bias>=0. and cleavage_bias<=1. and is_finite(solid_specific_j_kg_k) and solid_specific_j_kg_k>0. \
		and is_finite(diffusivity_m2_s) and diffusivity_m2_s>=0. \
		and is_finite(solid_friction) and solid_friction>=0. and solid_friction<=1.
