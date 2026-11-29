shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D body_map : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D cleavage_map : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D optics_map : repeat_enable, filter_linear_mipmap;
uniform sampler2D background : hint_screen_texture, repeat_disable, filter_linear_mipmap;

void fragment() {
    vec2 uv = UV * 1.64;
    vec3 cut = texture(cleavage_map, uv).rgb;
    vec2 slope = cut.rg * 2.0 - 1.0;
    vec2 lateral_view = vec2(dot(VIEW, TANGENT), dot(VIEW, BINORMAL));
    // A second lamella lies below the split face; it slips under the lip as the view turns.
    vec2 buried_uv = uv + 0.023 * lateral_view + 0.014 * slope;
    vec3 top = texture(optics_map, uv).rgb;
    vec3 deep = texture(optics_map, buried_uv + vec2(0.27, 0.13)).rgb;
    float cleavage = smoothstep(0.12, 0.68, top.b + 0.38 * deep.b);
    vec3 body = texture(body_map, buried_uv).rgb * vec3(0.67, 0.90, 1.03);
    vec3 face = normalize(NORMAL + 0.53 * (slope.x * TANGENT + slope.y * BINORMAL));
    float thru = (0.49 - 0.31 * cleavage) * smoothstep(0.0, 0.61, dot(face, VIEW));
    vec2 offset = face.xy * vec2(VIEWPORT_SIZE.y / VIEWPORT_SIZE.x, -1.0) * 0.025 / max(1.0, -VERTEX.z);
    vec2 tap = clamp(SCREEN_UV + offset, vec2(0.001), vec2(0.999));
    ALBEDO = mix(body, vec3(0.37, 0.51, 0.55), 0.69 * cleavage) * (1.0 - thru);
    EMISSION = textureLod(background, tap, 0.8 + deep.g).rgb * vec3(0.61, 0.83, 0.92) * thru;
    ROUGHNESS = clamp(0.16 + 0.56 * top.r + 0.19 * cleavage, 0.12, 0.64);
    SPECULAR = 0.34;
    NORMAL_MAP = cut;
    NORMAL_MAP_DEPTH = 0.81;
}
