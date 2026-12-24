shader_type spatial;
render_mode ambient_light_disabled;
// Dim unlit recesses make incident, moving light legible. The same
// surface receives light from any source in the inspection bay.
varying vec3 pos;
uniform bool circular=false;
void vertex() {
    pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
void fragment() {
    float foot=smoothstep(.0,1.15,pos.y);
    float haze=circular?smoothstep(13.,26.,length(pos.xz)):smoothstep(6.8,16.8,-pos.z);
    float grain=fract(sin(dot(floor(pos*42.),vec3(5.1,11.02,23.95)))*4528.);
    vec3 stone=vec3(.079,.067,.058)*(.93+.14*grain)*mix(1.23,.84,foot);
    ALBEDO=stone*mix(1.,.22,haze);
    EMISSION=mix(vec3(.009,.012,.016),vec3(.011,.0145,.021),haze);
    if(circular)EMISSION+=vec3(.001,.002,.004)*foot;
    ROUGHNESS=.8;
}
void light() {
    float nl=max(0.,dot(NORMAL,LIGHT));
    DIFFUSE_LIGHT+=ATTENUATION*LIGHT_COLOR*nl*(LIGHT_IS_DIRECTIONAL?(circular?.10:.028):.205);
}
