#pragma once
#include "cells.hpp"

namespace matter {
// Contact is a finite intersection in world metres. Merely intersecting
// the bounding spheres or sharing a vertex gives no frozen cross-section.
using Loop=vector<Vec>;
struct Patch {
    int face=-1,back=-1;
    Vec point,normal;
    float area=0;
    Loop rim;
    bool measure(){
        if(rim.size()<3)return false;
        Vec center;
        float total=0;
        for(size_t i=2;i<rim.size();++i){
            float value=(rim[i-1]-rim.front()).cross(rim[i]-rim.front()).length();
            total+=value;
            center+=(rim.front()+rim[i-1]+rim[i])*value;
        }
        if(total<2.e-10f)return false;
        area=.5f*total;
        point=center/(3*total);
        return true;
    }
};
static Loop outline(const Crystal& f,const Cell& c,int face){
    const auto& s=f.shell;
    Loop result;
    result.reserve(s.ends[face]-s.start(face));
    for(int k=s.start(face);k<s.ends[face];++k)result.push_back(f.vertex(c,k));
    return result;
}
// Also returns the outside portion for subtraction of buried faces.
static void clip(Loop& loop,Wall wall,Loop* removed=nullptr){
    if(loop.size()<3)return;
    // Nearly all contact polygon tests keep a whole face or reject it.
    if(!removed){
        bool outside=wall.side(loop.front())>0;
        size_t k=1;
        while(k<loop.size()&&(wall.side(loop[k])>0)==outside)++k;
        if(k==loop.size()){
            if(outside)loop.clear();
            return;
        }
    }
    // Use stack storage for ordinary convex faces and preserve the exact
    // clipping order. A larger polygon falls back to unbounded storage.
    std::array<Vec,32> local;
    Loop large;
    Vec* kept=local.data();
    if(loop.size()*2>local.size()){
        large.resize(loop.size()*2);
        kept=large.data();
    }
    size_t count=0;
    Vec last=loop.back();
    float l=wall.side(last);
    for(Vec p:loop){
        float t=wall.side(p);
        if((l>0)!=(t>0)){
            Vec cross=last+(p-last)*(l/(l-t));
            kept[count++]=cross;
            if(removed)removed->push_back(cross);
        }
        if(t<=0)kept[count++]=p;
        else if(removed)removed->push_back(p);
        last=p;l=t;
    }
    loop.assign(kept,kept+count);
}
static Wall boundary_at(const Crystal& f,const Cell& c,int face){
    Wall plane=f.shell.planes[face];
    Vec n=f.axes.world(plane.n);
    return {n,plane.d+n.dot(f.origin(c))};
}
static bool shared_face(const Cell& x,const Crystal& a,const Cell& y,const Crystal& b,Patch& result){
    if((x.p-y.p).norm2()>sq(a.shell.radius+b.shell.radius+weld_epsilon))return false;
    for(int j=0;j<a.shell.count;j++){
        Wall w=boundary_at(a,x,j);
        float distance=w.side(y.p);
        if(distance< -weld_epsilon||distance>b.shell.radius+weld_epsilon)continue;
        Vec local=b.axes.local(-w.n);
        for(int k=0;k<b.shell.count;k++){
            auto back=b.shell.planes[k];
            if((back.n-local).norm2()>1.6e-7f||std::abs(distance+back.side(b.shell.center))>weld_epsilon)continue;
            result.rim=outline(a,x,j);
            for(int t=0;t<b.shell.count&&result.rim.size()>=3;t++)if(t!=k)
                clip(result.rim,boundary_at(b,y,t));
            if(!result.measure())continue;
            result.face=j;result.back=k;result.normal=w.n;
            return true;
        }
    }
    return false;
}
static bool new_section(const Patch& patch,const Crystal& f,const Cell& c){
    if(!f.prior.count)return false;
    for(Vec p:patch.rim){
        Vec local=f.local(c,p);
        for(int j=0;j<f.prior.count;++j)if(f.prior.plane[j].side(local)>1.e-6f)return true;
    }
    return false;
}
// Finite lamina. Its circular boundary is approximated from the inside,
// in the material frame. The pressure/optical filter width has no role.
constexpr int rim_sides=16;
static const auto rim_circle=[](){
    std::array<std::array<float,2>,rim_sides> directions;
    for(int i=0;i<rim_sides;i++){
        float a=i*(2*pi/rim_sides);
        directions[i]={std::cos(a),std::sin(a)};
    }
    return directions;
}();
static void trim_film(const Domain& d,const Cell& c,Loop& loop){
    const auto axes=carrier_axes(d,c);
    float half=.5f*d.par.depth(c);
    for(float sign:{-1.f,1.f}){
        Vec n=axes.y*sign;
        clip(loop,{n,n.dot(c.p)+half+weld_epsilon*.5f});
    }
    each_lip(d,c,[&](const Lip& lip){
        clip(loop,{lip.n,lip.h+lip.n.dot(c.p)});
    });
    float apothem=std::cos(pi/rim_sides)*d.par.reach(c);
    for(auto pair:rim_circle){
        if(loop.size()<3)break;
        Vec n=axes.x*pair[0]+axes.z*pair[1];
        clip(loop,{n,n.dot(c.p)+apothem});
    }
}
static bool film_section(const Cell& x,const Crystal& f,const Cell& y,const Domain& d,Patch& out){
    float radius=d.par.reach(y),half=.5f*d.par.depth(y);
    if((y.p-x.p).norm2()>sq(f.shell.radius+radius+half+weld_epsilon))return false;
    int face=0;
    f.distance(x,y.p,face);
    // The closest plane to the centre need not meet the rim.
    for(int t=0;t<f.shell.count;t++){
        int test=(face+t)%f.shell.count;
        Wall w=boundary_at(f,x,test);
        float axial=std::min(1.f,std::abs(w.n.dot(y.normal)));
        if(std::abs(w.side(y.p))>half*axial+radius*std::sqrt(1-axial*axial)+weld_epsilon)continue;
        out.rim=outline(f,x,test);
        trim_film(d,y,out.rim);
        if(!out.measure())continue;
        out.face=test;out.normal=w.n;
        return true;
    }
    return false;
}
}

namespace matter {
// An exposed face may surround a smaller bonded patch. Partition only
// the uncovered portion into convex polygons. Keep the constituent
// boundaries intact for the next heat or motion operation.
static void subtract_face(vector<Loop>& visible,const Loop& patch,Vec n){
    vector<Loop> result;
    for(auto& source:visible){
        if(source.size()<3)continue;
        Loop inside=source;
        size_t mark=result.size();
        Vec prev=patch.back();
        for(Vec end:patch){
            Vec side=(end-prev).cross(n);
            prev=end;
            if(side.norm2()<1.e-14f)continue;
            side=side.unit();
            Loop outside;
            clip(inside,{side,side.dot(end)},&outside);
            if(outside.size()>=3)result.push_back(std::move(outside));
            if(inside.size()<3)break;
        }
        if(inside.size()<3){
            result.resize(mark);
            result.push_back(std::move(source));
        }
    }
    visible.swap(result);
}
struct Section {
    uint32_t a,b;            // indices in the same immutable sample packet
    float area;
    uint32_t film;
    Vec center,normal;
};
static_assert(sizeof(Section)==40);
}
