extends Resource
## Numerical material parameters at the parcel scale. No medium names, motion
## presets, rendering properties, source or field controls. SI except for
## dissipative rates (1/s) and the dimensionless contact restitution.
@export_range(.001, 30000.) var density_kg_m3 := 1000.
@export_range(.1, 15.) var pressure_speed_m_s := 4.8
@export_range(0., 12.) var cohesion_m_s2 := .7
@export_range(0., 40.) var shear_rate := .22
@export_range(0., 40.) var compression_rate := 4.
@export_range(0., 60.) var bed_drag := 8.
@export_range(0., 1.) var restitution := .08


func valid() -> bool:
	for v: float in [density_kg_m3, pressure_speed_m_s, cohesion_m_s2, shear_rate, compression_rate, bed_drag, restitution]:
		if not is_finite(v) or v < 0.:
			return false
	return density_kg_m3 > 0. and pressure_speed_m_s > 0. and restitution <= 1.
