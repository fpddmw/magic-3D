shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;
#include "res://art_kit/D_events/abrasion/surface_noise.gdshaderinc"
uniform sampler2D moments : filter_nearest, repeat_disable;
uniform int copies = 1;
uniform bool clay = false;
uniform vec3 key = vec3(-.55,.78,.31);
uniform float extinction = 1.45;
uniform vec3 shadow_tint = vec3(.15,.29,.47);
uniform vec3 sun_tint = vec3(1.3,1.53,1.92);
varying flat float stamp;
varying flat float optical;
varying flat float scattering;
varying float clearance;
varying float crosswind;

void vertex(){
	int i=INSTANCE_ID/copies;
	vec4 source=texelFetch(moments,ivec2(0,i),0);
	vec4 lag=texelFetch(moments,ivec2(2,i),0);
	vec4 slip=texelFetch(moments,ivec2(5,i),0);
	vec3 share=texelFetch(moments,ivec2(6,i),0).xyz;
	stamp=fract(slip.w*.618034+float(INSTANCE_ID%copies)*.713);
	// Stretch with the measured trajectory and dilute the optical
	// depth accordingly. This mark never represents additional mass.
	vec2 proj=(mat3(VIEW_MATRIX)*(source.xyz-lag.xyz)).xy;
	float radius=max(.012,1.4*source.w);
	float stretch=1.+min(3.,length(proj)/radius);
	float tilt=atan(proj.y+.0001,proj.x)+.24*(stamp-.5);
	vec2 axis=vec2(cos(tilt),sin(tilt));
	mat2 turn=mat2(axis,vec2(-axis.y,axis.x));
	vec2 xy=turn*(VERTEX.xy*vec2(stretch,1.))*2.*radius;
	vec3 p=mix(source.xyz,lag.xyz,.38);
	clearance=(p.y-share.z+INV_VIEW_MATRIX[1].y*xy.y+INV_VIEW_MATRIX[0].y*xy.x)/radius;
	crosswind=dot(p,vec3(1.1,2.3,.81));
	optical=share.x*extinction/(3.141593*radius*radius*stretch*float(copies));
	// A secondary powder trace follows lift and fast shear. Slow,
	// settling grains are resolved by the independent opaque carrier.
	float lift=smoothstep(.02,.78,slip.y);
	float shear=smoothstep(1.4,4.6,length(slip.xz));
	optical=min(optical,1.6)*(.028+.35*lift+.12*shear);
	vec3 eye=normalize(CAMERA_POSITION_WORLD-p);
	scattering=.23+.74*pow(.5-.5*dot(eye,normalize(key)),2.);
	VERTEX=vec3(xy,0.);
	MODELVIEW_MATRIX=mat4(vec4(1.,0.,0.,0.),vec4(0.,1.,0.,0.),vec4(0.,0.,1.,0.),VIEW_MATRIX*vec4(p,1.));
}

void fragment(){
	vec2 q=UV*2.-1.;
	vec2 p=q*vec2(1.1,1.7)+stamp*21.+.16*crosswind;
	float large=mottling(p*2.);
	float billow=mottling((p+large*.46)*vec2(4.4,6.));
	float dust=mottling(p*25.+.36*billow);
	float tau=smoothstep(.25,.89,.36*large+.5*billow+.14*dust);
	float edge=1.-smoothstep(.06,1.,length(q)+.3*(billow-.5));
	float k=optical*edge*tau*smoothstep(.0,.31,clearance);
	vec3 light=mix(shadow_tint,sun_tint,scattering+.34*billow);
	ALBEDO=clay?vec3(.78):light*(.5+.52*dust);
	ALPHA=.78*(1.-exp(-k));
}
