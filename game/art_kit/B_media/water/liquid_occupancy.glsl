#[compute]
#version 450
// The three terms are densities of the same lot. Distances below are in
// parcel spacings. Kernel integrals in normalized coordinates equal one.
layout(local_size_x=8,local_size_y=4,local_size_z=4) in;
struct Parcel { vec4 center; vec4 a; vec4 b; vec4 share; vec4 stretch; vec4 curve; vec4 interval; };
layout(set=0,binding=0,std430) readonly buffer InputData {
	vec4 lower_count;
	vec4 extent_pitch;
	Parcel particle[];
};
layout(set=0,binding=1,rgba16f) uniform image3D field;
layout(set=0,binding=2,std430) buffer Counts { uint histogram[128]; };
// Velocity and passive tracers use the same support, bounds and parcel IDs.
// No feedback from these images into dynamics or the volume histogram.
layout(set=0,binding=3,std430) readonly buffer Motion {
	vec4 movement[128];
	vec4 sample_info[128]; // stable pigment seed, local ground height, kelvin, newly admitted
	vec4 bed; // elevation, number of world-space boxes
	vec4 limits[32];
};
layout(set=0,binding=4,rgba16f) uniform image3D velocity_field;
layout(set=0,binding=5,rgba16f) uniform writeonly image3D ink;
layout(set=0,binding=6) uniform sampler3D history;
struct Pocket { vec4 site; vec4 current; vec4 slip; };
layout(set=0,binding=7,std430) buffer Pockets { Pocket pockets[]; };
layout(set=0,binding=8,std430) buffer Addresses { uint sites[]; };
layout(set=0,binding=9,rgba16f) uniform writeonly image3D air_sites;
layout(set=0,binding=10,rg16f) uniform writeonly image3D waves;
layout(set=0,binding=11) uniform sampler3D wave_history;
// Share the spatial culling work with the surface shader.
layout(set=0,binding=12,rgba32f) uniform writeonly image3D charts;
layout(set=0,binding=13,rgba16f) uniform writeonly image3D interval_map;
layout(push_constant,std430) uniform Pass {
	vec4 mode; // pass, elapsed world time, surviving count, islands
	vec4 prior_min;
	vec4 prior_size;
	vec4 environment; // gravity in m/s^2, committed revision
};
shared uint bins[128];
// One bit per sample. Iterate by stable material index instead of racing
// to append IDs, so addition order is independent of GPU scheduling.
shared uint nearby[4];

float cubic(float u) {
	float t = max(0.0, 1.0-u);
	return t*t*t;
}

float disk(float d2, float r) {
	return 1.27323954 * cubic(d2/(r*r)) / (r*r);
}

float sweep(vec3 at, vec4 a, vec4 b) {
	vec3 edge = b.xyz - a.xyz;
	float l = max(length(edge), .00001);
	vec3 dir = edge/l;
	float t = dot(at-a.xyz,dir);
	vec3 orth = (at-a.xyz) - t*dir;
	float r = mix(a.w, b.w, clamp(t/l,0.,1.));
	// Finite interval convolved with a unit-area axial window. Ends taper
	// even where two neighbours have different lengths and cross sections.
	float window = clamp(.91*r,.18,1.28);
	float axial = (smoothstep(-window,window,t) - smoothstep(-window,window,t-l))/l;
	return disk(dot(orth,orth),r)*axial;
}

// Select a SINGLE isovalue for the whole occupied volume. The padded
// upper corner holds the level in red and zero density in alpha. This
// never rescales positions, moves liquid or patches a disconnected gap.
void calibrate(vec3 step_size, float pitch) {
	if (gl_LocalInvocationIndex != 0u) return;
	float remaining = lower_count.w * pitch*pitch*pitch / (step_size.x*step_size.y*step_size.z);
	float level = .08;
	for (int k=127; k>0; --k) {
		float count = float(histogram[k]);
		if (remaining <= count && count>0.) {
			level = max(.08, (float(k)+1.-remaining/count)/160.);
			break;
		}
		remaining -= count;
	}
	imageStore(field,imageSize(field)-1,vec4(level,0.,0.,0.));
}


// Isochoric rest coordinates. Stretch along the measured principal
// direction with compensating transverse contraction. The taper uses
// z/(1+kz) and (x,y)*(1+kz), whose Jacobian is one. Bending is a shear.
float rest_radius2(vec3 d, Parcel p, float r) {
	float l = dot(d,p.stretch.xyz);
	float z = l / (p.stretch.w*r);
	float q = max(.48,1.+p.curve.w*z);
	vec3 xy = (d - l*p.stretch.xyz) * (sqrt(p.stretch.w)/r);
	xy = xy*q - p.curve.xyz*(z*z-.11);
	z = z/q;
	return dot(xy,xy)+z*z;
}

// A dilute optical tracer and a short surface wave share the same world-
// space backtrace. Neither changes the masses or velocities in the ledger.
vec2 advance_wave(vec3 uv, float dt, float excitation, vec3 seed, bool valid) {
	vec2 state=vec2(0.);
	float laplace=0.;
	vec3 e=1./vec3(textureSize(history,0));
	vec3 dx=prior_size.xyz*e;
	float dx_min=min(dx.x,min(dx.y,dx.z));
	// Avoid an unstable spatial step on thin or nearly collapsed domains.
	float c=min(.84,.44*dx_min/max(.00001,dt));
	if (valid) {
		state=textureLod(wave_history,uv,0.).rg;
		for(int i=0;i<3;i++) {
			vec3 off=vec3(0.);
			off[i]=e[i];
			float a=textureLod(wave_history,uv+off,0.).r;
			float b=textureLod(wave_history,uv-off,0.).r;
			laplace+=(a+b-2.*state.r)/(dx[i]*dx[i]);
		}
	}
	// Impulses originate at an exposed velocity discontinuity. The signed
	// source excites neighbouring crests and troughs without a sine clock.
	float forcing=excitation*(seed.x+.69*seed.y+.35*seed.z);
	float dv=c*c*laplace - 56.*state.x + 243.*forcing;
	state.y=clamp((state.y+dv*dt)*exp(-5.3*dt),-4.,4.);
	state.x=clamp(state.x+dt*state.y,-.42,.42);
	return state;
}

// A small, bounded correction counters the diffusion of sampling a moving
// volume. Suppress it in newly exposed space and near dry edges.
vec4 trace_sample(vec3 uv) {
	vec4 value=textureLod(history,uv,0.);
	vec3 e=1./vec3(textureSize(history,0));
	vec4 around=vec4(0.);
	vec2 lo=value.rg;
	vec2 hi=value.rg;
	for(int i=0;i<3;i++) {
		vec3 off=vec3(0.);
		off[i]=e[i];
		vec4 a=textureLod(history,uv+off,0.);
		vec4 b=textureLod(history,uv-off,0.);
		around+=a+b;
		lo=min(lo,min(a.rg,b.rg));
		hi=max(hi,max(a.rg,b.rg));
	}
	float strength=.072*smoothstep(4.,5.95,around.a);
	value.rg=clamp(value.rg+strength*(6.*value.rg-around.rg),lo,hi);
	return value;
}

float transport(ivec3 cell, vec3 at, vec4 flow, float density, uint id, float pitch, float compression) {
	if (density < .018) {
		imageStore(velocity_field,cell,vec4(0.));
		imageStore(ink,cell,vec4(0.));
		imageStore(waves,cell,vec4(0.));
		return 0.;
	}
	imageStore(velocity_field,cell,flow);
	float dt=mode.y;
	vec4 old=vec4(0.);
	vec3 uv=(at - dt*flow.xyz - prior_min.xyz) / max(vec3(.001),prior_size.xyz);
	bool valid=mode.z>0. && all(greaterThanEqual(uv,vec3(0.))) && all(lessThanEqual(uv,vec3(1.)));
	if(valid) old=trace_sample(uv);
	vec3 d=(at - particle[id].center.xyz)/pitch;
	float scale=sqrt(max(.035,length(environment.xyz)*pitch));
	float shear=smoothstep(.010,.49,flow.w/scale);
	float speed=length(flow.xyz);
	float agitation=smoothstep(.08,1.26,speed)*.42+.58*shear;
	float exchange=smoothstep(.009,.31,flow.w/scale)*(1.-smoothstep(.46,.91,density));
	float phase=sample_info[id].x*2.399963;
	// A longitudinal sheet, a fold and finer striations wind along the
	// incoming velocity. Beyond emission they move only by advection.
	vec3 along=flow.xyz/max(.0001,speed);
	vec3 across=d-along*dot(d,along);
	float filament=sin(7.*across.z-5.*across.x+1.8*sin(across.y*4.+phase*.061)+phase*.078);
	float thin=sin(phase+7.*d.y+2.*sin(3.*d.z+phase)+4.*d.x);
	float seed=.73*filament+.27*thin;
	float fresh=float(id)>=mode.z ? 1. : 1.-smoothstep(.04,.84,old.a);
	float pigment=mix(old.r*exp(-.26*dt),seed*agitation,
		max(fresh,1.-exp(-2.13*dt*exchange)));
	float aeration=mix(old.g*exp(-.98*dt),.08+.92*smoothstep(.07,.96,thin),
		1.-exp(-dt*3.8*exchange));
	float stress=max(old.b*exp(-3.8*dt),shear);
	imageStore(ink,cell,vec4(pigment,aeration,stress,smoothstep(.018,.15,density)));
	float kick=exchange*(.076+abs(shear-old.b)*.84+.86*abs(compression)/scale);
	// A parallel jet has little transverse work. Only strain, changes in
	// compression and previously advected fronts can wrinkle the surface.
	kick*=.19+.81*smoothstep(.06,.50,flow.w/scale);
	float eddy=sin(dot(d,vec3(11.,-8.,7.))+2.3*filament+phase);
	vec2 wave=advance_wave(uv,dt,kick,vec3(thin,filament,eddy),valid);
	imageStore(waves,cell,vec4(wave,0.,0.));
	// Saturate the response before density calibration. At the water-air
	// interface a moving front persists past loss of its driving strain.
	float folds=stress * (.23*pigment + .24*old.r);
	return .47*tanh(6.8*wave.x+folds);
}

// Individual entrained air pockets are the high-frequency part of the
// optical tracer, invisible outside the liquid. No separate draw, emitter,
// mass, prescribed path or ability to push the world. The previous point
// follows a weighted local velocity and slips slightly upwards.
float random01(uint x) {
	x ^= x >> 16;
	x *= 0x7feb352du;
	x ^= x >> 15;
	x *= 0x846ca68bu;
	return float(x ^ (x >> 16)) * (1./4294967296.);
}

uint site_address(ivec3 c, ivec3 size) {
	return uint((c.z*size.y+c.y)*size.x+c.x);
}

// C27 is transported independently of material resampling. Each entry
// describes air inside this volume, never another share of liquid.
// Indexing the field only after an explicit bounds check prevents an
// escaped pocket from following the last wet texel at the edge.
float water_at(vec3 rel) {
	vec3 uv=rel/extent_pitch.xyz;
	if (any(lessThan(uv,vec3(0.))) || any(greaterThanEqual(uv,vec3(1.)))) return 0.;
	return imageLoad(field,ivec3(uv*vec3(imageSize(field)))).a;
}

// Integrate each pocket against the same trilinear boundary as the
// optical ray. Nearest-cell probes are sufficient for the broad search,
// but would make a surviving pocket blink at a moving voxel boundary.
vec4 flow_at(vec3 rel, out float density) {
	ivec3 size=imageSize(velocity_field);
	vec3 cell=clamp(rel/extent_pitch.xyz*vec3(size)-.5,vec3(0.),vec3(size)-1.001);
	ivec3 c=ivec3(cell);
	vec3 w=fract(cell);
	density=0.;
	if (any(lessThan(rel,vec3(0.))) || any(greaterThanEqual(rel,extent_pitch.xyz))) return vec4(0.);
	vec4 u=vec4(0.);
	for (int k=0;k<8;k++) {
		ivec3 delta=ivec3(k&1,(k>>1)&1,(k>>2)&1);
		vec3 blend=mix(vec3(1.)-w,w,vec3(delta));
		float weight=blend.x*blend.y*blend.z;
		u+=weight*imageLoad(velocity_field,c+delta);
		density+=weight*imageLoad(field,c+delta).a;
	}
	return u;
}

bool entrain(uint slot, float level, out Pocket bubble) {
	uint origin=slot/6u;
	if (origin>=uint(lower_count.w) || mode.y<=0.) return false;
	vec4 u=movement[origin];
	float pitch=extent_pitch.w;
	float scale=sqrt(max(.035,length(environment.xyz)*pitch));
	float turnover=smoothstep(.009,.245,u.w/scale);
	bool incoming=sample_info[origin].w>.5 && length(u.xyz)>.45;
	// An exposed, deforming front can fold air in. The hash stratifies
	// actual opportunities, never excites a stationary or rigid body.
	// A single folding front entrains a short cluster. Each nucleus
	// subsequently has its own velocity, size, exposure and lifetime.
	uint seed=(slot/3u)*2269u+uint(environment.w)*1361u;
	uint particle_seed=slot*223u+seed;
	float chance=incoming ? .82 : 1.-exp(-mode.y*9.4*turnover);
	if (chance<=0. || random01(seed)>=chance) return false;
	vec3 center=particle[origin].center.xyz-lower_count.xyz;
	if (water_at(center)<level) return false;
	vec3 v=vec3(random01(seed+51u),random01(seed+79u),random01(seed+31u))-.5;
	vec3 ray=v/max(.001,length(v));
	float h=pitch*pow(max(.0001,dot(particle[origin].share.xyz,vec3(1.))),1./3.);
	vec3 outside=center+ray*h*.96;
	if (water_at(outside)>level) return false;
	vec3 inside=center;
	for(int j=0;j<4;j++) {
		vec3 m=(inside+outside)*.5;
		if(water_at(m)>level) inside=m;
		else outside=m;
	}
	float size=random01(particle_seed+43u);
	if(slot%3u==0u) size=.39+.61*size;
	float r=mix(.00046+.0043*h,min(.012,.0013+.041*h),size*size*size);
	r=min(r,.29*distance(center,outside));
	if (r<.00021) return false;
	vec3 rel=mix(center,inside,.45+.34*random01(seed+87u));
	vec3 tangent=u.xyz-ray*dot(ray,u.xyz);
	rel+=float(int(slot%3u)-1)*(.11*h+1.3*r)*tangent/max(.12,length(tangent));
	rel+=ray*(random01(particle_seed+113u)-.5)*.18*h;
	float density;
	vec3 velocity=flow_at(rel,density).xyz;
	if(density<level+.008) return false;
	bubble.site=vec4(rel,r*.42);
	bubble.current=vec4(velocity,r*r);
	bubble.slip=vec4(0.);
	return true;
}

bool follow(inout Pocket bubble,float level) {
	float dt=mode.y;
	vec3 p=bubble.site.xyz+prior_min.xyz-lower_count.xyz;
	vec3 prev=bubble.current.xyz;
	vec3 slip=bubble.slip.xyz;
	vec3 forecast=p+(prev+slip)*dt;
	float boundary;
	vec4 u=flow_at(forecast,boundary);
	if (boundary<level*.58) return false;
	// The pressure gradient felt by a tracer changes in a bend. In a
	// freely falling parcel both accelerations cancel. Slip relaxes on a
	// short response, avoiding an instantaneous flip at a sharp turn.
	vec3 buoyancy=(u.xyz-prev)/max(dt,.00001)-environment.xyz;
	float g=length(buoyancy);
	float r=sqrt(max(0.,bubble.current.w));
	vec3 rise=buoyancy/max(.001,g)*min(.29,1.18*sqrt(min(g,24.)*r));
	slip=mix(slip,rise,1.-exp(-dt*14.));
	vec3 rel=p+(.5*(prev+u.xyz)+slip)*dt;
	float density;
	u=flow_at(rel,density);
	if(density<level) return false;
	// Dissolution is a visual radius-squared loss in metres, accelerated
	// by local mixing. A smaller experiment does not erase all nuclei.
	float r2=bubble.current.w-dt*(.00000027+.00068*r+.00000105*min(1.,u.w));
	if (r2<.00000002) return false;
	float age=bubble.slip.w+dt;
	float radius=sqrt(r2)*mix(.42,1.,smoothstep(0.,.052,age));
	bubble.site=vec4(rel,radius*smoothstep(0.,.092,density-level));
	bubble.current=vec4(u.xyz,r2);
	bubble.slip=vec4(slip,age);
	return true;
}

void advect_air(uint i) {
	ivec3 full=imageSize(field);
	float level=imageLoad(field,full-1).r;
	Pocket bubble;
	bool live=false;
	if(mode.z>0. && pockets[i].site.w>0.) {
		bubble=pockets[i];
		live=follow(bubble,level);
	} else {
		live=entrain(i,level,bubble);
	}
	if(!live) {
		pockets[i].site=vec4(0.);
		return;
	}
	pockets[i]=bubble;
	vec3 rel=bubble.site.xyz;
	float radius=bubble.site.w;
	float pitch=extent_pitch.w;
	// Rasterize the nearest centre only in a small neighbourhood. Pack
	// the distance and a stable ID to resolve collisions deterministically.
	ivec3 dim=imageSize(air_sites);
	vec3 vox=extent_pitch.xyz/vec3(dim);
	float pad=radius+max(.14*pitch,.54*length(vox));
	ivec3 lo=max(ivec3(0),ivec3((rel-pad)/vox));
	ivec3 hi=min(dim-1,ivec3((rel+pad)/vox));
	for(int z=lo.z;z<=hi.z;++z) for(int y=lo.y;y<=hi.y;++y) for(int x=lo.x;x<=hi.x;++x) {
		ivec3 cell=ivec3(x,y,z);
		vec3 delta=(vec3(cell)+.5)*vox-rel;
		float r2=dot(delta,delta)/(pitch*pitch);
		uint key=(uint(clamp(2097151.-r2*6000000.,1.,2097151.))<<10) | i;
		atomicMax(sites[site_address(cell,dim)],key);
	}
}

void main() {
	ivec3 cell = ivec3(gl_GlobalInvocationID);
	vec3 step_size = extent_pitch.xyz / vec3(imageSize(field));
	float pitch = extent_pitch.w;
	if(mode.x==3.) {
		uint key=sites[site_address(cell,imageSize(air_sites))];
		imageStore(air_sites,cell,key==0u ? vec4(0.) : pockets[key & 1023u].site);
		return;
	}
	if(mode.x==2.) {
		advect_air(gl_WorkGroupID.x * 128u + gl_LocalInvocationIndex);
		return;
	}
	if(mode.x==1.) {
		calibrate(step_size,pitch);
		return;
	}
	uint lane = gl_LocalInvocationIndex;
	bins[lane] = 0u;
	if (lane < 4u) nearby[lane] = 0u;
	barrier();
	if (lane < uint(lower_count.w)) {
		vec3 block = vec3(gl_WorkGroupSize)*step_size;
		vec3 middle = lower_count.xyz + (vec3(gl_WorkGroupID)+.5)*block;
		vec3 dif = abs(particle[lane].center.xyz-middle) - block*.5;
		Parcel local=particle[lane];
		vec3 support = vec3(max(2.23*pitch,local.center.w));
		vec3 reach = max(abs(local.a.xyz-local.center.xyz), abs(local.b.xyz-local.center.xyz));
		reach += vec3(max(local.a.w,local.b.w));
		if(local.interval.w>0.) reach += vec3(length(step_size));
		support=max(support,reach);
		support=max(support,local.center.w*(vec3(1.)+abs(local.stretch.xyz)*(local.stretch.w*1.34-1.)));
		if (all(lessThan(dif, support))) atomicOr(nearby[lane/32u], 1u << (lane%32u));
	}
	barrier();
	if(lane==0u) {
		// Texture3DRD exposes float formats. Each 16-bit half is an
		// exactly representable integer, including all-ones masks.
		uvec4 ids=uvec4(nearby[0],nearby[1],nearby[2],nearby[3]);
		ivec3 at=ivec3(gl_WorkGroupID);
		imageStore(charts,at,vec4(ids & 65535u));
		at.z+=imageSize(charts).z/2;
		imageStore(charts,at,vec4(ids >> 16u));
	}
	// Uniform per workgroup. A sparse interval has no expensive ink or
	// masonry work in empty blocks, but stale history still gets cleared.
	if ((nearby[0]|nearby[1]|nearby[2]|nearby[3])==0u) {
		imageStore(field,cell,vec4(0.));
		imageStore(interval_map,cell,vec4(0.));
		imageStore(velocity_field,cell,vec4(0.));
		imageStore(ink,cell,vec4(0.));
		imageStore(waves,cell,vec4(0.));
		return;
	}
	vec3 at = lower_count.xyz + (vec3(cell)+.5)*step_size;
	// The same static supports that arrest the parcels delimit wet stone.
	float floor_y=bed.x;
	bool solid=false;
	for(int j=0;j<int(bed.y);++j) {
		vec3 lo=limits[2*j].xyz;
		vec3 hi=limits[2*j+1].xyz;
		if (all(greaterThanEqual(at.xz,lo.xz)) && all(lessThanEqual(at.xz,hi.xz))) {
			if (at.y>=hi.y) floor_y=max(floor_y,hi.y);
			else if (at.y>=lo.y) solid=true;
		}
	}
	float nearest = 1e5, runner_up = 1e5, group = -1.;
	vec3 terms = vec3(0.);
	vec4 motion = vec4(0.);
	float kernel = 0.;
	float closest = 1e10;
	float span = 0.;
	float resolved = 0.;
	float kelvin = 0.;
	vec3 offset_sum=vec3(0.);
	float work=0.;
	uint owner=0u;
	if (mode.w>1.) {
		// A distant parcel's kernel must not move a neighbouring island's
		// tracers even where both compact supports touch the same voxel.
		for(uint k=0u;k<4u;++k) {
			uint mask=nearby[k];
			while(mask!=0u) {
				uint j=32u*k+uint(findLSB(mask));
				mask&=mask-1u;
				vec3 q=(at-particle[j].center.xyz)/pitch;
				float r2=dot(q,q);
				float g=particle[j].share.w;
				if (r2<nearest) {
					if(group!=g) runner_up=nearest;
					nearest=r2;
					owner=j;
					group=g;
				} else if(group!=g) runner_up=min(runner_up,r2);
			}
		}
	}
	for (uint block_id=0u; block_id<4u; ++block_id) {
		uint present = nearby[block_id];
		while (present != 0u) {
			uint sample_id = block_id*32u + uint(findLSB(present));
			present &= present - 1u;
			Parcel p = particle[sample_id];
			vec3 d = (at-p.center.xyz)/pitch;
			float d2 = dot(d,d);
			if(mode.w>1. && group!=p.share.w) continue;
			if(d2<nearest) {nearest=d2;owner=sample_id;}
			float r = p.center.w/pitch;
			float radial = d2/(r*r);
			if (p.stretch.w>1.001) radial=rest_radius2(d,p,r);
			float support = cubic(min(d2 / (1.56 * 1.56),radial));
			kernel += support;
			kelvin += support * sample_info[sample_id].z;
			motion += support * movement[sample_id];
			offset_sum += support*d;
			work += support*dot(d,movement[sample_id].xyz);
			terms.r += p.share.x*1.56668147*cubic(radial)/(r*r*r);
			if (p.share.y > 0.) {
				float integral = p.share.y*sweep(at/pitch,p.a/pitch,p.b/pitch);
				terms.g += integral;
				if (p.interval.w>0.) resolved += integral;
			}
			if (p.interval.w>0.) {
				// Keep an address even for cells whose centre misses a thin
				// interval. No density, light or velocity is added here.
				vec3 ab = p.b.xyz-p.a.xyz;
				vec3 ap = at-p.a.xyz;
				vec3 off = ap - ab*clamp(dot(ap,ab)/max(1e-12,dot(ab,ab)),0.,1.);
				float dist2=dot(off,off);
				float band=max(p.a.w,p.b.w)+length(step_size);
				if(dist2 < min(closest,band*band)) {
					closest=dist2;
					span=float(sample_id+1u);
				}
			}
			// A column integral, later evaluated against height above the bed.
			if(p.share.z>0. && abs(floor_y-sample_info[sample_id].y)<.001)
				terms.b+=p.share.z*disk(dot(d.xz,d.xz),2.16)*pitch;
		}
	}
	// Distinct islands cannot weld through overlapping kernel tails.
	float cut = smoothstep(.08,.72,sqrt(runner_up)-sqrt(nearest));
	terms *= solid ? 0. : cut;
	// Convert the column to a continuous vertical profile. The support
	// weight is zero outside the footprint, even on the bed itself.
	float profile = .385 * smoothstep(0.,.15*pitch,terms.b)
		* exp(clamp((terms.b-at.y+floor_y)/(.40*pitch),-10.,1.8));
	float density = terms.r+terms.g+profile;
	if (kernel>.00001) motion/=kernel;
	else if (density>.018) motion=movement[owner];
	float compression=(work-dot(offset_sum,motion.xyz))/max(.0001,kernel);
	float wave=transport(cell,at,motion,density,owner,pitch,compression);
	// Modulate only the free boundary. Zero support remains zero and
	// the isovalue is calibrated after the perturbation, as for any shape.
	float crest=wave * smoothstep(.055,.24,density)*(1.-smoothstep(.48,.87,density));
	terms*=1.+crest;
	density*=1.+crest;
	// Preserve all four original channels for the receiver and inspector.
	// Remove ONLY the sweep represented by finite section intersections.
	imageStore(field,cell,vec4(terms,density));
	imageStore(interval_map,cell,vec4(solid || cut<.5 ? 0. : span,resolved*cut*(1.+crest),kelvin/max(.00001,kernel),sample_info[owner].z));
	uint bin = uint(min(127.,floor(density * 160.)));
	if (bin>0u) atomicAdd(bins[bin],1u);
	barrier();
	if (bins[lane]>0u) atomicAdd(histogram[lane],bins[lane]);
}
