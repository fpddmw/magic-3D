shader_type particles;
render_mode disable_velocity;
uniform vec3 nucleus;
uniform bool from_floor = false;
uniform bool hot = false;
uniform vec3 triangle_a;
uniform vec3 triangle_b;
uniform vec3 triangle_c;
uniform float drain = 1.0;

float rand(uint seed) {
    seed = (seed ^ (seed >> 16u))*2246822519u;
    seed = (seed ^ (seed >> 13u))*3266489917u;
    return float(seed ^ (seed >> 16u)) / 4294967295.;
}
void start(){
    uint id = NUMBER*11u+RANDOM_SEED;
    float a = rand(id), b = rand(id+1u), c = rand(id+2u);
    vec3 origin;
    if (from_floor) {
        float angle = TAU*(floor(a*7.)/7.+(b-.5)*.066+.043*sin(c*4.));
        origin = vec3(cos(angle),0.,sin(angle))*mix(1.45,3.9,c) + vec3(0.,.035,0.);
    } else {
        float s = sqrt(a);
        origin = (1.-s)*triangle_a + s*((1.-b)*triangle_b+b*triangle_c);
    }
    CUSTOM = vec4((EMISSION_TRANSFORM*vec4(origin,1.)).xyz,0.);
    TRANSFORM = mat4(1.);
    TRANSFORM[3].xyz = CUSTOM.xyz;
    COLOR = vec4(c,rand(id+4u),hot ? .5 : 0.,0.);
}
vec3 stream(vec3 start_p, float age, float r){
    vec3 d = start_p - nucleus;
    // On a logarithmic spiral the tangential/radial speed ratio is constant.
    // Shrinking radius quadratically increases both speeds towards the horizon.
    float radial = 1.-age*age;
    float twist = -log(max(.0001,radial))*(.91+.30*r);
    vec2 plane = mat2(vec2(cos(twist),sin(twist)),vec2(-sin(twist),cos(twist)))*d.xz;
    return nucleus + vec3(plane.x*radial,d.y*(1.-pow(age,1.28)),plane.y*radial);
}
void process(){
    CUSTOM.w += DELTA;
    float u = clamp(CUSTOM.w/(LIFETIME*(.70+.30*COLOR.r)),0.,1.);
    vec3 p = stream(CUSTOM.xyz,u,COLOR.r);
    vec3 travel = stream(CUSTOM.xyz,min(.9999,u+.001),COLOR.r)-p;
    TRANSFORM[3].xyz = p;
    TRANSFORM[1].xyz = normalize(travel+vec3(.000001));
    COLOR.a = smoothstep(0.,.075,u)*(1.-smoothstep(.90,1.,u))*drain;
    if (u>=1.) { ACTIVE = false; }
}
