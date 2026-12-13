shader_type spatial;
render_mode cull_disabled, blend_mix, depth_draw_never, specular_disabled;
#include "res://art_kit/B_media/hydric/clay.gdshaderinc"
uniform sampler2D strokes : filter_linear_mipmap, repeat_enable;
uniform float pressure;
void vertex() {
	VERTEX.xz *= 1. + .12*pressure;
	VERTEX.y *= .74 + .74*pressure;
}
void fragment() {
	float u = UV.x;
	float w = texture(strokes, vec2(u*3.+pressure,UV.y)).b;
	float contact = pow(max(0.,1.-abs(u-.75)*6.),4.);
	float pulse = smoothstep(.0,.22,u)*(1.-smoothstep(.64,1.,u));
	ALBEDO = clay_color();
	ROUGHNESS = .73;
	ALPHA = 1.;
	if (!pure_clay) {
		vec3 c = mix(vec3(.53,.18,.035),vec3(1.5,.91,.29),w+pulse*.5);
		EMISSION = c*(.8 + 1.4*pressure) + vec3(1.4,1.,.68)*contact;
		ALBEDO = vec3(.0);
		ALPHA = clamp(.78*pulse+.22*w+contact,0.,1.);
	}
}
