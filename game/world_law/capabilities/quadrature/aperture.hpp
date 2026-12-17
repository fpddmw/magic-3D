#pragma once
#include "space.hpp"
namespace matter {
// A finite mouth allocates flux over physical area. The same section
// feeds a mobile jet or a solid growth front. Most importantly it says
// nothing about crystal normals, strength or the final length.
struct Aperture {
    int kind=0,weight=0;
    float width=0,depth=0;
    Aperture(int form,int w,float a,float b):kind(form),weight(w),width(a),depth(b){}
    explicit Aperture(Reader& r){
        kind=r.integer(2);
        if(!kind)return;
        weight=r.integer(2);width=r.real();depth=r.real();
        check(width>0&&depth>0&&width<=3&&depth<=3);
    }
    // The liquid section is quoted before charging. An opening must fit
    // its authorised scope even if this step emits only one central sample.
    bool fits(const Region& scope,Vec p,Basis axes)const{
        Vec a=scope.frame.local(axes.x)*(.5f*width),b=scope.frame.local(axes.y)*(.5f*depth);
        auto extent=[&](float u,float v){
            return kind==1?std::hypot(u,v):std::pow(std::pow(std::abs(u),4.f/3)+std::pow(std::abs(v),4.f/3),.75f);
        };
        Vec center=scope.local(p);
        if(scope.shape==Region::Box||scope.shape==Region::Plane){
            Vec box{extent(a.x,b.x),extent(a.y,b.y),extent(a.z,b.z)};
            return (center.abs()+box-scope.half).high()<=1.e-6f;
        }
        float r=kind==1?.5f*std::max(width,depth):.5f*std::sqrt(std::sqrt(sq(sq(width))+sq(sq(depth))));
        if(scope.shape==Region::Cylinder)
            return std::hypot(center.x,center.z)+r<=scope.half.x+1.e-6f
                &&std::abs(center.y)+extent(a.y,b.y)<=scope.half.y+1.e-6f;
        return scope.clearance(p)>=r-1.e-6f;
    }
    float area()const{return width*depth*(kind==1?pi*.25f:.92703734f);}
    float radial(float u,float v)const{
        return kind==1?std::sqrt(sq(u)+sq(v)):std::sqrt(std::sqrt(sq(sq(u))+sq(sq(v))));
    }
    float density(float r)const{
        return weight==1?.12f+sq(1-sq(r)):weight==2?.16f+sq(sq(r)):1.f;
    }
    // Invert the equal-area marginal of the ellipse or superellipse.
    // Interleaving its ordered strata with the time strata avoids coherent
    // horizontal seams, also when a section is just one sample deep.
    Vec uniform_section(float fraction,float transverse)const{
        struct Marginal {
            static float span(float u,int power){
                float w=sq(u);
                return power==1?std::sqrt(std::max(0.f,1-w)):
                    std::sqrt(std::sqrt(std::max(0.f,1-w*w)));
            }
            std::array<float,129> cdf{};
            explicit Marginal(int power){
                for(int i=1;i<=128;i++)
                    cdf[i]=cdf[i-1]+span((i-.5f)/128,power);
            }
            float at(float f)const{
                float v=std::min(.999999f,std::abs(2*f-1))*cdf.back();
                int i=int(std::upper_bound(cdf.begin(),cdf.end(),v)-cdf.begin())-1;
                return std::copysign((i+(v-cdf[i])/(cdf[i+1]-cdf[i]))/128,2*f-1);
            }
        };
        static const Marginal ellipse(1),band(2);
        float u=(kind==1?ellipse:band).at(fraction);
        float v=transverse*Marginal::span(u,kind);
        if(depth>width)std::swap(u,v);
        return {.5f*u*width,.5f*v*depth,0};
    }
    // Uniform samples in the unit square conditioned on the section and
    // weight. Symmetric partners keep the admitted first moment exact.
    Vec offset(unsigned seed)const{
        float u=0,v=0;
        for(int j=0;j<48;j++){
            seed=seed*1664525u+1013904223u;u=2*(seed>>8)*(1.f/16777216)-1;
            seed=seed*1664525u+1013904223u;v=2*(seed>>8)*(1.f/16777216)-1;
            float t=radial(u,v);
            seed=seed*1664525u+1013904223u;
            if(t<=1&&(seed>>8)*(1.f/16777216)*1.16f<density(t))
                return {.5f*width*u,.5f*depth*v,0};
        }
        return {};
    }
};
}
