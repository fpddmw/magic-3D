#include "ice_strata.gdshaderinc"
#include "phase_intervals.gdshaderinc"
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

// Broad ink travels in the material chart. Extend it along *local* flow
// by sampling adjacent charts, with no rotation about a global UV origin.
// A near crossing, empty interval, or phase change stops the stroke.
float stroke(vec3 q){
    float a=dot(q,vec3(7.3,10.2,-7.5));
    float b=dot(q,vec3(3.8,-9.6,15.3));
    float wave=sin(a+1.35*sin(b));
    return .67*wave+.33*sin(b*1.31+.93*wave+.44*a);
}
float bank(vec3 uv,vec3 offset,vec3 v,vec3 q,float ink){
    vec3 other=uv+offset;
    vec4 d=textureLod(occupancy,other,0.);
    vec2 half_way=textureLod(occupancy,uv+.5*offset,0.).xy;
    vec3 sample_q=textureLod(liquid_chart,other,0.).xyz;
    float space=1.-smoothstep(.05,.46,max(half_way.y,d.y));
    space*=smoothstep(.01,.3,min(d.x,half_way.x));
    float fit=1.-smoothstep(.07,.24,length(q-sample_q));
    vec3 flow=textureLod(current_field,other,0.).xyz;
    fit*=1.-smoothstep(.26,.88,length(v-flow));
    return mix(ink,stroke(sample_q),space*fit);
}

// Material-space strokes. Separate deformation from transport: even a
// rapidly translating quiet body must not manufacture white water.
vec4 moving_finish(vec3 p,float pixel,out vec3 accents){
    vec3 uv=(p-lower)/extent;
    vec4 q=textureLod(liquid_chart,uv,0.);
    vec4 flow=textureLod(current_field,uv,0.);
    float air=1.-exp(-max(0.,q.w)*2.2);
    float shear=smoothstep(.008,.55,flow.w);
    float breaking=shear*(.38+.62*air);
    float mip=max(0.,log2(max(.00012,pixel)*1540.));
    vec3 axis=flow.xyz/max(.09,length(flow.xyz));
    // Large low-frequency pools of pigment, interrupted by small
    // highlights on the same moving chart. Suppress unresolved marks
    // where two distant material coordinates become neighbours.
    float footprint=max(length(dFdx(q.xyz)),length(dFdy(q.xyz)));
    float coherent=1.-smoothstep(.012,.10,footprint);
    mip=max(mip,log2(1.+footprint*385.));
    float s=dot(q.xyz,vec3(1.16,1.56,-.88));
    float t=dot(q.xyz,vec3(.48,-1.31,2.79));
    RiverPaint brush=river_paint(s,t,mip);
    vec3 curl=strata_curl(q.xyz*vec3(6.3,9.7,12.3));
    vec3 wash=vec3(brush.wash,brush.grain.y)+.72*curl;
    wash+=strata_curl(q.xyz*vec3(27.,59.,37.)+wash)*.46*(1.-smoothstep(.002,.009,pixel))*coherent;
    wash-=axis*dot(axis,wash)*.87;
    if(fresh_water&&water_paint>0.){
        float ink=stroke(q.xyz);
        vec3 offset=axis*(pitch*2.32)/extent;
        float pool=.48*ink+.26*(bank(uv,offset,flow.xyz,q.xyz,ink)+bank(uv,-offset,flow.xyz,q.xyz,ink));
        float spread=smoothstep(.014,.21,length(flow.xyz));
        float cloth=mix(.5,clamp(.51+.52*pool+.15*brush.broad+.14*curl.z,0.,1.),coherent);
        float glint=clamp(.45*brush.broken+.82*brush.silver+.64*brush.ribbons+.16*brush.bubbles,0.,1.);
        float grain=water_grain*spread*coherent;
        accents=vec3(mix(.42,cloth,spread),glint*grain,breaking);
        float change=(.087+.143*shear+.062*air)*grain;
        float foam=(.043*air+.148*breaking)*glint*grain;
        return vec4(wash*change,foam);
    }
    float movement=smoothstep(.095,1.7,length(flow.xyz));
    float ripple=(.135*movement+.22*shear+.076*air)*(.45+.55*coherent);
    float pool=clamp(.48+.46*brush.broad+.48*curl.z,0.,1.);
    float white=clamp(brush.broken*.82+brush.ribbons*.6+brush.silver+.35*brush.bubbles,0.,1.);
    accents=vec3(mix(.45,pool,coherent),white*coherent*smoothstep(.04,.68,length(flow.xyz)+shear*.42),breaking);
    return vec4(wash*ripple,clamp((.078*air+.26*breaking)*white*(.16+.84*coherent),0.,1.));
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
        vec4 dose=texelFetch(planes,ivec2(31,slot),0);
        mark=vec2((dot(p,band.xyz)-band.w)/pitch,dose.y>0.?-dose.y:dose.x);
        if(dose.w>.5){
            // Keep each scar on the actual patch left in this grain.
            // A long face can have a tiny bonded corner.
            float score=1.e6;
            for(int j=0;j<min(28,int(dose.w));j++){
                vec4 lip=texelFetch(planes,ivec2(35+2*j,slot),0);
                vec4 patch_site=texelFetch(planes,ivec2(36+2*j,slot),0);
                float distance_to_lip=(dot(p,lip.xyz)-lip.w)/pitch;
                float reach=sqrt(abs(patch_site.w)*.318309886)/pitch;
                float rim=max(0.,length(p-patch_site.xyz)/pitch-reach*1.32);
                float rank=abs(distance_to_lip)+rim;
                if(rank<score){
                    score=rank;
                    mark=vec2(distance_to_lip,-sign(patch_site.w)*(1.-smoothstep(.08,1.2,rim)));
                }
            }
        }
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
    vec3 white=vec3(.65,.79,.88)*scatter;
    vec3 result=mix(base,white,clamp(chalk,0.,1.));
    float core=1.-smoothstep(.006,.034+aa,width);
    float filaments=seam_margin(q*1.05+vec3(split*.24));
    float fringe=1.-smoothstep(.22,1.62,width);
    float glint=(1.-smoothstep(.007,.034+aa*.74,filaments))*(.46+.38*dust);
    float return_light=source*(.19+1.08*dust)*fringe;
    result*=1.-(.73-.46*lip)*core;
    result+=vec3(.56,.82,1.06)*return_light*(glint+.48*lip*dust+.34*core*dust);
    result+=white*(.95*lip*smoothstep(.03,.42,rough)+.45*fringe*smoothstep(.29,.45,chip));
    return mix(base,result,smoothstep(.01,.79,strength));
}

#include "solid_skin.gdshaderinc"

// Continue the ray beyond the last exit for a short distance. Don't drag
// an intervening silhouette (or the clamped border texel) into the lens.
vec2 refracted_uv(vec2 uv,vec4 exit_clip,vec4 extension){
    vec4 hit=exit_clip+extension;
    vec2 target=.5+.5*hit.xy/max(.0001,hit.w);
    vec2 edge=min(target,1.-target);
    float guard=smoothstep(0.,.047,min(edge.x,edge.y));
    target=mix(uv,target,guard);
    float z=textureLod(scene_depth,target,0.).r;
    float behind_exit=exit_clip.z/max(.0001,exit_clip.w)-z;
    return mix(uv,target,smoothstep(-.00001,.00002,behind_exit));
}

uniform bool has_vents = false;
uniform bool vent_marks = true;
uniform float vent_strength[16];
uniform vec4 ripples[16];
// The short wave rides on the observed surface. Age comes only from
// material steps, so pausing, interrupting or replaying preserves it.
vec3 vent_slope(vec3 p,vec3 n,float pixel) {
    vec3 tilt=vec3(0.);
    for(int i=0;i<16;i++) {
        vec4 a=ripples[i];
        vec3 offset=p-a.xyz;
        float age=.39-a.w;
        if(a.w<=0.||dot(offset,offset)>.045)continue;
        vec3 d=offset-n*dot(n,offset);
        float r=length(d);
        float w=.004+.017*age;
        float x=(r-.009-.44*age)/w;
        float wave=exp(-.5*x*x)*x-.45*exp(-1.2*(x+2.4)*(x+2.4));
        float weight=vent_strength[i]*smoothstep(.0,.046,age)*smoothstep(.0,.39,a.w);
        weight*=1.-smoothstep(.77,2.6,abs(dot(n,offset))/max(.012,pitch));
        tilt+=d/max(.0001,r)*wave*weight*(1.-smoothstep(.4,1.6,pixel/w));
    }
    return normalize(n+tilt*.42);
}

vec3 phase_lighting(vec3 p,inout vec3 n,vec3 eye,bool ice,vec2 uv,mat4 view,mat4 projection,
        float pixel,out vec2 finish){
    finish=vec2(0.);
    if(vent_marks&&has_vents&&!ice&&fresh_water)n=vent_slope(p,n,pixel);
    vec3 ray=refract(-eye,n,ice?.7634:.7502);
    PhasePath path=trace_material(p,n,ray,pixel);
    if(inspect==4){
        float face=max(0.,path.leave.x-path.first.x);
        return 1.-exp(-vec3(face,path.metres.y,max(0.,path.metres.x-face))*vec3(34.,8.,34.));
    }
    float solid=path.metres.x;
    float water=path.metres.y;
    float total=water+solid;
    float width=1.-exp(-total*85.);
    // Dye and the broad return of a wave require an appreciable chord.
    // A thin clear meniscus can still reflect at a grazing angle.
    float body=1.-exp(-water*4.2);
    float rich=mix(body*body,1.,1.-exp(-solid*94.));
    // Sample both sides of a shell independently. The mobile chart still
    // bends transmitted light through clear ice; it cannot move the skin.
    vec4 mobile=vec4(0.);
    vec3 accents=vec3(0.);
    if(water>.00001){
        mobile=moving_finish(p+ray*max(0.,path.first.y),pixel,accents);
        if(water_paint==0.)mobile*=water_grain;
        mobile*=exp(-solid*6.)*(1.-exp(-water*155.));
        if(!ice)n=normalize(n+mobile.xyz);
    }
    vec3 local=vec3(0.);
    float wet=0.,air=0.,strain=0.,frost=0.;
    vec3 ip=p+ray*max(.0,path.first.x);
    if(solid>.00001){
        vec3 at=(ip-lower)/extent;
        vec4 q=textureLod(chart,at,0.);
        vec4 state=textureLod(front_data,at,0.);
        local=planar?formation.xyz:q.xyz;
        strain=planar?texelFetch(planes,ivec2(1,int(formation.w+.5)),0).w:state.z;
        strain=clamp(strain,0.,1.);
        air=planar?0.:1.-exp(-max(0.,q.a)*3.7);
        wet=inspect==1?0.:state.w;
        frost=frozen_surface(ip,local,pixel,wet,strain,path.edge,air);
        if(ice){
            vec3 fleck=strata_curl(local*64.);
            n=normalize(n+fleck*(.013+.13*frost)*(1.-.85*wet));
        }
    }

    float cloud=clamp(.56*air+.31*strain,0.,1.);
    float scatter=1.-exp(-solid*(.4+cloud*4.8)-water*.063);
    float frost_depth=1.-exp(-solid*135.);
    float milk=clamp(frost*frost_depth+mobile.w,0.,1.);
    float skin=ice?1.-exp(-max(0.,path.leave.x-path.first.x)*215.):0.;
    float rough=mix(.063,.118+.19*cloud,skin*(1.-wet));
    finish=vec2(rough+.22*milk,clamp(milk+.12*scatter,0.,1.));
    float end_m=max(0.,max(path.last.x,path.last.y));
    vec3 tail=p+ray*end_m;
    bool rear_ice=path.last.x>path.last.y;
    vec3 back;
    if(planar&&abs(path.back_face.w-end_m)<.0001)back=path.back_face.xyz;
    else if(rear_ice&&faceted)back=union_normal(tail);
    else back=slope(tail,rear_ice);
    if(!rear_ice)back=normalize(back+mobile.xyz);
    float exit_cos=dot(ray,back);
    float returned=width*(1.-smoothstep(.57,.85,exit_cos));
    vec3 outgoing=ray-.41*(back-dot(back,ray)*ray)-mobile.xyz*.63;
    vec4 hit=projection*view*vec4(tail,1.);
    float reach=min(.93,total*2.6)*(1.-.67*returned)*rich;
    // Do not extend the lens below the bed, where we already see the stone.
    reach*=smoothstep(.0,max(.001,total*.47),tail.y-bed_y);
    vec2 projected=refracted_uv(uv,hit,projection*view*vec4(reach*outgoing,0.));
    float blur=solid*(.003+.044*cloud+.037*milk);
    float aperture=log2(max(1.,blur*abs(projection[1][1])*float(textureSize(behind,0).y)/max(.001,hit.w)));
    vec3 scene=textureLod(behind,projected,aperture).rgb;
    vec3 trans=exp(-vec3(.69,.192,.114)*water-vec3(1.19,.44,.26)*solid);
    float grazing=pow(1.-clamp(dot(n,eye),0.,1.),3.);
    vec3 reflected=reflect(-eye,n);
    float lit=.21+.79*max(0.,dot(n,light_direction));
    float sky=smoothstep(-.28,.86,reflected.y);
    float indirect=smoothstep(-.05,.96,dot(back,rim_direction));
    vec3 haze=mix(vec3(.012,.09,.125),vec3(.055,.18,.32),frost_depth);
    vec3 base=mix(scene*trans,haze*(.23+lit+.76*indirect),scatter);
    base+=vec3(.58,1.04,1.61)*(.20+lit+.88*indirect)*milk;
    // An oblique rear facet sends a band of light back through the
    // thickness. Its orientation also breaks up the outline of a wave.
    vec3 bounce=reflect(ray,back);
    float band=smoothstep(.41,.96,bounce.y);
    vec3 glow=mix(vec3(.065,.157,.19),vec3(.135,.44,.98),frost_depth);
    float critical=1.-smoothstep(.004,.052,abs(exit_cos-.65));
    base+=rich*glow*(returned*(.018+.85*band*band+(.04+.42*frost_depth)*indirect)
        +critical*width*(.08+1.13*band+.36*indirect));
    base+=reflected_cards(bounce,light_direction,rim_direction,finish.x)*returned*.75*rich;
    float fresnel=.021+.979*pow(1.-clamp(dot(n,eye),0.,1.),5.);
    base*=1.-mix(fresnel,.72*grazing,rich);
    // At the far meniscus a downward reflection still sees the floor.
    base+=scene*trans*((1.-rich)*(1.-sky)*fresnel*.74);
    float face=smoothstep(.89,1.,dot(rim_direction,reflected));
    float cap=pow(max(0.,dot(n,light_direction)),7.);
    vec3 sky_light=mix(vec3(.255,.273,.289),vec3(.36,.71,1.04),rich);
    base+=sky_light*(sky*mix(fresnel,.039+.63*grazing,rich)+face*face*mix(.09,.28,rich));
    base+=vec3(.42,1.12,1.9)*frost_depth*(.18+milk+.34*indirect)*cap;
    vec3 card=reflected_cards(reflected,light_direction,rim_direction,finish.x);
    base+=mix(mix(vec3(dot(card,vec3(.25,.6,.15))),card,.19)*fresnel,
              card*(.32+.83*grazing),rich);
    if(water>.00001){
        // Clear gaps between strokes keep the transmitted silhouette.
        // A crossing returns a deep blue shadow, a thin lip catches sky.
        // Filter the *liquid* path independently under a frozen skin.
        float pane=body*body*exp(-solid*14.);
        float depth=1.-exp(-water*11.);
        float crest=clamp(.13+.68*grazing+.31*returned+.35*accents.z,0.,1.);
        float caustic=smoothstep(.36,.93,dot(back,-n)*.51+.32*band+.39*accents.x);
        float brushlight=clamp(.17+.54*accents.x+.29*sky+.18*indirect,0.,1.);
        vec3 sea=mix(vec3(.004,.031,.084),vec3(.018,.265,.43),brushlight*brushlight);
        vec3 return_light=sea*(.48+lit+.52*sky)*depth;
        return_light+=vec3(.038,.355,.48)*caustic*depth*(.24+indirect);
        return_light+=vec3(.07,.27,.42)*crest*(.11+.7*accents.x);
        // Silver only where the light, curvature and broken marks agree.
        float silver=smoothstep(.64,1.14,accents.y+.38*critical+.28*cap);
        return_light*=.09+.94*pow(brushlight,4.)*(.28+.72*accents.z);
        return_light+=vec3(.94,1.21,1.38)*silver*silver*crest*(.13+2.25*sky+.78*indirect);
        if(fresh_water&&water_paint>0.&&!ice){
            // Light on the back of the lip is seen through the belly. Its
            // cool transmitted colour stays separate from the front silver.
            float ink=accents.x;
            float daylight=.21+.48*lit+.31*sky;
            float pool=smoothstep(.28,1.01,ink*.97+.18*band-.09*sky);
            float turn=smoothstep(.15,.94,.42*returned+.32*sky+.31*indirect+.15*lit);
            float cut=smoothstep(.46,.99,critical+.43*cap+.31*accents.y);
            float edge=smoothstep(.05,.64,grazing+.11*returned);
            vec3 pigment=mix(vec3(.001,.01,.057),vec3(.005,.193,.42),pool*pool);
            vec3 deep=pigment*(.12+daylight)*(.06+depth);
            vec3 transmitted=base*mix(vec3(.86,.95,1.),vec3(.26,.51,.84),depth*(1.-.61*turn));
            vec3 cool=vec3(.014,.43,.78)*depth*ink*ink*(.064+.52*turn);
            float gleam=smoothstep(.53,1.11,accents.y+.22*cap+.10*critical);
            float rim=edge*.63+cut*.41+turn*.19;
            float lash=gleam*gleam*1.58+cut*.41;
            vec3 glimmer=vec3(.84,1.26,1.63)*lash*rim*(.29+.88*sky+.72*indirect);
            glimmer+=vec3(.27,.69,1.44)*edge*(.04+.64*ink*ink)*(.05+.68*sky)*(.42+cut);
            base=mix(base,transmitted+deep+cool+glimmer,water_paint*pane);
        }else{
            base+=pane*return_light;
        }
    }
    if(solid>.0&&damaged){
        float cover=exposed(ip,n,light_direction);
        base=fracture_scatter(base,ip,local,n,pixel,cover,wet);
    }
    base=base*(1.-path.lens.x)+vec3(.56,.78,.86)*path.lens.y*.69;
    return max(base,vec3(0.));
}
