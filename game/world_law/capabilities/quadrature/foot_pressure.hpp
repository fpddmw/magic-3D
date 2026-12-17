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
    Vec center,moment;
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
static void local_pressure(const Domain& d,int first,const vector<int>& next,Vec com,Vec n,
        Vec u,Vec v,float speed,vector<Constraint>& contacts){
    if(speed<=0||!d.a[first].cohort)return;
    std::map<uint32_t,PressurePatch> feet;
    for(int k=0;k<int(contacts.size());++k){
        auto& hit=contacts[k];
        // Accept a distributed contact near the actual plane. Never
        // subtract this tolerance from the approach of an incoming foot.
        if(hit.separation>std::max(.00002f,.012f*d.par.h))continue;
        auto& c=d.a[hit.cell];
        auto& foot=feet[c.cohort];
        Vec r=hit.point-com;
        foot.center+=r;
        foot.points.push_back({k,std::min(c.area,d.par.volume(c)/d.par.h),r});
    }
    for(auto it=feet.begin();it!=feet.end();){
        auto& foot=it->second;
        if(foot.points.size()<3)it=feet.erase(it);
        else{foot.center=foot.center/float(foot.points.size());++it;}
    }
    if(feet.size()<2)return;
    for(int k=first;k>=0;k=next[k]){
        auto& c=d.a[k];
        auto dest=feet.find(c.cohort);
        if(dest==feet.end()){
            // New interstitial mass has no foot yet. Associate by distance
            // in the support plane, without creating a material connection.
            float best=1.e20f;
            for(auto it=feet.begin();it!=feet.end();++it){
                float cost=(c.p-com-it->second.center).cross(n).norm2();
                if(cost<best){best=cost;dest=it;}
            }
        }
        dest->second.add(c,com);
    }
    // A leaning region may overhang its own support. Enlarge only
    // that patch until the resultant lies over real contacts. Never
    // ask a distant joint to balance load that can be taken locally.
    for(int pass=0;pass<8;++pass){
        bool changed=false;
        for(auto it=feet.begin();it!=feet.end();){
            auto& foot=it->second;
            if(foot.project(u,v)){++it;continue;}
            if(feet.size()==1)return;
            auto best=feet.end();
            float cost=1.e20f;
            auto target=foot.moment/float(foot.mass);
            for(auto other=feet.begin();other!=feet.end();++other)if(other!=it){
                float dist=(other->second.center-target).cross(n).norm2();
                if(dist<cost){cost=dist;best=other;}
            }
            if(best==feet.end())return;
            auto& patch=best->second;
            float share=float(foot.points.size())/(foot.points.size()+patch.points.size());
            patch.center+=(foot.center-patch.center)*share;
            patch.mass+=foot.mass;
            patch.moment+=foot.moment;
            patch.points.insert(patch.points.end(),foot.points.begin(),foot.points.end());
            it=feet.erase(it);
            changed=true;
        }
        if(!changed)break;
    }
    for(auto& entry:feet){
        auto& foot=entry.second;
        if(!foot.project(u,v))return;
        for(auto& p:foot.points)if(p.load>0){
            contacts[p.site].j=p.load*speed;
            contacts[p.site].freedom=0;
        }
    }
}
}
