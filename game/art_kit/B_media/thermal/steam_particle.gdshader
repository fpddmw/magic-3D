shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_disabled;
#include "res://art_kit/B_media/thermal/particle_billboard.gdshaderinc"
#include "res://art_kit/B_media/thermal/flipbook.gdshaderinc"
#include "res://art_kit/A_carriers/F08_open_veil/soft_contact.gdshaderinc"
#include "res://art_kit/B_media/thermal/fluid_atlas.gdshaderinc"
uniform bool use_fluid_atlas = false;
uniform sampler2D plumes : repeat_disable, filter_linear_mipmap;

void fragment() {
    vec3 cloud = use_fluid_atlas ? fluid_sample(plumes, UV, TIME * 60.0 + frame_seed * 64.0) : read_frames(plumes, UV, min(15.0, particle_age * 12.5 + 2.5 * frame_seed));
    vec2 slope = cloud.rg * 2.0 - 1.0;
    // Tilting the sheet normal by internal lobes lets point lights model the volume.
    NORMAL = normalize(NORMAL * 0.74 + TANGENT * slope.x + BINORMAL * (slope.y + 0.52 - UV.y));
    float density = smoothstep(0.008, 0.59, cloud.b);
    ALBEDO = mix(vec3(0.18, 0.17, 0.17), vec3(0.59, 0.61, 0.66), sqrt(cloud.b));
    ROUGHNESS = 1.0;
    EMISSION = vec3(0.017, 0.033, 0.059) * (1.0 - UV.y) * density;
    float gap = eye_depth(SCREEN_UV, INV_PROJECTION_MATRIX) + VERTEX.z;
    ALPHA = pow(density, 0.71) * COLOR.a * smoothstep(0.0, 0.24, gap);
}

void light() {
    float above = dot(LIGHT, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
    float lit_side = mix(UV.y, 1.0 - UV.y, smoothstep(-0.45, 0.45, above));
    float scatter = 0.24 + 0.76 * max(0.0, dot(NORMAL, LIGHT) * 0.68 + 0.32);
    vec3 incident = LIGHT_COLOR * ATTENUATION / PI;
    // A billboard integrates a finite depth of vapor. Soften the point-light
    // singularity when the emitter and the cloud overlap at the boiling front.
    float peak = max(incident.r, max(incident.g, incident.b));
    vec3 scattered = incident / (1.0 + 0.21 * peak);
    DIFFUSE_LIGHT += scattered * scatter * (0.17 + 1.36 * smoothstep(0.12, 0.90, lit_side));
}
