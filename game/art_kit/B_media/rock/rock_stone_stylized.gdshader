shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D paint : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D relief_roughness : repeat_enable, filter_linear_mipmap;
uniform vec4 worn_edge : source_color = vec4(0.455, 0.535, 0.565, 1.0);
uniform vec4 moss : source_color = vec4(0.125, 0.161, 0.132, 1.0);
uniform bool enable_vertex_moss = false;
uniform bool enable_vertex_edge_wear = false;

void fragment() {
    vec4 pigment_tex = texture(paint, UV);
    vec4 pack = texture(relief_roughness, UV);
    float edge_mask = enable_vertex_edge_wear ? clamp(COLOR.r, 0.0, 1.0) : smoothstep(0.68, 0.92, pack.r);
    float wet = enable_vertex_moss ? clamp(COLOR.g * (1.0 - smoothstep(0.35, 0.90, pigment_tex.a)), 0.0, 1.0) : 0.0;
    vec3 pigment = pigment_tex.rgb * mix(0.88, 1.08, clamp(COLOR.b, 0.0, 1.0));
    vec3 glazed = mix(mix(pigment, worn_edge.rgb, edge_mask * 0.24), moss.rgb, wet * 0.37);
    float peak = min(max(max(glazed.r, glazed.g), glazed.b), 0.315);
    ALBEDO = clamp(glazed, vec3(min(peak * 0.75, peak * 0.61 + 0.0014)), vec3(peak));
    vec2 slope = pack.rg * 2.0 - 1.0;
    NORMAL_MAP = normalize(vec3(slope, 1.0)) * 0.5 + 0.5;
    NORMAL_MAP_DEPTH = 1.05;
    ROUGHNESS = mix(clamp(pack.b, 0.48, 0.88), 0.24, wet);
    SPECULAR = mix(0.20, 0.36, wet);
    AO = clamp(min(pigment_tex.a, mix(0.56, 1.0, clamp(COLOR.r, 0.0, 1.0))), 0.35, 1.0);
    METALLIC = 0.0;
}
