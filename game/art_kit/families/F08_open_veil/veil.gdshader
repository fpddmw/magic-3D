shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_never, specular_schlick_ggx;

uniform sampler2D silk : repeat_enable, filter_linear_mipmap;
uniform sampler2D fray : repeat_disable, filter_linear_mipmap;
uniform sampler2D screen_color : hint_screen_texture, repeat_disable, filter_linear;
#include "res://art_kit/families/F08_open_veil/soft_contact.gdshaderinc"

uniform vec4 silk_dye : source_color = vec4(0.72, 0.68, 0.55, 1.0);
uniform vec4 selvage : source_color = vec4(0.93, 0.83, 0.65, 1.0);
uniform float density = 0.48;
uniform float distortion = 0.0;
uniform float absorption = 0.0;
uniform float edge_gain = 0.34;
#include "res://art_kit/families/F08_open_veil/veil_response.gdshaderinc"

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
    float hem_dist = min(domain.y, 1.0-domain.y);
    float side_dist = min(domain.x, 1.0-domain.x);
    float trim = max(1.0-smoothstep(0.002, 0.012, hem_dist), 1.0-smoothstep(0.001, 0.006, side_dist));
    float stitch = exp(-abs(hem_dist-0.025)*370.0) * (0.4 + 0.6*weave);
    float grazing = pow(1.0-clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 1.7);
    float lustre = 0.22+0.42*weave+0.36*grazing;
    float edge = clamp(trim + stitch*0.8 + grazing*0.52*weave_tension, 0.0, 1.0);
    vec3 fibre = mix(silk_dye.rgb * (0.52+lustre), selvage.rgb, edge*0.7);
    float metal_edge = edge_gain*(edge + 0.32*lustre);
    float remnant = veil_remnant(domain, gauze);
    float depth_here = -VERTEX.z;
    float depth_gap = eye_depth(SCREEN_UV, INV_PROJECTION_MATRIX)-depth_here;
    float intersection = smoothstep(-0.008,0.095,depth_gap);
    vec3 optics = vec3(0.0);
    if (distortion > 0.0) {
        vec2 bend = NORMAL.xy*0.7 + field*0.18;
        vec2 sample_uv = clamp(SCREEN_UV + bend*distortion*(0.3+lustre), vec2(0.001),vec2(0.999));
        float safe = smoothstep(0.01,0.18,eye_depth(sample_uv, INV_PROJECTION_MATRIX)-depth_here);
        optics = textureLod(screen_color, mix(SCREEN_UV,sample_uv,safe), 0.0).rgb;
        fibre *= 0.085;
    }
    ALBEDO = fibre;
    ROUGHNESS = mix(0.63, 0.33, lustre);
    SPECULAR = (1.0-absorption)*0.36;
    vec3 dark_nap = absorption * vec3(0.012,0.010,0.019) * (0.24+0.66*lustre+0.10*gauze);
    EMISSION = dark_nap + optics*(0.94-0.12*edge) + selvage.rgb*metal_edge + loaded_selvage(domain);
    ALPHA = clamp(density*(0.53+0.38*weave+0.29*gauze)+edge*0.27+absorption*0.29,0.0,0.98)
        * remnant * intersection;
}
