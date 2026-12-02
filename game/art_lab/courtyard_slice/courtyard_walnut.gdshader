shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 heartwood : source_color = vec4(0.27, 0.17, 0.114, 1.0);
uniform vec4 grain_shadow : source_color = vec4(0.135, 0.081, 0.052, 1.0);
uniform sampler2D brush : source_color, repeat_enable, filter_linear_mipmap;
varying vec3 furniture_position;

void vertex() {
	furniture_position = VERTEX;
}

void fragment() {
	vec2 along_grain = vec2(furniture_position.z + 0.83 * furniture_position.x, furniture_position.y);
	float bristle = texture(brush, along_grain * vec2(5.6, 0.78)).r;
	float growth = sin(along_grain.x * 82.0 + 1.8 * sin(along_grain.y * 4.1 + bristle * 4.0));
	float pores = smoothstep(0.38, 0.96, growth * 0.5 + 0.5);
	float grain = clamp(bristle * 0.49 + pores * 0.46, 0.0, 1.0);
	ALBEDO = mix(heartwood.rgb, grain_shadow.rgb, grain) * mix(0.74, 1.03, COLOR.b);
	ROUGHNESS = mix(0.86, 0.98, pores);
	SPECULAR = 0.16;
	METALLIC = 0.0;
}
