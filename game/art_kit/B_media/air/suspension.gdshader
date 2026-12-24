shader_type spatial;
render_mode unshaded, blend_mix, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled;
#include "res://art_kit/B_media/matter/volume_bounds.gdshaderinc"
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler3D eddies : repeat_enable, filter_linear;
uniform vec3 key = vec3(-.55,.78,.31);
uniform float extinction_m = 1.08;
uniform vec3 low_light = vec3(.19,.215,.25);
uniform vec3 sun_light = vec3(.84,.91,.96);

// Fixed metric scales. The chart is transported and strained by the
// wet part of the local mixture. No screen scroll or global phase.
vec3 folds(vec3 p) {
	return vec3(textureLod(eddies,p,0.).r,textureLod(eddies,p.yzx+.31,0.).r,
		textureLod(eddies,p.zxy+.74,0.).r)-.5;
}
float column(vec3 p) {
	vec3 t = (p-lower)/extent;
	if(min(min(t.x,t.y),t.z)<=0. || max(max(t.x,t.y),t.z)>=1.)return 0.;
	return textureLod(occupancy,t,0.).g;
}
void fragment() {
	vec3 eye=normalize(mat3(INV_VIEW_MATRIX)*VIEW);
	vec2 span=march_limits(eye,INV_VIEW_MATRIX[3].xyz);
	float depth=textureLod(scene_depth,SCREEN_UV,0.).r;
	vec4 view=INV_VIEW_MATRIX*INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,depth,1.);
	if (view.w>0.)span.y=min(span.y,dot(entry-view.xyz/view.w,eye));
	if (span.y<=span.x)discard;
	vec3 sun=normalize(key);
	float trans=1.;
	vec3 radiance=vec3(0.);
	float back=pow(.5-.5*dot(sun,eye),3.);
	float length_m=span.y-span.x;
	// Respect both the evolving footprint and the represented column.
	vec3 texel=extent/vec3(textureSize(occupancy,0));
	float footprint=length(eye*texel);
	float interval=max(footprint*1.31,max(.049,.62*pitch));
	int steps=clamp(int(ceil(length_m/interval)),16,80);
	float ds=length_m/float(steps);
	// Stratify integration of thin wisps. The sample order stays fixed
	// between frames and never perturbs the transported volume.
	float offset=fract(52.982*fract(dot(FRAGCOORD.xy,vec2(.06711056,.00583715))));
	vec3 p=entry-eye*(span.x+mix(.065,.935,offset)*ds);
	for(int i=0;i<steps;i++,p-=eye*ds) {
		if(trans<.014)break;
		if(p.y<bed_y)continue;
		vec4 q=lookup(p);
		if (q.g<=.00049) continue;
		// The .g channel contains only the condensed share. Hot transparent
		// carrier gas does not contribute a painted core.
		float wet=q.g;
		vec3 light=vec3(.68,.74,.8);
		float rho=pow(min(wet,4.),.67);
		if (!pure_clay){
			float r=clamp(q.b/max(q.r,.00003),.025,.36);
			float fraction=clamp(wet/max(q.r,.00003),0.,1.);
			// Stretch the fine folds where the carrier lifts. The broad
			// displacement moves the edge itself, with the sampled column
			// limiting what the fine layer is allowed to show.
			vec3 a=mix(material_at(p),p,.18);
			float slip=clamp(q.a/max(q.r,.00003)*.36,-1.,1.);
			float diffuse=smoothstep(.22,.82,fraction)*(1.-smoothstep(.1,.58,abs(slip)));
			vec3 drift=folds(a*vec3(1.05,.76,1.05));
			vec3 u=a*vec3(1.86,1.06,1.86)+drift*.65;
			u.y-=.12*slip;
			float sweep=textureLod(eddies,u,0.).r-.5;
			float wisp=textureLod(eddies,u.zxy*2.07+drift*.88+sweep*.53,0.).r-.5;
			vec3 air=p+drift*min(.17,r*.87);
			float moved=column(air);
			float local=mix(wet,clamp(moved,.12*wet,2.4*wet),.79);
			float fold=1.-smoothstep(.01,.21,abs(sweep+drift.x*.78+wisp*.37));
			float veil=clamp(.55+1.8*sweep+2.2*drift.z+.72*wisp+.64*fold,.05,1.85);
			// Reduce unresolved contrast through a dense column.
			// The rim can carry finer strokes than its interior.
			float contrast=1.-.46*smoothstep(.017,.066,wet*ds);
			veil=mix(1.,veil,contrast);
			float opening=smoothstep(.003,.147,fraction);
			// Larger condensate presents less cross section per unit mass.
			veil*=mix(1.,smoothstep(-.38,.24,sweep+drift.x*1.33+.56*wisp)*1.26,diffuse);
			rho=pow(min(2.8,local),.81)*veil*opening*(1.-.56*diffuse);
			float edge=column(air+sun*(.54*r));
			float core=column(air+sun*(1.8*r));
			float through=exp(-(edge*1.1+core*2.3)*r*extinction_m);
			float scatter=clamp((local-edge)/max(.052,local),0.,1.);
			light=mix(low_light,sun_light,.88*through);
			light+=vec3(1.,.89,.73)*through*(.21+.47*back)*scatter;
			light*=.82+.22*back+.12*clamp(p.y-bed_y,0.,1.);

		}
		float alpha=1.-exp(-ds*extinction_m*rho);
		radiance+=trans*alpha*light;
		trans*=1.-alpha;
	}
	ALBEDO=radiance/max(.00001,1.-trans);
	ALPHA=1.-trans;
}
