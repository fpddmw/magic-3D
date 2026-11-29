// Optional displacement of a compliant surface. Both material passes use the
// same local coordinates and a metre-based radius, including on scaled hosts.
instance uniform vec4 surface_region : instance_index(0) = vec4(0.0);
instance uniform vec3 surface_travel : instance_index(1) = vec3(0.0);

vec3 surface_offset(vec3 vertex, mat4 model) {
    vec3 d = mat3(model) * (vertex - surface_region.xyz);
    return surface_travel * exp(-dot(d, d) / max(0.0001, surface_region.w * surface_region.w));
}
