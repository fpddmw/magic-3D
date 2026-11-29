shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform sampler2D erosion : repeat_enable, filter_linear_mipmap;
uniform float phase;
uniform float retreat;
varying vec3 local;
void vertex() { local=normalize(VERTEX); }
void fragment() {
    if (retreat>.997) { discard; }
    float facing=clamp(abs(dot(normalize(NORMAL),VIEW)),0.,1.);
    float a=atan(local.y,local.x);
    float tide=.5+.5*cos(3.*a+.52*sin(7.*a)-.14*phase);
    float chips=texture(erosion,vec2(a*.21-phase*.008,local.z*.40+.27)).r;
    float edge=pow(1.-facing,8.)*(.07+2.15*pow(tide,2.4))*(.15+1.55*chips)*(.40+.60*smoothstep(-.70,.48,sin(57.*a+3.1*sin(21.*a))));
    ALBEDO=vec3(.00035,.00037,.00044)+vec3(1.07,1.035,1.0)*edge;
}
