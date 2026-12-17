#pragma once
#include "space.hpp"
#include "wet_contact.hpp"

namespace matter {
// A boundary restricts an already authorised operation. Neither the
// boundary nor its quadrature owns a reservoir or a second phase field.
struct HeatInterface {
    enum Kind { Volume, Surface, Bed, Phase, Contact };
    int kind=Volume;
    double fluence=0; // microjoules / m² in THIS paid interval
    float resistance=0, radius=0, curvature=0;
    Vec start,end,axis;
    // A finite participant can also equilibrate liquid sensible heat
    // without reaching a phase boundary. Negative means latent mode.
    double equilibrium=-1;

    void read(Reader& r){
        if(!r.left)return; // original volume packets
        kind=r.integer(Contact);
        fluence=r.real();resistance=r.real();
        check(kind>0&&fluence>0&&resistance>=0);
        if(kind!=Contact)return;
        start=r.vec();end=r.vec();axis=r.vec();radius=r.real();curvature=r.real();
        check(radius>0&&curvature>=0&&std::abs(axis.norm2()-1)<.01f);
        if(r.left)equilibrium=r.real();
    }

    // Intersect the paid sphere and the actual contact cap in TIME.
    // A union of their bounds would double-count fast movement.
    float aperture=0;
    static bool clip_ball(Vec q,Vec travel,float r,float& t0,float& t1){
        float v2=travel.norm2();
        if(v2<=1.e-12f)return q.norm2()<=sq(r);
        float dot=q.dot(travel);
        float disc=dot*dot-v2*(q.norm2()-sq(r));
        if(disc<=0)return false;
        float root=std::sqrt(disc);
        t0=std::max(t0,(dot-root)/v2);t1=std::min(t1,(dot+root)/v2);
        return t1>t0;
    }

    // Project the occupied patch onto a moving tangent plane. Clip its
    // duration analytically by the circular footprint, including partial
    // entry and departure. More substeps cannot multiply time or power.
    float residence(Vec p,float support,float h,Vec donor)const{
        Vec q=p-start, travel=end-start;
        float y=q.dot(axis),dy=travel.dot(axis);
        q-=axis*y;travel-=axis*dy;
        float t0=0,t1=1;
        if(!clip_ball(donor-start,end-start,aperture,t0,t1))return 0;
        float cap=radius;
        if(curvature>0){
            float depth=std::clamp(y+support-.5f*dy,0.f,curvature);
            cap=std::min(cap,std::sqrt(depth*(2*curvature-depth)));
        }
        if(cap<=0||!clip_ball(q,travel,cap,t0,t1))return 0;
        float low=-support,high=h+support;
        if(std::abs(dy)>1.e-7f){
            float a=(y-high)/dy,b=(y-low)/dy;
            t0=std::max(t0,std::min(a,b));t1=std::min(t1,std::max(a,b));
        }else if(y<low||y>high)return 0;
        return std::max(0.f,t1-t0);
    }
};

struct HeatFace {
    Vec outward;
    float area=0; // physical area allocated to this sample
    float coupling=0;
    int receiver=-1;
};

// Use the same finite footprints as contact and transport. In particular,
// a neighbouring ice layer is a possible thermal resistance, not a new
// exposed free surface on every deeper liquid sample.
inline HeatFace heat_face(const Domain& d,const HeatInterface& gate,int i,
                          Vec outward,float neighbourhood,float reach,const vector<int>& facets){
    const auto& par=d.par;
    const auto& c=d.a[i];
    float h=par.h;
    const Vec up{0,1,0};
    float half=c.solid()?extent_in(d,c,-up):par.reach(c);
    float clearance=c.p.y-par.bed-half;
    bool seated=clearance<=.08f*h;
    bool surface=gate.kind==HeatInterface::Surface;
    bool bed=gate.kind==HeatInterface::Bed;
    bool phase=gate.kind==HeatInterface::Phase;
    bool touch=gate.kind==HeatInterface::Contact;
    if(bed)outward=-up;
    if(surface&&seated)outward=up;
    if(touch)outward=gate.axis;
    if(outward.norm2()<.5f)outward=up;
    float footprint=c.solid()?c.area:std::pow(par.volume(c),2.f/3.f);
    float overlap=footprint;
    float weight=1,solid_path=0;
    float nearest=std::numeric_limits<float>::max();
    int adjacent=-1,receiver=-1;
    float target=sq(1.36f*h);
    Vec bridge;
    // A compact, normalised planar kernel apportions overlapping disks.
    // Include unselected neighbours in occlusion and occupied area.
    const float radius=1.65f*h;
    auto across=[&](int j,float d2,float along,float radial2,const WetContact* known=nullptr){
        const Cell& other=d.a[j];
        const Cell& s=c.solid()?c:other;
        const Cell& l=c.solid()?other:c;
        float extent=par.reach(l);
        auto hit=known?*known:wet_contact(d,s,l.p,extent+.14f*h);
        float gap=hit.gap-extent;
        if(gap>.14f*h)return;
        // Material can only merge inside the same capture and provenance.
        // A solid on another tag can still conduct through a real touch.
        bool same=other.serial==c.serial&&other.material_mask==c.material_mask;
        bool wrong_side=c.solid()&&(bed||touch)&&hit.normal.dot(outward)<0;
        if(same&&!wrong_side&&!other.facet&&d2<target){
            target=d2;receiver=j;
        }
        if(!phase&&(along<-.025f*h||radial2>sq(.96f*h)))return;
        if(gap>.075f*h)return;
        float metric=std::abs(gap)+.02f*std::min(h,std::sqrt(d2));
        if(metric>=nearest)return;
        nearest=metric;adjacent=j;
        bridge=c.solid()?hit.normal:-hit.normal;
        solid_path=par.depth(s);
    };
    d.grid.nearby(c.p,reach,[&](int j){
        if(j==i)return;
        const Cell& other=d.a[j];
        if(other.facet&&!c.solid())return;
        Vec delta=other.p-c.p;
        float d2=delta.norm2();
        if(d2>=sq(reach))return;
        float along=delta.dot(outward);
        float radial2=std::max(0.f,d2-sq(along));
        if(c.solid()==other.solid()){
            if(std::abs(along)<.42f*h&&radial2<sq(radius)){
                float portion=other.solid()?other.area:std::pow(par.volume(other),2.f/3.f);
                overlap+=portion*sq(1-radial2/sq(radius));
            }
            // A buried point may not be chilled from above through a
            // second layer of the same phase. Apply the same test below.
            if(!phase&&along>.39f*h){
                // A ray through the gaps of a packed sampling lattice
                // is not an air path. Require an open cone all the way
                // to the kernel boundary, even outside the paid region.
                if(surface&&sq(along)>.47f*d2)weight=0;
                else if(radial2<sq(.89f*h))weight*=fade(.45f,.89f,std::sqrt(radial2)/h);
            }
            return;
        }
        across(j,d2,along,radial2);
    });
    // Crystal centres can lie far outside the compact liquid stencil.
    // Use the real face also for orientation and blocking, independent
    // of the distance to the parent crystal centre.
    if(!c.solid())for(int j:facets){
        const auto& s=d.a[j];
        const auto& f=d.facets[s.facet-1];
        Vec delta=s.p-c.p;
        float d2=delta.norm2();
        if(d2>sq(f.shell.radius+half+.14f*h))continue;
        auto hit=wet_contact(d,s,c.p,half+.14f*h);
        if(hit.gap>half+.14f*h)continue;
        float along=-hit.normal.dot(outward)*hit.gap;
        across(j,d2,along,std::max(0.f,sq(hit.gap)-sq(along)),&hit);
    }
    if(c.facet&&phase){
        const auto& f=d.facets[c.facet-1];
        for(int j=0;j<int(d.a.size());j++){
            const auto& l=d.a[j];
            if(l.solid())continue;
            Vec delta=l.p-c.p;
            float d2=delta.norm2();
            if(d2<=sq(reach)||d2>sq(f.shell.radius+par.reach(l)+.14f*h))continue;
            across(j,d2,0,0);
        }
    }
    if(phase){
        if(adjacent<0)return {};
        outward=bridge;
        if(c.solid()&&receiver>=0&&(d.a[receiver].p-c.p).dot(bridge)<0)receiver=-1;
    }else if(bed&&!seated){
        if(adjacent<0||c.solid())return {};
        const Cell& s=d.a[adjacent];
        if(s.p.y-par.bed-extent_in(d,s,-up)>.08f*h)return {};
    }else if(surface&&!seated&&neighbourhood<.16f&&!c.solid()&&adjacent<0){
        // No free direction in the interior of a bulk liquid.
        return {};
    }
    if(!phase&&!c.solid()&&adjacent>=0)
        weight/=1+solid_path*gate.resistance;
    footprint*=std::min(1.f,pi*sq(radius)/(3.f*overlap));
    if(touch){
        // A compacted lamina occupies its local volume per square
        // metre. Treating each sample as an isolated sphere opens an
        // artificial air gap between a wetting cap and a packed layer.
        float support=c.solid()?extent_in(d,c,-outward):.5f*par.volume(c)/footprint;
        float direct=gate.residence(c.p,support,h,c.p);
        if(!c.solid()&&adjacent>=0){
            const Cell& skin=d.a[adjacent];
            direct=std::max(direct,gate.residence(skin.p,extent_in(d,skin,outward),h,c.p));
        }
        weight*=direct;
    }
    return {outward,footprint,weight,receiver};
}
}
