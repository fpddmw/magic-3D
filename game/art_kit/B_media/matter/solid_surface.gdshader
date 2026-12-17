shader_type spatial;
render_mode unshaded, cull_front, depth_draw_always, shadows_disabled;
#include "volume_bounds.gdshaderinc"
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D masks : repeat_enable, filter_linear_mipmap;
uniform sampler2D inclusions : repeat_enable, filter_linear_mipmap;
uniform sampler2D background : hint_screen_texture, repeat_disable, filter_linear_mipmap;
#include "res://art_kit/B_media/water/finite_reflection.gdshaderinc"
#include "conductor.gdshaderinc"
uniform float melting_k;
uniform bool has_facets = false;
uniform vec4 face_data[512];

vec3 orient(vec4 q,vec3 d){
	return d+2.*cross(q.xyz,cross(q.xyz,d)+q.w*d);
}
float highest(vec4 v){return max(max(v.x,v.y),max(v.z,v.w));}
vec4 diagonals(vec2 d){return vec4(d.x,d.y,(d.x+d.y)/1.4,(d.x-d.y)/1.4);}

// A volume cell selects a local set of planes. Refine the same boundary
// analytically to keep narrow projections continuous across voxel edges.
// Test pairs of opposite planes together, including the four bevels.
vec4 crossing(int row,vec3 ray,vec3 eye,out float back_m){
	vec4 origin=face_data[row],q=face_data[row+1];
	vec4 size=face_data[row+2];
	vec2 tilt=vec2(size.w,face_data[row+3].x);
	vec3 p=orient(q,ray-origin.xyz);
	vec3 v=orient(q,-eye);
	vec4 u=diagonals((p.xz-tilt*p.y)/size.xz);
	vec4 d=diagonals((v.xz-tilt*v.y)/size.xz);
	vec2 ridge=face_data[row+3].yz;
	float s=v.y<0.?-1.:1.;
	vec2 height=(vec2(-size.y,size.y)-s*p.y)/max(.0000001,abs(v.y));
	float t=height.x;
	back_m=height.y;
	vec4 enter=vec4(-1.e7);
	float slope=0.;
	for(int part=0;part<(ridge.x>0.?2:1);part++){
		vec2 lo=part==0?vec2(0.,1.):ridge;
		vec2 hi=part==0 && ridge.x>0.?ridge:vec2(1.,origin.w);
		float grad=(hi.y-lo.y)*.5/(size.y*(hi.x-lo.x));
		float radius=lo.y+grad*(p.y+(1.-2.*lo.x)*size.y);
		vec4 pos=d-grad*v.y,neg=-d-grad*v.y;
		vec4 a=radius-u,b=radius+u;
		// A parallel outside plane rejects the ray. Express the parallel
		// case as a very large positive or negative distance.
		// Mask the exit plane in the entry test and vice versa.
		vec4 candidate=max(mix(vec4(-1.e7),a/min(pos,vec4(-.0000001)),lessThan(pos,vec4(0.))),
			mix(vec4(-1.e7),b/min(neg,vec4(-.0000001)),lessThan(neg,vec4(0.))));
		vec4 leave=min(mix(vec4(1.e7),a/max(pos,vec4(.0000001)),greaterThanEqual(pos,vec4(0.))),
			mix(vec4(1.e7),b/max(neg,vec4(.0000001)),greaterThanEqual(neg,vec4(0.))));
		float front=highest(candidate);
		if(front>t){
			enter=candidate;
			slope=grad;
			t=front;
		}
		back_m=min(back_m,-highest(-leave));
	}
	vec3 n=vec3(0.,-s,0.);
	if(t>height.x){
		vec4 at=u+t*d;
		vec2 k;
		if(enter.x==t)k=vec2(sign(at.x),0.);
		else if(enter.y==t)k=vec2(0.,sign(at.y));
		else if(enter.z==t)k=vec2(sign(at.z)/1.4);
		else k=vec2(1.,-1.)*(sign(at.w)/1.4);
		k/=size.xz;
		n=normalize(vec3(k.x,-slope-dot(k,tilt),k.y));
	}
	return vec4(orient(vec4(-q.xyz,q.w),n),t);
}

// Distance to a real lateral edge. The closest of the four paired
// planes owns the surface, the second bounds its facet. No voxel pitch.
float facet_edge(int row,vec3 p){
	vec4 origin=face_data[row], span=face_data[row+2], shape=face_data[row+3];
	vec3 v=orient(face_data[row+1],p-origin.xyz);
	float t=.5+.5*v.y/span.y;
	float r=mix(1.,origin.w,t);
	if(shape.y>0.) r=min(1.+(shape.z-1.)*t/shape.y,origin.w+(shape.z-origin.w)*(1.-t)/(1.-shape.y));
	vec2 u=(v.xz-vec2(span.w,shape.x)*v.y)/span.xz;
	float h=1.4/length(1./span.xz);
	vec4 dist=abs(vec4(r)-abs(diagonals(u)))*vec4(span.xz,h,h);
	vec2 a=min(dist.xy,dist.zw),b=max(dist.xy,dist.zw);
	float second=min(max(a.x,a.y),min(b.x,b.y));
	return min(second,max(0.,span.y-v.y));
}
float density(vec3 p) {
	return min(lookup(p).r,max(0.,(p.y-bed_y)/pitch*12.));
}
vec3 normal_at(vec3 p,float step_m){
	vec3 width=max(vec3(step_m),.98*extent/vec3(textureSize(occupancy,0)));
	vec3 dx=vec3(width.x,0.,0.),dy=vec3(0.,width.y,0.),dz=vec3(0.,0.,width.z);
	vec3 grad=vec3(density(p-dx)-density(p+dx),
		density(p-dy)-density(p+dy),density(p-dz)-density(p+dz))/width;
	return normalize(grad+vec3(1.e-6));
}
void fragment(){
	vec3 eye=normalize(mat3(INV_VIEW_MATRIX)*VIEW);
	vec2 range_m=march_limits(eye,INV_VIEW_MATRIX[3].xyz);
	float t=range_m.x;
	float stop=range_m.y;
	const float level=.5;
	vec3 freq=abs(eye)*vec3(textureSize(occupancy,0))/extent;
	float stride=.77/max(freq.x,max(freq.y,freq.z));
	bool cut=false;
	if(section){
		vec3 axis=INV_VIEW_MATRIX[2].xyz;
		float slice=dot(entry-section_center,axis)/max(.0001,dot(axis,eye));
		t=max(slice,t);
		cut=density(entry-eye*t)>level;
	}
	bool hit=false;
	bool planar=false;
	int plane_index=-1;
	vec3 face=eye;
	float trace_start=t;
	int tested=-1;
	for(int i=0;i<204;i++){
		if(t>stop) break;
		vec3 probe=entry-eye*t;
		vec4 sample_v=lookup(probe);
		if(has_facets && sample_v.r>.10 && sample_v.b<0. && !cut){
			ivec3 dims=textureSize(occupancy,0);
			ivec3 cell=clamp(ivec3((probe-lower)/extent*vec3(dims)),ivec3(0),dims-ivec3(1));
			int row=-int(texelFetch(occupancy,cell,0).b)-1;
			if(row>=0){
				if(row!=tested){
					tested=row;
					float rear;
					vec4 contact=crossing(row,entry,eye,rear);
					if(contact.w<=rear && contact.w>=trace_start && contact.w<=stop && entry.y-eye.y*contact.w>=bed_y){
						t=contact.w;
						face=contact.xyz;
						plane_index=row;
						// A voxel may straddle a ridge. Compare the actual
						// intersections of the other contributors to that cell
						// instead of choosing one plane for the entire square.
						vec3 uv=(entry-eye*t-lower)/extent*vec3(dims);
						ivec3 lo=ivec3(floor(uv-.5));
						int other=-1;
						for(int k=0;k<8;k++){
							ivec3 near_cell=lo+ivec3(k&1,(k>>1)&1,k>>2);
							near_cell=clamp(near_cell,ivec3(0),dims-ivec3(1));
							int id=-int(texelFetch(occupancy,near_cell,0).b)-1;
							if(id<0 || id==row || id==other)continue;
							other=id;
							vec4 nearer=crossing(id,entry,eye,rear);
							if(nearer.w<t && nearer.w<=rear && nearer.w>=trace_start && entry.y-eye.y*nearer.w>=bed_y){
								t=nearer.w;
								face=nearer.xyz;
								plane_index=id;
							}
						}
						planar=true;
						hit=true;
						break;
					}
				}
				t+=stride;
				continue;
			}
		}
		if(sample_v.r>level && probe.y>bed_y+.04167*pitch){hit=true;break;}
		t+=stride;
	}
	if(!hit) discard;
	if(!planar){
		float low=t-stride;
		for(int k=0;k<5;k++){
			float mid=.5*(low+t);
			if(density(entry-eye*mid)>level)t=mid;else low=mid;
		}
	}
	vec3 p=entry-eye*t;
	vec4 clip=PROJECTION_MATRIX*VIEW_MATRIX*vec4(p,1.);
	DEPTH=clip.z/clip.w;
	if(textureLod(scene_depth,SCREEN_UV,0.).r > DEPTH+.000002) discard;
	vec3 n=cut?eye:(planar?face:normal_at(p,max(.065*pitch,stride*.77)));
	float diffuse=max(0.,dot(n,normalize(vec3(-.62,.88,.46))));
	float edge=pow(max(0.,1.-dot(n,eye)),4.);
	vec3 c=vec3(.14,.175,.22)*(.85+.58*n.y)+diffuse*vec3(.78,.72,.65)+vec3(.19,.26,.32)*edge;
	if(!pure_clay && conductor.r>0.){
		vec4 local=lookup(p);
		float liquid=1.-clamp(local.a/max(.00001,local.r),0.,1.);
		vec3 material=material_at(p);
		float satin=texture(masks,material.xz*6.+material.y*vec2(-.69,.42)).b;
		float fracture=clamp(local.g/max(local.r,.00001),0.,1.);
		c=alloy(p,n,eye,melting_k,.43+.25*fracture-.23*liquid,liquid,satin-.5);
	}else if(!pure_clay) {
		// Thickness is the sum of actual solid ray segments. Gaps in a
		// broken body or liquid passages never absorb as solid material.
		float path=0.;
		float span=max(.00001,stop-t);
		float ds=span/36.;
		float bevel;
		float contact=1.;
		vec3 reverse_n=-n;
		float inside=0.;
		vec3 transmitted=refract(-eye,n,.763);
		if(planar){
			vec4 span_local=face_data[plane_index+2];
			float width=clamp(min(span_local.x,span_local.z)*.054,.00028,.008);
			float separation=facet_edge(plane_index,p);
			bevel=1.-smoothstep(.0,width,separation);
			contact=smoothstep(.0,3.*width,p.y-bed_y);
			float far_t;
			// Trace the refracted ray back through the same finite grain.
			vec4 rear=crossing(plane_index,p,transmitted,far_t);
			reverse_n=rear.xyz;
			inside=max(.0,-rear.w);
		}else{
			vec3 broad=normal_at(p,max(pitch*.28,1.9*stride));
			bevel=clamp(2.*length(n-broad),0.,1.);
		}
		// Material coordinates move with the bonded volume, with a metric
		// wavelength independent of changing sample count and fragment size.
		vec3 q=material_at(p)/.038;
		vec2 uv=(q.xy+vec2(.38,-.27)*q.z)*.073;
		vec4 grains=texture(masks,uv);
		vec4 finer=texture(masks,uv.yx*1.84+vec2(.14,.37));
		vec4 loc=lookup(p);
		float split=clamp(loc.g/max(loc.r,.00001),0.,1.);
		float wet=1.-smoothstep(.40,.98,loc.a/max(loc.r,.00001));
		float body=0.;
		float sparks=0.;
		for(int k=0;k<36;k++){
			vec3 hit_p=p-(float(k)+.5)*ds*eye;
			float mass=smoothstep(level*.82,level*1.11,density(hit_p));
			path+=ds*mass;
			if(k%4==0 && mass>.2){
				vec3 place=material_at(hit_p)/.038;
				vec2 st=(place.xy+vec2(.48,.21)*place.z)*.105;
				float occlusion=mass*exp(-path*8.);
				float vein=textureLod(masks,st,.65).g;
				body+=vein*occlusion;
				sparks+=textureLod(inclusions,st.yx,.6).r*occlusion;
			}
		}
		vec3 sun=normalize(vec3(-.65,.85,.45));
		float facing=clamp(dot(eye,n),0.,1.);
		vec3 R=reflect(-eye,n);
		float w=pow(1.-facing,3.);
		float frost=smoothstep(.30,.83,grains.r+.39*finer.r)*(1.-.88*wet);
		float vein=smoothstep(.08,.46,grains.g+.37*finer.g);
		float incident=clamp(.23+.77*dot(sun,n),0.,1.);
		float lobe=dot(R,sun);
		float glint=pow(max(0.,lobe),64.)*.93+pow(max(0.,lobe),380.)*2.05;
		float gleam=1.-smoothstep(.008,.035,abs(R.x+.25*R.y-.53));
		float sky=smoothstep(.38,.86,R.y);
		float blade=smoothstep(.63,.68,R.y)*(1.-smoothstep(.69,.78,R.y));
		vec2 bend=(mat3(VIEW_MATRIX)*n).xy;
		if(planar){
			bend+=.44*(mat3(VIEW_MATRIX)*reverse_n).xy;
		}
		vec2 sample_uv=clamp(SCREEN_UV-.09*bend*(.3+.7*clamp(path*8.,0.,1.)),vec2(0.),vec2(1.));
		if(textureLod(scene_depth,sample_uv,0.).r>DEPTH+.000001)sample_uv=SCREEN_UV;
		vec3 back=textureLod(background,sample_uv,1.8).rgb;
		vec3 through=back*exp(-path*vec3(29.,10.,4.8));
		// One optical response across free drops, bonded sections and
		// flat growth faces. Only a resolved face supplies an exit normal.
		vec3 sky_c=vec3(.17,.42,.62)*sky+vec3(.33,.64,.85)*blade;
		float lip=pow(bevel,1.58);
		float exit_light=clamp(dot(reverse_n,normalize(vec3(.58,.98,-.62))),.0,1.);
		float reflection=1.-smoothstep(.57,.74,dot(transmitted,reverse_n));
		float transmission=exp(-(planar?inside:path)*6.);
		float facet=.1+.9*incident;
		float optical_depth=1.-exp(-path*18.);
		vec3 cobalt=mix(vec3(.003,.010,.093),vec3(.035,.29,1.28),facet*facet);
		float planes=texture(masks,uv*.42+.17*bend).b;
		vec4 flaw=texture(inclusions,uv*.47+vec2(.13,.26));
		float rough=.48*grains.b+.23*finer.b+.64*planes;
		float side_light=smoothstep(-.44,.78,dot(n,normalize(vec3(.80,.64,.02))));
		float split_light=smoothstep(.05,.9,exit_light)*(.52+.68*planes);
		vec3 ice=mix(cobalt,vec3(.017,.16,.52),.26*transmission);
		vec3 light=(vec3(.045,.29,.95)*exit_light+vec3(.035,.15,.53)*reflection);
		light*=(.065+.74*transmission)*(.21+.96*rough)*smoothstep(.0,.045,path);
		vec3 fine=vec3(.22,.81,1.3)*(.022*body+.10*sparks+.10*frost+.32*vein)*(.24+facet);
		fine+=vec3(.31,.79,1.)*(.16*flaw.g+.068*flaw.b)*optical_depth;
		vec3 spec=vec3(.26,.75,1.32)*(.12+1.16*incident+exit_light)*(.53*w+.66*lip)*(.23+1.23*grains.a)*contact;
		c=through*(.65+.16*wet)+ice*optical_depth*(.17+1.12*rough)+light+fine+spec+sky_c*(.33+.52*w);
		c+=vec3(.075,.36,1.)*side_light*(.04+.65*rough)*(.24+split_light)*optical_depth;
		c+=vec3(.054,.243,.55)*split_light*(.13+.45*transmission);
		c+=vec3(.84,.92,1.)*(glint+.65*split*(vein+.42*frost)+.09*wet);
		c+=reflected_light(p,R,.57)*.23+vec3(.31,.76,1.)*gleam*(.09+.22*w);
		c*=.6+.4*contact;
		if(cut)c=mix(vec3(.09,.44,.64),vec3(.83,.98,1.),.41+.32*grains.b+.26*vein);
	}
	ALBEDO=c;
}
