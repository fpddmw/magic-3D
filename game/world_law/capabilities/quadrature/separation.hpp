#pragma once
namespace matter {
// The integrated body already carries ALL external impulses. After the
// load graph splits, project the former self-equilibrated remainder
// onto the newly independent rigid motions. Remove both parent modes
// once more to cancel roundoff and any supplied gyroscopic terms.
// Neither the normal of the crack nor the shape of the visitor specifies
// a kick. Even a fully disconnected surface can stay exactly where it is.
static void release_motion(Structure& w,const Cohesion& damage,
                           const vector<int>& parent){
    struct Projection {
        int old;
        Vec center;
        float mass=0,reserve=0;
        Tensor tensor;
        Wrench impulse,shift;
    };
    struct Budget {
        bool ready=false;
        float mass=0,paid=0,scale=0;
        Vec center;
        Tensor tensor;
        Wrench real,recoil;
        double kinetic=0;
    };
    auto& d=w.d;
    vector<int> ids(d.a.size(),-1);
    vector<Projection> parts;
    vector<Budget> sums(d.a.size());
    for(int i=0;i<int(d.a.size());++i){
        auto& c=d.a[i];
        if(!c.solid()||!(c.motion&PARTED))continue;
        int old=parent[i],k=c.body-1;
        if(ids[k]<0){
            ids[k]=int(parts.size());
            parts.emplace_back();
            auto& part=parts.back();
            part.old=old;
        }
        auto& part=parts[ids[k]];auto& b=sums[old];
        float m=c.mg*1.e-6f;
        auto mean=[&](auto& group){
            group.mass+=m;
            group.center+=(c.p-group.center)*(m/group.mass);
        };
        mean(b);mean(part);
        b.paid+=w.received[i].work;
    }
    if(parts.empty())return;
    // An opening internal to one survivor cannot kick another piece.
    // Resolve the lost elastic work per side and cap the tributary
    // volume: overlapping sections cannot spend the same material twice.
    vector<float> reserve(d.a.size()),density(d.a.size());
    for(const auto& f:damage.mesh.faces)if(f.recoverable>0&&d.a[f.a].body!=d.a[f.b].body){
        for(int i:{f.a,f.b}){
            reserve[i]+=.5f*f.recoverable;
            density[i]=std::max(density[i],f.peak_density);
        }
    }
    for(int i=0;i<int(d.a.size());++i){
        auto& c=d.a[i];
        if(!c.solid()||!(c.motion&PARTED))continue;
        auto& part=parts[ids[c.body-1]];auto& b=sums[part.old];
        part.reserve+=std::min(reserve[i],density[i]*d.par.volume(c));
        const auto& m=w.received[i];
        float intrinsic=intrinsic_moment(d,c);
        auto accumulate=[&](auto& group,Wrench& impulse){
            Vec r=c.p-group.center;
            group.tensor.add(r,c.mg*1.e-6f,intrinsic);
            impulse+=Wrench{m.impulse,m.moment+r.cross(m.impulse)};
        };
        accumulate(part,part.impulse);accumulate(b,b.real);
    }
    for(auto& part:parts){
        auto& b=sums[part.old];
        if(!b.ready){
            b.real={b.real.f/b.mass,b.tensor.inverse().world(b.real.m)};
            b.ready=true;
        }
        part.shift={part.impulse.f/part.mass-b.real.at(part.center-b.center),
                    part.tensor.inverse().world(part.impulse.m)-b.real.m};
        float trial=.5f*(part.mass*part.shift.f.norm2()+part.shift.m.dot(part.tensor.apply(part.shift.m)));
        if(trial>part.reserve)part.shift=part.shift*std::sqrt(part.reserve/trial);
        b.recoil+=Wrench::at(part.center-b.center,part.shift.f*part.mass);
        b.recoil.m+=part.tensor.apply(part.shift.m);
    }
    // Local energy limits change the resultant. Project those bounded
    // motions back onto the zero linear/angular momentum subspace. This
    // orthogonal subtraction can only reduce their total kinetic energy.
    for(auto& part:parts){
        auto& b=sums[part.old];
        if(b.ready){
            b.recoil={b.recoil.f/b.mass,b.tensor.inverse().world(b.recoil.m)};
            b.ready=false;
        }
        part.shift-=Wrench{b.recoil.at(part.center-b.center),b.recoil.m};
        b.kinetic+=.5*(part.mass*part.shift.f.norm2()+part.shift.m.dot(part.tensor.apply(part.shift.m)));
    }
    for(auto& part:parts){
        int k=part.old;auto& b=sums[k];
        double budget=std::max(0.f,b.paid-damage.spent_work[k]);
        b.scale=std::sqrt(std::min(1.,budget/std::max(b.kinetic,1.e-12)));
    }
    for(auto& c:d.a)if(c.solid()&&(c.motion&PARTED)){
        auto& part=parts[ids[c.body-1]];
        Wrench delta=part.shift*sums[part.old].scale;
        c.v+=delta.at(c.p-part.center);
        c.angular+=delta.m*intrinsic_moment(d,c);
        c.flex={};
    }
}
}
