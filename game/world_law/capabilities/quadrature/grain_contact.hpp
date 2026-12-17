#pragma once
#include "cells.hpp"

namespace matter {
// Contact is a finite intersection in world metres. Merely intersecting
// the bounding spheres or sharing a vertex gives no frozen cross-section.
using Loop=vector<Vec>;
constexpr float weld_epsilon=.000021f;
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
// For a thin frozen film keep the native finite thickness and footprint.
// Project the tangent disc on the receiving face. The inscribed polygon
// supplies a conservative *estimate*, not a load or strength rating.
static bool film_section(const Cell& x,const Crystal& f,const Cell& y,const Params& par,Patch& out){
    float radius=1.56f*par.reach(y),half=.5f*par.depth(y);
    float skin=.06f*par.h;
    if((y.p-x.p).norm2()>sq(f.shell.radius+radius+half+skin))return false;
    int face=0;
    float gap=f.distance(x,y.p,face);
    Wall w=boundary_at(f,x,face);
    float axial=std::min(1.f,std::abs(w.n.dot(y.normal)));
    if(gap>half*axial+radius*std::sqrt(1-axial*axial)+skin)return false;
    // A thin sheet also has a rim. The closest plane to the centre of
    // its disc need not be the face that meets the disc at its edge.
    Vec u=orthogonal(y.normal),v=y.normal.cross(u);
    constexpr int sides=16;
    static const auto circle=[](){
        std::array<std::array<float,2>,sides> directions;
        for(int j=0;j<sides;j++){
            float angle=j*(2*pi/sides);
            directions[j]={std::cos(angle),std::sin(angle)};
        }
        return directions;
    }();
    const float apothem=std::cos(pi/sides)*(radius+skin);
    for(int t=0;t<f.shell.count;t++){
        int test=(face+t)%f.shell.count;
        if(t){
            w=boundary_at(f,x,test);
            axial=std::min(1.f,std::abs(w.n.dot(y.normal)));
            if(std::abs(w.side(y.p))>half*axial+radius*std::sqrt(1-axial*axial)+skin)continue;
        }
        out.rim=outline(f,x,test);
        for(float sign:{-1.f,1.f}){
            Vec n=y.normal*sign;
            clip(out.rim,{n,n.dot(y.p)+half+skin});
        }
        for(int j=0;j<sides&&out.rim.size()>=3;j++){
            Vec n=u*circle[j][0]+v*circle[j][1];
            clip(out.rim,{n,n.dot(y.p)+apothem});
        }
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
