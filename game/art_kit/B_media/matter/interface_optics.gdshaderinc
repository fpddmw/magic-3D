#include "ice_optics.gdshaderinc"
#include "phase_intervals.gdshaderinc"
#include "res://art_kit/B_media/water/liquid_light.gdshaderinc"
#define ADVECTED_COAT
#include "res://art_kit/B_media/water/river_paint.gdshaderinc"
#undef ADVECTED_COAT

// Both optical media see the same broad sky and two long light cards.
// The cards are evaluated in reflection space, independent of the camera.
vec3 reflected_cards(vec3 r,vec3 key,vec3 rim,float rough){
    vec3 up=normalize(vec3(.036,1.,-.09));
    vec3 side=normalize(cross(rim,up));
    vec3 axis=normalize(cross(side,rim));
    float window=dot(r,rim);
    float bar=exp(-abs(dot(axis,r))*(48.-27.*rough))*smoothstep(.53,.85,window);
    float bridge=exp(-abs(dot(side,r)+.61)*(87.-48.*rough))*smoothstep(.28,.72,window);
    float zenith=pow(max(0.,dot(r,up)),29.);
    float key_card=pow(max(0.,dot(r,key)),92.-43.*rough);
    return vec3(.50,.84,1.20)*(bar*3.+bridge*1.65+zenith*.61)+
        vec3(.94,.98,1.01)*key_card*2.7;
}

// Sample the liquid's material coordinates in the direction of transport.
// The local direction in those coordinates stretches the wash. Three soft
// projections keep the filaments continuous through a bend or a change of
// reference frame, without a clock or an arbitrary choice of a "down" axis.
vec2 wet_grain(vec3 q,float pixel){
    vec3 x=q*vec3(4.1,38.5,43.5);
    float twist=strata_noise(x*vec3(1.13,.16,.2))-.5;
    float seam=strata_noise(x+vec3(.1,.82,-.46)*twist);
    float gap=strata_noise(x*vec3(2.9,2.46,2.24)+twist*1.34);
    float ink=seam+.35*(gap-.5);
    float edge=1.-smoothstep(.005,.053+min(4.4*pixel,.053),abs(ink-.67));
    float vein=smoothstep(.57,.94,ink);
    return vec2(edge*smoothstep(.19,.72,gap)+.25*vein*vein,vein*.64+.36*gap);
}
vec2 current_strokes(vec3 uv,vec3 velocity,vec3 n,vec3 q,float pixel){
    vec3 along=velocity-n*dot(n,velocity);
    float v=length(along);
    if(v<.035)return vec2(0.);
    float reach=min(.04,pitch*1.08);
    vec3 h=along*(reach/v)/extent;
    vec3 front=textureLod(liquid_chart,uv+h,0.).xyz;
    vec3 back=textureLod(liquid_chart,uv-h,0.).xyz;
    vec3 delta=front-back;
    float lean=length(delta)/reach;
    vec3 d=abs(delta)/max(.00001,length(delta));
    vec3 blend=d*d*d*d;
    blend/=max(.0001,blend.x+blend.y+blend.z);
    vec2 ink=wet_grain(q,pixel)*blend.x+wet_grain(q.yzx,pixel)*blend.y+wet_grain(q.zxy,pixel)*blend.z;
    return ink*smoothstep(.09,1.31,v)*smoothstep(.03,.51,lean)*(1.-smoothstep(3.8,9.,lean));
}

// Extinction is integrated along the refracted ray. A wake is read in
// the water itself: compressed aerated interfaces scatter, a calm film
// passes through the receiver and a glancing edge reflects the studio.
vec3 liquid_layer(vec3 p,vec3 view,vec3 ray,vec3 n,float path_m,float front_m,float pixel){
    vec3 uv=(p-lower)/extent;
    vec4 q=textureLod(liquid_chart,uv,0.);
    vec4 motion=textureLod(current_field,uv,0.);
    float air=1.-exp(-q.a*3.3);
    float moving=smoothstep(.05,2.,length(motion.xyz));
    float strain=clamp(motion.w,0.,1.);
    float churn=clamp(strain*.63+air*.77,0.,1.);
    float mip=max(0.,log2(max(.00012,pixel)*2350.));
    RiverPaint brush=river_paint(dot(q.xyz,vec3(1.2,2.1,-.91)),
        dot(q.xyz,vec3(.35,-.83,2.52)),mip);
    vec2 streak=current_strokes(uv,motion.xyz,n,q.xyz,pixel);
    vec3 ink=q.xyz*vec3(7.4,6.,9.2);
    ink+=strata_curl(ink*.87)*.63;
    vec3 grain=strata_curl(ink*3.6);
    vec3 wash=grain+vec3(brush.wash,brush.grain.y)*.71;
    vec3 axis=motion.xyz/max(.08,length(motion.xyz));
    wash-=axis*dot(wash,axis)*(.72*moving);
    n=normalize(n+wash*(.091*moving+.132*churn));
    float ndv=clamp(dot(n,view),0.,1.);
    float rim=pow(1.-ndv,3.);
    vec3 r=reflect(-view,n);
    float key=max(0.,dot(n,light_direction));
    float high=smoothstep(-.42,.83,r.y);
    float silver=pow(clamp(.5+.5*dot(r,rim_direction),0.,1.),6.);
    float depth=1.-exp(-path_m*9.5);
    float film=1.-exp(-front_m*39.);
    vec3 inner=normalize(slope(p+ray*max(front_m,.045*pitch),false)-view*.0001);
    float returned=1.-smoothstep(.52,.88,dot(ray,inner));
    float fold=1.-smoothstep(.03,.29,abs(dot(inner,n)+.51));
    float sparkle=1.-smoothstep(.012,.083,abs(strata_noise(ink+grain*.17)-.45));
    float scatter=.17+.59*key+.24*high+.41*silver;
    vec3 deep=vec3(.001,.027,.051);
    vec3 turquoise=vec3(.008,.285,.407);
    float light=clamp(.24*returned+.21*scatter+.08*streak.y+.16*brush.broad*churn,0.,1.);
    vec3 water=mix(deep,turquoise,light*light)*(.1+.96*depth);
    water+=vec3(.004,.082,.177)*film*returned*(.26+.53*high);
    water+=vec3(.018,.29,.39)*fold*(.15+.8*depth)*(.36+.65*streak.y);
    float flecks=(.23*brush.silver+.071*brush.ribbons+.26*sparkle)*churn;
    float froth=churn*churn*(.13+.87*brush.broken);
    water+=vec3(.033,.46,.65)*streak.y*film*(.034+.37*light);
    water+=vec3(.17,.88,1.15)*streak.x*film*(.35+.16*churn+.31*high);
    water+=vec3(.12,.54,.67)*flecks*(.14+film);
    water+=vec3(.40,.858,1.01)*froth*(.067+.25*key+.12*streak.y);
    water+=vec3(.22,.82,.99)*rim*(.064+.4*silver+.21*high);
    water+=vec3(.036,.405,.46)*pow(1.-abs(dot(inner,ray)),3.)*depth;
    vec3 spec=liquid_light(n,view,moving,brush.broad,froth*.074);
    vec3 cards=reflected_cards(r,light_direction,rim_direction,churn);
    water*=.39+.61*smoothstep(.03,.31,ndv);
    // A broken front catches small, bright pieces of the same sky.
    // This response follows the opacity and visible orientation of
    // moving crests. It neither emits light nor creates new droplets.
    float cut=dot(r,rim_direction);
    float lace=smoothstep(.71,.97,cut)*smoothstep(.16,.9,brush.broken+.28*streak.y);
    float glisten=smoothstep(.27,.82,churn)*(.18+.82*high);
    float crest=lace*churn+glisten*max(0.,brush.broad+brush.silver);
    water+=vec3(.61,1.02,1.17)*crest*(.36+.55*rim);
    water+=vec3(.89,1.17,1.49)*pow(max(0.,cut),68.)*(.37+.7*moving);
    water+=spec*(.42+.38*churn)+cards*(.24+.89*rim+.12*churn);
    float key_glint=pow(clamp(dot(r,normalize(light_direction+vec3(.14,.02,.12))),0.,1.),138.);
    water+=vec3(3.3,2.42,1.57)*key_glint*(.26+.74*brush.broken);
    if(air>.025&&front_m>0.){
        vec2 lenses=trapped_air(q.xyz,ray,front_m,pixel);
        water=water*(1.-.75*air*lenses.x)+vec3(.53,.88,1.06)*air*lenses.y*.88;
    }
    return water;
}

// The outside of an advancing facet carries a continuous local chart.
// Pull the refracted direction back through its isometry, independent
// of the volume-grid spacing or of changes to the grain's centre of mass.
vec3 chart_direction(vec3 ray,vec3 n){
    vec3 dx=dFdx(entry),dy=dFdy(entry);
    vec3 a=dFdx(formation.xyz),b=dFdy(formation.xyz);
    vec3 tangent=normalize(dx);
    vec3 side=cross(n,tangent);
    vec3 axis=normalize(a);
    vec3 lateral=normalize(b-axis*dot(axis,b))*sign(dot(dy,side));
    return axis*dot(tangent,ray)+lateral*dot(side,ray)+cross(axis,lateral)*dot(n,ray);
}

// A tensile fissure is thin and dark in transmission. Once exposed, its
// rough lips return diffuse light. Both paths use the *same* material
// coordinate as the old inclusions. The cut itself is a mechanical event.
vec3 fracture_scatter(vec3 base,vec3 p,vec3 chart_p,vec3 n,float pixel,float cover,float wet){
    if(!damaged)return base;
    vec2 mark;
    if(planar){
        int slot=int(formation.w+.5);
        vec4 band=texelFetch(planes,ivec2(30,slot),0);
        vec2 dose=texelFetch(planes,ivec2(31,slot),0).xy;
        mark=vec2((dot(p,band.xyz)-band.w)/pitch,dose.y>0.?-dose.y:dose.x);
    }else{
        mark=textureLod(curved,(p-lower)/extent,0.).zw;
    }
    float strength=abs(mark.y);
    if(strength<.012||abs(mark.x)>1.68)return base;
    // The field resolves *where* a fresh section is. Break up the
    // returned light in the old 3D material frame, with no second line
    // at a prescribed offset from the break.
    vec3 q=chart_p/pitch;
    float aa=clamp(pixel/pitch,.012,.19);
    float chip=strata_noise(q*2.13)-.5;
    float split=strata_noise(q*.94+vec3(chip*.29))-.5;
    float mist=strata_fog(q*2.68+vec3(split*.31));
    float rough=mix(mist,chip,smoothstep(.085,.19,aa));
    float gap=mark.x+split*.41+rough*.23;
    float width=abs(gap);
    float source=.38+.62*cover;
    float scatter=source*(.47+.62*max(dot(n,light_direction),0.));
    float dust=smoothstep(-.28,.39,split*.73+chip*.76+rough*.94);
    float lip=mark.y<0.?1.-smoothstep(.035,(planar?.32:1.07)+.4*split,width):0.;
    float chalk=lip*(.22+dust*.77)*(1.-.68*wet);
    vec3 white=vec3(.57,.89,1.23)*scatter;
    vec3 result=mix(base,white,clamp(chalk,0.,1.));
    float core=1.-smoothstep(.006,.034+aa,width);
    float filaments=seam_margin(q*1.05+vec3(split*.24));
    float fringe=1.-smoothstep(.22,1.62,width);
    float glint=(1.-smoothstep(.007,.034+aa*.74,filaments))*(.46+.38*dust);
    float return_light=source*(.19+1.08*dust)*fringe;
    result*=1.-(.73-.46*lip)*core;
    result+=vec3(.44,1.06,2.03)*return_light*(glint+.48*lip*dust+.34*core*dust);
    result+=white*(.95*lip*smoothstep(.03,.42,rough)+.45*fringe*smoothstep(.29,.45,chip));
    return mix(base,result,smoothstep(.01,.79,strength));
}

#include "solid_skin.gdshaderinc"

vec3 solid_layer(vec3 p,vec3 view,vec3 ray,vec3 n,PhasePath path,
        vec3 light_in,float pixel){
    vec3 uv=(p-lower)/extent;
    vec4 q=textureLod(chart,uv,0.);
    vec4 state=textureLod(front_data,uv,0.);
    float reach=min(.28*pitch,max(.00001,.35*(path.leave.x-path.first.x)));
    vec3 trail=textureLod(chart,uv+ray*reach/extent,0.).xyz-q.xyz;
    vec3 local_ray=length(trail)>.08*reach?normalize(trail):ray;
    float air=1.-exp(-q.a*3.7);
    float strain=clamp(state.z*.85,0.,1.);
    float wet=inspect==1?0.:state.w;
    if(planar){
        q.xyz=formation.xyz;
        local_ray=chart_direction(ray,n);
        strain=texelFetch(planes,ivec2(1,int(formation.w+.5)),0).w;
        air=0.;
    }
    float haze=1.-exp(-path.metres.x*32.);
    // Use the transported strain to sharpen the small-scale reflections.
    vec3 crystal=q.xyz*vec3(11.,7.1,10.6);
    crystal+=strata_curl(crystal*1.37)*.55;
    float cloud=strata_fog(crystal);
    vec3 grain=strata_curl(crystal*5.);
    float bend=strata_noise(crystal+grain*.25);
    float edge=abs(bend-.51);
    float filament=1.-smoothstep(.001,.024+2.*pixel,edge);
    float finer=1.-smoothstep(.001,.036,abs(cloud-.05));
    float bloom=max(0.,filament*(.28+cloud*2.)+.26*finer);
    float lens=clamp((air+strain)*1.7,0.,1.);
    float frost=planar?.16:1.;
    n=normalize(n+grain*frost*(.018+.078*lens+.05*filament));
    float cover=exposed(p,n,light_direction);
    float sun=incident_ice(p,light_direction);
    float zenith=incident_ice(p,vec3(0.,1.,0.));
    float sky=(.275+.24*n.y+.19*max(0.,dot(n,rim_direction)))*(.51+.49*cover);
    float exit_m=max(0.,path.leave.x-path.first.x);
    vec3 back=faceted?union_normal(p+ray*exit_m):slope(p+ray*exit_m,true);
    if(planar&&path.back_face.w>0.&&exit_m<=path.back_face.w+.0001)back=path.back_face.xyz;
    float defects=planar?.315+.55*strain:0.;
    float frequency=planar?5.1:1.;
    if(planar){
        vec3 lead=source_origin-p-ray*min(.13,exit_m*.45);
        if(source_flux>0.) {
            sky=source_flux/max(.0001,dot(lead,lead)+source_radius*source_radius);
            zenith=incident_ice(p,normalize(lead+vec3(.00001)));
        }
        sky*=.43+.57*cover;
        sun*=frequency;
        zenith*=frequency;
    }
    IceSample s=IceSample(q.xyz,local_ray,ray,n,back,view,path.metres.x,
        exit_m,sun,zenith,sky,wet,air,strain);
    vec3 energy=mix(vec3(.74,.79,1.18),vec3(2.91,3.42,4.74),step(.01,defects));
    vec3 color=ice_radiance(s,light_direction,rim_direction,light_energy*energy,light_in,frequency,defects);
    if(planar){
        float catch_light=path.edge*cover*(.15+sky*.86)*(.46+.74*max(0.,dot(n,light_direction)));
        color+=vec3(.51,1.3,2.82)*catch_light
            +reflected_cards(reflect(-view,n),light_direction,rim_direction,strain)*.24;
        color=frozen_surface(color,p,q.xyz,n,view,pixel,wet,strain,path.edge,cover,air);
        return fracture_scatter(color,p,q.xyz,n,pixel,cover,wet);
    }
    // Two thin layers of scattering along the *first* continuous chord.
    // Preserve open parts and old material as the freezing front passes.
    vec3 deep=crystal+local_ray*min(.066,exit_m)*7.2;
    deep+=strata_curl(deep*1.82)*.4;
    float smoke=strata_fog(deep*1.4);
    float boundary=seam_margin(deep*.73);
    float plates=1.-smoothstep(.001,.035+pixel*4.,boundary);
    float lace=1.-smoothstep(.002,.019+pixel*4.,abs(smoke+.046));
    float scatter_zone=smoothstep(-.17,.18,cloud+smoke);
    float ribbons=(plates+.68*lace)*smoothstep(.08,.58,strain+air)*(.26+.9*scatter_zone);
    float vein=1.-smoothstep(.001,.013+pixel*4.,abs(cloud+.017));
    float inside_light=smoothstep(-.2,.34,smoke+.24*cloud)*(.12+1.24*cover);
    color+=vec3(.002,.087,.6)*haze*inside_light*(air+.41)*(1.-.77*wet);
    color+=vec3(.10,.64,2.32)*ribbons*haze*(.15+inside_light);
    color+=vec3(.24,.71,1.71)*vein*air*haze*cover;
    // Thin plates transmit most of the background. Surface frosting and
    // directional return still depend on trapped air and real path length.
    vec3 reflection=reflect(-view,n);
    float grazing=1.-clamp(dot(n,view),0.,1.);
    float sky_lobe=smoothstep(.22,.95,reflection.y);
    float up=max(0.,n.y);
    float scatter=haze*(.064+sky_lobe*.32+up*.18+cover*.18);
    vec3 body=mix(vec3(.0001,.007,.085),vec3(.004,.09,.99),clamp(.44+cloud*2.6,0.,1.));
    color+=body*scatter*(.38+.95*air);
    color+=haze*vec3(.08,.46,1.93)*lens*(.019+2.24*bloom)*(.46+sky_lobe);
    float flash=max(0.,dot(n,normalize(light_direction-view*.21)));
    color+=vec3(.49,1.6,4.4)*pow(flash,82.)*(.26+.6*lens);
    color+=vec3(.13,.54,1.62)*pow(grazing,4.)*(.19+.94*sky_lobe);
    color+=reflected_cards(reflection,light_direction,rim_direction,air)*(.24+.43*grazing);
    color=frozen_surface(color,p,q.xyz,n,view,pixel,wet,strain,.0,cover,air);
    color=fracture_scatter(color,p,q.xyz,n,pixel,cover,wet);
    // Raster support is deliberately wider than a newly born film.
    // Its optical depth comes exclusively from the resolved chords.
    // Return the transmitted ray as mass vanishes. Bubbles and strained
    // lamellae scatter earlier than clear material of the same thickness.
    float extinction=106.+86.*strain+224.*air+48.*ribbons;
    float scatter_return=1.-exp(-extinction*path.metres.x);
    float rim=pow(grazing,5.)*(1.-exp(-path.metres.x*890.));
    return mix(light_in,color,scatter_return+(1.-scatter_return)*rim);
}

vec3 phase_lighting(vec3 p,vec3 n,vec3 eye,bool ice,vec2 uv,mat4 view,mat4 projection,float pixel){
    vec3 ray=refract(-eye,n,ice?.7634:.7502);
    if(dot(ray,ray)<.5)ray=-eye;
    PhasePath path=trace_material(p,n,ray,pixel);
    if(inspect==4){
        float face=max(0.,path.leave.x-path.first.x);
        return 1.-exp(-vec3(face,path.metres.y,max(0.,path.metres.x-face))*vec3(34.,8.,34.));
    }
    vec3 q=p+ray*max(path.last.x,path.last.y);
    vec4 v=projection*view*vec4(q,1.);
    vec2 target=clamp(.5+.5*v.xy/max(.0001,v.w),vec2(.001),vec2(.999));
    float limit=smoothstep(.0,.1,min(min(uv.x,uv.y),min(1.-uv.x,1.-uv.y)));
    if(textureLod(scene_depth,target,0.).r>v.z/v.w+.00001)limit=0.;
    vec3 color=textureLod(behind,mix(uv,target,limit*.81),0.).rgb;
    vec3 liquid=vec3(0.);
    vec3 through=vec3(1.);
    if(has_liquid&&(!ice||path.metres.y>.00002)){
        vec3 iw=p+ray*max(0.,path.first.y);
        vec3 lw=ice?slope(iw,false):n;
        float water_exit=max(0.,path.leave.y-path.first.y);
        liquid=liquid_layer(iw,eye,ray,lw,path.metres.y,water_exit,pixel);
        through=exp(-path.metres.y*vec3(13.4,5.2,4.1))*.937;
        if(ice)color=color*through+liquid;
    }
    if(has_solid&&(ice||path.metres.x>.00002)){
        vec3 ip=p+ray*max(0.,path.first.x);
        vec3 isurf=ice?n:slope(ip,true);
        color=solid_layer(ip,eye,ray,isurf,path,color,pixel);
    }
    if(!ice)color=color*through+liquid;
    color=color*(1.-path.lens.x)+vec3(.36,.77,1.25)*path.lens.y*.84;
    // Contrast retained through filmic tonemapping.
    if(ice)color*=mix(vec3(.47,.65,1.08),vec3(1.16),smoothstep(.008,.49,max(color.r,color.g)));
    else color*=mix(vec3(.64,.91,1.12),vec3(1.17,1.10,1.05),smoothstep(.1,.66,color.g));
    return max(color,vec3(.0));
}
