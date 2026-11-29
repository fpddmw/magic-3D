shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back;
#include "res://art_kit/families/F08_open_veil/soft_contact.gdshaderinc"
uniform sampler2D convection : repeat_enable, filter_linear_mipmap;
uniform sampler2D background : hint_screen_texture, repeat_disable, filter_linear;
uniform float distortion : hint_range(0.0, 0.06) = 0.019;

void fragment() {
    vec3 flow = texture(convection, UV * 1.6 + vec2(0.0, TIME * 0.23)).rgb;
    vec2 offset = (flow.rg - 0.5) * vec2(VIEWPORT_SIZE.y / VIEWPORT_SIZE.x, 1.0) * distortion;
    vec2 pick = clamp(SCREEN_UV + offset, vec2(0.001), vec2(0.999));
    float safe = smoothstep(0.015, 0.14, eye_depth(pick, INV_PROJECTION_MATRIX) + VERTEX.z);
    ALBEDO = textureLod(background, mix(SCREEN_UV, pick, safe), 0.0).rgb;
    float gap = eye_depth(SCREEN_UV, INV_PROJECTION_MATRIX) + VERTEX.z;
    ALPHA = smoothstep(0.0, 0.095, gap) * (0.19 + 0.66 * flow.b);
}
