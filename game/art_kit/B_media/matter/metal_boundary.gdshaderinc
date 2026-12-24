// Both solid and molten conductor sample their material coordinates.
// The free surface is opaque. Temperature is reconstructed only from
// sensible heat; latent heat cannot be spent a second time on emission.
#include "res://art_kit/B_media/water/finite_reflection.gdshaderinc"
#include "conductor.gdshaderinc"
uniform float melting_k = 273.15;
uniform float heat_capacity = 4180.;
uniform float solid_capacity = 2050.;
uniform bool has_corner_temperature = false;
uniform float fusion = 334000.;
float surface_enthalpy(vec3 uv){
    if(planar)return texelFetch(planes,ivec2(33,int(formation.w+.5)),0).w;
    vec2 reading=textureLod(curved,uv,0.).zw;
    return 1000.*reading.x/max(.00001,reading.y);
}
vec3 metallic_boundary(vec3 p,vec3 n,vec3 eye,bool solid,float pixel){
    vec3 uv=(p-lower)/extent;
    vec4 edge=textureLod(front_data,uv,0.);
    vec2 measured_flow=textureLod(uptake,uv,0.).xy;
    vec4 motion=textureLod(current_field,uv,0.);
    vec3 chart_p=solid?(planar?formation.xyz:textureLod(chart,uv,0.).xyz):
        textureLod(liquid_chart,uv,0.).xyz;
    // Round the light on the actual exposed rim, never on a hidden
    // integration boundary. The silhouette remains the measured one.
    float arris=0.;
    if(planar&&solid){
        int slot=int(formation.w+.5);
        int exterior=int(texelFetch(planes,ivec2(1,slot),0).x);
        vec3 tilt=vec3(0.);
        for(int j=0;j<exterior;j++){
            vec4 wall=texelFetch(planes,ivec2(2+j,slot),0);
            float alignment=dot(n,wall.xyz);
            if(abs(alignment)>.998)continue;
            float distance_m=abs(dot(wall.xyz,p)-wall.w)*inversesqrt(max(.001,1.-alignment*alignment));
            float strength=1.-smoothstep(.0001,clamp(.042*pitch,.0006,.0024)+.35*pixel,distance_m);
            tilt+=strength*strength*(wall.xyz-n*alignment);
            arris=max(arris,strength);
        }
        n=normalize(n+.62*tilt);
    }
    float hot=solid?0.:1.;
    float sensible=solid?0.:max(.0,measured_flow.y*1000./heat_capacity);
    if(solid&&measured){
        float enthalpy=surface_enthalpy(uv);
        sensible=min(0.,(enthalpy+fusion)/solid_capacity);
        if(planar&&has_corner_temperature)sensible=min(0.,corner_k-melting_k);
    }
    float k=melting_k+sensible;
    float fresh=solid?smoothstep(.01,.72,measured_flow.x):0.;
    float coat=solid?smoothstep(.35,.98,edge.w)*.73:0.;
    float run=smoothstep(.03,1.8,length(motion.xyz));
    float activity=solid?fresh:clamp(.18*run+.79*motion.w,0.,1.);
    // The liquid chart can wrap several parcels over one pixel. Filter
    // the unresolved detail in material space. The resolved normal and
    // velocity still belong to the current free surface.
    float footprint=max(length(dFdx(chart_p)),length(dFdy(chart_p)));
    float detail=1.-smoothstep(.0008,.0046,footprint);
    float swirl=1.-smoothstep(.003,.017,footprint);
    vec3 q=chart_p*mix(vec3(9.,56.,29.),vec3(17.,7.,13.),hot);
    vec3 fold=strata_curl(q*1.17);
    q+=fold*.86;
    float whirl=strata_noise(q*.63+fold*.37);
    float grain=strata_noise(q*2.67);
    vec3 stroke=strata_curl(q*5.2);
    float flake=1.-smoothstep(.004,.014+pixel,abs(strata_noise(q+stroke*.28)-.46));
    float scoria=solid?(.35*edge.z+.39*smoothstep(.57,.86,grain)+.18*flake):0.;
    grain=mix(.5,grain,detail);
    whirl=mix(.5,whirl,swirl);
    flake*=detail;
    float spread=mix(.246+.21*scoria,.079+.116*activity,hot+coat);
    // Oxide changes the effective emissivity, not the temperature.
    // Broad worked bands and fine grain stay on the material chart.
    float patina=strata_noise(1.83*q+stroke*.92+vec3(6.,0.,2.));
    float oxide=smoothstep(.391,.592,.31*whirl+.14*grain+.19*flake+.44*patina+.08*stroke.z);
    float soot=smoothstep(.49,.7,.42*oxide+.36*grain+.19*stroke.x);
    float planish=strata_noise(q*vec3(1.2,5.3,2.2)+stroke*.4);
    float radiation=smoothstep(718.,1390.,k);
    float red=pow(radiation,1.65)*(1.-hot);
    float scale=1.-smoothstep(.0009,.006,pixel);
    vec3 brush=fold*(.65*swirl)+stroke*(.26+.31*scale)*detail;
    n=normalize(n+brush*(.021+.069*activity+(.013+.061*run)*hot+.039*scoria));
    float glancing=pow(1.-clamp(dot(n,eye),.0,1.),3.);
    float sky=exposed(p,n,normalize(light_direction));
    float rim=exposed(p,n,normalize(rim_direction));
    vec3 reflected=reflect(-eye,n);
    vec3 plates=reflected_cards(reflected,light_direction,rim_direction,spread);
    vec3 metal=alloy(p,n,eye,k,spread,hot+coat,grain-.5);
    metal+=plates*mix(conductor,vec3(1.),glancing)*(.29+activity*.28);
    metal*=mix(vec3(.25,.21,.19),vec3(1.),.57*sky+.43*rim);
    float deep=smoothstep(.0,.6,-lookup(p-n*.41*pitch).y);
    float fire=hot*clamp(.59*pow(radiation,1.2)+.52*smoothstep(0.,184.,sensible),0.,1.);
    // The liquid is an opaque mirror. A reflected opening wraps a
    // crest. The underside reflects the dark surround. The warm part
    // comes from local sensible heat and the thickness of the skin.
    float ribbon=exp(-abs(reflected.x+.2*reflected.z+.21)*16.);
    if(!solid){
        float face=clamp(dot(n,eye),.0,1.);
        float film=smoothstep(.32,.74,whirl*.63+grain*.27+stroke.z*detail*.22);
        float heat=fire*(.18+.82*deep)*(.49+.51*face)*(.83+.19*activity);
        float band=reflected.y+.19*reflected.x-.075*reflected.z;
        float high=1.-smoothstep(.017,.05+.34*spread,abs(band-.47));
        float slit=1.-smoothstep(.005,.028+.18*spread,abs(band+.19));
        float bright=pow(max(0.,dot(reflected,normalize(light_direction))),86.);
        float mask=clamp(.066+.81*sky+.123*rim,.0,1.);
        float core=clamp(heat*(1.03-.67*film)+.09*fold.z*swirl,.0,1.);
        vec3 under=mix(vec3(.038,.004,.001),vec3(1.18,.187,.003),core*core);
        under+=vec3(4.72,1.52,.035)*pow(core,6.);
        vec3 edge=mix(vec3(.67,.23,.024),vec3(.97,.86,.68),glancing);
        vec3 gold=vec3(1.,.57,.126);
        vec3 mirror=metal*vec3(.16,.115,.06)*(.1+.77*face);
        mirror+=edge*plates*(1.1+.73*activity)+gold*(2.76*high+.83*ribbon+3.18*slit);
        mirror+=vec3(11.3,8.78,3.37)*bright+edge*rim*glancing*.56;
        // Two levels of roughness resolve the broad band and a much
        // narrower glint separately as the sheet bends.
        float polished=pow(clamp(1.-abs(band-.5),0.,1.),85.);
        float sun=pow(max(0.,dot(reflected,normalize(rim_direction))),54.);
        vec3 shine=vec3(10.,7.7,4.27)*(polished+sun)+vec3(3.4,1.42,.17)*ribbon*ribbon;
        vec3 hot_edge=vec3(.49,.055,.001)*fire*(.43+.57*core);
        return under+hot_edge+mirror*(.32+.62*mask)*(.48+.57*face)+shine*(.21+.67*mask);
    }
    metal*=vec3(.67,.78,1.0);
    metal+=ribbon*vec3(1.64,1.38,.94)*(.33+.54*coat);
    metal+=vec3(.072,.056,.047)*(.28+.72*smoothstep(.0,.76,abs(dot(n,normalize(light_direction)))));
    metal+=vec3(.82,.57,.23)*glancing*rim*(.23+.44*coat);
    {
        // A reflective metal under a discontinuous mantle of scale. Paint
        // and temperature stay in separate domains even on a moving scar.
        float chip=strata_noise(chart_p*vec3(97.,188.,156.)+fold*1.27+stroke*.64);
        float bands=.44*patina+.21*grain+.26*whirl+.12*planish+.14*stroke.z;
        float worn=smoothstep(.331,.556,bands+.17*(chip-.5));
        float peel=smoothstep(.44,.61,chip+.16*fold.x+.28*(patina-.49))*detail;
        float crust=clamp(.09+.80*worn+.19*soot-.21*peel,.0,1.);
        float edge_band=1.-smoothstep(.006,.029+.021*(1.-detail),abs(bands-.423));
        float exposed=clamp(.96-crust+.16*edge_band+.13*peel,.0,1.);
        float plane=smoothstep(.05,.74,dot(n,normalize(light_direction)));
        float dent=smoothstep(.28,.74,planish+.18*stroke.x);
        vec3 base=mix(vec3(.081,.095,.135),vec3(.43,.23,.081),.29+.44*exposed);
        vec3 reflected_scale=vec3(.017,.029,.059)*(.05+.64*rim+.51*sky)*(.27+.81*grain);
        vec3 skin_metal=metal*base*(.23+.96*plane)+reflected_scale;
        skin_metal+=plates*mix(vec3(.24,.32,.41),conductor,.26)*(.21+.61*plane)*(.17+.5*exposed);
        skin_metal+=vec3(.98,1.12,1.29)*(ribbon*(.09+.27*exposed)*(.28+.7*peel)+.39*glancing*(.33+rim*.54));
        float burn=smoothstep(.34,.86,.47*chip+.22*edge_band+.23*dent+.16*exposed-.14*crust);
        float split=.72*edge_band*smoothstep(.41,.73,chip+.33*fold.z)*detail;
        float raw=clamp(.15+.39*exposed+.36*burn+.37*peel*dent+split,.0,1.);
        float heat=red*(.33+.65*raw);
        vec3 firelight=mix(vec3(.19,.004,.0002),vec3(5.5,.17,.0007),pow(heat,2.8));
        firelight+=vec3(5.6,2.32,.052)*pow(heat,9.);
        vec3 edge_flash=mix(vec3(.83,.86,.92),vec3(2.14,.41,.014),red);
        metal=skin_metal*(1.-.93*red)+firelight*heat;
        metal+=edge_flash*(.14+.65*sky+.22*dent)*(.13+.61*exposed)*arris*arris;
    }
    return metal;
}
