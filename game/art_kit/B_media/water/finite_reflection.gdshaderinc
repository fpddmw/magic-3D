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
