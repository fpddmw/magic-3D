shader_type particles;
render_mode disable_velocity;
#include "res://art_kit/effects/front_segments.gdshaderinc"
uniform float reach_m = 2.;
uniform bool hot = false;
uniform bool wave = false;
uniform bool follow_front = false;
uniform float front_m = 0.;
uniform float strength = 1.;
float rand(uint seed) {
    seed = (seed ^ (seed >> 16u))*2246822519u;
    seed = (seed ^ (seed >> 13u))*3266489917u;
    return float(seed ^ (seed >> 16u)) / 4294967295.;
}
void start() {
    uint id = NUMBER*13u+RANDOM_SEED;
    float angle = TAU*rand(id), a = rand(id+1u), b = rand(id+2u);
    vec3 dir = vec3(cos(angle),0.,sin(angle));
    float speed = wave ? (.93+.14*a+.10*sin(3.*angle+.7)+.07*cos(5.*angle))*reach_m : (.3+.9*a)*reach_m;
    VELOCITY = dir*speed;
    VELOCITY.y = wave ? .04+.49*b+.21*sin(3.*angle) : (hot ? (b-.38)*10. : .9+b*2.8);
    TRANSFORM = mat4(1.);
    TRANSFORM[3].xyz = EMISSION_TRANSFORM[3].xyz + dir*(wave ? .12 : .05);
    CUSTOM = vec4(TRANSFORM[3].xyz,0.);
    COLOR = vec4(b,wave ? .98 : .10+.69*rand(id+4u), hot ? .75 : .25,0.);
    // Following particles reconstruct xz from their velocity, leaving this slot free.
    if (follow_front) { CUSTOM.x = angle / TAU; }
}
void process(){
    CUSTOM.w += DELTA;
    float t = CUSTOM.w;
    float travel = wave ? 1.-exp(-3.4*t) : (1.-exp(-1.2*t))/1.2;
    vec3 p = CUSTOM.xyz+VELOCITY*travel;
    if (!wave) { p.y -= 4.9*t*t; }
    TRANSFORM[3].xyz = p;
    TRANSFORM[1].xyz = normalize(VELOCITY-vec3(0.,wave ? 0. : 9.8*t,0.));
    COLOR.a = smoothstep(0.,.027,t)*(1.-smoothstep(.17,LIFETIME,t))*smoothstep(-.07,.03,p.y);
    if (follow_front) {
        // Local-space azimuth and age survive across physics ticks. The whole
        // dust footprint trails the measured front, including during a cut.
        vec2 axis = normalize(VELOCITY.xz);
        p.xz = axis * max(0., front_m * (.94+.055*COLOR.r) - .26*t);
        p.y = max(0.,p.y);
        TRANSFORM[3].xyz = p;
        vec2 segment = front_segment(fract(CUSTOM.x));
        COLOR.a = strength * segment.x * (1.0 - .55 * segment.y)
                * smoothstep(0.,.05,t)*(1.-smoothstep(.26,LIFETIME,t));
    }
    if (p.y < -.1) { ACTIVE = false; }
}
