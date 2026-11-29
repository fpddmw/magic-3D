shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back;
#include "res://art_kit/families/F08_open_veil/soft_contact.gdshaderinc"
uniform sampler2D rime : repeat_enable, filter_linear_mipmap;
uniform float phase_fraction : hint_range(0.0, 1.0) = 1.0;

uniform bool growing_carrier = false;

void fragment() {
    vec3 grain = texture(rime, UV * 1.4).rgb;
    float height = growing_carrier ? UV2.x * phase_fraction : UV2.x;
    float behind = phase_fraction - height;
    float band = (1.0 - smoothstep(0.01, 0.20, behind)) * step(0.0, behind);
    float gap = eye_depth(SCREEN_UV, INV_PROJECTION_MATRIX) + VERTEX.z;
    ALBEDO = mix(vec3(0.25, 0.34, 0.36), vec3(0.71, 0.78, 0.77), grain.r);
    ROUGHNESS = 0.45 + 0.31 * grain.b;
    // This overlay shares the opaque ice skin's depth. Keep coplanar frost visible.
    ALPHA = band * (0.15 + 0.74 * grain.r + 0.09 * grain.g) * smoothstep(-0.06, -0.001, gap)
        * smoothstep(0.0, 0.02, phase_fraction) * (1.0 - smoothstep(0.92, 1.0, phase_fraction));
}
