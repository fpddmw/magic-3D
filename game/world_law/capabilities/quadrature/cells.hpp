#pragma once
#include "material_cells.h"
#include <algorithm>
#include <array>
#include <cmath>
#include <cstring>
#include <limits>
#include <stdexcept>
#include <type_traits>

namespace matter {
using std::vector;
constexpr float pi=3.14159265f;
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
    float delay=0;                // time already spent on launch or by an external integrator
    uint32_t contact_bits=0;
    uint32_t body=0, facet=0;   // 1-based index of an optional local boundary
    double contact_flux=0;       // integrated potential, never stored enthalpy
    float stress=0,damage=0;    // utilization this step and irreversible local damage
    uint32_t motion=0,face_id=0; // lease state, persistent complementary cut id
    Vec cleavage;                 // local normal in material coordinates
    float scar=0;                 // exposed fracture fraction, independent of damage
    uint32_t anchor=0;
    float bond_area=0;
    float cut_offset=0;           // local fracture plane, retained through erosion
    uint32_t cohort=0;            // bonded material before the last local repair
    bool solid()const{return area>0;}
};
struct Summary {
    int64_t serial=0, mg=0, ice=0, energy=0;
    Vec p,v,ip,iv;
};
struct Header {
    uint32_t version=0x49493409,count=0,parents=0,fields=0;
    int64_t mass=0,ice=0,heat=0,exchange=0;
    Vec low,high;
    uint32_t islands=0,dirty=0,next_id=1,joint_edges=0;
};
struct Work { double asked=0,given=0,work=0; Vec slip; uint32_t pad=0; };
static_assert(sizeof(Cell)==232);
static_assert(sizeof(Header)==88 && sizeof(Summary)==80 && sizeof(Work)==40);
struct Params {
    float dt,h,bed;
    Vec gravity;
    float rho,solid_rho;
    int64_t warm,latent;
    float sound,cohesion,shear,compression,drag,bounce,conduction,film_pull,film_drag;
    explicit Params(Reader& r){
        dt=r.real();h=r.real();bed=r.real();gravity=r.vec();
        rho=r.real();solid_rho=r.real();warm=r.real();latent=r.real();
        sound=r.real();cohesion=r.real();shear=r.real();compression=r.real();
        drag=r.real();bounce=r.real();conduction=r.real();
        film_pull=r.real();film_drag=r.real();
        check(film_pull>=0&&film_drag>=0);
        check(dt>0&&dt<=.101f&&h>=.0001f&&h<=1&&rho>0&&solid_rho>0&&latent>0&&warm>=0);
    }
    float volume(const Cell& c)const{return c.mg*1.e-6f/(c.solid()?solid_rho:rho);}
    float units(const Cell& c)const{return volume(c)/(h*h*h);}
    float depth(const Cell& c)const{return volume(c)/c.area;}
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
struct Domain {
    const Params& par;
    vector<Cell> a;
    vector<Summary> rows;
    vector<Work> spent;
    vector<Crystal> facets;
    // In an island with several previously separate bodies, only positive
    // cross-cohort bonds can carry tension. Contact or loss of mass never
    // creates a bond even when faces come nearer after a partial melt.
    vector<uint64_t> joint_edges;
    // Sparse exceptions *inside* otherwise connected material. A split
    // can stop at a second ligament. Neighbour search must not re-weld it.
    vector<uint64_t> open_edges;
    // A refinement changes resolution, not old dry lips or old bonds.
    // Actual proximity is still required after the split.
    void inherit_edges(uint32_t old_id,uint32_t child){
        for(auto* list:{&open_edges,&joint_edges}){
            size_t n=list->size();
            for(size_t i=0;i<n;++i){
                uint32_t l=(*list)[i]>>32,r=uint32_t((*list)[i]);
                if(l==old_id||r==old_id)list->push_back(pair_key(l==old_id?r:l,child));
            }
            if(n!=list->size())std::sort(list->begin(),list->end());
        }
    }
    bool cut(const Cell& x,const Cell& y)const{
        return !open_edges.empty()&&std::binary_search(open_edges.begin(),open_edges.end(),pair_key(x.uid,y.uid));
    }
    bool reaches(const Cell& x,const Cell& y,Vec delta,float d2)const{
        float reach=std::min(2.15f*par.h,1.47f*(par.reach(x)+par.reach(y)));
        if(d2>reach*reach)return false;
        float half=.5f*(par.depth(x)+par.depth(y));
        return std::min(std::abs(delta.dot(x.normal)),std::abs(delta.dot(y.normal)))<=half+.44f*par.h;
    }
    static uint64_t pair_key(uint32_t a,uint32_t b){
        return (uint64_t(std::min(a,b))<<32)|std::max(a,b);
    }
    bool open(const Cell& x,const Cell& y)const{
        return cut(x,y)||(x.cohort!=y.cohort&&
            !std::binary_search(joint_edges.begin(),joint_edges.end(),pair_key(x.uid,y.uid)));
    }
    Grid grid;
    uint32_t islands=0,next_id=1;
    bool dirty=false;
    int64_t exchange=0;
    Domain(const Params& s,const uint8_t* src,size_t length);
    Bytes save();
    void layer(Reader&);
    void deposit(Reader&);
    Bytes surface_hit(Reader&)const;
    Bytes reference(Reader&)const;
    void refine_hot_zone(const struct ThermalSite&);
    Vec erode(int,Cell&,Vec);
    Bytes boundaries(Reader&)const;
    void compact_facets();
    void receive(Reader&,Bytes* quote=nullptr);
    void withdraw(Reader&);
    void move(Reader&);
    void exchange_heat(Reader&);
    void distribute(int source,int destination,Cell moved,int64_t energy,Vec separation,Vec spin);
    void conduct(int i,int j,float extent,vector<int>& wet,vector<int>& receiver);
    void melt_contacts(const vector<int>& wet,const vector<int>& receiver);
    Bytes rigid_sections(Reader&)const;
    Bytes contact_sites(Reader&)const;
    void restore_motion(Reader&);
    Bytes sample(bool structural)const;
    void append_marks(Bytes&,bool)const;
    Bytes probe(Reader&)const;
};
}
