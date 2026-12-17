#[compute]
#version 450
// Signed distances, half thickness, material coordinates and local velocity
// from the *same* subvolumes. One set of bins for both sides of the front.
layout(local_size_x=4,local_size_y=4,local_size_z=4) in;
struct Element {
    vec4 point_mg;
    vec4 normal_area;
    vec4 rest_air;
    vec4 speed_strain;
};
layout(set=0,binding=0,std430) readonly buffer Input { Element points[]; };
layout(set=0,binding=1,std430) buffer Bins { uint bins[]; };
layout(rgba16f,set=0,binding=2) uniform restrict writeonly image3D distances;
layout(rgba16f,set=0,binding=3) uniform restrict writeonly image3D frozen;
layout(rgba16f,set=0,binding=4) uniform restrict writeonly image3D mobile;
layout(rgba16f,set=0,binding=5) uniform restrict writeonly image3D motion;
layout(rgba16f,set=0,binding=6) uniform restrict writeonly image3D interface_data;
layout(rgba16f,set=0,binding=7) uniform restrict writeonly image3D air_sites;
struct Region { vec4 low; vec4 high; vec4 rest; vec4 orientation; vec4 planes[28]; };
layout(set=0,binding=8,std430) readonly buffer Fronts { Region pieces[]; };
layout(rgba16f,set=0,binding=9) uniform restrict writeonly image3D curved;
// Exact support for a visible face. One row per physical region,
// independent of the resolution of the shared volume.
layout(rgba32f,set=0,binding=10) uniform restrict writeonly image2D boundary_data;
// One optional fracture record per material point. Use the same neighbour
// bins as the support and never spread damage through empty space.
struct Mark { vec4 plane; vec2 state; uvec2 ids; };
layout(set=0,binding=11,std430) readonly buffer Scars { Mark marks[]; };
struct Measure { vec4 front_speed; vec4 axis_enthalpy; };
layout(set=0,binding=12,std430) readonly buffer Survey { Measure history[]; };
layout(rgba16f,set=0,binding=13) uniform restrict writeonly image3D uptake;
layout(push_constant, std430) uniform Parameters {
    vec4 origin_n;
    vec4 span_h;
    vec4 law; // fluid and solid density, support height, pass
    vec4 region_count;
};
const int LIMIT=112;
const int EXTRA=262144;
const float R=2.16;
const float AREA=.78539816*R*R;
const float EPS=.000001;

int block(ivec3 p,ivec3 dim) {
    return (p.x+dim.x*(p.y+dim.y*p.z))*(LIMIT+2);
}
struct Stencil {
    vec3 moment;
    vec3 diagonal;
    vec3 mixed;
    float weight;
    float volume;
    float skin;
    float nearest;
    vec4 rest;
    vec4 velocity;
};
Stencil begin_stencil() {
    return Stencil(vec3(0),vec3(0),vec3(0),0.,0.,0.,R*R,vec4(0),vec4(0));
}
void deposit(inout Stencil s,vec3 d,float w,float v,float thickness,vec4 rest,vec4 speed){
    // The fraction changes the thickness of a lamina, not its centreline.
    float f=w*min(1.,sqrt(v*3.));
    s.weight+=f;
    s.moment+=f*d;
    s.diagonal+=f*d*d;
    s.mixed+=f*d*d.yzx;
    s.nearest=min(s.nearest,dot(d,d));
    s.volume+=v*w;
    s.skin+=thickness*f;
    s.rest+=rest*f;
    s.velocity+=speed*f;
}
// The largest cofactor is a stable least-squares normal when two
// independent tangents are supported. A line or single drop has no
// second tangent. Neither can close a gap in a neighbouring surface.
vec2 mobile_plane(vec3 diag,vec3 off,vec3 m,float weight){
    vec3 c0=vec3(diag.x,off.x,off.z);
    vec3 c1=vec3(off.x,diag.y,off.y);
    vec3 c2=vec3(off.z,off.y,diag.z);
    vec3 a=cross(c1,c2),b=cross(c2,c0),c=cross(c0,c1);
    vec3 n=a.x>b.y?(a.x>c.z?a:c):(b.y>c.z?b:c);
    float area=length(n);
    n/=max(.000001,area);
    float variance=dot(n,mat3(c0,c1,c2)*n);
    float normal=dot(n,m);
    float lateral=length(m-n*normal);
    float valid=smoothstep(.035,.152,area)*(1.-smoothstep(.048,.175,variance));
    valid*=smoothstep(.39,1.48,weight)*(1.-smoothstep(.39,.89,lateral));
    return vec2(normal,valid);
}
vec2 surface(Stencil s,bool solid,out vec2 plane) {
    plane=vec2(0.);
    if(s.weight<EPS)return vec2(R,0.);
    vec3 m=s.moment/s.weight;
    vec3 diag=s.diagonal/s.weight-m*m;
    vec3 cross_terms=s.mixed/s.weight-m*m.yzx;
    vec3 cm=diag*m+cross_terms*m.yzx+cross_terms.zxy*m.zxy;
    // A thin sheet has high in-plane variance and a narrow normal
    // distribution. Remove tangential bias from irregular sampling.
    float d=length(m-cm*1.12);
    if(!solid){
        plane=mobile_plane(diag,cross_terms,m,s.weight);
        d=mix(d,abs(plane.x),plane.y);
    }
    float w=clamp(1.-d*d/(R*R),.25,1.);
    float density=s.volume/(w*w*w*w);
    // Local area integral of the compact kernel. It gives a thickness
    // even when a sheet fits inside a single cell of the display field.
    float layer=density/AREA;
    float thick=solid?s.skin/s.weight:layer;
    float isolated=(1.-smoothstep(.64,1.64,s.weight/(w*w*w)))*(1.-plane.y);
    float extent=mix(layer,pow(max(.00001,density),1./3.)*1.10,isolated);
    float radius=min(.72,.5*extent);
    if(solid)radius=mix(min(.735,.5*layer),min(.73,.5*thick),.67);
    float margin=smoothstep(.0,.19,s.weight);
    radius*=margin;
    // Dense regions retain a continuous interior even at isotropic samples.
    plane.y*=1.-smoothstep(.45,.65,radius);
    return vec2(max(d-radius,sqrt(s.nearest)-mix(1.09+.27*plane.y,.62,isolated)),radius);
}
// A block outside every support can advance as far as the nearest
// occupied block. Search small neighbourhoods once per empty tile.
shared uint clear_radius;
// Diagnostic palette only. The key is the least surviving material uid.
float island_tint(uint key) {
    return fract(float(key%65536u)*.618033989+.051);
}
void main() {
    ivec3 dim=imageSize(distances);
    ivec3 tiles=dim/4;
    int count=int(origin_n.w);
    int id=int(gl_GlobalInvocationID.x+gl_GlobalInvocationID.y*gl_NumWorkGroups.x*4u+
        gl_GlobalInvocationID.z*gl_NumWorkGroups.x*gl_NumWorkGroups.y*16u);
    int blocks=tiles.x*tiles.y*tiles.z;
    int tail=blocks*(LIMIT+2);
    if(law.w<.5) {
        if(id==0)bins[tail]=0u;
        if(id<blocks){bins[id*(LIMIT+2)]=0u;bins[id*(LIMIT+2)+1]=0u;}
        return;
    }
    float h=span_h.w;
    vec3 cell=span_h.xyz/vec3(dim);
    if(law.w<1.5) {
        if(id>=count+int(region_count.x))return;
        bool plane=id>=count;
        vec3 p=vec3(0.),a,c;
        if(plane){
            int index=id-count;
            imageStore(boundary_data,ivec2(0,index),pieces[index].low);
            imageStore(boundary_data,ivec2(1,index),pieces[index].orientation);
            if(region_count.w>0.){
                Measure r=history[int(pieces[index].high.w)];
                imageStore(boundary_data,ivec2(32,index),r.front_speed);
                imageStore(boundary_data,ivec2(33,index),r.axis_enthalpy);
            }
            if(region_count.y>0.){
                Mark m=marks[int(pieces[index].high.w)];
                imageStore(boundary_data,ivec2(30,index),m.plane);
                imageStore(boundary_data,ivec2(31,index),vec4(m.state,island_tint(m.ids.y),0.));
            }
            for(int k=0;k<int(pieces[index].low.w);k++)
                imageStore(boundary_data,ivec2(k+2,index),pieces[index].planes[k]);
            a=pieces[id-count].low.xyz-origin_n.xyz-1.6*cell;
            c=pieces[id-count].high.xyz-origin_n.xyz+1.6*cell;
        }else{
            if(points[id].normal_area.w<0.)return;
            p=points[id].point_mg.xyz-origin_n.xyz;
            a=p-R*h;c=p+R*h;
        }
        ivec3 low=max(ivec3(0),ivec3(floor(a/(4.*cell))));
        ivec3 high=min(tiles-1,ivec3(floor(c/(4.*cell))));
        for(int z=low.z;z<=high.z;z++)for(int y=low.y;y<=high.y;y++)for(int x=low.x;x<=high.x;x++) {
            vec3 d=max(abs(p-(vec3(x,y,z)*4.+2.)*cell)-2.*cell,vec3(0));
            if(!plane&&dot(d,d)>R*R*h*h)continue;
            int b=block(ivec3(x,y,z),tiles);
            uint at=atomicAdd(bins[b],1u);
            if(at<uint(LIMIT))bins[b+2+int(at)]=uint(id);
            else {
                uint slot=atomicAdd(bins[tail],1u);
                if(slot<uint(EXTRA)){
                    int link=tail+1+2*int(slot);
                    bins[link]=uint(id);
                    bins[link+1]=atomicExchange(bins[b+1],uint(link));
                }
            }
        }
        return;
    }
    ivec3 index=ivec3(gl_GlobalInvocationID);
    int b=block(ivec3(gl_WorkGroupID),tiles);
    int n=int(bins[b]);
    if(n==0){
        if(gl_LocalInvocationIndex==0u)clear_radius=4u;
        barrier();
        uint zone=4u;
        for(int k=int(gl_LocalInvocationIndex);k<343;k+=64){
            ivec3 offset=ivec3(k%7,(k/7)%7,k/49)-3;
            ivec3 q=ivec3(gl_WorkGroupID)+offset;
            if(any(lessThan(q,ivec3(0)))||any(greaterThanEqual(q,tiles)))continue;
            if(bins[block(q,tiles)]!=0u){
                ivec3 l=abs(offset);
                zone=min(zone,uint(max(max(l.x,l.y),l.z)));
            }
        }
        atomicMin(clear_radius,zone);
        barrier();
        float space=4.*min(min(cell.x,cell.y),cell.z)/h;
        float jump=max(R,1.+(float(clear_radius)-1.)*space);
        imageStore(distances,index,vec4(jump,jump,0,0));
        imageStore(frozen,index,vec4(0));
        imageStore(mobile,index,vec4(0));
        imageStore(motion,index,vec4(0));
        imageStore(interface_data,index,vec4(0));
        imageStore(air_sites,index,vec4(0));
        imageStore(uptake,index,vec4(0));
        if(region_count.x+region_count.y>0.)imageStore(curved,index,vec4(jump,0,0,0));
        return;
    }
    vec3 p=origin_n.xyz+(vec3(index)+.5)*cell;
    Stencil ice=begin_stencil();
    Stencil liquid=begin_stencil();
    vec4 orientation=vec4(0.);
    float patch_d=R;
    vec2 acquired=vec2(0.);
    vec2 damage=vec2(0.);
    float marked=0.;
    vec4 lens=vec4(0.);
    float closest=.81;
    float inv_h=1./h;
    float scale=1.e-6*inv_h*inv_h*inv_h;
    // Never silently truncate a dense tile. The spill list is shared, and
    // a fully exhausted list only changes traversal cost, not the surface.
    int spill=int(bins[b+1]);
    bool scan=n>LIMIT&&int(bins[tail])>EXTRA;
    if(scan)n=count+int(region_count.x);
    float contact=R;
    int owner=-1;
    for(int k=0;k<n;k++){
        int i=k;
        if(!scan){
            if(k<LIMIT)i=int(bins[b+2+k]);
            else{i=int(bins[spill]);spill=int(bins[spill+1]);}
        }
        if(i>=count){
            int slot=i-count;
            vec4 a=pieces[slot].low;
            vec3 b=pieces[slot].high.xyz;
            vec3 away=max(a.xyz-p,p-b);
            if(any(greaterThan(away,vec3(max(0.,contact)*h))))continue;
            float gap=-1.e8;
            for(int face=0;face<int(a.w);face++){
                vec4 wall=pieces[slot].planes[face];
                gap=max(gap,dot(p,wall.xyz)-wall.w);
            }
            gap*=inv_h;
            if(gap<contact){contact=gap;owner=slot;}
            continue;
        }
        if(scan&&points[i].normal_area.w<0.)continue;
        vec4 raw=points[i].point_mg;
        vec3 d=(p-raw.xyz)*inv_h;
        float ww=1.-dot(d,d)/(R*R);
        if(ww<=0.)continue;
        float w=ww*ww*ww;
        float air=points[i].rest_air.w;
        if(dot(d,d)<closest&&air>.001){
            closest=dot(d,d);
            float variation=fract(dot(points[i].rest_air.xyz,vec3(73.61,35.43,181.22)));
            float lens_radius=h*min(.147,sqrt(air)*(.031+.24*variation*variation*variation));
            if(raw.w<0.)lens_radius=min(lens_radius,-raw.w*(.48e-6/law.y)/points[i].normal_area.w);
            lens=vec4(raw.xyz-origin_n.xyz,lens_radius*sign(raw.w));
        }
        if(raw.w<0.){
            float vol=-raw.w*scale/law.y;
            float thick=vol*h*h/points[i].normal_area.w;
            vec3 axis=points[i].normal_area.xyz;
            float pz=dot(axis,d);
            float radius=1.56*sqrt(points[i].normal_area.w/3.14159265)*inv_h;
            float side=length(d-axis*pz)-radius;
            patch_d=min(patch_d,max(side,abs(pz)-.5*thick));
            float f=w*min(1.,sqrt(vol*3.));
            if(region_count.w>0.)acquired.x+=f*history[i].front_speed.w;
            orientation+=f*vec4(axis,pz);
            deposit(ice,d,w,vol,thick,points[i].rest_air,points[i].speed_strain);
            if(region_count.y>0.){
                Mark m=marks[i];
                float dose=m.state.y>0.?-m.state.y:m.state.x;
                bool labels=region_count.z>0.;
                float weight=labels?w:w*abs(dose);
                if(weight>marked){
                    marked=weight;
                    damage=labels?vec2(island_tint(m.ids.y),1.):
                        vec2((dot(m.plane.xyz,p)-m.plane.w)*inv_h,dose);
                }
            }
        }else{
            float vol=raw.w*scale/law.x;
            if(region_count.w>0.)acquired.y+=.001*w*min(1.,sqrt(vol*3.))*history[i].axis_enthalpy.w;
            deposit(liquid,d,w,vol,0.,points[i].rest_air,points[i].speed_strain);
        }
    }
    vec2 liquid_plane,unused;
    vec2 i=surface(ice,true,unused);
    vec2 l=surface(liquid,false,liquid_plane);
    float inverse_weight=1./max(EPS,ice.weight);
    orientation*=inverse_weight;
    float consensus=smoothstep(.58,.95,length(orientation.xyz));
    // Signed distance to a locally oriented mid-surface does not fold at
    // zero like an unsigned SDF. Preserve it for sub-voxel ray intervals.
    float sheet=consensus*(1.-smoothstep(.18,.56,i.y))*smoothstep(.12,.69,ice.weight);
    float measured=.5*ice.skin*inverse_weight;
    i.y=mix(i.y,measured,sheet);
    i.x=mix(i.x,abs(orientation.w)-i.y,sheet);
    i.x=max(i.x,patch_d-.23);
    if(ice.weight>.04&&liquid.weight>.04&&max(i.x,l.x)<.55){
        // Do not erode the shared exterior twice when a donor splits.
        // Preserve the ice chord and let the contacting liquid meet it.
        Stencil both=liquid;
        both.diagonal+=ice.diagonal;both.mixed+=ice.mixed;
        both.weight+=ice.weight;both.moment+=ice.moment;both.volume+=ice.volume;
        both.nearest=min(ice.nearest,liquid.nearest);
        float skin=surface(both,false,unused).x;
        float touching=(1.-smoothstep(.07,.54,max(i.x,l.x)))*
            smoothstep(.05,.47,min(ice.weight,liquid.weight));
        l.x-=touching*clamp(min(i.x,l.x)-skin,0.,.28);
        // A coherent lamina bounds the liquid on the side where the
        // liquid samples actually lie. Both fields share that half-space.
        // A submerged, broken or edge-on patch cannot cut the whole pool.
        float offset=dot(orientation.xyz,liquid.moment/liquid.weight)-orientation.w;
        float close=1.-smoothstep(.58,1.12,abs(offset)-measured);
        float contact_slab=sheet*close*smoothstep(.06,.29,abs(offset));
        float stop=sign(offset)*orientation.w+measured;
        l.x=mix(l.x,max(l.x,stop),contact_slab);
        liquid_plane.y*=1.-max(touching,contact_slab);
    }
    float bed=(law.z-p.y)*inv_h;
    i.x=max(i.x,bed); l.x=max(l.x,bed);
    vec4 material=ice.rest/max(EPS,ice.weight);
    float strain=ice.velocity.w*inverse_weight;
    if(region_count.y>0.){
        damage.y*=smoothstep(.01,.21,marked);
        imageStore(curved,index,vec4(i,damage));
    }
    if(region_count.x>0.){
        // The finite contact discs can be thinner than one display cell.
        // At the foot of a deposit expose their actual outside, including
        // a curved substrate whose smoothed estimate lies a little deeper.
        float near_contact=1.-smoothstep(.12,1.13,contact);
        i.x=mix(i.x,min(i.x,max(patch_d,bed)),near_contact);
        // Keep the unmodified curved hit for the first entry. The complete
        // union is used for shadows, transmission and immersed contacts.
        imageStore(curved,index,vec4(i,damage));
        if(owner>=0&&contact<i.x){
            i=vec2(contact,max(.56,-contact));
            sheet=0.;
            material=pieces[owner].rest;
            material.xyz+=p-points[int(pieces[owner].high.w)].point_mg.xyz;
            strain=pieces[owner].orientation.w;
        }
    }
    imageStore(distances,index,vec4(i.x,l.x,i.y,l.y));
    imageStore(uptake,index,vec4(acquired.x*inverse_weight,acquired.y/max(EPS,liquid.weight),liquid_plane));
    imageStore(frozen,index,material);
    imageStore(mobile,index,liquid.rest/max(EPS,liquid.weight));
    imageStore(motion,index,liquid.velocity/max(EPS,liquid.weight));
    imageStore(interface_data,index,vec4(orientation.w,sheet,strain,
        1.-smoothstep(.0,.74,l.x)));
    imageStore(air_sites,index,lens);
}
