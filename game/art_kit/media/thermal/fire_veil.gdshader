shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back;
#include "res://art_kit/families/F08_open_veil/veil_response.gdshaderinc"
#include "res://art_kit/families/F08_open_veil/soft_contact.gdshaderinc"
uniform sampler2D convection : repeat_enable, filter_linear_mipmap;

void vertex() {
    VERTEX += surface_offset(VERTEX, MODEL_MATRIX);
    VERTEX += veil_sag(UV2, MODEL_MATRIX);
}

void fragment() {
    vec2 uv = vec2(UV2.x * 3.0, UV2.y);
    vec3 curl = texture(convection, uv + vec2(0.0, -flow_offset * 0.19)).rgb;
    float wick = texture(convection, uv * vec2(1.7, 1.2) + (curl.rg - 0.5) * 0.22
        - vec2(0.0, flow_offset * 0.33)).b;
    float heat = smoothstep(0.10, 0.89, 0.42 * curl.b + 0.58 * wick);
    float crown = smoothstep(UV2.y - 0.07, UV2.y + 0.13, 0.47 + 0.64 * heat);
    ALBEDO = mix(vec3(0.065, 0.044, 0.037), vec3(0.36, 0.20, 0.14), heat);
    ROUGHNESS = 0.85;
    EMISSION = mix(vec3(0.23, 0.095, 0.052), vec3(1.42, 0.89, 0.55), heat * heat) * heat
        + loaded_selvage(UV2);
    float gap = eye_depth(SCREEN_UV, INV_PROJECTION_MATRIX) + VERTEX.z;
    ALPHA = (0.21 + 0.68 * heat) * crown * veil_remnant(UV2, wick) * smoothstep(-0.008, 0.09, gap);
}
