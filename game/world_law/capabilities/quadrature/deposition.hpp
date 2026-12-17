#pragma once
#include "cells.hpp"
#include "reference.hpp"
#include "space.hpp"
#include "aperture.hpp"

namespace matter {
struct Flux {
    int serial;
    int64_t due;
    Basis frame;
    Vec p,linear,spin,target;
    Region limit;
    Aperture aperture{0,0,0,0};
    Preferences bias;
    float radius,max_speed,coherence,variation,wetting;
    vector<Bounds> blocks;
    bool needs_host;
    explicit Flux(Reader& r){
        serial=r.integer(2147483647);due=r.integer(2000000000);
        p=r.vec();frame=r.axes();linear=r.vec();spin=r.vec();
        limit.read_region(r);
        radius=limit.span();target=limit.center;
        aperture=Aperture(r);
        check(aperture.kind!=0);
        max_speed=r.real();coherence=r.real();variation=r.real();wetting=r.real();
        needs_host=r.integer(1)!=0;
        bias=read_preferences(r);
        blocks.resize(r.integer(128));
        for(auto& b:blocks){b.min=r.vec();b.max=r.vec();}
        check(serial>0&&radius>0&&radius<100&&aperture.width>0&&aperture.depth>0&&coherence>.0001f);
    }
    float binding_radius()const{return std::max(.4f*coherence,.05f*std::min(aperture.width,aperture.depth));}
    // Project the capture cone of a finite, exposed face. A gradual
    // rotation can keep feeding an existing grain while the new incident
    // direction stays within the material's transverse reach. Both the
    // socket and the preferred direction use the same acceptance test.
    float alignment(const Crystal& g)const{
        float aspect=std::clamp(g.limit/coherence,1.f,4.f);
        float slope=(.14f+.25f*std::min(1.3f,variation)+.081f*aspect)*(.86f+.27f*g.incidence);
        return 1.f/std::sqrt(1.f+sq(slope));
    }
    bool feeding(const Crystal& f)const{
        return f.stream==uint32_t(serial)&&!f.sealed&&f.aimed.dot(-frame.z)>=alignment(f);
    }
};
inline float variation(uint32_t key,int octave){
    return 2*stratified(key+0xa51063bdu*unsigned(octave+1))-1;
}
// New layers spread along a ledge before the next outward step becomes
// favourable. Integrate a positive mobility over a material distance.
// The spacing is set by transverse reach and anisotropy. Stopping the
// inlet, changing the frame rate or moving a camera cannot advance it.
struct Ledge {
    float height,access;
    Ledge(const Crystal& f,float potential){
        const float spacing=f.limit*(.96f+.79f*stratified(f.key+707));
        const float u=potential/spacing;
        int row=int(std::floor(u));
        float x=u-row;
        float island=.3f+.44f*stratified(f.key+1709u*(row+1));
        float band=.16f+.12f*stratified(f.key+371u*(row+1));
        float a=sat((x-island+band)/(2*band));
        float ledge=a*a*(3-2*a);
        float anisotropy=.8f*sat(f.taper);
        height=potential+(ledge-x)*spacing*anisotropy;
        access=(1.f-anisotropy)+anisotropy*3.f*a*(1.f-a)/band;
    }
};

// Each plane advances at a material rate. The slow lateral faces and fast
// oblique terminations share an axis but do not share a summit. All supports
// are monotone. Growing a shoulder never recuts the old volume.
static Vec footing_ray(int i){
    return i<2?Vec{float(i*2-1),0,0}:Vec{0,0,float(i*2-5)};
}
static void habit(const Crystal& f,float length,Planes& walls){
    const uint32_t key=f.key;
    const float r=std::max(.00001f,f.limit);
    float t=length*f.rate/r;
    Ledge step(f,length);
    // The lateral faces spread first, then slow down. A positive slope
    // with an absolutely fixed lateral support would put a hard ceiling
    // on a narrow front irrespective of the volume still reaching it.
    float w=r*(1-std::exp(-1.92f*t))+.29f*r*std::log1p(t);
    Basis growth=tangent_basis(f.advance().unit(),f.transverse);
    if(f.unbound){
        // Only a landed seed has a plane cut by a substrate. In free
        // space the slower rear faces meet inside the same paid hull.
        float back=std::min(.37f*length,1.57f*w);
        for(int side:{-1,1}){
            float skew=.83f*variation(key,326+side);
            f.bound(walls,growth.world({.94f*side,-1.f,skew/f.aspect}),back);
        }
        f.bound(walls,growth.world({.28f,-1.f,-.24f/f.aspect}),.79f*back);
    }
    // A finite bearing patch is narrower than the infinite tangent at
    // contact. On the unsupported side, turn the foot into a rising
    // plane instead of growing a broad flat underside over a void.
    if(f.host)for(int j=0;j<4;j++){
        Vec ray=footing_ray(j);
        float lateral=w*std::sqrt(1.f-(1.f-sq(f.aspect))*sq(ray.dot(growth.z)));
        float coverage=f.footing[j]+lateral*(.15f+.08f*variation(key,j+412));
        ray.y=-1.23f-.31f*variation(key,j+525)-std::max(0.f,ray.dot(f.slope));
        f.bound(walls,ray,coverage);
    }
    // At an oblique landing the lower faces meet the support at
    // different inclinations. A single square cut across the axis left
    // every overhang ending on a sharp, exposed horizontal ledge.
    Vec up=growth.local({0,1,0});
    if(!f.unbound&&up.y<.95f){
        Vec out=Vec{up.x,0,up.z}.unit();
        Vec along=out.cross({0,1,0});
        for(int side:{-1,1}){
            Vec foot=out*(.56f+.22f*variation(key,216+side))
                +along*(side*.93f)+Vec{0,-1.f,0};
            f.bound(walls,growth.world(foot),(.45f+.14f*variation(key,316+side))*w);
        }
    }
    float phase=(1.27f-1.06f*f.anisotropy)*variation(key,3);
    int family=5+int(2*stratified(key+211));
    // Short, fast lateral advances take a wide foot. Axial growth
    // overtakes the shallow oblique cap as that advance saturates.
    float bevel=variation(key,244);
    float cut=.37f+.38f*stratified(key+998)+.83f*sq(f.taper);
    float chisel=.31f+1.69f*sq(stratified(key+255));
    Vec cap{chisel*std::cos(phase),3.1f*f.rate,chisel*std::sin(phase)/f.aspect};
    f.bound(walls,growth.world(cap),cut*step.height*(3.1f*f.rate));
    for(int k=0;k<family;k++){
        float az=phase+(k+.16f*variation(key,k+8))*(2*pi/family);
        float u=std::cos(az),v=std::sin(az)/f.aspect;
        float bias=variation(key,k+48);
        float span=w*(.85f+.24f*variation(key,k+24));
        float taper=f.rate*(.07f+.21f*bias);
        span+=std::max(0.f,taper)*length;
        f.bound(walls,growth.world({u,taper,v}),span);
        // Independent mobility prevents the appearance of a scaled seed.
        float s=f.rate*(.78f+.98f*sq(.5f+.5f*bias))*(1.91f-1.02f*f.taper);
        float axial=step.height+(length-step.height)*(.12f+.26f*stratified(key+516+k));
        float end=s*axial*(.87f+.23f*stratified(key+716+k));
        end+=f.rate*axial*(.23f*variation(key,707)*u+.138f*variation(key,719)*v*f.aspect);
        f.bound(walls,growth.world({u,s,v}),end);
    }
    // Slow cleavage directions may surface at the foot or along a ridge.
    // Their supports are measured in metres, not in fraction-of-spell.
    for(int j=0;j<2;j++){
        float az=phase+(.57f+bevel*.27f+j*2.46f);
        float x=std::cos(az),z=std::sin(az)/f.aspect;
        float slope=f.rate*(-.58f+.33f*variation(key,j+421));
        f.bound(walls,growth.world({x,slope,z}),w*(.58f+.32f*variation(key,j+501)));
    }
}
static bool same_plane(Wall a,Wall b){
    return (a.n-b.n).norm2()<1.e-9f&&std::abs(a.d-b.d)<1.e-5f;
}
struct Advance {
    const Crystal& f;
    Vec base;
    Planes fixed;
    explicit Advance(const Crystal& form,Vec p):f(form),base(p){
        if(!f.unbound)fixed.add({0,-1,0},0);
        for(int j=0;j<f.pinned;j++)fixed.add(f.shell.planes[j].n,f.shell.planes[j].d);
    }
    bool grow(float t,Shell& s)const{
        Planes bound=fixed;
        const int max_faces=f.unbound?18:(f.host?21:17);
        if(bound.count>wall_limit-max_faces)return false;
        habit(f,t,bound);
        return bound.intersect(s,std::max(.004f,t*(5+f.slope.length())+f.limit*3));
    }
    // Distances use the local substrate as origin. Clip against a
    // supporting plane only when the proposed volume would actually enter
    // it. A single plane shared at contact prevents double occupation.
    bool stop(Shell& s,Vec outward,float distance){
        Vec n=f.axes.local(outward);
        if(s.bound(n)<=distance+1.e-6f)return true;
        if(distance<-.00001f&&f.shell.count==0)return false;
        if(f.shell.count&&f.shell.bound(n)>distance+.000012f)return false;
        return f.bound(fixed,n,std::max(0.f,distance));
    }
    // Operational bounds constrain only this delivery. First clip the
    // trial before looking for neighbours, then discard these supports
    // before recording the material contacts that will survive a handoff.
    bool enclose(const Region& scope,Shell& proposal,float length){
        if(scope.shape!=Region::Box&&scope.shape!=Region::Plane)return true;
        int previous=fixed.count;
        auto pair=[&](Vec n,float half){
            float coord=n.dot(base-scope.center);
            return stop(proposal,n,half-coord)&&stop(proposal,-n,half+coord);
        };
        if(!pair(scope.frame.x,scope.half.x)||!pair(scope.frame.y,scope.half.y)
                ||!pair(scope.frame.z,scope.half.z))return false;
        return previous==fixed.count||grow(length,proposal);
    }
    bool avoid(Shell& proposal,const Crystal& g,Vec delta){
        // Look for a face separating the old volume from the neighbour.
        // If a test already separates the proposed expansion, no cut.
        float quality=-1.e9f,limit=0;
        Vec cut;
        const Vec axial=f.axes.world(f.advance()).unit();
        // Favour the shared lateral boundary while there is room to
        // advance. A tiny neighbour must not turn its infinite sloping
        // support into a ceiling across a much taller growing grain.
        auto candidate=[&](Vec n,float b){
            float previous=f.shell.size?f.shell.bound(f.axes.local(n)):0.f;
            float sep=b-previous;
            if(sep<-.00001f)return;
            float cost=std::max(0.f,n.dot(axial));
            float preferred=sep-(f.limit+proposal.radius)*cost;
            if(preferred>quality){cut=n;quality=preferred;limit=b;}
        };
        for(int j=0;j<g.shell.count;j++){
            Wall w=g.shell.planes[j];
            Vec n=-g.axes.world(w.n);
            float b=n.dot(delta)+g.shell.center.dot(w.n)-w.d;
            Vec local=f.axes.local(n);
            if(proposal.bound(local)<=b+1.e-6f)return true;
            candidate(n,b);
        }
        // A transverse pair can first meet edge to edge.
        for(int j=0;j<proposal.count;j++){
            Vec n=f.axes.world(proposal.planes[j].n);
            float b=n.dot(delta)-g.support(-n);
            if(proposal.planes[j].d<=b+1.e-6f)return true;
            candidate(n,b);
        }
        // Project the receiving grain into the plane normal to advance.
        // The closest point of the projected convex loop gives a separating
        // edge even if neither original face is parallel to the drive.
        Vec transverse=delta-axial*delta.dot(axial);
        if(transverse.norm2()>1.e-10f){
            for(int k=0;k<5&&transverse.norm2()>1.e-10f;++k){
                Vec n=transverse.unit();
                Vec q;
                float b=1.e12f;
                Vec v=g.axes.local(n);
                for(int j=0;j<g.shell.size;j++){
                    float dot=g.shell.points[j].dot(v);
                    if(dot<b){b=dot;q=g.shell.points[j];}
                }
                q=delta+g.axes.world(q-g.shell.center);
                if(proposal.bound(f.axes.local(n))<=n.dot(q)+1.e-6f)return true;
                candidate(n,n.dot(q));
                Vec edge=q-axial*q.dot(axial)-transverse;
                float t=-transverse.dot(edge);
                if(t<1.e-9f)break;
                transverse+=edge*sat(t/std::max(1.e-12f,edge.norm2()));
            }
        }
        if(quality< -1.e8f)return false;
        return stop(proposal,cut,limit);
    }
    bool confine(const Domain& d,const Flux& flux,Shell& s,int skip){
        if(!stop(s,{0,-1,0},base.y-d.par.bed))return false;
        Vec world=base+f.axes.world(s.center);
        for(const Bounds& b:flux.blocks){
            Vec shift=base-hi(b.min,lo(base,b.max));
            if(shift.norm2()<1.e-13f)return false;
            if(!stop(s,-shift.unit(),shift.length()))return false;
        }
        for(int i=0;i<int(d.a.size());i++){
            auto& c=d.a[i];
            if(!c.solid()||i==skip)continue;
            if(c.facet){
                auto& g=d.facets[c.facet-1];
                if((c.p-world).norm2()>sq(s.radius+g.shell.radius+.00001f))continue;
                if(!avoid(s,g,c.p-base))return false;
            }else{
                // The laminar substrate is a set of finite tangent
                // patches. Test its near supporting face and side.
                if((world-c.p).norm2()>sq(s.radius+1.6f*d.par.reach(c)+d.par.depth(c)))continue;
                Vec delta=c.p-base;
                // A tangent support behind the receiving plane cannot cut
                // its outward extension. Use the actual disc, not the
                // infinite tangent of another part of a curved substrate.
                float up=c.normal.dot(f.axes.y);
                float reach=.5f*d.par.depth(c)*std::abs(up)
                    +d.par.reach(c)*1.56f*std::sqrt(std::max(0.f,1-up*up));
                if(delta.dot(f.axes.y)+reach<.52f*d.par.h)continue;
                float half=d.par.depth(c)*.5f,disk=d.par.reach(c)*1.56f;
                Vec local=f.axes.local(delta);
                bool separated=false;
                for(int j=0;j<s.count;j++){
                    Wall plane=s.planes[j];
                    float gap=plane.side(local);
                    if(gap<=0.f)continue;
                    float t=std::abs(f.axes.world(plane.n).dot(c.normal));
                    if(gap>half*t+disk*std::sqrt(std::max(0.f,1-t*t))){
                        separated=true;break;
                    }
                }
                if(separated)continue;
                float dot=c.normal.dot(delta);
                Vec side=delta-c.normal*dot;
                float edge=side.length()-d.par.reach(c)*1.56f;
                float depth=std::abs(dot)-half;
                if(edge>0&&s.bound(f.axes.local(side.unit()))<=edge)continue;
                Vec n=c.normal*(dot<0?-1.f:1.f);
                if(s.bound(f.axes.local(n))<=depth+.00001f)continue;
                if(std::max(edge,depth)<-.0001f)continue;
                if(edge>depth)n=side.unit();
                // Contact with an uneven lamina is resolved within its
                // own thickness. Do not intersect dozens of infinite
                // supporting planes across the mouth of a concavity.
                if(delta.dot(f.axes.y)<.62f*d.par.h&&f.axes.y.dot(n)<.4f)continue;
                // At a concave seam the finite disc may meet an edge of
                // the old shell, beyond its infinite tangent. In that case
                // clip with the previous supporting face at the contact.
                if(!stop(s,n,std::max(0.f,std::max(edge,depth)))){
                    if(!f.shell.size)return false;
                    float clearance=-1.e8f;
                    Vec normal;
                    for(int k=0;k<f.shell.count;k++){
                        auto w=f.shell.planes[k];
                        float t=std::abs(f.axes.world(w.n).dot(c.normal));
                        float free=w.side(local)-half*t-disk*std::sqrt(std::max(0.f,1-t*t));
                        if(free>clearance){clearance=free;normal=w.n;}
                    }
                    if(!fixed.add(normal,f.shell.bound(normal)+std::max(0.f,clearance)))return false;
                }
            }
        }
        return true;
    }
};
// Second moment of the *receiving* part of a section. Include the
// within-column moment, so even a single resolved row has a thickness.
// A column with no landing, or outside the bias, contributes nothing.
struct Footprint {
    double mass=0,x=0,z=0,xx=0,zz=0,xz=0;
    void add(double u,double v,double du,double dv,double weight){
        mass+=weight;x+=u*weight;z+=v*weight;
        xx+=weight*(u*u+du*du/12);zz+=weight*(v*v+dv*dv/12);xz+=weight*u*v;
    }
    float axes(Basis plane,Vec& wide)const{
        if(mass<=0)return 0;
        double a=xx-x*x/mass,b=zz-z*z/mass,c=xz-x*z/mass;
        double trace=a+b,delta=std::hypot(a-b,2*c);
        if(trace<1.e-14||delta<1.e-7*trace)return 0;
        double angle=.5*std::atan2(2*c,a-b);
        wide=plane.x*std::cos(angle)+plane.z*std::sin(angle);
        return 1.f-std::sqrt(std::max(0.,(trace-delta)/(trace+delta)));
    }
};
struct MouthSite {
    Vec q,dir,wide;
    Footprint footprint;
    float anisotropy=0,competition=0;
    int64_t refused=0,second=0;
    float access=0;
    uint32_t branch=0;
    float gain=0,strength=0;
    float exposed=1,height=0,affinity=0,mobility=0;
    double allocated=0;
    uint32_t key=0;
    int live=-1;
    Landing root;
};
static Crystal nucleate(const Domain& d,const Flux& flux,const Landing& root,const MouthSite& src){
    Crystal f;
    f.key=src.key;f.stream=flux.serial;f.site=src.q;f.aimed=-flux.frame.z;
    f.unbound=!root.supported;
    f.branch=src.branch;
    f.axes=tangent_basis(root.normal,flux.frame.x);
    Vec aim=f.axes.local(src.dir);
    f.preferred=aim;
    Vec guide=src.wide;
    float restricted=0;
    float narrowing=1.f-fade(.5f,2.9f,std::min(flux.aperture.width,flux.aperture.depth)/flux.coherence);
    float spread=src.anisotropy*(.36f+.64f*narrowing);
    if(root.parent>=0){
        const Cell& cell=d.a[root.parent];
        f.host=cell.uid;
        // Measure lateral support just inside the actual landing, at
        // birth. Never move a facet inward if the connection thins.
        for(int j=0;j<4;j++){
            Interval hit;
            Vec along=f.axes.world(footing_ray(j));
            Vec start=root.p-root.normal*std::min(.015f*d.par.h,.015f*d.par.depth(cell));
            if(occupied_ray(d,root.parent,start,along,hit)&&hit.low<=weld_epsilon)
                f.footing[j]=std::max(0.f,hit.high);
        }
        if(cell.facet){
            const auto& g=d.facets[cell.facet-1];
            // The old habit can orient the new piece, but the two
            // transfers keep their own masses, charts and selections.
            Vec previous=g.axes.world(g.transverse);
            if(guide.dot(previous)<0)previous=-previous;
            guide+=previous*((1-spread)*(.46f+.54f*g.anisotropy));
            spread=std::max(spread,.71f*g.anisotropy);
            // A narrow ledge presents less transverse area to the flux
            // than the original aperture. Measure it on the host, never
            // from the length of a scripted chain or the number of tips.
            float span=std::min(f.footing[0]+f.footing[1],f.footing[2]+f.footing[3]);
            restricted=(1.f-fade(.61f,2.19f,span/flux.coherence))*src.strength;
        }
    }
    float scatter=std::min(.85f,flux.variation)*(.072f+.17f*stratified(src.key+107));
    scatter*=1-.74f*spread;
    float grazing=src.branch?.11f:.26f;
    f.slope=(Vec{aim.x,0,aim.z}/std::max(grazing,aim.y)
        +Vec{variation(src.key,57),0,variation(src.key,40)}*scatter).limit(1/grazing);
    Vec n=f.advance().unit();
    Vec flat=guide-src.dir*guide.dot(src.dir);
    f.anisotropy=spread*fade(.1f,.64f,flat.length());
    float trust=fade(.05f,.49f,f.anisotropy);
    Vec a=tangent_basis(n,{1,0,0}).x;
    Vec u=tangent_basis(n,f.axes.local(flat)).x;
    if(a.dot(u)<0)u=-u;
    Basis local=tangent_basis(n,a*(1-trust)+u*trust);
    float twist=variation(src.key,11)*flux.variation*(1-.95f*trust);
    f.transverse=local.x*std::cos(twist)+local.z*std::sin(twist);
    f.incidence=.36f+.64f*sat(aim.y);
    float reach=flux.coherence*(2.f+2.65f*stratified(src.key+119));
    f.limit=std::min(reach,1.18f*std::max(flux.aperture.width,flux.aperture.depth));
    // A crowded patch receives more transverse flux than an isolated
    // tip. This bias is frozen at birth; later arrivals can only add.
    float crowd=src.competition;
    f.rate=(.176f+.68f*(1-src.strength)+.17f*crowd)*(.85f+.53f*stratified(src.key+9));
    f.aspect=(.72f+.49f*stratified(src.key+127))*std::pow(1.f-.971f*f.anisotropy,1.42f);
    f.rate*=(1.f-.53f*f.anisotropy)*(1-.32f*restricted);
    f.limit*=1-.49f*restricted;
    f.aspect=std::max(.095f,f.aspect);
    if(src.branch){
        f.limit*=.43f;
        f.rate*=.69f;
        f.aspect*=.77f;
    }
    f.taper=src.strength*(1-.45f*crowd*(1-restricted));
    f.chart=root.p;
    return f;
}
// Within a single delivery a crystal cannot move independently. Its
// exposed vertex only changes when a positive mass has been accepted.
// Keep this scratch local to the offer, never to a frame or an island.
struct Fronts {
    struct Entry {int64_t mg=0;Vec at;};
    vector<Entry> tips;
    Vec tip(const Crystal& f,const Cell& c){
        if(c.facet>=tips.size())tips.resize(c.facet+1);
        Entry& e=tips[c.facet];
        if(e.mg!=c.mg){e.mg=c.mg;e.at=f.front(c);}
        return e.at;
    }
};
static float reach_gain(const Domain& d,const Crystal& f,const Cell& c,Vec drive,Fronts& active){
    Vec tip=active.tip(f,c);
    Vec axis=f.axes.world(f.advance()).unit();
    float received=sq(sat(axis.dot(drive)))*f.incidence;
    float occlusion=0;
    for(auto& x:d.a)if(x.facet&&x.facet!=c.facet){
        auto& other=d.facets[x.facet-1];
        Vec lead=active.tip(other,x)-tip;
        float ahead=drive.dot(lead);
        if(ahead<=0)continue;
        float footprint=std::min(other.limit,other.rate*other.length)+.12f*ahead;
        float radial=(lead-drive*ahead).norm2()/std::max(1.e-8f,sq(footprint));
        occlusion+=fade(0,.8f,ahead/std::max(.01f,footprint))*std::exp(-1.6f*radial);
    }
    return std::sqrt(Ledge(f,f.length).access)*(.19f+received)*(.071f+.929f/(1+3.1f*occlusion));
}
// Solve for the largest affordable advance. The measured, clipped volume
// is monotone. Retain the old site if the new mass would be unresolvable.
static int64_t grow_region(Domain& d,const Flux& flux,Crystal& f,Cell& c,Vec base,
        int old,int64_t offer,Vec v){
    float to_mg=1.e6f*d.par.solid_rho;
    float target=float(c.mg+offer)/to_mg;
    float min_t=f.length;
    float natural=std::cbrt(target/(sq(f.rate)*f.aspect));
    float max_t=std::max(min_t*1.008f,std::max(.0003f,natural));
    float cap=std::min(2.f*flux.radius,flux.radius+(flux.target-base).length());
    // Arrival is per exposed area. Losing a side facet cannot transfer
    // all of its supply to an arbitrarily thin needle at the apex.
    float open=std::min(f.limit,f.rate*natural);
    float maximum=std::max(1.78f*natural,target/(.81f*sq(f.limit)*f.aspect));
    float advance_limit=(target-f.shell.volume)/(.46f*sq(open)*f.aspect);
    cap=std::min({cap,maximum,min_t+advance_limit});
    Advance use(f,base);
    Shell s;
    if(flux.limit.clearance(base)<-.00001f)return 0;
    auto inside=[&](const Shell& shape){
        for(int j=0;j<shape.size;j++){
            Vec p=base+f.axes.world(shape.points[j]);
            if(flux.limit.clearance(p)<-.00001f)return false;
        }
        return true;
    };
    // Clip only the upper envelope. Every smaller trial lies inside it.
    for(int k=0;k<12;k++){
        max_t=std::min(max_t,cap);
        if(max_t<=min_t||!use.grow(max_t,s))return 0;
        if(s.volume>=target||max_t>=cap)break;
        max_t*=1.55f;
    }
    Planes original=use.fixed;
    if(!use.enclose(flux.limit,s,max_t))return 0;
    bool clipped=original.count!=use.fixed.count;
    use.fixed=original;
    if(!use.confine(d,flux,s,old))return 0;
    // Reuse the trial only if no support changed. A changed delivery
    // boundary must be clipped again after resolving permanent contact.
    if((clipped||use.fixed.count!=original.count||
            std::memcmp(original.plane,use.fixed.plane,original.count*sizeof(Wall))!=0)
        &&!use.grow(max_t,s))return 0;
    const int permanent=use.fixed.count;
    if(!use.enclose(flux.limit,s,max_t))return 0;
    float vl=f.shell.volume;
    float vh=s.volume;
    if(vh<=vl)return 0;
    Shell best;
    float advance=0;
    for(int it=0;it<23;++it){
        float t=max_t;
        if(it!=0){
            float factor=std::clamp((target-vl)/std::max(1.e-12f,vh-vl),.14f,.86f);
            t=min_t+(max_t-min_t)*factor;
            if(!use.grow(t,s))return 0;
        }
        if(!inside(s)){max_t=t;vh=std::max(s.volume,target*1.32f);continue;}
        if(s.volume<=target+std::max(1.e-11f,target*1.e-7f)){
            best=s;advance=t;min_t=t;vl=s.volume;
            if(it==0||std::abs(target-s.volume)*to_mg<std::max(.37f,offer*.00001f))break;
        }else{max_t=t;vh=s.volume;}
    }
    if(!advance)return 0;
    int64_t received=std::min<int64_t>(offer,std::llround(double(best.volume)*to_mg)-c.mg);
    if(received<1)return 0;
    Vec old_com=c.p,old_v=c.v;
    float old_mass=float(c.mg);
    if(f.shell.count&&!f.prior.count)f.prior.copy(f.shell);
    f.shell=best;f.length=advance;f.pinned=0;
    for(int j=0;j<best.count;j++){
        bool fixed=false;
        for(int i=0;i<permanent;i++)fixed|=same_plane(best.planes[j],use.fixed.plane[i]);
        if(!fixed)break;
        ++f.pinned;
    }
    f.place(c,base);
    // The first moment of the new material is the difference of moments,
    // even when a laterally blocked face moves the centroid sideways.
    c.mg+=received;
    c.delay*=old_mass/c.mg;
    c.energy-=received*d.par.latent;
    c.angular=(c.angular+(old_com-c.p).cross(old_v-v))*(old_mass/c.mg);
    c.v=v+(old_v-v)*(old_mass/c.mg);
    c.strain=sat(.12f+.36f*(1-f.incidence)+.07f*f.pinned);
    return received;
}

}
