#[compute]
#version 450
// Adapter for a closed, non-self-intersecting inspection shell. Build the same
// local occupancy .r used by PhaseVolume, without a baked volume or UVs.
// A ray votes "inside" after an odd number of triangle crossings. Three ray
// directions make shared-edge degeneracies local to a single vote.
layout(local_size_x=64,local_size_y=1,local_size_z=1) in;
layout(set=0,binding=0,std430) readonly buffer Faces { float xyz[]; };
layout(set=0,binding=1,std430) buffer Rows { uint bits[]; };
layout(set=0,binding=2,r16f) uniform writeonly image3D occupancy;
layout(push_constant, std430) uniform Settings {
	vec4 origin_count;
	vec4 cells_per_metre_pass;
};

vec3 point(uint i) {
	uint p = 3u*i;
	return (vec3(xyz[p],xyz[p+1u],xyz[p+2u])-origin_count.xyz)*cells_per_metre_pass.xyz;
}

int row_offset(ivec2 p, ivec3 size) {
	return (p.y*size.x+p.x)*(size.z>>5);
}

float wedge(vec2 p, vec2 q) { return p.x*q.y-p.y*q.x; }

// Use half-open edges: a shared diagonal should flip parity only once.
bool owns_boundary(vec2 edge) {
	return edge.y>0. || (edge.y==0. && edge.x<0.);
}

// Store a subcell distance in the surface band. Quantising the first exit
// to a voxel produces visible contour rings on a smooth refracting surface.
int linear_index(ivec3 p, ivec3 n) { return (p.z*n.y+p.y)*n.x+p.x; }

void cross_face(vec3 a, vec3 b, vec3 c, ivec3 n, int start, int axis) {
	vec3 e=b-a, g=c-a;
	float area=wedge(e.xy,g.xy);
	if (abs(area)<1.e-8) return;
	if (area<0.) {
		vec3 tmp=e;
		e=g;
		g=tmp;
		area=-area;
	}
	float incidence = area/length(cross(e,g));
	ivec2 lo=max(ivec2(0),ivec2(ceil(min(a.xy,min(b.xy,c.xy))-.5)));
	ivec2 hi=min(n.xy-1,ivec2(floor(max(a.xy,max(b.xy,c.xy))-.5)));
	for (int j=lo.y; j<=hi.y; j++) {
		for (int i=lo.x; i<=hi.x; i++) {
			vec2 q=vec2(i,j)+.5-a.xy;
			float u=wedge(q,g.xy)/area;
			float v=wedge(e.xy,q)/area;
			if (u<0. || v<0. || u+v>1.) continue;
			if ((u==0. && !owns_boundary(-g.xy)) || (v==0. && !owns_boundary(e.xy)) ||
				(u+v==1. && !owns_boundary(g.xy-e.xy))) continue;
			float hit=a.z+u*e.z+v*g.z-.5;
			int k=clamp(int(ceil(hit)),0,n.z);
			if (incidence>=.5) {
				ivec3 dim=imageSize(occupancy);
				int base=3*((n.x*n.y*n.z)>>5);
				for(int z=max(0,k-6);z<min(n.z,k+6);z++) {
					ivec3 p=ivec3(i,j,z);
					if(axis==1) p=p.zxy;
					if(axis==2) p=p.yzx;
					float weight=max(1.-abs(float(z)-hit)*(incidence/3.),0.);
					if(weight>0.)atomicMax(bits[base+linear_index(p,dim)],floatBitsToUint(weight));
				}
			}
			int row=start+row_offset(ivec2(i,j),n);
			uint mask=0xffffffffu<<uint(k&31);
			for(int word=k>>5; word<(n.z>>5); word++) {
				atomicXor(bits[row+word],mask);
				mask=0xffffffffu;
			}
		}
	}
}

uint inside_at(ivec3 p, ivec3 n, int start) {
	uint word=bits[start+row_offset(p.xy,n)+(p.z>>5)];
	return (word>>uint(p.z&31)) & 1u;
}

void main() {
	ivec3 n=imageSize(occupancy);
	int stride=(n.x*n.y*n.z)>>5;
	if (cells_per_metre_pass.w<.5) {
		uint f=gl_GlobalInvocationID.x;
		if(f>=uint(origin_count.w)) return;
		vec3 a=point(3u*f), b=point(3u*f+1u), c=point(3u*f+2u);
		cross_face(a,b,c,n,0,0);
		cross_face(a.yzx,b.yzx,c.yzx,n.yzx,stride,1);
		cross_face(a.zxy,b.zxy,c.zxy,n.zxy,2*stride,2);
	} else {
		ivec3 p=ivec3(gl_GlobalInvocationID);
		if (p.x>=n.x) return;
		uint votes=inside_at(p,n,0)+inside_at(p.yzx,n.yzx,stride)+inside_at(p.zxy,n.zxy,2*stride);
		float band=uintBitsToFloat(bits[3*stride+linear_index(p,n)]);
		imageStore(occupancy,p,vec4(votes>=2u?1.-.5*band:.5*band));
	}
}
