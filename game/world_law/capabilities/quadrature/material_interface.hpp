#pragma once
#include "transport.hpp"
namespace matter {
// A set of independently admitted participants. Each keeps its own
// motion step, thermal datum, structural law, joints, work and provenance.
// A shared solve transfers impulses and heat, never material identity.
struct Coupling {
    MotionStep &left,&right;
    float coefficient;
    ExchangeReadout report;             // signed delivery to the right
    vector<ContactPair> pressure;
    struct Flux {int i,j;double amount;Vec a,b;};
    vector<Flux> flux;
    vector<InterfaceContact> wet;
    vector<int> list;
    using Pairs=vector<std::pair<int,int>>;
    Pairs broad,reverse;
    static float extent(MotionStep& side,int i){
        auto& c=side.a[i];
        if(c.facet)return side.facets[c.facet-1].shell.radius;
        if(!c.solid())return side.par.reach(c);
        return std::hypot(.5f*side.par.depth(c),side.par.reach(c));
    }
    static void attend(MotionStep& m,int i){
        if(!m.a[i].solid())return;
        int slot=m.a[i].body-1;
        m.structure.flags[slot]=(m.structure.flags[slot]&~LEASED)|COUPLED;
    }
    Coupling(MotionStep& x,MotionStep& y,float h):left(x),right(y),coefficient(h){
        if(!x.n||!y.n)return;
        // One swept neighbourhood, examined again on the actual geometry
        // in every substep. A bound alone never conducts or transmits load.
        auto sweep=[](MotionStep& m,int i){
            const auto& c=m.a[i];
            float dt=m.par.dt;
            float reach=extent(m,i);
            float speed=c.v.length()+(c.solid()?local_spin(m.d,c).length()*reach:0.f);
            float acceleration=m.par.gravity.length();
            for(auto& f:m.providers)if(f.gain>0)acceleration+=f.accel;
            return reach+2*dt*(speed+dt*acceleration)+.2f*m.h;
        };
        y.grid.index(y.a,2.3f*y.h);
        auto region=y.grid.footprints(y.a,[&](int i){return sweep(y,i);});
        for(int i=0;i<x.n;++i)for(int j:region.near(x.a[i].p,sweep(x,i))){
            broad.emplace_back(i,j);
            if(x.a[i].solid()&&!y.a[j].solid())reverse.emplace_back(j,i);
            attend(x,i);attend(y,j);
        }
        // Group by receiving liquid sample on either side. Phase
        // membership stays fixed during motion, until heat settlement.
        std::sort(reverse.begin(),reverse.end());
    }
    void exchange(int i,int j,Vec n,float area,float duration){
        if(!(area>1.e-10f&&duration>0))return;
        report.area_dt+=area*duration;
        if(coefficient<=0)return;
        auto& a=left.a[i];auto& b=right.a[j];
        auto& f=left.par;auto& g=right.par;
        double delta=f.temperature(a)-g.temperature(b);
        if(std::abs(delta)<1.e-7)return;
        double equilibrium=HeatTransfer::equilibrium(f,a,g,b);
        if(equilibrium*delta<=0||std::abs(equilibrium)<1)return;
        double amount=area*duration*1.e6*coefficient*delta; // J to microjoules
        double share=std::min(1.,amount/equilibrium);
        if(std::abs(share*equilibrium)<1)return;
        auto reserve=[&](MotionStep& m,int index,Vec axis){
            auto& heat=*m.heat;
            heat.external=true;
            if(heat.local.empty())heat.local.resize(m.n);
            heat.local[index].share+=share;
            auto& c=m.a[index];
            return c.solid()?carrier_axes(m.d,c).local(axis):axis;
        };
        flux.push_back({i,j,share*equilibrium,reserve(left,i,n),reserve(right,j,-n)});
    }
    void settle(){
        for(auto& f:flux){
            auto& a=left.heat->local[f.i];auto& b=right.heat->local[f.j];
            int64_t q=int64_t(f.amount/std::max({1.,a.share,b.share}));
            a.heat-=q;b.heat+=q;
            a.moment+=f.a*float(std::abs(q));b.moment+=f.b*float(std::abs(q));
            report.energy+=q;
        }
    }
    static void intersect(MotionStep& m,int i,Patch& region){
        auto& cell=m.a[i];
        if(!cell.facet){trim_film(m.d,cell,region.rim);return;}
        auto& f=m.facets[cell.facet-1];
        for(int k=0;k<f.shell.count&&region.rim.size()>=3;++k){
            auto face=boundary_at(f,cell,k);
            face.d+=weld_epsilon*.5f;
            clip(region.rim,face);
        }
    }
    // Use the intersection of the actual two profiles. Only tangent
    // contact carries zero heat. Pressure can still act at a corner.
    void solid(int i,int j,float dt){
        const auto& a=left.a[i];const auto& b=right.a[j];
        float margin=.025f*std::min(left.h,right.h)+(a.v-b.v).length()*dt;
        float r=extent(left,i),s=extent(right,j);
        if((a.p-b.p).norm2()>sq(r+s+margin))return;
        // Clip the smaller support first, independently of registry order.
        // Both normal and contact polygon must refer to the same support.
        bool flip=std::array<float,4>{r,a.p.x,a.p.y,a.p.z}>std::array<float,4>{s,b.p.x,b.p.y,b.p.z};
        auto& x=flip?right.d:left.d;
        auto& y=flip?left.d:right.d;
        ContactPair hit;
        if(!close_pair(x,flip?j:i,y,flip?i:j,margin,hit))return;
        Patch section;
        bool patch=pressure_rim(x,y,hit,section);
        if(patch&&hit.gap<=weld_epsilon)exchange(i,j,flip?-hit.n:hit.n,section.area,dt);
        // A body just read back from Jolt has already spent the old
        // interval. A second impulse here would replay the same impact.
        if(left.imported[a.body-1]||right.imported[b.body-1])return;
        auto start=pressure.size();
        if(patch)sample_pressure(pressure,hit,section,std::min(left.h,right.h));
        else pressure.push_back(hit);
        for(auto k=start;k<pressure.size();++k){
            auto& p=pressure[k];
            if(patch)p.area=section.area/float(pressure.size()-start);
            if(flip){std::swap(p.i,p.j);p.n=-p.n;}
        }
    }
    Motion& first(int i){return left.motion[left.slots[left.a[i].body-1]];}
    Motion& second(int j){return right.motion[right.slots[right.a[j].body-1]];}
    // Separate fluid inventories share a pressure boundary. Neither
    // dissolves, appropriates labels, nor borrows the other's motion law.
    // Only an intersecting footprint exchanges heat. The normal impulse
    // removes closing speed and never adds a launch velocity.
    void fluid(int i,int j){
        float dt=std::min(left.travel[i],right.travel[j]);
        if(dt<=0)return;
        auto& a=left.a[i];auto& b=right.a[j];
        if(a.dispersed()&&b.dispersed())return;
        float r=left.par.reach(a),s=right.par.reach(b);
        Vec d=b.p-a.p,velocity=a.v-b.v;
        float length=d.length();
        Vec axis=length>1.e-8f?d/length:velocity.unit();
        float gap=length-r-s;
        if(gap<0){
            float z=length>1.e-8f?.5f*(length+(r*r-s*s)/length):0.f;
            float radius2=length<=std::abs(r-s)?sq(std::min(r,s)):std::max(0.f,r*r-z*z);
            exchange(i,j,axis,pi*radius2,dt);
            float u=float(b.mg)/(a.mg+b.mg);
            left.overlap[i]-=axis*(u*sq(gap));left.depth_sum[i]-=gap;
            right.overlap[j]+=axis*((1-u)*sq(gap));right.depth_sum[j]-=gap;
            report.contacts++;
        }
        float closing=velocity.dot(axis)-std::max(0.f,gap)/dt;
        if(closing<=0)return;
        float x=1.e6f/a.mg,y=1.e6f/b.mg;
        Vec impulse=axis*(closing/(x+y));
        a.v-=impulse*x;b.v+=impulse*y;
        report.take(a.p+axis*r,impulse);
    }
    void prepare(float dt){
        if(broad.empty())return;
        pressure.clear();
        for(auto [i,j]:broad){
            if(left.a[i].solid()&&right.a[j].solid())solid(i,j,dt);
            else if(!left.a[i].solid()&&!right.a[j].solid())fluid(i,j);
        }
        if(!left.all_solid)wet_side(left,right,broad,dt,false);
        if(!reverse.empty())wet_side(right,left,reverse,dt,true);
    }
    void wet_side(MotionStep& liquid,MotionStep& host_step,const Pairs& pairs,float dt,bool flipped){
        wet.clear();
        list.assign(host_step.n,-1);
        int last=-1,selected=-1;
        WetContact best{};
        auto accept=[&](){
            if(selected<0)return;
            auto& c=liquid.a[last];auto& host=host_step.a[selected];
            int id=host.body-1;
            float gap=best.gap-.43f*liquid.h*liquid.diameter[last];
            if(gap<0){
                liquid.overlap[last]+=best.normal*sq(gap);
                liquid.depth_sum[last]-=gap;
            }
            float radius=std::sqrt(std::max(0.f,sq(liquid.par.reach(c))-sq(std::max(0.f,best.gap))));
            Vec p=c.p-best.normal*best.gap;
            if(radius>0){
                // Clip the finite wet circle to the measured face. A
                // droplet straddling two cells has one wetted footprint.
                Patch q;Vec u=orthogonal(best.normal)*radius,v=best.normal.cross(u);
                for(auto xy:rim_circle)q.rim.push_back(p+u*xy[0]+v*xy[1]);
                intersect(host_step,selected,q);
                if(q.measure()){
                    if(flipped)exchange(selected,last,best.normal,q.area,liquid.travel[last]);
                    else exchange(last,selected,-best.normal,q.area,liquid.travel[last]);
                    radius=std::sqrt(q.area/pi);
                }else radius=0;
            }
            wet.push_back({selected,last,best.normal,gap/dt,radius,list[id]});
            list[id]=int(wet.size())-1;
            if(gap<=weld_epsilon)report.contacts++;
        };
        for(auto [i,j]:pairs){
            if(liquid.a[i].solid()||!host_step.a[j].solid())continue;
            if(liquid.travel[i]<=0)continue;
            if(last!=i){accept();last=i;selected=-1;}
            float reach=liquid.par.reach(liquid.a[i])+.69f*liquid.h;
            auto hit=wet_contact(host_step.d,host_step.a[j],liquid.a[i].p,reach);
            if(hit.gap>reach||(selected>=0&&hit.gap>=best.gap))continue;
            selected=j;best=hit;
        }
        accept();
        if(wet.empty())return;
        ExchangeReadout forces;
        for(auto& m:host_step.motion){
            int id=host_step.a[m.first].body-1;
            if(list[id]>=0)Groups::wet(liquid.d,host_step.structure,id,dt,wet,list,
                host_step.travel,liquid.travel,m.com,m.mass,m.inv,m.v,m.spin,&forces);
        }
        report.impulse+=flipped?-forces.impulse:forces.impulse;
        report.moment+=flipped?-forces.moment:forces.moment;
        report.total_ns+=forces.total_ns;
    }
    // A whole footprint meets at once. Project the area-weighted closing
    // mode first, then solve the remaining local constraints. This gives a
    // broad face a distributed reaction instead of letting the first corner
    // absorb the blow. Denominator = inverse effective mass of this mode,
    // including the two angular terms. A point or an edge needs no seed.
    void match_faces(float dt){
        auto group=[&](const ContactPair& p){
            return std::make_pair(left.a[p.i].body,right.a[p.j].body);
        };
        std::sort(pressure.begin(),pressure.end(),[&](const auto& a,const auto& b){
            if(group(a)!=group(b))return group(a)<group(b);
            auto p=a.position,q=b.position;
            return std::array<float,4>{p.x,p.y,p.z,a.gap}<std::array<float,4>{q.x,q.y,q.z,b.gap};
        });
        for(size_t k=0,end;k<pressure.size();k=end){
            auto& p=pressure[k];
            auto& a=first(p.i);auto& b=second(p.j);
            Vec force,tx,ty;
            float norm=0,speed=0;
            for(end=k;end<pressure.size()&&group(pressure[end])==group(p);++end){
                auto& hit=pressure[end];
                Vec r=hit.position;
                hit.closing=std::max(0.f,hit.n.dot(a.at(r)-b.at(r))-std::max(0.f,hit.gap)/dt);
                float w=hit.area*hit.closing;
                Vec n=hit.n*w;
                norm+=w;speed+=w*hit.closing;
                force+=n;tx+=(r-a.com).cross(n);ty+=(r-b.com).cross(n);
            }
            if(end-k<2||norm<=0||force.norm2()<.5f*sq(norm))continue;
            float mass=force.norm2()*(1.f/a.mass+1.f/b.mass);
            float spin=a.inv.world(tx).dot(tx)+b.inv.world(ty).dot(ty);
            float scale=speed/(mass+spin);
            if(!std::isfinite(scale))continue;
            for(size_t i=k;i<end;++i){
                auto& hit=pressure[i];
                hit.joint=(hit.area*hit.closing)*scale;
                Vec j=hit.n*hit.joint;
                a.apply(hit.position,-j);b.apply(hit.position,j);
            }
        }
    }
    void solve(int pass,float dt){
        if(!pass&&!pressure.empty())match_faces(dt);
        for(int k=0;k<int(pressure.size());++k){
            auto& hit=pressure[pass%2?pressure.size()-1-k:k];
            auto& x=first(hit.i);auto& y=second(hit.j);
            project_pressure(hit,x,y,dt,false);
            project_friction(hit,x,y,std::sqrt(left.structure.friction*right.structure.friction));
            project_gap(hit,x,y,std::min(left.h,right.h));
        }
    }
    void finish(){
        for(auto& hit:pressure)if(hit.joint>0){
            auto& x=first(hit.i);auto& y=second(hit.j);
            Vec p=hit.position;
            Vec j=hit.n*hit.joint+hit.shear;
            float work=.5f*hit.joint*hit.closing;
            float fraction=y.mass/(x.mass+y.mass);
            left.structure.record(hit.i,p,-j,work*fraction);
            right.structure.record(hit.j,p,j,work*(1-fraction));
            Vec relative=y.at(p)-x.at(p);
            Vec slip=relative-hit.n*relative.dot(hit.n);
            float load=hit.joint,shear=hit.shear.length(),rub=std::max(0.f,-slip.dot(hit.shear));
            // Split the observation, just like the measured contact work.
            // Neither side can publish both halves as an independent hit.
            left.d.observe(hit.i,p,-hit.n,-slip,load*fraction,shear*fraction,work*fraction,rub*fraction,2);
            right.d.observe(hit.j,p,hit.n,slip,load*(1-fraction),shear*(1-fraction),work*(1-fraction),rub*(1-fraction),2);
            left.structure.flags[left.a[hit.i].body-1]|=LOADED;
            right.structure.flags[right.a[hit.j].body-1]|=LOADED;
            report.take(p,j);report.contacts++;
        }
    }
};

// Revisit unilateral supports after an incoming pressure impulse. Never
// replay the approach speed, the rider load or a cohesive anchor budget.
static void restrain(MotionStep& m,int pass){
    auto& table=m.structure.bearings;
    for(int k=0;k<int(table.size());++k){
        auto& b=table[pass%2?table.size()-1-k:k];
        int id=m.a[b.cell].body-1;
        auto& body=m.motion[m.slots[id]];
        float overlap=-b.separation-.000015f-b.normal.dot(body.correction);
        if(overlap>0)body.correction+=b.normal*overlap;
        float limit=std::max(0.f,-body.at(b.point).dot(b.normal)-b.freedom);
        if(limit<=0)continue;
        Vec impulse=b.normal*(limit/b.inverse_mass);
        body.apply(b.point,impulse);
        m.structure.record(b.cell,b.point,impulse);
        m.d.observe(b.cell,b.point-b.normal*b.separation,b.normal,{},impulse.length(),0,0,0,b.bed?0:1);
    }
}
static void advance_together(vector<std::unique_ptr<MotionStep>>& steps,const vector<float>& rates,
        vector<Coupling>& contacts){
    int divisions=2;const float frame=steps.front()->par.dt;
    for(size_t j=0;j<steps.size();++j){
        auto& m=*steps[j];
        check(m.structure.enabled&&frame==m.par.dt);
        divisions=std::max(divisions,m.steps);
        m.slots.assign(m.n,-1);
        m.imported.assign(m.n,0);
        for(auto& c:m.a)if(c.solid()&&c.delay>0)m.imported[c.body-1]=1;
        for(size_t i=0;i<j;i++){
            float h=rates[i]>0&&rates[j]>0?1.f/(1.f/rates[i]+1.f/rates[j]):0.f;
            contacts.emplace_back(*steps[i],m,h);
        }
    }
    float dt=frame/divisions;
    for(int sub=0;sub<divisions;++sub){
        for(auto& step:steps){
            auto& m=*step;
            m.steps=divisions;
            m.structure.bearings.clear();
            m.predict(sub,dt);
            for(int k=0;k<int(m.motion.size());++k)m.slots[m.a[m.motion[k].first].body-1]=k;
        }
        for(auto& edge:contacts)edge.prepare(dt);
        for(int pass=0;pass<8;++pass){
            for(auto& edge:contacts)edge.solve(pass,dt);
            for(auto& m:steps)restrain(*m,pass);
        }
        for(auto& edge:contacts)edge.finish();
        for(auto& m:steps)m->drift(sub,dt);
    }
    for(auto& edge:contacts)edge.settle();
    for(auto& m:steps)m->finish();
}
}

namespace matter {
// The same owners hold both halves of each proposal until the ledger
// has validated the complete set. No raw address is exposed to scripts.
// The members are retained by the caller's Array throughout the call.
// The air owns both sides of the swap. A change of coordinating
// material never discards the atmosphere or a preallocated work buffer.
// A rejected proposal cannot become the next step's input.
static void propose(Resident& receiver,Resident& owner,const vector<std::unique_ptr<MotionStep>>& steps,Reader& input){
    receiver.proposal=owner.spare?std::move(owner.spare):std::make_shared<ReactingAir>();
    receiver.proposal->advance(*owner.air,steps,input,receiver.reactions,owner.gas.get());
}
static void accept_gas(Resident& receiver,Resident& owner){
    owner.spare=std::move(owner.gas);
    owner.gas=std::move(receiver.proposal);
    owner.gas->buoyancy(*owner.air);
}
Bytes together(const vector<Resident*>& owners,const uint8_t* command,size_t bytes){
    Reader input{command,bytes};
    int op=input.integer(35);
    int count=input.integer(17);
    for(size_t i=0;i<owners.size();++i)for(size_t j=0;j<i;++j)check(owners[i]!=owners[j]);
    // An air volume needs no dummy material to host reactions. Stage
    // exactly the same proposal and defer its recoil until acceptance.
    if(op==34||op==35){
        check(owners.size()==1&&count==0&&owners.front()->air);
        auto& owner=*owners.front();auto& a=*owner.air;
        auto* gas=owner.gas.get();
        if(op==34){
            int kind=input.integer(phenomena::Excess);
            Vec focus=input.vec();
            check(!input.left&&focus.abs().high()<1.e6f);
            return phenomena::inspect(a,gas,a.phenomena.layers[kind],kind,focus);
        }
        check(!input.left);
        return a.phenomena.receipt(a.generation,gas&&gas->generation==a.generation?&gas->shares:nullptr);
    }
    if(op==32||op==33){
        check(owners.size()==1&&count==0&&owners.front()->air);
        auto& o=*owners.front();auto& medium=*o.air;
        if(op==32){
            o.reactions.clear();
            propose(o,o,{},input);
            Bytes out;o.proposal->receipt(out);return out;
        }
        check(!input.left&&o.proposal&&o.proposal->generation==medium.generation);
        for(auto& j:o.reactions)medium.react(j);
        o.reactions.clear();accept_gas(o,o);
        return {1};
    }
    if(op==31){
        check(owners.size()==1&&count==0&&owners.front()->air&&owners.front()->gas);
        return owners.front()->gas->observe(*owners.front()->air,input);
    }
    if(op==28){
        auto& air=owners.front()->air;
        check(air&&count==int(owners.size())-1);
        return air->step(input,air_boundaries(*air,owners));
    }
    Air* air=op>=29?owners.back()->air.get():nullptr;
    check((op<29||air)&&count==int(owners.size())-int(air!=nullptr)&&count>=(air?1:2));
    if(op==27||op==30){
        auto set=owners.front()->joint;
        check(set&&*set==count);
        if(air)check(owners.front()->air_generation==air->generation);
        else check(!owners.front()->air_generation);
        for(int i=0;i<count;++i){
            auto& owner=*owners[i];
            check(owner.joint==set&&owner.slot==i&&owner.trial&&owner.pending&&owner.pending==input.real());
        }
        check(!input.left);
        if(air){
            for(auto& t:owners.front()->reactions)air->react(t);
            owners.front()->reactions.clear();
            if(owners.front()->proposal)accept_gas(*owners.front(),*owners.back());
            owners.front()->air_generation=0;
        }
        for(int i=0;i<count;i++){
            auto* owner=owners[i];
            owner->live.swap(owner->trial);
            owner->pending=0;owner->joint.reset();
        }
        return {1};
    }
    check(op==26||op==29);
    auto* coordinator=owners.front();
    coordinator->reactions.clear();
    coordinator->proposal.reset();
    coordinator->air_generation=air?air->generation:0;
    check(!air||air->generation);
    vector<std::unique_ptr<MotionStep>> steps;
    vector<float> rates;
    for(int k=0;k<count;k++){
        auto* owner=owners[k];
        owner->pending=0;owner->joint.reset();owner->offered.clear();
        auto rate=float(input.real());
        check(rate>=0&&rate<=1.e9f);
        rates.push_back(rate);
        size_t span=size_t(input.integer(1000000))*8;
        check(input.left>=span);
        Reader r{input.p,span};
        input.left-=span;input.p+=span;
        check(r.integer(2)==2);
        Params p(r);
        if(!owner->trial)owner->trial=std::make_unique<Domain>(p,nullptr,0);
        owner->trial->stage(p,owner->live.get());
        steps.push_back(std::make_unique<MotionStep>(*owner->trial,r));
        check(!r.left);
    }
    if(air&&input.left)propose(*coordinator,*owners.back(),steps,input);
    check(!input.left);
    vector<AirContact> atmosphere;
    if(air)for(auto& m:steps)atmosphere.push_back(wind_contact(*air,*m,coordinator->reactions));
    vector<Coupling> edges;
    advance_together(steps,rates,edges);
    if(air)for(int k=0;k<count;k++)separate_liquid(*steps[k],atmosphere[k]);
    Bytes out;
    for(int k=0;k<count;k++){
        auto* owner=owners[k];
        if(coordinator->proposal)coordinator->proposal->settle_vapour(*air,*owner->trial,k);
        uint64_t ticket=next_ticket();
        auto v=owner->trial->save(ticket);
        if(coordinator->proposal&&coordinator->proposal->vapours[k].latent)
            append_vapour(v,coordinator->proposal->vapours[k]);
        owner->pending=ticket;
        emit(out,uint32_t(v.size()));
        out.insert(out.end(),v.begin(),v.end());
    }
    for(auto& edge:edges){
        auto& r=edge.report;
        emit(out,r.contacts);emit(out,r.energy);
        emit(out,r.impulse);emit(out,r.moment);
        emit(out,r.total_ns);emit(out,r.area_dt);
    }
    for(auto& contact:atmosphere)contact.write(out);
    if(coordinator->proposal)coordinator->proposal->receipt(out);
    auto set=std::make_shared<int>(count);
    for(int i=0;i<count;++i){
        auto& owner=*owners[i];
        owner.joint=set;owner.slot=i;
    }
    return out;
}
}
