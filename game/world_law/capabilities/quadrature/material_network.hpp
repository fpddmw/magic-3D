#pragma once
#include "load_field.hpp"

namespace matter {
// Subdivide a resolved, no longer advancing convex volume in its own
// chart. No joints are opened. New faces are coincident internal faces.
// A large single grain and a much denser sampled skin therefore admit
// comparable lengths for load transfer, independently of optical detail.
static void refine_sections(Structure& w,Groups& groups){
    Domain& d=w.d;
    if(d.facets.empty())return;
    const size_t count=d.a.size();
    vector<int> ancestor;
    const float length=std::max(w.length,1.6f*d.par.h);
    const int64_t minimum=std::max<int64_t>(1,std::llround(.022*std::pow(length,3)*1.e6*d.par.solid_rho));
    for(int i=0;i<int(d.a.size())&&d.facets.size()<facet_limit;++i){
        if(!d.a[i].facet||(w.flags[d.a[i].body-1]&FRESH))continue;
        while(d.a[i].mg>=2*minimum){
            auto& f=d.facets[d.a[i].facet-1];
            const auto& s=f.shell;
            if(s.radius<length*.88f)break;
            // Longest reach selects resolution. Prefer a real lateral
            // facet of this grain for the oblique component. Both the
            // taper and neighbouring faces change down its length.
            Vec span;
            for(int k=0;k<s.size;k++){
                Vec r=s.points[k]-s.center;
                if(r.norm2()>span.norm2())span=r;
            }
            Vec along=span.unit();
            float hi=s.bound(along),lo=-s.bound(-along);
            if(hi-lo<=1.8f*length)break;
            Vec side;
            float best=0;
            for(int k=0;k<s.count;++k){
                auto& face=s.planes[k];
                Vec transverse=face.n-along*face.n.dot(along);
                // Exclude earlier end cuts. A broad side which
                // converges on the extreme point is a good guide.
                float taper=face.n.dot(along);
                if(std::abs(taper)>.56f)continue;
                float width=face.d-face.n.dot(s.center);
                float range=transverse.norm2()*sq(taper)*width;
                if(range>best){best=range;side=transverse.unit()*std::copysign(1.f,taper);}
            }
            // Allow diagonal shear paths, limited by the aspect ratio,
            // while maintaining finite volumes on both sides.
            float width=s.bound(side)+s.bound(-side);
            float limit=std::min(.88f,.55f*(hi-lo)/std::max(width,.1f*length));
            Vec axis=(along+side*(limit*std::sqrt(w.bias))).unit();
            float back=-s.bound(-axis),front=s.bound(axis);
            float split=std::clamp(s.center.dot(axis),back+.36f*(front-back),back+.64f*(front-back));
            if(!d.divide_grain(i,axis,split,minimum))break;
            d.a.back().region=d.a.back().uid;
            ancestor.push_back(i<int(count)?i:ancestor[i-count]);
        }
    }
    if(count==d.a.size())return;
    // An addressed impulse stays at the same point on the surviving
    // occupied volume, even when its old uid is now on the other child.
    groups.build(d);d.islands=groups.count;
    auto old=std::move(w.loads);
    w.loads.clear();w.loads.resize(d.a.size());
    w.flags.assign(d.a.size(),0);
    w.received.resize(d.a.size());
    for(auto& c:d.a)if(c.solid())w.flags[c.body-1]|=c.motion&FRESH;
    for(auto& row:old)for(auto& s:row){
        int parent=s.cell;
        if(d.a[parent].facet){
            float gap=surface_gap(d,d.a[parent],s.point);
            for(int j=int(count);j<int(d.a.size());++j)if(ancestor[j-count]==parent){
                float distance=surface_gap(d,d.a[j],s.point);
                if(distance<gap){s.cell=j;gap=distance;}
            }
            const auto& c=d.a[s.cell];
            s.local=carrier_axes(d,c).local(s.point-c.p);
        }
        w.loads[d.a[s.cell].body-1].push_back(s);
    }
}

// Local contact quadrature. All addresses below are valid for this solve
// only. The two material uids are the sole persistent address of a bond.
struct CutSample {
    int a,b;
    Vec point,n;
    float area=0;
    int polygon=-1;
    uint64_t key=0;
    int history=-1;
    float loss=0,recoverable=0,peak_density=0;
};
struct Block {
    int seed;
    Vec center;
    float mass=0;
    Tensor inertia;
    Wrench load;
};
struct Link {
    int a,b;
    int first,count;
    Vec point,n,r,s;
    float area=0,span=0,area_live=0,modulus=0;
    Tensor moment;
    // Relative strain is evaluated at the patch, not between centres.
    // Integrating rotation over its second moment gives torsion and flexure.
    Vec gap(Wrench x,Wrench y)const{return y.at(s)-x.at(r);}
};
struct Component {
    uint32_t body;
    int first,end;
    int begin_link,end_link;
};
static void add_triangle(Tensor& t,Vec a,Vec b,Vec c,float intact){
    float m=(b-a).cross(c-a).length()*intact/24.f;
    for(Vec p:{a,b,c,a+b+c})t.add(p,m,0);
}

// The quadrature uses the same local supporting elements that connect
// the motion islands. A neighbour lookup cannot on its own bear tension.
struct SectionMesh {
    Structure& w;
    Domain& d;
    vector<CutSample> faces;
    vector<Loop> polygons;
    vector<Block> nodes;
    vector<Link> links;
    vector<Component> components;
    vector<int> assignment,order;
    vector<vector<int>> adjacent;
    vector<int> cells;

    explicit SectionMesh(Structure& world):w(world),d(w.d),assignment(d.a.size(),-1),
            adjacent(d.a.size()){}

    void add(int i,int j,Patch& exact){
        const auto& x=d.a[i];const auto& y=d.a[j];
        CutSample f{i,j,exact.point,exact.normal};
        f.key=d.pair_key(x.uid,y.uid);
        if(f.n.dot(y.p-x.p)<0)f.n=-f.n;
        f.area=exact.area;
        f.polygon=int(polygons.size());
        polygons.push_back(std::move(exact.rim));
        faces.push_back(f);
    }
    // Reconstruct the contact traction on a finite elastic support. The
    // projected geometry bounds the footprint. Only actually joined
    // neighbours participate and the two moments are reproduced exactly.
    void pressure(){
        auto& a=d.a;
        vector<Momentum> update;
        vector<std::pair<int,float>> points;
        for(int i:cells){
            auto& load=w.received[i];
            if(load.radius<=0||load.impulse.norm2()<1.e-12f||adjacent[i].empty())continue;
            float normal=load.impulse.length()/d.par.dt;
            float radius=std::min(load.radius,std::cbrt(.75f*normal*load.radius/w.modulus));
            float range=radius+d.par.h;
            Vec centre,axis=load.impulse.unit();
            Vec origin=a[i].p;
            Vec to_contact=load.impulse.cross(load.moment)/load.impulse.norm2();
            float mass=0;
            points.clear();
            auto consider=[&](int k){
                Vec delta=a[k].p-origin;
                float depth=delta.dot(axis);
                float ratio=(delta-to_contact-axis*depth).norm2()/sq(range)+sq(depth/d.par.h);
                if(k!=i&&ratio>=1)return;
                float v=a[k].mg*1.e-6f*(k==i?1.f:sq(1-ratio));
                points.emplace_back(k,v);
                mass+=v;centre+=delta*v;
            };
            consider(i);
            for(int k:adjacent[i])consider(k);
            if(points.size()<2)continue;
            centre=centre/mass;
            Tensor local;
            for(auto [k,v]:points)local.add(a[k].p-origin-centre,v,intrinsic_moment(d,a[k]));
            Vec translation=load.impulse/mass;
            Vec rotation=local.inverse().world(load.moment-centre.cross(load.impulse));
            if(update.empty())update.resize(a.size());
            update[i].impulse-=load.impulse;update[i].moment-=load.moment;
            for(auto [k,v]:points){
                update[k].impulse+=(translation+rotation.cross(a[k].p-origin-centre))*v;
                update[k].moment+=rotation*(v*intrinsic_moment(d,a[k]));
            }
        }
        if(!update.empty())for(int k:cells){
            auto& q=w.received[k];q.impulse+=update[k].impulse;q.moment+=update[k].moment;
        }
    }
    void group(){
        auto& a=d.a;
        // Retain the original, connected subregions. A missing ligament
        // splits even a previously condensed region. A fresh deposit may
        // not erase an inter-region history by becoming part of both.
        std::sort(cells.begin(),cells.end(),[&](int i,int j){
            const Cell& x=a[i];const Cell& y=a[j];
            if(x.body!=y.body)return x.body<y.body;
            if(bool(x.region)!=bool(y.region))return x.region!=0;
            bool sx=x.uid==x.region,sy=y.uid==y.region;
            if(sx!=sy)return sx;
            if(!x.region&&adjacent[i].size()!=adjacent[j].size())return adjacent[i].size()>adjacent[j].size();
            return x.uid<y.uid;
        });
        vector<int> fringe;
        const float span=std::max(.91f*w.length,1.12f*d.par.h);
        for(int origin:cells)if(assignment[origin]<0){
            const auto& start=a[origin];
            int slot=int(nodes.size());
            if(components.empty()||components.back().body!=start.body)
                components.push_back({start.body,slot,slot,0,0});
            components.back().end=slot+1;
            nodes.emplace_back();
            auto& node=nodes.back();node.seed=origin;
            fringe.assign(1,origin);assignment[origin]=slot;
            for(size_t k=0;k<fringe.size();k++){
                int i=fringe[k];auto& c=a[i];
                float m=c.mg*1.e-6f;
                node.mass+=m;node.center+=(c.p-start.p)*m;
                for(int j:adjacent[i]){
                    if(assignment[j]>=0)continue;
                    auto& next=a[j];
                    if(next.cohort!=start.cohort)continue;
                    if((next.facet||c.facet)&&(!start.region||start.region!=next.region))continue;
                    if(next.region){
                        if(next.region!=start.region||!c.region)continue;
                    }else if((next.p-start.p).norm2()>span*span)continue;
                    assignment[j]=slot;
                    fringe.push_back(j);
                }
            }
            node.center=start.p+node.center/node.mass;
        }
        for(int i:cells){
            auto& c=a[i];auto& n=nodes[assignment[i]];
            c.region=a[n.seed].uid;
            Vec r=c.p-n.center;
            n.inertia.add(r,c.mg*1.e-6f,intrinsic_moment(d,c));
            const auto& v=w.received[i];
            n.load+=Wrench{v.impulse,v.moment+r.cross(v.impulse)}*(1.f/d.par.dt);
        }
    }
    // Re-integrate the remaining section after a local failure. Losing
    // one side changes both the neutral axis and the bending stiffness.
    void integrate(Link& e){
        Vec origin=nodes[e.a].center;
        float resistance=0;
        e.area_live=0;e.point={};e.n={};e.moment={};
        for(int j=e.first;j<e.first+e.count;++j){
            const auto& f=faces[order[j]];
            float live=f.area*(1-f.loss);
            e.point+=(f.point-origin)*live;
            e.n+=f.n*live;e.area_live+=live;
            if(w.yield>0)resistance+=live*.5f*(w.hardness(d.a[f.a])+w.hardness(d.a[f.b]));
        }
        if(e.area_live<=0)return;
        e.modulus=w.modulus;
        if(w.yield>0)e.modulus*=std::sqrt(resistance/e.area_live);
        e.point=origin+e.point/e.area_live;
        e.r=e.point-origin;e.s=e.point-nodes[e.b].center;
        e.n=e.n.norm2()>sq(.05f*e.area_live)?e.n.unit():(e.r-e.s).unit();
        for(int j=e.first;j<e.first+e.count;++j){
            const auto& f=faces[order[j]];
            if(f.loss>=1)continue;
            auto& loop=polygons[f.polygon];
            for(int k=2;k<int(loop.size());k++)
                add_triangle(e.moment,loop[0]-e.point,loop[k-1]-e.point,loop[k]-e.point,1-f.loss);
        }
    }
    void sections(){
        auto& a=d.a;
        std::unordered_map<uint64_t,int> batches,old;
        for(int i=0;i<int(d.seams.size());i++)old.emplace(d.seams[i].key,i);
        vector<int> which(faces.size(),-1);
        int total=0;
        for(int i=0;i<int(faces.size());i++){
            auto& f=faces[i];
            int x=assignment[f.a],y=assignment[f.b];
            if(x==y)continue;
            if(x>y){std::swap(f.a,f.b);std::swap(x,y);f.n=-f.n;}
            if(!old.empty()){
                auto it=old.find(f.key);
                if(it!=old.end()){
                    f.history=it->second;
                    f.loss=d.seams[f.history].loss;
                }
            }
            auto [entry,added]=batches.emplace(d.pair_key(x,y),int(links.size()));
            if(added){
                links.emplace_back();
                Link& e=links.back();e.a=x;e.b=y;
            }
            Link& e=links[entry->second];
            e.count++;total++;
            which[i]=entry->second;
            e.area+=f.area;
        }
        order.resize(total);
        int cursor=0;
        for(auto& e:links){
            e.first=cursor;cursor+=e.count;e.count=0;
            e.span=std::max(.32f*d.par.h,(nodes[e.a].center-nodes[e.b].center).length());
        }
        for(int i=0;i<int(faces.size());i++)if(which[i]>=0){
            Link& e=links[which[i]];
            order[e.first+e.count++]=i;
        }
        // A change of stiffness, an early cut or even poor conditioning
        // elsewhere in the same parcel must not stop this body's solve.
        auto owner=[&](const Link& e){return a[nodes[e.a].seed].body;};
        if(components.size()>1)std::stable_sort(links.begin(),links.end(),
            [&](const Link& x,const Link& y){return owner(x)<owner(y);});
        int next=0;
        for(auto& c:components){
            c.begin_link=next;
            while(next<int(links.size())&&owner(links[next])==c.body)integrate(links[next++]);
            c.end_link=next;
        }
    }
};
}
#include "section_elasticity.hpp"
#include "cohesion.hpp"
#include "separation.hpp"
#include "plasticity.hpp"
namespace matter {
// A motor may have queued a force while Jolt was still the motion
// owner. A broken lease hands only the as-yet unapplied loads to the
// component containing the actual witness. Other impacts are read-only.
static void return_pending(Structure& w,const vector<const Site*>& pending){
    if(pending.empty())return;
    auto& d=w.d;
    auto owners=inventory(d);
    vector<int> target(d.a.size(),-1);
    for(int k=0;k<int(owners.size());k++)target[d.a[owners[k].anchor].body-1]=k;
    vector<Wrench> delivery(owners.size());
    for(auto* s:pending){
        const Cell& c=d.a[s->cell];
        int k=target[c.body-1];
        Vec contact=c.p+carrier_axes(d,c).world(s->local);
        // An outstanding motor sample was estimated on the unsplit
        // parent. Only its remaining mass share is still in contact.
        float share=std::min(1.,double(owners[k].mg)/s->loaded_mg);
        delivery[k]+=Wrench::at(contact-owners[k].p,(s->impulse+s->force*d.par.dt)*share);
    }
    for(size_t k=0;k<owners.size();k++){
        if(!delivery[k].dot(delivery[k]))continue;
        Island& g=owners[k];
        Tensor t=inertia(d,g);
        Vec omega=g.axes.world(t.inverse().world(g.axes.local(delivery[k].m)));
        Vec drift=delivery[k].f/(g.mg*1.e-6f);
        for(int i:g.members){
            Cell& c=d.a[i];
            c.v+=drift+omega.cross(c.p-g.p);
            c.angular+=omega*intrinsic_moment(d,c);
            c.motion|=LOADED;
        }
    }
}
// Cache positive film sections in the first member's material frame.
// An opening updates both lip revisions before another solve. Never
// consult these samples for membership, contact admission or new bonds.
struct SectionCache {
    struct Seat {
        int64_t first,second;
        uint32_t rev_a,rev_b;
        float a,b,area;
        Vec delta,n,t,point,normal;
        int start,size;
    };
    std::unordered_map<uint64_t,Seat> seats;
    vector<Vec> rims;
    float rho=0;

    bool resolve(const Domain& d,int i,int j,Patch& patch){
        const Cell& a=d.a[i];const Cell& b=d.a[j];
        if(a.facet||b.facet)return section_at(d,i,j,patch);
        auto key=Domain::pair_key(a.uid,b.uid);
        auto frame=carrier_axes(d,a);
        Vec delta=frame.local(b.p-a.p),n=frame.local(b.normal),t=frame.local(b.tangent);
        const float eps2=sq(.06f*weld_epsilon);
        if(d.sections&&d.sections->rho==rho){
            auto it=d.sections->seats.find(key);
            if(it!=d.sections->seats.end()){
                const Seat& s=it->second;
                if(s.rev_a==a.revision&&s.rev_b==b.revision&&
                   s.first==a.mg&&s.second==b.mg&&s.a==a.area&&s.b==b.area&&
                   (s.delta-delta).norm2()<eps2&&
                   ((s.n-n).norm2()+(s.t-t).norm2())*(b.area+sq(d.par.depth(b)))<eps2){
                    patch.point=a.p+frame.world(s.point);patch.normal=frame.world(s.normal);
                    patch.area=s.area;
                    patch.rim.reserve(s.size);
                    auto begin=d.sections->rims.begin()+s.start;
                    for(int k=0;k<s.size;++k)patch.rim.push_back(a.p+frame.world(begin[k]));
                    // Retain the original local measurement, not a
                    // retransformed one that could drift on each reuse.
                    seats.emplace(key,s).first->second.start=int(rims.size());
                    rims.insert(rims.end(),begin,begin+s.size);
                    return true;
                }
            }
        }
        if(!section_at(d,i,j,patch))return false;
        // Near tangency or a sliver needs a fresh finite-area test.
        if(patch.area>weld_epsilon*(std::sqrt(a.area)+std::sqrt(b.area))){
            seats.emplace(key,Seat{a.mg,b.mg,a.revision,b.revision,a.area,b.area,patch.area,delta,n,t,
                frame.local(patch.point-a.p),frame.local(patch.normal),int(rims.size()),int(patch.rim.size())});
            for(Vec v:patch.rim)rims.push_back(frame.local(v-a.p));
        }
        return true;
    }
};
static void evolve_sections(Structure& w,Groups& groups){
    auto& d=w.d;auto& state=d.mechanics;
    state.regions=state.links=0;state.potential=state.max_flex=0;
    vector<uint8_t> active(d.a.size());
    SectionMesh mesh(w);
    for(auto& g:inventory(d)){
        inertia(d,g);
        observed_impulses(w,g);
        float relative=relative_load(w,g);
        if(g.members.size()<2||relative<=std::max(.0005f,g.mg*1.e-10f)){
            for(int i:g.members)d.a[i].flex={};
            continue;
        }
        active[d.a[g.anchor].body-1]=1;
        mesh.cells.insert(mesh.cells.end(),g.members.begin(),g.members.end());
    }
    if(mesh.cells.empty())return;
    each_joint(d,[&](int i,int j){
        if(!active[d.a[i].body-1])return;
        mesh.adjacent[i].push_back(j);mesh.adjacent[j].push_back(i);
    });
    mesh.pressure();mesh.group();
    auto cache=std::make_shared<SectionCache>();
    cache->rho=d.par.solid_rho;
    cache->seats.reserve(d.sections?d.sections->seats.size():mesh.cells.size());
    if(d.sections)cache->rims.reserve(d.sections->rims.size());
    // Interior neighbours condensed into the same elastic DOFs need no
    // polygon allocation. Every inter-region traction uses the real rim.
    for(int i:mesh.cells)for(int j:mesh.adjacent[i]){
        if(i>=j||mesh.assignment[i]==mesh.assignment[j])continue;
        Patch face;
        if(cache->resolve(d,i,j,face))mesh.add(i,j,face);
    }
    d.sections=std::move(cache);
    mesh.sections();
    state.regions=mesh.nodes.size();state.links=mesh.links.size();
    if(mesh.links.empty())return;
    Compliance response(mesh);
    Cohesion strength(mesh);
    // Re-equilibrate injured paths before allowing a neighbouring
    // ligament to take over. All passes read the same external loads.
    for(const auto& c:mesh.components)if(c.end_link>c.begin_link)
        for(int pass=0;pass<4;++pass){
            response.solve(c,pass?32:64);
            if(strength.update(c,response.x)<.015f||strength.events[c.body-1])break;
        }
    if(w.yield>0)permanent_strain(response,strength.events);
    response.publish();
    if(!strength.opened)return;
    d.indexed=0;
    auto& cuts=d.open_edges;
    std::sort(cuts.begin(),cuts.end());
    cuts.erase(std::unique(cuts.begin(),cuts.end()),cuts.end());
    vector<int> parent(d.a.size());
    for(auto& c:d.a)if(c.solid()&&strength.events[c.body-1]){
        parent[&c-d.a.data()]=c.body-1;
        c.motion=(c.motion&~LEASED)|FISSURED;
    }
    d.dirty=true;
    groups.build(d);d.islands=groups.count;
    release_motion(w,strength,parent);
}
}

