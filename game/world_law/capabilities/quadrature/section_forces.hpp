#pragma once
#include "rigid_sections.hpp"
namespace matter {
// A surface address and separate incident and sustained contributions.
// The exterior manifold remains on the world side for observations.
struct Site {
    Vec point,force,impulse;
    enum Owner { MATERIAL, OBSERVED, PENDING };
    Owner owner;
    int cell=-1;
    float radius=0,speed=0;
    int64_t loaded_mg=0;
    Vec local{},opposed{};
    bool support=false;
    Vec normal{};
};
struct Momentum {
    Vec impulse,moment;
    float work=0,radius=0;
};
struct LastMotion {
    Vec velocity,spin;
    bool supported=false;
};
struct BearingLoad {
    int cell;
    Vec point,axis;
    float requested,limit,applied=0;
};
struct Support {
    uint32_t id;
    float strength;
};
struct Constraint {
    int cell;
    Vec point,normal;
    float separation;
    float limit=0,j=0;
    float freedom=0, inverse_mass=0;
    Vec torque{};
    bool transmitted=false;
    bool bed=false;
};
enum MotionFlag { BEARING=1, LOADED=2, GUIDED=4, WET=8, FRESH=16, LEASED=32, PARTED=64, FIXED=128, FISSURED=256, FLOWING=1024, COUPLED=2048 };
static Vec axial(int i){return {float(i==0),float(i==1),float(i==2)};}
static float coord(Vec v,int i){return i==0?v.x:(i==1?v.y:v.z);}

}
#include "foot_pressure.hpp"
namespace matter {
struct Structure {
    Domain& d;
    const vector<Bounds>& boxes;
    vector<Support> support;
    std::map<uint32_t,uint32_t> leases;
    std::map<uint32_t,LastMotion> previous;
    vector<Momentum> received;
    vector<vector<Site>> loads;
    vector<uint32_t> flags;
    vector<Constraint> bearings; // already resolved, for an intervening outside load
    float strength=0,shear=0,friction=0;
    float modulus=0,crush=0,toughness=0,length=0,bias=0;
    float yield=0,soft=0,hot=0,residual=1,relaxation=0,limit=0;
    float hardness(const Cell& c)const{
        return yield>0?1-(1-residual)*fade(soft,hot,float(d.par.temperature(c))):1;
    }
    bool enabled=false;
    int step=0;
    Structure(Domain& world,const vector<Bounds>& obstacles):d(world),boxes(obstacles){}
    // Observation only. Every one of these impulses has already gone
    // into a velocity, either here or in the neighbouring solver.
    void record(int i,Vec point,Vec impulse,float energy=0,float contact_radius=0){
        if(!enabled)return;
        auto& m=received[i];
        m.impulse+=impulse;
        m.moment+=(point-d.a[i].p).cross(impulse);
        m.work+=std::max(0.f,energy);
        m.radius=std::max(m.radius,contact_radius);
    }
    void read(Reader& r){
        int mode=r.left?r.integer(2):0;
        if(!mode)return;
        enabled=true;
        strength=r.real();shear=r.real();friction=r.real();
        check(strength>0&&shear>0&&friction>=0&&friction<=1);
        modulus=r.real();crush=r.real();toughness=r.real();length=r.real();bias=r.real();
        check(modulus>0&&crush>0&&toughness>0&&length>0&&bias>=0&&bias<=1);
        if(mode==2){
            yield=r.real();soft=r.real();hot=r.real();
            residual=r.real();relaxation=r.real();limit=r.real();
            check(yield>0&&soft>=0&&hot>soft&&residual>=.01f&&residual<=1&&
                  relaxation>0&&limit>=.001f&&limit<=1);
        }
        for(size_t i=0;i<boxes.size();i++){
            uint32_t id=r.integer(2147483647);
            float sustain=r.real();
            check(sustain>=0);
            support.push_back({id,sustain});
        }
        loads.resize(d.a.size());
        received.resize(d.a.size());
        flags.resize(d.a.size());
        std::map<uint32_t,int> owners;
        int count=r.integer(point_limit*48);
        vector<int64_t> mass;
        if(count){
            mass.resize(d.a.size());
            for(int i=0;i<int(d.a.size());++i)if(d.a[i].solid()){
                auto& c=d.a[i];
                check(c.body&&c.body<=d.a.size());
                owners[c.uid]=i;
                mass[c.body-1]+=c.mg;
            }
        }
        while(count--){
            auto key=r.integer(2147483647);
            auto before=r.integer(2000000000);
            Site hit{r.vec(),r.vec(),r.vec(),Site::Owner(r.integer(Site::PENDING))};
            hit.radius=r.real();hit.speed=r.real();
            hit.opposed=r.vec().unit();
            hit.support=bool(r.integer(1));
            hit.normal=r.vec().unit();
            check(hit.radius>=0&&hit.speed>=0);
            auto it=owners.find(key);
            if(it==owners.end()||!before)continue;
            // The return was estimated using the previous inverse mass.
            // When the witness split or eroded, only its surviving share
            // can receive that estimate. Solved contacts are observations.
            hit.cell=it->second;
            const auto& cell=d.a[hit.cell];
            hit.local=carrier_axes(d,cell).local(hit.point-cell.p);
            const int owner=cell.body-1;
            if(hit.owner!=Site::OBSERVED&&mass[owner]<before){
                float share=double(mass[owner])/before;
                hit.impulse*=share;hit.force*=share;
            }
            hit.loaded_mg=mass[owner];
            loads[owner].push_back(hit);
        }
        int active=r.integer(point_limit);
        while(active--){
            uint32_t key=r.integer(2147483647);
            uint32_t signature=uint32_t(r.real());
            check(leases.emplace(key,signature).second);
            previous.emplace(key,LastMotion{r.vec(),r.vec(),bool(r.integer(1))});
        }
        for(auto& c:d.a)if(c.solid()&&(c.motion&FRESH))flags[c.body-1]|=FRESH;
    }
    // Normal support for a finite lamina or a convex crystalline section.
    // The lateral footprint is not the particle kernel's optical radius.
    template<typename F> void surface_points(int i,Vec normal,F action)const{
        const Cell& c=d.a[i];
        if(c.facet){
            auto& f=d.facets[c.facet-1];
            for(int k=0;k<f.shell.count;k++){
                Vec center;
                int from=f.shell.start(k);
                for(int j=from;j<f.shell.ends[k];j++){
                    Vec p=f.vertex(c,j);center+=p;
                    action(p);
                }
                action(center/float(f.shell.ends[k]-from));
            }
        }else{
            float side=normal.dot(c.normal);
            Vec axis=normal-c.normal*side;
            Vec foot=c.p-c.normal*std::copysign(.5f*d.par.depth(c),side);
            if(axis.norm2()>1.e-8f)foot-=axis.unit()*d.par.reach(c);
            each_lip(d,c,[&](const Lip& lip){
                float value=(foot-c.p).dot(lip.n);
                if(value>lip.h)foot=c.p+(foot-c.p)*(lip.h/value);
            });
            action(foot);
        }
    }
    void contacts(int i,float margin,vector<Constraint>& out,bool resolve_anchor=true){
        Cell& c=d.a[i];
        // A margin is useful for anticipating a collision. It cannot
        // create tensile adhesion to a support across an air gap.
        auto touching=[&](float distance){
            return distance<=weld_epsilon&&distance>-.14f*d.par.h;
        };
        bool fresh=c.motion&FRESH;
        float bond=0;
        auto plane=[&](Vec n,float height,const Bounds* bounds,Support host){
            float closest=margin;
            size_t start=out.size();
            surface_points(i,n,[&](Vec p){
                float dist=p.dot(n)-height;
                if(dist>margin)return;
                if(bounds){
                    Vec q=p-n*dist;
                    if((q-bounds->max).high()>.00005f||(bounds->min-q).high()>.00005f)return;
                    // A point barely inside a ledge has one nearest exit.
                    // Resolving it against a distant side as well can move
                    // a resting body sideways by the width of the ledge.
                    float nearest=std::max((p-bounds->max).high(),(bounds->min-p).high());
                    if(dist<nearest-1.e-6f)return;
                    // A solid above a shelf cannot collide with its underside.
                    if(dist< -std::max(margin,d.par.h*.8f))return;
                }
                // One finite footprint can have several independent
                // support points. A single corner cannot hold a flat base.
                for(size_t j=start;j<out.size();j++)if((out[j].point-p).norm2()<1.e-10f)return;
                closest=std::min(closest,dist);
                out.push_back({i,p,n,dist});
                out.back().bed=!bounds;
            });
            if(out.size()==start)return;
            float limit=0;
            if(resolve_anchor&&host.strength>0&&host.id&&touching(closest)){
                if(fresh&&(!c.anchor||c.anchor==host.id)){
                    c.anchor=host.id;
                    c.bond_area=std::min(c.area,d.par.volume(c)/d.par.h);
                }
                if(c.anchor==host.id){
                    bond=std::min(c.bond_area,d.par.volume(c)/d.par.h);
                    limit=std::min(strength,host.strength)*bond;
                }
            }
            if(limit>0){
                int count=0;
                for(size_t j=start;j<out.size();j++)count+=touching(out[j].separation);
                for(size_t j=start;j<out.size();j++)if(touching(out[j].separation))out[j].limit=limit/count;
            }
        };
        Vec up{0,1,0};
        float extent=c.facet?d.facets[c.facet-1].shell.radius:d.par.reach(c)+d.par.depth(c)*.5f;
        if(c.p.y-extent<=d.par.bed+margin)plane(up,d.par.bed,nullptr,{});
        for(size_t j=0;j<boxes.size();j++){
            const auto& box=boxes[j];
            if((c.p-box.max).high()>extent+margin||(box.min-c.p).high()>extent+margin)continue;
            Vec q=c.p-(box.max+box.min)*.5f;
            Vec outside=q.abs()-(box.max-box.min)*.5f;
            for(int k=0;k<3;k++){
                if(coord(outside,k)<-.2f*d.par.h)continue;
                bool high=coord(q,k)>=0;
                Vec n=axial(k)*(high?1.f:-1.f);
                plane(n,n.dot(high?box.max:box.min),&box,support[j]);
            }
        }
        if(resolve_anchor&&!bond){c.anchor=0;c.bond_area=0;}
    }
    // Projected impulses. Contacts can push but only a paid, newly
    // frozen interface on a bondable support can also pull.
    void react(int id,int first,const vector<int>& next,Vec com,float mass,Basis inv,
            float dt,Vec& v,Vec& spin,Vec& correction){
        auto& a=d.a;
        // A support stopping this step's new impact cannot offer that
        // same impact a second time as pre-existing kinetic energy.
        Vec incident=v,rotation=spin;
        vector<BearingLoad> pressure;
        vector<Constraint> points;
        for(auto& load:loads[id]){
            flags[id]|=LOADED;
            if(load.owner==Site::OBSERVED)continue;
            // The witness was resolved on actual material before erosion.
            // A nearby branch may have a closer centre but never received
            // this contact.
            int nearest=load.cell;
            auto& c=a[nearest];
            auto point=c.p+carrier_axes(d,c).world(load.local);
            if(step==0){
                Vec j=load.impulse;
                v+=j/mass;spin+=inv.world((point-com).cross(j));
                record(nearest,point,j,.5f*j.length()*load.speed,load.radius);
            }
            if(load.opposed.norm2()>.99f){
                points.push_back({nearest,point,load.opposed,0.f});
                points.back().transmitted=true;
            }
            if(load.force.norm2()>1.e-12f){
                Vec n=load.force.unit();
                float fall=std::max(0.f,d.par.gravity.dot(n))*dt;
                pressure.push_back({nearest,point,n,load.force.length()*dt,fall});
            }
        }
        for(int i=first;i>=0;i=next[i]){
            float margin=std::max(.15f*d.par.h,dt*(v.length()+spin.length()*(a[i].p-com).length())+.0002f);
            contacts(i,margin,points);
        }
        if(points.empty()&&pressure.empty())return;
        // Project position and velocity separately. The rim of a newly
        // supplied lamina can sit just inside a shelf. Resolving that
        // geometric overlap must not launch its whole host or cause a
        // tensile impact, particularly under balanced gravity.
        for(auto& p:points){
            // The frame and effective mass are fixed over all passes.
            p.torque=(p.point-com).cross(p.normal);
            p.inverse_mass=1/mass+inv.world(p.torque).dot(p.torque);
            p.freedom=p.limit>0?0:std::max(0.f,p.separation-.00002f)/dt;
            float depth=-p.separation-.000015f-p.normal.dot(correction);
            if(depth>0)correction+=p.normal*std::min(.33f*d.par.h,depth);
        }
        auto apply=[&](Vec arm,Vec j){
            v+=j/mass;spin+=inv.world(arm.cross(j));
        };
        // Start a coplanar manifold with the least concentrated normal
        // reaction which cancels approach and tilt. Sequential projection
        // alone can load the first corner in tension and the next one in
        // compression, even under uniform gravity. Separate normals or a
        // singular line of support still use the ordinary point solve.
        if(points.size()>=3){
            Vec n=points[0].normal,u=orthogonal(n),w=n.cross(u);
            auto column=[&](const Constraint& c){
                return Vec{1,c.torque.dot(u),c.torque.dot(w)};
            };
            auto area=[&](const Constraint& c){
                return std::min(a[c.cell].area,d.par.volume(a[c.cell])/d.par.h);
            };
            if(std::all_of(points.begin(),points.end(),[&](auto& c){return c.normal.dot(n)>.9999f;})){
                float fall=std::min(-v.dot(n),-d.par.gravity.dot(n)*dt);
                local_pressure(d,first,next,com,length,u,w,fall,points);
                for(auto& c:points)if(c.j>0)apply(c.point-com,c.normal*c.j);
            }
            Vec cols[3];
            bool parallel=true;
            for(auto& c:points){
                if(c.normal.dot(n)<.9999f){parallel=false;break;}
                if(c.freedom>1.e-5f)continue;
                Vec b=column(c),t=inv.world(c.torque);
                Vec response=Vec{1/mass,t.dot(u),t.dot(w)}*area(c);
                for(int k=0;k<3;++k)cols[k]+=response*coord(b,k);
            }
            Vec cofactor=cols[1].cross(cols[2]);
            float det=cols[0].dot(cofactor);
            if(parallel&&det>1.e-6f*cols[0].length()*cols[1].length()*cols[2].length()){
                Vec goal={-v.dot(n),-spin.dot(u),-spin.dot(w)};
                Vec weights=Vec{cofactor.dot(goal),cols[2].cross(cols[0]).dot(goal),
                                    cols[0].cross(cols[1]).dot(goal)}/det;
                // If the centre of pressure is outside the footprint,
                // no two-sided equilibrium is admissible. Do not clamp a
                // large alternating solution into a one-sided push.
                bool balanced=true;
                for(auto& c:points)if(c.freedom<=1.e-5f){
                    if(c.j+column(c).dot(weights)*area(c)<-c.limit*dt-1.e-9f){balanced=false;break;}
                }
                if(balanced)for(auto& c:points)if(c.freedom<=1.e-5f){
                    float target=std::max(-c.limit*dt,c.j+column(c).dot(weights)*area(c));
                    apply(c.point-com,c.normal*(target-c.j));
                    c.j=target;
                }
            }
        }
        for(int pass=0;pass<7;pass++){
            // A sustained load can push only while supported. Alternate
            // rider and bed reactions: a braced section sustains the full
            // weight, a loose chip cannot accelerate away from the foot
            // faster than free fall. Ballistic impulses are independent.
            for(auto& hit:pressure){
                Vec arm=hit.point-com,r=arm.cross(hit.axis);
                float speed=v.dot(hit.axis)+spin.dot(r);
                float delta=(hit.limit-speed)/(1/mass+inv.world(r).dot(r));
                float j=std::clamp(hit.applied+delta,0.f,hit.requested);
                apply(arm,hit.axis*(j-hit.applied));
                hit.applied=j;
            }
            for(int i=0;i<int(points.size());i++){
                auto& p=points[pass%2?points.size()-i-1:i];
                float speed=v.dot(p.normal)+spin.dot(p.torque);
                if(!p.j&&p.limit<=0&&speed+p.freedom>=0)continue;
                float new_j=std::max(-p.limit*dt,p.j-(speed+p.freedom)/p.inverse_mass);
                if(new_j!=p.j)apply(p.point-com,p.normal*(new_j-p.j));
                p.j=new_j;
            }
        }
        for(const auto& load:pressure)record(load.cell,load.point,load.axis*load.applied);
        float normal_sum=0;
        for(auto& p:points){
            bool bonded=p.limit>0;
            if(bonded&&p.j<=-p.limit*dt*.9999f){
                a[p.cell].anchor=0;
                a[p.cell].bond_area=0;
                bonded=false;
            }
            if(p.j==0&&!bonded)continue;
            flags[id]|=BEARING;
            if(bonded)flags[id]|=FIXED;
            Vec arm=p.point-com,delta=v+spin.cross(arm);
            Vec tangent=delta-p.normal*delta.dot(p.normal);
            float stopped=std::abs(p.j);
            normal_sum+=stopped;
            Vec approach=incident+rotation.cross(arm)-d.par.gravity*dt;
            float absorbed=std::max(0.f,-p.j*p.normal.dot(approach+delta)*.5f);
            record(p.cell,p.point,p.normal*p.j,p.transmitted?0:absorbed);
            // A braced visitor may still roll or slide. It is not an
            // anchored patch of the environment and supplies no friction.
            if(p.transmitted)continue;
            Vec side=tangent.unit(),torque=arm.cross(side);
            float mu=d.par.dry?1.f:1-std::exp(-d.par.drag*dt);
            float correction=std::min(stopped*friction+p.limit*dt,
                tangent.length()*(bonded?1.f:mu)/(1/mass+inv.world(torque).dot(torque)));
            apply(arm,-side*correction);
            record(p.cell,p.point,-side*correction);
            // Draw the footprint on the actual support plane. For the
            // contact work use the velocity about the arm on both sides
            // of the Coulomb projection, including rotational motion.
            Vec after=v+spin.cross(arm);
            Vec slip=(tangent+after-p.normal*after.dot(p.normal))*.5f;
            d.observe(p.cell,p.point-p.normal*p.separation,p.normal,slip,p.j,correction,
                absorbed,std::max(0.f,side.dot(slip)*correction),p.bed?0:1);
        }
        if(flags[id]&COUPLED)for(auto& p:points)
            if(!p.transmitted&&p.separation<.001f)bearings.push_back(p);
        if(normal_sum>0&&v.norm2()<1.e-9f&&spin.norm2()<1.e-8f){v={};spin={};}
    }
};
}

