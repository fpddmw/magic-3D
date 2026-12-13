extends RefCounted
## Small analytic reflections for non-planar surfaces. The scene supplies
## existing light sources. This consumer never creates or moves a light.
const LIMIT := 8
var sources: Array[OmniLight3D] = []
var _sites := PackedVector4Array()
var _radiance := PackedVector4Array()


func _init() -> void:
	_sites.resize(LIMIT)
	_radiance.resize(LIMIT)


func sample(surface: ShaderMaterial) -> void:
	var n := 0
	for light in sources:
		if not is_instance_valid(light) or not light.is_visible_in_tree() or light.light_energy <= 0. \
				or light.light_size <= 0. or light.omni_range <= 0.: continue
		var p := light.global_position
		var c := light.light_color.srgb_to_linear() * light.light_energy
		_sites[n] = Vector4(p.x,p.y,p.z,light.light_size)
		_radiance[n] = Vector4(c.r,c.g,c.b,light.omni_range)
		n += 1
		if n == LIMIT: break
	surface.set_shader_parameter("emitter_count", n)
	if n:
		surface.set_shader_parameter("emitter_sites", _sites)
		surface.set_shader_parameter("emitter_radiance", _radiance)
