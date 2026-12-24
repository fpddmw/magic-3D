extends "res://world_law/capabilities/solid_constitution.gd"
## Equilibrium law at a reference pressure. Heat is measured relative to
## liquid at the melting point. A microjoule per milligram is a joule/kg.
const WATER_FUSION_J_KG := 334_000
const WATER_VAPORIZATION_J_KG := 2_260_000
@export var can_vaporize := true
@export var melting_k := 273.15
@export var boiling_k := 373.15
@export var inlet_k := 285.15
@export var specific_j_kg_k := 4180.
@export var fusion_j_kg := WATER_FUSION_J_KG
@export var vaporization_j_kg := WATER_VAPORIZATION_J_KG
@export var ambient_sink_w_kg := 910000.
@export var contact_rate_s := .35
## Additional thermal resistance of the solid, relative to the exposed
## boundary per metre. Not a geometric thickness or a new heat store.
@export var shell_resistance_per_m := 36.
## A wet contact can resist separation only up to a line force (N/m)
## times its wetted perimeter. Slip decays over the wet area fraction.
@export var film_tension_n_m := 0.
@export var film_drag_s := 0.
## Lateral advance relative to the normal when liquid freezes on a solid.
@export var wetting := 0.
## Material correlation length (m) and directional scatter of newly
## supplied solid. In-place freezing never consumes these parameters.
@export var nucleation_m := .095
@export var orientation_spread := .45
## Susceptibility to a paid directional intervention. A material can be
## weakly directional or isotropic while retaining its ordinary solid form.
@export_range(0.,1.) var directional_response := 0.

func valid() -> bool:
	return super.valid() and melting_k > 0. and melting_k <= inlet_k and inlet_k < boiling_k \
		and is_finite(boiling_k) and specific_j_kg_k > 0. and fusion_j_kg > 0 and vaporization_j_kg > 0 \
		and ambient_sink_w_kg >= 0. and contact_rate_s>=0. \
		and is_finite(film_tension_n_m) and film_tension_n_m>=0. and is_finite(film_drag_s) and film_drag_s>=0. \
		and is_finite(shell_resistance_per_m) and shell_resistance_per_m>=0. \
		and is_finite(wetting) and wetting>=0. \
		and is_finite(nucleation_m) and nucleation_m > .0001 and is_finite(orientation_spread) and orientation_spread >= 0. \
		and is_finite(directional_response) and directional_response >= 0. and directional_response <= 1.

func sensible(temp_k: float) -> int:
	return roundi((temp_k - melting_k) * specific_j_kg_k)
