#pragma once
namespace matter {
// The radius and approaching speed come from the contact witness, never
// from the construction. Compare splitting stress and punching shear with
// the general section result; the same collision cannot damage both twice.
static void examine_impact(const Structure& world,const Island& g,const LoadPaths& paths,SectionTest& best){
    auto& d=world.d;
    int id=d.a[g.anchor].body-1;
    float h=d.par.h;
    for(const auto& hit:world.loads[id]){
        float j=hit.impulse.length();
        if(hit.radius<=0||j<=0||hit.solved)continue;
        float r=std::max(hit.radius,1.32f*h);
        float force=j/d.par.dt;
        float pressure=force/(pi*sq(r));
        if(pressure<world.strength)continue;
        Vec n=hit.impulse.unit();
        auto& touched=d.a[hit.cell];
        // The impulse was applied before rigid projection. Track the point
        // with its host instead of leaving a stationary hole in moving ice.
        Vec point=touched.p+carrier_axes(d,touched).world(hit.local);
        ImpactZone zone{point,n,r};
        const auto& contacts=paths.contacts[id];
        vector<int> label(d.a.size(),-1);
        auto root=[&](int k){
            while(label[k]!=k){label[k]=label[label[k]];k=label[k];}
            return k;
        };
        for(int k:g.members){
            auto& c=d.a[k];
            float extent=c.facet?d.facets[c.facet-1].shell.radius:0;
            if(zone.rim(c.p)<=0&&extent<=r)label[k]=k;
        }
        if(label[hit.cell]<0)continue;
        for(auto [a,b]:contacts)if(label[a]>=0&&label[b]>=0){
            int l=root(a),r=root(b);
            label[std::max(l,r)]=std::min(l,r);
        }
        int origin=root(hit.cell);
        SectionTest trial;
        auto& local=trial.impact;
        local.zone=zone;
        local.speed=hit.speed;
        local.impulse=j;
        float boundary=0,volume=0;
        for(int k:g.members){
            auto& c=d.a[k];
            if(label[k]>=0&&root(k)==origin){
                local.members.push_back(k);
                volume+=d.par.volume(c);
            }
        }
        if(local.members.size()<3||volume*d.par.solid_rho>g.mg*1.e-6*.42)continue;
        for(auto [i,k]:contacts){
            bool a=label[i]>=0&&root(i)==origin,b=label[k]>=0&&root(k)==origin;
            if(a==b)continue;
            trial.links.emplace_back(a?i:k,a?k:i);
            trial.boundary.push_back(i);trial.boundary.push_back(k);
        }
        if(trial.links.empty())continue;
        trial.sort_boundary();
        for(int k:trial.boundary){
            auto& c=d.a[k];
            if(c.facet)continue;
            float v=d.par.volume(c);
            boundary+=v*(1-.62f*c.damage)/std::max(h*1.7f,2*d.par.reach(c));
        }
        if(boundary<.5f*h*h)continue;
        float shear=force/boundary;
        // Spread the incident pressure through increasing material depth.
        // The through-thickness shear and lateral tensile response share
        // one utilization measure. Ignore unresolved sub-pitch footprints.
        // Invert the swept cone volume. Treating the widened back as
        // a cylinder of entry radius badly overestimates wall thickness.
        float spread=ImpactZone::slope;
        float thickness=(std::cbrt(r*r*r+3*spread*volume/pi)-r)/spread;
        float splitting=pressure/(1.f+thickness/(2*r));
        trial.ratio=std::hypot(shear/world.shear,splitting/world.strength);
        if(trial.ratio<=best.ratio)continue;
        trial.point=point;trial.n=n;trial.radius=r;trial.area=boundary;
        best=std::move(trial);
    }
}
}
