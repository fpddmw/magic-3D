#pragma once
namespace matter {
inline Basis tangent_basis(Vec n,Vec guide){
    Vec u=guide-n*n.dot(guide);
    if(u.norm2()<.0001f)u=orthogonal(n);
    u=u.unit();
    return {u,n,u.cross(n).unit()};
}
static Basis carrier_axes(const Domain& d,const Cell& c){
    if(c.facet)return d.facets[c.facet-1].axes;
    if(c.solid())return tangent_basis(c.normal.unit(),c.tangent);
    return {};
}
struct Lip {
    Vec n;float h;       // outward support relative to the current centre
    Vec at;float area;
    uint32_t event,peer;
    float side(Vec local)const{return n.dot(local)-h;}
};

// The same pair carries opposing planes in two co-moving material
// charts. Do not look up the current pose of the other body: it may
// have moved away or melted. A cell may own more than one exposed lip.
template<class F> static void each_lip(const Domain& d,const Cell& c,F visit){
    if(!(c.scar>0)||d.seams.empty())return;
    if(d.indexed!=d.seams.size()){
        d.sides.clear();
        for(size_t i=0;i<d.seams.size();++i)if(d.seams[i].face){
            auto key=d.seams[i].key;
            d.sides[uint32_t(key>>32)].push_back(int(i));
            d.sides[uint32_t(key)].push_back(int(i));
        }
        d.indexed=d.seams.size();
    }
    auto it=d.sides.find(c.uid);
    if(it==d.sides.end())return;
    auto chart=carrier_axes(d,c);
    for(int i:it->second){
        const Seam& s=d.seams[i];bool first=c.uid==uint32_t(s.key>>32);
        Vec n=first?s.out_first:s.out_second;
        Vec offset=(first?s.first:s.second)-c.rest;
        float depth=n.dot(offset);
        if(c.facet){
            auto& f=d.facets[c.facet-1];
            if(std::abs(f.shell.bound(n)-n.dot(f.shell.center)-depth)>weld_epsilon*2)continue;
        }else{
            // After material has retreated past this side there is no
            // old fracture at its new exterior. A remaining imprint is
            // not a second exposed face inside a different layer.
            float support=.5f*d.par.depth(c)*std::abs(n.y)+
                d.par.reach(c)*std::sqrt(std::max(0.f,1-sq(n.y)));
            if(depth< -weld_epsilon||depth>support+.14f*d.par.h)continue;
        }
        visit(Lip{chart.world(n).unit(),std::max(0.f,depth),c.p+chart.world(offset),s.area,s.face,
            first?uint32_t(s.key):uint32_t(s.key>>32)});
    }
}

// The two lips of an interior crack can still belong to one continuous
// body. Only a newly exposed interface can shed free debris. The world
// does not consult this optical classification to decide connectivity.
struct ExposureMap {
    std::unordered_map<uint32_t,uint32_t> owners;
    explicit ExposureMap(const Domain& d){
        if(d.seams.empty())return;
        for(auto& x:d.a)if(x.scar>0)owners.emplace(x.uid,x.body);
    }
    bool external(const Cell& c,const Lip& lip)const{
        auto it=owners.find(lip.peer);
        return it==owners.end()||it->second!=c.body;
    }
};

// Refining an existing chart must not anneal its older surfaces. Split
// the support of a stored finite patch at the refinement plane. Contact
// geometry is re-intersected before any live bond transmits a force.
inline void Domain::partition_seams(const Cell& a,const Cell& b,Vec n,float plane){
    if(seams.empty())return;
    const Vec base=facets[a.facet-1].chart;
    const size_t end=seams.size();
    for(size_t i=0;i<end;++i){
        Seam& s=seams[i];uint32_t u=s.key>>32,v=uint32_t(s.key);
        if(u!=a.uid&&v!=a.uid)continue;
        bool first=u==a.uid;
        Vec p=first?s.first:s.second;
        Vec normal=first?s.out_first:s.out_second;
        float signed_distance=n.dot(p-base)-plane;
        Vec tangent=n-normal*n.dot(normal);
        float half_width=tangent.length()*std::sqrt(s.area/pi);
        if(signed_distance<=-half_width)continue;
        uint32_t other=first?v:u;
        Seam child=s;
        child.key=pair_key(b.uid,other);
        if(first!=(b.uid<other)){
            std::swap(child.first,child.second);std::swap(child.out_first,child.out_second);
        }
        if(signed_distance>=half_width){s=child;continue;}
        float ratio=sat(.5f+.5f*signed_distance/half_width);
        child.area=s.area*ratio;
        s.area-=child.area;
        Vec dir=tangent.unit()*std::sqrt((s.area+child.area)/pi);
        (first?s.first:s.second)-=dir*ratio;
        (b.uid<other?child.first:child.second)+=dir*(1-ratio);
        seams.push_back(child);
    }
    indexed=0;
}

static float rim_distance(const Domain& d,const Cell& c,Vec p,float gap){
    each_lip(d,c,[&](const Lip& lip){gap=std::max(gap,lip.side(p-c.p));});
    return gap;
}
}
