shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx, alpha_to_coverage;

uniform sampler2D foliage_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_disable;

void fragment() {
	vec4 tex = texture(foliage_albedo, UV);
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = 0.36;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	ALBEDO = vec3(0.76, 0.78, 0.81);
	METALLIC = 0.0;
	ROUGHNESS = 0.90;
	SPECULAR = 0.15;
	BACKLIGHT = vec3(0.14, 0.15, 0.16);
}
