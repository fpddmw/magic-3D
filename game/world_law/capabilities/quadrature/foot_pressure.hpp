#pragma once
// Included by section_forces.hpp after the finite contact record.
namespace matter {
// Start a coplanar unilateral solve near the local self-weight. Several
// independently supported regions may have just acquired their first
// bond. The total normal impulse alone cannot distinguish their reactions.
// Use the projected centre of each tributary mass where a non-negative
// pressure distribution is possible. This is a warm start only: no force
// is added to the member and the ordinary contact limits remain active.
struct PressurePatch {
    struct Point {
        int site;
        float area;
        Vec arm;
        float load=0;
    };
    vector<Point> points;
    Vec moment;
    double mass=0;
    void add(const Cell& c,Vec origin){
        float kg=c.mg*1.e-6f;
        moment+=(c.p-origin)*kg;
        mass+=kg;
    }
    bool project(Vec u,Vec v){
        if(points.size()<3||mass<=0)return false;
        for(auto& p:points)p.load=0;
        Vec target=moment/float(mass);
        // Minimise squared pressure with three equilibrium conditions.
        // Remove tension from the active set and solve again. Singular
        // lines and centres outside the footprint use the full manifold.
        for(int pass=0;pass<8;pass++){
            double a=0,b=0,c=0,d=0,e=0,f=0;
            for(auto& p:points)if(p.load>=0){
                Vec r=p.arm-target;
                double x=r.dot(u),y=r.dot(v);
                a+=p.area;b+=x*p.area;c+=y*p.area;
                d+=x*x*p.area;e+=x*y*p.area;f+=y*y*p.area;
            }
            double l=d*f-e*e,m=e*c-b*f,q=b*e-c*d;
            double det=a*l+b*m+c*q;
            if(!(det>1.e-9*a*d*f))return false;
            bool fit=true;
            for(auto& p:points)if(p.load>=0){
                Vec r=p.arm-target;
                p.load=(l+m*r.dot(u)+q*r.dot(v))*p.area*mass/det;
                if(p.load<0){p.load=-1;fit=false;}
            }
            if(fit)return true;
        }
        return false;
    }
};
static void local_pressure(const Domain& d,int first,const vector<int>& next,Vec com,float length,
        Vec u,Vec v,float speed,vector<Constraint>& contacts){
    if(speed<=0)return;
    // Distribute the normal component of self-weight over the resolved
    // footprint. Formation order is not a load path. Use a continuous
    // bilinear partition so one support cannot collect the mass of a
    // distant overhang on the basis of a shared birth id.
    struct Bin {float area=0,mass=0;};
    using Bins=std::unordered_map<uint64_t,Bin>;
    Bins bins;
    PressurePatch foot;
    float spacing=std::max(d.par.h*2.f,length);
    auto share=[&](Vec r,auto visit){
        float x=r.dot(u)/spacing,y=r.dot(v)/spacing;
        int i=int(std::floor(x)),j=int(std::floor(y));
        x-=i;y-=j;
        for(int a=0;a<2;a++)for(int b=0;b<2;b++){
            float weight=(a?x:1-x)*(b?y:1-y);
            uint64_t key=(uint64_t(uint32_t(i+a))<<32)|uint32_t(j+b);
            if(weight>0)visit(key,weight);
        }
    };
    float total=0;
    for(int k=0;k<int(contacts.size());++k){
        auto& hit=contacts[k];
        if(hit.separation>std::max(.00002f,.012f*d.par.h))continue;
        auto& c=d.a[hit.cell];
        float area=std::min(c.area,d.par.volume(c)/d.par.h);
        Vec r=hit.point-com;
        foot.points.push_back({k,area,r});
        total+=area;
        share(r,[&](uint64_t key,float weight){bins[key].area+=area*weight;});
    }
    if(foot.points.size()<3||total<=0)return;
    float overhang=0;
    for(int k=first;k>=0;k=next[k]){
        auto& c=d.a[k];
        foot.add(c,com);
        share(c.p-com,[&](uint64_t key,float weight){
            auto it=bins.find(key);
            float portion=c.mg*1.e-6f*weight;
            if(it!=bins.end())it->second.mass+=portion;
            else overhang+=portion;
        });
    }
    // Only the unbacked share is spread over the whole contact plane.
    // Then enforce the exact force and first moment with no tension.
    for(auto& p:foot.points){
        float pressure=overhang/total;
        share(p.arm,[&](uint64_t key,float weight){
            auto& bin=bins.at(key);
            if(bin.area>0)pressure+=weight*bin.mass/bin.area;
        });
        p.area*=pressure;
    }
    if(!foot.project(u,v))return;
    for(auto& p:foot.points)if(p.load>0){
        contacts[p.site].j=p.load*speed;
        contacts[p.site].freedom=0;
    }
}
}
