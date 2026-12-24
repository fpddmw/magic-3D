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
struct Region { vec4 low; vec4 high; vec4 rest; vec4 support; vec4 planes[28]; };
layout(set=0,binding=8,std430) readonly buffer Fronts { Region pieces[]; };
layout(rgba16f,set=0,binding=9) uniform restrict writeonly image3D curved;
// Exact support for a visible face. One row per physical region,
// independent of the resolution of the shared volume.
layout(rgba32f,set=0,binding=10) uniform restrict writeonly image2D boundary_data;
// One observation per material witness followed by its finite lips.
// Components, force and local displacement views are read-only.
struct Mark { vec4 plane; vec2 state; uvec2 ids; vec4 elastic; };
layout(set=0,binding=11,std430) readonly buffer Scars { vec4 records[]; };
Mark read_mark(int i){
    vec4 row=records[3*i+1];
    return Mark(records[3*i],row.xy,floatBitsToUint(row.zw),records[3*i+2]);
}
int lip_count(Mark m){
    uint base=m.ids.x>>8;
    uint length=m.ids.x&255u;
    return (base+2u*length<=uint(records.length()))?int(min(length,28u)):0;
}
struct Measure { vec4 front_speed; vec4 axis_enthalpy; };
layout(set=0,binding=12,std430) readonly buffer Survey { Measure history[]; };
layout(rgba16f,set=0,binding=13) uniform restrict writeonly image3D uptake;
layout(set=0,binding=14,std430) buffer WaterSections { vec4 sections[]; };
layout(push_constant, std430) uniform Parameters {
    vec4 origin_n;
    vec4 span_h;
    vec4 law; // densities, support height, pass (2 + liquid fit on reconstruction)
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
    float square_speed;
};
Stencil begin_stencil() {
    return Stencil(vec3(0),vec3(0),vec3(0),0.,0.,0.,R*R,vec4(0),vec4(0),0.);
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
    s.square_speed+=dot(speed.xyz,speed.xyz)*f;
}
// The largest cofactor is a stable least-squares normal when two
// independent tangents are supported. A line or single drop has no
// second tangent. Neither can close a gap in a neighbouring surface.
vec2 mobile_plane(vec3 diag,vec3 off,vec3 m,float weight,float fit){
    vec3 c0=vec3(diag.x,off.x,off.z);
    vec3 c1=vec3(off.x,diag.y,off.y);
    vec3 c2=vec3(off.z,off.y,diag.z);
    vec3 a=cross(c1,c2),b=cross(c2,c0),c=cross(c0,c1);
    vec3 n=a.x>b.y?(a.x>c.z?a:c):(b.y>c.z?b:c);
    float area=length(n);
    n/=max(.000001,area);
    if(fit>0.&&area>.001){
        // Refine the thin axis before folding the signed distance. Axes
        // tied in length should not jump when the lip turns past 45 deg.
        vec3 refined=mat3(a,b,c)*n;
        n=normalize(mix(n,refined/max(1.e-7,length(refined)),fit));
    }
    float variance=dot(n,mat3(c0,c1,c2)*n);
    float normal=dot(n,m);
    float lateral=length(m-n*normal);
    float valid=smoothstep(.035,.152,area)*(1.-smoothstep(.048,.175,variance));
    valid*=smoothstep(.39,1.48,weight)*(1.-smoothstep(.39,.89,lateral));
    if(fit>0.){
        // Require two occupied tangents. A single filament cannot span a
        // width. Correct only the lateral bias of a one-sided sampling.
        float trace=dot(diag,vec3(1.));
        float span=(a.x+b.y+c.z)/max(.00001,trace*trace);
        float two=smoothstep(.045,.145,span)*smoothstep(.02,.135,area);
        float face=1.-smoothstep(.039,.136,variance);
        float sides=1.-smoothstep(.47,1.02,lateral);
        float support=two*face*sides*smoothstep(.18,.88,weight);
        valid=mix(valid,max(valid,support),fit);
    }
    return vec2(normal,valid);
}
vec2 surface(Stencil s,bool solid,out vec2 plane,float fit) {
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
        plane=mobile_plane(diag,cross_terms,m,s.weight,fit);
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
// A section samples the same support as the narrow fit. Two probes along
// the current see a wider run of material, never a wider support radius.
struct Section {
    vec3 offset;
    vec3 velocity;
    float weight;
    float approach;
    float ice;
};
Section read_section(vec3 p,vec3 v,vec3 cell,ivec3 tiles,int tail){
    Section s=Section(vec3(0),vec3(0),0.,0.,0.);
    ivec3 at=ivec3(floor((p-origin_n.xyz)/(4.*cell)));
    if(any(lessThan(at,ivec3(0)))||any(greaterThanEqual(at,tiles)))return s;
    int b=block(at,tiles),n=int(bins[b]),spill=int(bins[b+1]);
    bool scan=n>LIMIT&&int(bins[tail])>EXTRA;
    if(scan)n=int(origin_n.w);
    for(int k=0;k<n;++k){
        int j=k;
        if(!scan){
            if(k<LIMIT)j=int(bins[b+2+k]);
            else{j=int(bins[spill]);spill=int(bins[spill+1]);}
        }
        if(j>=int(origin_n.w))continue;
        vec4 q=points[j].point_mg;
        if(region_count.y>0.)q.xyz+=records[3*j+2].xyz;
        vec3 d=(p-q.xyz)/span_h.w;
        float r=dot(d,d);
        if(r>=R*R)continue;
        float a=1.-r/(R*R);
        if(q.w<0.){s.ice=max(s.ice,a);continue;}
        if(points[j].rest_air.w<0.)continue;
        float m=q.w*1.e-6/(law.x*span_h.w*span_h.w*span_h.w);
        float w=a*a*a*min(1.,sqrt(3.*m));
        vec3 other=points[j].speed_strain.xyz;
        s.offset+=w*d;
        s.approach+=w*dot(other-v,d);
        s.velocity+=w*other;
        s.weight+=w;
    }
    float inv=1./max(EPS,s.weight);
    s.offset*=inv;
    s.velocity*=inv;
    s.approach*=inv;
    return s;
}

// One local change of section per witness. The old chart supplies the
// travelling accent; compression and transverse motion supply its size.
// Every offset is clipped again in the original reconstruction kernel.
vec4 water_section(int id,vec3 cell,ivec3 tiles,int tail){
    vec4 q=points[id].point_mg;
    if(q.w<=0.||points[id].rest_air.w<0.)return vec4(0.);
    vec3 v=points[id].speed_strain.xyz;
    float speed=length(v);
    vec3 p=q.xyz;
    if(region_count.y>0.)p+=records[3*id+2].xyz;
    float bed=smoothstep(1.,3.,(p.y-law.z)/span_h.w);
    float motion=smoothstep(.032,.48,speed);
    if(motion*bed<=0.)return vec4(0.);
    Section centre=read_section(p,v,cell,tiles,tail);
    float connected=smoothstep(2.13,4.21,centre.weight);
    float free=connected*bed*motion*(1.-smoothstep(.0,.34,centre.ice));
    if(free<=0.)return vec4(0.);
    vec3 axis=v/speed;
    vec3 lead=axis*(1.96*span_h.w);
    Section fore=read_section(p+lead,v,cell,tiles,tail);
    Section aft=read_section(p-lead,v,cell,tiles,tail);
    // A change across an empty span or a crossing current carries no curl.
    float both=smoothstep(.32,1.67,min(fore.weight,aft.weight));
    both*=1.-smoothstep(.0,.25,max(fore.ice,aft.ice));
    both*=1.-smoothstep(.45,1.45,max(length(fore.velocity-v),length(aft.velocity-v)));
    vec3 bend=both*(.5*(fore.velocity+aft.velocity)-v);
    bend-=axis*dot(bend,axis);
    float squeeze=dot(aft.velocity-fore.velocity,axis)*both+centre.approach*2.4;
    squeeze=clamp(squeeze*3.7,-1.,1.);
    vec3 side=centre.offset-axis*dot(axis,centre.offset);
    float edge=smoothstep(.09,.45,length(side));
    vec3 outer=side/max(.12,length(side));
    Section inner=read_section(p-outer*(1.75*span_h.w),v,cell,tiles,tail);
    float joined=smoothstep(.27,1.62,inner.weight)*(1.-smoothstep(.0,.28,inner.ice));
    vec3 draw=v-inner.velocity;
    float pull=clamp(dot(draw,outer)*3.8,-1.,1.)*joined;
    vec3 turn=cross(axis,outer);
    float twist=clamp(dot(draw,turn)*3.1,-1.,1.)*joined;
    vec3 chart=points[id].rest_air.xyz;
    float step0=dot(chart,vec3(7.3,10.2,-7.5));
    float step1=dot(chart,vec3(3.8,-9.6,15.3));
    float swell=sin(step0+1.35*sin(step1));
    float roll=sin(step1*1.31+.93*swell+step0*.44);
    float push=clamp(length(bend)*3.2+abs(squeeze)*.49+abs(twist)*.51,0.,1.);
    // A swollen shoulder leads the thinner waist. Relative transverse
    // travel rolls the exposed lip, with no prescribed handedness.
    float shoulder=.65*swell+.36*roll;
    float lip=edge*(.58+.42*push);
    vec3 offset=outer*(lip*(.21+shoulder)+.31*squeeze*edge+.39*pull);
    offset-=bend*min(2.6,.38/max(.001,length(bend)));
    offset+=turn*lip*(.56*twist+.22*roll);
    float width=.19*squeeze+.26*swell+.15*roll+.19*edge-.25*pull;
    // Preserve the silhouette of any small separated clump. Require
    // a connected run along the current or a deep rooted shoulder.
    float root=max(both,smoothstep(1.6,4.1,inner.weight)*joined*edge);
    return free*root*vec4(offset*min(1.,.88/max(.01,length(offset))),width);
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
    if(law.w>3.5){
        if(id<count)sections[id]=water_section(id,cell,tiles,tail);
        return;
    }
    if(law.w<1.5) {
        if(id>=count+int(region_count.x))return;
        bool plane=id>=count;
        vec3 p=vec3(0.),a,c;
        if(plane){
            int index=id-count;
            vec4 sizes=pieces[index].support;
            imageStore(boundary_data,ivec2(1,index),sizes);
            if(region_count.w>0.){
                Measure r=history[int(pieces[index].high.w)];
                imageStore(boundary_data,ivec2(32,index),r.front_speed);
                imageStore(boundary_data,ivec2(33,index),r.axis_enthalpy);
            }
            if(region_count.y>0.){
                Mark m=read_mark(int(pieces[index].high.w));
                int lips=lip_count(m);
                imageStore(boundary_data,ivec2(30,index),m.plane);
                imageStore(boundary_data,ivec2(31,index),vec4(m.state,island_tint(m.ids.y),float(lips)));
                imageStore(boundary_data,ivec2(34,index),m.elastic);
                for(int j=0;j<lips*2;j++)
                    imageStore(boundary_data,ivec2(35+j,index),records[int(m.ids.x>>8)+j]);
            }
            int kept=0;
            for(int k=0;k<int(sizes.z);k++){
                if(sizes.y<0.&&k>=int(-sizes.y-1.)&&k<int(pieces[index].low.w))continue;
                imageStore(boundary_data,ivec2(kept+2,index),pieces[index].planes[k]);
                kept++;
            }
            imageStore(boundary_data,ivec2(0,index),vec4(pieces[index].low.xyz,float(kept)));
            a=pieces[id-count].low.xyz-origin_n.xyz-1.6*cell;
            c=pieces[id-count].high.xyz-origin_n.xyz+1.6*cell;
        }else{
            if(points[id].point_mg.w<0. && points[id].normal_area.w<0.)return;
            p=points[id].point_mg.xyz-origin_n.xyz;
            if(region_count.y>0.)p+=records[3*id+2].xyz;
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
        if(region_count.x+region_count.y>0.||region_count.w>1.)imageStore(curved,index,vec4(jump,0,0,0));
        return;
    }
    vec3 p=origin_n.xyz+(vec3(index)+.5)*cell;
    Stencil ice=begin_stencil();
    Stencil liquid=begin_stencil();
    vec4 orientation=vec4(0.);
    float patch_d=R;
    float rim_d=R;
    float other_d=R;
    uint nearest_body=0u;
    vec2 acquired=vec2(0.);
    vec2 damage=vec2(0.);
    float marked=0.;
    vec2 section_value=vec2(0.);
    float enthalpy=0.;
    vec4 lens=vec4(0.);
    float closest=.81;
    vec4 shoulder=vec4(0.);
    float run=0.;
    float inv_h=1./h;
    // One-sided height of a supported layer. Integrate each local volume
    // over its horizontal footprint, before clipping at the actual bed.
    float above=(p.y-law.z)*inv_h;
    vec2 layer=vec2(0.);
    float raised=0.;
    float overhead=0.;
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
        if(scan&&points[i].point_mg.w<0.&&points[i].normal_area.w<0.)continue;
        vec4 raw=points[i].point_mg;
        if(region_count.y>0.)raw.xyz+=records[3*i+2].xyz;
        vec3 d=(p-raw.xyz)*inv_h;
        float ww=1.-dot(d,d)/(R*R);
        if(ww<=0.)continue;
        float w=ww*ww*ww;
        float air=points[i].rest_air.w;
        if(raw.w>0. && air<0.)continue; // separated, still in the same lot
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
            float radius=sqrt(points[i].normal_area.w/3.14159265)*inv_h;
            float side=length(d-axis*pz)-radius;
            float support=max(side,abs(pz)-.5*thick);
            float lip=-R;
            uint body=0u;
            float f=w*min(1.,sqrt(vol*3.));
            if(region_count.w>0.){
                acquired.x+=f*history[i].front_speed.w;
                enthalpy+=f*history[i].axis_enthalpy.w;
            }
            orientation+=f*vec4(axis,pz);
            deposit(ice,d,w,vol,thick,points[i].rest_air,points[i].speed_strain);
            if(region_count.y>0.){
                Mark m=read_mark(i);
                body=m.ids.y;
                section_value+=f*vec2(m.elastic.w,length(m.elastic.xyz)*1000.);
                float dose=m.state.y>0.?-m.state.y:m.state.x;
                float signed_gap=dot(m.plane.xyz,p-m.elastic.xyz)-m.plane.w;
                if(m.state.y>0.){
                    for(int j=0;j<lip_count(m);j++){
                        int offset=int(m.ids.x>>8)+2*j;
                        vec4 plane=records[offset];
                        float dist=(dot(plane.xyz,p-m.elastic.xyz)-plane.w)*inv_h;
                        if(dist>lip){
                            lip=dist;
                            dose=records[offset+1].w>0.?-1.:m.state.x;
                        }
                    }
                    signed_gap=lip*h;
                }
                bool labels=region_count.z==5.;
                float weight=labels?R-max(support,lip):w*abs(dose);
                if(weight>marked){
                    marked=weight;
                    damage=labels?vec2(island_tint(m.ids.y),1.):
                        vec2(signed_gap*inv_h,dose);
                }
            }
            // Filter the free exterior only. Clip each witness by its
            // own fracture faces before forming the union. A live
            // ligament or a new deposit can still occupy the opening.
            rim_d=min(rim_d,max(support-.15,lip));
            support=max(support,lip);
            if(body!=nearest_body)other_d=min(other_d,max(patch_d,support));
            if(support<patch_d){nearest_body=body;patch_d=support;}
        }else{
            float vol=raw.w*scale/law.x;
            if(above<2.1&&law.w>2.){
                float base=(raw.y-law.z)*inv_h;
                float seated=1.-smoothstep(.04,.41,base-.46*pow(vol,1./3.));
                float col=max(.0,1.-dot(d.xz,d.xz)/(R*R));
                float k=col*col*col;
                // Resolve a second resting stratum into the same column
                // only where another footprint actually reaches the bed.
                float quiet=1.-smoothstep(.065,.33,abs(points[i].speed_strain.y));
                float stack=max(seated,quiet*(1.-smoothstep(1.17,1.68,base)));
                layer+=vec2(vol*stack,seated)*k;
                raised+=w*(1.-stack);
                overhead+=sqrt(k)*vol*smoothstep(.81,1.12,base);
            }
            if(region_count.w>0.)acquired.y+=.001*w*min(1.,sqrt(vol*3.))*history[i].axis_enthalpy.w;
            // A subcell elevation belongs to the exposed liquid side.
            // Never move the bulk centre, lower bed or the frozen side.
            float side=dot(d,points[i].normal_area.xyz);
            float bed_side=1.-smoothstep(.62,1.04,(raw.y-law.z)*inv_h);
            float wave=points[i].normal_area.w*inv_h*
                    smoothstep(-.07,.30,mix(side,d.y,bed_side));
            if(law.w>2.){
                vec4 brush=sections[i];
                float area=ww*ww*min(1.,sqrt(vol*3.));
                shoulder+=area*brush;
                run+=area*smoothstep(.001,.032,dot(brush,brush));
            }
            deposit(liquid,d,w,vol,wave,points[i].rest_air,points[i].speed_strain);
        }
    }
    vec2 liquid_plane,unused;
    vec2 i=surface(ice,true,unused,0.);
    float fit=(law.w-2.)*(1.-smoothstep(.0,.06,ice.weight))*smoothstep(.7,2.4,(p.y-law.z)*inv_h);
    vec2 l=surface(liquid,false,liquid_plane,fit);
    float inverse_mobile=1./max(EPS,liquid.weight);
    if(fit>0.&&liquid.weight>EPS){
        // Average changes of cross-section over the unmodified surface.
        // Keeping the original sample centres prevents disconnected tips
        // from turning into a chain of little displaced balls.
        vec3 m=liquid.moment*inverse_mobile;
        vec4 turn=shoulder*fit/(.69+1.52*liquid.weight);
        float open=smoothstep(.0,.41,length(m));
        float rim=dot(turn.xyz,m/max(.16,length(m)))*open;
        float depth=clamp(turn.w+.5*rim,-.33,.56)*min(1.,l.y*1.7);
        float glide=.53*rim;
        float near_site=sqrt(liquid.nearest);
        float supported=1.-smoothstep(1.04,1.54,near_site);
        depth*=supported;
        glide*=supported;
        // A pressed run can support a plump shoulder even while the
        // nearest samples lie on opposite sides of the material stroke.
        // Do not paint a wall at a detached site or over a true opening.
        float alive=fit*smoothstep(.14,1.15,run);
        float crest=smoothstep(.08,.58,turn.w+.58*rim+.17);
        float floor_d=max((.94-.38*crest-liquid.volume)*.61,near_site-1.13);
        float gain=alive*smoothstep(.21,.92,liquid.weight)*(1.-liquid_plane.y*.88);
        float shoulder_depth=clamp(l.x-floor_d,0.,.31)*gain;
        depth+=shoulder_depth;
        l.y+=depth;
        l.x-=depth+glide;
        liquid_plane.x-=sign(liquid_plane.x)*glide;
    }
    vec4 drift=liquid.velocity*inverse_mobile;
    // Variation within this neighbourhood, invariant to uniform travel.
    // The existing subcell height supplies the exposed side and sign.
    float variance=max(0.,liquid.square_speed*inverse_mobile-dot(drift.xyz,drift.xyz));
    float shear=smoothstep(.009,.21,variance)*smoothstep(.04,.30,liquid.weight);
    float ripple=liquid.skin*inverse_mobile;
    if(layer.x>EPS&&ice.weight<.08){
        // A freely moving second layer, an isolated bead and a frozen
        // face must keep their own full 3-D support.
        float head=layer.x/AREA;
        float use_bed=smoothstep(.06,.58,layer.y)*(1.-smoothstep(.0,.31,raised))*
            (1.-smoothstep(.0,.08,ice.weight))*(1.-smoothstep(1.31,2.1,above))*
            (1.-smoothstep(.065,.48,abs(drift.y)));
        use_bed*=1.-smoothstep(1.35,1.92,head);
        // The flank of a deep or rapidly spreading bank also tends
        // toward zero depth. Leave that boundary to the volume.
        use_bed*=1.-smoothstep(.015,.17,overhead/max(EPS,layer.x+overhead));
        use_bed*=1.-smoothstep(.12,.44,length(drift.xz));
        float half_h=.5*head;
        float middle=above-half_h;
        l=mix(l,vec2(abs(middle)-half_h,half_h),use_bed);
        liquid_plane=mix(liquid_plane,vec2(middle,1.),use_bed);
    }
    float relief=clamp(ripple+clamp(ripple*shear,-.12,.12),-.7*l.y,.7*l.y);
    relief*=1.-smoothstep(.0,.1,ice.weight);
    l.x-=relief;
    // The thin-surface reconstruction takes its signed chord from uptake.
    // Move the exposed half only, retaining the same lower boundary.
    liquid_plane.x-=sign(liquid_plane.x)*.5*relief;
    l.y+=.5*relief;
    drift.w=max(drift.w,shear);
    float inverse_weight=1./max(EPS,ice.weight);
    orientation*=inverse_weight;
    float consensus=smoothstep(.58,.95,length(orientation.xyz));
    // Signed distance to a locally oriented mid-surface does not fold at
    // zero like an unsigned SDF. Preserve it for sub-voxel ray intervals.
    float sheet=consensus*(1.-smoothstep(.18,.56,i.y))*smoothstep(.12,.69,ice.weight);
    float measured=.5*ice.skin*inverse_weight;
    i.y=mix(i.y,measured,sheet);
    i.x=mix(i.x,abs(orientation.w)-i.y,sheet);
    // Two independent pieces do not acquire a common skin through the
    // reconstruction kernel. Keep the full filter away from that gap.
    float band=.15*smoothstep(.15,.56,other_d);
    i.x=max(i.x,max(rim_d,patch_d-band));
    if(ice.weight>.04&&liquid.weight>.04&&max(i.x,l.x)<.55){
        // Do not erode the shared exterior twice when a donor splits.
        // Preserve the ice chord and let the contacting liquid meet it.
        Stencil both=liquid;
        both.diagonal+=ice.diagonal;both.mixed+=ice.mixed;
        both.weight+=ice.weight;both.moment+=ice.moment;both.volume+=ice.volume;
        both.nearest=min(ice.nearest,liquid.nearest);
        float skin=surface(both,false,unused,0.).x;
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
        if(region_count.z==7.||region_count.z==8.)damage=section_value*inverse_weight;
    }
    // The conductor uses the otherwise dormant damage channels. Filter
    // numerator and weight together, including near an empty texel.
    bool thermal=region_count.z==9.||(region_count.z==0.&&region_count.w>1.);
    if(thermal)damage=vec2(enthalpy*.001,ice.weight);
    if((region_count.y>0.||thermal)&&region_count.x==0.){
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
            strain=pieces[owner].support.w;
        }
    }
    imageStore(distances,index,vec4(i.x,l.x,i.y,l.y));
    imageStore(uptake,index,vec4(acquired.x*inverse_weight,acquired.y/max(EPS,liquid.weight),liquid_plane));
    imageStore(frozen,index,material);
    imageStore(mobile,index,liquid.rest/max(EPS,liquid.weight));
    imageStore(motion,index,drift);
    imageStore(interface_data,index,vec4(orientation.w,sheet,strain,
        1.-smoothstep(.0,.74,l.x)));
    imageStore(air_sites,index,lens);
}
