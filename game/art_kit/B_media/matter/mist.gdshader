shader_type spatial;
render_mode unshaded, blend_mix, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled;
#include "volume_bounds.gdshaderinc"
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D eddies : hint_normal, repeat_enable, filter_linear_mipmap;

float whorl(vec3 p) {
	// Two oblique slices of the existing wash advected by the material
	// coordinates. No camera space smoke sheet or elapsed-time scroll.
	vec2 u=p.xy+vec2(.51,-.29)*p.z;
	vec2 v=p.zy+vec2(.37,.24)*p.x;
	vec2 a=textureLod(eddies,u*.23,2.6).rg-.5;
	vec2 b=textureLod(eddies,v*.34+a*.31,2.1).rg-.5;
	vec2 c=textureLod(eddies,(u-v*.28)*.91+b*.43,1.4).rg-.5;
	return dot(a,vec2(1.51,.95))+dot(b,vec2(-1.24,1.03))+dot(c,vec2(.49,-.38));
}
void fragment(){
	vec3 eye=normalize(mat3(INV_VIEW_MATRIX)*VIEW);
	vec2 range_m=march_limits(eye,INV_VIEW_MATRIX[3].xyz);
	float stop=range_m.y;
	float depth=textureLod(scene_depth,SCREEN_UV,0.).r;
	vec4 world=INV_VIEW_MATRIX*INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,depth,1.);
	if(world.w>0.)stop=min(stop,dot(entry-world.xyz/world.w,eye));
	float step_m=max(.0001,(range_m.y-range_m.x)/58.);
	float t=range_m.x+.5*step_m;
	if(stop<=t)discard;
	float trans=1.;
	vec3 radiance=vec3(0.);
	vec3 sky=normalize(vec3(-.63,.9,.31));
	for(int i=0;i<58;i++){
		if(t>stop || trans<.018)break;
		vec3 p=entry-eye*t;
		vec4 q=lookup(p);
		if(q.g>.00002) {
			float mist=q.g;
			vec3 light=vec3(.65,.72,.77);
			float rho=min(1.8,sqrt(mist));
			if(!pure_clay){
				float r=q.b/q.r;
				vec3 uvw=(.28*p+.72*material_at(p))/max(.138,pitch);
				float curl=whorl(uvw*.43);
				float detail=smoothstep(-.09,.33,curl+log(1.+mist)*.067);
				float folds=smoothstep(.08,.29,abs(curl+.18))*detail;
				float over=lookup(p+sky*(r*.52)).g;
				float sun=exp(-.44*over);
				float rim=clamp((mist-over)/max(mist,.001),0.,1.);
				light=mix(vec3(.135,.22,.32),vec3(.81,.91,.98),sun);
				light+=rim*vec3(.51,.63,.65)+sun*folds*vec3(.18,.13,.07);
				rho*=.028+1.45*detail+.35*folds;
			}
			float extinction=1.-exp(-rho*.76*step_m);
			radiance+=light*trans*extinction;
			trans*=1.-extinction;
		}
		t+=step_m;
	}
	ALBEDO=radiance/max(.00001,1.-trans);
	ALPHA=1.-trans;
}
