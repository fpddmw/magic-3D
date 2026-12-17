extends RefCounted
## Paint-side only. Material identity is a ledger fact. Optical calibration
## does not participate in admission, exchange or the structural solve.
const RESPONSE := {
	"water": Vector3.ZERO,
	"metal": Vector3(.91,.545,.19),
}

static func apply(surface: ShaderMaterial, substance: String) -> void:
	surface.set_shader_parameter("conductor", RESPONSE.get(substance,Vector3.ZERO))
