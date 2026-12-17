// Local two-phase tracer. The volume is stored in sampling units, but
// only actual metres travelled inside each medium enter the optical law.
struct PhasePath {
    vec2 metres;
    vec2 first;
    vec2 leave;
    vec2 last;
    vec2 lens;
    vec4 back_face;
    float edge;
};

// Fraction of a segment inside the negative half-space of a
// linearly reconstructed signed distance.
vec2 clipped_segment(float x,float y){
    float t=clamp(x/((x-y)+1.e-9),0.,1.);
    if(x>0.)return y>0.?vec2(1.,0.):vec2(t,1.);
    return y>0.?vec2(0.,t):vec2(0.,1.);
}

void add_interval(vec2 clip,float start,float width,
        inout float travel,inout float first,inout float leave,inout float last){
    if(clip.y<=clip.x)return;
    vec2 t=start+clip*width;
    if(leave<0.)first=t.x;
    if(leave<0.||t.x<=leave+1.e-6)leave=t.y;
    last=t.y;
    travel+=t.y-t.x;
}

// A coherent sheet supplies the signed centre distance and actual half
// depth. Intersect both planes locally. The front and back may both lie
// between two field samples without a sign change in the unsigned shell.
vec2 layer_segment(vec4 a,vec4 b,vec2 face_a,vec2 face_b){
    vec2 volume=clipped_segment(a.x,b.x);
    if(min(face_a.y,face_b.y)<.38||a.z*b.z<1.e-9)return volume;
    vec2 one=clipped_segment(face_a.x-a.z,face_b.x-b.z);
    vec2 two=clipped_segment(-face_a.x-a.z,-face_b.x-b.z);
    return vec2(max(one.x,two.x),min(one.y,two.y));
}

// The surface hit is rasterized. For this convex domain find the exact
// refracted exit, even when the whole tip fits between two field samples.
// Continue in the union from that point so neighbours and gaps still count.
PhasePath trace_material(vec3 p,vec3 normal,vec3 ray,float pixel){
    PhasePath path=PhasePath(vec2(0.),vec2(-1.),vec2(-1.),vec2(-1.),vec2(0.),vec4(0.),0.);
    float start=0.;
    if(planar){
        int row=int(formation.w+.5);
        int count=int(texelFetch(planes,ivec2(0,row),0).w);
        float distance_m=1.e6;
        float margin=1.e6;
        for(int i=0;i<count;++i){
            vec4 face=texelFetch(planes,ivec2(i+2,row),0);
            float gap=max(0.,face.w-dot(face.xyz,p));
            float towards=dot(face.xyz,ray);
            if(towards>.00001 && gap<distance_m*towards){
                distance_m=gap/towards;
                path.back_face=vec4(face.xyz,distance_m);
            }
            float cosine=dot(normal,face.xyz);
            if(abs(cosine)<.99997)
                margin=min(margin,gap*inversesqrt(max(1.e-6,1.-cosine*cosine)));
        }
        float fillet=clamp(.03*pitch,.00032,.0016);
        path.edge=(1.-smoothstep(0.,fillet+.56*pixel,margin))*min(1.,fillet/max(.0001,pixel));
        start=path.back_face.w;
        if(start>0.)add_interval(vec2(0.,1.),0.,start,path.metres.x,path.first.x,path.leave.x,path.last.x);
    }
    vec3 uv=(p+ray*start-lower)/extent;
    vec3 direction=ray/extent;
    vec4 a=textureLod(occupancy,uv,0.);
    vec2 edge=has_solid?textureLod(front_data,uv,0.).rg:vec2(0.);
    vec2 film=has_liquid?textureLod(uptake,uv,0.).zw:vec2(0.);
    // Bound the full walk by the slab exit, including empty intervals.
    vec3 limit=(step(vec3(0.),direction)-uv)/
        (sign(direction+vec3(1.e-8))*max(abs(direction),vec3(1.e-7)));
    float far_m=start+min(limit.x,min(limit.y,limit.z));
    for(int i=0;i<144;i++){
        if(start>=far_m)break;
        float d=min(a.x,a.y);
        float stride=d>.54?min(8.,d*.82):mix(.39,.89,smoothstep(.06,.65,-d));
        float width=min(pitch*stride,far_m-start);
        uv+=direction*width;
        vec4 b=textureLod(occupancy,uv,0.);
        vec2 next_edge=vec2(0.);
        vec2 next_film=vec2(0.);
        if(min(a.x,b.x)<.72&&has_solid)next_edge=textureLod(front_data,uv,0.).rg;
        if(min(a.y,b.y)<.91&&has_liquid&&min(a.w,b.w)<.63)next_film=textureLod(uptake,uv,0.).zw;
        if(min(min(a.x,b.x),min(a.y,b.y))>.32&&min(film.y,next_film.y)<.38){
            start+=width;a=b;edge=next_edge;film=next_film;continue;
        }
        vec2 frozen=(!has_solid||inspect==2)?vec2(1.,0.):layer_segment(a,b,edge,next_edge);
        vec2 liquid=(!has_liquid||inspect==1)?vec2(1.,0.):layer_segment(a.yxwz,b.yxwz,film,next_film);
        if(min(b.x,b.y)<.25&&start<.21){
            // The coarse texture supplies the nearest physical site. Its
            // projected diameter is set by entrainment, not voxel width.
            vec4 site=textureLod(air_sites,uv,0.);
            vec2 span=site.w<0.?frozen:liquid;
            vec3 relative=site.xyz+(lower-p);
            float t=dot(relative,ray);
            float fraction=(t-start)/width;
            if(abs(site.w)>.00001&&fraction>=span.x-.15&&fraction<=span.y+.15){
                float radius=abs(site.w);
                vec3 offset=(ray*t-relative)/radius;
                float radial=length(offset);
                float aa=clamp(.6*pixel/radius,.04,1.);
                float dome=1.-smoothstep(1.-aa,1.+aa,radial);
                float arc=smoothstep(.41,.9,radial)*smoothstep(.0,.74,dot(offset,light_direction));
                float core=1.-smoothstep(.08,.29+.45*aa,length(offset-light_direction*.4));
                float weight=dome*exp(-t*5.)*min(1.,radius/max(pixel,.00001));
                path.lens=max(path.lens,weight*vec2(.79,.18+arc*2.8+core*3.6));
            }
        }
        add_interval(frozen,start,width,path.metres.x,path.first.x,path.leave.x,path.last.x);
        // Where the two reconstructions touch, a fraction can be claimed
        // by the rigid side or the mobile side, never both.
        if(frozen.y>frozen.x&&liquid.y>liquid.x){
            add_interval(vec2(liquid.x,min(liquid.y,frozen.x)),start,width,
                path.metres.y,path.first.y,path.leave.y,path.last.y);
            liquid.x=max(liquid.x,frozen.y);
        }
        add_interval(liquid,start,width,path.metres.y,path.first.y,path.leave.y,path.last.y);
        start+=width;
        a=b;edge=next_edge;film=next_film;
    }
    return path;
}

float incident_ice(vec3 p,vec3 ray){
    float distance_m=0.;
    float step_m=pitch*.65;
    for(int k=0;k<11;k++){
        vec3 q=(p+ray*step_m-lower)/extent;
        if(any(lessThan(q,vec3(0.)))||any(greaterThan(q,vec3(1.))))break;
        vec4 d=textureLod(occupancy,q,0.);
        float width=pitch*max(.68+.18*float(k),.72*d.x);
        distance_m+=width*clamp(.5-d.x,0.,1.)*min(1.,d.z*2.);
        step_m+=width;
    }
    return distance_m;
}
