shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_schlick_ggx;
#include "res://art_kit/A_carriers/F08_open_veil/veil_response.gdshaderinc"
#include "res://art_kit/A_carriers/F08_open_veil/soft_contact.gdshaderinc"

uniform sampler2D relief : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D current : repeat_enable, filter_linear_mipmap;
uniform sampler2D shore : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D footprint : repeat_disable, filter_linear_mipmap;
uniform sampler2D background : hint_screen_texture, repeat_disable, filter_linear;
uniform bool veil = false;
uniform bool ribbon = false;

// Defaults preserve existing pool, ribbon and veil materials.
uniform bool use_pool_tint = false;
uniform bool emitter_reflection = false;
// A transient ViewportTexture, bound by the planar camera only when enabled.
uniform sampler2D emitter_radiance;
// Normalized mirror viewport rectangle. The default uses the entire mirror.
uniform vec4 emitter_window = vec4(0.0, 0.0, 1.0, 1.0);
uniform float pool_foam_gain : hint_range(0, 1) = 1.0;
uniform float pool_wave_frequency : hint_range(0.1, 1) = 0.48;
uniform float pool_refraction_scale : hint_range(0, 2) = 1.0;
uniform vec4 pool_tint : source_color = vec4(0.112075, 0.260067, 0.291286, 1.0);
uniform float short_wave_strength : hint_range(0.0, 0.4) = 0.22;
uniform bool pool_local_flow = false;
// UV [0,1] spans a centered, flat rectangular pool of this local size.
// Non-planar and freeform receivers use the screen-space Jacobian instead.
uniform vec2 rectangular_pool_size_m = vec2(0.0);
uniform float pool_absorption : hint_range(0.25, 4.0) = 1.0;
varying vec2 pool_meters;

const float F0 = 0.02;
const float BANK_WIDTH_M = 0.15;
varying vec3 world_point;
varying float stream_age;

void vertex() {
    stream_age = INSTANCE_CUSTOM.y;
    pool_meters = VERTEX.xz * vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[2].xyz));
    if (veil) {
        VERTEX += surface_offset(VERTEX, MODEL_MATRIX);
        VERTEX += veil_sag(UV2, MODEL_MATRIX);
        float outlet = sin(PI * clamp(UV2.x, 0.0, 1.0));
        VERTEX.y -= pour_fraction * (0.24 + 0.71 * outlet) * max(VERTEX.y, 0.0);
    }
    if (ribbon) {
        // The head leaves the outlet first, then the tail follows the same arc.
        float head = smoothstep(0.0, 0.46, stream_age);
        float tail = smoothstep(0.42, 1.0, stream_age);
        float along = mix(tail, head, UV.y);
        VERTEX.x *= mix(1.0, 0.66, along);
        VERTEX.y = -1.74 * along * along;
        float pleat = 13.0 * UV.x + along * 5.0 + INSTANCE_CUSTOM.w * TAU;
        VERTEX.z += -0.40 * along + 0.075 * sin(pleat);
        TANGENT = normalize(vec3(1.0, 0.0, 1.62 * cos(pleat)));
        BINORMAL = normalize(vec3(0.0, 3.48 * along, 0.40));
        NORMAL = normalize(cross(TANGENT, BINORMAL));
    }
    world_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 world_at_depth(vec2 at, mat4 inv_projection, mat4 inv_view) {
    float depth = textureLod(scene_depth, at, 0.0).r;
    vec4 view = inv_projection * vec4(at * 2.0 - 1.0, depth, 1.0);
    return (inv_view * vec4(view.xyz / view.w, 1.0)).xyz;
}

// The whole patch shares its basin-depth reference. A shallow actor in front of
// the bottom must not punch a puddle-shaped hole in an otherwise deep pool.
float basin_depth(vec3 point, mat4 view_projection, mat4 inv_projection, mat4 inv_view) {
    vec4 clip = view_projection * vec4(point, 1.0);
    vec2 at = clip.xy / max(clip.w, 0.001) * 0.5 + 0.5;
    if (clip.w <= 0.0 || any(lessThan(at, vec2(0.0))) || any(greaterThan(at, vec2(1.0)))) { return 0.0; }
    return point.y - world_at_depth(at, inv_projection, inv_view).y;
}

// Check the opaque receiver just beyond the nearest side of a pool.
float bank_contact(vec2 uv, vec3 point, vec3 axis_u, vec3 axis_v, mat4 view_projection, mat4 inv_projection, mat4 inv_view) {
    vec2 edges = min(uv, 1.0 - uv) * vec2(length(axis_u), length(axis_v));
    float distance_m = min(edges.x, edges.y);
    if (distance_m >= BANK_WIDTH_M) { return 0.0; }
    vec3 outward = edges.x < edges.y ? normalize(axis_u) * sign(uv.x - 0.5)
                                      : normalize(axis_v) * sign(uv.y - 0.5);
    vec3 probe = point + outward * (distance_m + 0.045);
    vec4 clip = view_projection * vec4(probe, 1.0);
    vec2 at = clip.xy / clip.w * 0.5 + 0.5;
    if (any(lessThan(at, vec2(0.0))) || any(greaterThan(at, vec2(1.0)))) { return 0.0; }
    vec3 receiver = world_at_depth(at, inv_projection, inv_view);
    float raised_bank = smoothstep(-0.002, 0.012, receiver.y - point.y);
    float offset_m = length(receiver - probe);
    return raised_bank * (1.0 - smoothstep(0.035, BANK_WIDTH_M, offset_m))
        * (1.0 - smoothstep(0.0, BANK_WIDTH_M, distance_m));
}

void fragment() {
    bool falling = veil || ribbon;
    vec2 domain = veil ? UV2 : UV;
    vec2 coordinates = falling ? domain * vec2(3.6, 0.43) : (pool_local_flow ? pool_meters : world_point.xz) * pool_wave_frequency;
    float clock = veil ? flow_offset : TIME;
    vec2 stream = texture(current, coordinates).rg - 0.5;
    // F08 UV2 rises from the hem; the particle ribbon V runs down from its outlet.
    vec2 drift = falling ? vec2(0.0, veil ? 0.51 : -0.51) : vec2(0.04, -0.024);
    vec2 flow_uv = coordinates + drift * clock + stream * 0.045;
    vec2 long_wave = texture(relief, flow_uv).rg * 2.0 - 1.0;
    vec2 detail_uv = coordinates.yx * vec2(-2.8, 2.8) + (drift.yx + vec2(0.019, 0.012)) * clock;
    vec2 short_wave = texture(relief, detail_uv).gr * 2.0 - 1.0;
    vec2 slope = long_wave * (falling ? 0.70 : 0.48) + vec2(short_wave.x, -short_wave.y) * short_wave_strength;
    vec3 facet = normalize(NORMAL + slope.x * TANGENT + slope.y * BINORMAL);
    float ndv = clamp(abs(dot(facet, VIEW)), 0.0, 1.0);
    float fresnel = F0 + (1.0 - F0) * pow(1.0 - ndv, 5.0);

    vec3 bed = world_at_depth(SCREEN_UV, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
    float depth_m = max(world_point.y - bed.y, 0.0);
    float gap = max(VERTEX.z - (VIEW_MATRIX * vec4(bed, 1.0)).z, 0.0);
    float path_m = falling ? 0.018 / max(ndv, 0.25) : min(length(world_point - bed), 12.0);
    vec2 aspect = vec2(VIEWPORT_SIZE.y / VIEWPORT_SIZE.x, -1.0);
    vec2 bend = facet.xy * aspect * (falling ? min(0.10, 0.022 + 0.018 * gap) : min(path_m, 0.85) * 0.055);
    vec2 tap = clamp(SCREEN_UV + bend * (falling ? 1.0 : pool_refraction_scale) / max(0.45, -VERTEX.z), vec2(0.001), vec2(0.999));
    float safe = smoothstep(0.0, 0.06, eye_depth(tap, INV_PROJECTION_MATRIX) + VERTEX.z);
    vec3 incident = textureLod(background, mix(SCREEN_UV, tap, safe), 0.0).rgb;
    vec3 absorb = exp(-vec3(0.54, 0.17, 0.085) * path_m * (falling ? 1.0 : pool_absorption));

    float foam = 0.0;
    float coverage = 1.0;
    if (falling) {
        float strands = texture(current, domain * vec2(3.8, 0.45) + drift * clock * 0.34).b;
        float side = min(domain.x, 1.0 - domain.x);
        coverage = smoothstep(0.0, 0.025 + 0.085 * strands, side);
        coverage *= mix(0.38, 1.0, smoothstep(0.15, 0.55, strands));
        float air = texture(shore, domain * vec2(5.0, 0.24) + drift * clock * 0.61).g;
        foam = air * (0.12 + 0.44 * smoothstep(0.40, 0.88, strands));
        if (ribbon) {
            float rivulets = texture(shore, domain * vec2(2.7, 0.13) + vec2(0.0, -clock * 0.18)).b;
            coverage *= mix(1.0, smoothstep(0.14, 0.50, rivulets), smoothstep(0.18, 0.92, domain.y));
            coverage *= smoothstep(0.0, 0.035, domain.y) * (1.0 - smoothstep(0.81 + 0.12 * strands, 1.0, domain.y));
            foam += 0.05 * strands;
        }
        if (veil) {
            float drain_order = 0.08 + 0.76 * (1.0 - domain.y) + 0.16 * strands;
            coverage *= veil_remnant(domain, strands) * smoothstep(pour_fraction - 0.01, pour_fraction + 0.02, drain_order)
                * (1.0 - smoothstep(0.975, 1.0, pour_fraction));
        } else {
            coverage *= smoothstep(0.0, 0.09, stream_age) * (1.0 - smoothstep(0.77, 1.0, stream_age));
        }
    } else {
        vec3 shore_sample = texture(shore, coordinates * 2.3 + vec2(clock * 0.015, 0.0)).rgb;
        vec3 axis_u, axis_v, center;
        if (rectangular_pool_size_m.x > 0.0 && rectangular_pool_size_m.y > 0.0) {
            axis_u = MODEL_MATRIX[0].xyz * rectangular_pool_size_m.x;
            axis_v = MODEL_MATRIX[2].xyz * rectangular_pool_size_m.y;
            center = MODEL_MATRIX[3].xyz;
        } else {
            vec2 dx = dFdx(UV), dy = dFdy(UV);
            float det = dx.x * dy.y - dy.x * dx.y;
            float inv_det = sign(det) / max(abs(det), 1e-12);
            axis_u = (dFdx(world_point) * dy.y - dFdy(world_point) * dx.y) * inv_det;
            axis_v = (dFdy(world_point) * dx.x - dFdx(world_point) * dy.x) * inv_det;
            center = world_point + (0.5 - UV.x) * axis_u + (0.5 - UV.y) * axis_v;
        }
        mat4 vp = PROJECTION_MATRIX * VIEW_MATRIX;
        float reference = basin_depth(center, vp, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
        float pool = smoothstep(0.18, 0.38, max(depth_m, reference));
        float patch = texture(footprint, clamp(UV + (stream * 0.013), vec2(0.0), vec2(1.0))).a;
        vec3 bed_normal = cross(dFdx(bed), dFdy(bed));
        float vertical = 1.0 - abs(bed_normal.y) / max(length(bed_normal), 1e-8);
        float contact = max(bank_contact(UV, world_point, axis_u, axis_v, vp, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX),
                            vertical * (1.0 - smoothstep(0.0, BANK_WIDTH_M, path_m)));
        coverage = max(contact, mix(smoothstep(0.06, 0.72, patch), 1.0, pool));
        float lip = (1.0 - pool) * (1.0 - smoothstep(0.26, 0.88, patch));
        foam = pool_foam_gain * shore_sample.g * clamp(contact + 0.36 * lip, 0.0, 1.0);
        // Anchor projected caustics to the opaque pool floor, attenuating with depth.
        vec2 bed_domain = bed.xz;
        if (pool_local_flow) {
            vec3 offset = bed - world_point;
            bed_domain = pool_meters + vec2(dot(offset, normalize(MODEL_MATRIX[0].xyz)),
                                           dot(offset, normalize(MODEL_MATRIX[2].xyz)));
        }
        float focus = texture(shore, bed_domain * 0.73 + long_wave * 0.043 + drift * clock * 0.33).b;
        incident *= 1.0 + 0.24 * focus * focus * exp(-depth_m * 1.7) * smoothstep(0.025, 0.16, depth_m);
        incident *= mix(1.0, 0.55, max(contact, (1.0 - pool) * 0.64));
    }
    ALBEDO = (use_pool_tint ? pool_tint.rgb : vec3(0.012, 0.055, 0.069)) * (1.0 - absorb) + vec3(0.68, 0.73, 0.72) * foam;
    EMISSION = incident * absorb * (1.0 - fresnel) * (1.0 - foam);
    if (emitter_reflection && !falling) {
        // Reflecting the view basis in a plane reverses its handedness.
        vec2 mirrored_uv = vec2(1.0 - SCREEN_UV.x, SCREEN_UV.y);
        vec2 perturbed = mirrored_uv + vec2(-facet.x + NORMAL.x, facet.y - NORMAL.y) * aspect * 0.13;
        perturbed = (clamp(perturbed, vec2(0.001), vec2(0.999)) - emitter_window.xy) / emitter_window.zw;
        vec4 emitted = texture(emitter_radiance, clamp(perturbed, vec2(0.001), vec2(0.999)));
        // The transparent radiance target already integrated each flame by its opacity.
        EMISSION += emitted.rgb * fresnel * (1.0 - foam);
    }
    if (veil) { EMISSION += loaded_selvage(domain); }
    NORMAL_MAP = normalize(vec3(slope, 1.0)) * 0.5 + 0.5;
    // Forward+ maps dielectric SPECULAR to F0 as 0.16 * SPECULAR squared.
    SPECULAR = sqrt(F0 / 0.16);
    ROUGHNESS = mix(falling ? 0.085 : 0.062, 0.42, foam);
    ALPHA = coverage * smoothstep(0.0, 0.008, gap);
}
