#[compute]
#version 450
// Bounded world-space projection. The input is local volume, not an SDF
// for a prescribed object. Each workgroup bins its own intersecting kernels.
layout(local_size_x=8,local_size_y=4,local_size_z=4) in;
// Four vec4s per cloud sample. Structural samples carry five further
// vec4s for their section and mitres, or support and local material neighbours.
vec3 turned(vec4 q,vec3 d){return d+2.*cross(q.xyz,cross(q.xyz,d)+q.w*d);}
layout(set=0,binding=0,std430) readonly buffer Source {
	vec4 lower_n;
	vec4 span_volume;
	vec4 source[];
};
layout(set=0,binding=1,rgba16f) uniform writeonly image3D occupancy;
layout(set=0,binding=2,rgba16f) uniform writeonly image3D chart;
layout(push_constant,std430) uniform Options {vec4 mode;};
shared uint present[4];
vec3 support_at(vec3 d, uint b) {
	return turned(source[b+4u],d)*source[b+5u].xwz;
}
float footprint(vec3 v, uint b){
	float w=max(0.,1.-dot(v,v)*source[b+1u].w);
	return w*w*w;
}
// First moment of the measured supports in a common frame. The fourth
// channel traces the departure of local flats from a round contact.
vec4 boundary(vec3 v, uint b){
	vec4 q=source[b+4u];
	vec3 u=abs(v);
	float face=max(u.y,max(u.x,.83*u.z+.47*u.x));
	face=max(face,.42*u.x+.73*u.y+.54*u.z);
	return vec4(turned(vec4(-q.xyz,q.w),v),face-.884*length(v));
}
void main(){
	ivec3 size=imageSize(occupancy);
	vec3 cell=span_volume.xyz/vec3(size);
	uint idx=gl_LocalInvocationIndex;
	if(idx<4u) present[idx]=0u;
	barrier();
	vec3 first=lower_n.xyz+vec3(gl_WorkGroupID*gl_WorkGroupSize)*cell;
	// Up to 128 solid sections. Aerosols can span more than one
	// batch. Cull rows in matching lanes, then test each exact support.
	for(uint id=idx;id<uint(lower_n.w);id+=128u){
		vec4 bound=source[id*(mode.y<.5 ? 9u:4u)];
		vec3 v=bound.xyz-clamp(bound.xyz,first,first+vec3(gl_WorkGroupSize)*cell);
		if(bound.w>0.&&dot(v,v)<=bound.w*bound.w) atomicOr(present[idx>>5],1u<<(idx&31u));
	}
	barrier();
	ivec3 it=ivec3(gl_GlobalInvocationID);
	vec3 p=lower_n.xyz+(vec3(it)+.5)*cell;
	vec3 anchor=vec3(0.);
	vec4 amount=vec4(0.);
	float prism=0.;
	float dominant=0.;
	vec3 origin=vec3(0.);
	vec3 detail=vec3(0.);
	uint carrier=0u;
	vec3 local=vec3(0.);
	// Enumerate set bits in material order, independent of lane scheduling.
	for(uint lane=0u;lane<4u;lane++){
		for(uint mask=present[lane];mask!=0u;mask&=mask-1u){
			for(uint part=32u*lane+uint(findLSB(mask));part<uint(lower_n.w);part+=128u){
				uint b=part*(mode.y<.5?9u:4u);
				vec4 center=source[b];
				vec3 d=p-center.xyz;
				float t=1.-dot(d,d)/(center.w*center.w);
				if(t<=0.)continue;
				vec4 label=source[b+1u];
				vec4 info=source[b+2u];
				float c=t*t*t*label.w;
				if(mode.y>.5){
					// Deform the kernel at constant volume. Its widest axis
					// bounds either a stretched jet or a flattened wake.
					vec4 grad=source[b+3u];
					if(grad.w>0. && grad.w!=1.) {
						vec3 along=grad.xyz*dot(d,grad.xyz);
						d=along/grad.w + (d-along)*sqrt(grad.w);
						float bound2=max(grad.w*grad.w,1./grad.w);
						t=max(0.,1.-dot(d,d)*bound2/(center.w*center.w));
						c=t*t*t*label.w;
					}
					amount+=c*vec4(1.,info.xyz);
					// Follow the optical mass. A dry stream entering a wet
					// wake must not drag that wake's material coordinates.
					anchor+=c*info.x*(label.xyz+d);
					continue;
				}
				vec4 section=source[b+5u];
				vec3 rest=label.xyz+turned(source[b+3u],d);
				if(section.y<=0.){
					vec3 u=support_at(d,b);
					float w=footprint(u,b);
					if(w>dominant){
						dominant=w;
						carrier=b;
						local=u;
						amount=w*vec4(1.,info.xyw);
						anchor=w*rest;
					}
					continue;
				}
				// Union of measured cross sections in their current rigid frames.
				// Neighbours share a bisector. The small overlap keeps the interior
				// continuous in a sampled field, even during a tight turn.
				vec3 v=turned(source[b+4u],d);
				if(section.w>0.){
					// The basal polygon and its sheared end have the same
					// support function as the contact solver (FacetGrowth).
					v.xz-=source[b+6u].xy*v.y;
					vec2 h=section.xz;
					float depth=.5+.5*v.y/section.y;
					vec2 ridge=source[b+6u].zw;
					float shrink=mix(1.,section.w,depth);
					if(ridge.x>0.)shrink=min(1.+(ridge.y-1.)*depth/ridge.x,
						section.w+(ridge.y-section.w)*(1.-depth)/(1.-ridge.x));
					vec2 side=abs(v.xz)-h*shrink;
					vec2 corner=normalize(h.yx);
					float lateral=max(max(side.x,side.y),dot(side,corner)+.60*corner.x*h.x*shrink);
					float dist=max(lateral,abs(v.y)-section.y);
					// A narrow segment still needs a witness in the nearest
					// cell. This expands the lookup band, not the half level.
					float width=max(3.*length(cell),min(h.x,h.y));
					float coverage=clamp(.5-dist/max(.0001,width),0.,1.6);
					if(coverage>prism){
						prism=coverage;
						origin=rest;
						detail=info.xyw;
					}
					continue;
				}
				vec4 a=source[b+6u],z=source[b+7u],slope=source[b+8u];
				float bottom=dot(a.xyz,v)+a.y*section.y-a.w;
				float top=dot(z.xyz,v)-z.y*section.y-z.w;
				// The two mitres approximate the tangent change. Quadratic
				// distance interpolation preserves their common edge and makes
				// the side normal continuous along a curved deposit.
				vec2 turn=.5*(a.xz+z.xz);
				float y=clamp(v.y/section.y,-1.,1.);
				v.xz+=.5*turn*section.y*(1.-y*y);
				vec2 half_span=max(section.xz*.42,section.xz+v.y*(v.y<0.?slope.xy:slope.zw));
				float bevel=min(half_span.x,half_span.y);
				vec2 side=abs(v.xz)-half_span;
				bool joint=(int(info.z)&(v.x<0.?1:2))!=0;
				float lateral=joint ? max(side.x,side.y) : max(max(side.x,side.y),.707107*(side.x+side.y+.6*bevel));
				// The endpoint is its measured section. A new neighbour cannot
				// retroactively carve a point out of an already deposited length.
				float endplane=max(bottom,top);
				if(bottom>top?a.w>0.:z.w>0.)endplane*=2.;
				float lip=max(0.,bevel*.065-abs(lateral-endplane));
				float dist=max(lateral,endplane)+lip*lip/max(.00001,.26*bevel);
				float coverage=clamp(.50-dist/max(.00001,1.14*bevel),0.,1.6);
				if(coverage>prism){
					prism=coverage;
					origin=rest;
					detail=info.xyw;
				}
			}
		}
	}
	if(mode.y<.5){
		if(dominant>0.){
			// Blend material only over the surviving local interfaces of
			// this patch. Dry contacts are a sharp union. No global level.
			vec4 moment=dominant*boundary(local,carrier);
			uvec4 links=uvec4(0);
			for(int i=0;i<2;i++){
				uvec4 words=uvec4(source[carrier+6u+uint(i)]);
				links[2*i]=words.x|(words.y<<16);
				links[2*i+1]=words.z|(words.w<<16);
			}
			for(uint lane=0u;lane<4u;lane++){
				for(uint mask=present[lane]&links[lane];mask!=0u;mask&=mask-1u){
					uint row=32u*lane+uint(findLSB(mask));
					uint b=row*9u;
					vec4 center=source[b];
					vec3 d=p-center.xyz;
					if(dot(d,d)>=center.w*center.w) continue;
					vec3 u=support_at(d,b);
					uint base=uint(source[carrier+8u].x);
					float w=footprint(u,b)*source[base+(row>>2)][row&3u];
					moment+=w*boundary(u,b);
					amount+=w*vec4(1.,source[b+2u].xyw);
					anchor+=w*(source[b+1u].xyz+turned(source[b+3u],d));
				}
			}
			// Project the local centre, not the nearest particle's
			// radius. This removes scallops between samples of a sheet.
			moment/=amount.r;
			float gap=length(moment.xyz)+.66*moment.w-1.;
			float value=clamp(.5-.73*gap,0.,1.4)*smoothstep(0.,.2,dominant);
			float gain=value/amount.r;
			amount*=gain;
			anchor*=gain;
		}
		if(prism>amount.r){
			amount=prism*vec4(1.,detail);
			if(detail.y<0.) amount.b=detail.y; // Exact plane index, never weighted.
			anchor=origin*prism;
		}
	}
	imageStore(occupancy,it,amount);
	imageStore(chart,it,vec4(anchor,mode.y>.5?amount.g:amount.r));
}
