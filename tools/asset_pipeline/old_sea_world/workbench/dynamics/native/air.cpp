#include "solver.h"

namespace drape {
// Approximate the wake cast by actual moving geometry. Orthographic
// projection along the dominant relative flow is used only for attenuation.
// Local face traction still uses the full signed vector at each location.
// A blocker moving with the air cannot screen it. Equal translations of
// the frame, the air and all bodies leave the response unchanged.
void Solver::exposure(float h){
    airAge+=h;
    if(airAge<1.f/90)return;
    float alpha=1-expf(-airAge/.029f);
    airAge=0;
    V flow{},centre{};
    float mass=0;
    for(const auto &p:pts){
        flow+=(sub.air(p.prev)-p.v)*p.mass;
        centre+=p.prev*p.mass;
        mass+=p.mass;
    }
    centre=centre/mass;
    V z=flow.normal({0,0,1});
    V x=perp(z),y=z.cross(x);
    float coherence=flow.norm2()/(flow.norm2()+sq(.4f*mass));
    if(coherence<1.e-4f){
        for(auto &f:faces)f.exposure+=(1-f.exposure)*alpha;
        for(auto &r:rods)r.exposure+=(1-r.exposure)*alpha;
        return;
    }
    auto project=[&](V p){
        V r=p-centre;
        return V{r.dot(x),r.dot(y),r.dot(z)};
    };
    Box space{{},{}};
    airCoords.resize(pts.size());
    for(size_t i=0;i<pts.size();i++){
        airCoords[i]=project(pts[i].prev);
        space.add(airCoords[i]);
    }
    V span=space.hi-space.lo;
    float dx=max(.015f,max(span.x,span.y)/192.f);
    float scale=1/dx;
    int width=4+int(span.x*scale),height=4+int(span.y*scale);
    shadow.assign(width*height,{1.e20f,0,0,-1});
    auto cell=[&](V p){
        return V{(p.x-space.lo.x)*scale+1.f,(p.y-space.lo.y)*scale+1.f,p.z};
    };
    for(V &p:airCoords)p=cell(p);
    // Conservative upwind depth of each projected obstacle cross-section.
    for(const auto &o:pairs){
        V a=cell(project(o.a-o.deltaA)),b=cell(project(o.b-o.deltaB));
        float pad=max(o.ra,o.rb)*scale;
        V axis=b-a;
        float inv=1/max(eps,sq(axis.x)+sq(axis.y));
        float va=(sub.air(o.a)-o.deltaA/h).dot(z);
        float vb=(sub.air(o.b)-o.deltaB/h).dot(z);
        for(int j=max(0,int(min(a.y,b.y)-pad));j<=min(height-1,int(max(a.y,b.y)+pad));j++){
            for(int i=max(0,int(min(a.x,b.x)-pad));i<=min(width-1,int(max(a.x,b.x)+pad));i++){
                float t=unit(((i-a.x)*axis.x+(j-a.y)*axis.y)*inv);
                float rr=sq(o.ra+(o.rb-o.ra)*t)-sq(dx)*(sq(i-a.x-t*axis.x)+sq(j-a.y-t*axis.y));
                if(rr<=0)continue;
                float front=a.z+t*axis.z-sqrtf(rr);
                WakeCell &s=shadow[j*width+i];
                if(front<s.depth)s={front,va+(vb-va)*t,.95f,-2};
            }
        }
    }
    for(int i=0;i<int(faces.size());i++){
        auto &f=faces[i];
        V p=airCoords[f.a],q=airCoords[f.b],r=airCoords[f.c];
        V u=q-p,v=r-p;
        float area=u.x*v.y-u.y*v.x;
        if(fabsf(area)<1.e-6f)continue;
        float inv=1/area;
        V a=low(p,low(q,r)),b=high(p,high(q,r));
        V pos=(pts[f.a].prev+pts[f.b].prev+pts[f.c].prev)*(1.f/3);
        V vel=(pts[f.a].v+pts[f.b].v+pts[f.c].v)*(1.f/3);
        float speed=(sub.air(pos)-vel).dot(z);
        for(int j=int(a.y);j<=int(b.y);j++){
            for(int k=int(a.x);k<=int(b.x);k++){
                float s=((k-p.x)*v.y-(j-p.y)*v.x)*inv;
                float t=((j-p.y)*u.x-(k-p.x)*u.y)*inv;
                if(min(s,t)<0||s+t>1)continue;
                float front=p.z+u.z*s+v.z*t;
                WakeCell &hit=shadow[j*width+k];
                if(front<hit.depth)hit={front,speed,unit(f.drag*.82f),i};
            }
        }
    }
    auto light=[&](V p,V rel,int owner,float &value){
        float along=rel.dot(z);
        float shade=0;
        if(along>0){
            float angle=coherence*sq(along)/(rel.norm2()+.04f);
            int i=int(p.x),j=int(p.y);
            for(int row=j;row<=j+1;row++)for(int col=i;col<=i+1;col++){
                auto &s=shadow[row*width+col];
                if(s.owner==owner||s.depth>=p.z||s.velocity<=0)continue;
                float dist=p.z-s.depth;
                float weight=(1-fabsf(row-p.y))*(1-fabsf(col-p.x));
                float wake=unit(dist/(.65f*dx))/(1+sq(dist/.42f));
                shade+=weight*wake*angle*s.absorption*unit(s.velocity/along);
            }
        }
        value+=(1-unit(shade)-value)*alpha;
    };
    for(int i=0;i<int(faces.size());i++){
        Face &f=faces[i];
        auto &a=pts[f.a],&b=pts[f.b],&c=pts[f.c];
        V pos=(a.prev+b.prev+c.prev)*(1.f/3);
        V flow=sub.air(pos)-(a.v+b.v+c.v)*(1.f/3);
        light((airCoords[f.a]+airCoords[f.b]+airCoords[f.c])*(1.f/3),flow,i,f.exposure);
    }
    for(auto &r:rods){
        auto &a=pts[r.a],&b=pts[r.b];
        V flow=sub.air((a.prev+b.prev)*.5f)-(a.v+b.v)*.5f;
        light((airCoords[r.a]+airCoords[r.b])*.5f,flow,-1,r.exposure);
    }
}
}
