// Translucent participants are absent from the opaque screen depth.
// Integrate a short optical chord from the same receivers as the floor.
// Return the front, optical length, and rear in the gas ray coordinates.
uniform bool matter_visible=false;
uniform sampler3D matter_field : filter_linear, repeat_disable;
uniform vec3 matter_lower;
uniform vec3 matter_extent;
uniform float matter_pitch;
uniform int extra_windows=0;
uniform sampler3D field_b : filter_linear, repeat_disable;
uniform sampler3D field_c : filter_linear, repeat_disable;
uniform vec3 lower_b;
uniform vec3 lower_c;
uniform vec3 extent_b;
uniform vec3 extent_c;

void accumulate_chord(sampler3D field,vec3 corner,vec3 size_m,vec3 p,vec3 inv,
                      vec3 dir,float last,inout vec3 chord){
    vec3 a=(corner-p)*inv,b=a+size_m*inv;
    vec3 lo=min(a,b),hi=max(a,b);
    float t=max(0.,max(lo.x,max(lo.y,lo.z)));
    float end=min(last,min(hi.x,min(hi.y,hi.z)));
    if(end<=t)return;
    float step_m=max(.66*matter_pitch,(end-t)/32.);
    for(int i=0;i<32&&t<end;i++){
        float ds=min(end-t,step_m);
        vec2 d=textureLod(field,(p+dir*(t+.5*ds)-corner)/size_m,0.).rg;
        float cover=1.-smoothstep(-.35,.22,min(d.x,d.y));
        if(cover>.01){
            chord.x=min(chord.x,t);
            chord.z=max(chord.z,t+ds);
            chord.y+=cover*ds;
        }
        t+=ds;
    }
}

vec3 foreground(vec3 p,vec3 dir,float last){
    vec3 inv=sign(dir+vec3(1.e-8))/max(abs(dir),vec3(.00001));
    vec3 chord=vec3(last,0.,0.);
    accumulate_chord(matter_field,matter_lower,matter_extent,p,inv,dir,last,chord);
    if(extra_windows>0)accumulate_chord(field_b,lower_b,extent_b,p,inv,dir,last,chord);
    if(extra_windows>1)accumulate_chord(field_c,lower_c,extent_c,p,inv,dir,last,chord);
    return chord;
}
