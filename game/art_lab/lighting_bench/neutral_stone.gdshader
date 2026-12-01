shader_type spatial;

uniform vec4 stone_color : source_color = vec4(0.32, 0.35, 0.37, 1.0);

void fragment() {
	ALBEDO = stone_color.rgb;
	ROUGHNESS = 0.78;
	METALLIC = 0.0;
}
