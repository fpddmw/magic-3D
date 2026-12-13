shader_type spatial;
render_mode cull_disabled;
uniform float flow_time_s;
uniform float head;

void vertex() {
	float r = COLOR.b;
	float initial = (2.15 - r*2.4 + 1.15*fract(COLOR.g*19.0))*sqrt(head);
	float t = mod(flow_time_s + COLOR.g*13.,2.0*initial/9.81);
	VERTEX.xz *= (.26+3.88*t)*head;
	VERTEX.y = VERTEX.y*head + initial*t-4.905*t*t;
}

void fragment() {
	ALBEDO = vec3(.52,.90,1.0);
	BACKLIGHT = ALBEDO;
	ROUGHNESS = .18;
}
