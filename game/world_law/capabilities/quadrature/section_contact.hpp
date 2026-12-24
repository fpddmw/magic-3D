#pragma once
#include "section_forces.hpp"
#include "grain_contact.hpp"
namespace matter {
// Temporary state of the same rigid projection used for a wet or growing
// section. A leased section is deliberately absent. Its contacts come from
// the physics space, including those against material-controlled proxies.
struct Motion {
    int first;
    Vec com,v,spin,correction;
    Tensor moment;
    Basis inv;
    float mass,drift;

    Vec at(Vec point)const{return v+spin.cross(point-com);}
    float mobility(Vec point,Vec normal)const{
        Vec arm=(point-com).cross(normal);
        return 1.f/mass+inv.world(arm).dot(arm);
    }
    void apply(Vec point,Vec j){
        v+=j/mass;
        spin+=inv.world((point-com).cross(j));
    }
};

struct ContactPair {
    int i,j;
    Vec n,position;
    float gap,joint=0,closing=0;
    Vec shear{};
    float area=0; // measured share of a face, never a point-contact area
};

// Active against active: test finite supports, not the pressure kernel.
// The projection uses disc normals, face normals and the line between the
// two closest rims. It is a reduced contact manifold, not exact convex CCD.
// Several axes use the same support. Resolve fracture planes once per
// pair, retaining all cuts, including those beyond the inline storage.
struct ContactExtent {
    const Domain& d;
    const Cell& c;
    const Crystal* facet=nullptr;
    float half=0,radius=0,span=0;
    struct Plane {Vec n;float h;};
    std::array<Plane,4> local;
    vector<Plane> extra;
    int size=0;
    ContactExtent(const Domain& side,const Cell& part):d(side),c(part){
        if(c.facet){facet=&d.facets[c.facet-1];return;}
        half=.5f*d.par.depth(c);radius=d.par.reach(c);
        if(!c.scar)return;
        span=std::hypot(radius,half);
        each_lip(d,c,[&](const Lip& l){
            if(size<4)local[size++]={l.n,l.h};
            else extra.push_back({l.n,l.h});
        });
    }
    float along(Vec n)const{
        if(facet)return facet->support(n);
        float extent=half*std::min(1.f,std::abs(c.normal.dot(n)))+radius*c.normal.cross(n).length();
        auto clamp=[&](const Plane& l){
            float t=n.dot(l.n);
            if(t>0)extent=std::min(extent,l.h*t+span*std::sqrt(std::max(0.f,1-t*t)));
        };
        for(int i=0;i<size;++i)clamp(local[i]);
        for(auto& l:extra)clamp(l);
        return extent;
    }
    float bound()const{return facet?facet->shell.radius:radius;}
};
static float extent_in(const Domain& d,const Cell& c,Vec n){
    return ContactExtent(d,c).along(n);
}
static bool close_pair(const Domain& d,int i,const Domain& peer,int j,float margin,ContactPair& hit){
    const Cell& a=d.a[i];const Cell& b=peer.a[j];
    Vec delta=b.p-a.p;
    hit={i,j,{}, {},-1.e10f};
    // An exterior supporting plane is a cheap conservative rejection.
    // The exact contact axes below still select the separating feature.
    auto outside=[&](const Domain& side,const Cell& v,const Domain& other,const Cell& point){
        if(!v.facet)return false;
        auto& f=side.facets[v.facet-1];
        int face=0;
        float distance=f.distance(v,point.p,face);
        float radius=point.facet?other.facets[point.facet-1].shell.radius:
            std::sqrt(sq(.5f*other.par.depth(point))+point.area/pi);
        return distance>margin+radius+weld_epsilon;
    };
    if(outside(d,a,peer,b)||outside(peer,b,d,a))return false;
    ContactExtent x(d,a),y(peer,b);
    float t=x.bound()/std::max(1.e-8f,x.bound()+y.bound());
    auto axis=[&](Vec n){
        if(n.norm2()<1.e-12f)return true;
        n=n.unit();
        if(n.dot(delta)<0)n=-n;
        float lo=x.along(n),hi=y.along(-n);
        float gap=delta.dot(n)-hi-lo;
        if(gap>margin)return false;
        if(gap>hit.gap){
            hit.n=n;hit.gap=gap;
            // Contact in the common plane, biased towards the smaller
            // footprint so a small load retains its actual lever arm.
            hit.position=a.p+delta*t+n*(lo+.5f*gap-t*delta.dot(n));
        }
        return true;
    };
    if(!axis(delta))return false;
    for(auto* c:{&a,&b}){
        auto& side=c==&a?d:peer;
        if(c->facet){
            auto& f=side.facets[c->facet-1];
            for(int k=0;k<f.shell.count;k++)if(!axis(f.axes.world(f.shell.planes[k].n)))return false;
        }else{
            if(!axis(c->normal)||!axis(delta-c->normal*c->normal.dot(delta)))return false;
            const auto& extent=c==&a?x:y;
            for(int k=0;k<extent.size;++k)if(!axis(extent.local[k].n))return false;
            for(auto& lip:extent.extra)if(!axis(lip.n))return false;
        }
    }
    return hit.n.norm2()>.9f;
}

// A shared section must fit inside BOTH occupied supports. A point or
// a line of tangency carries no tension. The parallel case admits an
// exact rim chord and a simple, bounded end face. Elsewhere intersect
// the plane of closest approach with both clipped material volumes.
static bool common_section(const Domain& d,int i,int j,Patch& patch){
    const Cell& a=d.a[i];const Cell& b=d.a[j];
    Vec delta=b.p-a.p,n=a.normal;
    float ra=d.par.reach(a),rb=d.par.reach(b);
    float ha=.5f*d.par.depth(a),hb=.5f*d.par.depth(b);
    if(!a.scar&&!b.scar&&n.cross(b.normal).norm2()<1.e-10f){
        float t=delta.dot(n);
        Vec radial=delta-n*t;
        float length=radial.length();
        float gap=std::abs(t)-ha-hb;
        if(gap>weld_epsilon||length>=ra+rb)return false;
        if(length>std::abs(ra-rb)&&length-ra-rb>gap){
            Vec dir=radial/length;
            float x=.5f*(length+ra-rb);
            float half=std::sqrt(std::max(0.f,std::min(sq(ra)-x*x,sq(rb)-sq(length-x))));
            float low=std::max(-ha,t-hb),high=std::min(ha,t+hb);
            if(low>=high||half<=0)return false;
            Vec center=a.p+dir*x+n*(.5f*(low+high));
            Vec u=n.cross(dir)*half,v=n*(.5f*(high-low));
            patch.rim={center-u-v,center+u-v,center+u+v,center-u+v};
            patch.point=center;patch.normal=dir;patch.area=2*half*(high-low);
            return patch.area>1.e-10f;
        }
        float z=.5f*(std::max(-ha,t-hb)+std::min(ha,t+hb));
        Vec center=a.p+n*z;
        auto axes=carrier_axes(d,a);
        patch.normal=t>=0?n:-n;
        if(length+std::min(ra,rb)<=std::max(ra,rb)+1.e-6f){
            if(ra>rb)center+=radial;
            float radius=std::min(ra,rb);
            patch.rim.reserve(rim_sides);
            for(auto pair:rim_circle)
                patch.rim.push_back(center+(axes.x*pair[0]+axes.z*pair[1])*radius);
            patch.point=center;patch.area=(rim_sides*.5f*std::sin(2*pi/rim_sides))*sq(radius);
            return patch.area>1.e-10f;
        }
    }
    ContactPair hit;
    if(!close_pair(d,i,d,j,weld_epsilon,hit))return false;
    patch.normal=hit.n;
    // Clip in a bounded plane. Face tolerances only absorb floating
    // point drift of coincident caps. Neither rim grows into a gap.
    // For a thin tilted deposit the midpoint of penetration may lie
    // outside the deposit itself. Slice the common interval instead.
    float z=delta.dot(hit.n);
    float low=std::max(-extent_in(d,a,-hit.n),z-extent_in(d,b,-hit.n));
    float high=std::min(extent_in(d,a,hit.n),z+extent_in(d,b,hit.n));
    if(low>high+weld_epsilon)return false;
    float span=ra+ha+weld_epsilon;
    Vec u=orthogonal(hit.n)*span,v=hit.n.cross(u);
    auto slice=[&](float height){
        Vec center=a.p+hit.n*height;
        patch.rim={center-u-v,center+u-v,center+u+v,center-u+v};
        trim_film(d,a,patch.rim);
        if(patch.rim.size()<3)return false;
        trim_film(d,b,patch.rim);
        return patch.measure();
    };
    // On inclined rims the intersection may be confined to one end
    // of the common interval. Each fallback is still clipped to BOTH.
    return slice(.5f*(low+high))||slice(low)||slice(high);
}

// Clip both support features onto the same tangent plane. A tilted tip
// has a small real lever arm. A flat sole has several. Never use the
// interior section at the midpoint of a deep overlap as a footprint.
static bool pressure_rim(const Domain& x,const Domain& y,ContactPair& hit,Patch& q){
    auto& a=x.a[hit.i];auto& b=y.a[hit.j];
    auto span=[](const Domain& d,const Cell& c){
        return c.facet?d.facets[c.facet-1].shell.radius:d.par.reach(c)+.5f*d.par.depth(c);
    };
    Vec n=hit.n,p=hit.position;
    Vec u=orthogonal(n)*(span(x,a)+span(y,b)),v=n.cross(u);
    q.rim={p-u-v,p+u-v,p+u+v,p-u+v};
    auto trim=[&](const Domain& d,const Cell& c,Vec side){
        Vec move=side*(.5f*hit.gap+.5f*weld_epsilon);
        if(c.facet){
            auto& f=d.facets[c.facet-1];
            for(int k=0;k<f.shell.count&&q.rim.size()>2;++k){
                auto w=boundary_at(f,c,k);
                w.d+=w.n.dot(move);
                clip(q.rim,w);
            }
        }else{
            for(auto& r:q.rim)r-=move;
            trim_film(d,c,q.rim);
            for(auto& r:q.rim)r+=move;
        }
    };
    trim(x,a,n);trim(y,b,-n);
    if(q.rim.empty())return false;
    // A point can transmit compression, even though it cannot conduct
    // significant heat or become a tensile connection.
    if(!q.measure()){
        q.point={};
        for(Vec r:q.rim)q.point+=r;
        q.point=q.point/float(q.rim.size());
    }
    hit.position=q.point;
    return true;
}
static void sample_pressure(vector<ContactPair>& hits,ContactPair hit,const Patch& q,float h){
    if(q.area<sq(.025f*h)){
        hits.push_back(hit);
        return;
    }
    int start=int(hits.size());
    // Trace the extremities of the measured footprint. Each additional
    // point sees the impulse already applied at all previous points.
    Vec u=(q.rim[0]-q.point).unit(),v=hit.n.cross(u);
    for(Vec dir:{u,-u,v,-v}){
        Vec best=q.point;
        for(Vec p:q.rim)if((p-best).dot(dir)>0)best=p;
        bool separate=true;
        for(int k=start;k<int(hits.size());++k)
            if((hits[k].position-best).norm2()<sq(.01f*h))separate=false;
        if(separate){
            hit.position=best;
            hits.push_back(hit);
        }
    }
}
static void project_gap(const ContactPair& hit,Motion& x,Motion& y,float h){
    float depth=-hit.gap-weld_epsilon*.5f-hit.n.dot(y.correction-x.correction);
    if(depth<=0)return;
    Vec shift=hit.n*std::min(.18f*h,depth);
    x.correction-=shift*(y.mass/(x.mass+y.mass));
    y.correction+=shift*(x.mass/(x.mass+y.mass));
}
static void project_pressure(ContactPair& hit,Motion& x,Motion& y,float dt,bool first){
    Vec p=hit.position,n=hit.n;
    float approach=n.dot(x.at(p)-y.at(p))-std::max(0.f,hit.gap)/dt;
    if(first)hit.closing=std::max(0.f,approach);
    float mobility=x.mobility(p,n)+y.mobility(p,n);
    float j=std::max(-hit.joint,approach/mobility);
    hit.joint+=j;
    x.apply(p,-n*j);y.apply(p,n*j);
}
static Vec project_friction(ContactPair& hit,Motion& x,Motion& y,float friction){
    if(hit.joint==0&&hit.shear.norm2()==0)return {};
    Vec p=hit.position,n=hit.n;
    Vec slip=x.at(p)-y.at(p);
    slip-=n*n.dot(slip);
    Vec dir=slip.unit();
    Vec total=(hit.shear+dir*(slip.length()/(x.mobility(p,dir)+y.mobility(p,dir)))).limit(friction*hit.joint);
    Vec change=total-hit.shear;
    x.apply(p,-change);y.apply(p,change);
    hit.shear=total;
    return hit.n*hit.joint+total;
}

// Two frozen proxies do not generate a Jolt manifold. Resolve only these
// pairs here. Apply a common impulse at a common point for zero net torque.
// A compressive contact cannot turn into a material bond.
static void active_contacts(Structure& world,vector<Motion>& bodies,float dt){
    if(bodies.size()<2)return;
    auto& d=world.d;
    auto& a=d.a;
    vector<int> slot(a.size(),-1);
    for(int m=0;m<int(bodies.size());m++)slot[a[bodies[m].first].body-1]=m;
    vector<ContactPair> hits;
    vector<int> large;
    const float h=d.par.h;
    auto can_meet=[&](const Cell& c){return c.solid()&&slot[c.body-1]>=0;};
    auto size=[&](const Cell& c){
        return c.facet?d.facets[c.facet-1].shell.radius:std::hypot(d.par.reach(c),.5f*d.par.depth(c));
    };
    auto test=[&](int i,int j,float r2){
        auto& x=a[i];auto& y=a[j];
        if(x.body==y.body||!can_meet(x)||!can_meet(y))return;
        float margin=.025f*h+(x.v-y.v).length()*dt;
        if(r2>sq(size(x)+size(y)+margin))return;
        ContactPair hit;
        if(!close_pair(d,i,d,j,margin,hit))return;
        Patch q;
        if((x.facet||y.facet)&&pressure_rim(d,d,hit,q))sample_pressure(hits,hit,q,h);
        else hits.push_back(hit);
    };
    int count=0;
    for(int i=0;i<int(a.size());i++)if(can_meet(a[i])){
        if(a[i].facet)large.push_back(i);
        else count++;
    }
    if(count>1)d.grid.visit<Grid::Collide>(a,2.3f*h,[&](int i,int j,Vec,float d2){
        if(!a[i].facet&&!a[j].facet)test(i,j,d2);
    });
    if(!large.empty()){
        if(count<=1)d.grid.index(a,2.3f*h);
        auto swept=[&](int i){return can_meet(a[i])?size(a[i])+a[i].v.length()*dt:-1.f;};
        auto coverage=d.grid.footprints(a,swept);
        for(int i:large)for(int j:coverage.near(a[i].p,swept(i)+.025f*h))
            if((!a[j].facet||j>i)&&a[i].body!=a[j].body)test(i,j,(a[i].p-a[j].p).norm2());
    }
    for(int pass=0;pass<5;++pass)for(size_t k=0;k<hits.size();++k){
        auto& hit=hits[pass%2?hits.size()-1-k:k];
        Motion& x=bodies[slot[a[hit.i].body-1]];
        Motion& y=bodies[slot[a[hit.j].body-1]];
        project_pressure(hit,x,y,dt,pass==0);
        if(a[hit.i].facet||a[hit.j].facet){
            project_friction(hit,x,y,world.friction);
            project_gap(hit,x,y,h);
        }
    }
    for(auto& hit:hits)if(hit.joint>0){
        int u=a[hit.i].body-1,v=a[hit.j].body-1;
        Motion& x=bodies[slot[u]];
        Motion& y=bodies[slot[v]];
        Vec p=hit.position;
        Vec impulse=project_friction(hit,x,y,world.friction);
        float dissipated=.5f*hit.joint*hit.closing;
        float fraction=y.mass/(x.mass+y.mass);
        world.record(hit.i,p,-impulse,dissipated*fraction);
        world.record(hit.j,p,impulse,dissipated*(1-fraction));
        Vec relative=y.at(p)-x.at(p);
        Vec slip=relative-hit.n*relative.dot(hit.n);
        // One inter-section observation, however many solver iterations.
        world.d.observe(hit.j,p,hit.n,slip,hit.joint,hit.shear.length(),dissipated,
            std::max(0.f,-slip.dot(hit.shear)),2);
        world.flags[u]|=LOADED;world.flags[v]|=LOADED;
    }
}
}

