#[compute]
#version 450
// One group reconstructs the interior of one host cell. The neighbourhood
// and its open faces are shared; only occupied spans need the inner loop.
layout(local_size_x=4,local_size_y=4,local_size_z=4) in;
layout(set=0,binding=0,std430) readonly buffer Field {vec4 values[];};
layout(set=0,binding=1) uniform sampler3D old;
layout(set=0,binding=2,rgba16f) uniform writeonly image3D current;
layout(set=0,binding=3) uniform sampler3D traceA;
layout(set=0,binding=4,rgba16f) uniform writeonly image3D nextA;
layout(set=0,binding=5) uniform sampler3D traceB;
layout(set=0,binding=6,rgba16f) uniform writeonly image3D nextB;
layout(set=0,binding=7,std430) readonly buffer Sources {uvec4 words[];};
layout(set=0,binding=8,r16f) uniform writeonly image3D source_field;
layout(push_constant,std430) uniform Options {vec4 cells_h;vec4 tick;vec4 trace;vec4 method;};
shared uint lit;
shared vec4 air[27];
shared vec4 species[27];
shared ivec3 rows[27];
shared uvec2 cover[27];

bool inside(vec3 uv){
    return all(greaterThan(uv,vec3(0.)))&&all(lessThan(uv,vec3(1.)));
}
ivec3 offset(int id){
    return ivec3(id%3,(id/3)%3,id/9)-1;
}
#include "luminous_path.glslinc"

bool connected(vec3 p,vec3 previous){
    return inside(previous)&&clear_path(p*cells_h.xyz,previous*cells_h.xyz,ivec3(cells_h.xyz));
}
// The support of a kernel is clipped by the emitting cell's visible
// edge, even if the two lattice centres are on the wrong side of a wall.
bool hidden(uvec2 mask,vec3 local){
    ivec3 k=ivec3(clamp((local+.5)*4.,vec3(0.),vec3(3.)));
    int bit=k.x+4*k.y+16*k.z;
    return (mask[bit>>5]&(1u<<uint(bit&31)))!=0u;
}
void load_site(int id,ivec3 centre,ivec3 n){
    ivec3 p=centre+offset(id);
    air[id]=vec4(0.);
    species[id]=vec4(0.);
    cover[id]=uvec2(0);
    if(any(lessThan(p,ivec3(0)))||any(greaterThanEqual(p,n)))return;
    int i=p.x+n.x*(p.y+n.y*p.z);
    vec4 env=values[4*i];
    vec4 info=values[4*i+1];
    air[id]=env;
    species[id]=info;
    if(env.w<0.||info.x<=0.)return;
    if(method.z>0.&&info.w!=0.){
        int after=1+(n.x*n.y*n.z)/4+2*int(tick.y);
        uvec4 pair=words[after+(i>>1)];
        cover[id]=(i&1)==0?pair.xy:pair.zw;
    }
    int start=0,end=1;
    if(method.x>0.){
        uint limit=uint(tick.y);
        start=int(min(limit,words[i>>2][i&3]));
        end=int(min(limit,words[(i+1)>>2][(i+1)&3]));
    }
    rows[id]=ivec3(4*i,start,end);
    atomicOr(lit,1u<<uint(id));
}
// The charts contain displacement, not world coordinates. The hidden
// chart is reset before the handoff. No history crosses a closed face.
void follow(ivec3 index,vec3 dx,vec3 extent,bool valid){
    if(any(notEqual(index&ivec3(1),ivec3(0))))return;
    ivec3 i=index>>1;
    vec3 here=(vec3(i)+.5)/vec3(imageSize(nextA));
    vec3 uv=here-dx/extent;
    vec4 a=vec4(0.),b=vec4(0.);
    if(valid){
        vec4 move=vec4(dx,length(dx));
        a=move*trace.x;b=move*trace.y;
        if(connected(here,uv)){
            uv=tap_inside(uv,cells_h.xyz,textureSize(traceA,0));
            if(trace.z>0.)a+=textureLod(traceA,uv,0.);
            if(trace.w>0.)b+=textureLod(traceB,uv,0.);
        }
    }
    imageStore(nextA,i,a);
    imageStore(nextB,i,b);
}
void main(){
    ivec3 centre=ivec3(gl_WorkGroupID);
    ivec3 n=ivec3(cells_h.xyz);
    int id=int(gl_LocalInvocationIndex);
    if(id==0)lit=0u;
    barrier();
    if(id<27)load_site(id,centre,n);
    barrier();
    int scale=int(method.y);
    ivec3 local=ivec3(gl_LocalInvocationID);
    if(any(greaterThanEqual(local,ivec3(scale))))return;
    ivec3 index=centre*scale+local;
    vec3 uv=(vec3(index)+.5)/vec3(imageSize(current));
    vec3 extent=cells_h.xyz*cells_h.w;
    vec3 q=(vec3(local)+.5)/method.y-.5;
    int closed=int(species[13].w);
    if(air[13].w<0.){
        follow(index,vec3(0.),extent,false);
        imageStore(current,index,vec4(0.));
        imageStore(source_field,index,vec4(0.));
        return;
    }
    vec4 gas=vec4(0.);
    vec2 haze=vec2(0.);
    ivec3 sign_q=ivec3(sign(q));
    for(int b=0;b<8;b++){
        ivec3 corner=ivec3(b&1,(b>>1)&1,b>>2);
        ivec3 side=corner*sign_q;
        int s=13+side.x+3*side.y+9*side.z;
        vec3 w=mix(1.-abs(q),abs(q),vec3(corner));
        if(air[s].w<0.||(closed&face(side))!=0||(int(species[s].w)&face(-side))!=0)s=13;
        float f=w.x*w.y*w.z;
        gas+=air[s]*f;
        haze+=species[s].yz*f;
    }
    float release=0.,moving=0.,raw_power=0.;
    vec3 drift=vec3(0.);
    uint sites=lit;
    int head=1+(n.x*n.y*n.z)/4;
    while(sites!=0u){
        int s=findLSB(sites);
        sites&=sites-1u;
        ivec3 side=offset(s);
        vec3 dist=q-vec3(side);
        if(s!=13&&any(notEqual(cover[s],uvec2(0)))){
            if(hidden(cover[s],dist))continue;
        }else{
            if((closed&face(side))!=0||(int(species[s].w)&face(-side))!=0)continue;
            if(dot(vec3(side),vec3(side))>1.&&
               !clear_path(vec3(centre)+.5+q,vec3(centre+side)+.5,n))continue;
        }
        // A cut cell can be much larger than the visible gap. Limit
        // transverse spread there in metres. Preserve the surface weight,
        // leaving the advected velocity direction and free plume intact.
        float sharp=any(notEqual(cover[s],uvec2(0)))?clamp(cells_h.w/.117,1.,2.4):1.;
        ivec3 row=rows[s];
        for(int j=row.y;j<row.z;j++){
            vec4 p,v;
            if(method.x>0.){
                p=uintBitsToFloat(words[head+2*j]);
                v=uintBitsToFloat(words[head+2*j+1]);
            }else{
                p=vec4(values[row.x+2].xyz,species[s].x);
                v=vec4(values[row.x+3].xyz,values[row.x+2].w);
            }
            // Inspection is a direct histogram before ANY smoothing
            // or directional spreading. One point enters exactly one bin.
            if(s==13){
                ivec3 bin=ivec3(clamp((p.xyz+.5)*method.y,vec3(0.),vec3(method.y-1.)));
                if(all(equal(bin,local)))raw_power+=p.w;
            }
            vec3 d=dist-p.xyz;
            // Each contributor has its own direction. The swept support
            // grows with distance travelled and does not bridge opposing
            // streams at the velocity centroid. Conserve the kernel weight.
            float v2=dot(v.xyz,v.xyz);
            float k=(method.x==1.)?0.:.58*v.w/(v2+1.47);
            float r2=dot(d,d)-k*dot(d,v.xyz)*dot(d,v.xyz);
            float w=.60*p.w*sqrt(1.-k*v2)*sharp*sharp*exp2(-3.25*r2*sharp*sharp);
            float reach=max(max(abs(dist.x),abs(dist.y)),abs(dist.z));
            w*=1.-smoothstep(1.15,1.50,reach);
            release+=w;
            moving+=w*v.w;
            drift+=w*v.w*v.xyz;
        }
    }
    // Filter only the optical reconstruction. The independent raw
    // histogram above must show every actual release, even in a cut cell.
    if(hidden(cover[13],q)){
        release=0.;
        moving=0.;
        drift=vec3(0.);
    }
    vec3 direction=mix(gas.xyz,drift/max(moving,.0001),smoothstep(250.,13500.,moving));
    float dt=tick.x;
    vec3 dx=direction*dt;
    bool history=tick.z>0.;
    follow(index,dx,extent,history);
    float smog=0.,mist=0.;
    // Displacement and the temperature lens still cover the whole
    // atmosphere. Only transport haze when this host has produced any.
    if(method.w>0.){
        vec3 prev=uv-gas.xyz*dt/extent;
        vec4 wake=vec4(0.);
        if(history&&connected(uv,prev)){
            wake=textureLod(old,tap_inside(prev,cells_h.xyz,textureSize(old,0)),0.);
        }
        smog=mix(wake.g*exp(-dt*.82),1.-exp(-haze.x*.00081),min(1.,dt*6.));
        mist=mix(wake.a*exp(-dt*.92),(1.-exp(-haze.y*.000095))*
                    (1.-smoothstep(31.,145.,gas.w)),min(1.,dt*7.));
    }
    imageStore(source_field,index,vec4(min(raw_power*1.e-6*method.y*method.y*method.y,65000.)));
    float power=(moving+.30*max(0.,release-moving))*1.e-6;
    float fresh=1.-exp(-pow(power,.667)*1.93);
    vec3 foot=uv-dx/extent;
    float prior=fresh;
    if(history&&fresh>0.&&connected(uv,foot)){
        prior=textureLod(old,tap_inside(foot,cells_h.xyz,textureSize(old,0)),0.).x;
    }
    // With zero release both bounds collapse to zero immediately.
    float light=mix(fresh,clamp(prior,.40*fresh,1.58*fresh),exp(-dt*20.));
    vec3 edge=min(uv,1.-uv)*cells_h.xyz;
    if(tick.w>0.)edge.y=(1.-uv.y)*cells_h.y;
    float blend=smoothstep(.0,2.,min(edge.x,min(edge.y,edge.z)));
    imageStore(current,index,vec4(light,smog,clamp(gas.w/1270.,0.,2.),mist)*blend);
}
