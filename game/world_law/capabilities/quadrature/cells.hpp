#pragma once
#include "material_cells.h"
#include <algorithm>
#include <array>
#include <cmath>
#include <cstring>
#include <limits>
#include <memory>
#include <stdexcept>
#include <type_traits>
#include <unordered_map>

namespace matter {
using std::vector;
constexpr float pi=3.14159265f;
constexpr float weld_epsilon=.000021f;
constexpr int point_limit=32768, row_limit=128, drive_limit=32;
inline float sq(float s) {return s*s;}
inline float sat(float s) {return std::clamp(s,0.f,1.f);}
inline float fade(float a,float b,float t) {t=sat((t-a)/(b-a));return t*t*(3-2*t);}
struct Vec {
    float x=0,y=0,z=0;
    Vec operator+(Vec b)const{return {x+b.x,y+b.y,z+b.z};}
    Vec operator-(Vec b)const{return {x-b.x,y-b.y,z-b.z};}
    Vec operator-()const{return {-x,-y,-z};}
    Vec operator*(float f)const{return {x*f,y*f,z*f};}
    Vec operator/(float f)const{return *this*(1.f/f);}
    Vec& operator+=(Vec b){return *this=*this+b;}
    Vec& operator-=(Vec b){return *this=*this-b;}
    Vec& operator*=(float s){return *this=*this*s;}
    float dot(Vec b)const{return x*b.x+y*b.y+z*b.z;}
    Vec cross(Vec b)const{return {y*b.z-z*b.y,z*b.x-x*b.z,x*b.y-y*b.x};}
    float norm2()const{return dot(*this);}
    float length()const{return std::sqrt(norm2());}
    Vec unit()const{return *this/std::max(length(),1.e-10f);}
    Vec limit(float f)const{return norm2()>f*f?unit()*f:*this;}
    Vec abs()const{return {std::abs(x),std::abs(y),std::abs(z)};}
    float high()const{return std::max(x,std::max(y,z));}
    bool valid()const{return std::isfinite(x)&&std::isfinite(y)&&std::isfinite(z);}
};
inline Vec lo(Vec a,Vec b){return {std::min(a.x,b.x),std::min(a.y,b.y),std::min(a.z,b.z)};}
inline Vec hi(Vec a,Vec b){return {std::max(a.x,b.x),std::max(a.y,b.y),std::max(a.z,b.z)};}
struct Basis {
    Vec x{1,0,0},y{0,1,0},z{0,0,1};
    Vec local(Vec v)const{return {x.dot(v),y.dot(v),z.dot(v)};}
    Vec world(Vec v)const{return x*v.x+y*v.y+z*v.z;}
};
inline void check(bool ok){if(!ok) throw std::invalid_argument("invalid subcell packet");}
struct Reader {
    const uint8_t *p;
    size_t left;
    double real(){
        double d;
        check(left>=8);
        std::memcpy(&d,p,8);
        p+=8;left-=8;
        check(std::isfinite(d)&&std::abs(d)<9.e15);
        return d;
    }
    int integer(int upper){
        double d=real();
        check(d>=0&&d<=upper&&d==std::floor(d));return int(d);
    }
    Vec vec(){return {float(real()),float(real()),float(real())};}
    Basis axes(){return {vec(),vec(),vec()};}
};
// A material point has exactly one velocity. The phase front transfers
// integer mass to a new point with its own momentum, within the same serial.
// Bound mass belongs to the material chart. Zero basis means that
// this point has never admitted a reactive material constitution.
struct BoundStock {
    uint32_t basis=0, raw=0, carbon=0, moisture=0;
    // A share of the heat already in Cell::energy, not another source.
    // Only the unspread part contributes to the skin/bulk difference.
    float recent_j=0, skin=1;
    float intact()const{return basis?std::min(1.f,float(raw)/basis):1.f;}
    float exterior(float bulk,float capacity)const{
        if(!recent_j||skin>=1)return bulk;
        float excess=std::min(recent_j,capacity*std::max(0.f,bulk-288.f));
        return std::max(bulk,std::min(1700.f,bulk+excess*(1-skin)/(capacity*skin)));
    }
    void partition(BoundStock& other,double fraction){
        auto split=[&](uint32_t& v,uint32_t& w){
            v=uint32_t(std::llround(v*fraction));w-=v;
        };
        split(basis,other.basis);split(raw,other.raw);
        split(carbon,other.carbon);split(moisture,other.moisture);
        recent_j*=float(fraction);other.recent_j-=recent_j;
    }
};
struct Cell {
    Vec p,v;
    Vec angular;                 // unresolved angular momentum per kg, m²/s
    uint32_t serial=0;           // keep the packed record free of padding
    int64_t mg=0, energy=0;
    uint32_t uid=0;               // stable within this lot, including array compaction
    uint32_t feed_base=0;        // first layer this terminal patch still connects to
    uint32_t feed_key=0;         // current terminal layer of an inlet column
    Vec feed_origin,feed_axis;   // advected socket, not a kinematic lock
    Vec chart_normal;            // formation normal in the original chart
    Vec tangent{1,0,0};          // material orientation, also on a curved skin
    uint32_t material_mask=0;
    Vec rest;                   // local material at formation, advected coordinate in liquid
    float air=0;                // integrated free-surface entrainment
    Vec normal;                 // outward at deposition
    float area=0;               // tangent footprint; nonzero only for solid
    float strain=0, wet=0;
    float delay=0;                // launch interval already elapsed before arrival
    uint32_t contact_bits=0;
    uint32_t body=0, facet=0;   // 1-based index of an optional local boundary
    float cap_plus=0,cap_minus=0; // new occupied depths at the two ends of a lamina
    float stress=0,damage=0;    // utilization this step and irreversible local damage
    static constexpr uint32_t reshaped=1u<<9; // reclip old bonds at the next material commit
    uint32_t motion=0,face_id=0; // lease state, persistent complementary cut id
    Vec cleavage;                 // local normal in material coordinates
    float scar=0;                 // exposed fracture fraction, independent of damage
    uint32_t anchor=0;
    float bond_area=0;
    float cut_offset=0;           // local fracture plane, retained through erosion
    uint32_t cohort=0;            // bonded material before the last local repair
    uint32_t region=0;            // material-space discretization, not a motion owner
    // Mechanical deformation lives on the material point. On a solid
    // this is the carrier-local elastic displacement. For liquids x,y
    // hold the free-surface mode (elevation m and rate m/s), z the
    // local void depth released since the previous pressure step. Transfer
    // clears it when a share changes its constitutive law.
    Vec flex;
    float plastic=0;               // accumulated irreversible equivalent strain
    uint32_t revision=0;            // changes to material geometry, not rigid pose
    uint32_t source_chart=0;        // descendants of the same refined solid
    // Reuses the zeroed word in the saved layout. Positive values store
    // sub-grid interfacial work (J), negative ones the size of separated
    // mobile droplets (m). Never change the ledger lot or phase here.
    float surface_work=0;
    BoundStock bound;
    bool dispersed()const{return !solid()&&surface_work<0;}
    uint32_t chart_id()const{return source_chart?source_chart:uid;}
    bool solid()const{return area>0;}
    bool grew()const{return cap_plus>0||cap_minus>0;}
};
// History belongs to the two material witnesses. Neither the transient
// component index nor the current collision proxy can be a seam address.
struct Seam {
    uint64_t key=0;
    Vec first,second;             // common patch centre in each formation chart
    Vec out_first,out_second;
    float area=0,loss=0;          // lost cohesive fraction, independent of exposure
    uint32_t face=0;
    float spent=0;                // dissipated work per original square metre
};
struct NetworkState {
    uint32_t sequence=0,open=0,history=0;
    uint32_t regions=0,links=0;
    float potential=0,dissipated=0,max_flex=0;
};
struct Summary {
    int64_t serial=0, mg=0, ice=0, energy=0;
    Vec p,v,ip,iv;
};
struct Header {
    uint32_t version=0x49493415,count=0,parents=0,fields=0;
    int64_t mass=0,ice=0,heat=0,exchange=0;
    Vec low,high;
    uint32_t islands=0,dirty=0,next_id=1,joint_edges=0;
};
struct Work {
    double asked=0,given=0,work=0;
    Vec slip; float liquid_ns=0;
    Vec impulse,moment;
    int64_t retained_mg=0,eligible_mg=0;
    Vec application; uint32_t witness=0;
};
static_assert(sizeof(Cell)==288 && sizeof(Seam)==72 && sizeof(NetworkState)==32);
static_assert(sizeof(Header)==88 && sizeof(Summary)==80 && sizeof(Work)==96);
struct Params {
    float dt,h,bed;
    Vec gravity;
    bool dry=false;
    float rho,solid_rho;
    int64_t warm,latent;
    float sound,cohesion,shear,compression,drag,bounce,conduction,film_tension,film_drag;
    float cp,cp_solid,melt,boil,diffusivity;
    explicit Params(Reader& r){
        dt=r.real();h=r.real();bed=r.real();gravity=r.vec();
        rho=r.real();solid_rho=r.real();
        dry=rho==0;
        if(dry){
            // A dry inventory has a mass density and sensible heat.
            // It grants no liquid port, latent reservoir or phase curve.
            cp_solid=r.real();diffusivity=r.real();bounce=r.real();
            check(dt>0&&dt<=.101f&&h>=.0001f&&h<=1&&solid_rho>0&&cp_solid>0&&
                diffusivity>=0&&bounce>=0&&bounce<=1);
            cp=cp_solid;warm=latent=0;melt=boil=0;
            sound=cohesion=shear=compression=drag=conduction=film_tension=film_drag=0;
            return;
        }
        warm=r.real();latent=r.real();
        sound=r.real();cohesion=r.real();shear=r.real();compression=r.real();
        drag=r.real();bounce=r.real();conduction=r.real();
        film_tension=r.real();film_drag=r.real();
        cp=r.real();cp_solid=r.real();melt=r.real();boil=r.real();diffusivity=r.real();
        check(cp>0&&cp_solid>0&&melt>0&&boil>melt&&diffusivity>=0);
        check(film_tension>=0&&film_drag>=0);
        check(dt>0&&dt<=.101f&&h>=.0001f&&h<=1&&rho>0&&solid_rho>0&&latent>0&&warm>=0);
    }
    float volume(const Cell& c)const{return c.mg*1.e-6f/(c.solid()?solid_rho:rho);}
    float units(const Cell& c)const{return volume(c)/(h*h*h);}
    float depth(const Cell& c)const{return volume(c)/c.area;}
    // Smallest independently transported phase fraction. A complete
    // donor and a real contact with a receiver never need this cutoff.
    double minimum_phase_mg()const{return .022*rho*h*h*h*1.e6;}
    // A bulk phase change with no receiving surface must resolve both
    // independent centres. A supported interface has its own measured
    // footprint and can accept an arbitrarily thin growing layer.
    bool resolves_split(const Cell& c,int64_t moved)const{
        if(moved==c.mg)return true;
        if(moved<minimum_phase_mg())return false;
        if(c.solid())return true;
        double half=.5*h*std::pow(volume(c),2.f/3.f)*1.e6;
        return moved>=half*solid_rho&&c.mg-moved>=half*rho;
    }
    double temperature(const Cell& c)const{
        double u=double(c.energy)/c.mg;
        return melt+std::max(0.,u)/cp+std::min(0.,u+latent)/cp_solid;
    }
    float reach(const Cell& c)const{return c.solid()?std::sqrt(c.area/pi):.5f*std::cbrt(volume(c));}
};

// Compact world-space bins. A key collision never creates a neighbour.
// Iterate each unordered pair once. The 14-cell half stencil also covers
// widely separated splashes without allocating the intervening space.
struct Grid {
    struct Bucket { int x,y,z,head,link; };
    vector<int> slots,next;
    vector<Bucket> bins;
    unsigned mask=0;
    static unsigned hash(int x,int y,int z){
        return unsigned(x)*73856093u ^ unsigned(y)*19349663u ^ unsigned(z)*83492791u;
    }
    int find(int x,int y,int z)const{
        for(int k=slots[hash(x,y,z)&mask];k>=0;k=bins[k].link){
            auto& b=bins[k];
            if(b.x==x&&b.y==y&&b.z==z)return k;
        }
        return -1;
    }
    void index(const vector<Cell>& a,float width){
        unsigned m=128;
        while(m<2*a.size()) m<<=1;
        mask=m-1;
        slots.assign(m,-1);bins.clear();next.resize(a.size());
        const float inv=1/width;
        for(int i=int(a.size())-1;i>=0;--i){
            Vec q=a[i].p*inv;
            check(q.valid()&&q.abs().high()<1.e8f);
            int x=int(std::floor(q.x)),y=int(std::floor(q.y)),z=int(std::floor(q.z));
            int id=find(x,y,z);
            if(id<0){
                unsigned k=hash(x,y,z)&mask;
                id=int(bins.size());
                bins.push_back({x,y,z,-1,slots[k]});
                slots[k]=id;
            }
            next[i]=bins[id].head;
            bins[id].head=i;
        }
    }
    template<typename F> void nearby(Vec p,float width,F action)const{
        Vec q=p/width;
        int x=int(std::floor(q.x)),y=int(std::floor(q.y)),z=int(std::floor(q.z));
        for(int i=x-1;i<=x+1;i++)for(int j=y-1;j<=y+1;j++)for(int k=z-1;k<=z+1;k++){
            int slot=find(i,j,k);
            if(slot<0)continue;
            for(int b=bins[slot].head;b>=0;b=next[b])action(b);
        }
    }
    // Compact stencils miss the far end of a long facet. Bound the
    // finite supports in each already indexed bucket once, including
    // their travel when requested. Restore the original visitation
    // order before solving impulses or assigning a thermal partner.
    struct Footprints {
        struct Bound { Vec low,high; int start,end; };
        struct Ball { Vec p; float radius; int index; };
        vector<Bound> bounds;
        vector<Ball> balls;
        vector<int> matches;
        vector<uint64_t> ordered;
        // Every ball appears in just one bucket. For dense queries a
        // reusable bit per index restores the same ascending order in
        // linear time. Avoid scanning a large frontier for sparse hits.
        void order(){
            if(matches.size()<32||ordered.size()>matches.size()*4){
                std::sort(matches.begin(),matches.end());
                return;
            }
            for(unsigned i:matches)ordered[i>>6]|=uint64_t(1)<<(i&63);
            int out=0;
            for(unsigned i=0;i<ordered.size();++i){
                uint64_t word=ordered[i];
                if(!word)continue;
                ordered[i]=0;
                for(;word;word&=word-1)matches[out++]=int(i*64+__builtin_ctzll(word));
            }
        }
        // Compact hierarchy over occupied buckets. The query is exact
        // against every swept sphere and restores the original ordering.
        struct Node {Vec low,high;int end,skip;};
        vector<Node> nodes;
        void index(int from,int to){
            Vec low=bounds[from].low,high=bounds[from].high;
            for(int j=from+1;j<to;++j){
                low=lo(low,bounds[j].low);high=hi(high,bounds[j].high);
            }
            int here=int(nodes.size());
            nodes.push_back({low,high,to,0});
            if(to-from>8){
                Vec span=high-low;
                int mid=(from+to)/2;
                auto center=[&](const Bound& b){
                    Vec v=b.low+b.high;
                    return span.x>=span.y&&span.x>=span.z?v.x:span.y>=span.z?v.y:v.z;
                };
                std::nth_element(bounds.begin()+from,bounds.begin()+mid,bounds.begin()+to,
                    [&](const Bound& a,const Bound& b){return center(a)<center(b);});
                index(from,mid);index(mid,to);
            }
            nodes[here].skip=int(nodes.size());
        }
        const vector<int>& near(Vec p,float radius){
            matches.clear();
            float reach=radius*(1.f+1.e-5f)+1.e-6f;
            int start=0,cursor=0;
            while(start<int(bounds.size())){
                int end=int(bounds.size());
                if(!nodes.empty()){
                    auto& node=nodes[cursor++];
                    if((node.low-p).high()>reach||(p-node.high).high()>reach){
                        start=node.end;cursor=node.skip;continue;
                    }
                    if(node.skip>cursor)continue;
                    end=node.end;
                }
                for(;start<end;++start){
                    auto& b=bounds[start];
                    if((b.low-p).high()>reach||(p-b.high).high()>reach)continue;
                    for(int i=b.start;i<b.end;++i){
                        auto& ball=balls[i];
                        if((ball.p-p).norm2()<=sq(reach+ball.radius))matches.push_back(ball.index);
                    }
                }
            }
            order();
            return matches;
        }
    };
    template<typename Radius> Footprints footprints(const vector<Cell>& a,Radius radius)const{
        Footprints f;f.ordered.resize((a.size()+63)>>6);f.balls.reserve(a.size());f.bounds.reserve(bins.size());
        for(auto& b:bins){
            int start=f.balls.size();
            Vec low,high;
            for(int i=b.head;i>=0;i=next[i]){
                float r=radius(i);
                if(r<0)continue;
                Vec p=a[i].p,v{r,r,r};
                if(start==int(f.balls.size())){low=p-v;high=p+v;}
                else{low=lo(low,p-v);high=hi(high,p+v);}
                f.balls.push_back({p,r,i});
            }
            if(start<int(f.balls.size()))f.bounds.push_back({low,high,start,int(f.balls.size())});
        }
        if(f.bounds.size()>=64)f.index(0,int(f.bounds.size()));
        return f;
    }
    // Visit compact rows in the established pair order. Dry pairs never
    // enter a fluid solve. A uniformly owned bin cannot collide with
    // another part of the same rigid island. No sampling or contact loss.
    enum Query { Full, Wet, Join, Collide };
    struct Point { Vec p;int i; };
    struct Row { int from,end;uint32_t owner; };
    vector<Point> points;
    vector<Row> rows;
    template<Query mode=Full,typename F> void visit(const vector<Cell>& a,float width,F action){
        index(a,width);
        rows.clear();rows.reserve(bins.size());
        points.clear();points.reserve(a.size());
        for(auto& b:bins){
            int from=int(points.size());
            uint32_t owner=0;
            for(int i=b.head;i>=0;i=next[i]){
                auto& c=a[i];
                if(c.facet)continue;
                if constexpr(mode==Join||mode==Collide)if(!c.solid())continue;
                if constexpr(mode==Wet||mode==Collide){
                    uint32_t key=mode==Wet?uint32_t(c.solid()):c.body;
                    if(from==int(points.size()))owner=key;
                    else if(owner!=key)owner=0;
                }
                points.push_back({c.p,i});
            }
            rows.push_back({from,int(points.size()),owner});
        }
        float cut=width*width;
        for(size_t k=0;k<bins.size();k++){
            auto& b=bins[k];Row row=rows[k];
            if(row.from==row.end)continue;
            Row list[14];int n=0;
            if(!row.owner)list[n++]=row;
            for(int dx=0;dx<=1;++dx)for(int dy=dx?-1:0;dy<=1;++dy)
                for(int dz=dx||dy?-1:1;dz<=1;++dz){
                    int id=find(b.x+dx,b.y+dy,b.z+dz);
                    if(id<0)continue;
                    Row other=rows[id];
                    if(other.from==other.end||(row.owner&&row.owner==other.owner))continue;
                    list[n++]=other;
                }
            for(int ii=row.from;ii<row.end;++ii){
                Point p=points[ii];
                if(!row.owner)list[0].from=ii+1;
                for(int l=0;l<n;l++)for(int jj=list[l].from;jj<list[l].end;jj++){
                    Vec d=points[jj].p-p.p;
                    float d2=d.norm2();
                    if(d2<cut)action(p.i,points[jj].i,d,d2);
                }
            }
        }
    }
};
struct Bounds { Vec min,max; };
}
#include "crystalline_boundary.hpp"
namespace matter {
struct CookedSupports;
struct SectionCache;
// Observations of solved contacts, in SI units. Only the current motion
// step owns these. No persistence in a material snapshot, no feedback
// into friction, support, refinement or fracture.
struct SurfaceTraction {
    Vec point,normal,slip;
    float normal_ns,shear_ns,normal_j,shear_j,wet;
    uint32_t uid,side; // 0 bed, 1 finite support, 2 another moving section
};
static_assert(sizeof(SurfaceTraction)==64);
struct Domain {
    // Derived geometry has no independent mass or motion. A staged
    // command starts with the committed geometry and replaces changed
    // entries privately, so a failed command cannot change a later solve.
    mutable std::shared_ptr<CookedSupports> supports;
    std::shared_ptr<const SectionCache> sections;
    Params par;
    vector<Cell> a;
    vector<Summary> rows;
    vector<Work> spent;
    vector<SurfaceTraction> tractions;
    void observe(int i,Vec point,Vec n,Vec slip,float load,float shear,float impact,float rub,uint32_t side){
        if(load<=0&&shear<=0)return;
        tractions.push_back({point,n,slip,std::max(0.f,load),shear,impact,rub,a[i].wet,a[i].uid,side});
    }
    vector<Crystal> facets;
    // Positive material witnesses, including contacts within an island.
    // Being carried by the same body is not evidence of an intact bond.
    // Only formation, growth or subdivision can add a witness.
    vector<uint64_t> joint_edges;
    // Sparse exceptions *inside* otherwise connected material. A split
    // can stop at a second ligament. Neighbour search must not re-weld it.
    vector<uint64_t> open_edges;
    vector<Seam> seams;
    NetworkState mechanics;
    // Lazy, per-evaluation lookup. The immutable state stores the
    // material witnesses only, independent of an array reordering.
    mutable std::unordered_map<uint32_t,vector<int>> sides;
    mutable size_t indexed=0;
    // A refinement changes resolution, not old dry lips or old bonds.
    // Actual proximity is still required after the split.
    void inherit_edges(uint32_t old_id,uint32_t child){
        for(auto* list:{&open_edges,&joint_edges}){
            size_t n=list->size();
            for(size_t i=0;i<n;++i){
                uint32_t l=(*list)[i]>>32,r=uint32_t((*list)[i]);
                if(l==old_id||r==old_id)list->push_back(pair_key(l==old_id?r:l,child));
            }
            // The two daughters share an internal cut of their own.
            if(list==&joint_edges)list->push_back(pair_key(old_id,child));
            if(n!=list->size())std::sort(list->begin(),list->end());
        }
    }
    bool cut(const Cell& x,const Cell& y)const{
        return !open_edges.empty()&&std::binary_search(open_edges.begin(),open_edges.end(),pair_key(x.uid,y.uid));
    }
    // Broad phase only. A neighbour may participate in a heat or
    // connectivity query, never in tension without a finite section.
    bool reaches(const Cell& x,const Cell& y,Vec delta,float d2)const{
        float hx=.5f*par.depth(x),hy=.5f*par.depth(y);
        float rx=par.reach(x),ry=par.reach(y);
        if(d2>sq(std::sqrt(sq(rx)+sq(hx))+std::sqrt(sq(ry)+sq(hy))+weld_epsilon))return false;
        auto projects=[&](const Cell& c,float r,float half){
            float axial=std::abs(delta.dot(c.normal));
            return half*axial+r*std::sqrt(std::max(0.f,d2-sq(axial)));
        };
        return d2<=projects(x,rx,hx)+projects(y,ry,hy)+weld_epsilon*std::sqrt(d2);
    }
    static uint64_t pair_key(uint32_t a,uint32_t b){
        return (uint64_t(std::min(a,b))<<32)|std::max(a,b);
    }
    bool open(const Cell& x,const Cell& y)const{
        return cut(x,y)||!std::binary_search(joint_edges.begin(),joint_edges.end(),pair_key(x.uid,y.uid));
    }
    // Transport over an already connected surface can pass between
    // nearby samples of the same substrate. This is not a new load path.
    bool same_surface(const Cell& x,const Cell& y)const{
        return x.body&&x.body==y.body&&!cut(x,y)&&(x.cohort==y.cohort||!open(x,y));
    }
    Grid grid;
    uint32_t islands=0,next_id=1;
    bool dirty=false;
    int64_t exchange=0;
    Domain(const Params& s,const uint8_t* src,size_t length);
    // Only the physical state crosses a transaction. Reuse allocation
    // without copying spatial lookups, per-step debits or output packets.
    void stage(const Params&,const Domain*);
    Bytes save(uint64_t ticket=0);
    void stock(Reader&);
    Bytes stock_surface(Reader&)const;
    Bytes stock_state()const;
    void layer(Reader&);
    void deposit(Reader&);
    Bytes surface_hit(Reader&)const;
    Bytes reference(Reader&)const;
    void refine_hot_zone(const struct ThermalSite&);
    bool divide_grain(int, Vec, float, int64_t);
    Vec erode(int,Cell&,Vec);
    Bytes boundaries(Reader&)const;
    void compact_facets();
    void receive(Reader&,Bytes* quote=nullptr);
    void withdraw(Reader&);
    void compact_rows();
    struct Vaporize {
        int64_t hot,latent;
        int room;
        // A group transports a local area of the heated surface. Its
        // identity is a live material selection, never a display id.
        struct Group { Vec p,v;int64_t mg;uint32_t mask; };
        vector<Group> groups;
        int64_t offer(const Cell& c,int64_t energy,float reach){
            check(hot>=0&&latent>0);
            auto amount=std::clamp<int64_t>((energy-hot*c.mg)/latent,0,c.mg);
            return amount&&emit(c,amount,reach)?amount:0;
        }
        bool emit(const Cell& c,int64_t amount,float reach){
            Group* selected=nullptr;
            float best=reach*reach;
            for(auto& pocket:groups){
                if(pocket.mask!=c.material_mask)continue;
                float d=(pocket.p-c.p).norm2();
                if(d<best){best=d;selected=&pocket;}
            }
            if(!selected){
                if(int(groups.size())>=room)return false;
                groups.push_back({c.p,c.v,amount,c.material_mask});
            }else{
                selected->mg+=amount;
                float f=float(amount)/selected->mg;
                selected->p+=(c.p-selected->p)*f;
                selected->v+=(c.v-selected->v)*f;
            }
            return true;
        }
    };
    void move(Reader&);
    void exchange_heat(Reader&,Vaporize* gas=nullptr);
    void distribute(int source,int destination,Cell moved,int64_t energy,Vec separation,Vec spin);
    Bytes rigid_sections(Reader&)const;
    Bytes contact_sites(Reader&)const;
    void restore_motion(Reader&);
    Bytes sample(bool structural)const;
    void append_marks(Bytes&,bool)const;
    void partition_seams(const Cell&,const Cell&,Vec,float);
    Bytes probe(Reader&)const;
};
}
#include "fracture_faces.hpp"
