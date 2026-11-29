shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;

uniform sampler2D stroke_mask : repeat_disable, filter_linear;
uniform bool ordered_mask = false;
uniform float front = 0.0;
uniform vec4 heads = vec4(-2.0);
uniform vec4 gain = vec4(1.0);
uniform vec3 root_offset = vec3(0.0);
uniform vec3 tip_offset = vec3(0.0);
uniform float width = 0.075;

void vertex() {
	VERTEX += mix(root_offset, tip_offset, UV2.x);
}

void fragment() {
	float s = UV2.x;
	if (ordered_mask) {
		vec2 ink = texture(stroke_mask, UV).rg;
		if (ink.r < 0.40) { discard; }
		s = ink.g;
	}
	if (front <= 0.0 || s > front) { discard; }
	vec4 crest = (1.0 - smoothstep(vec4(0.006), vec4(width), abs(vec4(s) - heads))) * gain;
	float light = max(max(crest.x, crest.y), max(crest.z, crest.w));
	if (light <= 0.0) { discard; }
	ALBEDO = vec3(3.4, 1.62, 0.52) * light;
	ALPHA = 1.0;
}
