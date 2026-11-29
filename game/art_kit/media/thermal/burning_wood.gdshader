shader_type spatial;
render_mode cull_back;
uniform sampler2D oak : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D coal : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D oak_relief : repeat_enable, filter_linear_mipmap;
uniform sampler2D char_relief : repeat_enable, filter_linear_mipmap;
uniform float moisture : hint_range(0.0, 1.0) = 0.0;
uniform float char_fraction : hint_range(0.0, 1.0) = 0.0;
uniform float incandescence : hint_range(0.0, 1.0) = 0.0;
uniform vec3 beam_center = vec3(0.0);
uniform vec3 beam_size = vec3(1.8, 0.56, 0.78);
uniform float ignition_x = 0.0;

varying vec3 beam_position;
varying vec3 face;

void vertex() {
    beam_position = (VERTEX - beam_center) / max(beam_size, vec3(0.0001));
    face = NORMAL;
}

void fragment() {
    vec3 axis = abs(normalize(face));
    float across = axis.y > axis.z ? beam_position.z : beam_position.y;
    vec2 grain_uv = vec2(across * 0.86 + 0.5, beam_position.x * 1.31 + 0.5);
    if (axis.x > max(axis.y, axis.z)) { grain_uv = beam_position.zy * 0.74 + 0.5; }
    vec4 fiber = texture(oak_relief, grain_uv);
    vec4 crust = texture(char_relief, grain_uv);
    float distance_from_ignition = 0.64 * abs(beam_position.x - ignition_x) + 0.71 * abs(across);
    float front = mix(-0.37, 1.37, char_fraction) + (fiber.a - 0.5) * 0.23 + crust.a * 0.12;
    float burned = smoothstep(distance_from_ignition - 0.07, distance_from_ignition + 0.07, front);
    float liquid = moisture * (0.83 + 0.17 * fiber.a);
    ALBEDO = mix(texture(oak, grain_uv).rgb, texture(coal, grain_uv).rgb, burned)
        * mix(vec3(1.0), vec3(0.31, 0.36, 0.42), liquid);
    ROUGHNESS = mix(mix(fiber.b, crust.b, burned), 0.115, liquid);
    SPECULAR = mix(0.34, 0.78, liquid);
    CLEARCOAT = liquid * 0.86;
    CLEARCOAT_ROUGHNESS = 0.16;
    vec2 slope = (mix(fiber.rg, crust.rg, burned) * 2.0 - 1.0) * (1.0 - 0.56 * liquid);
    // Derive the tangent frame from our grain projection (the H01 model uses an atlas UV).
    vec3 tx = cross(dFdy(VERTEX), NORMAL);
    vec3 ty = cross(NORMAL, dFdx(VERTEX));
    vec3 along_u = tx * dFdx(grain_uv).x + ty * dFdy(grain_uv).x;
    vec3 along_v = tx * dFdx(grain_uv).y + ty * dFdy(grain_uv).y;
    float norm = inversesqrt(max(1e-12, max(dot(along_u, along_u), dot(along_v, along_v))));
    NORMAL = normalize(NORMAL + (along_u * slope.x - along_v * slope.y) * norm);
    float ember = crust.a * burned * incandescence * (1.0 - moisture);
    float pulse = 0.94 + 0.06 * sin(TIME * 3.8 + grain_uv.y * 8.0);
    EMISSION = vec3(3.8, 0.13 + 0.45 * crust.a, 0.018) * ember * pulse;
}
