#pragma once
#include "cells.hpp"
#include "mechanics.hpp"
#include "material_span.hpp"
#include "grain_contact.hpp"
#include "wet_contact.hpp"
#include "section_contact.hpp"
#include <unordered_map>

namespace matter {
// The packed form of FluidInfluence. All providers see one free velocity,
// are limited independently, and only their sum is applied to the cells.
struct Drive: Region {
    Mechanical load;
    MaterialSpan span_filter;
    uint32_t component=0;
    int action,phase,mode;
    Vec linear,spin,dir,slip;
    Basis end_frame;
    Vec mean;
    float observed=0;
    float accel,force,speed,response,reach,gain,selection_reach;
    uint32_t memory,selection;
    explicit Drive(Reader& r) {
        action=r.integer(4);phase=r.integer(2);mode=r.integer(6);
        if(action==4){
            load.read(r);
            check(mode<=1);
            if(mode){
                span_filter.phase=phase;
                span_filter.read(r);
            }else check(!phase);
            gain=1;accel=load.accel;force=load.force;memory=selection=0;
            speed=response=reach=selection_reach=0;
            return;
        }
        read_region(r);linear=r.vec();spin=r.vec();dir=r.vec();slip=r.vec();
        end_frame=frame;
        accel=r.real();force=r.real();speed=r.real();response=r.real();reach=r.real();gain=r.real();
        memory=uint32_t(r.real());selection=uint32_t(r.real());selection_reach=r.real();
        check(accel>=0&&force>=0&&gain>=0&&gain<=1&&half.x>0&&half.y>0&&half.z>0);
    }
    // Use the actual swept pose for the normal and the angular velocity.
    // Evaluate once per substep, never once per cell.
    void at(float remaining){
        float rate=spin.length();
        if(rate<1.e-6f)return;
        Vec axis=spin/rate;
        float c=std::cos(rate*remaining),s=std::sin(rate*remaining);
        auto rotate=[&](Vec v){return v*c-axis.cross(v)*s+axis*((1-c)*v.dot(axis));};
        frame={rotate(end_frame.x),rotate(end_frame.y),rotate(end_frame.z)};
    }
    bool member(const Cell& c)const{
        // The captured identity travels with mass. A phase predicate is
        // separate and is evaluated anew after each split, in both the
        // custody query and the paid impulse.
        if(action==4&&mode)return span_filter.eligible(c,component)&&
            (c.p-load.focus).norm2()<=sq(load.extent);
        if(phase&&c.solid()!=(phase==2))return false;
        return !selection||((c.material_mask&selection)&&(c.p-center).norm2()<=sq(selection_reach));
    }
    bool reaches(const Cell& c,float dt)const{
        if(!member(c)||gain<=0||force<=0||accel<=0)return false;
        if(action==4)return load.covers(c.p);
        auto hit=sample(frame.local(c.p-center));
        if(!hit.valid)return false;
        float margin=linear.length()*dt;
        if(action<2)return shape==Plane||hit.distance<=margin;
        if(action==3)return mode?hit.distance>=-margin:hit.distance<=margin;
        return hit.distance<=reach+margin;
    }
    Vec impulse(Cell& a,Vec free,const Params& par,float dt,float remaining){
        if(!member(a))return {};
        if(action==4)return load.change(a.p,a.v,par.gravity,dt);
        Vec u=a.p-center+linear*remaining;
        Vec q=frame.local(u);
        const auto hit=sample(q);
        bool inside=hit.valid&&(shape==Plane||hit.distance<=0);
        if(action==1)return inside?(-par.gravity*dt).limit(accel*dt):Vec{};
        if(action==0){
            if(!inside)return {};
            float bias=mode==1?std::tanh(q.dot(dir)/par.h):1.f;
            if(mode==2){
                auto window=[](float u){return 1-fade(0,1,std::abs(u));};
                bias=shape==Path||shape==Cylinder?window(1+hit.distance/half.x):shape==Sphere?window(q.length()/half.x):
                    window(q.x/half.x)*window(q.y/half.y)*window(q.z/half.z);
            }
            return frame.world(dir)*(bias*accel*dt);
        }
        Vec rel=free-linear-spin.cross(u);
        if(action==2&&mode==6){
            // Apply a bounded torque only. Inflow, gravity, pressure and
            // any independent boundary determine the radius and axial flow.
            float r=std::hypot(q.x,q.z);
            if(r<1.e-6f||hit.distance>reach)return {};
            Vec tangent=frame.world({q.z/r,0,-q.x/r});
            float x=r/half.x;
            float target=speed*2*x/(1+x*x);
            float w=1-fade(0,reach,std::max(0.f,hit.distance));
            float kick=(target-rel.dot(tangent))*(1-std::exp(-dt/response))*w;
            float limit=std::min(accel,speed/response)*dt;
            return tangent*std::clamp(kick,-limit,limit);
        }
        if(action==2&&mode==3){
            // Finite angular guide around the local Z axis. No radius
            // projection and no prescribed path. Full speed is a ceiling.
            float radial=std::sqrt(q.x*q.x+q.y*q.y);
            float z=std::abs(q.z);
            float radius=half.x;
            if(radial>radius+reach||z>reach)return {};
            Vec n=(frame.x*q.x+frame.y*q.y)/std::max(.04f*radius,radial);
            Vec tangent=frame.z.cross(n);
            float weight=1.f-fade(.35f*reach,reach,z);
            float speed_t=speed*(.48f+.52f*weight)*std::min(1.f,radial/radius);
            // Bend with the current angular momentum. A broad radial
            // gradient keeps nearby flow entrained without prescribing a
            // path or resetting its position.
            float turn=std::clamp(rel.dot(tangent),0.f,speed_t);
            float radial_speed=.31f*(radius-radial)/response-.69f*response*turn*turn/std::max(radius*.1f,radial);
            Vec target=tangent*speed_t+n*radial_speed;
            float s=(1-std::exp(-dt/response))*weight*(1-fade(.5f*reach,reach,radial-radius));
            return ((target.limit(speed)-rel)*s).limit(std::min(accel,speed/response)*dt);
        }
        if(!hit.valid){a.contact_bits&=~memory;return {};}
        float d=hit.distance;
        Vec n=frame.world(hit.normal);
        if(action==2&&mode==5){
            if(d>reach)return {};
            // An open streamline ends at its exit plane. The round cap is
            // still part of the region for a separately purchased boundary.
            if(hit.beyond>0||(shape==Cylinder&&q.y>half.y))return {};
            Vec tangent=frame.world(hit.tangent);
            // A free jet has a faster core. Fall off over the full
            // support of the field, with no hard wall at the guide radius.
            float lateral=shape==Cylinder?std::hypot(q.x,q.z):half.x+d;
            float profile=1-sq(sat(lateral/(half.x+reach)));
            float weight=1-fade(.5f*reach,reach,std::max(0.f,d));
            // Drive the streamwise component. Only the lateral motion
            // escaping the core needs strong steering. Damping the entire
            // velocity towards one vector erased every competing torque.
            float axial=rel.dot(tangent);
            Vec crossflow=rel-tangent*axial;
            float edge=fade(.36f,1.08f,lateral/half.x);
            // A broad guide on a tight bend cannot carry the whole
            // lateral velocity safely: neighbouring tangents diverge
            // across its reach. Recover full steering progressively.
            float bend=fade(0.f,.5f,hit.curvature.length()*(half.x+reach));
            float drag=.14f+.33f*edge;
            Vec change=tangent*(speed*profile-axial)-crossflow*(drag+(1-drag)*bend);
            change-=n*(std::min(speed,std::max(0.f,d)/response)
                +.52f*(1-bend)*edge*std::max(0.f,crossflow.dot(n)));
            float forward=std::max(0.f,axial);
            Vec turn=frame.world(hit.curvature)*sq(forward);
            Vec impulse=change*(1-std::exp(-dt/response))+turn*dt;
            return impulse.limit(std::min(accel,speed/response)*dt)*weight;
        }
        if(action==2&&mode==4){
            float gate=1-fade(0,reach,std::max(0.f,d));
            float amount=(1-std::exp(-dt/response))*gate;
            float share=a.mg*gate;
            observed+=share;mean+=rel*share;
            return (-(rel+slip*(.25f/response))*amount).limit(std::min(accel,speed/response)*dt);
        }
        if(action==3){
            if(mode){n=-n;d=-d;}
            if(d>=0)a.contact_bits|=memory;
            else if(!(a.contact_bits&memory)||d<-.75f*par.h){a.contact_bits&=~memory;return {};}
            float allowable=d>0?std::min(d/dt,std::sqrt(2*accel*gain*d)):std::max(-1.4f,.19f*d/dt);
            return n*std::clamp(-rel.dot(n)-allowable,0.f,accel*dt);
        }
        if(shape==2){if(d<0)n=-n;d=std::abs(d);}
        if(std::abs(d)>reach||(mode!=1&&d<=0))return {};
        float inward=mode==1?0:std::min(speed,d/response);
        Vec change=mode==2?(-n*inward-rel):n*(-inward-rel.dot(n));
        return (change*(1-std::exp(-dt/response))).limit(std::min(accel,speed/response)*dt);
    }
};

struct InterfaceContact {
    int ice,liquid;
    Vec normal;
    float allowed;
    float wet_radius=0;
    int next=-1;
};

// Use material identities to revisit the committed contacts. Temporary
// array offsets cannot survive refinement, melt or a packed-row erase.
template<class Visit> static void each_joint(const Domain& d,Visit visit){
    if(d.joint_edges.empty())return;
    if(d.next_id<=d.a.size()*8+1024){
        vector<int> table(d.next_id,-1);
        for(int i=0;i<int(d.a.size());++i)if(d.a[i].solid()){
            check(d.a[i].uid<table.size());
            table[d.a[i].uid]=i;
        }
        for(uint64_t key:d.joint_edges){
            uint32_t a=key>>32,b=key;
            if(a<table.size()&&b<table.size()&&table[a]>=0&&table[b]>=0)visit(table[a],table[b]);
        }
        return;
    }
    std::unordered_map<uint32_t,int> at;
    at.reserve(d.a.size());
    for(int i=0;i<int(d.a.size());++i)if(d.a[i].solid())at.emplace(d.a[i].uid,i);
    for(uint64_t key:d.joint_edges){
        auto a=at.find(uint32_t(key>>32)),b=at.find(uint32_t(key));
        if(a!=at.end()&&b!=at.end())visit(a->second,b->second);
    }
}
static bool section_at(const Domain& d,int i,int j,Patch& patch){
    auto& a=d.a;
    if(a[j].uid<a[i].uid)std::swap(i,j);
    if(!a[i].facet&&!a[j].facet)return common_section(d,i,j,patch);
    if(!a[i].facet)std::swap(i,j);
    auto& f=d.facets[a[i].facet-1];
    if(a[j].facet)return shared_face(a[i],f,a[j],d.facets[a[j].facet-1],patch);
    return film_section(a[i],f,a[j],d,patch);
}

// Membership and traction share one set of positive witnesses. A rigid
// move does not change the cross-section. Reclip changed volumes, then
// look for new contacts only at a new deposit or an advancing boundary.
template<typename Join>
static void material_connections(Domain& d,Join join){
    const auto& a=d.a;const auto& par=d.par;
    vector<bool> adding(a.size()),edited(a.size());
    bool supply=false;
    for(int i=0;i<int(a.size());++i)if(a[i].solid()){
        const auto& c=a[i];
        adding[i]=!c.body||c.grew()||(c.facet&&d.facets[c.facet-1].prior.count);
        edited[i]=adding[i]||c.facet||(c.motion&Cell::reshaped);
        supply|=adding[i];
    }
    Patch patch;
    each_joint(d,[&](int i,int j){
        if(d.cut(a[i],a[j]))return;
        if(edited[i]||edited[j]){
            patch.rim.clear();
            if(!section_at(d,i,j,patch))return;
        }
        join(i,j);
    });
    if(!supply)return;
    auto advancing_face=[&](const Cell& c,const Patch& patch){
        if(c.facet)return new_section(patch,d.facets[c.facet-1],c);
        if(!c.grew())return false;
        // Do not let growth on the back activate the front. A face
        // straddling unrelated old material is not a full new bond.
        float half=.5f*par.depth(c);
        bool plus=c.cap_plus>0,minus=c.cap_minus>0;
        for(Vec p:patch.rim){
            float t=(p-c.p).dot(c.normal);
            plus&=t>=half-c.cap_plus-weld_epsilon;
            minus&=t<=-half+c.cap_minus+weld_epsilon;
        }
        return plus||minus;
    };
    auto meet=[&](int i,int j){
        const Cell& x=a[i];const Cell& y=a[j];
        if(d.cut(x,y))return;
        bool forming=!x.body||!y.body;
        if(!forming&&!d.open(x,y))return;
        patch.rim.clear();
        if(!section_at(d,i,j,patch))return;
        if(forming||advancing_face(x,patch)||advancing_face(y,patch))join(i,j);
    };
    d.grid.visit<Grid::Join>(a,2.15f*par.h,[&](int i,int j,Vec off,float d2){
        if((adding[i]||adding[j])&&d.reaches(a[i],a[j],off,d2))meet(i,j);
    });
    if(d.facets.empty())return;
    auto span=[&](const Cell& c){
        return c.facet?d.facets[c.facet-1].shell.radius+weld_epsilon:
            par.reach(c)+.5f*par.depth(c)+weld_epsilon;
    };
    auto coverage=d.grid.footprints(a,[&](int j){return a[j].solid()?span(a[j]):-1.f;});
    for(int i=0;i<int(a.size());++i)if(a[i].facet){
        const auto& x=a[i];const auto& f=d.facets[x.facet-1];
        for(int j:coverage.near(x.p,f.shell.radius)){
            const auto& y=a[j];
            if(!y.solid()||(y.facet&&j<=i)||(!adding[i]&&!adding[j]))continue;
            if((x.p-y.p).norm2()>sq(f.shell.radius+span(y)))continue;
            meet(i,j);
        }
    }
}

// Frozen regions are temporary rigid groups. The graph is formed in
// material space. A gap stays open until new mass actually spans it.
struct ExchangeReadout {
    Vec impulse,moment;
    double total_ns=0,area_dt=0;
    int64_t energy=0;
    uint32_t contacts=0;
    void take(Vec p,Vec j){
        impulse+=j;moment+=p.cross(j);total_ns+=j.length();
    }
};
struct Groups {
    vector<int> parent,head,next;
    int count=0;
    int root(int i) {
        int k=i;
        while(parent[k]!=k)k=parent[k];
        while(i!=k){int t=parent[i];parent[i]=k;i=t;}
        return k;
    }
    void build(Domain& d) {
        count=0; // Motion and a subsequent phase transfer can both require a fresh graph.
        auto& a=d.a;
        parent.resize(a.size());next.assign(a.size(),-1);head.assign(a.size(),-1);
        int solid=0;
        for(int i=0;i<int(a.size());++i){parent[i]=i;solid+=a[i].solid();}
        bool changed=d.dirty;
        d.dirty=false;
        if(!solid){d.joint_edges.clear();d.open_edges.clear();d.seams.clear();d.indexed=0;return;}
        vector<uint64_t> bonds;
        for(auto& c:a)if(c.solid()&&!c.uid)c.uid=d.next_id++;
        auto region=[](const Cell& c)->uint64_t{
            return c.body?(uint64_t(c.body)<<32)|c.cohort:0;
        };
        auto join=[&](int i,int j){
            bonds.push_back(Domain::pair_key(a[i].uid,a[j].uid));
            int r=root(i),s=root(j);
            if(r!=s)parent[std::max(r,s)]=std::min(r,s);
        };
        if(changed){
            bonds.reserve(d.joint_edges.size());
            material_connections(d,join);
            for(auto& f:d.facets)f.prior.count=0;
            for(auto& c:a){c.cap_plus=c.cap_minus=0;c.motion&=~Cell::reshaped;}
            // Keep the tributary regions of a merger separate during
            // section reduction, even if the new bridge is very small.
            vector<uint64_t> first(a.size());
            vector<bool> mixed(a.size()),merging(a.size());
            for(int i=0;i<int(a.size());i++)if(a[i].solid()){
                if(!a[i].body)continue;
                int k=root(i);
                auto part=region(a[i]);
                if(!first[k])first[k]=part;
                if(first[k]!=part)mixed[k]=true;
                if((first[k]>>32)!=a[i].body)merging[k]=true;
            }
            std::map<std::pair<int,uint64_t>,uint32_t> ids;
            for(int i=0;i<int(a.size());i++)if(a[i].solid()){
                int k=root(i);
                // A single advancing front has one uncommitted region.
                // Partition the former hosts on a *merger*, not at every
                // supply tick. The individual contacts stay explicit.
                if(!a[i].body||!mixed[k]){a[i].cohort=0;continue;}
                if(!merging[k])continue;
                auto& id=ids[{k,region(a[i])}];
                if(!id)id=a[i].uid;
                a[i].cohort=id;
            }
            // Report release only where the new graph actually splits
            // the previous owner. A crack across one route can be internal.
            std::map<uint32_t,int> roots;
            for(int i=0;i<int(a.size());++i)if(a[i].solid()&&(a[i].motion&FISSURED)){
                auto [it,inserted]=roots.emplace(a[i].body,root(i));
                if(!inserted&&it->second!=root(i))it->second=-1;
            }
            if(!roots.empty())for(auto& x:a)if(x.solid()&&(x.motion&FISSURED)&&roots.at(x.body)<0)
                x.motion=(x.motion&~FISSURED)|PARTED;
            d.joint_edges.swap(bonds);
            std::sort(d.joint_edges.begin(),d.joint_edges.end());
            if(!d.open_edges.empty()||!d.seams.empty()){
                std::unordered_map<uint32_t,int> alive;
                for(auto& x:a)if(x.solid())alive.emplace(x.uid,1);
                auto retired=[&](uint64_t edge){
                    return !alive.count(uint32_t(edge>>32))||!alive.count(uint32_t(edge));
                };
                auto& broken=d.open_edges;
                broken.erase(std::remove_if(broken.begin(),broken.end(),retired),broken.end());
                auto gone=[&](const Seam& s){
                    bool first=alive.count(uint32_t(s.key>>32)),second=alive.count(uint32_t(s.key));
                    return s.face?(!first&&!second):(!first||!second);
                };
                d.seams.erase(std::remove_if(d.seams.begin(),d.seams.end(),gone),d.seams.end());
                d.indexed=0;
            }
        }
        for(int i=0;i<int(a.size());++i)if(a[i].solid()){
            int k=changed?root(i):int(a[i].body)-1;
            check(k>=0&&k<int(a.size()));
            if(head[k]<0)++count;
            next[i]=head[k];head[k]=i;
            a[i].body=k+1;
        }
    }
    static void wet(Domain& liquid,Structure& structure,int id,float dt,
            vector<InterfaceContact>& contacts,const vector<int>& list,
            const vector<float>& duration,const vector<float>& travel,
            Vec com,float mass,Basis inv,Vec& v,Vec& spin,ExchangeReadout* report=nullptr){
        const auto& par=liquid.par;
        // The mass reacting to a liquid contact is the local rigid
        // island, not a fraction of a milligram on its growing skin.
        // Effective inverse mass includes angular motion at the contact.
        int start=list[id];
        for(int it=0;it<2;it++)for(int k=start;k>=0;k=contacts[k].next){
            auto& hit=contacts[k];
            Cell& l=liquid.a[hit.liquid];
            Vec arm=l.p-com;
            Vec torque=arm.cross(hit.normal);
            // A finite liquid footprint may already overlap several
            // faces of a fresh layer. Only further approach can do
            // mechanical work. Existing overlap is resolved below in
            // position space, without assigning a separation speed.
            float excess=(v-l.v).dot(hit.normal)+spin.dot(torque)-std::max(0.f,hit.allowed);
            if(excess<=0)continue;
            Vec dw=inv.world(torque);
            float il=1.e6f/l.mg;
            float j=std::min(.68f*par.h/dt,excess)/(il+1/mass+dw.dot(torque));
            v-=hit.normal*(j/mass);spin-=dw*j;
            l.v+=hit.normal*(j*il);
            if(report)report->take(l.p,-hit.normal*j);
            structure.record(hit.ice,l.p,-hit.normal*j,.5f*j*excess);
            if(structure.enabled)structure.flags[id]|=WET;
        }
        // Use just one wet contact per liquid sample. Every impulse
        // is limited by the relative speed along its own axis. A
        // hard impact can still eject a droplet and the host feels
        // the reaction, including the moment of tangential drag.
        for(int k=start;k>=0;k=contacts[k].next){
            const auto& hit=contacts[k];
            if(hit.wet_radius<=0)continue;
            Cell& l=liquid.a[hit.liquid];
            Vec arm=l.p-com;
            float t=std::min(duration[hit.ice],travel[hit.liquid]);
            auto slip=[&](){return l.v-v-spin.cross(arm);};
            auto damp=[&](Vec axis,float speed,float limit){
                if(speed<1.e-8f)return;
                Vec torque=arm.cross(axis),dw=inv.world(torque);
                float il=1.e6f/l.mg;
                float j=std::min(limit,speed/(il+1/mass+dw.dot(torque)));
                v+=axis*(j/mass);spin+=dw*j;
                l.v-=axis*(j*il);
                if(report)report->take(l.p,axis*j);
                structure.record(hit.ice,l.p,axis*j,.5f*j*speed);
                if(structure.enabled)structure.flags[id]|=WET;
            };
            float separating=slip().dot(hit.normal);
            // A capillary line can hold a small droplet. Its force
            // does not increase in proportion to the mass of a pool.
            float pull=2*pi*hit.wet_radius*par.film_tension*t;
            damp(hit.normal,separating,pull);
            Vec tangent=slip();
            tangent-=hit.normal*tangent.dot(hit.normal);
            float wet=sq(hit.wet_radius/par.reach(l));
            damp(tangent.unit(),tangent.length()*(1-std::exp(-par.film_drag*wet*t)),
                 std::numeric_limits<float>::max());
        }
    }
    void prepare(Domain& d,float dt,vector<InterfaceContact>& contacts,Structure& structure,
            const vector<float>& travel,vector<Motion>& motion,const vector<int>& roots) {
        auto& a=d.a;
        auto intrinsic=[&](const Cell& c){return intrinsic_moment(d,c);};
        vector<int> list(head.size(),-1);
        for(int k=int(contacts.size())-1;k>=0;--k){
            int id=a[contacts[k].ice].body-1;
            contacts[k].next=list[id];list[id]=k;
        }
        motion.clear();
        motion.reserve(count);
        for(int first:roots)if(first>=0){
            int id=a[first].body-1;
            if(structure.enabled&&(structure.flags[id]&LEASED))continue;
            float mass=0,elapsed=0;Vec com,momentum;
            Vec origin=a[first].p;
            for(int j=first;j>=0;j=next[j]){
                const Cell& c=a[j];float m=c.mg*1.e-6f;
                mass+=m;com+=(c.p-origin)*m;momentum+=c.v*m;
                elapsed+=m*(dt-travel[j]);
            }
            com=origin+com/mass;
            Vec v=momentum/mass;
            Tensor moment;Vec angular;
            for(int j=first;j>=0;j=next[j]){
                const Cell& c=a[j];Vec delta=c.p-com;float m=c.mg*1.e-6f;
                moment.add(delta,m,intrinsic(c));
                angular+=(delta.cross(c.v-v)+c.angular)*m;
            }
            Basis inv=moment.inverse();
            Vec spin=inv.world(angular);
            if(!contacts.empty())wet(d,structure,id,dt,contacts,list,travel,travel,com,mass,inv,v,spin);
            Vec correction;
            if(structure.enabled)structure.react(id,first,next,com,mass,inv,dt,v,spin,correction);
            // A transfer changes the momentum owner immediately. A
            // returning body has already drifted this tick. A section
            // joined by new material moves for the mass-weighted time
            // remaining, with one common rotation about its centroid.
            float drift=elapsed>0?std::max(0.f,dt-elapsed/mass):dt;
            motion.push_back({first,com,v,spin,correction,moment,inv,mass,drift});
        }
        if(structure.enabled)active_contacts(structure,motion,dt);
    }
    void drift(Domain& d,float dt,Structure& structure,vector<Motion>& motion){
        auto& a=d.a;
        const auto& par=d.par;
        const Vec up{0,1,0};
        auto intrinsic=[&](const Cell& c){return intrinsic_moment(d,c);};
        auto below=[&](const Cell& c){
            if(c.facet)return d.facets[c.facet-1].support(-up);
            float y=std::min(1.f,std::abs(c.normal.y));
            return .5f*par.depth(c)*y+par.reach(c)*std::sqrt(1-y*y);
        };
        for(auto& state:motion){
            int first=state.first;
            Vec com=state.com,v=state.v,spin=state.spin,correction=state.correction;
            auto& moment=state.moment;
            Basis inv=state.inv;
            float mass=state.mass;
            // Equal and opposite weight has an exact rest solution. Avoid
            // accumulating floating-point rotations in a stationary chart.
            if(v.norm2()==0&&spin.norm2()==0&&correction.norm2()==0){
                for(int j=first;j>=0;j=next[j])a[j].v=a[j].angular={};
                continue;
            }
            // A flat foot can balance a vertical reaction only if the
            // projected centre lies inside the convex hull of its actual
            // contact points. A cantilever, a tilted edge and a body in
            // free fall must still go through the angular impulse solve.
            if(!structure.enabled&&v.y<0&&v.y>=par.gravity.y*dt*1.01f&&v.x*v.x+v.z*v.z<1.e-13f&&spin.norm2()<1.e-11f){
                vector<float> turns;
                auto bearing=[&](Vec q){
                    if(q.y<=par.bed+.000001f)turns.push_back(std::atan2(q.z-com.z,q.x-com.x));
                };
                for(int j=first;j>=0;j=next[j]){
                    const auto& c=a[j];
                    if(c.facet){
                        const auto& f=d.facets[c.facet-1];
                        for(int k=0;k<f.shell.size;k++)bearing(f.vertex(c,k));
                    }else bearing(c.p-up*below(c));
                }
                if(turns.size()>=3){
                    std::sort(turns.begin(),turns.end());
                    float gap=2*pi+turns.front()-turns.back();
                    for(size_t j=1;j<turns.size();++j)gap=std::max(gap,turns[j]-turns[j-1]);
                    if(gap<pi-.00001f){
                        for(int j=first;j>=0;j=next[j])a[j].v=a[j].angular={};
                        continue;
                    }
                }
            }
            float impulse=0;
            auto resolve=[&](Vec arm,float dist){
                Vec torque=arm.cross(up);
                float vy=v.y+spin.dot(torque);
                float violation=std::min(0.f,vy+std::max(0.f,dist)/dt);
                if(violation<0){
                    Vec delta=inv.world(torque);
                    float jn=-violation/(1/mass+torque.dot(delta));
                    v.y+=jn/mass;spin+=delta*jn;impulse+=jn;
                }
            };
            if(!structure.enabled)for(int it=0;it<3;it++)for(int j=first;j>=0;j=next[j]){
                const Cell& c=a[j];
                if(c.facet){
                    const auto& f=d.facets[c.facet-1];
                    for(int k=0;k<f.shell.size;k++){
                        Vec q=f.vertex(c,k);
                        resolve(q-com,q.y-par.bed);
                    }
                }else resolve(c.p-com,c.p.y-par.bed-below(c));
            }
            if(impulse>0){
                // A grazing contact must not damp an entire rotating
                // island as strongly as one bearing its full weight.
                float slip=std::sqrt(sq(v.x)+sq(v.z)+std::max(0.f,spin.dot(moment.apply(spin))/mass));
                float factor=1-std::min(1-std::exp(-par.drag*dt),impulse/(mass*std::max(.0001f,slip)));
                v.x*=factor;v.z*=factor;spin*=factor;
            }
            float speed=spin.length();
            Vec axis=spin/std::max(1.e-12f,speed);
            float s=std::sin(speed*state.drift),c=std::cos(speed*state.drift);
            auto rotate=[&](Vec r){return r*c+axis.cross(r)*s+axis*(axis.dot(r)*(1-c));};
            // After changing orientation the inverse inertia is R I^-1 R^T.
            // The angular momentum in world space stays fixed in free flight.
            Vec L=moment.apply(spin);
            Vec local=L*c-axis.cross(L)*s+axis*(axis.dot(L)*(1-c));
            Vec next_spin=rotate(inv.world(local));
            float push=0;
            for(int j=first;j>=0;j=next[j]){
                Cell& x=a[j];Vec r=rotate(x.p-com);
                x.normal=rotate(x.normal).unit();
                x.tangent=rotate(x.tangent);
                if(x.feed_key){
                    x.feed_origin=com+v*state.drift+correction+rotate(x.feed_origin-com);
                    x.feed_axis=rotate(x.feed_axis);
                }
                if(x.facet){
                    auto& f=d.facets[x.facet-1];
                    f.site=com+v*state.drift+correction+rotate(f.site-com);
                    f.aimed=rotate(f.aimed);
                    f.axes=tangent_basis(x.normal.unit(),rotate(f.axes.x));
                    x.normal=f.axes.y;
                }
                x.angular=next_spin*intrinsic(x);
                x.v=v+next_spin.cross(r);
                x.p=com+v*state.drift+correction+r;
                push=std::max(push,par.bed+below(x)-x.p.y);
            }
            if(push>0)for(int j=first;j>=0;j=next[j]){
                a[j].p.y+=push;
                if(a[j].feed_key)a[j].feed_origin.y+=push;
                if(a[j].facet)d.facets[a[j].facet-1].site.y+=push;
            }
        }
    }
};


}
#include "material_network.hpp"
#include "heat_transfer.hpp"
namespace matter {
// Resolve motion authority after this step's inlet and heat have actually
// selected matter. A stale lease cannot suppress integration of a new
// island. A queued external load follows the surviving motion owner.
static void resolve_motion(Structure& world,const vector<Drive>& providers){
    Domain& d=world.d;
    const float h=d.par.h,dt=d.par.dt;
    vector<int> liquid;
    for(int i=0;i<int(d.a.size());++i)if(!d.a[i].solid())liquid.push_back(i);
    for(auto& g:inventory(d)){
        int id=d.a[g.anchor].body-1;
        Vec low=g.p,high=g.p;
        for(int i:g.members){
            auto& c=d.a[i];
            float radius=c.facet?d.facets[c.facet-1].shell.radius:std::max(.5f*h,d.par.depth(c)*.5f);
            Vec w{radius,radius,radius};
            low=lo(low,c.p-w);high=hi(high,c.p+w);
            for(auto& b:providers)if(b.reaches(c,dt)){world.flags[id]|=GUIDED;break;}
        }
        for(int j:liquid){
            auto& water=d.a[j];
            float margin=1.9f*h+dt*(water.v-g.linear).length();
            if((water.p-high).high()>margin||(low-water.p).high()>margin)continue;
            world.flags[id]|=WET;
            break;
        }
        auto it=world.leases.find(g.key);
        if(it==world.leases.end()||it->second!=g.signature||world.flags[id])continue;
        auto& loads=world.loads[id];
        if(std::any_of(loads.begin(),loads.end(),[](auto& x){return x.owner==Site::MATERIAL;}))continue;
        world.flags[id]|=LEASED;
        // A pending load is applied by the holder after membership is confirmed.
        if(!loads.empty())world.flags[id]|=LOADED;
    }
}

// A compact pressure stencil on the same mass parcels, evaluated at
// quadrature resolution. Inner forces are pair impulses. Collision with a
// frozen patch uses its measured thickness and tangent footprint.
static_assert(point_limit<=65536);
struct Neighbour {uint16_t i,j;Vec n;float r,w;};
// A step belongs to exactly one ledger lot. All lots at a material
// contact first predict their own velocities. Only the finite interface
// solve runs between prediction and drift. No shared cell ids or matter.
struct MotionStep {
    Domain& d;
    const Params& par;
    vector<Cell>& a;
    vector<Crystal>& facets;
    vector<Work>& spent;
    Grid& grid;
    int count=0,n=0,steps=2;
    float h,inv;
    bool adhesion,all_solid;
    vector<Drive> providers;
    vector<Bounds> boxes;
    Groups bodies;
    Structure structure;
    vector<Motion> motion;
    vector<int> slots;
    vector<uint8_t> imported;
    vector<float> weight,pressure,rho,compression,diameter,travel;
    vector<float> projected,gradient2,baseline,gains,depth_sum,wet_reach;
    vector<Vec> dv,free,delta,outward,offers,overlap;
    // A separately measured environmental contact. The structure sees
    // its local force and lever, just as it would see an immersed body.
    struct Aerodynamic {
        Vec j,torque,separation,normal;
        float work=0,extent=0,pressure=0;
        uint32_t uid=0;
    };
    vector<Aerodynamic> atmosphere;
    vector<Neighbour> pairs;
    vector<InterfaceContact> contacts;
    vector<int> closest;
    std::unique_ptr<HeatTransfer> heat;
    explicit MotionStep(Domain& material,Reader& r):d(material),par(d.par),a(d.a),
            facets(d.facets),spent(d.spent),grid(d.grid),h(par.h),inv(1/h),structure(d,boxes){
        count=r.integer(drive_limit);
        uint32_t mask=0;
        for(int f=0;f<count;f++){providers.emplace_back(r);mask|=providers.back().memory;}
        spent.resize(count);
        boxes.resize(r.integer(128));
        for(auto& b:boxes){b.min=r.vec();b.max=r.vec();}
        for(auto& c:a){
            // Existing crystal faces may advance without changing their
            // membership. Such sections are still being formed this step.
            bool growing=c.solid()&&(!c.body||c.grew()||(c.facet&&facets[c.facet-1].prior.count));
            c.motion=(c.motion&Cell::reshaped)|(growing?FRESH:0);
            // Seat the new finite footprint before bonding it. Correcting
            // the entire host instead ratchets an old sheet upwards at every
            // thin deposit on the bed. This move supplies no kinetic energy.
            // The bed belongs to the medium, independently of an external
            // structure record. Do this even without an attached rigid world.
            if(growing&&!c.facet){
                float skin=extent_in(d,c,{0,-1,0});
                float rise=std::max(0.f,par.bed+skin-c.p.y);
                c.p.y+=rise;
                if(c.feed_key)c.feed_origin.y+=rise;
            }
            c.stress=0;
        }
        bodies.build(d);d.islands=bodies.count;
        structure.read(r);
        if(structure.enabled&&d.islands)refine_sections(structure,bodies);
        // Re-evaluate after births, heat, refinement and connectivity.
        // A newly connected piece can carry stress without receiving a
        // direct load. One provider still has exactly one force budget.
        for(int f=0;f<count;f++){
            auto& b=providers[f];
            if(b.action!=4||!b.mode)continue;
            auto scope=b.span_filter.measure(d);
            spent[f].retained_mg=scope.retained;
            spent[f].eligible_mg=scope.eligible;
            spent[f].witness=scope.chart;
            b.component=scope.body;
            if(!scope.eligible){b.gain=0;continue;}
            b.load.centre=scope.centre;
            b.load.velocity=scope.velocity;
            if(scope.chart&&b.load.support==Mechanical::Patch)b.load.site=scope.point;
        }
        if(structure.enabled&&d.islands)resolve_motion(structure,providers);
        n=int(a.size());
        if(!n)return;
        for(auto* v:{&weight,&pressure,&rho,&compression,&diameter,&travel,
                &projected,&gradient2,&baseline,&depth_sum,&wet_reach})v->resize(n);
        for(auto* v:{&dv,&free,&delta,&outward,&overlap})v->resize(n);
        offers.resize(count*n);gains.resize(count);closest.assign(n,-1);
        float max_speed=0;
        for(int i=0;i<n;i++){
            weight[i]=par.units(a[i]);
            diameter[i]=std::cbrt(weight[i]);
            wet_reach[i]=par.reach(a[i]);
            max_speed=std::max(max_speed,a[i].v.norm2());
            a[i].contact_bits&=mask;
        }
        float acoustic=std::max(.42f*par.sound,std::sqrt(max_speed));
        for(auto& b:providers)if(b.gain>0&&b.action==3)
            acoustic=std::max(acoustic,b.linear.length()+b.spin.length()*b.span());
        steps=std::clamp(int(std::ceil(par.dt*acoustic/(.63f*h))),2,24);
        adhesion=par.film_tension>0||par.film_drag>0;
        all_solid=std::all_of(a.begin(),a.end(),[](const Cell& c){return c.solid();});
        heat=std::make_unique<HeatTransfer>(d);
        heat->solid_contacts();
        if(!all_solid)pairs.reserve(n*13);
    }
    // Integrate the shallow pressure over the supported thickness. The
    // free edge has no opposite neighbour so the very same gradient feeds
    // a dry opening. The only persistent state is the original parcel.
    vector<Vec> shallow;
    vector<float> wetting,film_span;
    void bed_pressure(){
        float g=std::max(0.f,-par.gravity.y);
        if(!n||all_solid||!g||!par.film_tension)return;
        float rim=std::sqrt(par.film_tension/(par.rho*g));
        float reach=std::max(2.55f*h,std::min(4.22f*h,29.f*rim));
        float inv2=1/(reach*reach);
        float kernel=7/pi*sq(h)*inv2;
        vector<float> depth(n),active(n),support(n);
        int seated=0;
        for(int i=0;i<n;++i){
            const Cell& c=a[i];
            if(c.solid()||c.dispersed()||c.delay>0)continue;
            float gap=c.p.y-par.bed-.46f*h*diameter[i];
            float near=1-fade(.22f*reach,.67f*reach,gap);
            if(!near)continue;
            active[i]=near*(1-fade(.14f,.83f,std::abs(c.v.y)));
            depth[i]=weight[i]*kernel*active[i];
            support[i]=active[i]*(1-fade(.02f,.15f,gap/reach));
            if(support[i]>0)seated++;
        }
        if(!seated)return;
        shallow.resize(n);
        wetting.resize(n);
        if(heat->wet)film_span.resize(n);
        pairs.clear();
        // Never transmit a surface gradient through a wall. Reject a
        // footprint straddling a box. For ice, use the existing finite
        // contact geometry near either side of a frozen face.
        bool all_liquid=std::none_of(a.begin(),a.end(),[](const Cell& x){return x.solid();});
        Grid::Footprints barriers;
        if(!all_liquid){
            grid.index(a,reach);
            barriers=grid.footprints(a,[&](int j){
                auto& c=a[j];
                if(!c.solid())return -1.f;
                if(c.facet)return facets[c.facet-1].shell.radius;
                return std::hypot(par.reach(c),par.depth(c)*.5f);
            });
        }
        vector<float> contact=support,under(n);
        grid.visit<Grid::Wet>(a,reach,[&](int i,int j,Vec d,float){
            if(!active[i]||!active[j])return;
            Vec p=a[i].p,q=a[j].p;
            for(const auto& box:boxes){
                Vec gap=hi(lo(p,q)-box.max,box.min-hi(p,q));
                if(gap.high()<=0)return;
            }
            if(!all_liquid){
                Vec centre=(p+q)*.5f;
                for(int k:barriers.near(centre,reach*.51f)){
                    Vec closest=p+d*sat((a[k].p-p).dot(d)/std::max(d.norm2(),1.e-12f));
                    if(wet_contact(this->d,a[k],closest,.14f*h).gap<.14f*h)return;
                }
            }
            // A column drains horizontally under its own weight. Give
            // vertical support only where a lower, seated footprint
            // actually overlaps. A neighbour across a gap cannot hold it.
            int upper=p.y>q.y?i:j,lower=upper==i?j:i;
            float gap=std::abs(d.y);
            d.y=0;
            float footprint=d.length();
            float u=footprint/reach,w=1-u;
            float span=h*.5f*(diameter[i]+diameter[j]);
            if(gap<1.5f*span&&footprint<span&&support[lower]>0){
                float seat=fade(.13f,.42f,gap/span)*(1-fade(.91f,1.5f,gap/span));
                under[upper]+=seat*support[lower]*(1-fade(.42f,1.f,footprint/span));
            }
            float link=w*w*w*active[i]*active[j];
            float sample=kernel*link*w*(1+4*u);
            depth[i]+=weight[j]*sample;
            depth[j]+=weight[i]*sample;
            contact[i]=std::max(contact[i],support[j]*w);
            contact[j]=std::max(contact[j],support[i]*w);
            pairs.push_back({uint16_t(i),uint16_t(j),d,0.f,link});
        });
        // Depth integrated pressure g*H²/2 with a finite retaining rim.
        // Use both ends at the same time and a symmetric pressure force.
        // The capillary length sets a material scale, not a cutoff
        // for transport. A shallow film can keep feeding a receding front.
        float scale=4.3f*g*kernel*h*inv2;
        for(int i=0;i<n;++i){
            float head=depth[i]*h;
            float mobile=std::max(0.f,1.f-sq(6.6f*rim/std::max(head,.00001f)));
            // A resting film cannot accelerate itself once its head is
            // held by the rim. A fuller neighbour still moves both ends.
            depth[i]=scale*(.074f*fade(2.7f*rim,6.6f*rim,head)+.926f*mobile);
            contact[i]=fade(.0f,.29f,contact[i]);
            // Same heat law, but with the horizontal footprint of this
            // column. Once the layer spreads, a volume is no longer
            // thermally isolated just because it is wider than it is deep.
            if(heat->wet&&support[i]>0){
                float side=std::sqrt(par.volume(a[i])/std::max(head,2.7f*rim));
                // Blend back to the bulk contact at lift-off. Both the
                // wetted area and the overlap of the two local supports
                // bound the lateral reach of a thinned-out share.
                float width=std::clamp(1.23f*side,h,std::min(1.5f*h,.56f*reach));
                film_span[i]=h+support[i]*(width-h);
            }
            // The support carries the static part of the column load.
            // Retain gravity for settling. Never integrate hydrostatic
            // pressure and the full collapse of an overlying layer twice.
            shallow[i].y=g*.98f*active[i]*sat(under[i])*(1-fade(12.f*rim,18.f*rim,head));
            // In a wetting layer the support replaces the missing liquid
            // underneath. Do not pull its footprints into isolated beads.
            wetting[i]=contact[i]*(1-fade(4.8f*rim,10.4f*rim,head));
        }
        for(auto& edge:pairs){
            int i=edge.i,j=edge.j;
            if(heat->wet&&film_span[i]>0&&film_span[j]>0){
                Vec axis=a[j].p-a[i].p;
                float width=.5f*(film_span[i]+film_span[j]);
                float r=axis.length()/width;
                if(r<1.68f){
                    float overlap=sq(1-r*r/sq(1.9f))*(1-fade(1.35f,1.68f,r));
                    heat->meet(i,j,overlap,axis.unit());
                }
            }
            Vec acc=edge.n*((depth[i]+depth[j])*edge.w*contact[i]*contact[j]);
            shallow[i]-=acc*weight[j];
            shallow[j]+=acc*weight[i];
        }
    }
    void predict(int sub,float dt){
        if(!n)return;
        const float range=1.9f;
        const float w0=315.f/(64.f*pi*range*range*range);
        const float grad=6*w0/(range*range);
        const float c2=par.sound*par.sound;
        if(!sub)bed_pressure();
        pairs.clear();
        contacts.clear();
        for(int i=0;i<n;++i){
            bool leased=structure.enabled&&a[i].solid()&&(structure.flags[a[i].body-1]&LEASED);
            travel[i]=leased?0.f:std::max(0.f,dt-a[i].delay);
            if(travel[i]<dt*1.e-5f)travel[i]=0.f;
            a[i].delay=std::max(0.f,a[i].delay-dt);
            if(a[i].delay<dt*1.e-5f)a[i].delay=0;
            dv[i]=par.gravity*travel[i];rho[i]=weight[i]*w0;outward[i]={};
            if(!shallow.empty())dv[i]+=shallow[i]*travel[i];
            if(!atmosphere.empty()&&travel[i]>0){
                const auto& external=atmosphere[i];
                float scale=travel[i]/par.dt,inv_mass=1.e6f/a[i].mg;
                dv[i]+=external.j*(scale*inv_mass);
                a[i].angular+=external.torque*(scale*inv_mass);
                if(a[i].solid()&&structure.enabled&&external.j.norm2()>1.e-18f){
                    structure.step=sub;
                    structure.record(i,a[i].p,external.j*scale);
                }
            }
            compression[i]=projected[i]=gradient2[i]=baseline[i]=0;
            delta[i]={};
        }
        auto interface=[&](int i,int j,float support,float conductance){
            WetContact hit=wet_contact(d,a[i],a[j].p,support+.69f*h);
            float gap=hit.gap-support;
            if(gap>.69f*h)return;
            if(!sub&&heat->wet&&hit.gap<=wet_reach[j]+weld_epsilon)
                heat->meet(i,j,conductance<0?sat(1-hit.gap/h):conductance,hit.normal);
            float limit=gap/dt;
            if(gap<0){
                overlap[j]+=hit.normal*sq(gap);
                depth_sum[j]-=gap;
            }
            int slot=int(contacts.size());
            contacts.push_back({i,j,hit.normal,limit});
            if(!adhesion||hit.gap>wet_reach[j])return;
            int& prior=closest[j];
            if(prior>=0){
                if(contacts[prior].allowed<=limit)return;
                contacts[prior].wet_radius=0;
            }
            // Use one wetted footprint per liquid parcel. Bound its
            // contact circle by both local supports. The hydraulic
            // pressure kernel never supplies a contact perimeter.
            float r=wet_reach[j];
            contacts[slot].wet_radius=std::min(wet_reach[i],
                std::sqrt(std::max(0.f,r*r-sq(std::max(0.f,hit.gap)))));
            prior=slot;
        };
        if(adhesion&&!all_solid)std::fill(closest.begin(),closest.end(),-1);
        if(!all_solid)grid.visit<Grid::Wet>(a,range*h,[&](int i,int j,Vec d,float d2){
            Cell& x=a[i];Cell& y=a[j];
            if(travel[i]*travel[j]<=0)return;
            if(x.facet||y.facet||(x.solid()&&y.solid()))return;
            float length=std::sqrt(std::max(d2,1.e-16f));
            if(x.dispersed()||y.dispersed()){
                // Detached packets do not pressurise the carrier or one
                // another. An actual re-entry restores wet interaction.
                if(!x.solid()&&!y.solid()){
                    if(x.dispersed()==y.dispersed()||length>wet_reach[i]+wet_reach[j]||
                        (y.v-x.v).dot(d)>=0)return;
                    x.surface_work=y.surface_work=0;
                    x.air=std::max(x.air,.13f);y.air=std::max(y.air,.13f);
                }
            }
            float q=length*inv;
            float w=1.f-q*q/(range*range);
            Vec axis=d/length;
            if(x.solid()||y.solid()){
                if(y.solid())std::swap(i,j);
                interface(i,j,.43f*h*diameter[j],w*w);
                return;
            }
            float w2=w*w;
            // Supported pairs already shared heat across their measured
            // footprint, excluding obstructed paths. Never exchange twice.
            if(!sub&&heat->wet&&q<1.35f&&(film_span.empty()||!film_span[i]||!film_span[j]))
                heat->meet(i,j,w2,axis);
            rho[i]+=w0*w*w2*weight[j];rho[j]+=w0*w*w2*weight[i];
            Vec g=axis*(grad*w2*q);
            float divergence=g.dot(x.v-y.v)*inv*std::min(travel[i],travel[j]);
            projected[i]+=weight[j]*divergence;projected[j]+=weight[i]*divergence;
            float squared=g.norm2()*weight[i]*weight[j];
            gradient2[i]+=squared;gradient2[j]+=squared;
            delta[i]+=g*weight[j];delta[j]-=g*weight[i];
            if(sub==steps-1){
                outward[i]-=axis*(w2*weight[j]);outward[j]+=axis*(w2*weight[i]);
            }
            pairs.push_back({uint16_t(i),uint16_t(j),axis,q,w2});
        });
        if(!all_solid&&!facets.empty()){
            auto liquid=grid.footprints(a,[&](int j){
                return !a[j].solid()&&travel[j]>0?.43f*h*diameter[j]:-1.f;
            });
            for(int i=0;i<n;i++)if(a[i].facet&&travel[i]>0){
                auto& f=facets[a[i].facet-1];
                for(int j:liquid.near(a[i].p,f.shell.radius+h*.74f)){
                    float support=.43f*h*diameter[j];
                    if((a[j].p-a[i].p).norm2()>sq(f.shell.radius+support+h*.74f))continue;
                    interface(i,j,support,-1.f);
                }
            }
        }
        // Linearize the predicted density over this substep. The diagonal
        // accounts for the mobility of both ends. Unlike a stiff explicit
        // pressure spring, a new layer of inlet samples cannot supply a
        // large, self-amplifying impulse to the preceding one.
        float courant2=c2*sq(dt*inv);
        for(int i=0;i<n;i++){
            float excess=std::max(0.f,rho[i]+projected[i]-.974f);
            pressure[i]=c2*excess/(1.f+courant2*(gradient2[i]+delta[i].norm2()));
        }
        for(auto& pair:pairs){
            int i=pair.i,j=pair.j;
            Vec d=a[j].v-a[i].v;
            float vn=d.dot(pair.n),q=pair.r,w=pair.w;
            float push=(pressure[i]+pressure[j])*grad*w*q*inv;
            float core=.63f*(diameter[i]+diameter[j])*.5f;
            if(q<core)push+=c2*inv*(core-q)*.56f/(1.f+courant2);
            float closing=std::max(0.f,-vn);
            float damp=std::min(.12f/dt,par.compression+.072f*par.sound*inv+.23f*closing*inv);
            // Dissipate strain along a contact, not rigid rotation. The
            // orientation average of n n^T in 3D is I/3. Keeping the
            // pair impulse central also prevents a spurious internal torque.
            float viscous=3*par.shear+.036f/dt+.055f*std::max(0.f,closing*inv-2.6f);
            float resistance=std::min(.15f/dt,damp+viscous);
            float hold=wetting.empty()?1.f:1.f-.96f*wetting[i]*wetting[j];
            Vec impulse=pair.n*(par.cohesion*hold*w-push+resistance*w*vn);
            impulse*=std::min(travel[i],travel[j]);
            dv[i]+=impulse*weight[j];dv[j]-=impulse*weight[i];
            if(sub==steps-1){
                float rate=w*std::abs(vn);
                compression[i]+=rate*weight[j];compression[j]+=rate*weight[i];
                baseline[i]+=q*w*weight[j];baseline[j]+=q*w*weight[i];
            }
        }
        for(int i=0;i<n;++i){free[i]=a[i].v+dv[i];delta[i]={};}
        for(int f=0;f<count;f++){
            gains[f]=0;
            auto& b=providers[f];if(b.gain<=0)continue;
            b.at((steps-sub)*dt);
            Vec* trial=offers.data()+f*n;
            bool pulse=b.action==4&&b.load.kind==Mechanical::Pulse;
            if(pulse&&sub>0)continue;
            // A pulse is one impulse on the entering set. Refining the
            // internal step must not turn it into a force on later arrivals.
            float budget_dt=pulse?par.dt:dt;
            double demand=0,liquid=0,effort=0;
            for(int i=0;i<n;i++){
                Vec reference=b.mode==4?free[i]-par.gravity*travel[i]:free[i];
                trial[i]=travel[i]>0?b.impulse(a[i],reference,par,pulse?par.dt:travel[i],(steps-sub)*dt):Vec{};
                double requested=trial[i].length()*(a[i].mg*1.e-6);
                demand+=requested;
                if(b.action==4)
                    effort+=(std::abs(trial[i].dot((a[i].v+free[i])*.5f))+trial[i].norm2()*.5)*(a[i].mg*1.e-6);
                if(!a[i].solid())liquid+=requested;
            }
            if(b.mode==4){
                // A loaded support can carry the water it actually encloses.
                // Observe relative slip, never teleport a cell or cancel an
                // unpaid load. A moving reference is measured in its frame.
                b.slip=b.observed>0?(b.slip+b.mean*(dt/b.observed)).limit(b.reach):Vec{};
                spent[f].slip=b.slip;
                b.observed=0;b.mean={};
            }
            if(demand<=0)continue;
            float gain=b.action==4?b.load.fraction(demand,effort,budget_dt):
                b.gain*std::min(1.,b.force*dt/demand);
            spent[f].asked+=b.gain*demand;
            if(b.action!=4)spent[f].given+=gain*demand;
            // Classify at application, before any subsequent phase transfer.
            // The two readings partition the one paid impulse.
            if(b.action!=4)spent[f].liquid_ns+=gain*liquid;
            gains[f]=gain;
            for(int i=0;i<n;++i)delta[i]+=trial[i]*gain;
        }
        // Account for the cross term of simultaneous interventions.
        // Non-mechanical providers remain part of the free midpoint.
        // One common attenuation preserves the direction of their sum.
        if(count>1){
            int drives=0;
            for(int f=0;f<count;f++)drives+=(gains[f]>0&&providers[f].action==4);
            if(drives){
                for(int i=0;i<n;i++){
                    Vec sum;
                    for(int f=0;f<count;f++)if(gains[f]>0&&providers[f].action==4)sum+=offers[f*n+i]*gains[f];
                    dv[i]=sum;
                }
                float factor=1;
                for(int f=0;f<count;f++)if(gains[f]>0&&providers[f].action==4){
                    auto& law=providers[f].load;
                    double used=0;
                    for(int i=0;i<n;i++){
                        Vec j=offers[f*n+i]*(gains[f]*a[i].mg*1.e-6f);
                        used+=.5*(std::abs(j.dot(a[i].v+free[i]+delta[i]-dv[i]))+std::abs(j.dot(dv[i])));
                    }
                    float seconds=law.kind==Mechanical::Pulse?par.dt:dt;
                    if(used>0)factor=std::min(factor,float(law.power*seconds/used));
                }
                if(factor<1){
                    for(int f=0;f<count;f++)if(providers[f].action==4)gains[f]*=factor;
                    for(int i=0;i<n;i++)delta[i]+=dv[i]*(factor-1);
                }
            }
        }
        // Same shared midpoint as FluidInfluence.account. Two opposing
        // guides can spend impulse while doing zero net kinetic work.
        for(int f=0;f<count;f++)if(gains[f]>0){
            const Vec* trial=offers.data()+f*n;
            for(int i=0;i<n;++i){
                Vec mid=(free[i]+a[i].v+delta[i])*.5f;
                spent[f].work+=trial[i].dot(mid)*(a[i].mg*1.e-6*gains[f]);
                if(providers[f].action==4){
                    Vec j=trial[i]*(a[i].mg*1.e-6f*gains[f]);
                    spent[f].impulse+=j;
                    spent[f].moment+=(a[i].p-providers[f].load.centre).cross(j);
                    float length=j.length();
                    spent[f].application+=a[i].p*length;
                    spent[f].given+=length;
                    if(!a[i].solid())spent[f].liquid_ns+=length;
                }
            }
        }
        // Test the proposed displacement *after* all external and pressure
        // impulses. An overlap of several quadrature discs describes one wall:
        // each subsequent inequality sees the already corrected velocity.
        // Route the opposite impulse into the connected solid's momentum.
        for(int i=0;i<n;++i)a[i].v=free[i]+delta[i];
        if(d.islands){
            if(structure.enabled){
                structure.step=sub;
                for(int i=0;i<n;i++)if(a[i].solid()){
                    if(delta[i].norm2()>1.e-13f){
                        structure.flags[a[i].body-1]|=GUIDED;
                        structure.record(i,a[i].p,delta[i]*(a[i].mg*1.e-6f));
                    }
                }
            }
            bodies.prepare(d,dt,contacts,structure,travel,motion,bodies.head);
        }
    }
    void drift(int sub,float dt){
        if(!n)return;
        if(!motion.empty())bodies.drift(d,dt,structure,motion);
        for(int i=0;i<n;i++){
            Cell& c=a[i];
            if(c.solid())continue;
            if(!travel[i])continue;
            // Project the liquid support out of the local solid boundary
            // once. Coincident samples share one correction, opposing
            // normals cancel, and a finer substep spends less of it.
            if(depth_sum[i]>0){
                float fraction=1-std::exp(-.25f*par.sound*travel[i]/h);
                c.p+=overlap[i]*(fraction/depth_sum[i]);
                overlap[i]={};depth_sum[i]=0;
            }
            c.p+=c.v*travel[i];
            float rad=h*.46f*diameter[i];
            for(auto box:boxes){
                Vec offset=c.p-hi(box.min,lo(c.p,box.max));
                float l=offset.length();
                if(l>=rad)continue;
                Vec normal=l>.000001f?offset/l:Vec{0,1,0};
                c.p+=normal*(rad-l);
                c.v-=normal*((1+par.bounce)*std::min(0.f,c.v.dot(normal)));
            }
            if(c.p.y<par.bed+rad){
                c.p.y=par.bed+rad;
                if(c.dispersed())c.surface_work=0;
                // Correct penetration even at birth, but an outward
                // velocity is already separating and owes no impulse.
                if(c.v.y<0){
                    float wall_slip=std::exp(-par.drag*travel[i]);
                    c.v.y*=-par.bounce;
                    c.v.x*=wall_slip;c.v.z*=wall_slip;
                }
            }
            if(sub==steps-1){
                c.flex.z=0;
                Vec normal=outward[i].unit();
                float surface=std::max(fade(.12f,1.21f,outward[i].length()),1.f-fade(.32f,.91f,rho[i]));
                if(normal.norm2()>.01f)c.normal=(c.normal*.38f+normal*.62f).unit();
                // Entrained air derives from strain at an exposed interface.
                // Rigid translation cannot replenish it.
                float strain_rate=compression[i]/(h*std::max(.42f,baseline[i]));
                float churn=fade(.64f,6.1f,strain_rate);
                c.strain=std::max(churn,c.strain*std::exp(-par.dt*3));
                c.air=sat(c.air*std::exp(-par.dt*1.55f)+surface*churn*par.dt*3.7f);
                c.wet=surface;
            }
        }
    }
    // A delegated body has not travelled yet. Structural failure can
    // retire its collider before the server steps. Follow the cells, not
    // the old island numbers, and finish only those unspent intervals.
    void finish_revoked(const vector<int>& reserved){
        vector<int> roots;
        for(int i:reserved)if(!(a[i].motion&LEASED)&&bodies.head[a[i].body-1]==i)
            roots.push_back(i);
        if(roots.empty())return;
        // Observed impulses are already in the imported motion. Only a
        // still pending load can follow its original witness across a cut.
        vector<const Site*> pending;
        for(size_t id=0;id<structure.loads.size();++id)if(structure.flags[id]&LEASED)
            for(auto& s:structure.loads[id])
                if(s.owner==Site::PENDING&&!(a[s.cell].motion&LEASED))pending.push_back(&s);
        return_pending(structure,pending);
        const float dt=par.dt/steps;
        for(int first:roots){
            int id=a[first].body-1;
            structure.loads[id].clear();
            structure.flags[id]=a[first].motion;
            for(int j=first;j>=0;j=bodies.next[j])travel[j]=dt;
        }
        // A wet or coupled body was already taken back before prediction.
        // Use the normal dry solid step with the new support footprints.
        contacts.clear();
        for(int sub=0;sub<steps;++sub){
            structure.step=sub;
            for(int first:roots)for(int j=first;j>=0;j=bodies.next[j])a[j].v+=par.gravity*dt;
            bodies.prepare(d,dt,contacts,structure,travel,motion,roots);
            bodies.drift(d,dt,structure,motion);
        }
        for(int first:roots)for(int j=first;j>=0;j=bodies.next[j])
            a[j].motion=structure.flags[a[j].body-1];
    }
    void finish(){
        if(!n)return;
        if(structure.enabled&&d.islands){
            vector<int> reserved;
            for(int i=0;i<n;++i)if(a[i].solid()){
                a[i].motion=structure.flags[a[i].body-1];
                if(a[i].motion&LEASED)reserved.push_back(i);
            }
            evolve_sections(structure,bodies);
            if(!reserved.empty())finish_revoked(reserved);
        }
        heat->commit();
        if(d.dirty){bodies.build(d);d.islands=bodies.count;}
    }
};
void Domain::move(Reader& r){
    MotionStep step(*this,r);
    float dt=par.dt/step.steps;
    for(int i=0;i<step.steps;i++){
        step.predict(i,dt);
        step.drift(i,dt);
    }
    step.finish();
}
}
