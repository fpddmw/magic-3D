#include "cells.hpp"
#include "aperture.hpp"
#include "wet_contact.hpp"
#include "reference.hpp"
#include "surface_observation.hpp"
#include "material_scope.hpp"
#include <numeric>
namespace matter {

Domain::Domain(const Params& s,const uint8_t* src,size_t length) : par(s) {
    if(!length)return;
    Header hdr;
    check(length>=sizeof hdr);
    std::memcpy(&hdr,src,sizeof hdr);
    check(hdr.version==Header{}.version&&hdr.count<=point_limit&&hdr.parents<=row_limit&&hdr.fields<=drive_limit);
    size_t prefix=sizeof hdr+sizeof(Summary)*hdr.parents+sizeof(Work)*hdr.fields;
    size_t end=prefix+sizeof(Cell)*hdr.count;
    size_t regions=hdr.dirty>>1;
    size_t seams=end+regions*sizeof(Crystal);
    const size_t tail=seams+hdr.joint_edges*sizeof(uint64_t);
    check(regions<=facet_limit&&tail<=length);
    if(length!=tail){
        check(length>=tail+sizeof(uint32_t));
        uint32_t n;
        std::memcpy(&n,src+tail,4);
        check(n&&tail+4+sizeof(uint64_t)*n==length);
        open_edges.resize(n);
        std::memcpy(open_edges.data(),src+tail+4,n*sizeof(uint64_t));
        check(std::is_sorted(open_edges.begin(),open_edges.end()));
    }
    joint_edges.resize(hdr.joint_edges);
    if(hdr.joint_edges)std::memcpy(joint_edges.data(),src+seams,hdr.joint_edges*sizeof(uint64_t));
    facets.resize(regions);
    if(regions)std::memcpy(facets.data(),src+end,regions*sizeof(Crystal));
    for(auto& f:facets){
        const Shell& s=f.shell;
        check(s.count>=4&&s.count<=wall_limit&&s.size>=12&&s.size<=6*wall_limit&&s.radius>0&&s.center.valid()
            &&f.prior.count>=0&&f.prior.count<=wall_limit&&f.pinned>=0&&f.pinned<=s.count);
        for(int k=0;k<s.count;k++)check(s.ends[k]>=s.start(k)+3&&s.ends[k]<=s.size);
    }
    a.resize(hdr.count);
    rows.resize(hdr.parents);
    if(hdr.count)std::memcpy(a.data(),src+prefix,sizeof(Cell)*hdr.count);
    if(hdr.parents)std::memcpy(rows.data(),src+sizeof hdr,sizeof(Summary)*hdr.parents);
    for(auto& c:a){
        check(c.facet<=regions&&(!c.facet||c.solid())&&c.serial<hdr.parents&&c.mg>0&&c.mg<=2000000000&&c.p.valid()&&c.v.valid()&&
            c.normal.valid()&&c.rest.valid()&&c.angular.valid()&&std::isfinite(c.contact_flux)&&c.contact_flux>=0&&
            std::isfinite(c.area)&&c.area>=0&&c.energy>-4000000000000000LL&&c.energy<4000000000000000LL);
    }
    next_id=hdr.next_id;
    islands=hdr.islands;
    dirty=hdr.dirty&1;
}
void Domain::compact_facets(){
    if(facets.empty())return;
    int count=0;
    for(auto& c:a)if(c.facet)++count;
    if(count==int(facets.size()))return;
    vector<Crystal> kept;
    kept.reserve(count);
    for(auto& c:a)if(c.facet){
        kept.push_back(facets[c.facet-1]);
        c.facet=uint32_t(kept.size());
    }
    facets.swap(kept);
}
Bytes Domain::save() {
    compact_facets();
    Header hdr;
    for(auto& c:a)if(!c.uid)c.uid=next_id++;
    hdr.next_id=next_id;
    hdr.joint_edges=uint32_t(joint_edges.size());
    hdr.parents=uint32_t(rows.size());hdr.fields=uint32_t(spent.size());
    hdr.count=uint32_t(a.size());
    check(hdr.count<=point_limit&&hdr.parents<=row_limit);
    hdr.exchange=exchange;hdr.islands=islands;hdr.dirty=(uint32_t(facets.size())<<1)|uint32_t(dirty);
    if(!a.empty())hdr.low=hdr.high=a.front().p;
    for(auto& row:rows){
        auto key=row.serial;
        row=Summary{};
        row.serial=key;
    }
    for(auto& c:a){
        auto& row=rows[c.serial];
        check(c.p.valid()&&c.v.valid()&&c.rest.valid()&&c.angular.valid()&&c.mg>0);
        row.mg+=c.mg;
        row.energy+=c.energy;
        hdr.mass+=c.mg;hdr.heat+=c.energy;
        hdr.low=lo(hdr.low,c.p);hdr.high=hi(hdr.high,c.p);
        if(c.facet){
            auto& f=facets[c.facet-1];
            for(int i=0;i<f.shell.size;i++){
                Vec pt=f.vertex(c,i);
                hdr.low=lo(hdr.low,pt);hdr.high=hi(hdr.high,pt);
            }
        }
        if(c.solid()){
            hdr.ice+=c.mg;
            row.ice+=c.mg;
            row.ip+=c.p*float(c.mg);row.iv+=c.v*float(c.mg);
        }else{
            row.p+=c.p*float(c.mg);row.v+=c.v*float(c.mg);
        }
    }
    for(auto& row:rows){
        if(row.ice){row.ip=row.ip/float(row.ice);row.iv=row.iv/float(row.ice);}
        if(row.mg>row.ice){
            row.p=row.p/float(row.mg-row.ice);
            row.v=row.v/float(row.mg-row.ice);
        }else{row.p=row.ip;row.v=row.iv;}
    }
    Bytes dst(sizeof hdr+sizeof(Summary)*hdr.parents+sizeof(Work)*hdr.fields+sizeof(Cell)*hdr.count+sizeof(Crystal)*facets.size()+sizeof(uint64_t)*joint_edges.size());
    auto p=dst.data();
    std::memcpy(p,&hdr,sizeof hdr);p+=sizeof hdr;
    if(!rows.empty()){std::memcpy(p,rows.data(),rows.size()*sizeof(Summary));p+=rows.size()*sizeof(Summary);}
    if(!spent.empty()){std::memcpy(p,spent.data(),spent.size()*sizeof(Work));p+=spent.size()*sizeof(Work);}
    if(!a.empty())std::memcpy(p,a.data(),a.size()*sizeof(Cell));
    if(!facets.empty())std::memcpy(p+a.size()*sizeof(Cell),facets.data(),sizeof(Crystal)*facets.size());
    if(!joint_edges.empty())std::memcpy(p+a.size()*sizeof(Cell)+sizeof(Crystal)*facets.size(),
        joint_edges.data(),sizeof(uint64_t)*joint_edges.size());
    if(!open_edges.empty()){
        const size_t end=dst.size();
        const uint32_t count=uint32_t(open_edges.size());
        dst.resize(end+4+sizeof(uint64_t)*count);
        std::memcpy(dst.data()+end,&count,4);
        std::memcpy(dst.data()+end+4,open_edges.data(),sizeof(uint64_t)*count);
    }
    return dst;
}

static float stratified(uint32_t bits) {
    bits=(bits^(bits>>16))*0x7feb352du;
    bits=(bits^(bits>>15))*0x846ca68bu;
    return (bits^(bits>>16))*(1.f/4294967296.f);
}

// Resolve a quiescent ledger volume once, independently of inlets. Depth
// follows from actual mass and density. No region survives this operation.
void Domain::layer(Reader& r) {
    check(a.empty()&&rows.empty());
    float x=r.real(),z=r.real(),width=r.real(),span=r.real();
    int count=r.integer(row_limit);
    check(width>0&&span>0&&count>0);
    int64_t mass=0;
    rows.resize(count);
    for(auto& row:rows){
        row.serial=r.integer(2147483647);
        row.mg=r.integer(2000000000);
        check(row.serial&&row.mg>0);
        mass+=row.mg;
    }
    check(mass<=2000000000);
    float depth=mass*1.e-6f/(par.rho*width*span*(pi*.25f));
    auto size=[&](float d){
        float n=d/par.h;
        check(n>=.5f&&n<=point_limit);
        return int(std::round(n));
    };
    int nx=size(width),ny=size(depth),nz=size(span);
    check(int64_t(nx)*ny*nz<=2*point_limit);
    vector<int> columns;
    for(int k=0;k<nx*nz;++k){
        float u=(k%nx+.5f)/nx-.5f,w=(k/nx+.5f)/nz-.5f;
        if(u*u+w*w<=.25f)columns.push_back(k);
    }
    int64_t total=int64_t(columns.size())*ny;
    check(total>=count&&total<=point_limit&&total<=mass);
    a.reserve(size_t(total));
    int64_t used=0;
    for(int i=0;i<count;++i){
        int64_t left=rows[i].mg;
        used+=left;
        int end=int((total*used+mass/2)/mass);
        check(end>int(a.size()));
        for(int j=int(a.size());j<end;++j){
            Cell c;
            c.serial=i;
            c.mg=left/(end-j);left-=c.mg;
            check(c.mg>0);
            c.energy=c.mg*par.warm;
            // Group neighbours in columns. Use a small stratified offset
            // inside each stratum to avoid preferred slip planes.
            int k=columns[j/ny];
            float u=(k%nx+.5f+.16f*(stratified(3*j)-.5f))/nx;
            float v=(j%ny+.5f)/ny;
            float w=(k/nx+.5f+.16f*(stratified(3*j+1)-.5f))/nz;
            c.p=c.rest={x+width*u,par.bed+depth*v,z+span*w};
            c.normal={0,1,0};
            a.push_back(c);
        }
    }
}

// Integrate a real inlet cross section over the time covered by each paid
// slice. Mass quantization error and the centroid correction stay local.
void Domain::receive(Reader& r,Bytes* quote) {
    // The very same space-time quadrature is used for the quote and
    // delivery. Never redistribute a blocked share across the clear
    // portion or increase the head after a blockage.
    struct FlowShare {int64_t mg=0;Vec offset;uint32_t points=0;};
    static_assert(sizeof(FlowShare)==24);
    vector<int> large;
    bool occupied=std::any_of(a.begin(),a.end(),[](const Cell& c){return c.solid();});
    const float stencil=2.1f*par.h;
    if(occupied){
        grid.index(a,stencil);
        for(int i=0;i<int(a.size());++i)if(a[i].facet)large.push_back(i);
    }
    auto blocked=[&](const Cell& drop){
        float gap=.86f*par.reach(drop);
        bool stop=false;
        grid.nearby(drop.p,stencil,[&](int j){
            if(stop||!a[j].solid()||a[j].facet||(a[j].p-drop.p).norm2()>sq(stencil))return;
            stop=wet_contact(*this,a[j],drop.p,gap).gap<gap;
        });
        if(stop)return true;
        for(int j:large){
            auto& c=a[j];
            if((c.p-drop.p).norm2()>sq(facets[c.facet-1].shell.radius+gap))continue;
            if(wet_contact(*this,c,drop.p,gap).gap<gap)return true;
        }
        return false;
    };
    int count=r.integer(row_limit);
    check(count+rows.size()<=row_limit);
    if(quote)quote->resize(sizeof(FlowShare)*count);
    for(int k=0;k<count;k++){
        int serial=r.integer(2147483647);
        int seed=r.integer(2147483647);
        int64_t admitted=r.integer(2000000000);
        int64_t mass=r.integer(2000000000);
        Vec center=r.vec(),v=r.vec();
        float duration=r.real();
        Vec width=r.vec();
        float delay=r.real();
        Vec spin=r.vec();
        float elapsed=r.real();
        uint32_t mask=uint32_t(r.real());
        Aperture inlet(r);
        Basis socket;
        if(inlet.kind)socket=r.axes();
        check(mass>0&&duration>=0&&duration<=.101&&center.valid()&&v.valid());
        int n=std::clamp(int(std::round(mass*1.e-6/(par.rho*par.h*par.h*par.h))),1,point_limit);
        n=std::min<int>(n,int(mass));
        check(a.size()+n<=point_limit*2u);
        size_t first=a.size();
        const float volume=mass*1.e-6f/par.rho;
        const float depth=std::max(duration*v.length(),.35f*par.h);
        const float area=volume/depth;
        const float span=width.length();
        Vec z=v.norm2()>.0001f?v.unit():Vec{0,1,0};
        Vec x=(span>0?width:(std::abs(z.x)<.86f?Vec{1,0,0}:Vec{0,0,1}));
        x=(x-z*x.dot(z)).unit();
        Vec y=z.cross(x);
        Vec offset;
        int64_t left=mass;
        // Scrambled quadrature between consecutive intervals prevents a
        // permanent lattice along the stream without changing the launch.
        // Rotate successive disc quadratures by a decorrelated phase.
        // A fixed angular stride would print a helical seam on a column.
        uint32_t stamp=uint32_t(seed)*0x9e3779b1u;
        stamp=(stamp^(stamp>>16))*0x85ebca6bu;
        const float phase=(stamp>>8)*(2*pi/16777216.f);
        int layers=std::min(n,std::max(1,int(std::round(depth/par.h))));
        // A slit shares the same interval centroid and momentum as a
        // round source. Subdivide its *area* as well as its width.
        int strips=std::max(1,int(std::round(std::sqrt(area*float(n)/layers)/std::max(span,par.h))));
        if(span==0)strips=1;
        // A thin aperture may have fewer depth samples than it has
        // neighbours across. Stratify release times over the very same
        // paid interval as well. Otherwise acceleration separates entire
        // rows of points at once. A coprime permutation visits every time
        // stratum once, with zero mean offset, without extra mass points.
        const float thin=span>0?1-fade(1.24f,1.93f,area/(span*par.h)):0;
        float major=std::max(inlet.width,inlet.depth),minor=std::min(inlet.width,inlet.depth);
        int time_rows=0;
        float transverse_span=1;
        if(inlet.kind&&!inlet.weight&&n>=4){
            // A stratification of the *paid* space-time aperture, not
            // additional births. Estimate the number of independent
            // release times from both transverse dimensions.
            float pitch=std::cbrt(inlet.area()*depth/n);
            if(minor<pitch)pitch=std::sqrt(major*depth/n);
            time_rows=std::clamp(int(std::round(depth/pitch)),1,n);
            // One cell across the short axis integrates at its centroid.
            // A scatter over both faces would turn a film into corrugations.
            transverse_span=fade(.69f,1.65f,minor/pitch);
            // A parcel may travel farther than one spacing in a tick even
            // when the aperture is less than one spacing deep. Stagger
            // neighbours by half an interval before a row can detach.
            if(depth>pitch*.89f&&minor<pitch)time_rows=std::max(2,time_rows);
        }
        int stride=1;
        for(int j=0;j<n;j++){
            Cell c;
            int layer=(j*layers)/n;
            int start=(layer*n+layers-1)/layers;
            int end=((layer+1)*n+layers-1)/layers;
            float t=(j-start+.5f)/(end-start);
            float along=(layer+.5f+.14f*(stratified(stamp+3*j)-.5f))/layers-.5f;
            Vec q;
            if(time_rows){
                float u=(j+.5f+.32f*(stratified(stamp+7*j)-.5f))/n;
                int row=j%time_rows;
                int col=j/time_rows;
                float v=std::fmod((col+.5f)*.61803399f+row*.41421356f+phase/(2*pi),1.f);
                q=socket.world(inlet.uniform_section(u,transverse_span*(2*v-1)));
                // Stagger neighbouring columns without grouping all of
                // their releases at the same instant. Keep mean age exact.
                int begin=(j/time_rows)*time_rows;
                int rows_here=std::min(time_rows,n-begin);
                float jitter=.21f*(stratified(stamp+11*j)-stratified(stamp+11*(n-1-j)));
                along=(row+.5f)/rows_here-.5f+jitter/time_rows;
            }else if(inlet.kind){
                if(n%2==0||j<n-1){
                    auto code=Grid::hash(seed,j/2+1,1);
                    q=socket.world(inlet.offset(code))*(j%2?-1.f:1.f);
                }
                along=std::fmod((j+.5f)*.61803399f,1.f)-.5f;
            }else if(span>0){
                if(thin>0){
                    int size=end-start;
                    if(j==start){
                        stride=std::max(1,int(std::round(.381966f*size)));
                        while(std::gcd(stride,size)>1)++stride;
                    }
                    int slot=(int(stamp%size)+(j-start)*stride)%size;
                    float stagger=(layer+(slot+.5f)/size)/layers-.5f;
                    along+=thin*(stagger-along);
                }
                int band=((j-start)*strips)/(end-start);
                float transverse=(band+.5f+.32f*(stratified(stamp+3*j+1)-.5f))/strips-.5f;
                int begin=start+(band*(end-start)+strips-1)/strips;
                int until=start+((band+1)*(end-start)+strips-1)/strips;
                float side=(j-begin+.5f+.41f*(stratified(stamp+3*j+2)-.5f))/(until-begin)-.5f;
                // Equal-area strips of an oval outlet, irrespective of
                // aspect ratio. This tapers the free edges without adding
                // a feature to the downstream surface.
                float u=2.f*side;
                for(int it=0;it<3;++it){
                    float f=std::sqrt(std::max(.0001f,1-u*u));
                    u=std::clamp(u-(std::asin(u)+u*f-pi*side)/(2*f),-.99999f,.99999f);
                }
                float edge=std::sqrt(std::max(.0f,1-u*u));
                q+=x*(u*.5f*span)+y*(transverse*(4.f/pi)*edge*area/span);
            }else{
                float angle=j*2.39996323f+phase;
                q+=(x*std::cos(angle)+y*std::sin(angle))*std::sqrt(area*t/pi);
            }
            c.serial=uint32_t(rows.size());c.material_mask=mask;
            c.mg=left/(n-j);left-=c.mg;
            c.energy=c.mg*par.warm;
            c.p=center+q+v*delay;c.v=v;
            c.delay=std::max(0.f,delay-along*duration);
            offset+=q*float(c.mg);
            a.push_back(c);
        }
        offset=offset/float(mass);
        for(size_t i=first;i<a.size();i++){
            a[i].p-=offset;
            a[i].v+=spin.cross(a[i].p-center-v*delay);
            // Unroll consecutive incoming sections in material space.
            // A stationary nozzle does not paint the same stripe forever.
            a[i].rest=a[i].p-v*(elapsed+a[i].delay);
        }
        FlowShare share;
        if(occupied){
            auto start=a.begin()+first;
            a.erase(std::remove_if(start,a.end(),blocked),a.end());
        }
        for(size_t i=first;i<a.size();i++){
            const auto& x=a[i];
            share.mg+=x.mg;
            share.offset+=(x.p-center-v*delay)*float(x.mg);
        }
        share.points=uint32_t(a.size()-first);
        if(share.mg)share.offset=share.offset/float(share.mg);
        if(quote)std::memcpy(quote->data()+k*sizeof(FlowShare),&share,sizeof(FlowShare));
        else check(share.mg==admitted&&share.mg>0&&a.size()<=point_limit);
        rows.push_back(Summary{});
        rows.back().serial=serial;
    }
}
Bytes evaluate(const uint8_t *old,size_t n,const uint8_t *cmd,size_t k){
    Reader input{cmd,k};
    int op=input.integer(20);
    if(op==19){
        // Test event positions and dispersed shares against exactly the
        // same trimmed path as the forces. No snapshot or cell mutation.
        Region scope;
        scope.read_region(input);
        check(input.left%(3*sizeof(double))==0);
        Bytes inside(input.left/(3*sizeof(double)));
        for(auto& hit:inside)hit=scope.contains(input.vec());
        return inside;
    }
    if(op==11){
        // Pure spatial predicate. No lot copy or mutation on a flux quote.
        Region scope;
        scope.read_region(input);
        Vec p=input.vec();
        Basis axes=input.axes();
        Aperture mouth(input);
        check(!input.left&&mouth.kind);
        return {uint8_t(mouth.fits(scope,p,axes))};
    }
    Params p(input);
    Domain domain(p,old,n);
    switch(op){
        case 0: domain.receive(input);break;
        case 20:{
            Bytes shares;
            domain.receive(input,&shares);
            check(!input.left);
            return shares;
        }
        case 1: domain.exchange_heat(input);break;
        case 2: domain.move(input);break;
        case 3:{
            Bytes output=domain.sample(input.left&&input.integer(1));
            if(input.left)observe_surface(domain,input,output);
            return output;
        }
        case 4: return domain.probe(input);
        case 5: domain.withdraw(input);break;
        case 6: domain.layer(input);break;
        case 7: domain.deposit(input);break;
        case 8: return domain.boundaries(input);
        case 9: return domain.surface_hit(input);
        case 15: return sweep_segments(domain,input);
        case 16: return survey_material(domain,input);
        case 17: refine_rows(domain,input);break;
        case 18:{
            const auto bits=input.real();
            check(bits>=1&&bits<=UINT32_MAX&&bits==std::floor(bits));
            for(auto& c:domain.a)c.material_mask&=~uint32_t(bits);
            break;
        }
        case 10: return domain.reference(input);
        case 12: return domain.rigid_sections(input);
        case 13: domain.restore_motion(input);break;
        case 14: return domain.contact_sites(input);
        default: return {};
    }
    check(!input.left);
    return domain.save();
}
}
#include "space.hpp"
#include "deposition.hpp"
#include "reference.hpp"
#include "accretion.hpp"
#include "rigid_sections.hpp"
#include "transport.hpp"
#include "front.hpp"
#include "erosion.hpp"
#include "boundary.hpp"
#include "bearing.hpp"
