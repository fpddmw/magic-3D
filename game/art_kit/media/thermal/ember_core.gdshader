shader_type spatial;
render_mode cull_back;
uniform sampler2D crust : repeat_enable, filter_linear_mipmap;
uniform sampler2D convection : repeat_enable, filter_linear_mipmap;
uniform float pressure = 0.0;
uniform float split = 0.0;
uniform float retreat = 0.0;

void fragment() {
    vec3 stone = texture(crust, UV * 2.0).rgb;
    float glow = texture(convection, UV * 2.2 + vec2(0.0, TIME * 0.08)).b;
    if (retreat > 0.0 && stone.g * 0.81 + stone.b * 0.19 < retreat) { discard; }
    float seams = smoothstep(0.12 - split * 0.09, 0.77, stone.r) * (0.65 + 0.35 * glow);
    ALBEDO = vec3(0.12, 0.101, 0.094) * (0.4 + stone.g);
    ROUGHNESS = mix(0.87, 0.29, seams);
    EMISSION = mix(vec3(0.51, 0.17, 0.075), vec3(1.86, 1.08, 0.61), glow)
        * seams * (1.0 + pressure * 0.81 + split);
}
