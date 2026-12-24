#pragma once
#include "cells.hpp"

namespace matter {
// Closest boundary of the occupied solid, measured from the liquid
// centre. The signed distance excludes the liquid's own support. All
// three users (collision, film drag, phase exchange) see the same rim.
struct WetContact {
    float gap;
    Vec normal; // points into the liquid
};
inline WetContact wet_contact(const Domain& d,const Cell& s,Vec p,float range){
    if(!s.facet){
        Vec rel=p-s.p;
        float t=rel.dot(s.normal);
        float gap=std::abs(t)-.5f*d.par.depth(s);
        Vec axial=s.normal*(t<0?-1.f:1.f);
        auto trim=[&](float distance,Vec n){
            each_lip(d,s,[&](const Lip& lip){
                float side=lip.side(rel);
                if(side>distance){distance=side;n=lip.n;}
            });
            return WetContact{distance,n};
        };
        if(gap>range)return {gap,axial};
        Vec lateral=rel-s.normal*t;
        float radius=lateral.length();
        float side=radius-d.par.reach(s);
        if(radius<1.e-8f||side<=std::min(0.f,gap))return trim(gap,axial);
        Vec rim=lateral/radius;
        if(gap<=0)return trim(side,rim);
        float dist=std::sqrt(sq(side)+sq(gap));
        return trim(dist,(axial*gap+rim*side)/dist);
    }
    const auto& f=d.facets[s.facet-1];
    const auto& shape=f.shell;
    Vec q=f.local(s,p);
    int k=0;
    float dist=shape.gap(q,k);
    Vec n=shape.planes[k].n;
    if(dist<=0||dist>range)return {dist,f.axes.world(n)};
    // A plane of a long sharp crystal continues well beyond its tip.
    // If the orthogonal projection misses that face, the closest point
    // is on a rim. Do not wet or freeze against a plane in empty space.
    int unused=0;
    if(shape.gap(q-n*dist,unused)<=1.e-6f)return {dist,f.axes.world(n)};
    Vec nearest;
    float best=std::numeric_limits<float>::max();
    for(int i=0;i<shape.count;i++){
        if(shape.planes[i].side(q)<0)continue;
        Vec a=shape.points[shape.ends[i]-1];
        for(int j=shape.start(i);j<int(shape.ends[i]);j++){
            Vec b=shape.points[j],edge=b-a;
            Vec v=q-a;
            v-=edge*sat(v.dot(edge)/std::max(1.e-18f,edge.norm2()));
            if(v.norm2()<best){nearest=v;best=v.norm2();}
            a=b;
        }
    }
    return {std::sqrt(best),f.axes.world(nearest.unit())};
}
// Contact at reservation time may have vanished by the time liquid or
// solid mass is transferred. A shared origin is never a spatial test.
inline bool wet_pair(const Domain& d,const Cell& a,const Cell& b){
    if(!a.mg||!b.mg||a.solid()==b.solid())return false;
    const Cell& s=a.solid()?a:b;
    const Cell& l=a.solid()?b:a;
    float range=d.par.reach(l)+weld_epsilon;
    return wet_contact(d,s,l.p,range).gap<=range;
}
}
