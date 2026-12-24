#pragma once
#include "cells.hpp"
#include "heat_interface.hpp"
namespace matter {

// Energy in microjoules, mass in milligrams. Latent heat is therefore
// numerically J/kg. A partially converted element becomes two pieces.
// Reuse the local deposit on continued feeding, never a distant namesake.
struct ThermalSite: Region {
    bool cooling;
    int phase;
    uint32_t tag;
    float reach;
    bool member(const Cell& c)const{
        if(!tag)return contains(c.p);
        return (c.material_mask&tag)&&(!reach||(c.p-center).norm2()<=sq(reach));
    }
    int64_t amount;
    Preferences bias;
    explicit ThermalSite(Reader& r){
        read_region(r);
        cooling=r.integer(1);phase=r.integer(2);tag=uint32_t(r.real());reach=r.real();amount=r.real();
        check(amount>=0);
        bias=read_preferences(r);
    }
};
// Second moment about the donor. On a lamina the density gradient can
// point along a lip or even vanish. The shortest covariance axis still
// describes the two broad faces. Only use it when there is a plane.
struct TangentFit {
    Vec x,y,z;
    void add(Vec v,float w){
        Vec d=v*w;
        x+=d*v.x;y+=d*v.y;z+=d*v.z;
    }
    float face(Vec& outward)const{
        Vec a=y.cross(z),b=z.cross(x),c=x.cross(y);
        Vec n=a.norm2()>b.norm2()?a:b;
        if(c.norm2()>n.norm2())n=c;
        const float trace=x.x+y.y+z.z;
        if(trace<.05f||n.norm2()<1.e-6f)return 0;
        // Two steps of inverse iteration. For rank two the first column
        // already provides the exact plane normal.
        n=(a*n.x+b*n.y+c*n.z).unit();
        float smallest=n.dot(x*n.x+y*n.y+z*n.z);
        float confidence=(1-fade(.03f,.19f,smallest/trace))*
            fade(.025f,.155f,(a.x+b.y+c.z)/sq(trace));
        if(outward.dot(n)<0)n=-n;
        outward=(outward*(1-confidence)+n*confidence).unit();
        return confidence;
    }
};
void Domain::exchange_heat(Reader& r,Vaporize* gas) {
    ThermalSite site(r);
    bool mark=r.integer(1)!=0;
    // Parse the optional selection first; a sensible-only contact
    // cannot refine or melt the solid it happens to touch.
    int64_t issued=mark?int64_t(r.real()):0;
    HeatInterface via;
    via.read(r);
    if(via.kind==HeatInterface::Contact){
        // The event was read from the previous commit. The bound
        // footprint has now moved. Share Region's existing finite
        // path with refinement and selection, then clip dwell locally.
        check(site.shape==Region::Sphere);
        via.aperture=site.half.x;
        via.radius=std::min(via.radius,via.aperture);
        site.center=via.start;
        if((via.end-via.start).norm2()>1.e-12f){
            site.shape=Region::Path;
            site.path={Vec{},site.frame.local(via.end-via.start)};
        }
    }
    const bool boundary=via.kind!=HeatInterface::Volume;
    if(gas)check(site.phase==1&&!site.cooling&&via.equilibrium==-1&&gas->hot>=0&&gas->latent>0);
    // A same-phase request beyond the phase interval has to name that
    // phase. Ordinary extraction from a mixed region still advances the
    // front; it cannot silently spend the rest supercooling old material.
    const bool solid_sensible=site.phase==2&&(site.cooling||via.equilibrium< -1);
    const bool liquid_sensible=site.phase==1&&(!site.cooling||via.equilibrium>=0);
    const bool sensible_only=solid_sensible||liquid_sensible;
    const double endpoint=via.equilibrium!=-1?via.equilibrium:
        (solid_sensible?-double(par.latent)-double(par.cp_solid)*par.melt:double(par.cp)*(par.boil-par.melt));
    auto eligible=[&](const Cell& c){
        if((site.phase==1&&c.solid())||(site.phase==2&&!c.solid()))return false;
        return sensible_only||site.cooling!=c.solid();
    };
    if(!sensible_only&&(mark||!site.tag))refine_hot_zone(site);
    if(mark){
        int64_t last=issued;
        for(Cell& c:a){
            c.material_mask&=~site.tag;
            if(rows[c.serial].serial<=last&&site.contains(c.p))c.material_mask|=site.tag;
        }
    }
    // A stationary source can be open long before moving material arrives.
    // An empty intersection spends no heat and needs no neighbour stencil.
    if(std::none_of(a.begin(),a.end(),[&](const Cell& c){
        return eligible(c)&&site.member(c);
    }))return;
    const int n=int(a.size());
    vector<Vec> normal(n),contact(n),air_side(n);
    vector<TangentFit> fit(n);
    vector<float> cover(n),weight(n),touch(n);
    vector<HeatFace> face(boundary?n:0);
    vector<int> partner(n,-1);
    vector<float> best(n,1.e10f);
    const float h=par.h;
    const float reach=2.18f*h;
    // A local surface query (notably a moving footprint) has no
    // reason to compute a pressure-sized stencil over the entire lot.
    vector<int> large;
    if(boundary&&!facets.empty()){
        large.reserve(facets.size());
        for(int i=0;i<n;++i)if(a[i].facet)large.push_back(i);
    }
    if(boundary)grid.index(a,reach);
    else grid.visit(a,reach,[&](int i,int j,Vec delta,float d2){
        auto& x=a[i];auto& y=a[j];
        if(x.facet||y.facet)return;
        float w=sq(1-d2/sq(reach));
        air_side[i]-=delta*(w*par.units(y)/h);air_side[j]+=delta*(w*par.units(x)/h);
        if(x.solid()==y.solid()){
            float m=w*par.units(y),k=w*par.units(x);
            normal[i]-=delta*(m/h);normal[j]+=delta*(k/h);
            cover[i]+=m;cover[j]+=k;
            fit[i].add(delta/h,m);fit[j].add(delta/h,k);
        }else{
            touch[i]+=w;touch[j]+=w;
            if(x.solid())contact[j]-=delta*w;
            else contact[i]+=delta*w;
            if(x.serial!=y.serial||x.material_mask!=y.material_mask)return;
            if(site.cooling==x.solid())std::swap(i,j);
            if(site.cooling&&a[j].scar>0) return;
            float d=std::sqrt(d2);
            // A continuing phase front follows a local donor, even if
            // an older neighbour happens to have a slightly closer COM.
            bool continuing=a[j].feed_base==a[i].uid&&a[i].uid&&!a[j].feed_key;
            float score=continuing?d*.22f:d;
            if(score<best[i]&&d<1.36f*h&&wet_pair(*this,x,y)){
                best[i]=score;
                partner[i]=j;
            }
        }
    });
    double sum=0;
    for(int i=0;i<n;i++){
        Cell& c=a[i];
        if(!site.member(c))continue;
        if(!eligible(c))continue;
        if(boundary){
            grid.nearby(c.p,reach,[&](int j){
                if(i==j)return;
                Vec d=(a[j].p-c.p)/h;
                float r2=d.norm2()/sq(reach/h);
                if(r2>=1)return;
                float w=sq(1-r2);
                if(a[j].solid()!=c.solid())touch[i]+=w;
                else{
                    w*=par.units(a[j]);cover[i]+=w;
                    air_side[i]-=d*w;
                    fit[i].add(d,w);
                }
            });
            Vec direction=air_side[i].unit();
            if(direction.norm2()<.01f)direction=c.normal;
            if(direction.norm2()<.01f)direction=(c.p-site.center).unit();
            float flat=fit[i].face(direction);
            float exposed=std::max({air_side[i].length(),flat,1-fade(.25f,1.2f,cover[i])});
            auto& f=face[i];
            f=heat_face(*this,via,i,direction,exposed,reach,large);
            float access=f.area*f.coupling;
            if(!(access>0))continue;
            // A link conducts through material of another provenance
            // but it can never take its identity or captured selection.
            partner[i]=f.receiver;
            weight[i]=access;
            if(site.cooling&&!site.bias.empty())
                weight[i]*=std::exp(2.4f*preference_at(site.bias,c.p).dot(f.outward));
            sum+=weight[i];
            continue;
        }
        float exposure=fade(.28f,1.64f,normal[i].length());
        float open=1-fade(.38f,2.9f,cover[i]);
        float area=c.solid()?c.area/sq(h):std::pow(par.units(c),2.f/3.f);
        // In a thick neighbourhood the cold front progresses inward from
        // exposed faces. In a free lamina both sides can exchange heat.
        // Exposed water and the skin already freezing there cool before
        // buried water. The second moment cannot distinguish a pocket of
        // still liquid inside the ice from an interface open to air.
        float air=fade(.46f,1.9f,air_side[i].length());
        float layer=partner[i]>=0?1.f:0.f;
        float ease=air*(.32f+.68f*air)+sq(open)+.16f*sq(exposure)+
            .16f*sat(touch[i])+.52f*layer+.00015f;
        // Focus the same paid thermal work on available advancing
        // interfaces. Freezing is local even in a strong directional field.
        if(site.cooling&&!site.bias.empty()){
            Vec bias=preference_at(site.bias,c.p);
            Vec side=touch[i]>0?contact[i].unit():air_side[i].unit();
            ease*=std::exp(2.4f*bias.dot(side));
        }
        weight[i]=area*(site.cooling?ease:1.f);
        sum+=weight[i];
    }
    int64_t remaining=site.amount;
    if(via.kind==HeatInterface::Contact){
        double disk=pi*sq(via.radius);
        remaining=int64_t(std::min<double>(remaining,disk*via.fluence));
    }
    vector<int64_t> assign(n);
    for(int round=0;round<5&&sum>0&&remaining>0;round++){
        double pool=sum;
        int64_t offer=remaining;
        for(int i=0;i<n;i++){
            if(!weight[i])continue;
            const auto& c=a[i];
            int64_t capacity=site.cooling?c.energy+c.mg*par.latent:-c.energy;
            if(sensible_only){
                double change=(gas?double(gas->hot+gas->latent):endpoint)*c.mg-c.energy;
                capacity=int64_t(std::clamp(site.cooling?-change:change,0.,double(site.amount)));
            }
            if(boundary)capacity=int64_t(std::min<double>(capacity,via.fluence*face[i].area*face[i].coupling));
            int64_t share=std::min(remaining,int64_t(std::llround(offer*(weight[i]/pool))));
            int64_t work=std::min(share,capacity-assign[i]);
            assign[i]+=work;
            remaining-=work;
            if(assign[i]>=capacity){sum-=weight[i];weight[i]=0;}
        }
        if(remaining==offer)break;
    }
    for(int i=0;i<n;i++){
        if(!assign[i])continue;
        auto& c=a[i];
        int64_t work=assign[i];
        int64_t e=c.energy+(site.cooling?-work:work);
        if(gas){
            const auto sensible=c.mg*gas->hot;
            // Round down at integer milligrams, and refund work which
            // cannot leave the source. No superheating or assumed loss.
            int64_t vapor=gas->offer(c,e,2.6f*h);
            int64_t spent=std::clamp<int64_t>(sensible-c.energy+gas->latent*vapor,0,work);
            // Volume lost per unit projected area. This drives the
            // existing small free-surface mode only, never bulk thrust.
            if(vapor&&vapor<c.mg&&!c.dispersed())
                c.flex.z+=float(vapor)/float(c.mg)*std::cbrt(par.volume(c));
            c.mg-=vapor;
            c.energy+=spent-vapor*(gas->hot+gas->latent);
            exchange+=spent;
            continue;
        }
        if(sensible_only){c.energy=e;exchange+=work;continue;}
        int64_t bound=std::clamp<int64_t>((-e)/par.latent,0,c.mg);
        int64_t transfer=site.cooling?bound:c.mg-bound;
        if(boundary&&site.cooling){
            // Cool and convert the exposed fraction, not the entire
            // donor before its first milligram can freeze. Keep all
            // sub-mg remainders on the liquid side of this same split.
            double sensible=std::max(0.,double(c.energy)/c.mg);
            transfer=std::min(c.mg,int64_t((work-std::min<int64_t>(c.energy,0))/(par.latent+sensible)));
            if(work==c.energy+c.mg*par.latent)transfer=c.mg;
        }
        if(!transfer){
            c.energy=e;exchange+=work;continue;
        }
        // Never release a rounded-up milligram before its latent heat has
        // been paid. Keep sub-mg energy on the remaining ice.
        if(!site.cooling&&e<0){
            transfer=std::max<int64_t>(0,c.mg-(-e+par.latent-1)/par.latent);
            if(!transfer){c.energy=e;exchange+=work;continue;}
        }
        int dst=partner[i];
        if(dst>=0&&(c.facet||!wet_pair(*this,c,a[dst])||
            (site.cooling&&(a[dst].scar>0||a[dst].facet))))dst=-1;
        // Limit the footprint of a persistent patch. A deepening layer
        // starts a new face when the old one is too far from the fluid.
        if(dst>=0&&(a[dst].mg+transfer)>2.1f*par.rho*h*h*h*1.e6f)dst=-1;
        // A sub-resolution melt fraction with no receiving water stays
        // in the local enthalpy exactly as it does under passive heating.
        // It is not a mobile drop. A resolved fraction leaves immediately
        // and never needs a minimum size to continue falling. Freezing can
        // still form a much thinner, finite lamina on a resolved surface.
        // A volumetric grant does not create a physical substrate.
        // Match passive conduction in the bulk. Actual surface contacts
        // and attached growth still use their full interface resolution.
        if(dst<0&&(!site.cooling||!boundary)&&!par.resolves_split(c,transfer)){
            c.energy=e;exchange+=work;continue;
        }
        if(dst<0&&a.size()>=point_limit&&transfer<c.mg)continue;
        Vec separation,spin;
        if(c.solid()&&transfer<c.mg)spin=local_spin(*this,c);
        Cell moved=c;
        moved.mg=transfer;
        moved.energy=site.cooling?-transfer*par.latent:0;
        if(c.mg==transfer)moved.energy=e;
        Vec outward=normal[i].unit();
        if(outward.norm2()<.001f)outward=c.normal;
        if(outward.norm2()<.001f)outward=(c.p-site.center).unit();
        if(outward.norm2()<.001f)outward={0,1,0};
        if(site.cooling){
            if(air_side[i].norm2()>.8f)outward=air_side[i].unit();
            else if(contact[i].norm2()>.02f*h*h)
                outward=(outward+contact[i].unit()*.75f).unit();
            float sheet=fit[i].face(outward);
            if(dst>=0)outward=(a[dst].p-c.p).unit();
            if(outward.norm2()<.9f)outward={0,1,0};
            float footprint=std::clamp(3.14f/(cover[i]+par.units(c)),1.f,1.85f);
            moved.area=std::pow(par.volume(c),2.f/3.f)*(1+(footprint-1)*sheet);
            if(boundary){
                outward=face[i].outward;
                if(dst>=0){
                    Vec toward=a[dst].p-c.p;
                    if(toward.norm2()>1.e-12f)outward=toward.unit();
                }
                moved.area=face[i].area;
            }
            // Projected overlap reduces the share of interface power,
            // never the separation of the two halves of a fluid sample.
            float width=boundary?2*par.reach(c):par.volume(c)/moved.area;
            moved.normal=outward;
            moved.tangent=tangent_basis(outward,c.tangent).x;
            // Preserve the donor's centroid including the density jump.
            float layer=par.depth(moved);
            float remain=float(c.mg-transfer)/c.mg;
            separation=outward*(.5f*(width*remain+layer));
            moved.p+=separation*remain;
            moved.wet=remain;
            moved.rest=moved.p;
            float expansion=std::abs(par.rho/par.solid_rho-1.f);
            moved.strain=sat(c.strain+expansion*(1.f+sat(touch[i]))*sat(cover[i]));
        }else if(c.facet){
            separation=erode(i,moved,site.center);
            // Reuse the mobile parcel at that local face. Avoid creating
            // one new particle per grain, per pulse, for a thin trickle.
            float nearest=sq(1.14f*h);
            for(int j=0;j<int(a.size());j++){
                const auto& y=a[j];
                if(!y.mg||y.solid()||y.serial!=c.serial||y.material_mask!=c.material_mask||
                    y.mg+transfer>2.1f*par.rho*h*h*h*1.e6f)continue;
                float r2=(moved.p-y.p).norm2();
                if(r2<nearest&&r2<=sq(par.reach(moved)+par.reach(y)+weld_epsilon)){
                    nearest=r2;dst=j;
                }
            }
        }else{
            moved.area=0;
            // A local, unoriented heat supply can drain a wet lamina
            // on either side. Retreat on the receiving side itself, never
            // transfer a film through the remaining solid. Directional
            // interfaces have already excluded the opposite receiver.
            Vec exit=dst>=0?a[dst].p-c.p:(boundary?face[i].outward:c.normal);
            float side=exit.dot(c.normal)<0?-.5f:.5f;
            separation=c.normal*(side*par.depth(c));
            moved.p+=separation*(float(c.mg-transfer)/c.mg);
            moved.rest=moved.p;
        }
        exchange+=work;
        distribute(i,dst,moved,e,separation,spin);
    }
    if(gas&&!gas->groups.empty())compact_rows();
    else a.erase(std::remove_if(a.begin(),a.end(),[](auto& x){return x.mg==0;}),a.end());
}

// Preserve the first moment as a layer changes phase. Material identity
// and the thermal selection travel with the mass, even after detachment.
void Domain::distribute(int i,int dst,Cell moved,int64_t e,Vec separation,Vec spin){
    auto& c=a[i];
    // Reacquire the actual surface after any local retreat or transfer.
    c.feed_key=moved.feed_key=0;
    moved.stress=moved.damage=moved.scar=moved.bond_area=0;
    moved.plastic=0;moved.revision=0;
    moved.anchor=moved.motion=moved.face_id=0;
    moved.cleavage={};moved.cut_offset=0;moved.cohort=0;
    moved.region=0;moved.flex={};moved.surface_work=0;
    const int64_t transfer=moved.mg;
    dirty=true;
    moved.body=0;
    moved.contact_bits=0;
    moved.feed_base=c.uid;
    moved.cap_plus=moved.cap_minus=0;
    // Changing phase retires the old geometric witness. Serial, captured
    // selection and advected inclusions remain properties of the mass.
    moved.uid=0;moved.source_chart=0;
    if(c.mg>transfer){
        // Subtract the first moment in local coordinates. Amplifying the
        // difference of two rounded world positions can eject a tiny remnant.
        Vec retreat=separation*(float(transfer)/c.mg);
        c.p-=retreat;
        if(c.solid()&&!c.facet){
            c.rest-=carrier_axes(*this,c).local(retreat);
            auto& cap=separation.dot(c.normal)>=0?c.cap_plus:c.cap_minus;
            cap=std::max(0.f,cap-retreat.length()*2);
        }
        c.mg-=transfer;
        c.energy=e-moved.energy;
        if(c.solid()){
            c.motion|=Cell::reshaped;
            c.wet=1;
            // A receding face leaves with the velocity at its own centre.
            // Model its unresolved rotation with the released film volume.
            float depth=(transfer*1.e-6f/par.solid_rho)/c.area;
            float released=c.area/(3*pi)+sq(depth)/18.f;
            partition_motion(c,moved,separation,spin,intrinsic_moment(*this,c),released);
        }
    }else c.mg=0;
    if(dst>=0){
        auto& prev=a[dst];
        prev.feed_key=0;
        float blend=float(transfer)/(prev.mg+transfer);
        // The unresolved relative orbit becomes internal rotation at the
        // shared centroid. Splitting a cell carries the same specific spin.
        prev.angular+=(moved.angular-prev.angular)*blend+
            (moved.p-prev.p).cross(moved.v-prev.v)*(blend*(1-blend));
        Vec advance=(moved.p-prev.p)*blend;
        prev.p+=advance;
        prev.v+=(moved.v-prev.v)*blend;
        prev.delay+=(moved.delay-prev.delay)*blend;
        prev.air+=(moved.air-prev.air)*blend;
        prev.strain+=(moved.strain-prev.strain)*blend;
        if(prev.solid()){
            prev.motion|=Cell::reshaped;
            float depth=par.depth(prev);
            prev.area=std::max(prev.area,std::pow((prev.mg+transfer)*1.e-6f/par.solid_rho,2.f/3.f));
            prev.wet=1;
            prev.rest+=carrier_axes(*this,prev).local(advance);
            float growth=std::max(0.f,.5f*((prev.mg+transfer)*1.e-6f/(par.solid_rho*prev.area)-depth));
            prev.cap_plus+=std::max(0.f,growth+advance.dot(prev.normal));
            prev.cap_minus+=std::max(0.f,growth-advance.dot(prev.normal));
        }
        prev.energy+=moved.energy;prev.mg+=transfer;
    }else if(!c.mg)c=moved;
    else a.push_back(moved);
}
}
