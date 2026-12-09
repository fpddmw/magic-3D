shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back;
#include "res://art_kit/A_carriers/F08_open_veil/soft_contact.gdshaderinc"
#include "res://art_kit/B_media/thermal/flipbook.gdshaderinc"
uniform sampler2D plumes : repeat_disable, filter_linear_mipmap;
uniform sampler2D background : hint_screen_texture, repeat_disable, filter_linear;
uniform float distortion : hint_range(0.0, 0.06) = 0.008;
varying vec3 world_delta;

void vertex() {
    world_delta = mat3(MODEL_MATRIX) * VERTEX;
}

void fragment() {
    vec2 field = vec2(dot(world_delta.xz, vec2(0.83, 0.56)), -world_delta.y + TIME * 0.42);
    vec3 smoke = read_frames(plumes, fract(field * 0.72), TIME * 6.0);
    vec2 offset = (smoke.rg * 2.0 - 1.0) * vec2(VIEWPORT_SIZE.y / VIEWPORT_SIZE.x, 1.0) * distortion;
    vec2 pick = clamp(SCREEN_UV + offset, vec2(0.001), vec2(0.999));
    float safe = smoothstep(0.015, 0.14, eye_depth(pick, INV_PROJECTION_MATRIX) + VERTEX.z);
    ALBEDO = textureLod(background, mix(SCREEN_UV, pick, safe), 0.0).rgb;
    float gap = eye_depth(SCREEN_UV, INV_PROJECTION_MATRIX) + VERTEX.z;
    ALPHA = smoothstep(0.0, 0.14, gap) * smoothstep(0.015, 0.32, smoke.b) * 0.45;
}
