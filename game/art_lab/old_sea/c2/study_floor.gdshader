shader_type spatial;
render_mode specular_disabled;

// These marks have a fixed spacing in metres. The camera follows the
// figure, so a sliding heel is easy to spot against the moving field.
uniform float advance = 0.0;
uniform bool walking = false;
uniform vec3 stone : source_color = vec3(0.345, 0.375, 0.402);
uniform vec3 line : source_color = vec3(0.528, 0.525, 0.477);
varying vec2 course;

void vertex() {
    course = VERTEX.xz;
}

float hairline(float distance_d, float width) {
    float aa = max(fwidth(distance_d), 0.0001);
    return 1.0 - smoothstep(width - aa * 0.5, width + aa * 0.7, abs(distance_d));
}

void fragment() {
    vec2 p = course - vec2(0.0, advance);
    float r = length(p);
    float marks;
    if (walking) {
        float d = abs(fract(course.y / 0.518) - 0.5) * 0.518;
        float x = abs(course.x);
        float seam = hairline(x - 0.435, 0.0012);
        float joints = hairline(d, 0.0022) * (1.0 - smoothstep(0.45, 0.46, x));
        marks = 0.42 * seam + joints;
    } else {
        marks = hairline(r - 0.545, 0.0014) + 0.38 * hairline(r - 0.56, 0.001);
    }
    ALBEDO = mix(stone, line, 0.65 * marks * (1.0 - smoothstep(0.8, 1.5, r)));
    ROUGHNESS = 0.94;
}

