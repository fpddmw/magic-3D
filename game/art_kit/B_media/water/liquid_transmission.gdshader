shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled, fog_disabled, cull_back, blend_mul;
// Optional overlay for a receiving surface under broad skylight. Project
// the live liquid column onto the receiver, without a shape or a timer.
#include "res://art_kit/B_media/matter/solid_receiver.gdshaderinc"
uniform sampler3D field : filter_linear, repeat_disable;
uniform vec3 lower;
uniform vec3 extent;
uniform bool occupied = false;
uniform float gain : hint_range(0., 2.) = 1.;
varying vec3 surface_point;

void vertex() {
	surface_point = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
}

float optical_depth(vec2 uv, float start, float level) {
	float path=0.;
	float step_size=(1.-start)/16.;
	for(int j=0;j<16;++j) {
		float height=start+step_size*(float(j)+.5);
		float amount=textureLod(field,vec3(uv.x,height,uv.y),0.).a;
		path+=min(1.25,.48*amount/level);
	}
	return path*step_size*extent.y;
}

void fragment() {
	float solid=solid_depth(surface_point);
	vec3 cover=vec3(1.)-solid*vec3(.98,.90,.80);
	if(!occupied && solid<.001) discard;
	ALBEDO=cover;
	ALPHA=1.;
	if(occupied){
	vec3 at=(surface_point-lower)/extent;
	if(all(greaterThanEqual(at.xz,vec2(0.))) && all(lessThanEqual(at,vec3(1.)))){
	float start=max(0.,at.y);
	float level=texelFetch(field,textureSize(field,0)-ivec3(1),0).r;
	float depth=optical_depth(at.xz,start,level);
	if(depth>=.002){
	// A negative second difference in optical path concentrates light.
	// Soften the estimate across a finite footprint of incoming skylight.
	vec2 dx=vec2(.085/extent.x,0.);
	vec2 dz=vec2(0.,.085/extent.z);
	float curve=4.*depth-optical_depth(at.xz+dx,start,level)-optical_depth(at.xz-dx,start,level)
		-optical_depth(at.xz+dz,start,level)-optical_depth(at.xz-dz,start,level);
	float focus=smoothstep(.018,.103,curve);
	float shade=(1.-exp(-2.9*depth));
	ALBEDO=cover*(vec3(1.)+gain*shade*mix(vec3(-.54,-.36,-.29),vec3(.09,.55,.64),focus));
	}
	}
	}
}
