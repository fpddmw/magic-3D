shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D body_map : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D relief_map : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D optics_map : repeat_enable, filter_linear_mipmap;
uniform sampler2D background : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float tile_scale : hint_range(0.25, 4.0) = 1.25;
uniform float transmission : hint_range(0.0, 1.0) = 0.72;

void fragment() {
    vec2 uv = UV * tile_scale;
    vec3 optics = texture(optics_map, uv).rgb;
    vec3 micro = texture(relief_map, uv).rgb;
    vec3 facet = normalize(NORMAL + (TANGENT * (micro.x - 0.5) + BINORMAL * (micro.y - 0.5)) * 0.65);
    float grazing = pow(1.0 - clamp(dot(facet, VIEW), 0.0, 1.0), 5.0);
    float frost = smoothstep(0.045, 0.46, optics.g);
    float through = mix(transmission, 0.26, frost) * (1.0 - grazing);
    vec2 aspect = vec2(VIEWPORT_SIZE.y / VIEWPORT_SIZE.x, -1.0);
    vec2 shift = facet.xy * aspect * 0.018 / max(1.0, -VERTEX.z);
    vec3 transmitted = textureLod(background, clamp(SCREEN_UV + shift, vec2(0.001), vec2(0.999)), 1.1 * frost).rgb;
    vec3 body = texture(body_map, uv).rgb;
    ALBEDO = mix(body, vec3(0.48, 0.59, 0.60), frost * 0.42) * (1.0 - through);
    // Carry only existing background radiance through the ice.
    EMISSION = transmitted * vec3(0.69, 0.88, 0.93) * through;
    ROUGHNESS = optics.r;
    SPECULAR = 0.34;
    NORMAL_MAP = micro;
    NORMAL_MAP_DEPTH = 0.58;
}
