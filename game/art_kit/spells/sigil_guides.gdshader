shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform vec4 tint : source_color = vec4(1.0);
uniform float hdr = 1.3;
uniform float reveal = 0.0;
uniform int motion = 0;
void fragment() {
	float phase = motion == 2 ? 0.0 : TIME * (motion == 1 || motion == 4 ? -1.0 : 1.0);
	float comb = 0.68 + 0.32 * sin(UV.x * 76.0 + phase * 4.0);
	ALBEDO = tint.rgb * (0.42 + hdr * comb);
	ALPHA = (1.0 - smoothstep(reveal, reveal + 0.12, UV.x))
		* (1.0 - smoothstep(0.38, 0.5, abs(UV.y - 0.5)))
		* (0.60 + 0.34 * comb);
}
