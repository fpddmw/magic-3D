// Both solid and molten conductor sample their material coordinates.
// The free surface is opaque. Temperature is reconstructed only from
// sensible heat; latent heat cannot be spent a second time on emission.
#include "res://art_kit/B_media/water/finite_reflection.gdshaderinc"
#include "conductor.gdshaderinc"
uniform float melting_k = 273.15;
uniform float heat_capacity = 4180.;
vec3 metallic_boundary(vec3 p,vec3 n,vec3 eye,bool solid,float pixel){
    vec3 uv=(p-lower)/extent;
    vec4 edge=textureLod(front_data,uv,0.);
    vec2 measured_flow=textureLod(uptake,uv,0.).xy;
    vec4 motion=textureLod(current_field,uv,0.);
    vec3 chart_p=solid?(planar?formation.xyz:textureLod(chart,uv,0.).xyz):
        textureLod(liquid_chart,uv,0.).xyz;
    float hot=solid?0.:1.;
    float sensible=solid?0.:max(.0,measured_flow.y*1000./heat_capacity);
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
    vec3 q=chart_p*mix(vec3(29.,42.,23.),vec3(17.,7.,13.),hot);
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
    float spread=mix(.31+.19*scoria,.079+.116*activity,hot+coat);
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
    float fire=smoothstep(0.,177.,sensible)*hot;
    // A thin, folded surface absorbs and reflects differently from
    // its hot interior. Changes in the oxidation pattern travel with q.
    // Ripples alter the view of the bright interior. Molten material
    // retains dark reflecting flanks even while a new lip is exposed.
    float face=clamp(dot(n,eye),0.,1.);
    float rim_loss=.57*(1.-face)+.5*glancing+(1.-deep)*.28;
    float skin=smoothstep(.37,.65,whirl*.57+grain*.26+stroke.z*.18*detail+.22*rim_loss+.09);
    float ridge=smoothstep(.0,.76,abs(dot(n,normalize(light_direction))));
    float exposed_core=clamp(.30+.54*fire-.42*skin-rim_loss+.11*fold.z*swirl
        +.19*ridge+.22*activity,.0,1.);
    vec3 quench=mix(vec3(.065,.006,.002),vec3(.58,.025,.001),exposed_core);
    vec3 glow=quench+vec3(6.8,2.91,.088)*pow(exposed_core,5.15);
    float mirror=pow(max(0.,dot(reflected,normalize(light_direction))),16.);
    vec3 glint=plates*(.65+.46*glancing)+mirror*vec3(2.26,1.83,.97);
    vec3 ember=glow*(.56+.28*grain+.19*deep)+glint*vec3(1.85,1.42,.89);
    ember+=vec3(1.74,.59,.015)*fire*pow(face,5.)*(.46+.67*activity);
    ember+=vec3(1.65,.65,.03)*flake*fire*(.38+.64*grain);
    metal=mix(metal*vec3(.74,.84,1.01),metal*(.125+.22*ridge)+ember,hot);
    float ribbon=exp(-abs(reflected.x+.2*reflected.z+.21)*16.);
    metal+=ribbon*vec3(1.64,1.38,.94)*(.33+.63*hot+.54*coat);
    metal+=vec3(.072,.056,.047)*(.28+.72*ridge)*(1.-hot);
    metal+=hot*fire*vec3(.63,.227,.001)*smoothstep(.53,1.,ridge);
    metal+=coat*(quench*.47+glint+.32*glow)+fresh*vec3(.43,.093,.003);
    metal+=vec3(.82,.57,.23)*glancing*rim*(.23+.44*coat);
    return metal;
}
