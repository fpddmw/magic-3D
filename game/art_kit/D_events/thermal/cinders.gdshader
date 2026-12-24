shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;
uniform bool pure_clay = false;
varying vec2 state;
void vertex(){
    state=INSTANCE_CUSTOM.rg;
}
void fragment(){
    float k=state.x;
    vec3 hot=mix(vec3(.67,.017,.0004),vec3(24.,5.8,.38),k*k);
    float facet=.71+.34*abs(NORMAL.y);
    ALBEDO=pure_clay ? vec3(facet) : hot*facet*sqrt(state.y)*k;
}
