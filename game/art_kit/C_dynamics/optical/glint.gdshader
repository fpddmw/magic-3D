shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never, shadows_disabled;
uniform sampler2D fibre : filter_linear_mipmap, repeat_enable;
varying vec3 stroke;
void vertex() {
	stroke = INSTANCE_CUSTOM.rgb;
}
void fragment() {
	vec3 ink = texture(fibre, UV).rgb;
	vec3 hue = mix(vec3(.23,.84,1.),vec3(1.,.58,.18),smoothstep(.36,.48,stroke.y));
	float w = max(.0,sin(PI*stroke.x));
	float glint = .5 + .5*sin(17.*stroke.x+TAU*stroke.y);
	float core = pow(max(0.,sin(UV.x*PI)),5.);
	ALBEDO = (hue + vec3(.36)*core) * (1.+ink.r+ink.g)* (1.8+3.*glint*glint);
	ALPHA = w*stroke.z;
}
