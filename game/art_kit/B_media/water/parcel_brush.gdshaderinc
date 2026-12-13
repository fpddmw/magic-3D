#include "liquid_light.gdshaderinc"
// B03 on a free surface. A parcel carries a local, deforming material chart.
// Blend *evaluated pigment*, never unrelated coordinates across a weld.
uniform highp sampler3D chart_mask : filter_nearest, repeat_disable;
uniform int air_view = 0;
uniform int ink_islands;
uniform vec4 ink_center[128];
uniform vec4 ink_u[128];
uniform vec4 ink_v[128];
uniform vec4 ink_w[128];
uniform vec4 ink_motion[128];
uniform float brush_scale : hint_range(.5, 8.0) = 1.38;
uniform float absorption : hint_range(.2, 8.0) = .85;

// Finite angular footprints of nearby visible emitters. This radiance
// estimate complements the opaque, depth-protected transmission sample.
uniform int emitter_count;
uniform vec4 emitter_sites[8];
uniform vec4 emitter_radiance[8];

vec3 reflected_light(vec3 point,vec3 dir, float roughness) {
	vec3 c=vec3(0.);
	for(int i=0;i<emitter_count;++i) {
		vec3 d=emitter_sites[i].xyz-point;
		float r=max(.08,length(d));
		vec3 l=d/r;
		float rad=emitter_sites[i].w/r;
		float f=rad*rad;
		float variance=.00024+.003*roughness+f*.36;
		float energy=f/variance;
		float q=max(0.,1.-dot(dir,l))/variance;
		float z=1./(1.+q);
		float broad=1./(1.+.085*q);
		float visible=1.-smoothstep(1.1,2.4,r/emitter_radiance[i].w);
		c+=visible*emitter_radiance[i].rgb*energy*(3.2*z*z+.058*broad*broad);
	}
	return c;
}

struct Wash {
	float broad;
	float strokes;
	float silver;
	float spray;
	vec3 perturb;
	float moving;
	float churn;
};

// Columns of the preferred brush frame in material space.
const mat3 FIBRE=mat3(vec3(.96,-.16,.24),vec3(0.,.82,.57),vec3(.286,.548,-.787));

// Choose material planes by their projected area on the changing surface.
// Grazing strokes fade into the other planes before they turn to streaks.
void brush_plane(float s, float t, vec3 x, vec3 y, float w, float mip,
		inout vec4 color, inout vec3 normal_wash) {
	if(w<.00008) return;
	t+=.096*sin(8.*s+2.*t);
	RiverPaint paint=river_paint(s,t,mip);
	// Peaked, elongated capillary normals. These coordinates belong
	// to the advected material charts, including after a split.
	vec2 bank=vec2(s-.11*paint.swirl,t+.14*paint.swirl);
	vec2 fine=textureLod(noise_tex,bank*vec2(2.6,5.05)+paint.wash*.14,mip+.42).rg-.5;
	vec2 rough=2.7*paint.wash+2.4*paint.grain+2.2*fine;
	float filament=sin((t+paint.swirl)*94.+s*9.+paint.grain.x*2.);
	float bristles=smoothstep(.47,.98,filament);
	float ribbon=paint.ribbons*(.63+.82*bristles);
	float silver=paint.silver*(.56+.75*bristles);
	color+=w*vec4(paint.broad+paint.wash.r*.80,ribbon,
		silver,paint.broken+.72*paint.bubbles);
	normal_wash+=w*(normalize(x)*rough.x+normalize(y)*rough.y);
}

Wash read_ink(vec3 p, vec3 n, float mip) {
	ivec3 dim=textureSize(chart_mask,0);
	dim.z/=2;
	ivec3 cell=clamp(ivec3((p-lower)/extent*vec3(dim)),ivec3(0),dim-1);
	uvec4 bits=uvec4(texelFetch(chart_mask,cell,0));
	cell.z+=dim.z;
	bits|=uvec4(texelFetch(chart_mask,cell,0))<<uvec4(16u);
	float nearest=1e8;
	float island=0.;
	if (ink_islands>1) {
		for(int block=0;block<4;++block) {
			uint live=bits[block];
			while(live!=0u) {
				int i=block*32+int(findLSB(live));
				live&=live-1u;
				vec3 d=p-ink_center[i].xyz;
				float r=dot(d,d);
				if (r<nearest) {
					nearest=r;
					island=ink_center[i].w;
				}
			}
		}
	}
	float amount=.0000001;
	vec4 color=vec4(0.);
	vec3 normal_wash=vec3(0.);
	vec2 activity=vec2(0.);
	for(int block=0;block<4;++block) {
		uint live=bits[block];
		while(live!=0u) {
			int i=block*32+int(findLSB(live));
			live&=live-1u;
			vec3 d=p-ink_center[i].xyz;
			float r=dot(d,d)/(pitch*pitch);
			if (r>4.84 || ink_center[i].w!=island) continue;
			vec3 x=ink_u[i].xyz;
			vec3 y=ink_v[i].xyz;
			vec3 z=ink_w[i].xyz;
			vec3 offset=vec3(dot(d,x),dot(d,y),dot(d,z));
			// The support stretches with its parcel but stays spatially bounded.
			float w=max(0.,1.-(.78*r+.22*dot(offset,offset)/(pitch*pitch))*.307);
			w*=w;
			w*=w;
			if (w<.00001) continue;
			vec3 q=(offset+vec3(ink_u[i].w,ink_v[i].w,ink_w[i].w))*brush_scale;
			// A common fibre direction across the lot, with two more planes
			// to cover grazing angles. The axes themselves travel with the lot.
			mat3 fibre=mat3(x,y,z)*FIBRE;
			vec3 chart=q*FIBRE;
			vec3 u=fibre[0], v=fibre[1], h=fibre[2];
			vec3 area=vec3(dot(n,cross(v,h)),dot(n,cross(h,u)),dot(n,cross(u,v)));
			vec3 weights=area*area*vec3(.13,.13,1.);
			weights*=weights;
			weights*=w/max(.000001,dot(weights,vec3(1.)));
			brush_plane(chart.z,chart.y,h,v,weights.x,mip,color,normal_wash);
			brush_plane(chart.x,chart.z,u,h,weights.y,mip,color,normal_wash);
			brush_plane(chart.x,chart.y,u,v,weights.z,mip,color,normal_wash);
			activity+=w*vec2(length(ink_motion[i].xyz),ink_motion[i].w);
			amount+=w;
		}
	}
	color/=amount;
	activity/=amount;
	return Wash(color.x,color.y,color.z,color.w,normal_wash/amount,
		smoothstep(.045,1.08,activity.x),smoothstep(.035,.55,activity.y));
}

// Only opaque scenery behind the front surface may pass through the liquid.
// Normalized reverse-Z depth in the project's Forward+ renderer.
uniform sampler3D air_sites : filter_nearest, repeat_disable;
uniform sampler2D opaque_color : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;

struct WaterColumn {
	float path;
	float pigment;
	float air;
	float folds;
	vec3 sparkle;
};

WaterColumn sample_column(vec3 p,vec3 direction,float step_m,float level,float pixel) {
	float step_len=max(.15*pitch,step_m);
	bool thin=resolve_flux && textureLod(interval_map,(p-lower)/extent,0.).r>.001;
	if(thin) step_len=min(step_len,.115*pitch);
	float prev=level;
	WaterColumn result=WaterColumn(0.,0.,0.,0.,vec3(0.));
	float transmittance=1.;
	// A first exit, including a gap cut by the contact graph, ends the
	// optical path. The next island is a distinct sheet of liquid.
	for(int j=1;j<=48;j++) {
		float s=float(j)*step_len;
		vec3 uv=(p+direction*s-lower)/extent;
		float rho=thin ? density(p+direction*s,level) : textureLod(field,uv,0.).a;
		if (any(lessThan(uv,vec3(0.))) || any(greaterThan(uv,vec3(1.)))) rho=0.;
		if(rho<level) {
			result.path=s-step_len*(level-rho)/max(.0001,prev-rho);
			break;
		}
		prev=rho;
		vec3 dye=textureLod(ink_field,uv,0.).rgb;
		vec4 air=air_view==1 ? vec4(0.) : textureLod(air_sites,uv,0.);
		if(air.w>0.) {
			// Resolve small inclusions analytically. The coarse lookup
			// locates a site, it does not set the diameter on screen.
			vec3 d=lower+air.xyz-p;
			float projected=dot(d,direction);
			if(abs(projected-s)<.65*step_len) {
				vec3 offset=direction*projected-d;
				// Resolve a translucent centre, an occluding foot and
				// the arc of skylight on the upper liquid/air interface.
				float aa=clamp(pixel*.62,.00013,.0055);
				float r=length(offset)/air.w;
				float w=clamp(aa/air.w,.035,1.);
				float disc=1.-smoothstep(1.-w,1.+w,r);
				float facing=dot(offset/air.w,vec3(-.48,.86,-.18));
				float rim=smoothstep(.49-.28*w,.88,r);
				float crescent=smoothstep(.11,.72,facing)*rim;
				float pin=1.-smoothstep(.055,.24+w*.52,length(offset/air.w-vec3(-.25,.40,-.06)));
				float strength=disc*min(.98,air.w/aa)*exp(-s*1.28);
				vec3 reflection=vec3(.18+.73*rim,.027+1.28*crescent+1.92*pin+.16*rim,1.);
				result.sparkle=max(result.sparkle,strength*reflection);
			}
		}
		float layer=transmittance*step_len;
		float broad=dye.r;
		float pocket=smoothstep(.035,.35,dye.g);
		float curl=smoothstep(.006,.084,broad)*(.20+.80*smoothstep(.03,.26,dye.g));
		result.pigment+=layer*broad;
		result.air+=layer*pocket;
		result.folds+=layer*curl;
		result.path=s;
		transmittance*=exp(-step_len*(1.22+pocket*1.8));
	}
	return result;
}

vec3 background_sample(vec2 screen,vec3 target,float depth,mat4 to_clip) {
	vec4 exit_clip=to_clip*vec4(target,1.);
	vec2 uv=exit_clip.xy/exit_clip.w*.5+.5;
	vec2 edge=min(uv,1.-uv);
	float allowed=smoothstep(.002,.055,min(edge.x,edge.y));
	float d=textureLod(scene_depth,uv,0.).r;
	allowed*=step(d,depth);
	return mix(textureLod(opaque_color,screen,0.).rgb,textureLod(opaque_color,uv,0.).rgb,allowed);
}

// Follow the local velocity both ways through transported colour. This
// short line integral reveals a bend in the flow without an imposed axis.
// Do not continue through the first dry cell or between detached surfaces.
vec4 strand(vec3 uv, float level) {
	vec4 motion=textureLod(velocity_field,uv,0.);
	vec3 pigment=textureLod(ink_field,uv,0.).rgb;
	vec3 sum=pigment;
	float weight=1.;
	float velocity=length(motion.xyz);
	float moving=smoothstep(.06,.74,velocity);
	for(int i=0;i<2;++i) {
		vec3 site=uv;
		vec3 u=motion.xyz;
		float direction=(i==0 ? 1. : -1.);
		for(int j=0;j<5;++j) {
			float speed=length(u);
			site+=direction*pitch*.314*u/((speed+.16)*extent);
			float present=textureLod(field,site,0.).a;
			if(present<level*.91) break;
			float w=(5.-float(j))*.22;
			sum+=w*textureLod(ink_field,site,0.).rgb;
			weight+=w;
			u=textureLod(velocity_field,site,0.).xyz;
		}
	}
	return vec4(sum/weight,moving);
}

float film_light(vec4 strand_ink) {
	float dy=strand_ink.r;
	float pockets=strand_ink.g;
	float active_flow=clamp(strand_ink.w+strand_ink.b,0.,1.);
	// Soft scattering where a folded sheet crosses the ray. A dilute
	// strand remains visible a little longer than the crest it came from.
	float stria=smoothstep(.002,.071,dy);
	float edge=1.-smoothstep(.0,.015,abs(dy-.011));
	return active_flow*(stria*(.30+.77*pockets)+edge*.48*smoothstep(.015,.14,pockets));
}

vec3 water_finish(vec3 p,vec3 n,vec3 eye,float step_m,float level,vec2 screen,float depth,mat4 to_clip) {
	float pixel=max(length(dFdx(p)),length(dFdy(p)));
	float mip=clamp(log2(max(.25,pixel*brush_scale*float(textureSize(noise_tex,0).x))),.92,4.5);
	Wash ink=read_ink(p,n,mip);
	vec3 uvw=(p-lower)/extent;
	vec4 local=textureLod(ink_field,uvw,0.);
	float churn=clamp(max(ink.churn,local.b),0.,1.);
	vec4 velocity=textureLod(velocity_field,uvw,0.);
	float strain=smoothstep(.014,.26,velocity.w);
	float wave=clamp(.74*ink.moving+.47*churn+.46*strain,0.,1.);
	vec2 e=vec2(.13*pitch,0.);
	vec3 grad=vec3(
		textureLod(ink_field,uvw+e.xyy/extent,0.).r-textureLod(ink_field,uvw-e.xyy/extent,0.).r,
		textureLod(ink_field,uvw+e.yxy/extent,0.).r-textureLod(ink_field,uvw-e.yxy/extent,0.).r,
		textureLod(ink_field,uvw+e.yyx/extent,0.).r-textureLod(ink_field,uvw-e.yyx/extent,0.).r);
	// The fibre frame is advected with the water. Stretch the ripples
	// along this local current, not along a global spin axis.
	vec3 along=velocity.xyz-dot(n,velocity.xyz)*n;
	vec3 axis=along/max(.12,length(along));
	vec3 transverse=cross(axis,n);
	vec3 slope=ink.perturb*.52+grad*1.26;
	slope-=.72*axis*dot(slope,axis);
	slope+=transverse*(.44*local.r+.16*ink.broad+.17*ink.strokes-.113*ink.silver);
	slope-=n*dot(n,slope);
	slope*=wave*(1.+.67*strain)/sqrt(1.+dot(slope,slope)*5.6);
	vec3 normal=normalize(n+slope);
	// Integrate the interior along the mean transmitted direction. Resolve
	// the fine surface slope in the background footprint, so the ray does
	// not tear apart a 1 mm bubble at a distant grazing highlight.
	vec3 through=normalize(mix(-eye,refract(-eye,n,.75),.62));
	WaterColumn water=sample_column(p,through,step_m,level,pixel);
	if (air_view==2) {
		return vec3(.002,.013,.025)+vec3(.15,.61,.78)*water.sparkle.b+vec3(.78,.94,1.)*water.sparkle.g;
	}
	float path=water.path;
	float sheet=1.-exp(-path*8.6);
	vec4 veil=strand(uvw+through*(path*.19)/extent,level);
	vec4 core=strand(uvw+through*(path*.52)/extent,level);
	float wake=film_light(veil);
	float under=film_light(core);
	vec3 exit_pos=p+through*path;
	vec3 back=field_normal(exit_pos,level);
	float lens=clamp(dot(through,back),0.,1.);
	float bounce=1.-smoothstep(.50,.84,lens);
	// Approximate the spread of an unresolved, rippled exit surface.
	// The weight of internal reflection is continuous at the critical
	// angle. Limit the footprint by the depth actually traversed.
	vec3 exit_slope=back-through*dot(back,through);
	vec3 target=exit_pos-path*(.235*exit_slope+.48*slope+.025*wave*ink.perturb);
	vec3 behind=background_sample(screen,target,depth,to_clip);
	float facing=clamp(dot(normal,eye),0.,1.);
	float side=pow(1.-facing,3.4);
	vec3 reflected=reflect(-eye,normal);
	float vertical=clamp(.45-.52*normal.y+.19*back.y+.12*ink.broad*wave,0.,1.);
	float soft_depth=path*(1.+.41*bounce+.18*churn);
	float light_path=1.-exp(-path*17.);
	float folded=clamp(.66*ink.moving+.72*strain+.37*churn,0.,1.);
	vec3 trans=exp(-absorption*vec3(2.25,.84,.60)*soft_depth);
	vec3 deep=mix(vec3(.002,.019,.054),vec3(.002,.223,.296),vertical*vertical);
	float turbulence=clamp(.47*wave+.62*churn+.27*strain,0.,1.);
	float wash=clamp(.56+.41*ink.broad+.47*ink.strokes+.55*ink.silver+.46*local.r,.04,1.);
	vec3 c=behind*trans*(.85-.39*bounce*sheet)+deep*(1.-trans);
	c*=clamp(1.+.68*water.pigment+.16*local.r+.13*ink.broad*wave,.60,1.4);
	float focus=1.-smoothstep(.018,.19,abs(lens-.66+.50*local.r));
	c+=vec3(.006,.093,.112)*focus*vertical*sheet*(.28+.72*wash);
	c+=vec3(.002,.053,.072)*vertical*light_path;
	c+=vec3(.0,.025,.035)*light_path*(.47+.48*wash);
	// Twisted filaments of light between the entry and exit points.
	// Both centres move with the advected field, below the reflection.
	c+=vec3(.013,.10,.12)*water.air+vec3(.031,.22,.29)*water.folds;
	c+=vec3(.037,.122,.153)*under*sheet;
	c+=vec3(.126,.231,.24)*wake*light_path*(.57+.67*wash);
	// A caustic on a turning sheet is brighter than its depths, and
	// can be followed around a bend as the underlying colour is carried.
	float bend=clamp(.52+.47*dot(transverse,back)+.29*vertical,0.,1.);
	float veil_edge=1.-smoothstep(.002,.045,abs(veil.x-.044));
	float line=pow(max(0.,ink.strokes+.49*ink.silver),1.12);
	float current=folded*light_path*(.32+.68*bend);
	c+=vec3(.009,.078,.101)*veil_edge*current*smoothstep(.003,.042,abs(veil.x));
	c+=vec3(.025,.118,.136)*line*current;
	// Compressed side of a transported fold, opposite the small lit rim.
	float trough=smoothstep(.0,.39,-ink.broad)*folded;
	c*=1.-.17*trough;
	c+=vec3(.008,.047,.066)*smoothstep(.045,.58,ink.broad)*folded*bend;
	c+=vec3(.031,.14,.17)*smoothstep(.01,.17,local.r)*(.3+1.3*local.g)*turbulence;
	c*=1.-water.sparkle.r;
	c+=vec3(.84,.96,1.)*water.sparkle.g*1.67;
	float breakage=smoothstep(.018,.22,local.g)*churn;
	float contour=1.-smoothstep(.002,.032,abs(local.r-.035));
	float edge=contour*breakage*(.33+.57*ink.spray+.35*ink.strokes);
	float foam=.13*edge+(.145*ink.silver+.033*ink.strokes+.078*ink.spray)*churn*(.24+1.7*local.g);
	float accelerated=smoothstep(.12,.42,local.b)*smoothstep(.12,.43,local.g);
	foam+=accelerated*(.019+ink.spray*.25+ink.strokes*.19);
	c+=vec3(.53,.84,.91)*foam;
	// Broad sky reflection under a smaller broken edge and local glints.
	// Avoid a hard horizon line enclosing every convex piece of liquid.
	float sky=smoothstep(.20,.93,reflected.y);
	float gap=mix(.59,wash,turbulence);
	float fresnel=.024+.93*side;
	c+=mix(vec3(.015,.038,.066),vec3(.22,.42,.57),sky)*(fresnel+.117*gap);
	float facing_window=dot(reflected,normalize(vec3(-.46,.79,-.40)));
	float high=smoothstep(.69,1.,facing_window);
	vec2 pane=vec2(dot(reflected,normalize(vec3(.65,0.,-.76))),
		dot(reflected,normalize(vec3(.60,.61,.52))));
	float sliver=1.-smoothstep(.015,.084,abs(pane.y-.16+.046*ink.broad*wave));
	sliver*=smoothstep(.65,.82,facing_window)*(1.-smoothstep(.09,.52,abs(pane.x+.11)));
	c+=vec3(.19,.38,.46)*gap*(.24*high+sliver*.74)*(.26+1.27*turbulence);
	float window=dot(reflected,normalize(vec3(.73,.65,.28)));
	float ridge=(1.-smoothstep(.004,.037,abs(reflected.y-.49+.21*reflected.z)));
	ridge*=smoothstep(.53,.94,window)*max(0.,reflected.y);
	c+=vec3(.37,.64,.79)*ridge*gap*(.21+1.21*folded);
	float glints=pow(max(.0,facing_window),104.);
	glints+=.87*pow(max(0.,dot(reflected,normalize(vec3(.92,.32,-.43)))),148.);
	c+=vec3(.71,.92,1.)*glints*(.6+1.7*gap);
	c+=vec3(.51,.79,.88)*ink.silver*folded*(.064+.79*sky)*(.41+.98*strain);
	c+=reflected_light(p,reflected,wave)*(.35+.65*gap)*(.048+.45*side);
	c+=reflected_light(exit_pos,reflect(through,back),.52+wave*.48)*trans*sheet*(.021+.036*bounce);
	return c;
}
