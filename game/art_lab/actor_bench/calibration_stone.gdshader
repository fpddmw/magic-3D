shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec4 stone_color : source_color = vec4(1.0);
uniform float stone_roughness : hint_range(0.0, 1.0) = 0.85;

void fragment() {
	ALBEDO = stone_color.rgb;
	ROUGHNESS = stone_roughness;
}
