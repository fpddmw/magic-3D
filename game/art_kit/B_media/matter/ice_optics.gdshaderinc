#include "ice_strata.gdshaderinc"

struct IceSample {
	vec3 rest;       // transported material point
	vec3 local_bend; // refracted direction in the material chart
	vec3 world_bend; // supplied by the exterior interface
	vec3 surface;    // unit world normal
	vec3 rear;
	vec3 eye;
	float path_m;
	float exit_m;
	float sun_m;
	float sky_m;
	float irradiance;
	float liquid;
	float air;
	float strain;
};

// Grain spacing and defect scattering affect the mean free path of
// light, never the geometry or the distance travelled in the material.
vec3 ice_radiance(IceSample s,vec3 key,vec3 rim,vec3 illuminance,vec3 background,
        float grains_per_m,float scattering) {
	vec3 n=s.surface, v=s.eye;
	float ndv=clamp(dot(n,v),0.,1.);
	float fr=pow(1.-ndv,4.);
	float facing=clamp(dot(n,key),0.,1.);
	vec3 reflected=reflect(-v,n);
	vec3 tint=illuminance*.29;
	float cover=exp(-s.sun_m*1.34);
	float escape=exp(-s.sky_m*.94);
	float lit=facing*cover;
	float sky=s.irradiance*(.4+.97*escape)/(1.+.66*s.irradiance);
	float clarity=1.-.74*s.liquid;
	// Two depths in material space separate granular haze from folded veins.
	vec3 grain=vec3(1.2,.55,1.06);
	vec3 axis=s.local_bend*min(1.82,s.exit_m*grains_per_m);
	vec3 q=s.rest*grains_per_m+axis*.31;
	vec3 u=q*grain;
	vec3 bent=u+.34*strata_curl(u*1.94);
	bent+=.074*strata_curl(bent*9.);
	bent+=.015*strata_curl(bent*39.);
	float cumulus=strata_fog(bent*1.93);
	float grainy=strata_fog(u*14.);
	float clouds=smoothstep(-.14,.265,cumulus+grainy*.42);
	float margin=seam_margin(bent*.63);
	float seam=1.-smoothstep(.001,.023,margin);
	seam+=.46*(1.-smoothstep(.002,.076,margin));
	vec3 lumen=(s.rest*grains_per_m+axis*.68)*grain;
	lumen+=.42*strata_curl(lumen*1.4);
	lumen+=.078*strata_curl(lumen*8.7);
	lumen+=.016*strata_curl(lumen*36.7);
	float wave=strata_noise(lumen*.96)-.48;
	float outer=abs(wave);
	float run=(1.-smoothstep(.003,.019,outer))+.58*(1.-smoothstep(.001,.083,outer));
	float deep_fog=strata_fog(lumen*4.15);
	float inclusion=smoothstep(-.123,.086,cumulus+.17*grainy);
	float fold=run*smoothstep(-.163,.137,deep_fog+.83*grainy);
	float vein=s.strain*(seam*inclusion+fold*1.32);
	float scatter=(s.air+scattering)*(.05+1.15*clouds+.56*grainy+.66*deep_fog)*clarity;
	float density=1.+5.*scattering;
	float depth=1.-exp(-s.path_m*density*5.);
	float sheen=pow(max(0.,dot(reflected,rim)),18.);
	float cloud=max(0.,scatter*.94+vein*1.54);
	// Only solid intervals contribute to extinction.
	vec3 through=exp(-s.path_m*density*vec3(5.9,2.2,.88))*background;
	float sky_fill=.07+sky*1.21;
	float sharp=lit*lit*lit;
	float backlight=sky*(.15+1.24*sharp+.46*max(0.,dot(s.rear,rim)));
	float transfer=exp(-.68*s.sun_m-.43*s.sky_m);
	float lightband=1.-smoothstep(.08,.42,abs(wave));
	float glow=sky*1.08+transfer*.186;
	vec3 deep=vec3(0.,.012,.12)*(.22+.31*cover+.15*escape);
	vec3 body=deep+vec3(0.,.048,.71)*(.07*lit+backlight+.43*sky);
	float suspended=cloud*(.016+.95*glow+.08*backlight);
	body+=vec3(.0,.041,1.22)*suspended;
	body+=vec3(1.12,1.76,4.05)*suspended*suspended;
	body+=vec3(.23,.62,2.66)*backlight*backlight;
	body+=vec3(.69,1.3,2.86)*vein*vein*glow;
	body+=vec3(.028,.13,.89)*s.strain*transfer*(1.-smoothstep(.001,.045,outer));
	body+=vec3(.014,.16,.76)*s.air*lightband*max(0.,deep_fog+.21)*glow;
	vec3 spec=vec3(.07,.23,.88)*(.61*fr+sheen*2.7)*(.16+.83*cover)*sky_fill;
	float thin=1.-smoothstep(.0,.74,s.exit_m);
	float oblique=pow(1.-ndv,2.);
	float return_lobe=max(0.,dot(s.rear,rim));
	float glint=pow(max(0.,dot(reflected,key)),25.);
	float edge_light=sky*sqrt(escape)*(.27+1.34*sharp)*(.33+thin+.24*return_lobe);
	body+=vec3(.032,.36,1.99)*edge_light;
	// A grazing exit returns some of the incident light into nearby inclusions.
	float returned=1.-smoothstep(.52,.76,dot(s.rear,s.world_bend));
	float bounce = returned*escape*sky;
	body+=vec3(.48,.9,2.25)*bounce*(.11+.79*cloud);
	spec+=vec3(.19,.74,1.57)*sky*thin*thin*(.4+returned)*(.12+sky);
	spec+=vec3(.43,1.17,3.12)*sky*(oblique*1.51+glint)*(.087+thin);
	// Drop subpixel detail on distant surfaces and grazing facets.
	float pixel=max(length(dFdx(s.rest)),length(dFdy(s.rest)));
	float resolve=1.-smoothstep(.0015,.0057,pixel);
	float mist_lod=1.-smoothstep(.00085,.0031,pixel);
	float frost=0., thread=0.;
	vec2 lens=vec2(0.);
	if(resolve>.0001) {
		vec3 near_layer=s.rest+s.local_bend*min(.053,s.exit_m*.4);
		vec3 ice=near_layer*vec3(12.,8.7,10.);
		vec3 warp=ice+.48*strata_curl(ice*2.2);
		float grain_film=strata_fog(warp*1.8);
		float trail=strata_noise(warp)+.077*grain_film-.48;
		float hair=(1.-smoothstep(.001,.018,abs(trail)))+.22*(1.-smoothstep(.017,.097,abs(trail)));
		thread=hair*smoothstep(-.047,.183,grain_film+.33*grainy)*resolve*s.strain;
		thread+=max(0.,grain_film+.07)*resolve*(.35+.62*hair)*s.air;
		frost=smoothstep(-.017,.21,grain_film+.39*grainy)*resolve*s.air*clarity;
	}
	if(mist_lod>.001) lens=trapped_air(s.rest,s.local_bend,s.exit_m,pixel)*mist_lod*s.air;
	float sparkle=pow(max(dot(reflected,key),0.),470.);
	float card=pow(max(dot(reflected,rim),0.),115.);
	float polish=mix(1.,1.9,s.liquid);
	float grazing=pow(max(0.,1.-abs(dot(reflected,rim))),17.)*lit;
	vec3 mirror=vec3(.36,.71,1.42)*(5.4*sparkle+3.2*card+fr*fr*.15+.083*grazing)*polish;
	body+=vec3(.72,1.3,2.8)*thread*(.20+glow);
	body+=vec3(.31,.62,1.62)*frost*frost*(.10+escape)*thin;
	body+=vec3(.011,.061,.175)*frost*(.15+sharp);
	body*=1.-clamp(lens.x,0.,.6);
	body+=vec3(.52,.9,1.7)*lens.y*(.43+.38*glow)*(.60+.96*clouds);
	// Along a short chord the first layer of imperfections still
	// catches transmitted light. A cloudy patch broadens the reflected
	// lobe, while a clear patch keeps the crisp neighbouring facet.
	float cover_depth=1.-exp(-s.exit_m*37.);
	float volume=cover_depth*clarity*clamp(scattering*2.5,0.,1.);
	float milky=smoothstep(-.163,.19,cumulus+.6*deep_fog+.33*grainy);
	float polish_loss=volume*(.14+.52*milky);
	spec*=1.-polish_loss;
	mirror*=1.-.47*polish_loss;
	body*=1.+volume*(.72*milky-.41);
	spec+=vec3(.31,.48,.78)*milky*milky*volume*(.064+1.27*lit*lit+.36*sky+.37*glint);
	return through+tint*(body*mix(.015,1.,pow(depth,1.7))+spec+mirror);
}

vec3 ice_radiance(IceSample s,vec3 key,vec3 rim,vec3 illuminance,vec3 background){
	return ice_radiance(s,key,rim,illuminance,background,1.,0.);
}
