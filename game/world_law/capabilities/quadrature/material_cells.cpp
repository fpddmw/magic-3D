#include "cells.hpp"
#include "mechanics.hpp"
#include "air.hpp"
#include "aperture.hpp"
#include "wet_contact.hpp"
#include "reference.hpp"
#include "surface_observation.hpp"
#include "material_scope.hpp"
#include "material_span.hpp"
#include <numeric>
#include <atomic>
#include <memory>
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
    check(regions<=facet_limit&&tail+sizeof(mechanics)<=length);
    std::memcpy(&mechanics,src+length-sizeof(mechanics),sizeof(mechanics));
    auto cuts=tail+size_t(mechanics.open)*sizeof(uint64_t);
    check(cuts+size_t(mechanics.history)*sizeof(Seam)+sizeof(mechanics)==length);
    open_edges.resize(mechanics.open);
    if(!open_edges.empty())std::memcpy(open_edges.data(),src+tail,open_edges.size()*sizeof(uint64_t));
    check(std::is_sorted(open_edges.begin(),open_edges.end()));
    this->seams.resize(mechanics.history);
    if(!this->seams.empty())std::memcpy(this->seams.data(),src+cuts,this->seams.size()*sizeof(Seam));
    joint_edges.resize(hdr.joint_edges);
    if(hdr.joint_edges)std::memcpy(joint_edges.data(),src+seams,hdr.joint_edges*sizeof(uint64_t));
    check(std::is_sorted(joint_edges.begin(),joint_edges.end()));
    facets.resize(regions);
    if(regions)std::memcpy(facets.data(),src+end,regions*sizeof(Crystal));
    for(auto& f:facets){
        const Shell& s=f.shell;
        check(s.count>=4&&s.count<=wall_limit&&s.size>=12&&s.size<=6*wall_limit&&s.radius>0&&s.center.valid()
            &&f.prior.count>=0&&f.prior.count<=wall_limit&&f.pinned>=0&&f.pinned<=s.count);
        check(s.ends[s.count-1]==s.size&&s.volume>0&&s.area>0&&std::isfinite(s.radius)&&
            f.axes.x.valid()&&f.axes.y.valid()&&f.axes.z.valid()&&f.chart.valid()&&f.site.valid()&&
            f.aimed.valid()&&f.preferred.valid()&&f.slope.valid()&&f.transverse.valid());
        for(int k=0;k<s.count;k++)check(s.ends[k]>=s.start(k)+3&&s.ends[k]<=s.size&&
                s.planes[k].n.valid()&&std::isfinite(s.planes[k].d));
        for(int k=0;k<s.size;k++)check(s.points[k].valid());
        for(int k=0;k<f.prior.count;k++)check(f.prior.plane[k].n.valid()&&std::isfinite(f.prior.plane[k].d));
    }
    a.resize(hdr.count);
    rows.resize(hdr.parents);
    if(hdr.count)std::memcpy(a.data(),src+prefix,sizeof(Cell)*hdr.count);
    if(hdr.parents)std::memcpy(rows.data(),src+sizeof hdr,sizeof(Summary)*hdr.parents);
    check(hdr.next_id&&hdr.islands<=point_limit);
    vector<uint32_t> ids;
    ids.reserve(a.size());
    for(auto& c:a){
        // A body points at a representative cell, not a dense island id.
        // After a local edit the pending connectivity rebuild can move it.
        check(c.uid&&c.uid<hdr.next_id&&c.source_chart<=c.uid&&(!c.source_chart||c.facet)&&
            c.body<=((hdr.dirty&1)?point_limit:hdr.count)&&
            (!par.dry||c.solid())&&c.feed_origin.valid()&&c.feed_axis.valid()&&c.chart_normal.valid()&&
            c.tangent.valid()&&c.cleavage.valid()&&std::isfinite(c.air+c.strain+c.wet+c.delay+c.scar)&&
            std::isfinite(c.cap_plus+c.cap_minus+c.bond_area+c.cut_offset));
        check(c.bound.basis<=2000000000u&&c.bound.raw<=c.bound.basis&&
              int64_t(c.bound.raw)+c.bound.carbon+c.bound.moisture<=c.mg&&(!c.bound.basis||par.dry)&&
              c.bound.skin>0&&c.bound.skin<=1&&c.bound.recent_j>=0&&std::isfinite(c.bound.recent_j));
        ids.push_back(c.uid);
        check(c.facet<=regions&&(!c.facet||c.solid())&&c.serial<hdr.parents&&c.mg>0&&c.mg<=2000000000&&c.p.valid()&&c.v.valid()&&
            std::isfinite(c.surface_work)&&c.normal.valid()&&c.rest.valid()&&c.angular.valid()&&c.cap_plus>=0&&c.cap_minus>=0&&
            c.flex.valid()&&c.plastic>=0&&c.plastic<=1&&std::isfinite(c.stress)&&c.damage>=0&&c.damage<=1&&
            std::isfinite(c.area)&&c.area>=0&&c.energy>-4000000000000000LL&&c.energy<4000000000000000LL);
    }
    std::sort(ids.begin(),ids.end());
    check(std::adjacent_find(ids.begin(),ids.end())==ids.end());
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
void Domain::stage(const Params& p,const Domain* src){
    par=p;
    sides.clear();indexed=0;spent.clear();tractions.clear();exchange=0;
    if(src){
        supports=src->supports;sections=src->sections;
        a=src->a;rows=src->rows;facets=src->facets;
        joint_edges=src->joint_edges;open_edges=src->open_edges;seams=src->seams;
        mechanics=src->mechanics;next_id=src->next_id;islands=src->islands;dirty=src->dirty;
    }else{
        supports.reset();sections.reset();
        a.clear();rows.clear();facets.clear();joint_edges.clear();open_edges.clear();seams.clear();
        mechanics={};next_id=1;islands=0;dirty=false;
    }
}
static void include_cell(const Domain& d,const Cell& c,Vec& low,Vec& high){
    low=lo(low,c.p);high=hi(high,c.p);
    if(c.facet){
        const auto& f=d.facets[c.facet-1];
        for(int i=0;i<f.shell.size;i++){
            Vec pt=f.vertex(c,i);
            low=lo(low,pt);high=hi(high,pt);
        }
    }
}
Bytes Domain::save(uint64_t ticket) {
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
        include_cell(*this,c,hdr.low,hdr.high);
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
    mechanics.open=uint32_t(open_edges.size());
    mechanics.history=uint32_t(seams.size());
    const size_t tail=sizeof hdr+sizeof(Summary)*hdr.parents+sizeof(Work)*hdr.fields+
        sizeof(Cell)*hdr.count+sizeof(Crystal)*facets.size()+sizeof(uint64_t)*joint_edges.size();
    const size_t cuts=tail+open_edges.size()*sizeof(uint64_t);
    const size_t prefix=sizeof hdr+rows.size()*sizeof(Summary)+spent.size()*sizeof(Work);
    Bytes dst((ticket?prefix+sizeof(ticket):cuts+seams.size()*sizeof(Seam))+sizeof(mechanics));
    auto p=dst.data();
    std::memcpy(p,&hdr,sizeof hdr);p+=sizeof hdr;
    if(!rows.empty()){std::memcpy(p,rows.data(),rows.size()*sizeof(Summary));p+=rows.size()*sizeof(Summary);}
    if(!spent.empty()){std::memcpy(p,spent.data(),spent.size()*sizeof(Work));p+=spent.size()*sizeof(Work);}
    if(ticket){
        std::memcpy(p,&ticket,sizeof(ticket));
        std::memcpy(p+sizeof(ticket),&mechanics,sizeof(mechanics));
        return dst;
    }
    if(!a.empty())std::memcpy(p,a.data(),a.size()*sizeof(Cell));
    if(!facets.empty())std::memcpy(p+a.size()*sizeof(Cell),facets.data(),sizeof(Crystal)*facets.size());
    if(!joint_edges.empty())std::memcpy(p+a.size()*sizeof(Cell)+sizeof(Crystal)*facets.size(),
        joint_edges.data(),sizeof(uint64_t)*joint_edges.size());
    if(!open_edges.empty())std::memcpy(dst.data()+tail,open_edges.data(),sizeof(uint64_t)*open_edges.size());
    if(!seams.empty())std::memcpy(dst.data()+cuts,seams.data(),sizeof(Seam)*seams.size());
    std::memcpy(dst.data()+dst.size()-sizeof(mechanics),&mechanics,sizeof(mechanics));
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
    // A bed thinner than half a support still occupies one stratum,
    // with its actual mass and depth. No minimum dose is manufactured.
    int nx=size(width),ny=size(std::max(depth,par.h)),nz=size(span);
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
        if(time_rows){
            // Interleave the full emission interval even for a thick
            // opening. A few synchronous planes become a visible comb
            // once the stream accelerates. A permutation preserves its
            // centroid, including the incomplete last spatial column.
            stride=std::max(1,int(std::round(.381966f*n)));
            while(std::gcd(stride,n)>1)++stride;
        }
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
                int slot=int((uint64_t(j)*stride+stamp)%n);
                float jitter=.23f*(stratified(stamp+11*j)-stratified(stamp+11*(n-1-j)));
                along=(slot+.5f+jitter)/n-.5f;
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
inline void append_vapour(Bytes& out,const Domain::Vaporize& vapor){
    for(auto& e:vapor.groups){
        Air::append(out,e.p);Air::append(out,e.v);
        Air::append(out,e.mg);Air::append(out,e.mask);
    }
    Air::append(out,uint32_t(vapor.groups.size()));
}

static Bytes execute(Domain& domain,Reader& input,int op,uint64_t ticket){
    if(domain.par.dry)check(op==2||op==9||op==12||op==13||op==14||op==15||op==16||op==18||op==24||op==25||op==28||op==31||op==32);
    switch(op){
        case 31: return observe_span(domain,input);
        case 32:{
            int maximum=input.integer(point_limit);
            check(!input.left);
            const auto& sites=domain.tractions;
            size_t count=maximum?std::min(sites.size(),size_t(maximum)):sites.size();
            // Include the number observed before the display limit.
            // This query cannot change any physical contact, even when
            // a busy frame has many more sites than can be rendered.
            Bytes out(sizeof(uint32_t)+count*sizeof(SurfaceTraction));
            auto observed=uint32_t(sites.size());
            std::memcpy(out.data(),&observed,sizeof observed);
            if(!count)return out;
            // The contact precedes a possible split. Re-map its material
            // witness to the *surviving* island. No result of an earlier
            // solve, including a stale array index, is used as a pose.
            vector<size_t> order;
            if(count<sites.size()){
                order.reserve(sites.size());
                for(size_t i=0;i<sites.size();++i)order.push_back(i);
                std::partial_sort(order.begin(),order.begin()+count,order.end(),[&](size_t x,size_t y){
                    const auto& a=sites[x];const auto& b=sites[y];
                    float e=a.normal_j+a.shear_j,f=b.normal_j+b.shear_j;
                    return e!=f?e>f:(a.normal_ns!=b.normal_ns?a.normal_ns>b.normal_ns:x<y);
                });
            }
            // Select before resolving identities. Only allocate one lookup
            // per requested witness, even for a sparsely contacted volume.
            vector<uint32_t> keys(domain.a.size()+1);
            std::unordered_map<uint32_t,uint32_t> groups;
            groups.reserve(count);
            for(size_t i=0;i<count;++i)groups.emplace(sites[order.empty()?i:order[i]].uid,0);
            for(const auto& c:domain.a)if(c.solid()&&c.body&&c.body<keys.size()){
                uint32_t& k=keys[c.body];
                if(!k||k>c.uid)k=c.uid;
                auto it=groups.find(c.uid);
                if(it!=groups.end())it->second=c.body;
            }
            for(size_t i=0;i<count;++i){
                auto row=sites[order.empty()?i:order[i]];
                row.uid=keys[groups.at(row.uid)];
                std::memcpy(out.data()+sizeof observed+i*sizeof row,&row,sizeof row);
            }
            return out;
        }
        case 28:{
            // Reconcile an already paid bulk change from the existing
            // sensible reservoir. No source position was observed.
            // Add heat by capacity, remove by available sensible heat.
            check(domain.par.dry&&!domain.a.empty());
            double target=input.real();
            check(target>=0&&target==std::floor(target));
            int64_t total=0,mass=0;
            for(auto& c:domain.a){
                check(c.solid()&&c.energy>=0);
                total+=c.energy;
                mass+=c.mg;
            }
            int64_t remaining=int64_t(target)-total;
            bool supply=remaining>0;
            int64_t denominator=supply?mass:total;
            for(auto& c:domain.a){
                if(!remaining)break;
                int64_t weight=supply?c.mg:c.energy;
                if(!weight)continue;
                int64_t part=denominator==weight?remaining:
                    int64_t((__int128(remaining)*weight)/denominator);
                c.energy+=part;
                check(c.energy>=0);
                denominator-=weight;
                remaining-=part;
            }
            check(!remaining);
            break;
        }
        case 24: domain.stock(input);break;
        case 25: return domain.stock_surface(input);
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
        case 16: return survey_material(domain,input,ticket);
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
    return domain.save(ticket);
}
Bytes evaluate(const uint8_t *old,size_t n,const uint8_t *cmd,size_t k){
    Reader input{cmd,k};
    int op=input.integer(30);
    if(op==30){check(!n);return rigid_request(input);}
    check(op<=25);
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
    return execute(domain,input,op,0);
}
// Serial numbers live outside the simulation, including its snapshots.
// A packet from an identically sized, equally old owner must fail too.
static uint64_t next_ticket(){
    static std::atomic<uint64_t> count{0};
    return count.fetch_add(1,std::memory_order_relaxed)+1;
}
struct ReactingAir;
struct Resident {
    std::shared_ptr<ReactingAir> gas,proposal,spare;
    std::unique_ptr<Air> air;
    uint64_t air_generation=0;
    vector<Air::Transfer> reactions;
    std::unique_ptr<Domain> live,trial;
    uint64_t pending=0;
    Bytes offered;
    std::shared_ptr<int> joint;
    int slot=0;
};
Resident* create(){return new Resident;}
void destroy(Resident* owner){delete owner;}
Bytes transact(Resident& owner,const uint8_t* arg,size_t n,const uint8_t* cmd,size_t k){
    Reader input{cmd,k};
    int op=input.integer(45);
    if(op==45){
        check(!input.left&&!n&&owner.live&&owner.live->par.dry);
        return owner.live->stock_state();
    }
    if(op==40){
        check(!n&&!input.left);
        Bytes samples;
        if(owner.live)for(auto& c:owner.live->a)if(c.dispersed()){
            Air::append(samples,c.uid);Air::append(samples,int32_t(c.mg));
            Air::append(samples,c.p);Air::append(samples,c.v);Air::append(samples,-c.surface_work);
        }
        return samples;
    }
    if(op>=33&&op!=41)return air_command(owner.air,op,input,arg,n);
    auto& live=owner.live;
    if(op==21){
        check(!input.left&&!n);
        return live?live->save():Bytes{};
    }
    if(op==22||op==29){
        check(!input.left&&owner.pending&&owner.trial&&!owner.joint&&n>0&&
            n==owner.offered.size()&&!std::memcmp(arg,owner.offered.data(),n));
        if(op==22){
            owner.pending=0;
            owner.offered.clear();
            live.swap(owner.trial);
        }
        return {1};
    }
    Params p(input);
    // The server can finish the interval before its rigid nodes are
    // synchronized. Sample the completed poses in a private view, exactly
    // as in observe_span. Never consume a physics receipt or a trial here.
    if(n&&(op==3||op==8||op==25)){
        check(live&&!live->a.empty());
        Reader poses{arg,n};
        Domain view(p,nullptr,0);
        view.stage(p,live.get());
        view.restore_motion(poses);
        check(!poses.left);
        Bytes out=execute(view,input,op,0);
        if(op==3){
            // The old envelope can clip the new leading face.
            Vec bounds[2]={view.a.front().p,view.a.front().p};
            for(const auto& c:view.a)include_cell(view,c,bounds[0],bounds[1]);
            const auto size=out.size();
            out.resize(size+sizeof bounds);
            std::memcpy(out.data()+size,bounds,sizeof bounds);
        }
        return out;
    }
    // Observations see the committed version, including while a debit
    // is being checked. Spatial scratch is local to this owner.
    if(op==3||op==4||op==8||op==9||op==10||op==12||op==14||op==15||op==25||op==31||op==32){
        check(!n);
        if(!live)live=std::make_unique<Domain>(p,nullptr,0);
        live->par=p;
        return execute(*live,input,op,0);
    }
    auto& other=owner.trial;
    owner.pending=0;owner.joint.reset();owner.offered.clear();
    if(!other)other=std::make_unique<Domain>(p,nullptr,0);
    if(op==23){
        // Explicit recovery goes through the same snapshot validator.
        check(!input.left&&n&&!live);
        other=std::make_unique<Domain>(p,arg,n);
        Header h;
        std::memcpy(&h,arg,sizeof h);
        other->spent.resize(h.fields);
        if(h.fields)std::memcpy(other->spent.data(),arg+sizeof h+sizeof(Summary)*h.parents,h.fields*sizeof(Work));
        other->exchange=h.exchange;
        // Check the reconstructed bounds and per-serial records as
        // well as the packed size before accepting a recovery image.
        Bytes canonical=other->save();
        check(canonical.size()==n&&!std::memcmp(arg,canonical.data(),n));
    }else{
        check(!n);
        other->stage(p,live.get());
    }
    uint64_t ticket=next_ticket();
    if(op==41){
        // Same heat stencil, same atomic debit. The immutable suffix
        // supplies the new owners' positions, velocities and selections.
        Domain::Vaporize vapor{int64_t(input.real()),int64_t(input.real()),input.integer(4096),{}};
        check(vapor.latent<=100000000&&vapor.hot<=100000000&&!p.dry);
        other->exchange_heat(input,&vapor);
        check(!input.left);
        owner.offered=other->save(ticket);owner.pending=ticket;
        Bytes out=owner.offered;
        append_vapour(out,vapor);
        return out;
    }
    Bytes out=op==23?other->save(ticket):execute(*other,input,op,ticket);
    size_t extra=op==16?64:0;
    if(op!=20&&out.size()>extra){
        owner.offered.assign(out.begin(),out.end()-extra);
        owner.pending=ticket;
    }
    return out;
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
#include "stock.hpp"

#include "air_material.hpp"
#include "combustion.hpp"
#include "material_interface.hpp"
