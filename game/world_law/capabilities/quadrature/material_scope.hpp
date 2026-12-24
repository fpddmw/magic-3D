#pragma once
#include "space.hpp"
namespace matter {
// Reads the last committed domain, never a tessellated or LOD surface.
// A bit is allocated by the phase owner. Dead slots are cleared at the shared commit.
// A plain read returns 64 bytes regardless of the number of cells.
static Bytes survey_material(Domain& d,Reader& r,uint64_t ticket){
    bool whole=r.left==4*sizeof(double);
    Region zone;
    if(!whole)zone.read_region(r);
    unsigned bit=unsigned(r.real());
    bool mark=r.integer(1);
    bool reset=r.integer(1);
    // Mechanical ownership can be captured on a whole existing lot or
    // on the component under the cursor. The index is used once, on the
    // same committed version, and never stored as a persistent address.
    uint32_t body=whole?r.integer(point_limit):0;
    check(!whole||(mark&&reset));
    check(!r.left&&(!(mark||reset)||bit)&&(!bit||!(bit&(bit-1))));
    struct Measures {int64_t mg=0,ice=0,local=0;Vec p,v,inside;float specific=0;} m;
    static_assert(sizeof(Measures)==64);
    int64_t sensible=0,cold=0;
    for(auto& c:d.a){
        bool inside=whole?(!body||(c.solid()&&c.body==body)):zone.contains(c.p);
        if(reset)c.material_mask&=~bit;
        if(mark&&inside)c.material_mask|=bit;
        if(bit&&!(c.material_mask&bit))continue;
        if(inside){m.local+=c.mg;m.inside+=c.p*float(c.mg);}
        if(!bit&&!inside)continue;
        m.mg+=c.mg;
        if(c.solid()){
            m.ice+=c.mg;
            cold+=std::min<int64_t>(0,c.energy+c.mg*d.par.latent);
        }
        else sensible+=std::max<int64_t>(0,c.energy);
        m.p+=c.p*float(c.mg);
        m.v+=c.v*float(c.mg);
    }
    if(m.mg>m.ice)m.specific=float(double(sensible)/(m.mg-m.ice));
    else if(m.ice)m.specific=float(double(cold)/m.ice);
    if(m.local)m.inside=m.inside/float(m.local);
    if(m.mg){m.p=m.p/float(m.mg);m.v=m.v/float(m.mg);}
    Bytes bytes;
    if(mark||reset)bytes=d.save(ticket);
    auto at=bytes.size();
    bytes.resize(at+sizeof m);
    std::memcpy(bytes.data()+at,&m,sizeof m);
    return bytes;
}

// Coarse quadrature centres overlap at the scale of a refined parcel.
// Resolve that overlap in the sample positions, before the first pressure
// solve. The correction has zero first moment for EACH parent, so it
// supplies neither work, impulse nor a spurious angular impulse.
static void distribute_volume(Domain& d){
    const auto n=d.a.size();
    vector<float> radius(n),mass(d.rows.size());
    vector<Vec> correction(n),mean(d.rows.size());
    const float h=d.par.h;
    for(size_t i=0;i<n;i++){
        auto& c=d.a[i];
        mass[c.serial]+=c.mg;
        radius[i]=.532f*h*std::cbrt(d.par.units(c));
    }
    // Finish against the same poly6 kernel as the pressure solve. A
    // separation constraint alone misses compressed pockets in a cloud.
    const float support=1.9f,w0=315.f/(64.f*pi*support*support*support);
    vector<float> rho(n);
    for(int it=0;it<44;it++){
        const bool density=it>=15;
        if(density){
            for(size_t i=0;i<n;i++)rho[i]=w0*d.par.units(d.a[i]);
            d.grid.visit<Grid::Full>(d.a,support*h,[&](int i,int j,Vec,float r2){
                float q=1-r2/sq(support*h);
                float k=w0*q*q*q;
                rho[i]+=k*d.par.units(d.a[j]);
                rho[j]+=k*d.par.units(d.a[i]);
            });
        }
        std::fill(correction.begin(),correction.end(),Vec{});
        std::fill(mean.begin(),mean.end(),Vec{});
        float overlap=0;
        d.grid.visit<Grid::Full>(d.a,(density?support:1.26f)*h,[&](int i,int j,Vec offset,float r2){
            const auto& x=d.a[i];const auto& y=d.a[j];
            float r=std::sqrt(r2);
            float span=radius[i]+radius[j];
            float push=.69f*std::max(0.f,(density?.74f:1.f)*span-r);
            if(density){
                float q=1-r2/sq(support*h);
                float excess=std::max(0.f,rho[i]-.956f)+std::max(0.f,rho[j]-.956f);
                push+=.26f*h*q*q*excess;
            }
            if(push==0)return;
            overlap=std::max(overlap,push);
            Vec tangent=r>1.e-8f?offset/r:Vec{1,0,0};
            Vec shift=tangent*(push/(x.mg+y.mg));
            correction[i]-=shift*y.mg;correction[j]+=shift*x.mg;
        });
        if(overlap<.0002f*h&&density)break;
        for(size_t i=0;i<n;i++){
            const auto& c=d.a[i];
            correction[i]=correction[i].limit(.36f*h);
            mean[c.serial]+=correction[i]*(c.mg/mass[c.serial]);
        }
        for(size_t i=0;i<n;i++){
            auto& c=d.a[i];
            c.p+=correction[i]-mean[c.serial];
            c.rest=c.p;
        }
    }
}

// Spatial refinement of existing mobile volumes. Each row is expanded
// around its measured centroid at its own density. No inlet, launch,
// thermal initialization, mint, new serial, or second motion integrator.
static void refine_rows(Domain& d,Reader& r){
    check(d.a.empty()&&d.rows.empty());
    int n=r.integer(row_limit);
    for(int i=0;i<n;i++){
        Summary row;
        row.serial=r.integer(2147483647);
        int64_t mass=r.integer(2000000000);
        int64_t heat=int64_t(r.real());
        Vec p=r.vec(),v=r.vec();
        unsigned tag=unsigned(r.real());
        check(row.serial&&mass&&heat>=0&&p.valid()&&v.valid());
        double volume=mass*1.e-6/d.par.rho;
        int count=int(std::clamp(std::round(volume/std::pow(double(d.par.h),3)),1.,double(mass)));
        check(d.a.size()+count<=point_limit);
        int64_t left=mass,energy=heat;
        float radius=std::cbrt(volume*3/(4*pi));
        Vec center;
        auto start=d.a.size();
        for(int j=0;j<count;j++){
            // Stratify the volume in antipodal pairs. Preserve the slice's
            // first moment even when the indivisible remainder is one mg.
            Cell c;
            c.serial=i;c.material_mask=tag;
            c.mg=left/(count-j);
            c.energy=j+1==count?energy:std::llround(double(energy)*double(c.mg)/double(left));
            energy-=c.energy;left-=c.mg;
            int pair=j/2;
            float u=std::fmod((pair+.5f)*.754877666f+float(i)*.3917f,1.f);
            float z=std::fmod((pair+.5f)*.56984029f+float(i)*.1783f,1.f)*2-1;
            float t=2*pi*std::fmod((pair+.5f)*.41421356f+i*.381966f,1.f);
            float w=std::sqrt(std::max(0.f,1-z*z));
            c.p=Vec{w*std::cos(t),z,w*std::sin(t)}*((j%2?-1:1)*radius*std::cbrt(u));
            if(j%2==0&&j+1==count)c.p={};
            center+=c.p*float(c.mg);
            c.v=v;d.a.push_back(c);
        }
        Vec correction=p-center/float(mass);
        for(auto j=start;j<d.a.size();j++){
            auto& c=d.a[j];c.p+=correction;c.rest=c.p;
        }
        d.rows.push_back(row);
    }
    distribute_volume(d);
}
}
