#pragma once
// The rigid step already integrated these impulses. The material solve
// needs their *distribution* and must never integrate their resultant.
namespace matter {
struct Wrench {
    Vec f,m;
    Wrench operator+(Wrench b)const{return {f+b.f,m+b.m};}
    Wrench operator-(Wrench b)const{return {f-b.f,m-b.m};}
    Wrench operator*(float s)const{return {f*s,m*s};}
    Wrench& operator+=(Wrench b){f+=b.f;m+=b.m;return *this;}
    Wrench& operator-=(Wrench b){f-=b.f;m-=b.m;return *this;}
    float dot(Wrench b)const{return f.dot(b.f)+m.dot(b.m);}
    Vec at(Vec arm)const{return f+m.cross(arm);}
    static Wrench at(Vec arm,Vec force){return {force,arm.cross(force)};}
};

struct SupportSample {
    int cell;
    Vec at,n;
    float pressure=0,area=0,observed=0;
};

// Find a non-tensile distribution over the *observed* bearings. Jolt's
// per-child constraint estimates on a compound are not additive. In
// particular neither the largest contact nor their sum is its weight.
// Use a projected least-squares fit in impulse and angular impulse.
static void balance_support(Structure& world,Island& g,vector<SupportSample>& foot,Wrench demand){
    if(foot.empty())return;
    const auto& d=world.d;
    float scale=d.par.h;
    Vec main;
    for(auto& b:foot){
        scale=std::max(scale,(b.at-g.p).length());
        main+=b.n;
    }
    main=main.unit();
    float budget=0;
    std::unordered_map<int,int> samples;
    for(auto& b:foot)++samples[b.cell];
    for(auto& b:foot){
        b.area=std::min(d.a[b.cell].area,d.par.volume(d.a[b.cell])/d.par.h)/samples[b.cell];
        Vec arm=(b.at-g.p)/scale;
        budget+=b.area*(1+arm.cross(b.n).norm2());
    }
    if(budget<=0)return;
    demand.m=demand.m/scale;
    Wrench remaining=demand;
    // Net momentum has no information about a self-balanced squeeze.
    // Keep its measured common part on opposing witnesses. Do not
    // count a unilateral manifold as a second estimate of the weight.
    for(size_t i=0;i<foot.size();i++){
        auto& a=foot[i];
        if(a.observed<=0)continue;
        for(size_t j=i+1;j<foot.size()&&a.observed>0;++j){
            auto& b=foot[j];
            if(b.observed<=0||a.n.dot(b.n)>-.98f)continue;
            float common=std::min(a.observed,b.observed);
            a.observed-=common;b.observed-=common;
            a.pressure+=common;b.pressure+=common;
            remaining-=(Wrench::at((a.at-g.p)/scale,a.n)+Wrench::at((b.at-g.p)/scale,b.n))*common;
        }
    }
    for(int iter=0;iter<22;iter++){
        Wrench change;
        for(auto& b:foot){
            auto row=Wrench::at((b.at-g.p)/scale,b.n);
            float delta=std::max(-b.pressure,row.dot(remaining)*b.area/budget);
            change+=row*delta;
            b.pressure+=delta;
        }
        remaining-=change;
        if(change.dot(change)<=1.e-12f*demand.dot(demand))break;
    }
    float total=0;
    for(auto& b:foot)total+=b.pressure;
    // Any residual torque of an unbalanced body is *not* a second
    // support. Tangential traction is bounded by the observed normal.
    Vec slide=(remaining.f-main*main.dot(remaining.f)).limit(world.friction*total);
    if(total>0)for(auto& b:foot){
        auto& prior=world.previous.at(g.key);
        Vec arm=b.at-g.p;
        Vec average=(prior.velocity+g.linear+(prior.spin+g.spin).cross(arm))*.5f;
        Vec impulse=(b.n+slide/total)*b.pressure;
        world.record(b.cell,b.at,impulse,-average.dot(impulse));
    }
}

static void observed_impulses(Structure& world,Island& g){
    auto& d=world.d;
    auto& a=d.a;
    int body=a[g.anchor].body-1;
    auto& sites=world.loads[body];
    const auto previous=world.previous.find(g.key);
    bool delegated=(world.flags[body]&LEASED)!=0;
    vector<SupportSample> foot;
    Wrench outward;
    for(auto& s:sites){
        if(s.owner!=Site::OBSERVED)continue;
        Vec pt=a[s.cell].p+carrier_axes(d,a[s.cell]).world(s.local);
        if(s.support){
            float impulse=std::max(0.f,-s.normal.dot(s.force*d.par.dt+s.impulse));
            if(s.normal.norm2()>.5f)foot.push_back({s.cell,pt,-s.normal,0,0,impulse});
            continue;
        }
        Vec j=s.force*d.par.dt+s.impulse;
        world.record(s.cell,pt,j,.5f*s.impulse.length()*s.speed,s.radius);
        outward+=Wrench::at(pt-g.p,j);
    }
    if(!delegated||previous==world.previous.end())return;
    const auto& prior=previous->second;
    // A resting compound reports only a few corners or sleeps with no
    // manifold at all. Restore the finite bearing on the actual geometry
    // at this pose, without renewing adhesion or adding an impulse.
    if(prior.supported){
        vector<Constraint> p;
        float margin=std::min(.12f*d.par.h,.0025f);
        for(int i:g.members)world.contacts(i,margin,p,false);
        auto up=-d.par.gravity.unit();
        for(auto& c:p)if(c.normal.dot(up)>.5f)foot.push_back({c.cell,c.point,c.normal});
    }
    if(foot.empty())return;
    float m=g.mg*1.e-6f;
    Tensor inertia;
    for(int i:g.members){
        const Cell& c=a[i];
        inertia.add(c.p-g.p,c.mg*1.e-6f,intrinsic_moment(d,c));
    }
    Wrench reaction{(g.linear-prior.velocity-d.par.gravity*d.par.dt)*m,
                    inertia.apply(g.spin-prior.spin)};
    balance_support(world,g,foot,reaction-outward);
}

// Resolve each external wrench into a change of the rigid modes and a
// self-balanced remainder. A translating free fall has no deformation.
static float relative_load(Structure& world,Island& g){
    auto& d=world.d;
    const auto& a=d.a;
    Tensor tensor;
    Wrench net;
    float duration=d.par.dt;
    for(int i:g.members){
        const auto& c=a[i];
        Vec arm=c.p-g.p;
        float mass=c.mg*1.e-6f;
        tensor.add(arm,mass,intrinsic_moment(d,c));
        const auto& q=world.received[i];
        net.f+=q.impulse;
        net.m+=q.moment+arm.cross(q.impulse);
    }
    Vec delta_v=net.f/(g.mg*1.e-6f);
    Vec delta_spin=tensor.inverse().world(net.m-g.spin.cross(tensor.apply(g.spin))*duration);
    float active=0;
    for(int i:g.members){
        const auto& c=a[i];auto& q=world.received[i];
        Vec arm=c.p-g.p;
        float m=c.mg*1.e-6f;
        q.impulse-=(delta_v+delta_spin.cross(arm)+g.spin.cross(g.spin.cross(arm))*duration)*m;
        q.moment-=delta_spin*(m*intrinsic_moment(d,c));
        active+=q.impulse.length()+q.moment.length()/world.length;
    }
    return active/duration;
}
}
