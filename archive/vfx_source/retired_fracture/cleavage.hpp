#pragma once
// Included by bearing.hpp after solving the finite load section.
namespace matter {
static void mark_plane(const Domain& d,Cell& c,const SectionTest& cut,Vec outward){
    Basis axes=carrier_axes(d,c);
    c.cleavage=axes.local(outward);
    c.cut_offset=c.cleavage.dot(c.rest)+outward.dot(cut.point-c.p);
}
struct CleavedRegion {
    int source;
    Crystal first,second;
    Cell l,r;
};
// Intersect both half spaces before touching the original chart. The new
// free face is a wall of the same polyhedron used for heat and collision.
static bool bisect(const Domain& d,int i,const SectionTest& cut,Vec spin,CleavedRegion& pair){
    auto& c=d.a[i];
    auto& f=d.facets[c.facet-1];
    Vec axis=f.axes.local(cut.n);
    Vec root=f.origin(c);
    float offset=cut.n.dot(cut.point-root);
    auto& s=f.shell;
    float radius=2*(s.center.length()+s.radius);
    pair.source=i;
    pair.first=pair.second=f;
    Planes pp;
    pp.copy(s);
    if(!pp.add(axis,offset)||!pp.intersect(pair.first.shell,radius))return false;
    pp.copy(s);
    if(!pp.add(-axis,-offset)||!pp.intersect(pair.second.shell,radius))return false;
    double v1=pair.first.shell.volume,v2=pair.second.shell.volume;
    if(std::abs((v1+v2)-s.volume)>.003*s.volume)return false;
    int64_t mass=std::llround(c.mg*v1/(v1+v2));
    if(!mass||mass>=c.mg)return false;
    Cell& a=pair.l;Cell& b=pair.r;
    a=b=c;
    a.mg=mass;b.mg-=mass;
    a.energy=std::max(-d.par.latent*mass,c.energy+b.mg*d.par.latent);
    b.energy-=a.energy;
    float u=double(mass)/c.mg;
    a.contact_flux*=u;b.contact_flux-=a.contact_flux;
    pair.first.place(a,root);pair.second.place(b,root);
    for(auto* side:{&pair.first,&pair.second}){
        side->prior.count=0;side->sealed=true;side->pinned=0;
    }
    partition_motion(a,b,b.p-a.p,spin,pair.first.shell.intrinsic,pair.second.shell.intrinsic);
    a.bond_area*=u;b.bond_area-=a.bond_area;
    return true;
}
static bool separate(Domain& d,const Island& g,const SectionTest& cut){
    vector<int> sides[2];
    vector<CleavedRegion> pending;
    // Cut cells of the same continuous skin along a material-space
    // contour. A sub-pitch irregularity can move one lamina across the
    // line, never create or remove mass. Crystals use the exact plane.
    for(int i:g.members){
        const auto& c=d.a[i];
        if(cut.joint){
            sides[c.cohort==cut.joint?0:1].push_back(i);
            continue;
        }
        float at=cut.n.dot(c.p-cut.point);
        if(c.facet){
            auto& f=d.facets[c.facet-1];
            float depth=std::min(at+f.support(cut.n),f.support(-cut.n)-at);
            if(depth>.04f*d.par.h){
                pending.emplace_back();
                if(!bisect(d,i,cut,g.spin,pending.back()))return false;
                sides[0].push_back(i);
                sides[1].push_back(int(d.a.size()+pending.size()-1));
                continue;
            }
        }else{
            Vec q=c.rest*(.72f/d.par.h);
            at+=d.par.h*(.57f*std::sin(1.7f*q.x+q.z+.9f*q.y)+.27f*std::sin(2.3f*q.z-q.y));
        }
        sides[at>0].push_back(i);
    }
    if(sides[0].empty()||sides[1].empty())return false;
    if(d.facets.size()+pending.size()>facet_limit||d.a.size()+pending.size()>point_limit)return false;
    for(auto& pair:pending){
        auto& cell=d.a[pair.source];
        cell=pair.l;
        d.facets[cell.facet-1]=pair.first;
        d.facets.push_back(pair.second);
        pair.r.facet=uint32_t(d.facets.size());
        pair.r.uid=d.next_id++;
        d.inherit_edges(cell.uid,pair.r.uid);
        d.a.push_back(pair.r);
    }
    uint32_t fracture=d.next_id++;
    for(int k=0;k<2;k++){
        auto& side=sides[k];
        uint32_t body=*std::min_element(side.begin(),side.end())+1;
        Vec outward=k?-cut.n:cut.n;
        for(int i:side){
            auto& c=d.a[i];
            c.body=body;
            c.motion=(c.motion&~LEASED)|PARTED;
            if(!cut.on_joint(i))continue;
            float gap=outward.dot(cut.point-c.p);
            if(c.facet)gap-=d.facets[c.facet-1].support(outward);
            float exposed=1.f-fade(.54f,1.23f,gap/d.par.h);
            if(cut.joint||gap<1.89f*d.par.h)c.damage=0;
            if(exposed<=0)continue;
            c.face_id=fracture;c.scar=exposed;
            mark_plane(d,c,cut,outward);
            c.feed_key=0;
        }
    }
    d.dirty=true;
    return true;
}

// Localise part of the contact momentum already in the parent. The two
// reactions share one world point, giving exactly zero net linear and
// angular impulse. Bound relative release by the measured approach;
// a static load or a solved Jolt contact cannot inject rebound energy.
static void transfer_impact(Domain& d,const Island& g,const Spall& impact){
    if(impact.speed<=0||impact.impulse<=0)return;
    Island halves[2];
    for(int k:g.members){
        int side=!std::binary_search(impact.members.begin(),impact.members.end(),k);
        halves[side].add(d.a[k],k);
    }
    Vec at=impact.zone.center,n=impact.zone.axis;
    Vec spin[2];float mobility=0;
    for(int i=0;i<2;++i){
        auto& part=halves[i];
        if(!part.mg)return;
        part.frame(d);
        auto inv=inertia(d,part).inverse();
        Vec arm=part.axes.local((at-part.p).cross(n));
        spin[i]=part.axes.world(inv.world(arm));
        mobility+=1.e6f/part.mg+inv.world(arm).dot(arm);
    }
    float j=std::min(.22f*impact.impulse,.45f*impact.speed/mobility);
    for(int i=0;i<2;++i){
        auto& part=halves[i];
        float magnitude=i?-j:j;
        Vec linear=n*(magnitude*1.e6f/part.mg),extra=spin[i]*magnitude;
        for(int k:part.members){
            auto& c=d.a[k];
            c.v+=linear+extra.cross(c.p-part.p);
            c.angular+=extra*intrinsic_moment(d,c);
        }
    }
}

// Open only the failed material contacts. Union-find runs afterwards on
// the same edges, so one crack can stop without creating a rigid shard.
// The two lips record distances in their own moving material frames.
static void open_ligament(Domain& d,const Island& g,const SectionTest& cut){
    uint32_t fracture=d.next_id++;
    vector<uint64_t> edges;
    bool local=!cut.impact.members.empty();
    if(local)transfer_impact(d,g,cut.impact);
    for(auto [i,j]:cut.links){
        auto& x=d.a[i];auto& y=d.a[j];
        edges.push_back(Domain::pair_key(x.uid,y.uid));
        for(int k:{i,j}){
            auto& c=d.a[k];
            if(c.face_id==fracture)continue;
            Vec outward=k==i?cut.n:-cut.n;
            c.damage=0;c.scar=1;c.face_id=fracture;
            c.feed_key=0;
            if(!local)mark_plane(d,c,cut,outward);
            else {
                SectionTest rim;
                rim.point=(x.p+y.p)*.5f;
                Vec n=cut.impact.zone.outward(rim.point);
                mark_plane(d,c,rim,k==i?n:-n);
            }
        }
    }
    for(int k:g.members)d.a[k].motion=(d.a[k].motion&~LEASED)|FISSURED;
    d.open_edges.insert(d.open_edges.end(),edges.begin(),edges.end());
    std::sort(d.open_edges.begin(),d.open_edges.end());
    d.open_edges.erase(std::unique(d.open_edges.begin(),d.open_edges.end()),d.open_edges.end());
    d.dirty=true;
}

static void damage_section(Structure& world,Island& g,const SectionTest& cut){
    auto& d=world.d;
    float h=d.par.h;
    bool failed=false;
    for(int k:g.members){
        if(!cut.on_joint(k))continue;
        auto& c=d.a[k];
        float location=cut.n.dot(c.p-cut.point);
        float distance=std::abs(location);
        if(c.facet)distance-=d.facets[c.facet-1].support(location>0?-cut.n:cut.n);
        float local=!cut.boundary.empty()?1.f:1-fade(.45f,1.85f,distance/h);
        if(local<=0)continue;
        c.stress=cut.ratio*local;
        float overload=std::max(0.f,c.stress-1);
        if(overload<=0)continue;
        float side=(c.p-cut.point).dot(cut.tensile)/std::max(h,cut.radius);
        float dose=d.par.dt*world.rate*overload*(1.f+.24f*overload);
        c.damage=sat(c.damage+dose*std::clamp(1+side,.35f,1.55f));
        if(!c.scar){
            if(cut.impact.members.empty())mark_plane(d,c,cut,cut.n);
            else{
                SectionTest rim;
                const auto& zone=cut.impact.zone;
                Vec n=zone.outward(c.p);
                rim.point=c.p-n*zone.rim(c.p);
                mark_plane(d,c,rim,n);
            }
        }
        failed|=c.damage>=1;
    }
    if(!failed)return;
    if(!cut.links.empty())open_ligament(d,g,cut);
    else separate(d,g,cut);
}
}

