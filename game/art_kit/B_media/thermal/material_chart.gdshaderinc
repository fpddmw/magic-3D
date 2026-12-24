uniform bool show_heat = true;
uniform sampler2D measurements : repeat_disable, filter_nearest;
instance uniform vec2 chart_range = vec2(0.);

// In the formation chart of each disconnected solid.
// R kelvin, G consumed raw fraction, B carbon, A bound water.
vec4 material_state(vec3 rest){
    // The exterior is triangulated at the material cells. Interpolate
    // here, never in camera space, and only within this connected piece.
    vec4 result=vec4(0.);
    float total=0.;
    for(int i=int(chart_range.x);i<int(chart_range.y);i++){
        vec3 d=texelFetch(measurements,ivec2(0,i),0).xyz-rest;
        float w=.00002+dot(d,d);
        w=1./(w*w);
        result+=texelFetch(measurements,ivec2(1,i),0)*w;
        total+=w;
    }
    return result/max(.000001,total);
}
