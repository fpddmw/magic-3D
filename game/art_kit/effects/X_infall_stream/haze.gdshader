shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never;
uniform sampler2D depth : hint_depth_texture, repeat_disable;
uniform float density = 1.;
void fragment() {
	float facing = clamp(dot(normalize(NORMAL), VIEW),0.,1.);
	float rim = exp(-pow((facing-.31)/.24, 2.));
	float veil = .65+.25*sin(UV.y*11.+sin(UV.x*TAU*2.+TIME*.38));
	vec4 bg = INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,texture(depth,SCREEN_UV).r,1.);
	ALBEDO = vec3(.022,.027,.032);
	ALPHA = rim*veil*.28*density*smoothstep(.01,.19,VERTEX.z-bg.z/bg.w);
}
