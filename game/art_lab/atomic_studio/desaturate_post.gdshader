shader_type canvas_item;
render_mode unshaded;

// Lightweight perceptual luminance grayscale post-pass for Gate A blind value/thickness inspection.
// Strictly hidden (visible = false) during normal lit gameplay so normal cost = 0.00 ms!
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_nearest;

void fragment() {
	vec3 c = textureLod(screen_tex, SCREEN_UV, 0.0).rgb;
	float lum = dot(c, vec3(0.2126, 0.7152, 0.0722));
	COLOR = vec4(vec3(lum), 1.0);
}
