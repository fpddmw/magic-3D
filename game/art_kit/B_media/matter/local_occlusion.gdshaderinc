// A read-only light mask for opaque receivers on the same site.
uniform bool populated = false;
uniform sampler3D occupancy : filter_linear, repeat_disable;
uniform vec3 lower;
uniform vec3 extent;
uniform float pitch;
uniform int inspect = 0;
uniform float scale_m = 1.;
uniform vec3 light_direction = vec3(-.55,.78,.31);
uniform int extra_windows = 0;
uniform sampler3D field_b : filter_linear, repeat_disable;
uniform sampler3D field_c : filter_linear, repeat_disable;
uniform vec3 lower_b;
uniform vec3 lower_c;
uniform vec3 extent_b;
uniform vec3 extent_c;
float field_distance(sampler3D field,vec3 q){
    if(any(lessThan(q,vec3(0.)))||any(greaterThan(q,vec3(1.))))return 2.2;
    vec2 d=textureLod(field,q,0.).xy;
    return inspect==1?d.x:(inspect==2?d.y:min(d.x,d.y));
}

float nearby(vec3 p){
    float value=field_distance(occupancy,(p-lower)/extent);
    if(extra_windows>0)value=min(value,field_distance(field_b,(p-lower_b)/extent_b));
    if(extra_windows>1)value=min(value,field_distance(field_c,(p-lower_c)/extent_c));
    return value;
}

// Visual integration only. The bed receives no authority over the field.
vec2 cross_window(sampler3D field,vec3 corner,vec3 span,vec3 p,vec3 d){
    vec3 inv=1./(sign(d+vec3(1.e-8))*max(abs(d),vec3(.00001)));
    vec3 a=(corner-p)*inv;
    vec3 b=a+span*inv;
    vec3 lo=min(a,b);
    vec3 hi=max(a,b);
    float t=max(0.,max(lo.x,max(lo.y,lo.z)));
    float last=min(hi.x,min(hi.y,hi.z));
    vec2 value=vec2(0.);
    float stride=max(.78*pitch,(last-t)/33.);
    for(int i=0;i<34;i++){
        if(t>last)break;
        vec3 q=p+d*t;
        float s=field_distance(field,(q-corner)/span);
        float w=(1.-smoothstep(-.37,1.08,s))*.68;
        value.x+=w;
        value.y+=w*exp(-t/(scale_m*.35));
        t+=stride;
    }
    return value;
}

// Empty space between distant supports has no optical weight.
vec2 trace(vec3 p,vec3 d){
    vec2 value=cross_window(occupancy,lower,extent,p,d);
    if(extra_windows>0)value+=cross_window(field_b,lower_b,extent_b,p,d);
    if(extra_windows>1)value+=cross_window(field_c,lower_c,extent_c,p,d);
    return vec2(1.)-exp(-value*vec2(.42,.75));
}

