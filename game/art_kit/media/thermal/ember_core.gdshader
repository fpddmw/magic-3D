shader_type spatial;
render_mode cull_back;
uniform sampler2D crust : repeat_enable, filter_linear_mipmap;
uniform float pressure = 0.0;
uniform float split = 0.0;
uniform float retreat = 0.0;
uniform bool shell_plates = false;

void fragment() {
    vec4 stone = texture(crust, UV * 1.65);
    if (retreat > 0.01 + 0.99 * clamp(stone.b * 2.2 + stone.a * 0.4, 0.0, 0.98)) { discard; }
    float seam = stone.a;
    if (shell_plates) {
        seam = max(seam, (1.0 - smoothstep(0.02, 0.37, UV2.x)) * (0.37 + stone.b));
    }
    float opening = smoothstep(0.07, 0.88 - 0.32 * split, seam);
    float pulse = 0.91 + 0.09 * sin(TIME * 4.1 + stone.b * 11.0);
    vec2 slope = stone.rg * 2.0 - 1.0;
    NORMAL_MAP = vec3(stone.rg, 0.5 + 0.5 * sqrt(max(0.0, 1.0 - dot(slope, slope))));
    ALBEDO = vec3(0.008, 0.010, 0.013) + stone.b * stone.b * vec3(0.43, 0.44, 0.47);
    ROUGHNESS = mix(0.91 - stone.b * 0.35, 0.49, opening);
    EMISSION = mix(vec3(0.61, 0.012, 0.002), vec3(1.0, 0.19, 0.018), opening)
        * seam * (1.0 + 3.2 * opening + 2.1 * pressure + 2.8 * split) * pulse;
}
