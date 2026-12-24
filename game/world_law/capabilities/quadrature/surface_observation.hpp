#pragma once
#include "cells.hpp"
#include <unordered_map>
namespace matter {
static Vec local_spin(const Domain& d,const Cell& c);
// Optional suffix of a read-only sample. The caller may return the compact
// previous survey on a later observation. Neither the survey nor the
// differences are part of Domain::save(), contact or motion authority.
struct PriorSurface {
    uint32_t uid,cleft;
    int64_t mg;
    float reach;
    float open_area;
};
struct SurfaceMeasure {
    Vec at; float advance;
    Vec direction; float specific_enthalpy;
};
struct SurfaceChange {
    Vec at; float added;
    // Nonzero pair: signed incremental square metres per witness.
    // Positive faces are exposed, negative ones are still internal.
    Vec direction; float advance;
    Vec v; uint32_t pair;
};
static_assert(sizeof(PriorSurface)==24&&sizeof(SurfaceMeasure)==32&&sizeof(SurfaceChange)==48);

// Empty intervals between occupied bounds. They are observations only:
// no change to connected components, sampling, ownership or collisions.
// A cut is legal only if the *full* envelope of every grain lies to one
// side. A finite sheet or an oblique blade can straddle many columns.
struct SupportSpan {
    Vec low,high;
    int64_t mass;
};
static float component(Vec v,int dim){return dim==0?v.x:(dim==1?v.y:v.z);}
static vector<Vec> support_ranges(const Domain& d){
    vector<Vec> out;
    if(d.a.size()<2)return out;
    vector<SupportSpan> spans;
    spans.reserve(d.a.size());
    for(auto& cell:d.a){
        SupportSpan s{cell.p,cell.p,cell.mg};
        if(cell.facet){
            auto& grain=d.facets[cell.facet-1];
            for(int k=0;k<grain.shell.size;k++){
                Vec p=grain.vertex(cell,k);
                s.low=lo(s.low,p);s.high=hi(s.high,p);
            }
        }
        spans.push_back(s);
    }
    struct Range {
        int start,end;
        SupportSpan box;
        float gap;
        int axis;
        float cut;
    };
    auto make=[&](int start,int end){
        Range r{start,end,spans[start],8.2f*d.par.h,-1,0};
        for(int i=start+1;i<end;i++){
            r.box.low=lo(r.box.low,spans[i].low);
            r.box.high=hi(r.box.high,spans[i].high);
            r.box.mass+=spans[i].mass;
        }
        // Mark all occupied axial intervals; linear even when many
        // thousands of points are emitted in the same moving sheet.
        constexpr int steps=128;
        for(int axis=0;axis<3;axis++){
            float left=component(r.box.low,axis);
            float length=component(r.box.high,axis)-left;
            if(length<24*d.par.h||length<r.gap)continue;
            float unit=length/steps;
            int edge[steps+1]={};
            for(int i=start;i<end;i++){
                auto index=[&](Vec v){return std::clamp(int((component(v,axis)-left)/unit),0,steps-1);};
                ++edge[index(spans[i].low)];--edge[index(spans[i].high)+1];
            }
            int last=0,depth=0;
            for(int j=0;j<steps;j++){
                depth+=edge[j];
                if(!depth)continue;
                float gap=(j-last-1)*unit;
                if(gap>r.gap){
                    r.cut=left+.5f*(j+last+1)*unit;r.axis=axis;r.gap=gap;
                }
                last=j;
            }
        }
        return r;
    };
    Range group[3]={make(0,int(spans.size()))};
    int count=1;
    while(count<3){
        auto& r=*std::max_element(group,group+count,[](auto& a,auto& b){return a.gap<b.gap;});
        if(r.axis<0)break;
        int mid=int(std::partition(spans.begin()+r.start,spans.begin()+r.end,
            [&](auto& s){return component(s.high,r.axis)<r.cut;})-spans.begin());
        if(mid<=r.start||mid>=r.end)break;
        group[count++]=make(mid,r.end);r=make(r.start,mid);
    }
    if(count>1){
        std::sort(group,group+count,[](auto& a,auto& b){return a.box.mass>b.box.mass;});
        for(int i=0;i<count;i++){out.push_back(group[i].box.low);out.push_back(group[i].box.high);}
    }
    return out;
}

static void observe_surface(const Domain& d,Reader& input,Bytes& out){
    bool consecutive=input.integer(1);
    constexpr size_t stride=sizeof(PriorSurface);
    check(input.left%stride==0&&input.left/stride<=point_limit);
    std::unordered_map<uint32_t,PriorSurface> previous;
    previous.reserve(input.left/stride);
    uint32_t last_cut=0;
    int64_t net=0;
    while(input.left){
        PriorSurface old;
        std::memcpy(&old,input.p,stride);
        check(old.uid&&old.mg>0&&old.mg<=2000000000&&std::isfinite(old.reach));
        previous.emplace(old.uid,old);
        last_cut=std::max(last_cut,old.cleft);
        net-=old.mg;
        input.p+=stride;input.left-=stride;
    }
    size_t count=0;
    for(auto& c:d.a)if(c.solid()){net+=c.mg;++count;}
    size_t pos=out.size(),memo=pos+sizeof(SurfaceMeasure)*d.a.size();
    out.resize(memo+count*stride);
    vector<SurfaceChange> changes;
    ExposureMap exposure(d);
    const float dt=d.par.dt;
    int64_t increased=0;
    for(const auto& c:d.a){
        SurfaceMeasure row{c.p,0,c.normal,float(double(c.energy)/c.mg)};
        if(c.solid()){
            const Crystal* g=c.facet?&d.facets[c.facet-1]:nullptr;
            float height;
            if(g){
                row.direction=g->axes.world(g->advance()).unit();
                row.at=g->front(c);
                height=(row.at-g->origin(c)).dot(row.direction);
            }else{
                height=d.par.depth(c);
                row.at+=c.normal*(height*.5f);
            }
            const auto it=previous.find(c.uid);
            const auto* old=it==previous.end()?nullptr:&it->second;
            Lip outer{},inner{};
            float area=0,fresh=0;
            if(c.scar>0)each_lip(d,c,[&](const Lip& lip){
                if(exposure.external(c,lip)){
                    area+=lip.area;
                    if(lip.area>outer.area)outer=lip;
                }else if(lip.event>last_cut){
                    fresh+=lip.area;
                    if(lip.area>inner.area)inner=lip;
                }
            });
            PriorSurface sample{c.uid,d.mechanics.sequence,c.mg,height,area};
            std::memcpy(out.data()+memo,&sample,stride);memo+=stride;
            // A rigid turn does not advance a face. Neither splitting a
            // sample nor cutting a body into two constitutes accretion.
            float opened=std::max(0.f,area-(old?old->open_area:0.f));
            if(!old&&c.face_id<=last_cut)opened=0; // refined witness
            if(consecutive&&(opened>0||fresh>0)){
                const auto& lip=opened>0?outer:inner;
                Vec velocity=c.v+local_spin(d,c).cross(lip.at-c.p);
                changes.push_back({lip.at,0,lip.n,.5f*(opened>0?opened:-fresh),velocity,lip.event});
            }else if(consecutive&&net>0&&(old||!c.face_id)){
                int64_t added=c.mg-(old?old->mg:0);
                if(added>0){
                    increased+=added;
                    float projected=float(added*1.e-6)/(d.par.solid_rho*c.area*dt);
                    row.advance=std::max(projected,(height-(old?old->reach:0.f))/dt);
                    changes.push_back({row.at,float(added),row.direction,row.advance,c.v,0});
                }
            }
        }
        std::memcpy(out.data()+pos,&row,sizeof row);pos+=sizeof row;
    }
    // Concurrent refinement and melting can redistribute part of the
    // measured positive difference. Keep its sum bounded by the net gain.
    size_t header=out.size();
    vector<Vec> boxes=support_ranges(d);
    out.resize(header+12+changes.size()*sizeof(SurfaceChange)+boxes.size()*sizeof(Vec));
    uint32_t info[3]={uint32_t(count),uint32_t(changes.size()),uint32_t(boxes.size())};
    std::memcpy(out.data()+out.size()-12,info,12);
    uint8_t* ptr=out.data()+header;
    float scale=increased?std::min(1.,double(net)/increased):0.f;
    // Keep newly cut sites in a contiguous run, even in a heavy freeze.
    std::stable_partition(changes.begin(),changes.end(),[](auto& v){return v.pair!=0;});
    for(auto& change:changes){
        change.added*=scale;
        std::memcpy(ptr,&change,sizeof change);ptr+=sizeof change;
    }
    if(!boxes.empty())std::memcpy(ptr,boxes.data(),boxes.size()*sizeof(Vec));
}
}
