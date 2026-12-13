shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D masonry : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float glass_intensity : hint_range(0., 12.) = 1.5;

void fragment(){
	vec3 pigment = COLOR.rgb;
	float metal = smoothstep(0.16, 0.26, pigment.r - pigment.b);
	float glass = smoothstep(0.85, 0.97, pigment.r);
	vec3 grain = texture(masonry, UV).rgb;
	float value = clamp(dot(grain, vec3(0.76, 1.42, 0.54)), 0.08, 1.2);
	vec3 wash = mix(vec3(0.31,0.39,0.48), vec3(1.13,1.08,0.98), value);
	ALBEDO = pigment * mix(wash * 0.83, vec3(1.0), metal);
	METALLIC = metal * (1.0 - glass) * 0.69;
	ROUGHNESS = mix(0.87 - value * 0.14, 0.35, metal);
	NORMAL_MAP = texture(relief, UV).rgb;
	NORMAL_MAP_DEPTH = 0.48 * (1.0 - metal);
	EMISSION = glass * glass_intensity * pigment * vec3(1.0,0.81,0.57);
}
