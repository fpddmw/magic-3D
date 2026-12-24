#pragma once
#include "flame_flow.hpp"

namespace matter {
// Short-lived mobile fire in the existing air step. A portion is a point
// of integration, not a body, a visual particle, or a new source. Its
// remaining yield is spent once, wherever it actually ends up.
struct LiveFlame {
    struct Portion {Vec p,v;float left;uint32_t claims=0;};
    struct Load: Air::Wind {
        uint32_t mask=0;
        bool acquire=false;
    };
    vector<Portion> cloud;
    vector<Load> loads;
    double stored=0,spent=0,escaped=0;
    vector<float> amount;
    struct LocalMotion {Vec sum;float weight=0;};
    vector<LocalMotion> drift;
    struct Member {int index;float coverage;};
    vector<Member> members;
    vector<int> head,link;
    FlameFlow stream;
    FlameFolds folds;
    void begin(Reader& r,const Air::Barriers& walls,float dt,const LiveFlame* old){
        const auto& a=walls.a;
        stored=spent=escaped=0;
        cloud.clear();
        if(old)cloud=old->cloud;
        stream.reset(a,cloud.size()+64);
        folds.reset(a,cloud.size()+64);
        // A lease survives a closed input. Reusing a slot starts with a
        // fresh selection even if a previous cast has a descendant here.
        uint32_t occupied=r.integer(65535);
        occupied|=uint32_t(r.integer(65535))<<16;
        loads.clear();loads.resize(r.integer(drive_limit));
        for(auto& w:loads){
            int code=r.integer(64);
            if(code){
                w.mask=uint32_t(1)<<((code-1)%32);
                check(occupied&w.mask);
                w.acquire=code>32;
                if(w.acquire)occupied&=~w.mask;
            }
            w.read(r,dt);
        }
        for(auto& c:cloud)c.claims&=occupied;
        // Sample yesterday's stock before *any* of today's deliveries.
        // Thus simultaneous controls see the same state. A fixed capture
        // on empty space cannot turn into a continuous intake later.
        if(!loads.empty()&&!cloud.empty()){
            stream.include(walls,cloud);
            folds.include(walls,cloud);
            drive(a,dt);
        }
    }
    void drive(const Air& a,float dt){
        vector<Vec> sum(cloud.size());
        vector<float> inertia(cloud.size());
        // Effective load saturates at the admitted local air volume. It
        // does not add kg to the world or push smoke along with the fire.
        const float volume=FlameFlow::volume;
        amount.assign(stream.sites.size(),0);
        for(size_t k=0;k<cloud.size();k++){
            stream.stencil[k].each([&](int j,float w){amount[j]+=cloud[k].left*w;});
        }
        for(size_t k=0;k<cloud.size();k++){
            float inv=0;
            auto& s=stream.stencil[k];
            s.each([&](int j,float w){inv+=w/(amount[j]+1.6e5f*volume);});
            if(!s.n)inv=1/(cloud[k].left+1.6e5f*volume);
            inertia[k]=volume*a.rho*cloud[k].left*inv;
        }
        // Use the width of a fold for the guide and each true point
        // for prices, coverage and the action itself. Do not average
        // opposite crossings. Build the estimate per selection. Only
        // transporting terms use it, never hard contacts or brakes.
        for(auto& w:loads){
            bool guide=w.law.kind==Mechanical::Tangent||w.law.kind==Mechanical::Radial;
            auto relative=[&](const Portion& c){
                return c.v-w.law.linear-w.law.spin.cross(c.p-w.law.focus);
            };
            // Resolve eligibility once. Distant portions must neither
            // affect the local mean nor pay for its reconstruction.
            members.clear();
            if(guide)drift.assign(folds.sites.size(),{});
            for(int k=0;k<int(cloud.size());k++){
                auto& c=cloud[k];
                if(w.mask&&!w.acquire&&!(c.claims&w.mask))continue;
                float cover=w.coverage(c.p);
                if(cover<=0)continue;
                members.push_back({k,cover});
                if(!guide)continue;
                float use=c.left*cover;
                Vec v=relative(c);
                folds.stencil[k].each([&](int i,float u){
                    auto& avg=drift[i];
                    avg.sum+=v*(use*u);
                    avg.weight+=use*u;
                });
            }
            for(auto [k,cover]:members){
                auto& c=cloud[k];
                Vec control=c.v;
                if(guide){
                    Vec v=relative(c);
                    folds.stencil[k].each([&](int i,float u){
                        const auto& avg=drift[i];
                        Vec mean=avg.sum/std::max(avg.weight,1.e-16f);
                        // Only a common velocity resolved along the same
                        // stream can substitute for part of this sample's
                        // velocity. At a crossing the two retain their slip.
                        float aligned=fade(.08f,.6f,(v.dot(mean)+.16f)/(v.norm2()+.16f));
                        control+=(mean-v)*(u*aligned*.95f);
                    });
                }
                Vec dv;
                if(!w.frames.empty()){
                    bool covered=false;
                    dv=w.project(c.p,control,dt,covered);
                    if(!covered)continue;
                }else dv=w.law.change(c.p,control,a.gravity,dt,true)*cover;
                if(w.acquire)c.claims|=w.mask;
                if(!dv.norm2())continue;
                w.requests.push_back({k,dv});
            }
        }
        Air::resolve(loads,sum,dt,[&](int i){return inertia[i];},[&](int i){return cloud[i].p;},
                     [&](int i){return cloud[i].v;});
        for(size_t k=0;k<cloud.size();k++)cloud[k].v+=sum[k];
    }
    static constexpr float portion_scale=4.8e5f*FlameFlow::volume;
    void feed(const Air::Barriers& walls,int i,Vec p,Vec v,float j){
        const Air& a=walls.a;
        if(j<=0)return;
        // Both sources resolve their actual exposed point first. Moving
        // a point to fit an air sample can put it on the back of a plate.
        check(a.inside(p)&&a.cell(p)==i);
        // A concentrated deposit covers some of its receiving volume.
        // Equal weights at opposite offsets reproduce the centre exactly.
        // No new velocity, yield or sampling across a closed face.
        float width=.19f*FlameFlow::width*fade(1.f,2.8f,j/portion_scale);
        if(!width){cloud.push_back({p,v,j});return;}
        for(float x:{-width,width})for(float y:{-width,width}){
            Vec d{x,y,width};
            if(!a.inside(p+d)||!a.inside(p-d)||walls.separates(p,p+d)||walls.separates(p,p-d))d={};
            cloud.push_back({p+d,v,j*.125f});
            cloud.push_back({p-d,v,j*.125f});
        }
    }
    template<class Release>void move(const Air::Barriers& walls,float dt,Release release){
        const Air& a=walls.a;
        const Vec up=-a.gravity.unit();
        if(cloud.empty())return;
        stream.gather(walls,cloud);
        stream.resolve(a);
        folds.resolve(walls,cloud);
        const float couple=1-std::exp(-dt*2.8f);
        const float blend=1-std::exp(-dt*1.8f);
        // An arbitrarily large lump must not remain self-supporting
        // merely because successive deposits occupied the same point.
        head.assign(stream.bins.size(),-1);
        link.resize(cloud.size());
        size_t count=0,index=0;
        for(auto c:cloud){
            auto f=stream.read(index,c.p);
            f.force+=folds.fold(index++,c.p,c.v);
            float fullness=f.fill;
            Vec air=a.velocity(c.p);
            Vec slip=air-c.v;
            // Buoyant lift, drag and loss of coherence. No target shape,
            // preferred global axis, lifetime track or attraction to a core.
            // A dense moving front yields less to the surrounding air
            // than a loose fringe. Wind can still peel that fringe off.
            c.v+=(slip*(1.f-.45f*fullness)+up*(.28f+.58f*fullness))*couple;
            c.v+=f.force.limit(36.f)*dt+(f.mean-c.v).limit(1.1f)*(blend*fullness);
            Vec start=c.p,normal,dx=c.v*dt;
            float travel=walls.sweep(c.p,c.p+dx,normal);
            if(!travel&&!normal.norm2()){escaped+=c.left;continue;}
            c.p+=dx*travel;
            Vec bend=c.p;
            if(normal.norm2()){
                c.v-=normal*c.v.dot(normal);
                Vec slide=c.v*(dt*(1-travel)),other;
                c.p+=slide*walls.sweep(c.p,c.p+slide,other);
                c.v-=other*c.v.dot(other);
            }
            if(!a.inside(c.p)){escaped+=c.left;continue;}
            int i=a.cell(c.p);
            // A thinning edge loses some of its ability to burn. A gust
            // dispersing the fire must not cause a brighter, hotter flash.
            // A gathered sheet travels well. Very dense pockets shed
            // more of their finite yield locally, even while restrained.
            // A surface strips some of the remaining fire into the
            // local release. The surface itself still has to receive it.
            float burn=2.56f-1.68f*fullness+1.55f*f.packed+(normal.norm2()?1.64f:0.f);
            // Once travelling with a steady current, fire is no longer
            // torn apart by it. Only relative motion strips the edges.
            float thin=1-fullness;
            // Rapid loss once the fringe has mixed almost completely into air.
            // This is continuous in local density, independent of portion size.
            float edge=sq(sq(thin));
            float scatter=edge*(8.4f+24.f*sq(edge))+.035f*slip.norm2()*sq(thin)
                          +.094f*thin*std::min(15.f,f.stretch)+(normal.norm2()?.56f:0.f);
            float debit=c.left*(1-std::exp(-dt*(burn+scatter)));
            if(c.left-debit<1.e-6f)debit=c.left;
            float j=debit*burn/(burn+scatter);
            spent+=j;escaped+=debit-j;
            release(i,c.p,c.v,j,start,bend,normal.norm2()?travel:1.f);
            c.left-=debit;
            if(c.left<=0)continue;
            stored+=c.left;
            // Compact only adjacent, co-moving samples with identical
            // rights. A crossing or a newly fed root must remain separable.
            // Prefer the nearest match in combined position and
            // velocity. Preserve the first moments of both quantities.
            int match=-1;
            float best=1.f;
            int64_t cell=stream.address(a,c.p);
            int bin=stream.bucket(cell);
            for(int k=head[bin];k>=0;k=link[k]){
                const auto& b=cloud[k];
                if(b.claims!=c.claims||b.left+c.left>=portion_scale)continue;
                float error=(b.p-c.p).norm2()/sq(.43f*FlameFlow::width)+(b.v-c.v).norm2()/sq(.98f);
                if(error<best&&stream.address(a,b.p)==cell&&!walls.separates(b.p,c.p)){match=k;best=error;}
            }
            if(match>=0){
                auto& b=cloud[match];
                float t=c.left/(b.left+c.left);
                b.p+=(c.p-b.p)*t;b.v+=(c.v-b.v)*t;b.left+=c.left;
                continue;
            }
            link[count]=head[bin];
            head[bin]=int(count);
            cloud[count++]=c;
        }
        cloud.resize(count);
    }
};
}
