shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D paint : source_color, repeat_enable, filter_linear_mipmap;
uniform vec4 cavity_tint : source_color = vec4(0.43, 0.48, 0.47, 1.0);

void fragment() {
	vec3 pigment = texture(paint, UV).rgb;
	float edge = mix(0.46, 0.92, COLOR.b);
	ALBEDO = pigment * cavity_tint.rgb * edge;
	ROUGHNESS = 0.96;
	SPECULAR = 0.1;
}
