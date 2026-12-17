#pragma once
#include "cells.hpp"
#include "grain_contact.hpp"
#include "wet_contact.hpp"
#include "section_contact.hpp"
#include <unordered_map>

namespace matter {
// The packed form of FluidInfluence. All providers see one free velocity,
// are limited independently, and only their sum is applied to the cells.
struct Drive: Region {
    int action,phase,mode;
    Vec linear,spin,dir,slip;
    Basis end_frame;
    Vec mean;
    float observed=0;
    float accel,force,speed,response,reach,gain,selection_reach;
    uint32_t memory,selection;
    explicit Drive(Reader& r) {
        action=r.integer(3);phase=r.integer(2);mode=r.integer(6);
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
        return !selection||((c.material_mask&selection)&&(c.p-center).norm2()<=sq(selection_reach));
    }
    bool reaches(const Cell& c,float dt)const{
        if(!member(c)||phase==1||gain<=0||force<=0||accel<=0)return false;
        auto hit=sample(frame.local(c.p-center));
        if(!hit.valid)return false;
        float margin=linear.length()*dt;
        if(action<2)return shape==Plane||hit.distance<=margin;
        if(action==3)return mode?hit.distance>=-margin:hit.distance<=margin;
        return hit.distance<=reach+margin;
    }
    Vec impulse(Cell& a,Vec free,const Params& par,float dt,float remaining){
        if(!member(a)||(phase==1&&a.solid())||(phase==2&&!a.solid()))return {};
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
            Vec guide=tangent*(speed*profile)-n*std::min(speed,std::max(0.f,d)/response);
            float forward=std::max(0.f,rel.dot(tangent));
            Vec turn=frame.world(hit.curvature)*sq(forward);
            Vec impulse=(guide-rel)*(1-std::exp(-dt/response))+turn*dt;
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
    bool wetted=false;
    int next=-1;
};

// Connectivity and stress reduction must agree on every surviving
// interface. Union-find can skip redundant edges, load paths cannot.
template<typename Need,typename Join>
static void material_connections(Domain& d,Need needed,Join join){
    const auto& a=d.a;const auto& par=d.par;
    auto dry_at=[&](const Cell& x,const Cell& y){
        if(!x.body||!y.body)return d.cut(x,y);
        if(x.body!=y.body)return true;
        return d.open(x,y);
    };
    d.grid.visit<Grid::Join>(a,2.15f*par.h,[&](int i,int j,Vec off,float d2){
        auto& x=a[i];auto& y=a[j];
        if(!needed(i,j))return;
        if(!d.reaches(x,y,off,d2))return;
        if(!dry_at(x,y))join(i,j);
    });
    // A facet can span many grid cells. Query the finite extent, not
    // the distance between two centres. Only fresh material can weld
    // two previously separate islands.
    if(!d.facets.empty())for(int i=0;i<int(a.size());++i)if(a[i].facet){
        const auto& x=a[i];
        const auto& f=d.facets[x.facet-1];
        for(int j=0;j<int(a.size());++j){
            const auto& y=a[j];
            if(!y.solid()||(y.facet&&j<=i))continue;
            if(!needed(i,j))continue;
            // Most distant cells cannot possibly touch this face. Cull
            // before the sparse joint lookup and polygon intersections.
            float span=y.facet?d.facets[y.facet-1].shell.radius+weld_epsilon:
                1.56f*par.reach(y)+.5f*par.depth(y)+.06f*par.h;
            if((x.p-y.p).norm2()>sq(f.shell.radius+span))continue;
            bool dry=dry_at(x,y);
            if(dry&&(!f.prior.count&&(!y.facet||!d.facets[y.facet-1].prior.count)))continue;
            if(dry&&d.cut(x,y))continue;
            Patch patch;
            if(y.facet){
                auto& g=d.facets[y.facet-1];
                if(!shared_face(x,f,y,g,patch))continue;
                if(dry&&!new_section(patch,f,x)&&!new_section(patch,g,y))continue;
            }else{
                if(!film_section(x,f,y,par,patch))continue;
                if(dry&&!new_section(patch,f,x))continue;
            }
            join(i,j);
        }
    }
}

// Frozen regions are temporary rigid groups. The graph is formed in
// material space. A gap stays open until new mass actually spans it.
struct Groups {
    vector<int> parent,head,next;
    int count=0;
    int root(int i) {
        int k=i;
        while(parent[k]!=k)k=parent[k];
        while(i!=k){int t=parent[i];parent[i]=k;i=t;}
        return k;
    }
    void build(Domain& d,vector<std::pair<int,int>>* keep=nullptr) {
        count=0; // Motion and a subsequent phase transfer can both require a fresh graph.
        auto& a=d.a;
        parent.resize(a.size());next.assign(a.size(),-1);head.assign(a.size(),-1);
        int solid=0;
        for(int i=0;i<int(a.size());++i){parent[i]=i;solid+=a[i].solid();}
        bool changed=d.dirty;
        d.dirty=false;
        if(!solid){d.joint_edges.clear();d.open_edges.clear();return;}
        vector<std::pair<int,int>> bonds;
        auto region=[](const Cell& c)->uint64_t{
            return c.body?(uint64_t(c.body)<<32)|c.cohort:0;
        };
        auto join=[&](int i,int j){
            if(keep)keep->emplace_back(i,j);
            if(region(a[i])!=region(a[j]))bonds.emplace_back(i,j);
            int r=root(i),s=root(j);
            if(r!=s)parent[std::max(r,s)]=std::min(r,s);
        };
        if(changed)material_connections(d,[&](int i,int j){
            return keep||region(a[i])!=region(a[j])||root(i)!=root(j);
        },join);
        if(changed){
            for(auto& f:d.facets)f.prior.count=0;
            // Common case: one existing body plus unassigned supply.
            // Keep that homogeneous body implicit. Only a real merger
            // requires a sparse record of positive cross-region edges.
            vector<uint64_t> first(a.size());
            vector<bool> mixed(a.size());
            for(int i=0;i<int(a.size());i++)if(a[i].solid()){
                if(!a[i].uid)a[i].uid=d.next_id++;
                if(!a[i].body)continue;
                int k=root(i);
                auto part=region(a[i]);
                if(!first[k])first[k]=part;
                if(first[k]!=part)mixed[k]=true;
            }
            std::map<std::pair<int,uint64_t>,uint32_t> ids;
            for(int i=0;i<int(a.size());i++)if(a[i].solid()){
                int k=root(i);
                if(!mixed[k]){a[i].cohort=0;continue;}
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
            d.joint_edges.clear();
            for(auto edge:bonds){
                auto& x=a[edge.first];auto& y=a[edge.second];
                if(x.cohort!=y.cohort)d.joint_edges.push_back(Domain::pair_key(x.uid,y.uid));
            }
            std::sort(d.joint_edges.begin(),d.joint_edges.end());
            if(!d.open_edges.empty()){
                std::unordered_map<uint32_t,int> alive;
                for(auto& x:a)if(x.solid())alive.emplace(x.uid,1);
                auto retired=[&](uint64_t edge){
                    return !alive.count(uint32_t(edge>>32))||!alive.count(uint32_t(edge));
                };
                auto& broken=d.open_edges;
                broken.erase(std::remove_if(broken.begin(),broken.end(),retired),broken.end());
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
    void step(Domain& d,float dt,vector<InterfaceContact>& contacts,Structure& structure,const vector<float>& travel) {
        const auto& par=d.par;
        auto& a=d.a;
        const Vec up{0,1,0};
        // Isotropic average of a disc's three principal moments per kg.
        // Include this finite support on both sides of the momentum solve.
        auto intrinsic=[&](const Cell& c){return intrinsic_moment(d,c);};
        auto below=[&](const Cell& c){
            if(c.facet)return d.facets[c.facet-1].support(-up);
            float y=std::min(1.f,std::abs(c.normal.y));
            return .5f*par.depth(c)*y+par.reach(c)*std::sqrt(1-y*y);
        };
        vector<int> list(head.size(),-1);
        for(int k=int(contacts.size())-1;k>=0;--k){
            int id=a[contacts[k].ice].body-1;
            contacts[k].next=list[id];list[id]=k;
        }
        vector<Motion> motion;
        motion.reserve(count);
        for(int first:head)if(first>=0){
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
            // The mass reacting to a liquid contact is the local rigid
            // island, not a fraction of a milligram on its growing skin.
            // Effective inverse mass includes angular motion at the contact.
            int start=list[a[first].body-1];
            for(int it=0;it<2;it++)for(int k=start;k>=0;k=contacts[k].next){
                auto& hit=contacts[k];
                Cell& l=a[hit.liquid];
                Vec arm=l.p-com;
                Vec torque=arm.cross(hit.normal);
                float excess=(v-l.v).dot(hit.normal)+spin.dot(torque)-hit.allowed;
                if(excess<=0)continue;
                Vec dw=inv.world(torque);
                float il=1.e6f/l.mg;
                float j=std::min(.68f*par.h/dt,excess)/(il+1/mass+dw.dot(torque));
                v-=hit.normal*(j/mass);spin-=dw*j;
                l.v+=hit.normal*(j*il);
                if(structure.enabled){
                    structure.act(hit.ice,l.p,-hit.normal*j);
                    structure.flags[id]|=WET;
                }
            }
            // Use just one wet contact per liquid sample. Every impulse
            // is limited by the relative speed along its own axis. A
            // hard impact can still eject a droplet and the host feels
            // the reaction, including the moment of tangential drag.
            for(int k=start;k>=0;k=contacts[k].next){
                const auto& hit=contacts[k];
                if(!hit.wetted)continue;
                Cell& l=a[hit.liquid];
                Vec arm=l.p-com;
                float t=std::min(travel[hit.ice],travel[hit.liquid]);
                auto slip=[&](){return l.v-v-spin.cross(arm);};
                auto damp=[&](Vec axis,float speed){
                    if(speed<1.e-8f)return;
                    Vec torque=arm.cross(axis),dw=inv.world(torque);
                    float il=1.e6f/l.mg;
                    float j=speed/(il+1/mass+dw.dot(torque));
                    v+=axis*(j/mass);spin+=dw*j;
                    l.v-=axis*(j*il);
                    if(structure.enabled){
                        structure.act(hit.ice,l.p,axis*j);
                        structure.flags[id]|=WET;
                    }
                };
                float separating=slip().dot(hit.normal);
                damp(hit.normal,std::min(separating,par.film_pull*t));
                Vec tangent=slip();
                tangent-=hit.normal*tangent.dot(hit.normal);
                damp(tangent.unit(),tangent.length()*(1-std::exp(-par.film_drag*t)));
            }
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
                x.normal=rotate(x.normal);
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


// Resolve motion authority after this step's inlet and heat have actually
// selected matter. A stale lease cannot suppress integration of a new
// island. A nearby liquid, a new drive or an unsolved rider takes priority.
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
        if(std::any_of(loads.begin(),loads.end(),[](auto& x){return !x.solved;}))continue;
        world.flags[id]|=LEASED;
        // These external impulses already changed the imported momentum.
        // Keep them for internal stresses only, including asymmetric impacts.
        for(auto& hit:loads){
            world.act(hit.cell,hit.point,hit.impulse+hit.force*dt);
            world.flags[id]|=LOADED;
        }
    }
}

// A compact pressure stencil on the same mass parcels, evaluated at
// quadrature resolution. Inner forces are pair impulses. Collision with a
// frozen patch uses its measured thickness and tangent footprint.
struct Neighbour {int i,j;Vec n;float r,w;};
void Domain::move(Reader& r){
    int count=r.integer(drive_limit);
    vector<Drive> providers;
    uint32_t mask=0;
    for(int f=0;f<count;f++){providers.emplace_back(r);mask|=providers.back().memory;}
    spent.resize(count);
    vector<Bounds> boxes(r.integer(128));
    for(auto& b:boxes){b.min=r.vec();b.max=r.vec();}
    Groups bodies;
    for(auto& c:a){
        // Existing crystal faces may advance without changing their
        // membership. Such sections are still being formed this step.
        c.motion=c.solid()&&(!c.body||(c.facet&&facets[c.facet-1].prior.count))?FRESH:0;
        // Seat the new finite footprint before bonding it. Correcting
        // the entire host instead ratchets an old sheet upwards at every
        // thin deposit on the bed. This move supplies no kinetic energy.
        // The bed belongs to the medium, independently of an external
        // structure record. Do this even without an attached rigid world.
        if(c.motion&&!c.facet){
            float skin=extent_in(*this,c,{0,-1,0});
            float rise=std::max(0.f,par.bed+skin-c.p.y);
            c.p.y+=rise;
            if(c.feed_key)c.feed_origin.y+=rise;
        }
        c.stress=0;
    }
    Structure structure(*this,boxes);
    Reader request=r;
    bool retain=dirty&&request.left&&request.integer(1)&&(!facets.empty()||!joint_edges.empty());
    bodies.build(*this,retain?&structure.links:nullptr);islands=bodies.count;
    structure.read(r);
    if(structure.enabled&&islands)resolve_motion(structure,providers);
    const float h=par.h, inv=1/h;
    const int n=int(a.size());
    if(!n)return;
    vector<float> weight(n),pressure(n),rho(n),compression(n),diameter(n),travel(n);
    vector<float> projected(n),gradient2(n),baseline(n);
    vector<Vec> dv(n),free(n),delta(n),outward(n),offers(count*n);
    vector<float> gains(count);
    float max_speed=0;
    for(int i=0;i<n;i++){
        weight[i]=par.units(a[i]);
        diameter[i]=std::cbrt(weight[i]);
        max_speed=std::max(max_speed,a[i].v.norm2());
        a[i].contact_bits&=mask;
    }
    float acoustic=std::max(.42f*par.sound,std::sqrt(max_speed));
    for(auto& b:providers)if(b.gain>0&&b.action==3)
        acoustic=std::max(acoustic,b.linear.length()+b.spin.length()*b.span());
    int steps=std::clamp(int(std::ceil(par.dt*acoustic/(.63f*h))),2,24);
    float dt=par.dt/steps;
    vector<Neighbour> pairs;
    vector<InterfaceContact> contacts;
    vector<int> wet(n,-1),receiver(n,-1),closest(n,-1);
    const bool adhesion=par.film_pull>0||par.film_drag>0;
    const bool all_solid=std::all_of(a.begin(),a.end(),[](const Cell& c){return c.solid();});
    const bool conductive=par.conduction>0&&!all_solid&&std::any_of(a.begin(),a.end(),[&](const Cell& c){
        return c.solid()||c.energy!=c.mg*par.warm;
    });
    pairs.reserve(n*13);
    const float range=1.9f;
    const float w0=315.f/(64.f*pi*range*range*range);
    const float grad=6*w0/(range*range);
    const float c2=par.sound*par.sound;
    for(int sub=0;sub<steps;++sub){
        pairs.clear();
        contacts.clear();
        for(int i=0;i<n;++i){
            bool leased=structure.enabled&&a[i].solid()&&(structure.flags[a[i].body-1]&LEASED);
            travel[i]=leased?0.f:std::max(0.f,dt-a[i].delay);
            if(travel[i]<dt*1.e-5f)travel[i]=0.f;
            a[i].delay=std::max(0.f,a[i].delay-dt);
            if(a[i].delay<dt*1.e-5f)a[i].delay=0;
            dv[i]=par.gravity*travel[i];rho[i]=weight[i]*w0;outward[i]={};
            compression[i]=projected[i]=gradient2[i]=baseline[i]=0;
            delta[i]={};
        }
        auto interface=[&](int i,int j,float support,float conductance){
            WetContact hit=wet_contact(*this,a[i],a[j].p,support+.69f*h);
            float gap=hit.gap-support;
            if(gap>.69f*h)return;
            if(!sub&&conductive&&gap<.095f*h)
                conduct(i,j,conductance<0?sat(1-hit.gap/h):conductance,wet,receiver);
            float limit=gap*(gap<0?.078f:1.f)/dt;
            int slot=int(contacts.size());
            contacts.push_back({i,j,hit.normal,limit});
            if(!adhesion||hit.gap>par.reach(a[j]))return;
            int& prior=closest[j];
            if(prior>=0){
                if(contacts[prior].allowed<=limit)return;
                contacts[prior].wetted=false;
            }
            contacts[slot].wetted=true;
            prior=slot;
        };
        if(adhesion&&!all_solid)std::fill(closest.begin(),closest.end(),-1);
        if(!all_solid)grid.visit<Grid::Wet>(a,range*h,[&](int i,int j,Vec d,float d2){
            Cell& x=a[i];Cell& y=a[j];
            if(travel[i]*travel[j]<=0)return;
            if(x.facet||y.facet||(x.solid()&&y.solid()))return;
            float length=std::sqrt(std::max(d2,1.e-16f));
            float q=length*inv;
            float w=1.f-q*q/(range*range);
            Vec axis=d/length;
            if(x.solid()||y.solid()){
                if(y.solid())std::swap(i,j);
                interface(i,j,.43f*h*diameter[j],w*w);
                return;
            }
            float w2=w*w;
            if(sub==0&&conductive&&q<1.35f)conduct(i,j,w2,wet,receiver);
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
            pairs.push_back({i,j,axis,q,w2});
        });
        if(!all_solid&&!facets.empty())for(int i=0;i<n;i++)if(a[i].facet&&travel[i]>0){
            auto& f=facets[a[i].facet-1];
            for(int j=0;j<n;j++)if(!a[j].solid()&&travel[j]>0){
                float support=.43f*h*diameter[j];
                if((a[j].p-a[i].p).norm2()>sq(f.shell.radius+support+h*.74f))continue;
                interface(i,j,support,-1.f);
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
            Vec impulse=pair.n*(par.cohesion*w-push+resistance*w*vn);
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
            double demand=0;
            for(int i=0;i<n;i++){
                Vec reference=b.mode==4?free[i]-par.gravity*travel[i]:free[i];
                trial[i]=travel[i]>0?b.impulse(a[i],reference,par,travel[i],(steps-sub)*dt):Vec{};
                demand+=trial[i].length()*(a[i].mg*1.e-6);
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
            float gain=b.gain*std::min(1.,b.force*dt/demand);
            spent[f].asked+=b.gain*demand;spent[f].given+=gain*demand;
            gains[f]=gain;
            for(int i=0;i<n;++i)delta[i]+=trial[i]*gain;
        }
        // Same shared midpoint as FluidInfluence.account. Two opposing
        // guides can spend impulse while doing zero net kinetic work.
        for(int f=0;f<count;f++)if(gains[f]>0){
            const Vec* trial=offers.data()+f*n;
            for(int i=0;i<n;++i){
                Vec mid=(free[i]+a[i].v+delta[i])*.5f;
                spent[f].work+=trial[i].dot(mid)*(a[i].mg*1.e-6*gains[f]);
            }
        }
        // Test the proposed displacement *after* all external and pressure
        // impulses. An overlap of several quadrature discs describes one wall:
        // each subsequent inequality sees the already corrected velocity.
        // Route the opposite impulse into the connected solid's momentum.
        for(int i=0;i<n;++i)a[i].v=free[i]+delta[i];
        if(islands){
            if(structure.enabled){
                structure.step=sub;
                for(int i=0;i<n;i++)if(a[i].solid()){
                    structure.forces[i].linear+=(dv[i]+delta[i])*(a[i].mg*1.e-6f);
                    if(delta[i].norm2()>1.e-13f)structure.flags[a[i].body-1]|=GUIDED;
                }
            }
            bodies.step(*this,dt,contacts,structure,travel);
        }
        for(int i=0;i<n;i++){
            Cell& c=a[i];
            if(c.solid())continue;
            if(!travel[i])continue;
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
                // Correct penetration even at birth, but an outward
                // velocity is already separating and owes no impulse.
                if(c.v.y<0){
                    float wall_slip=std::exp(-par.drag*travel[i]);
                    c.v.y*=-par.bounce;
                    c.v.x*=wall_slip;c.v.z*=wall_slip;
                }
            }
            if(sub==steps-1){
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
    if(structure.enabled&&islands){
        for(auto& c:a)if(c.solid())c.motion=structure.flags[c.body-1];
        structure.evaluate();
    }
    if(conductive&&islands)melt_contacts(wet,receiver);
    // Resolve fresh ids after exchange before publishing any contacts.
    if(dirty){bodies.build(*this);islands=bodies.count;}
}
}
