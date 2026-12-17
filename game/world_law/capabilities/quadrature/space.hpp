#pragma once
#include "cells.hpp"

namespace matter {
// Shared local query for a bounded operating region. A plane has an open
// rim. A path is a union of finite swept segments, with no projection of
// material onto the centreline. Directions are local until the caller
// transforms the resulting impulse back to the world frame.
struct Location {
    float distance;
    Vec normal,tangent;
    bool valid=true;
    Vec curvature{};      // dT/ds on the local streamline, in the carrier frame
    float beyond=0;       // signed distance down the outgoing cap of an open guide
};
// Trim both incident segments by the same amount. The circular fillet
// stays inside their convex hull, even when the requested radius won't
// fit. A repeated first point joins the two ends, including their tangent.
struct Bend {
    Vec start,end,center,axis,in,out;
    float radius=0;
};
struct Region {
    enum {Sphere,Box,Plane,Cylinder,Path};
    int shape=Sphere;
    Vec center,half;
    Basis frame;
    vector<Vec> path;
    vector<Bend> turns;
    bool loop=false;
    void round_path(float radius){
        const int n=int(path.size());
        loop=n>3&&(path.front()-path.back()).norm2()<1.e-12f;
        if(radius<=0||n<3)return;
        turns.resize(n);
        for(int i=0;i<n;i++){
            auto& b=turns[i];
            b.start=b.end=path[i];
            if(i==n-1||(!loop&&i==0))continue;
            Vec left=path[i]-path[i?i-1:n-2],right=path[i+1]-path[i];
            b.in=left.unit();b.out=right.unit();
            Vec normal=b.in.cross(b.out);
            float sine=normal.length();
            if(sine<1.e-4f)continue;
            b.axis=normal/sine;
            float cotangent=(1+b.in.dot(b.out))/sine;
            if(cotangent<=1.e-4f)continue;
            float trim=std::min(radius/cotangent,.5f*std::min(left.length(),right.length()));
            b.radius=trim*cotangent;
            b.start=path[i]-b.in*trim;
            b.end=path[i]+b.out*trim;
            b.center=b.start+b.axis.cross(b.in)*b.radius;
        }
        if(loop)turns.back()=turns.front();
    }
    void read_shape(Reader& r){
        int wire=r.integer(Path+1);
        shape=std::min(wire,int(Path));
        half=r.vec();
        check(half.x>0&&half.y>0&&half.z>0);
        if(shape==Path){
            path.resize(r.integer(8));
            check(path.size()>=2);
            for(auto& p:path)p=r.vec();
            round_path(wire==Path+1?r.real():0.f);
        }
    }
    void read_region(Reader& r){
        center=r.vec();frame=r.axes();
        read_shape(r);
    }
    Vec local(Vec p)const{return frame.local(p-center);}
    Location sample(Vec q)const{
        if(shape==Sphere){
            float l=q.length();
            return {l-half.x,l>.00001f?q/l:Vec{0,1,0},{}};
        }
        if(shape==Plane)return {q.y,{0,1,0},{1,0,0},(q.abs()-half).high()<=0};
        if(shape==Box){
            Vec v=q-hi(-half,lo(q,half));
            if(v.norm2()>1.e-10f)return {v.length(),v.unit(),{}};
            Vec s=q.abs()-half;float d=s.high();
            Vec n=d==s.x?Vec{q.x<0?-1.f:1.f,0,0}:d==s.y?Vec{0,q.y<0?-1.f:1.f,0}:Vec{0,0,q.z<0?-1.f:1.f};
            return {d,n,{}};
        }
        if(shape==Cylinder){
            Vec axis{0,1,0},radial{q.x,0,q.z};
            float l=radial.length(),side=l-half.x,cap=std::abs(q.y)-half.y;
            Vec n=l>1.e-8f?radial/l:Vec{1,0,0},up=q.y<0?-axis:axis;
            if(side>0&&cap>0){
                Vec v=n*side+up*cap;
                return {v.length(),v.unit(),axis};
            }
            return {std::max(side,cap),side>cap?n:up,axis};
        }
        float best=1.e18f,beyond=0; Vec delta,tangent,curve;
        for(size_t i=1;i<path.size();i++){
            Vec start=turns.empty()?path[i-1]:turns[i-1].end;
            Vec end=turns.empty()?path[i]:turns[i].start;
            Vec a=q-start,b=end-start;
            float span2=b.norm2(),along=a.dot(b);
            Vec d=a-b*sat(along/std::max(1.e-12f,span2));
            if(d.norm2()<best){
                best=d.norm2();delta=d;curve={};
                tangent=span2>1.e-12f?b:path[i]-path[i-1];
                // The perpendicular residual on a long segment has a
                // few ulps of axial error. Test the unclamped projection.
                beyond=!loop&&i+1==path.size()&&along>span2?d.dot(tangent.unit()):0;
            }
            if(turns.empty())continue;
            const Bend& arc=turns[i-1];
            if(!arc.radius)continue;
            Vec v=q-arc.center;
            if(v.dot(arc.in)<0||v.dot(arc.out)>0)continue;
            Vec radial=v-arc.axis*v.dot(arc.axis);
            float r=radial.length();
            if(r<1.e-6f)continue;
            Vec outward=radial/r;
            d=v-outward*arc.radius;
            if(d.norm2()>=best)continue;
            best=d.norm2();delta=d;tangent=arc.axis.cross(outward);
            curve=-outward/std::max(.25f*arc.radius,r);beyond=0;
        }
        tangent=tangent.unit();
        return {std::sqrt(best)-half.x,best>1.e-12f?delta.unit():orthogonal(tangent),tangent,true,curve,beyond};
    }
    bool contains(Vec p)const{
        Location hit=sample(local(p));
        return hit.valid&&(shape==Plane||hit.distance<=0);
    }
    // Clearance is positive inside. Used to bound an increment, never to
    // move or truncate previously accepted material when a region moves.
    float clearance(Vec p)const{
        Vec q=local(p);
        return shape==Plane?-(q.abs()-half).high():-sample(q).distance;
    }
    float span()const{
        float extent=half.length();
        for(auto p:path)extent=std::max(extent,p.length()+half.x);
        return extent;
    }
};
struct Preference: Region {
    Vec axis;
    float strength;
    int direction;
    Vec aligned(Vec p)const{
        if(!direction)return axis;
        Location s=sample(local(p));
        if(direction==4)return frame.world(s.normal);
        if(direction==3&&s.tangent.norm2()>.5f)return frame.world(s.tangent);
        Vec radial=p-center;radial-=axis*radial.dot(axis);
        if(direction==3)return axis.cross(radial).unit();
        return radial.unit()*(direction==1?-1.f:1.f);
    }
    explicit Preference(Reader& r){
        read_region(r);
        axis=frame.world(r.vec()).unit();
        strength=r.real();direction=r.integer(4);
        check(strength>=0&&strength<=1&&axis.norm2()>.99f);
    }
};
using Preferences=vector<Preference>;
static Preferences read_preferences(Reader& r){
    Preferences fields;
    int n=r.integer(drive_limit);
    while(n--)fields.emplace_back(r);
    return fields;
}
// A pair of opposing preferences loses its net direction. The same
// available mass and energy remain, even when several fields overlap.
static Vec preference_at(const Preferences& fields,Vec p){
    Vec sum;
    for(auto& b:fields)if(b.contains(p))sum+=b.aligned(p)*b.strength;
    return sum.limit(1.f);
}
}
