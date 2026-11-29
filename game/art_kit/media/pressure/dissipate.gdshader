shader_type spatial;
render_mode unshaded, skip_vertex_transform, cull_disabled, depth_draw_never, shadows_disabled;

uniform sampler2D ripples : repeat_enable, filter_linear;
uniform sampler2D scene_color : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
varying float age;
varying float shift;

void vertex() {
	age = INSTANCE_CUSTOM.y;
	shift = INSTANCE_CUSTOM.x;
	float a = INSTANCE_CUSTOM.x;
	mat2 spin = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
	vec2 size = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	VERTEX = MODELVIEW_MATRIX[3].xyz + vec3(spin * (VERTEX.xy * size) * (.7 + .8 * age), 0.0);
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float strip = 1.0 - smoothstep(.54, 1.0, dot(q,q));
	vec3 ripple = texture(ripples, UV * vec2(.66,.50) + vec2(shift, age * .45)).rgb;
	float veil = strip * (.14 + .86 * ripple.b) * (1.0 - smoothstep(.08, 1.0, age));
	vec2 tap = clamp(SCREEN_UV + (ripple.rg * 2.0 - 1.0) * veil * .014, vec2(.001), vec2(.999));
	if (texture(scene_depth, tap).r > FRAGCOORD.z) { tap = SCREEN_UV; }
	ALBEDO = texture(scene_color, tap).rgb + vec3(.10,.115,.12) * ripple.b;
	ALPHA = veil * .82;
}
