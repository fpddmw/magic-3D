uniform sampler3D occupancy : filter_linear, repeat_disable;
uniform sampler3D chart : filter_linear, repeat_disable;
uniform vec3 lower;
uniform vec3 extent;
uniform float pitch;
uniform float bed_y;
uniform bool pure_clay = false;
uniform bool section = false;
uniform vec3 section_center;
varying vec3 entry;
#ifdef MATERIAL_PLANES
instance uniform bool planar = false;
varying vec3 plane_normal;
varying vec4 formation;
varying float corner_k;
#endif

void vertex(){
#ifdef MATERIAL_PLANES
	plane_normal = NORMAL;
	formation = CUSTOM0;
	corner_k = CUSTOM1.x;
	if (!planar)
#endif
	VERTEX = lower+((VERTEX-vec3(0.,.5,0.))*1.16+.5)*extent;
	entry = VERTEX;
}
vec2 march_limits(vec3 eye,vec3 origin) {
	vec3 inv=1./(sign(-eye+vec3(1.e-7))*max(abs(eye),vec3(1.e-6)));
	vec3 a=(lower-entry)*inv;
	vec3 b=(lower+extent-entry)*inv;
	vec3 lo=min(a,b),hi=max(a,b);
	return vec2(max(dot(entry-origin,eye)+.012,max(lo.x,max(lo.y,lo.z))),min(hi.x,min(hi.y,hi.z)));
}
vec4 lookup(vec3 p) { return textureLod(occupancy,(p-lower)/extent,0.); }
vec3 material_at(vec3 p) {
	vec4 v=textureLod(chart,(p-lower)/extent,0.);
	return v.xyz/max(.00001,v.a);
}
