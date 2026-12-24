shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;
uniform float clock;
uniform float bed_y;
uniform bool filament = false;
uniform vec3 gravity;
uniform vec3 light_direction = vec3(-.55,.78,.31);
varying float strength;
varying vec3 surface;

void vertex(){
    float age=max(0.,clock-INSTANCE_CUSTOM.w);
    vec3 v=INSTANCE_CUSTOM.xyz;
    vec3 outward=normalize(COLOR.rgb*2.-1.);
    float pull=COLOR.a;
    float size=max(.001,length(MODEL_MATRIX[0].xyz));
    // Start in the local frame of the moving water. A quiet lip holds a
    // round bead a little longer. No subsequent input can turn its flight.
    float free_age=max(0.,age-mix(.044,.014,pull));
    float launch=mix(.4,1.14,pull);
    vec3 drift=v*(age-.07*free_age)+outward*(free_age*launch)+gravity*(.5*free_age*free_age);
    vec3 speed=v+(launch*outward+gravity*free_age)*smoothstep(0.,.038,free_age);
    float height=MODEL_MATRIX[3].y+drift.y-bed_y;
    float end=filament?.148:mix(.268,.284,pull);
    strength=(1.-smoothstep(end*.53,end,age))*smoothstep(0.,size,height);
    float open=smoothstep(0.,.034,age);
    vec3 axis=normalize(speed+vec3(.00001));
    vec3 side=normalize(cross(axis,abs(axis.y)<.97?vec3(0.,1.,0.):vec3(1.,0.,0.)));
    mat3 basis=mat3(side,axis,cross(side,axis));
    float neck=1.-smoothstep(.043,.12,free_age);
    vec3 scale=vec3(1.,.71+.53*pull*neck,1.);
    if(filament){
        // The tapered end follows an earlier point in the same short
        // flight. It can narrow and let go, never span back to the source.
        float behind=.5-VERTEX.y;
        float long_axis=1.+min(4.6,length(speed)*.034/size)*open;
        float thin=mix(2.3,5.3,neck)*(1.-.6*behind*open);
        scale=vec3(thin,long_axis,thin);
        float lag=min(age,behind*long_axis*size/max(.1,length(speed)));
        drift+=gravity*(.5*lag*lag);
    }
    surface=basis*normalize(NORMAL/scale);
    NORMAL=surface;
    VERTEX=drift/size+basis*(VERTEX*scale)*strength*mix(.46,1.,open);
}

void fragment(){
    vec3 n=normalize(surface);
    float rim=pow(1.-clamp(dot(VIEW,NORMAL),0.,1.),2.);
    vec3 key=normalize(light_direction);
    float flash=pow(max(dot(key,n),0.),12.);
    float under=pow(max(dot(-key,n),0.),4.);
    vec3 pigment=mix(vec3(.009,.05,.12),vec3(.065,.32,.58),.5+.5*n.y);
    ALBEDO=pigment+vec3(.23,.87,1.32)*under+vec3(.78,1.08,1.39)*(1.47*rim+5.2*flash);
    ALPHA=strength*min(.98,.62+.37*rim+.51*flash+.24*under);
}
