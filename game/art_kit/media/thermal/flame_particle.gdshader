shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled;
#include "res://art_kit/media/thermal/particle_billboard.gdshaderinc"
#include "res://art_kit/media/thermal/flipbook.gdshaderinc"
#include "res://art_kit/media/thermal/blackbody.gdshaderinc"
#include "res://art_kit/families/F08_open_veil/soft_contact.gdshaderinc"

uniform sampler2D flame_frames : repeat_disable, filter_linear_mipmap;

void fragment() {
    vec3 flame = read_frames(flame_frames, UV, 16.0 * frame_seed + particle_age * 12.0);
    float gap = eye_depth(SCREEN_UV, INV_PROJECTION_MATRIX) + VERTEX.z;
    ALBEDO = vec3(0.022, 0.018, 0.017);
    ROUGHNESS = 0.94;
    EMISSION = fire_radiance(flame.g);
    float root = 1.0 - smoothstep(0.68 + 0.07 * flame.g, 0.93, UV.y);
    ALPHA = smoothstep(0.045, 0.82, flame.r) * root * COLOR.a * smoothstep(-0.008, 0.08, gap);
}
