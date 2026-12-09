shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_never, specular_schlick_ggx;

uniform sampler2D silk : repeat_enable, filter_linear_mipmap;
uniform sampler2D fray : repeat_disable, filter_linear_mipmap;
uniform sampler2D screen_color : hint_screen_texture, repeat_disable, filter_linear;
#include "res://art_kit/A_carriers/F08_open_veil/soft_contact.gdshaderinc"

uniform vec4 silk_dye : source_color = vec4(0.72, 0.68, 0.55, 1.0);
uniform vec4 selvage : source_color = vec4(0.93, 0.83, 0.65, 1.0);
uniform float density = 0.48;
uniform float distortion = 0.0;
uniform float absorption = 0.0;
uniform float edge_gain = 0.34;
#include "res://art_kit/A_carriers/F08_open_veil/veil_response.gdshaderinc"

void vertex() {
    VERTEX += surface_offset(VERTEX, MODEL_MATRIX);
    VERTEX += veil_sag(UV2, MODEL_MATRIX);
}

void fragment() {
    vec2 domain = clamp(UV2, vec2(0.0), vec2(1.0));
    vec2 field = texture(silk, UV).rg * 2.0 - 1.0;
    float drift = 0.009 * sin(art_clock * 0.8 + domain.y * 4.0);
    float weave = texture(silk, UV + drift * field + vec2(0.0, art_clock * 0.014)).b;
    float gauze = texture(fray, UV).r;
    NORMAL = normalize(NORMAL + (TANGENT * field.x + BINORMAL * field.y) * 0.22);

    // Sculpted arched gothic crest & frayed outer wing silhouette (breaks straight rectangular tarp edges!)
    float x_abs = abs(domain.x * 2.0 - 1.0);
    float top_arch = 1.0 - 0.16 * pow(x_abs, 1.8) - 0.07 * (1.0 - gauze) * (0.35 + 0.65 * x_abs);
    float side_dist = min(domain.x, 1.0 - domain.x);
    float top_gap = top_arch - domain.y;
    if (top_gap < 0.0) { discard; }
    float side_fray = smoothstep(0.0, 0.055 + 0.045 * (1.0 - gauze), side_dist);
    float crown_fray = smoothstep(0.0, 0.022 + 0.016 * (1.0 - gauze), top_gap);
    float arch_sil = side_fray * crown_fray;

    float hem_dist = min(domain.y, max(top_gap, 0.0));
    float trim = max(1.0 - smoothstep(0.002, 0.016, hem_dist), 1.0 - smoothstep(0.002, 0.014, max(side_dist - 0.04 * (1.0 - gauze), 0.0)));
    float stitch = exp(-abs(hem_dist - 0.026) * 360.0) * (0.4 + 0.6 * weave);
    float double_stitch = exp(-abs(hem_dist - 0.048) * 340.0) * (0.45 + 0.55 * weave);
    float border_band = (1.0 - smoothstep(0.015, 0.060, hem_dist)) * (0.55 + 0.45 * cos(domain.x * 84.0) * sin(hem_dist * 220.0));
    float grazing = pow(1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 1.65);
    float lustre = 0.22 + 0.46 * weave + 0.42 * grazing;
    float edge = clamp(trim + stitch * 0.85 + double_stitch * 0.68 + border_band * 0.42 + grazing * 0.56 * weave_tension, 0.0, 1.0);
    vec3 body_silk = silk_dye.rgb * mix(0.42, 1.18, clamp(0.32 * weave + 0.68 * grazing, 0.0, 1.0));
    vec3 fibre = mix(body_silk, selvage.rgb, clamp(edge * (0.72 + 0.22 * edge_gain), 0.0, 1.0));
    float remnant = veil_remnant(domain, gauze);
    float depth_here = -VERTEX.z;
    float depth_gap = eye_depth(SCREEN_UV, INV_PROJECTION_MATRIX) - depth_here;
    float intersection = smoothstep(-0.008, 0.095, depth_gap);
    float ground_band = max((1.0 - smoothstep(0.0, 0.17, max(depth_gap, 0.0))) * intersection, 1.0 - smoothstep(0.0, 0.08, domain.y));
    vec3 optics = vec3(0.0);
    if (distortion > 0.0) {
        vec2 bend = NORMAL.xy * 0.72 + field * 0.22;
        vec2 sample_uv = clamp(SCREEN_UV + bend * distortion * (0.35 + lustre), vec2(0.001), vec2(0.999));
        float safe = smoothstep(0.01, 0.18, eye_depth(sample_uv, INV_PROJECTION_MATRIX) - depth_here);
        vec3 bg_sample = textureLod(screen_color, mix(SCREEN_UV, sample_uv, safe), 0.0).rgb;
        optics = bg_sample * mix(vec3(0.68, 0.78, 0.84), vec3(0.92, 0.97, 1.0), grazing);
        fibre *= 0.62;
    }
    fibre *= mix(1.0, 0.34, ground_band * 0.88);
    ALBEDO = fibre;
    ROUGHNESS = mix(0.64, 0.22, clamp(max(lustre * 0.85, edge), 0.0, 1.0));
    METALLIC = clamp(edge * 0.72, 0.0, 0.78);
    SPECULAR = (1.0 - absorption) * 0.52;
    vec3 dark_nap = absorption * vec3(0.012, 0.010, 0.019) * (0.24 + 0.66 * lustre + 0.10 * gauze);
    EMISSION = dark_nap + optics * (0.92 - 0.18 * edge) + loaded_selvage(domain);
    float veil_body_alpha = density * (0.50 + 0.34 * weave + 0.22 * gauze + 0.28 * grazing);
    ALPHA = clamp(veil_body_alpha + edge * 0.38 + absorption * 0.29 + ground_band * 0.28, 0.0, 0.96)
        * remnant * intersection * arch_sil;
}
