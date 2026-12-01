shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform sampler2D density_atlas : filter_linear_mipmap, repeat_disable;
uniform sampler2D scene_depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec4 family_color : source_color = vec4(1.0);
uniform int motion_signature : hint_range(0, 4, 1) = 4;
uniform float frame_index = 0.0;
uniform float frame_blend : hint_range(0, 1) = 0.0;
uniform float motion_phase = 0.0;
uniform float density_gain = 1.0;
uniform float hdr_gain = 1.0;
uniform float soft_depth_m = 0.28;
uniform float ribbon_bend_m = 0.0;
uniform float filament_taper : hint_range(0, 1) = 0.0;

void vertex() {
	float taper = mix(1.0, mix(0.47, 1.16, UV.x), filament_taper);
	VERTEX.y = VERTEX.y * taper + sin(PI * UV.x) * ribbon_bend_m;
}

vec2 tile_uv(vec2 uv, float frame) {
	vec2 tile = vec2(mod(frame, 8.0), floor(frame / 8.0));
	return (tile + clamp(uv, vec2(0.006), vec2(0.994))) / 8.0;
}

void fragment() {
	vec2 centered = UV - vec2(0.5);
	float phase = motion_phase;
	float radius = length(centered);
	vec2 uv = UV;
	if (motion_signature == 0 || motion_signature == 1) {
		float sign_flow = motion_signature == 0 ? 1.0 : -1.0;
		float spin = sign_flow * (0.45 * phase + 0.22 * radius);
		mat2 rotate_uv = mat2(vec2(cos(spin), sin(spin)), vec2(-sin(spin), cos(spin)));
		uv = vec2(0.5) + rotate_uv * centered * (1.0 + sign_flow * 0.31 * phase);
	} else if (motion_signature == 2) {
		uv = vec2(0.5) + centered * (1.0 + 0.018 * sin(phase * TAU));
	} else if (motion_signature == 3) {
		uv.x += (0.45 - UV.x) * 0.15 * phase;
	} else {
		uv.x -= 0.15 * phase;
	}
	uv.y += 0.045 * sin(uv.x * 7.0 + phase * 5.3) * sin(PI * clamp(uv.x,0.0,1.0));
	float first = clamp(frame_index, 0.0, 63.0);
	float second = min(first + 1.0, 63.0);
	float raw = mix(texture(density_atlas, tile_uv(uv, first)).r,
			texture(density_atlas, tile_uv(uv, second)).r, frame_blend);
	float edge = smoothstep(0.001, 0.08, min(min(uv.x, 1.0-uv.x), min(uv.y, 1.0-uv.y)));
	edge *= 1.0 - smoothstep(0.30, 0.71, length((UV - vec2(0.5)) * vec2(1.06,1.21)));
	float z = texture(scene_depth, SCREEN_UV).r;
	vec4 depth_position = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	float soft = smoothstep(0.0, soft_depth_m, VERTEX.z - depth_position.z / depth_position.w);
	ALPHA = (1.0 - exp(-max(0.0, density_gain) * raw)) * edge * soft;
	ALBEDO = family_color.rgb * hdr_gain * (0.36 + 0.64 * raw);
}
