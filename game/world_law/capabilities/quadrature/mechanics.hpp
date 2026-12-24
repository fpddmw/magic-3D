#pragma once
#include "space.hpp"

namespace matter {
// One velocity request for a mass sample. Rigid bodies contribute either
// a point, a centre, or the six points of their second moment. Materials
// contribute the real occupied mass. Neither path sets a future pose.
struct Mechanical {
    enum Kind {Weight, Push, Pulse, Brake, Axial, Radial, Tangent, Inside, Outside, Attitude, Plane};
    enum Support {Bulk, Distributed, Patch};
    int kind=0, support=0;
    Vec focus,linear,spin,axis,centre,velocity,site,alpha;
    float radius=0,extent=0,patch=0,speed=0,response=0,accel=0,force=0,power=0,effort=1;
    void read(Reader& r){
        kind=r.integer(Plane);support=r.integer(Patch);
        focus=r.vec();linear=r.vec();spin=r.vec();axis=r.vec();
        centre=r.vec();velocity=r.vec();site=r.vec();alpha=r.vec();
        radius=r.real();extent=r.real();patch=r.real();speed=r.real();response=r.real();
        accel=r.real();force=r.real();power=r.real();effort=r.real();
        check(effort>0&&effort<=1.00001f);
        check(radius>=0&&extent>0&&patch>=0&&speed>=0&&response>0&&accel>0&&force>=0&&power>=0);
        check(std::abs(axis.norm2()-1.f)<.001f&&(support!=Patch||patch>0));
    }
    bool covers(Vec p)const{
        if(support==Bulk)p=centre;
        return (p-focus).norm2()<=sq(extent)&&(support!=Patch||(p-site).norm2()<sq(patch));
    }
    Vec change(Vec p,Vec v,Vec gravity,float dt,bool measured=false,const Location* local=nullptr)const{
        if(dt<=0||(!measured&&!covers(p)))return {};
        float weight=1;
        if(support==Bulk){p=centre;v=velocity;}
        if(support==Patch)weight=sq(1-(p-site).norm2()/sq(patch));
        Vec offset=p-focus,relative=v-linear-spin.cross(offset);
        Vec a;
        switch(kind){
            case Weight:a=-gravity;break;
            case Push:case Pulse:a=axis*accel;break;
            case Brake:a=-relative/response;break;
            case Axial:a=axis*(-relative.dot(axis)/response);break;
            case Attitude:a=alpha.cross(p-centre);break;
            case Tangent:{
                Vec t=local?local->tangent:axis.cross(offset).unit();
                float along=relative.dot(t);
                // A finite current has a fast centre and shearing sides.
                // This changes the target speed, never the available grip.
                float goal=local?speed*(1-.68f*sq(sat(1+local->distance/extent))):speed;
                a=t*((goal-along)/response);
                // Match the bend at the current forward speed. Normal
                // slip is free. No attraction to a centreline or snap at
                // an endpoint. Both changes share one acceleration cap.
                if(local)a+=local->curvature*sq(std::max(0.f,along));
                break;
            }
            default:{
                // Only normal motion is constrained. The rest of the
                // velocity is free even when the reference itself moves.
                Vec n=local?local->normal:(kind==Plane?axis:offset.unit());
                float d=local?local->distance+extent-radius:
                    (kind==Plane?offset.dot(axis):offset.length()-radius);
                float vn=relative.dot(n);
                if(kind==Inside||kind==Outside){
                    float sign=kind==Inside?1.f:-1.f;
                    float gap=-d*sign;
                    float allowed=gap>0?std::min(gap/dt,std::sqrt(2*accel*gap)):
                        std::max(-speed,gap/response);
                    if(vn*sign<=allowed) return {};
                    a=n*(-sign*(vn*sign-allowed)/dt);
                }else{
                    float goal=std::clamp(-d/response,-speed,speed);
                    a=n*((goal-vn)*2.f/response);
                }
                break;
            }
        }
        return a.limit(accel)*(dt*weight*effort);
    }
    // Charge magnitude even for opposing loads. Bound the absolute work
    // estimate, independently from the force ceiling (static support).
    float fraction(double demand,double effort,float dt)const{
        double s=demand>0?std::min(1.,force*dt/demand):1.;
        if(effort>0)s=std::min(s,power*dt/effort);
        return float(s);
    }
};

// Query only. Jolt owns integration and contact; the return value is a
// world impulse and a moment about the actual centre of mass.
static Bytes rigid_request(Reader& r){
    Mechanical law;
    law.read(r);
    float dt=r.real(),mass=r.real();
    Vec gravity=r.vec(),omega=r.vec();
    Basis inverse=r.axes();
    int count=r.integer(6);
    check(dt>0&&dt<=.101f&&mass>0&&count>0);
    Vec j,l;
    double demand=0,effort=0;
    for(int i=0;i<count;++i){
        Vec p=r.vec(),arm=p-law.centre;
        Vec v=law.velocity+omega.cross(arm);
        Vec impulse=law.change(p,v,gravity,dt)*(mass/count);
        j+=impulse;l+=arm.cross(impulse);
        demand+=impulse.length();
        effort+=std::abs(impulse.dot(v));
    }
    check(!r.left);
    double kinetic=.5*(j.norm2()/mass+l.dot(inverse.world(l)));
    float s=law.fraction(demand,effort+kinetic,dt);
    double work=s*(j.dot(law.velocity)+l.dot(omega)+s*kinetic);
    std::array<double,9> result={j.x*s,j.y*s,j.z*s,l.x*s,l.y*s,l.z*s,demand,demand*s,work};
    Bytes out(sizeof(result));std::memcpy(out.data(),result.data(),out.size());
    return out;
}
}
