shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://art_kit/B_media/thermal/blackbody.gdshaderinc"
uniform sampler2D crust : repeat_enable, filter_linear_mipmap;
instance uniform float strength = 1.0;
void fragment() {
    vec4 bed = texture(crust, UV);
    float seam = smoothstep(0.018, 0.43, bed.a);
    float heat = mix(0.25, 0.47, strength) + 0.065 * sin(COLOR.b * 12.0 + TIME * 2.3);
    ALBEDO = mix(vec3(0.008,0.009,0.009), vec3(0.034,0.031,0.029), bed.b);
    ROUGHNESS = 0.89;
    SPECULAR = 0.17;
    EMISSION = fire_radiance(clamp(heat, 0.08, 0.90)) * (0.018 + seam * 0.90 + COLOR.r * (0.31 + 0.80 * bed.b));
}
