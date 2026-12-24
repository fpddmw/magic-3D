#pragma once
#include "grain_contact.hpp"
namespace matter {
// Follow an address on matter, never an index in the packed GPU frame.
// Intersect the oriented finite patch or the exact hull. Intervals let a
// front advance through new matter without skipping an open gap.
struct Interval {
    float low,high;
    Vec outward;
    int owner;
};
static bool occupied_ray(const Domain& d,int i,Vec start,Vec dir,Interval& hit){
    const auto& c=d.a[i];
    Vec local=start-c.p;
    float low=-1.e7f,high=1.e7f;
    Vec normal;
    if(c.facet){
        const auto& f=d.facets[c.facet-1];
        if(local.cross(dir).norm2()>sq(f.shell.radius))return false;
        Vec p=f.local(c,start),v=f.axes.local(dir);
        for(int j=0;j<f.shell.count;j++){
            auto& plane=f.shell.planes[j];
            float a=plane.n.dot(v),b=-plane.side(p);
            if(a>1.e-6f){
                if(b/a<high){high=b/a;normal=f.axes.world(plane.n);}
            }else if(a< -1.e-6f)low=std::max(low,b/a);
            else if(b< -1.e-6f)return false;
            if(low>high)return false;
        }
    }else{
        float half=d.par.depth(c)*.5f,rad=d.par.reach(c);
        // Most samples are far from this ray. A conservative bounding
        // sphere rejects their discs before any axial or rim solve.
        if(local.cross(dir).norm2()>(sq(half)+sq(rad))*1.0001f+1.e-9f)return false;
        float z=c.normal.dot(local),v=c.normal.dot(dir);
        if(std::abs(v)>1.e-6f){
            low=(-half-z)/v;high=(half-z)/v;
            if(v<0)std::swap(low,high);
            normal=v<0?-c.normal:c.normal;
        }else if(std::abs(z)>half)return false;
        Vec u=local-c.normal*z,w=dir-c.normal*v;
        float a=w.norm2(),b=u.dot(w),cc=u.norm2()-sq(rad);
        if(a>1.e-9f){
            float disc=b*b-a*cc;
            if(disc<=0)return false;
            low=std::max(low,(-b-std::sqrt(disc))/a);
            float end=(-b+std::sqrt(disc))/a;
            if(end<high){high=end;normal=(u+w*end).unit();}
        }else if(cc>0)return false;
        each_lip(d,c,[&](const Lip& lip){
            float along=lip.n.dot(dir),distance=-lip.side(local);
            if(along>1.e-6f){
                if(distance/along<high){high=distance/along;normal=lip.n;}
            }else if(along< -1.e-6f)low=std::max(low,distance/along);
            else if(distance<0)low=high+1.f;
        });
        if(low>high)return false;
    }
    hit={low,high,normal,i};
    return true;
}
struct Landing {
    Vec p,normal;
    bool supported=false;
    int parent=-1;
};
// The exterior seen from a finite segment. Picking and initial attachment
// must agree about thin films, cut edges and partially eroded grains.
static Landing land(const Domain& d,Vec p,Vec dir,float reach){
    Landing best;
    float distance=-reach;
    for(int i=0;i<int(d.a.size());++i){
        Interval hit;
        if(!d.a[i].solid()||!occupied_ray(d,i,p,dir,hit))continue;
        if(hit.high<distance||hit.high>weld_epsilon)continue;
        best={p+dir*hit.high,hit.outward,true,i};
        distance=hit.high;
    }
    return best;
}
static bool interval_order(const Interval& a,const Interval& b){
    return a.low==b.low?a.owner<b.owner:a.low<b.low;
}
// An initial surface pick may face either side of the sheet. Ignore the
// internal caps between adjacent layers. Once attached, only the original
// carrier and its connected exterior may move this reference.
static int nearest_exterior(const Domain& d,Vec p,Vec dir,float& reach){
    vector<Interval> pieces;
    for(int i=0;i<int(d.a.size());i++){
        Interval t;
        if(d.a[i].solid()&&occupied_ray(d,i,p,dir,t)&&t.high>=-reach&&t.low<=reach)
            pieces.push_back(t);
    }
    std::sort(pieces.begin(),pieces.end(),interval_order);
    int pick=-1;
    for(size_t i=0;i<pieces.size();){
        Interval end=pieces[i++];
        while(i<pieces.size()&&pieces[i].low<=end.high+weld_epsilon){
            if(pieces[i].high>end.high)end=pieces[i];
            ++i;
        }
        if(std::abs(end.high)<reach){
            reach=std::abs(end.high);
            pick=end.owner;
        }
    }
    return pick;
}
static Interval connected_top(const Domain& d,Interval end,vector<Interval>& pieces){
    uint32_t body=d.a[end.owner].body;
    if(!body)return end;
    std::sort(pieces.begin(),pieces.end(),interval_order);
    for(const auto& t:pieces){
        if(t.low>end.high+weld_epsilon)break;
        if(t.high>end.high&&d.same_surface(d.a[t.owner],d.a[end.owner]))end=t;
    }
    return end;
}
// Read-only finite segment query. Same intersection as a deposition site,
// with no nearest-point fallback, bed snapping or inlet exclusion.
Bytes Domain::surface_hit(Reader& r)const{
    Vec p=r.vec(),segment=r.vec();
    check(!r.left&&segment.norm2()>.00000001f);
    Landing hit=land(*this,p,-segment.unit(),segment.length());
    if(!hit.supported)return {};
    Vec pair[2]={hit.p,hit.normal};
    Bytes bytes(sizeof pair);
    std::memcpy(bytes.data(),pair,sizeof pair);
    return bytes;
}
// Batch the exact same finite-wall tests for moving carriers. A new
// deposit may already have overtaken the origin. In that case leave
// through the connected exterior, including any covering neighbour.
static Bytes sweep_segments(const Domain& d,Reader& r){
    const int count=r.integer(4096);
    check(r.left==48*size_t(count));
    struct Bound { Vec at;float radius;int owner; };
    vector<Bound> solids;
    for(int i=0;i<int(d.a.size());i++){
        const Cell& c=d.a[i];
        if(!c.solid())continue;
        float radius=c.facet?d.facets[c.facet-1].shell.radius:
            std::sqrt(sq(.5f*d.par.depth(c))+sq(d.par.reach(c)));
        solids.push_back({c.p,radius,i});
    }
    Bytes ret(count*3*sizeof(Vec),0);
    vector<Interval> reached;
    for(int k=0;k<count;k++){
        Vec p=r.vec(),delta=r.vec()-p;
        float span=delta.length();
        if(span<1.e-7f)continue;
        Vec dir=-delta/span;
        reached.clear();
        for(auto& bound:solids){
            if((p-bound.at).norm2()>sq(bound.radius+span+weld_epsilon))continue;
            Interval hit;
            if(!occupied_ray(d,bound.owner,p,dir,hit)||hit.high< -span||hit.low>weld_epsilon)continue;
            reached.push_back(hit);
        }
        if(reached.empty())continue;
        Interval outer=reached[0];
        for(auto& hit:reached)if(hit.high>outer.high)outer=hit;
        if(outer.high>weld_epsilon){
            // This uncommon case is a sweep out of a newly enclosed
            // starting point. Keep open cracks open.
            reached.clear();
            for(auto& bound:solids){
                Interval hit;
                if(occupied_ray(d,bound.owner,p,dir,hit)&&hit.high>0)reached.push_back(hit);
            }
            std::sort(reached.begin(),reached.end(),interval_order);
            for(auto& hit:reached){
                if(hit.low>outer.high+weld_epsilon)break;
                if(hit.high>outer.high)outer=hit;
            }
        }
        Vec triplet[3]={p+dir*outer.high,outer.outward,d.a[outer.owner].v};
        std::memcpy(ret.data()+k*sizeof triplet,triplet,sizeof triplet);
    }
    return ret;
}

static Vec carrier_origin(const Domain& d,const Cell& c){
    if(c.facet)return d.facets[c.facet-1].origin(c);
    // A lamina receives mass on its outer face. The centre moves even
    // when the original material is still. Anchor at the inner face.
    return c.solid()?c.p-c.normal*(.5f*d.par.depth(c)):c.p;
}
// Both persistent anchors and instantaneous probes use the same
// occupied volume. A requested reach never enlarges that volume.
static bool occupied_point(const Domain& d,const Cell& c,Vec point,bool volume,Vec& near){
    near=c.p;
    if(c.facet){
        const auto& f=d.facets[c.facet-1];
        int face=0;
        float gap=f.distance(c,point,face);
        near=point-f.axes.world(f.shell.planes[face].n)*std::max(0.f,gap);
        if(f.distance(c,near,face)>.00001f)return false;
    }
    if(volume&&!c.facet){
        Vec delta=point-c.p;
        if(c.solid()){
            float axial=delta.dot(c.normal),half=.5f*d.par.depth(c);
            near+=c.normal*std::clamp(axial,-half,half);
            near+=(delta-c.normal*axial).limit(d.par.reach(c));
        }else near+=delta.limit(.62f*d.par.h*std::cbrt(d.par.units(c)));
    }
    return true;
}
// Use the host serial's local chart even after a rigid rotation or a
// changing centre of mass. A missing host cannot silently acquire a new
// surface. Surface follows its normal, leading keeps the captured bearing.
Bytes Domain::reference(Reader& r)const{
    int mode=r.integer(3);
    Vec point=r.vec();
    Basis axes=r.axes();
    float reach=r.real();
    uint32_t token=uint32_t(r.real());
    check(reach>0&&token<2147483648u);
    int idx=-1;
    if(token){
        for(int i=0;i<int(a.size());i++)if(a[i].uid==token){idx=i;break;}
        if(idx<0)return {};
        const auto& c=a[idx];
        auto frame=carrier_axes(*this,c);
        point=carrier_origin(*this,c)+frame.world(r.vec());
        axes={frame.world(r.vec()),frame.world(r.vec()),frame.world(r.vec())};
    }else if(mode==0||mode==3){
        // A propagation probe needs occupied volume, including liquids.
        // A thin frozen lamina cannot be reduced to a distant centroid.
        float best=reach;
        Vec witness;
        for(int i=0;i<int(a.size());i++){
            const auto& c=a[i];Vec near=c.p;
            if(!occupied_point(*this,c,point,mode==3,near))continue;
            float dist=(point-near).length();
            if(dist>best)continue;
            idx=i;best=dist;witness=near;
        }
        if(idx<0)return {};
        point=witness;
        mode=0;
    }
    check(!r.left);
    if(mode){
        Vec dir=-axes.z;
        if(idx<0){
            float nearest=reach;
            idx=nearest_exterior(*this,point,dir,nearest);
            if(mode==1){
                int back=nearest_exterior(*this,point,-dir,nearest);
                if(back>=0){idx=back;dir=-dir;}
            }
            if(idx<0)return {};
        }
        if(!a[idx].solid())return {};
        Interval top;
        if(!occupied_ray(*this,idx,point,dir,top))return {};
        vector<Interval> pieces;
        uint32_t group=a[idx].body;
        for(int i=0;i<int(a.size());i++){
            if(i==idx||!group||a[i].body!=group||!a[i].solid())continue;
            Interval it;
            if(occupied_ray(*this,i,point,dir,it)&&it.high>top.high)pieces.push_back(it);
        }
        top=connected_top(*this,top,pieces);
        if(std::abs(top.high)>reach)return {};
        point+=dir*top.high;
        idx=top.owner;
        if(mode==1){
            auto tangent=tangent_basis(top.outward,axes.x);
            axes={tangent.x,tangent.z,-tangent.y};
        }
    }
    auto& owner=a[idx];
    auto frame=carrier_axes(*this,owner);
    Vec offset=frame.local(point-carrier_origin(*this,owner));
    Vec values[]={point,axes.x,axes.y,axes.z,offset,frame.local(axes.x),frame.local(axes.y),frame.local(axes.z)};
    Bytes out(sizeof(values)+4);
    std::memcpy(out.data(),&owner.uid,4);
    std::memcpy(out.data()+4,values,sizeof(values));
    return out;
}
}
