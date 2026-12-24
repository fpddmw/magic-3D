shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;
uniform sampler3D occupancy : filter_linear, repeat_disable;
uniform sampler2D scene : hint_screen_texture, filter_linear, repeat_disable;
uniform vec3 lower;
uniform vec3 extent;
uniform float pitch;
uniform float clock;
uniform float bed_y;
uniform bool pure_clay;
uniform vec3 light_direction;
varying vec3 radial;
varying float life;
varying float opening;

void vertex(){
    float age=max(0.,clock-INSTANCE_CUSTOM.w);
    float diameter=max(.00001,length(MODEL_MATRIX[0].xyz));
    float t=age/(.096+diameter*3.6);
    vec3 seed=MODEL_MATRIX[3].xyz;
    vec3 site=seed+age*INSTANCE_CUSTOM.xyz;
    // Intersect the local vertical with the live upper interface. No
    // membrane on a dry patch, through a crust or on a detached vapour.
    float top=bed_y;
    vec3 coord=vec3(site.x,max(site.y-.48*pitch,bed_y+.105*pitch),site.z);
    bool open=true;
    for(int k=0;k<10;k++){
        vec3 uv=(coord-lower)/extent;
        if(all(greaterThan(uv,vec3(0.)))&&all(lessThan(uv,vec3(1.)))){
            vec2 q=textureLod(occupancy,uv,0.).xy;
            if(q.x<.02)open=false;
            if(q.y<.01)top=coord.y-q.y*pitch;
        }
        coord.y+=pitch*.225;
    }
    float burst=smoothstep(.72,.98,t);
    float born=smoothstep(0.,.49,t);
    life=(t<1.&&open&&top>bed_y?1.:0.)*smoothstep(0.,.16,t)*(1.-smoothstep(.82,1.,t));
    vec3 d=normalize(VERTEX*vec3(1.52,1.,1.72));
    vec3 scale=vec3(.47+.31*burst,.17+.33*born-.43*burst,.5+.31*burst);
    vec3 lip=d*scale*mix(.29,1.,born)*life;
    radial=d;
    opening=burst;
    VERTEX=(vec3(site.x,top,site.z)-seed)/diameter+lip;
    if(life==0.)VERTEX=vec3(0.);
    NORMAL=normalize(d/scale);
}

void fragment(){
    if(life<=.001)discard;
    vec3 n=normalize(NORMAL);
    float rim=pow(1.-max(0.,dot(n,VIEW)),2.);
    float pearl=pow(max(0.,dot(normalize(radial),normalize(light_direction))),25.);
    float flash=pow(max(0.,dot(reflect(-VIEW,n),mat3(VIEW_MATRIX)*normalize(light_direction))),17.);
    float edge=smoothstep(.02,.35,radial.y);
    vec3 under=textureLod(scene,SCREEN_UV-.004*n.xy,0.).rgb;
    vec3 skin=under*(.64+.44*rim)+vec3(.045,.051,.054)*(.33+edge);
    skin+=vec3(1.,1.02,1.04)*(.34*rim+pearl*.42+flash*2.1);
    ALBEDO=pure_clay?vec3(.28+.56*pearl+.23*edge):skin;
    ALPHA=life*smoothstep(-.07,.10,radial.y)*(pure_clay?1.:min(.95,.24+.53*rim+.5*pearl+flash))*(1.-opening*smoothstep(.37,.92,radial.y));
}
