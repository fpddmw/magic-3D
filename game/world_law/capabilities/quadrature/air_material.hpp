#pragma once
#include "air.hpp"
#include "transport.hpp"
namespace matter {

// Reconstruct the occupied material at the last completed interval.
// Only the blocking portion of liquid is voxelised. A crystal uses its
// actual clipping planes. A frozen lamina keeps its tangent footprint
// and measured thickness even if it is thinner than the wind spacing.
static vector<Air::Block> air_boundaries(const Air& air,const vector<Resident*>& owners){
    vector<Air::Block> result;
    vector<float> fill(air.size);
    vector<Vec> velocity(air.size);
    for(size_t k=1;k<owners.size();k++){
        auto* d=owners[k]->live.get();
        if(!d)continue;
        for(auto& x:d->a){
            if(!x.solid()){
                if(x.dispersed()||!air.inside(x.p))continue;
                int i=air.cell(x.p);
                float v=d->par.volume(x);
                fill[i]+=v;velocity[i]+=x.v*v;
                continue;
            }
            Air::Block b;
            b.member=int(k);b.uid=x.uid;
            b.centre=b.p=x.p;b.v=x.v;b.spin=local_spin(*d,x);
            b.axes=carrier_axes(*d,x);
            if(x.facet){
                auto& s=d->facets[x.facet-1].shell;
                for(int j=0;j<s.size;j++)b.half=hi(b.half,(s.points[j]-s.center).abs());
                for(int j=0;j<s.count;j++){
                    auto& w=s.planes[j];auto n=w.n;
                    b.planes.push_back({n.x,n.y,n.z,w.d-n.dot(s.center)});
                }
            }else{
                float r=d->par.reach(x);
                b.half={r,.5f*d->par.depth(x),r};
                for(int j=0;j<8;j++){
                    float angle=(.25f*j+.125f)*pi;
                    b.planes.push_back({std::cos(angle),0,std::sin(angle),r*.97f});
                }
                each_lip(*d,x,[&](const Lip& lip){
                    Vec n=b.axes.local(lip.n);
                    b.planes.push_back({n.x,n.y,n.z,lip.h});
                });
            }
            result.push_back(std::move(b));
        }
    }
    for(int i=0;i<air.size;i++)if(fill[i]>.47f*air.h*air.h*air.h){
        Air::Block b;
        b.member=-1;
        b.centre=b.p=air.position[i];b.v=velocity[i]/fill[i];
        b.half=Vec{1,1,1}*(.4999f*air.h);
        result.push_back(std::move(b));
    }
    return result;
}

struct AirContact {
    Air::Force total;
    float liquid=0,area=0,shear=0,normal=0;
    int64_t lifted=0,airborne=0,landed=0;
    void write(Bytes& out)const{
        total.write(out);
        for(float x:{liquid,area,shear,normal})Air::append(out,x);
        Air::append(out,lifted);Air::append(out,airborne);Air::append(out,landed);
    }
};
// Linearised depth-integrated balance for surface corrugations smaller
// than a bulk support. A uniform pressure has no gradient. A stationary
// fluid has no incident work. Use symmetric edge fluxes, never a moving
// texture or an extra translation of the source mass.
static void capillary_modes(MotionStep& m){
    const auto& law=m.par;
    if(law.dry||m.all_solid||law.film_tension<=0)return;
    float h=m.h,g=law.gravity.length(),dt=law.dt;
    float depth=.6f*h;
    float restoring=g+law.film_tension/(law.rho*h*h);
    float stiffness=std::min(depth*restoring,.16f*sq(h/dt));
    vector<float> force(m.n);
    m.grid.visit<Grid::Wet>(m.a,1.82f*h,[&](int i,int j,Vec d,float d2){
        auto& x=m.atmosphere[i];auto& y=m.atmosphere[j];
        if(!x.extent||!y.extent||d2<1.e-10f||x.normal.dot(y.normal)<.3f)return;
        Vec n=(x.normal+y.normal).unit();
        Vec along=d-n*n.dot(d);
        if(along.norm2()<.5f*d2)return;
        float w=.95f*sq(1.-d2/sq(1.82f*h))/(h*h);
        // A vent unloads its surroundings. Convert the difference in
        // outgoing columns to a local expansion, capped at the available
        // depth. A uniform loss makes no wave and does not push the body.
        auto level=[&](int k){
            const Vec& q=m.a[k].flex;
            return q.x-std::min(depth,12.f*q.z);
        };
        float du=level(j)-level(i);
        Vec shear=(x.j/x.extent+y.j/y.extent)*(.5f/dt);
        float edge=w*std::min(x.extent,y.extent)*(stiffness*du+
            (depth*(y.pressure-x.pressure)-along.dot(shear))/law.rho);
        force[i]+=edge;force[j]-=edge;
    });
    for(int i=0;i<m.n;i++){
        auto& c=m.a[i];
        if(c.solid())continue;
        Vec& q=c.flex;
        auto& x=m.atmosphere[i];
        if(!x.extent){q*=std::exp(-dt*13);continue;}
        float limit=.38f*std::min(h,m.wet_reach[i]*2);
        q.y=(q.y+dt*force[i]/x.extent)*std::exp(-(3.5f+law.shear)*dt);
        q.x+=dt*q.y;
        if(std::abs(q.x)>limit){q.x=std::copysign(limit,q.x);q.y=0;}
    }
}
// Sample only exposed material. Internal sides disappear by geometry,
// not by a material id. The returned impulses remain pending until the
// corresponding material packet passes the same all-member commit.
static AirContact wind_contact(const Air& air,MotionStep& m,vector<Air::Transfer>& reactions){
    AirContact report;
    if(!m.n)return report;
    float dt=m.par.dt;
    m.atmosphere.resize(m.n);
    m.grid.index(m.a,m.h*2.3f);
    auto vicinity=m.grid.footprints(m.a,[&](int i){
        auto& x=m.a[i];
        if(x.facet)return m.facets[x.facet-1].shell.radius;
        return x.solid()?std::hypot(.5f*m.par.depth(x),m.wet_reach[i]):m.wet_reach[i];
    });
    for(int i=0;i<m.n;++i){
        auto& x=m.a[i];
        auto& load=m.atmosphere[i];load.uid=x.uid;
        Vec spin=x.solid()?local_spin(m.d,x):Vec{};
        if(x.dispersed()){
            report.landed+=x.mg;
            Vec slip=air.velocity(x.p)-x.v;
            float gain=1-std::exp(-dt*.375f*.66f*air.rho*slip.length()/
                (m.par.rho*std::max(.0001f,-x.surface_work)));
            load.j=slip*(x.mg*1.e-6f*gain);
            if(air.inside(x.p))reactions.push_back({load.j,load.j,{},air.cell(x.p)});
            report.total.impulse+=load.j;report.total.angular+=x.p.cross(load.j);
            report.total.used+=load.j.length();report.liquid+=load.j.length();
            continue;
        }
        auto face=[&](Vec site,Vec n,float area,bool exposed=false){
            if(area<1.e-10f||site.y<m.par.bed+.00001f||!air.inside(site))return;
            Vec probe=site+n*(m.h*.12f);
            if(!exposed)for(int j:vicinity.near(probe,m.h*.075f)){
                if(i==j||m.a[j].dispersed())continue;
                auto& y=m.a[j];
                if(y.solid()?wet_contact(m.d,y,probe,m.h*.075f).gap<m.h*.04f:
                        (probe-y.p).norm2()<sq(m.wet_reach[j]))return;
            }
            Vec arm=site-x.p,v=x.v+spin.cross(arm);
            bool resolved=air.reach(site+n*(air.h*.81f),site-n*(air.h*.62f))<1;
            Air::Patch patch{site,n,v,arm,area,x.solid()?.015f:.04f,1.08f,0,resolved};
            auto t=air.load(patch,dt);
            if(t.i<0)return;
            // Very thin newly formed films have a small but nonzero
            // inertial mass. A partial arrival only engages for its age.
            float bound=(air.mid[t.i]-v).length()+std::abs(air.pressure[t.i])/(air.rho*air.c);
            float gain=std::min(1.f,bound*.55f*float(x.mg)*1.e-6f/std::max(1.e-12f,t.j.length()));
            t.j*=gain;
            load.j+=t.j;load.torque+=arm.cross(t.j);
            float fraction=sat(1-x.delay/dt);
            Vec j=t.j*fraction;
            report.area+=area*fraction;
            report.total.impulse+=j;report.total.angular+=site.cross(j);
            report.total.used+=j.length();report.total.work+=v.dot(j);
            if(!x.solid()){
                report.liquid+=j.length();
                Vec slip=air.mid[t.i]-v;
                Vec shear=slip-n*slip.dot(n);
                load.normal=n;
                load.extent=area;
                load.pressure=-j.dot(n)/(dt*area);
                float g=m.par.gravity.length(),sigma=m.par.film_tension;
                // Wind-driven waves must overcome gravity and surface
                // tension at the capillary length. Only the dissipative
                // part of the measured relative work can form new area.
                if(g>0&&sigma>0&&n.dot(m.par.gravity)<.32f*g){
                    float restoring=2*std::sqrt(m.par.rho*g*sigma);
                    float stress=air.rho*shear.norm2();
                    float excess=fade(1.22f,3.9f,stress/restoring);
                    load.work+=excess*std::max(0.f,j.dot(shear))*.026f;
                    load.normal=n;
                    load.separation=shear*.13f+n*(.108f*shear.length());
                }
            }
            report.shear+=(j-n*n.dot(j)).length();report.normal+=std::abs(j.dot(n));
            t.slow*=gain*fraction;
            t.acoustic*=gain*fraction;
            if(t.slow.norm2()+t.acoustic.norm2()>0)reactions.push_back(t);
        };
        if(x.facet){
            auto& f=m.facets[x.facet-1];
            auto& s=f.shell;
            for(int k=0;k<s.count;k++){
                int begin=s.start(k),end=s.ends[k];
                if(end-begin<3)continue;
                Vec a=f.vertex(x,begin),n=f.axes.world(s.planes[k].n);
                for(int j=begin+2;j<end;j++){
                    Vec b=f.vertex(x,j-1),c=f.vertex(x,j);
                    float area=(b-a).cross(c-a).length()*.5f;
                    face((a+b+c)/3.f,n,area);
                }
            }
        }else if(x.solid()){
            float r=m.wet_reach[i],depth=m.par.depth(x);
            for(float s:{-1.f,1.f})face(x.p+x.normal*(s*depth*.5f),x.normal*s,x.area);
            auto axes=carrier_axes(m.d,x);
            for(Vec n:{axes.x,axes.z,-axes.x,-axes.z})face(x.p+n*r,n,r*depth*1.4142f);
        }else{
            // Wet is the previous free-surface exposure, not a wetness
            // texture. Estimate a first normal on newly admitted fluid.
            float r=m.wet_reach[i];
            bool floor=x.p.y<m.par.bed+1.47f*r;
            Vec n=x.normal;
            float coverage=x.wet;
            if(n.norm2()<.1f||floor){
                Vec opposite;
                int count=0;
                for(int j:vicinity.near(x.p,2.4f*r))if(j!=i){
                    Vec dist=x.p-m.a[j].p;
                    if(dist.norm2()>sq(r*2.9f))continue;
                    opposite+=dist.unit();count++;
                }
                if(floor)opposite.y+=1.5f;
                n=opposite.unit();
                if(n.norm2()<.1f)n=(x.v-air.velocity(x.p)).unit();
                if(n.norm2()<.1f)n={0,1,0};
                coverage=std::max(coverage,std::max(1.f-fade(3,10,float(count)),fade(.3f,1.65f,opposite.length())));
            }
            if(coverage>.04f)face(x.p+n*r,n,4*r*r*coverage);
        }
        if(x.solid()&&m.structure.enabled&&load.j.norm2()+load.torque.norm2()>1.e-16f){
            auto& f=m.structure.flags[x.body-1];
            f=(f&~LEASED)|COUPLED;
        }
    }
    capillary_modes(m);
    return report;
}
}

namespace matter {
// Fold only actual local recontacts into the same source and selection.
// Orbital angular momentum lost by replacing the pair with its barycentre
// remains as spin. A drop which misses a puddle stays on the substrate.
static void rejoin(Domain& d,int64_t fine){
    auto& a=d.a;
    if(std::none_of(a.begin(),a.end(),[&](auto& x){
        return !x.solid()&&!x.dispersed()&&x.mg<=fine;
    }))return;
    d.grid.index(a,d.par.h*1.6f);
    auto bulk=d.grid.footprints(a,[&](int i){
        return a[i].solid()||a[i].dispersed()?-1.f:d.par.reach(a[i]);
    });
    bool compact=false;
    for(int i=0;i<int(a.size());i++){
        auto& x=a[i];
        if(x.solid()||x.dispersed()||x.mg>fine||x.delay>0)continue;
        int chosen=-1;
        float r=d.par.reach(x),best=1.0001f;
        for(int j:bulk.near(x.p,r)){
            auto& y=a[j];
            if(i==j||y.mg<x.mg||y.serial!=x.serial||y.material_mask!=x.material_mask||
              y.delay>0||x.feed_key!=y.feed_key||y.mg+x.mg>2000000000)continue;
            float gap=(x.p-y.p).norm2()/sq(r+d.par.reach(y));
            if(gap<best){chosen=j;best=gap;}
        }
        if(chosen<0)continue;
        auto& y=a[chosen];
        float f=float(x.mg)/(y.mg+x.mg);
        Vec dp=x.p-y.p,dv=x.v-y.v;
        y.angular+=(x.angular-y.angular)*f + dp.cross(dv)*(f*(1-f));
        y.p+=dp*f;y.v+=dv*f;
        y.rest+=(x.rest-y.rest)*f;
        y.surface_work+=x.surface_work;
        y.air+=(x.air-y.air)*f;
        y.mg+=x.mg;y.energy+=x.energy;x.mg=0;
        compact=true;
    }
    if(compact)a.erase(std::remove_if(a.begin(),a.end(),[](auto& x){return !x.mg;}),a.end());
}
// Transfer a finite share between the bulk and dispersed samplings of
// the same native inventory. Preserve the serial, material mask, sensible
// heat, centre of mass, linear and intrinsic + orbital angular momentum.
static void separate_liquid(MotionStep& m,AirContact& report){
    if(m.par.dry||!m.n)return;
    const float rho=m.par.rho,g=m.par.gravity.length(),sigma=m.par.film_tension;
    int occupied=0;
    for(auto& c:m.a){
        if(c.solid())c.surface_work=0;
        if(c.dispersed()){occupied++;report.airborne+=c.mg;}
    }
    report.landed-=report.airborne;
    if(g<=0||sigma<=0)return;
    float capillary=std::sqrt(sigma/(rho*g));
    // One sample may represent several droplets with the same physical
    // radius and slip. Resolve their combined mass against the material
    // sampling, rather than creating unbounded solver rows on each crest.
    int64_t bead=std::max<int64_t>(1,std::llround(4*pi/3*std::pow(capillary*.55f,3)*rho*1.e6));
    int64_t nominal=bead*std::max<int64_t>(1,std::llround(.068*m.par.minimum_phase_mg()/bead));
    float retention=std::exp(-m.par.dt*(2.2f+3*m.par.shear));
    for(int i=0;i<m.n;i++){
        if(i>=int(m.a.size()))break;
        auto& x=m.a[i];const auto& load=m.atmosphere[i];
        if(x.uid!=load.uid||x.solid()||x.dispersed()||x.mg<nominal*12)continue;
        x.surface_work=x.surface_work*retention+load.work;
        if(load.work<=0||occupied>=224||m.a.size()>=point_limit)continue;
        float r=std::min(capillary*.55f,float(.24f*m.wet_reach[i]));
        Vec dp=load.normal*(m.wet_reach[i]+r*std::cbrt(float(nominal)/bead));
        Vec kick=load.separation;
        float fraction=float(nominal)/x.mg,ratio=fraction/(1-fraction);
        float specific=3*sigma/(rho*r)+.5f*kick.norm2()*(1+ratio);
        float cost=nominal*1.e-6f*specific;
        if(x.surface_work<cost||x.p.y+dp.y<m.par.bed+r)continue;
        bool blocked=false;
        for(auto box:m.boxes){
            Vec site=x.p+dp;
            if((site-hi(box.min,lo(site,box.max))).norm2()<sq(r)){blocked=true;break;}
        }
        if(blocked)continue;
        Cell drop=x;
        drop.mg=nominal;drop.energy=int64_t((__int128(x.energy)*nominal)/x.mg);
        x.mg-=drop.mg;x.energy-=drop.energy;
        x.p-=dp*ratio;x.v-=kick*ratio;
        x.angular-=dp.cross(kick)*(ratio*(1+ratio));
        x.surface_work-=cost;
        drop.uid=0;drop.p+=dp;drop.v+=kick;drop.air=0;
        drop.surface_work=-r;drop.delay=0;drop.flex={};
        m.a.push_back(drop);occupied++;
        report.lifted+=nominal;report.airborne+=nominal;
    }
    rejoin(m.d,nominal*4);
}
}
