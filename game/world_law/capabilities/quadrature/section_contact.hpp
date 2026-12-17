#pragma once
#include "section_forces.hpp"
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
    float gap,joint=0;
};

// Active against active: test finite supports, not the pressure kernel.
// The projection uses disc normals, face normals and the line between the
// two closest rims. It is a reduced contact manifold, not exact convex CCD.
static float extent_in(const Domain& d,const Cell& c,Vec n){
    if(c.facet)return d.facets[c.facet-1].support(n);
    float axial=std::min(1.f,std::abs(c.normal.dot(n)));
    float extent=.5f*d.par.depth(c)*axial+d.par.reach(c)*std::sqrt(1.f-axial*axial);
    if(c.scar>0){
        Vec cut=carrier_axes(d,c).world(c.cleavage);
        float alignment=cut.dot(n);
        if(alignment>.95f)extent=std::min(extent,std::max(0.f,c.cut_offset-c.cleavage.dot(c.rest))
            +d.par.h*std::sqrt(std::max(0.f,1.f-alignment*alignment)));
    }
    return extent;
}
static bool close_pair(const Domain& d,int i,int j,float margin,ContactPair& hit){
    const Cell& a=d.a[i];const Cell& b=d.a[j];
    Vec delta=b.p-a.p;
    hit={i,j,{}, {},-1.e10f};
    auto axis=[&](Vec n){
        if(n.norm2()<1.e-12f)return true;
        n=n.unit();
        if(n.dot(delta)<0)n=-n;
        float lo=extent_in(d,a,n),hi=extent_in(d,b,-n);
        float gap=delta.dot(n)-hi-lo;
        if(gap>margin)return false;
        if(gap>hit.gap){
            hit.n=n;hit.gap=gap;
            // Contact in the common plane, biased towards the smaller
            // footprint so a small load retains its actual lever arm.
            auto size=[&](const Cell& c){
                return c.facet?d.facets[c.facet-1].shell.radius:d.par.reach(c);
            };
            float t=size(a)/std::max(1.e-8f,size(a)+size(b));
            hit.position=a.p+delta*t+n*(lo+.5f*gap-t*delta.dot(n));
        }
        return true;
    };
    if(!axis(delta))return false;
    for(auto* c:{&a,&b}){
        if(c->facet){
            auto& f=d.facets[c->facet-1];
            for(int k=0;k<f.shell.count;k++)if(!axis(f.axes.world(f.shell.planes[k].n)))return false;
        }else{
            if(!axis(c->normal)||!axis(delta-c->normal*c->normal.dot(delta)))return false;
            if(c->scar>0&&!axis(carrier_axes(d,*c).world(c->cleavage)))return false;
        }
    }
    return hit.n.norm2()>.9f;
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
    auto test=[&](int i,int j,float r2){
        auto& x=a[i];auto& y=a[j];
        if(x.body==y.body||!can_meet(x)||!can_meet(y))return;
        auto size=[&](const Cell& c){
            return c.facet?d.facets[c.facet-1].shell.radius:std::hypot(d.par.reach(c),.5f*d.par.depth(c));
        };
        float margin=.025f*h+(x.v-y.v).length()*dt;
        if(r2>sq(size(x)+size(y)+margin))return;
        ContactPair hit;
        if(close_pair(d,i,j,margin,hit))hits.push_back(hit);
    };
    int count=0;
    for(int i=0;i<int(a.size());i++)if(can_meet(a[i])){
        if(a[i].facet)large.push_back(i);
        else count++;
    }
    if(count>1)d.grid.visit<Grid::Collide>(a,2.3f*h,[&](int i,int j,Vec,float d2){
        if(!a[i].facet&&!a[j].facet)test(i,j,d2);
    });
    for(int i:large)for(int j=0;j<int(a.size());j++)
        if((!a[j].facet||j>i)&&a[i].body!=a[j].body)test(i,j,(a[i].p-a[j].p).norm2());
    for(int pass=0;pass<5;++pass)for(size_t k=0;k<hits.size();++k){
        auto& hit=hits[pass%2?hits.size()-1-k:k];
        Motion& x=bodies[slot[a[hit.i].body-1]];
        Motion& y=bodies[slot[a[hit.j].body-1]];
        Vec p=hit.position,n=hit.n;
        float approach=n.dot(x.at(p)-y.at(p))-std::max(0.f,hit.gap)/dt;
        float mobility=x.mobility(p,n)+y.mobility(p,n);
        float j=std::max(-hit.joint,approach/mobility);
        hit.joint+=j;
        x.apply(p,-n*j);y.apply(p,n*j);
    }
    for(auto& hit:hits)if(hit.joint>0){
        int u=a[hit.i].body-1,v=a[hit.j].body-1;
        Motion& x=bodies[slot[u]];
        Motion& y=bodies[slot[v]];
        Vec p=hit.position,n=hit.n;
        Vec slip=x.at(p)-y.at(p);
        slip-=n*n.dot(slip);
        Vec dir=slip.unit();
        float grip=std::min(world.friction*hit.joint,slip.length()/(x.mobility(p,dir)+y.mobility(p,dir)));
        x.apply(p,-dir*grip);y.apply(p,dir*grip);
        Vec result=n*hit.joint+dir*grip;
        world.act(hit.i,p,-result);world.act(hit.j,p,result);
        world.flags[u]|=LOADED;world.flags[v]|=LOADED;
    }
}
}

