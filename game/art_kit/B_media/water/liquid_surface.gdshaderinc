uniform sampler3D field : filter_linear, repeat_disable;
uniform vec3 lower;
uniform vec3 extent;
uniform float pitch;
#ifdef ADVECTED_COAT
uniform bool pure_clay = false;
uniform bool contributions = false;
#else
uniform bool pure_clay = true;
#endif
varying vec3 entry;

void vertex() {
	// The imported volume is only a conservative ray entry hull.
	VERTEX = lower + ((VERTEX - vec3(0.,.5,0.))*1.16 + .5)*extent;
	entry = VERTEX;
}

// A sparse interval can be narrower than the voxel spacing. The row is an
// address into the same allocation as the density grid, never opacity.
uniform sampler3D interval_map : filter_linear, repeat_disable;
uniform bool resolve_flux = false;
uniform vec4 flux_a[128];
uniform vec4 flux_b[128];

// Resolve both sides of a joint. The grid owner was chosen at the
// *cell centre*, which may lie across a joint from the current ray.
vec2 section_distance(vec3 p,vec4 a,vec4 b) {
	vec3 ab = b.xyz-a.xyz;
	vec3 ap = p-a.xyz;
	float u = clamp(dot(ap,ab)/max(1e-12,dot(ab,ab)),0.,1.);
	float r = max(.00001,mix(abs(a.w),abs(b.w),u));
	float d = length(ap-u*ab);
	return vec2(d/r,max(max(.00015,.14*r),.86*(d-r)));
}

float sample_water(vec3 p, float level, inout float stride_m) {
	vec3 uv = (p-lower)/extent;
	vec4 q = textureLod(field,uv,0.);
	if (!resolve_flux) return q.a;
	ivec3 dim = textureSize(field,0);
	ivec3 cell = clamp(ivec3(uv*vec3(dim)),ivec3(0),dim-1);
	int index = int(texelFetch(interval_map,cell,0).r) - 1;
	if (index < 0 || index >= 128) return q.a;
	vec4 a = flux_a[index];
	vec4 b = flux_b[index];
	vec2 hit = section_distance(p,a,b);
	if (a.w > 0. && index<127) hit = min(hit,section_distance(p,flux_a[index+1],a));
	if (b.w > 0. && index>0) hit = min(hit,section_distance(p,b,flux_b[index-1]));
	stride_m = min(stride_m,hit.y);
	float rr = hit.x;
	float surface = level * max(0.,2.-rr*rr);
	float resolved = textureLod(interval_map,uv,0.).g;
	return max(0.,q.a-resolved) + surface;
}

float density(vec3 p, float level) {
	float step_m = 0.;
	return sample_water(p,level,step_m);
}

vec3 field_normal(vec3 p, float level) {
	vec2 e = vec2(.19*pitch,0.);
	vec3 gradient = vec3(
		density(p-e.xyy,level)-density(p+e.xyy,level),
		density(p-e.yxy,level)-density(p+e.yxy,level),
		density(p-e.yyx,level)-density(p+e.yyx,level));
	return gradient * inversesqrt(max(1e-9,dot(gradient,gradient)));
}

#ifdef ADVECTED_COAT
#include "liquid_section.gdshaderinc"
#include "parcel_brush.gdshaderinc"
#include "res://art_kit/B_media/matter/conductor.gdshaderinc"
#endif

void fragment() {
#ifndef ADVECTED_COAT
	bool contributions = !pure_clay;
#endif
	float level = texelFetch(field,textureSize(field,0)-ivec3(1),0).r;
	vec3 eye = normalize(mat3(INV_VIEW_MATRIX) * VIEW);
	vec3 inv_dir = 1. / (sign(-eye+vec3(1e-7)) * max(abs(eye),vec3(1e-6)));
	vec3 front = (lower-entry)*inv_dir;
	vec3 back = (lower+extent-entry)*inv_dir;
	vec3 lo = min(front,back);
	vec3 hi = max(front,back);
	// Use the far face of the proxy as the ray origin. A close perspective
	// camera can cross the proxy while staying outside the liquid.
	float camera_t = dot(entry - INV_VIEW_MATRIX[3].xyz,eye);
	float t = max(camera_t+.015,max(lo.x,max(lo.y,lo.z)));
	float end = min(hi.x,min(hi.y,hi.z));
	vec3 delta = abs(eye)*vec3(textureSize(field,0))/extent;
	float step_m = .8/max(delta.x,max(delta.y,delta.z));
	bool hit = false;
	float l = t - step_m;
	for (int i=0; i<256; i++) {
		if (t>end) break;
		float stride_m = step_m;
		if (sample_water(entry-eye*t,level,stride_m)>level) {hit=true; break;}
		if (t>=end) break;
		l = t;
		t = min(t+stride_m,end);
	}
	if (!hit) discard;
	for (int i=0; i<6; i++) {
		float mid = (l+t)*.5;
		if (density(entry-eye*mid,level)>level) t=mid; else l=mid;
	}
	vec3 p = entry-eye*t;
	vec3 n = field_normal(p,level);
#ifdef ADVECTED_COAT
	if (section) {
		vec3 axis=INV_VIEW_MATRIX[2].xyz;
		float slice=dot(entry-section_center,axis)/max(.0001,dot(eye,axis));
		vec3 at=entry-eye*slice;
		if (slice>=t && slice<=end && density(at,level)>level) {
			ALBEDO=section_color(at,mat3(INV_VIEW_MATRIX),level);
			p=at;
		} else {
			ALBEDO=vec3(.023,.067,.091)*(.32+.47*max(0.,n.y)+.23*abs(n.x));
		}
	} else if (!pure_clay && !contributions) {
		vec4 front_clip = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p,1.);
		float depth = front_clip.z/front_clip.w;
		if (textureLod(scene_depth,SCREEN_UV,0.).r > depth+.000001) discard;
		if(conductor.r>0.){
			vec4 thermal=textureLod(interval_map,(p-lower)/extent,0.);
			float K=thermal.b>0.?thermal.b:thermal.a;
			Wash layers=read_ink(p,n,1.2);
			vec3 coat=normalize(n+layers.perturb*.084*(.25+layers.moving));
			ALBEDO=alloy(p,coat,eye,K,.105+.085*layers.churn,1.,layers.broad);
		}else{
			ALBEDO = water_finish(p,n,eye,step_m,level,SCREEN_UV,depth,
				PROJECTION_MATRIX*VIEW_MATRIX);
		}
	} else {
#endif
		vec4 q = textureLod(field,(p-lower)/extent,0.);
		vec3 mix_weight = vec3(q.rg, max(0.,q.a-q.r-q.g));
		mix_weight /= max(.001,dot(mix_weight,vec3(1.)));
		vec3 clay = vec3(.745,.788,.8);
		if (contributions) clay = mix_weight.x*vec3(.085,.79,.68) + mix_weight.y*vec3(1.,.44,.06) + mix_weight.z*vec3(.43,.30,1.);
		vec3 sun = normalize(vec3(-.68,.91,.43));
		float diffuse = pow(max(0.,.18+.82*dot(sun,n)),1.45);
		float rim = pow(max(0.,dot(normalize(vec3(.68,.45,-.68)),n)),3.);
		float cavity = 1.-.38*clamp(.5+density(p+.52*pitch*n,level)-level,0.,1.);
		vec3 key = vec3(.98,.93,.81)*(.10+diffuse*.96);
		vec3 bounce = vec3(.11,.165,.225) * (.9+.6*n.y) + vec3(.43,.63,.89)*rim;
		ALBEDO = clay * (key+bounce) * cavity + .05*pow(1.-clamp(dot(n,eye),0.,1.),4.);
#ifdef ADVECTED_COAT
	}
#endif
	vec4 clip = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p,1.);
	DEPTH = clip.z/clip.w;
}
