extends GPUParticles3D

const WOOD := preload("res://art_kit/media/thermal/burning_wood.tres")
const WOOD_BINDING := &"_thermal_wood_binding"
var beam: MeshInstance3D
var original_surface: Material
var skin: ShaderMaterial
var moisture := 0.0
var charring := 0.12
var flame_strength := 1.0
var driven := false


func _ready() -> void:
	set_notify_transform(true)
	_orient_plume()
	_update_appearance()


## Supply the actual timber mesh when the effect is attached before ignition.
## A contact-only event can still project coals directly onto the struck surface.
func bind_wood(target: MeshInstance3D, local_ignition_x := 0.0) -> void:
	_restore_wood()
	beam = target
	if is_instance_valid(beam):
		if beam.has_meta(WOOD_BINDING):
			var prior = beam.get_meta(WOOD_BINDING).get_ref()
			if is_instance_valid(prior):
				prior.bind_wood(null)
		beam.set_meta(WOOD_BINDING, weakref(self))
		var bounds := beam.get_aabb()
		skin = WOOD.duplicate()
		skin.set_shader_parameter("beam_center", bounds.get_center())
		skin.set_shader_parameter("beam_size", bounds.size)
		skin.set_shader_parameter("ignition_x", clampf(local_ignition_x, -0.5, 0.5))
		original_surface = beam.material_override
		beam.material_override = skin
	if is_node_ready():
		_update_appearance()


func set_wood_state(wetness: float, char_fraction: float, burning: float) -> void:
	driven = true
	moisture = clampf(wetness, 0.0, 1.0)
	charring = clampf(char_fraction, 0.0, 1.0)
	flame_strength = clampf(burning, 0.0, 1.0)
	if is_node_ready():
		_update_appearance()


func _process(delta: float) -> void:
	# An ignition receipt already authorizes this visual spread. No heat is settled here.
	if not driven and charring < 1.0:
		charring = minf(charring + delta * 0.34, 1.0)
		_update_appearance()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED and is_node_ready():
		_orient_plume()


func _orient_plume() -> void:
	if absf(global_basis.determinant()) < 0.00001:
		return
	var to_local_basis := global_basis.inverse()
	var sparks: ParticleProcessMaterial = $WickEmbers.process_material
	var flames: ParticleProcessMaterial = process_material
	flames.direction = (to_local_basis * Vector3.UP).normalized()
	sparks.direction = flames.direction
	flames.gravity = to_local_basis * Vector3(0.046, 0.56, 0.0)
	sparks.gravity = to_local_basis * Vector3(0.065, 0.86, 0.02)


func _update_appearance() -> void:
	var heat := flame_strength * (1.0 - moisture)
	amount_ratio = heat
	$WickEmbers.amount_ratio = heat * (0.4 + 0.6 * charring)
	$ThermalLight.set_output(2.45 * heat)
	if skin:
		skin.set_shader_parameter("moisture", moisture)
		skin.set_shader_parameter("char_fraction", charring)
		skin.set_shader_parameter("incandescence", flame_strength)
	var mark: Decal = $ContactCoals
	mark.visible = not is_instance_valid(beam) and charring > 0.0
	mark.size = Vector3(0.48, 0.23, lerpf(0.18, 1.24, charring))
	mark.modulate.a = smoothstep(0.0, 0.34, charring)
	mark.emission_energy = 3.8 * heat


func _restore_wood() -> void:
	if is_instance_valid(beam):
		if beam.material_override == skin:
			beam.material_override = original_surface
		if beam.has_meta(WOOD_BINDING) and beam.get_meta(WOOD_BINDING).get_ref() == self:
			beam.remove_meta(WOOD_BINDING)
	beam = null
	skin = null
	original_surface = null


func _exit_tree() -> void:
	_restore_wood()
