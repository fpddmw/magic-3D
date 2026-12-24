#pragma once
#include "air.hpp"

namespace matter {
// Only substances with a subsequent use travel with air. Ventilation
// is an environmental condition, not a stock of atmospheric reagents.
struct Gas {
    float fuel=0,soot=0,steam=0,heat=0;
    Gas operator*(float s)const{return {fuel*s,soot*s,steam*s,heat*s};}
    Gas& operator+=(Gas b){
        fuel+=b.fuel;soot+=b.soot;steam+=b.steam;heat+=b.heat;return *this;
    }
    double total()const{return double(fuel)+soot+steam;}
};
struct GasTransport {
    vector<Gas> mix;
    float ventilation=1,capacity=0;
    double discharged=0,cooling=0,escaped_fuel=0;
    void transport(const Air& a,float dt,float outside,float initial,float diffusivity,const GasTransport* live){
        capacity=a.kg*1005;
        ventilation=live?live->ventilation:initial;
        if(!a.ports.empty())ventilation+=(outside-ventilation)*(1-std::exp(-dt*1.8f));
        vector<Gas> ambient;
        if(!live)ambient.resize(a.size);
        const auto& old=live?live->mix:ambient;
        check(old.size()==size_t(a.size));
        mix.assign(a.size,{});
        discharged=cooling=escaped_fuel=0;
        // Work directly from a donor and its six faces. Empty air needs
        // no fluxes. All outputs use the same frozen input and are limited
        // together, including faces opening to the exterior.
        const float step=dt/a.h,k=diffusivity*step/a.h;
        a.cells([&](int i){
            auto donor=old[i];
            if(!(donor.heat||donor.fuel||donor.soot||donor.steam))return;
            if(a.solid[i]){mix[i]=donor;return;}
            float w[6];
            int target[6],count=0;
            double demand=0;
            for(int d=0;d<3;d++)for(int sign:{-1,1}){
                int j=i+sign*a.stride[d],face=sign<0?j:i;
                if(!Air::get(a.open[face],d)||a.solid[j])continue;
                // Only the coordinate along this face can leave the grid.
                float x=Air::get(a.position[j]-a.corner,d);
                bool outside=x<0||x>=(d==0?a.nx:d==1?a.ny:a.nz)*a.h;
                float flow=sign*(Air::get(a.flow[face],d)+Air::get(a.front[face],d))*step;
                float shear=outside?0.f:(a.mid[j]-a.mid[i]).length();
                float fraction=k+.132f*shear*step+std::max(flow,0.f);
                if(fraction<=0)continue;
                target[count]=outside?0:j;
                demand+=fraction;w[count++]=fraction;
            }
            mix[i]+=donor*float(std::max(0.,1-demand));
            float scale=float(1/std::max(1.,demand));
            for(int face=0;face<count;face++){
                auto flow=donor*(w[face]*scale);
                if(target[face])mix[target[face]]+=flow;
                else {discharged+=flow.total();cooling+=flow.heat;escaped_fuel+=flow.fuel;}
            }
        });
    }
};
}
