#pragma once
#include "section_contact.hpp"
#include <unordered_map>
#include <memory>
#include "contact_failure.hpp"
namespace matter {
// Test finite cuts through actual material. The resultants are integrated
// on one side of the cut, in an accelerating rigid frame. A common free
// acceleration contributes exactly zero. This is a reduced brittle beam
// model, not mesh stress analysis.
struct SectionTest {
    Vec n,point,tensile;
    float ratio=0,radius=0,area=0;
    uint32_t joint=0;
    vector<int> boundary;
    vector<std::pair<int,int>> links;
    Spall impact;
    void sort_boundary(){
        std::sort(boundary.begin(),boundary.end());
        boundary.erase(std::unique(boundary.begin(),boundary.end()),boundary.end());
    }
    bool on_joint(int i)const{
        return boundary.empty()||std::binary_search(boundary.begin(),boundary.end(),i);
    }
};
struct CrossSection {
    Vec u,v;
    double area=0,sx=0,sy=0,xx=0,yy=0,xy=0;
    float edge[4]={-1.e9f,-1.e9f,-1.e9f,-1.e9f};
    explicit CrossSection(Vec axis){
        u=orthogonal(axis);v=axis.cross(u);
    }
    void sample(Vec p,float weight,float size){
        float x=u.dot(p),y=v.dot(p);
        area+=weight;sx+=x*weight;sy+=y*weight;
        xx+=(sq(x)+sq(size)*.25f)*weight;
        yy+=(sq(y)+sq(size)*.25f)*weight;
        xy+=x*y*weight;
        edge[0]=std::max(edge[0],x+size);
        edge[1]=std::max(edge[1],-x+size);
        edge[2]=std::max(edge[2],y+size);
        edge[3]=std::max(edge[3],-y+size);
    }
    // Three-point quadrature integrates second moments of each triangle.
    void polygon(const Loop& poly,Vec origin){
        for(size_t i=2;i<poly.size();i++){
            Vec a=poly[0]-origin,b=poly[i-1]-origin,c=poly[i]-origin;
            float share=(b-a).cross(c-a).length()/6;
            sample((a+b)*.5f,share,0);
            sample((b+c)*.5f,share,0);
            sample((c+a)*.5f,share,0);
        }
    }
    SectionTest resolve(const Structure& world,Vec center,Vec n,float height,Wrench w,float h)const{
        if(area<.06*sq(h))return {};
        float x=sx/area,y=sy/area;
        Vec arm=n*height+u*x+v*y;
        Vec force=w.linear/world.d.par.dt;
        Vec torque=(w.moment-arm.cross(w.linear))/world.d.par.dt;
        // Curvature is free to choose its weakest bending axis. The
        // pitch floor suppresses singularities below the represented skin.
        double floor=area*sq(h)*.03;
        double a=std::max(floor,xx-sx*x);
        double b=std::max(floor,yy-sy*y);
        double c=xy-sx*y;
        double det=std::max(floor*std::max(a,b),a*b-c*c);
        double tx=torque.dot(v),ty=-torque.dot(u);
        float dx=(b*tx-c*ty)/det,dy=(a*ty-c*tx)/det;
        Vec fiber=u*dx+v*dy;
        float distance=std::hypot(std::max(edge[0]-x,edge[1]+x),std::max(edge[2]-y,edge[3]+y));
        float bending=std::sqrt(std::max(0.,(dx*tx+dy*ty)/area))*1.72f;
        float tension=std::max(0.,bending-force.dot(n)/area);
        float shear=force.cross(n).length()/area+std::abs(torque.dot(n))*distance/(a+b);
        float ratio=std::hypot(tension/world.strength,shear/world.shear);
        return {n,center+arm,fiber.unit(),ratio,distance,float(area),0,{},{},{}};
    }
};

}
#include "load_paths.hpp"
#include "impact_section.hpp"
namespace matter {
// A continuous slice through a single crystal has a finite internal
// section even if the complete crystal is represented by one mass point.
// Integrate the clipped end as signed pyramids with a common apex
// on the cut. A long tapered crystal has almost no mass in its tip.
// A uniform line density instead puts the weight of its thick base on
// tiny tip sections and can break a standing crystal under its own weight.
struct Slice { float part; Vec arm; };
static Slice sample_crystal(const Crystal& f,const Cell& c,Vec center,Vec n,float h,CrossSection& section){
    Vec p=center+n*h;
    float length=f.shell.radius*2;
    Vec q=c.p+n*((p-c.p).dot(n)),u=section.u*length,v=section.v*length;
    Loop loop{q-u-v,q+u-v,q+u+v,q-u+v};
    for(int k=0;k<f.shell.count&&loop.size()>=3;k++)clip(loop,boundary_at(f,c,k));
    section.polygon(loop,center);
    if(loop.size()<3)return {c.p.dot(n)<p.dot(n)?1.f:0.f,c.p-center};
    Vec apex=loop[0];
    Vec weighted;
    double total=0;
    Wall plane{n,n.dot(p)};
    for(int k=0;k<f.shell.count;k++){
        Loop face=outline(f,c,k);
        clip(face,plane);
        if(face.size()<3)continue;
        Vec a=face[0]-apex;
        for(size_t j=2;j<face.size();j++){
            Vec b=face[j-1]-apex,c=face[j]-apex;
            float volume=std::abs(a.dot(b.cross(c)));
            total+=volume;
            weighted+=(a+b+c)*volume;
        }
    }
    if(total<1.e-14)return {0.f,{}};
    return {sat(float(total/(6*f.shell.volume))),apex-center+weighted/float(4*total)};
}
struct Tributary {
    Vec arm;
    float half,at;
    int k;
    Wrench internal;
};
static void examine(Structure& world,Island& g,Vec n,const vector<Wrench>& free,SectionTest& best,LoadPaths* paths){
    auto& d=world.d;
    const float h=d.par.h;
    const int id=d.a[g.anchor].body-1;
    float low=1.e10f,high=-1.e10f;
    vector<Tributary> set;
    set.reserve(g.members.size());
    for(int k:g.members){
        auto& c=d.a[k];
        Vec offset=c.p-g.p;
        float at=n.dot(offset);
        float align=std::min(1.f,std::abs(n.dot(c.normal)));
        float half=.5f*d.par.depth(c)*align+std::sqrt(1.f-sq(align))*d.par.reach(c);
        half=std::max(.51f*h,half);
        if(c.facet){
            auto& f=d.facets[c.facet-1];
            float minus=f.support(-n),plus=f.support(n);
            low=std::min(low,at-minus);high=std::max(high,at+plus);
            at+=(plus-minus)*.5f;half=.5f*(plus+minus);
        }else{
            low=std::min(low,at-half);high=std::max(high,at+half);
        }
        set.push_back({offset,half,at,k,free[k]});
    }
    int intervals=std::min(96,int((high-low)/(.72f*h)));
    if(intervals<3)return;
    LoadPaths::Coverage coverage;
    if(paths)coverage=paths->resolve(world,g,n,free,best);
    float pitch=(high-low)/intervals;
    const float width=std::max(pitch,h);
    for(int step=1;step<intervals;step++){
        float station=low+pitch*step;
        if(coverage.split(station))continue;
        CrossSection section(n);
        Wrench result;
        double lhs=0;
        for(auto& t:set){
            float u=station-t.at;
            if(u< -t.half-.5f*width)continue;
            const auto& c=d.a[t.k];
            if(u>t.half+.5f*width){
                lhs+=c.mg;
                result.linear+=t.internal.linear;
                result.moment+=t.internal.moment;
                continue;
            }
            float share=sat(.5f+.5f*u/t.half);
            Vec fraction_arm=t.arm;
            if(c.facet&&std::abs(u)<t.half){
                Slice slice=sample_crystal(d.facets[c.facet-1],c,g.p,n,station,section);
                share=slice.part;fraction_arm=slice.arm;
            }
            if(share>0){
                lhs+=c.mg*double(share);
                result.linear+=t.internal.linear*share;
                result.moment+=(t.internal.moment+(fraction_arm-t.arm).cross(t.internal.linear))*share;
            }
            if(c.facet)continue;
            // Integrate volume per slice, once per parcel. Overlapping
            // contact discs do not provide additional structural area.
            float overlap=std::min(u+.5f*width,t.half)-std::max(u-.5f*width,-t.half);
            if(overlap<=0)continue;
            float area=d.par.volume(c)*overlap/(2*t.half*width);
            // Damage removes effective section, never material mass.
            // A severed lip has no tensile section along its own normal.
            float intact=1-.52f*c.damage;
            if(c.scar>0&&c.face_id){
                auto outward=carrier_axes(d,c).world(c.cleavage);
                // Project from this material point to this slice, not the
                // axis origin (which may be far outside a curved shell).
                float dist=outward.dot(n)*(station-t.at)-c.cut_offset+c.cleavage.dot(c.rest);
                intact*=1-c.scar*sq(n.dot(outward))*(1-fade(.1f,.77f,std::abs(dist)/h));
            }
            if(intact>0)section.sample(t.arm,area*intact,std::sqrt(area/pi));
        }
        if(lhs<.035*g.mg||lhs>.965*g.mg)continue;
        for(auto& load:world.actions[id]){
            Vec arm=load.point-g.p;
            if(arm.dot(n)<station)result.add(load.impulse,arm);
        }
        auto trial=section.resolve(world,g.p,n,station,result,h);
        if(trial.ratio>best.ratio)best=trial;
    }
}

// Geometric slices alone count two touching dry lips as an intact
// section. Also resolve the resultant carried by the actual bonds from
// each substantial region to the rest of a repaired island. Overlapping
// disc neighbours share one finite footprint at either end of a bond.
static void examine_joints(Structure& world,const Island& g,const vector<Wrench>& free,SectionTest& best){
    auto& d=world.d;
    if(d.joint_edges.empty()||!d.a[g.anchor].cohort)return;
    struct RegionLoad {
        int64_t mg=0;
        Vec first;
        Wrench residual;
        vector<std::pair<int,int>> seams;
    };
    std::map<uint32_t,RegionLoad> regions;
    std::unordered_map<uint32_t,int> lookup;
    for(int k:g.members){
        auto& c=d.a[k];
        auto& load=regions[c.cohort];
        lookup[c.uid]=k;
        load.mg+=c.mg;
        load.first+=(c.p-g.p)*float(c.mg);
        load.residual.linear+=free[k].linear;
        load.residual.moment+=free[k].moment;
    }
    if(regions.size()<2)return;
    for(auto& hit:world.actions[d.a[g.anchor].body-1])
        regions[d.a[hit.cell].cohort].residual.add(hit.impulse,hit.point-g.p);
    for(uint64_t link:d.joint_edges){
        auto l=lookup.find(uint32_t(link>>32)),r=lookup.find(uint32_t(link));
        if(l==lookup.end()||r==lookup.end())continue;
        int i=l->second,j=r->second;
        regions[d.a[i].cohort].seams.emplace_back(i,j);
        regions[d.a[j].cohort].seams.emplace_back(j,i);
    }
    for(auto& entry:regions){
        auto& load=entry.second;
        if(load.mg<.035*g.mg||load.mg>.965*g.mg||load.seams.empty())continue;
        Vec n=(-load.first).unit();
        if(n.norm2()<.95f)continue;
        auto& edges=load.seams;
        std::unordered_map<int,int> degree;
        for(auto e:edges){degree[e.first]++;degree[e.second]++;}
        CrossSection section(n);
        float along=0;
        for(auto e:edges){
            auto& x=d.a[e.first];auto& y=d.a[e.second];
            Patch patch;
            if(x.facet&&y.facet){
                if(!shared_face(x,d.facets[x.facet-1],y,d.facets[y.facet-1],patch))continue;
            }else if(x.facet||y.facet){
                auto& facet=x.facet?x:y;
                if(!film_section(facet,d.facets[facet.facet-1],x.facet?y:x,d.par,patch))continue;
            }else{
                auto share=[&](const Cell& c,int index){
                    float span=std::max(.33f*d.par.h,extent_in(d,c,n)+extent_in(d,c,-n));
                    return d.par.volume(c)/(span*degree[index]);
                };
                patch.area=std::min(share(x,e.first),share(y,e.second));
                patch.point=(x.p+y.p)*.5f;
            }
            Vec arm=patch.point-g.p;
            section.sample(arm,patch.area,std::sqrt(patch.area/pi));
            along+=arm.dot(n)*patch.area;
        }
        if(section.area<=0)continue;
        auto trial=section.resolve(world,g.p,n,along/section.area,load.residual,d.par.h);
        if(trial.ratio<=best.ratio)continue;
        trial.joint=entry.first;
        for(auto& p:degree)trial.boundary.push_back(p.first);
        std::sort(trial.boundary.begin(),trial.boundary.end());
        best=std::move(trial);
    }
}

// Remove translation and rotation of the whole from each distributed
// load. Keep the locations of the point reactions, even for a single grain.
static SectionTest worst_section(Structure& world,Island& g,vector<Wrench>& free,LoadPaths* paths){
    Domain& d=world.d;
    int id=d.a[g.anchor].body-1;
    Wrench sum;
    for(int k:g.members){
        auto& c=d.a[k];
        sum.add(world.forces[k].linear,c.p-g.p);
    }
    for(auto& p:world.actions[id])sum.add(p.impulse,p.point-g.p);
    Tensor t=inertia(d,g);
    Basis frame=g.axes;
    principal(t,frame);
    Vec dv=sum.linear/(g.mg*1.e-6f);
    Vec dw=g.axes.world(t.inverse().world(g.axes.local(sum.moment)));
    float differential=0.;
    for(int k:g.members){
        auto& c=d.a[k];
        Vec arm=c.p-g.p;
        float m=c.mg*1.e-6f;
        Vec j=world.forces[k].linear-(dv+dw.cross(arm))*m;
        free[k]={j,arm.cross(j)-dw*(m*intrinsic_moment(d,c))};
        differential+=j.length();
    }
    if(world.actions[id].empty()&&differential<.0003f*g.mg*1.e-6f)return {};
    SectionTest best;
    for(Vec dir:{frame.x,frame.y,frame.z})examine(world,g,dir,free,best,paths);
    if(d.a[g.anchor].facet){
        auto& f=d.facets[d.a[g.anchor].facet-1];
        Vec axis=f.axes.world(f.advance()).unit();
        if(frame.local(axis).abs().high()<.985f)examine(world,g,axis,free,best,paths);
    }
    examine_joints(world,g,free,best);
    if(paths)examine_impact(world,g,*paths,best);
    return best;
}
}
#include "cleavage.hpp"
namespace matter {
void Structure::evaluate(){
    vector<Wrench> residual(d.a.size());
    auto groups=inventory(d);
    std::unique_ptr<LoadPaths> topology;
    for(auto& g:groups){
        int index=d.a[g.anchor].body-1;
        if(!(flags[index]&(LOADED|BEARING|GUIDED|WET)))continue;
        if(g.members.size()<3&&!d.a[g.anchor].facet)continue;
        bool branched=g.members.size()>=8&&(flags[index]&(LOADED|BEARING|FIXED));
        if(branched&&!topology)topology=std::make_unique<LoadPaths>(*this);
        auto cut=worst_section(*this,g,residual,branched?topology.get():nullptr);
        if(cut.ratio<.0001f)continue;
        damage_section(*this,g,cut);
    }
}
}

