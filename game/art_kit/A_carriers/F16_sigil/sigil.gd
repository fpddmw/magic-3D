extends Node3D

signal path_updated(delta: float)

@export var birth_curve: Curve = preload("res://art_kit/C_dynamics/curves/C_gentle_open.tres")
@export var exit_curve: Curve = preload("res://art_kit/C_dynamics/curves/C_path_retract.tres")
const STROKES = preload("stroke_channels.png")
var material := ShaderMaterial.new()
var sampled := false
var written := 0.0
var front := 0.0
var gap_left := 0.0
var gap_right := 0.0
var cut := 0.0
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
var pulse_phase := 0.0

func _ready() -> void:
	material.shader = preload("sigil.gdshader")
	material.set_shader_parameter("strokes", STROKES)
	material.set_shader_parameter("gilding", preload("res://art_kit/A_carriers/F16_sigil/P02_color.png"))
	material.set_shader_parameter("etching", preload("res://art_kit/A_carriers/F16_sigil/P02_channels.png"))
	material.set_shader_parameter("host_stone", preload("res://art_kit/architecture/textures/flagstone_albedo.png"))
	material.set_shader_parameter("host_relief", preload("res://art_kit/architecture/textures/flagstone_normal.png"))
	$Carrier/SevenCuts.material_override = material
	$Carrier/SevenCuts.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sync_surface()


func set_presentation(sigil_color: Color, rim_hdr: float, motion_signature: int) -> void:
	material.set_shader_parameter("sigil_color", sigil_color)
	material.set_shader_parameter("rim_hdr", maxf(0.0, rim_hdr))
	material.set_shader_parameter("motion_signature", clampi(motion_signature, -1, 4))


# H08-01 supplies a measured surface pose. Loss carries no usable coordinates.
func observe(kind: String, pose: Transform3D, tail_s := 0.8, at := -1.0) -> void:
	if kind == "H08-01" and pose.is_finite():
		sampled = true
		top_level = true
		global_transform = pose
	elif kind == "H08-02" and sampled:
		sampled = false
		retract(tail_s, at)
	sync_surface()

func conform(wrap: float) -> void:
	$Carrier/SevenCuts.set_blend_shape_value(0, clampf(wrap, 0, 1))

func reserve(fraction: float) -> void:
	if sampled:
		fill_bind = clampf(fraction, 0, 1)
		sync_surface()

func enter(clip: String, seconds: float) -> void:
	if clip == "F16-04":
		retract(seconds, front)
		return
	if not sampled or (phase == "F16-04" and elapsed < duration):
		return
	if written <= 0.0:
		front = 0.0
		gap_left = 0.0
		gap_right = 0.0
	start_written = written
	phase = clip
	duration = maxf(seconds, .001)
	elapsed = 0.0
	outgoing_relay = relay_gain
	outgoing_burin = burin_gain
	if clip == "F16-03":
		activation = 0.0
		relay_gain = 1.0
	sync_surface()

func retract(seconds: float, at: float) -> void:
	if phase == "F16-04":
		return
	start_written = front
	cut = clampf(at if at >= 0.0 else front, 0, front)
	gap_left = cut
	gap_right = cut
	duration = maxf(seconds, .001)
	elapsed = 0.0
	phase = "F16-04"
	outgoing_relay = relay_gain
	outgoing_burin = burin_gain
	sync_surface()

func advance(delta: float) -> void:
	pulse_phase = fmod(pulse_phase + delta * 5.0, TAU)
	elapsed = minf(duration, elapsed + delta)
	var u := elapsed / duration
	relay_gain = outgoing_relay * (1.0-smoothstep(0,.16,elapsed))
	burin_gain = outgoing_burin * (1.0-smoothstep(0,.16,elapsed))
	match phase:
		"F16-01":
			written = lerpf(start_written, 1.0, birth_curve.sample(u))
			front = written
			burin_at = front
			burin_gain = 1.0-smoothstep(.975,1.0,u)
		"F16-02": breathing = fmod(breathing + delta*.62, TAU)
		"F16-03":
			activation = lerpf(0, 1.16, birth_curve.sample(u))
			relay_gain = 1.0
		"F16-04":
			var amount := exit_curve.sample(u)
			gap_left = cut * (1.0 - amount)
			gap_right = lerpf(cut, front, amount)
			written = gap_left + (front - gap_right)
	sync_surface(delta)

func sync_surface(delta := 0.0) -> void:
	material.set_shader_parameter("front", front if written > 0.0 else 0.0)
	material.set_shader_parameter("gap", Vector2(gap_left, gap_right))
	material.set_shader_parameter("sampled", sampled)
	material.set_shader_parameter("fill_bind", fill_bind)
	material.set_shader_parameter("breath", sin(breathing))
	material.set_shader_parameter("pulse_phase", pulse_phase)
	path_updated.emit(delta)

func path_channels() -> Array:
	return ["stroke"]

func path_sample(_id: String) -> Dictionary:
	return {"mesh": $Carrier/SevenCuts, "from": "first_stroke", "to": "last_stroke",
		"allowed": sampled and phase != "F16-04", "front": front, "mask": STROKES,
		"tips": [Vector2(burin_at, burin_gain), Vector2(activation, relay_gain)]}

func snapshot() -> Dictionary:
	return {"clip": phase, "sampled": sampled, "front": front, "written": written, "left": gap_left,
		"right": gap_right, "fill_bind": fill_bind, "activation": activation, "relay_gain": relay_gain,
		"burin_at": burin_at, "burin_gain": burin_gain}
