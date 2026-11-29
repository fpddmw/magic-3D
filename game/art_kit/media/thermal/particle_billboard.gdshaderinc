varying float particle_age;
varying float frame_seed;

// Camera-facing width and a world-up axis. In-plane particle spin cannot turn the plume over.
void vertex() {
    vec3 camera_right = INV_VIEW_MATRIX[0].xyz;
    vec3 right = normalize(vec3(camera_right.x, 0.0, camera_right.z) + vec3(0.00001, 0.0, 0.0));
    vec3 up = vec3(0.0, 1.0, 0.0);
    vec3 facing = cross(right, up);
    mat4 billboard = mat4(vec4(right * length(MODEL_MATRIX[0].xyz), 0.0),
        vec4(up * length(MODEL_MATRIX[1].xyz), 0.0), vec4(facing, 0.0), MODEL_MATRIX[3]);
    MODELVIEW_MATRIX = VIEW_MATRIX * billboard;
    MODELVIEW_NORMAL_MATRIX = mat3(VIEW_MATRIX) * mat3(right, up, facing);
    particle_age = clamp(INSTANCE_CUSTOM.y, 0.0, 1.0);
    frame_seed = INSTANCE_CUSTOM.z;
}
