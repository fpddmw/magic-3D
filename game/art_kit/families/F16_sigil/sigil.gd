extends Node3D

const INK = preload("res://art_kit/families/F16_sigil/sigil.gdshader")
var material := ShaderMaterial.new()
var written := 0.0
var fill_bind := 0.0
var phase := "idle"
var elapsed := 0.0
var duration := 1.0
var start_written := 0.0
var breathing := 0.0
var activation := -1.0
var relay_gain := 0.0
var burin_at := -1.0
var burin_gain := 0.0
var outgoing_relay := 0.0
var outgoing_burin := 0.0

func _ready() -> void:
	material.shader = INK
	material.set_shader_parameter("strokes", preload("res://art_kit/families/F16_sigil/stroke_channels.png"))
	material.set_shader_parameter("gilding", preload("res://art_kit/families/F13_branch_net/P02_color.png"))
	material.set_shader_parameter("etching", preload("res://art_kit/families/F13_branch_net/P02_channels.png"))
	$Carrier/SevenCuts.material_override = material
	$Carrier/SevenCuts.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sync_surface()

func conform(wrap: float) -> void:
	$Carrier/SevenCuts.set_blend_shape_value(0, clampf(wrap, 0, 1))

func reserve(fraction: float) -> void:
	fill_bind = clampf(fraction, 0, 1)
	sync_surface()

func enter(clip: String, seconds: float) -> void:
	start_written = written
	phase = clip
	duration = maxf(seconds, .001)
	elapsed = 0.0
	outgoing_relay = relay_gain
	outgoing_burin = burin_gain
	if clip=="F16-03":
		activation=0.0
		relay_gain=1.0
	sync_surface()

func advance(delta: float) -> void:
	elapsed += delta
	var u := clampf(elapsed / duration, 0, 1)
	relay_gain = outgoing_relay * (1.0-smoothstep(0,.16,elapsed))
	burin_gain = outgoing_burin * (1.0-smoothstep(0,.16,elapsed))
	match phase:
		"F16-01":
			written = lerpf(start_written, 1.0, u)
			burin_at = written
			burin_gain = 1.0-smoothstep(.975,1.0,u)
		"F16-02": breathing = fmod(breathing + delta*.62, TAU)
		"F16-03":
			activation = lerpf(0, 1.16, u)
			relay_gain = 1.0
		"F16-04": written = lerpf(start_written, 0.0, smoothstep(0, 1, u))
	sync_surface()

func sync_surface() -> void:
	material.set_shader_parameter("written", written)
	material.set_shader_parameter("fill_bind", fill_bind)
	material.set_shader_parameter("breath", sin(breathing))
	material.set_shader_parameter("activation", activation)
	material.set_shader_parameter("burin_at",burin_at)
	material.set_shader_parameter("burin_gain",burin_gain)
	material.set_shader_parameter("relay_gain",relay_gain)

func snapshot() -> Dictionary:
	return {"clip":phase, "written":written, "fill_bind":fill_bind, "activation":activation,"relay_gain":relay_gain,"burin_at":burin_at,"burin_gain":burin_gain}
