#pragma once
#include "reference.hpp"

namespace matter {
// The lot, a captured portion and a solid point have different
// lifetimes. Never identify any of them by the current island index.
struct MaterialSpan {
    uint32_t bit=0,chart=0;
    Vec local;
    int phase=0;
    struct View {
        int64_t retained=0,eligible=0,solid=0;
        uint32_t chart=0,body=0;
        Vec centre,velocity,point,local;
    };
    static_assert(sizeof(View)==80);
    void read(Reader& r){
        double mask=r.real();
        check(mask>=0&&mask<=UINT32_MAX&&mask==std::floor(mask));
        bit=uint32_t(mask);
        check(!bit||!(bit&(bit-1)));
        chart=r.integer(2147483647);
        local=r.vec();
        check(!chart||phase==2);
    }
    bool owns(const Cell& c)const{return !bit||(c.material_mask&bit);}
    bool eligible(const Cell& c,uint32_t body)const{
        return owns(c)&&(!phase||c.solid()==(phase==2))&&(!chart||(body&&c.body==body));
    }
    // Erosion moves either face of a film. Use its advected coordinates,
    // not an assumed stationary side or today's centre of mass.
    static Vec at_point(const Domain& d,const Cell& c,Vec u){
        return c.p+carrier_axes(d,c).world(u-c.rest);
    }
    // An acquisition can use a bounded closest point. Every subsequent
    // lookup must contain the same point on the original material chart.
    // Heat can refine either side of a plane without erasing its origin.
    View measure(const Domain& d,Vec probe={},float reach=0)const{
        View out;
        if(chart||reach>0){
            const Cell* found=nullptr;
            float best=chart?weld_epsilon:reach;
            for(const Cell& c:d.a){
                if(!c.solid()||!c.body||!owns(c)||(chart&&c.chart_id()!=chart))continue;
                Vec at=chart?at_point(d,c,local):probe;
                Vec near;
                if(!occupied_point(d,c,at,true,near))continue;
                bool outside=false;
                each_lip(d,c,[&](const Lip& lip){if(lip.side(near-c.p)>weld_epsilon)outside=true;});
                if(outside)continue;
                float dist=(near-at).length();
                if(dist>best||(found&&dist==best&&c.uid>found->uid))continue;
                found=&c;best=dist;out.point=near;
            }
            if(found){
                out.chart=found->chart_id();
                out.body=found->body;
                out.local=chart?local:found->rest+carrier_axes(d,*found).local(out.point-found->p);
            }else if(reach>0)return out;
        }
        for(const Cell& c:d.a){
            if(!owns(c))continue;
            // Before marking, a new point captures only its own component.
            if(reach>0&&(!c.solid()||c.body!=out.body))continue;
            out.retained+=c.mg;
            if(!eligible(c,out.body))continue;
            out.eligible+=c.mg;
            if(c.solid())out.solid+=c.mg;
            float f=double(c.mg)/out.eligible;
            out.centre+=(c.p-out.centre)*f;
            out.velocity+=(c.v-out.velocity)*f;
        }
        return out;
    }
};

// An observation made before the shared physical step must see the
// latest delegated pose without advancing or publishing it a second time.
static Bytes observe_span(const Domain& live,Reader& r){
    MaterialSpan span;
    span.phase=r.integer(2);span.read(r);
    Vec at=r.vec();float seek=r.real();
    check(seek>=0&&(!seek||(span.phase==2&&!span.chart)));
    MaterialSpan::View view;
    if(r.left){
        Domain scratch(live.par,nullptr,0);
        scratch.stage(live.par,&live);
        scratch.restore_motion(r);
        view=span.measure(scratch,at,seek);
    }else view=span.measure(live,at,seek);
    check(!r.left);
    Bytes out(sizeof view);
    std::memcpy(out.data(),&view,sizeof view);
    return out;
}
}
