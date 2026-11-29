shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, fog_disabled;
uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform float distortion = .10;
uniform float retreat = 0.;
uniform bool interior = false;
varying float screen_radius;

void vertex(){
    vec4 center = MODELVIEW_MATRIX * vec4(0.,0.,0.,1.);
    screen_radius = .5*abs(PROJECTION_MATRIX[1][1])*length(MODEL_MATRIX[0].xyz)/max(.2,-center.z);
}
float distance_at(vec2 uv, mat4 inv){
    vec4 p = inv * vec4(uv*2.-1.,texture(depth,uv).r,1.);
    return -p.z/p.w;
}
void fragment(){
    vec3 normal = normalize(NORMAL);
    float facing = clamp(dot(normal,VIEW),0.,1.);
    float belt = interior ? .75 : smoothstep(.02,.30,facing)*(1.-smoothstep(.36,.61,facing));
    vec2 aspect = vec2(VIEWPORT_SIZE.y/VIEWPORT_SIZE.x,-1.);
    vec2 bend = normal.xy*aspect*screen_radius*distortion*belt*(1.-retreat);
    vec2 tap = SCREEN_UV+bend;
    float clearance = min(distance_at(SCREEN_UV,INV_PROJECTION_MATRIX),distance_at(tap,INV_PROJECTION_MATRIX))+VERTEX.z;
    float border = min(min(tap.x,1.-tap.x),min(tap.y,1.-tap.y));
    float safe = smoothstep(.01,.20,clearance)*smoothstep(.0,.012,border);
    ALBEDO = texture(scene,SCREEN_UV+bend*safe).rgb*(interior ? vec3(.80,.86,.93) : vec3(1.));
    ALPHA = belt*safe*(1.-retreat);
}
