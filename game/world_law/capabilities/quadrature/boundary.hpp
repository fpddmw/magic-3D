#pragma once
#include "cells.hpp"
#include "grain_contact.hpp"
namespace matter {
// Immutable 4 x vec4 per sample. Positive mass in mg denotes liquid,
// negative denotes solid. The mechanical tangent area is in square metres.
struct Trace {
    Vec point;float mass;
    Vec normal;float area;
    Vec rest;float air;
    Vec velocity;float strain;
};
static_assert(sizeof(Trace)==64);
Bytes Domain::sample(bool structural)const{
    Bytes dst(sizeof(Trace)*a.size());
    for(size_t i=0;i<a.size();i++){
        const auto& x=a[i];
        Trace q{x.p,float(x.solid()?-x.mg:x.mg),x.normal,x.area,x.rest,x.air,x.v,x.strain};
        if(x.facet)q.area=-q.area; // exact boundary follows in the same revision
        std::memcpy(dst.data()+i*sizeof q,&q,sizeof q);
    }
    append_marks(dst,structural);
    return dst;
}
// Select from the mobile side only. Rebuild the transfer rows in their
// original order. The caller commits the net amount to the receiving lot
// before replacing the old packet, so refusal never loses liquid.
void Domain::withdraw(Reader& r){
    Vec lower=r.vec(),upper=r.vec();
    int64_t room=r.real();
    vector<int> used(rows.size(),0);
    for(auto& c:a){
        if(!c.solid()&&c.v.y<0&&c.mg<=room&&(lower-c.p).high()<=0&&(c.p-upper).high()<0){
            room-=c.mg;exchange+=c.mg;c.mg=0;
        }else used[c.serial]=1;
    }
    if(!exchange)return;
    // Only liquid left. Compact transient component labels as well as
    // row indices. The owner's uid and the relative member order survive,
    // including on readback before the next connectivity evaluation.
    vector<uint32_t> map(a.size(),0);
    uint32_t labels=0;
    for(auto& c:a)if(c.body&&c.solid()){
        check(c.body<=map.size());
        auto& id=map[c.body-1];
        if(!id)id=++labels;
        c.body=id;
    }
    a.erase(std::remove_if(a.begin(),a.end(),[](auto& c){return !c.mg;}),a.end());
    uint32_t n=0;
    for(size_t k=0;k<used.size();++k)if(used[k]){
        rows[n]=rows[k];used[k]=n++;
    }
    rows.resize(n);
    for(auto& c:a)c.serial=used[c.serial];
    dirty=true;
}

// Signed distance at world positions to the local patch or the mobile
// mass. The two distances are independent. No camera or field texture.
Bytes Domain::probe(Reader& r)const{
    int count=r.integer(4096);
    Bytes dst(count*8);
    for(int k=0;k<count;k++){
        Vec p=r.vec();
        float distance[2]={1.e6f,1.e6f};
        for(const Cell& c:a){
            Vec delta=p-c.p;
            if(c.facet){
                int face=0;
                distance[1]=std::min(distance[1],facets[c.facet-1].distance(c,p,face));
            }else if(c.solid()){
                float along=delta.dot(c.normal);
                float side=std::sqrt(std::max(0.f,delta.norm2()-along*along));
                distance[1]=std::min(distance[1],std::max(std::abs(along)-.5f*par.depth(c),side-1.56f*par.reach(c)));
            }else distance[0]=std::min(distance[0],delta.length()-par.reach(c));
        }
        std::memcpy(dst.data()+8*k,distance,8);
    }
    return dst;
}
}

namespace matter {
// A previous readout may carry just the exposed portions of cut faces.
// Their keys and triangles live in the grain's material frame. A rigid
// rotation changes neither, while a melt or a new neighbour changes the
// actual clipping loop. This optional cache is never part of the ledger.
struct Exposure {
    Reader old;
    bool requested;
    Bytes next;
    struct Face { uint32_t tag,inputs,vertices; };
    explicit Exposure(Reader r):old(r),requested(r.left&&old.integer(1)){}
    bool recall(uint32_t tag,const Loop& input,Loop& triangles){
        while(old.left>=sizeof(Face)){
            Face f;
            std::memcpy(&f,old.p,sizeof f);
            size_t length=sizeof f+(size_t(f.inputs)+f.vertices)*sizeof(Vec);
            check(length<=old.left&&f.vertices%3==0);
            if(f.tag>tag)break;
            const uint8_t* p=old.p;
            old.p+=length;old.left-=length;
            if(f.tag!=tag||f.inputs!=input.size())continue;
            for(size_t i=0;i<input.size();++i){
                Vec q;
                std::memcpy(&q,p+sizeof f+i*sizeof q,sizeof q);
                if(!q.valid()||(q-input[i]).norm2()>sq(.000002f))return false;
            }
            triangles.resize(f.vertices);
            if(f.vertices)std::memcpy(triangles.data(),p+sizeof f+input.size()*sizeof(Vec),triangles.size()*sizeof(Vec));
            // Preserve the original key so small real changes accumulate.
            next.insert(next.end(),p,p+length);
            return true;
        }
        return false;
    }
    void remember(uint32_t tag,const Loop& input,const Loop& triangles){
        if(!requested)return;
        Face f{tag,uint32_t(input.size()),uint32_t(triangles.size())};
        size_t start=next.size();
        next.resize(start+sizeof f+(input.size()+triangles.size())*sizeof(Vec));
        uint8_t* out=next.data()+start;
        std::memcpy(out,&f,sizeof f);out+=sizeof f;
        std::memcpy(out,input.data(),input.size()*sizeof(Vec));
        if(!triangles.empty())std::memcpy(out+input.size()*sizeof(Vec),triangles.data(),triangles.size()*sizeof(Vec));
    }
};
// Boundary packet. The first two words give the convex region and vertex
// counts. Each region occupies 32 vec4s, followed by three planar streams.
// Both the exact first intersection and the filtered interior use the SAME
// planes. Never feed the centroid to the isotropic reconstruction as well.
Bytes Domain::boundaries(Reader& input)const{
    Exposure cache(input);
    struct Range {
        Vec lower;float count;
        Vec upper;float index;
        Vec chart;float air;
        Vec axis;float strain;
        Wall walls[wall_limit];
    };
    static_assert(sizeof(Range)==512);
    vector<Range> records;
    vector<Vec> positions,normals;
    vector<Wall> chart;
    vector<Section> sections;
    struct Cut { int face; Vec normal; Loop rim; };
    vector<vector<Cut>> buried(facets.size());
    for(int i=0;i<int(a.size());++i)if(a[i].facet&&a[i].body){
        const Cell& x=a[i];
        const Crystal& f=facets[x.facet-1];
        for(int j=0;j<int(a.size());++j){
            const Cell& y=a[j];
            if(y.body!=x.body||!y.solid()||(y.facet&&j<=i)||open(x,y))continue;
            Patch joint;
            if(y.facet){
                const Crystal& other=facets[y.facet-1];
                if(!shared_face(x,f,y,other,joint))continue;
                // Rim is CCW around joint.normal, on both sides.
                buried[x.facet-1].push_back({joint.face,joint.normal,joint.rim});
                buried[y.facet-1].push_back({joint.back,joint.normal,std::move(joint.rim)});
            }else if(!film_section(x,f,y,par,joint))continue;
            sections.push_back({unsigned(i),unsigned(j),joint.area,unsigned(!y.facet),joint.point,joint.normal});
        }
    }
    for(int i=0;i<int(a.size());++i)if(a[i].facet){
        const auto& x=a[i];
        const Crystal& f=facets[x.facet-1];
        const Shell& s=f.shell;
        Range row{};
        row.index=float(i);
        row.count=float(s.count);
        row.lower=row.upper=x.p;
        row.chart=x.rest;row.air=x.air;
        row.axis=f.axes.y;row.strain=x.strain;
        for(int k=0;k<s.size;k++){
            Vec p=f.vertex(x,k);
            row.lower=lo(row.lower,p);row.upper=hi(row.upper,p);
        }
        auto append=[&](Vec local,Vec n){
            positions.push_back(x.p+f.axes.world(local-s.center));normals.push_back(n);
            // Index within this packet, never the lifetime ID of a grain.
            // The raster side uses these same planes for the exit chord.
            chart.push_back({f.chart+local,float(records.size())});
        };
        for(int j=0;j<s.count;j++){
            row.walls[j]=boundary_at(f,x,j);
            Vec n=row.walls[j].n;
            const auto& cuts=buried[x.facet-1];
            const Vec* begin=s.points+s.start(j);
            const Vec* end=s.points+s.ends[j];
            if(std::none_of(cuts.begin(),cuts.end(),[&](const Cut& c){return c.face==j;})){
                // Uncut faces already have a cached local fan in Shell.
                for(auto k=begin+2;k<end;++k){
                    append(*begin,n);append(*(k-1),n);append(*k,n);
                }
                continue;
            }
            Loop key{{float(end-begin),0,0}},triangles;
            key.insert(key.end(),begin,end);
            for(const auto& cut:cuts)if(cut.face==j){
                key.push_back({float(cut.rim.size()),n.dot(cut.normal),0});
                for(Vec p:cut.rim)key.push_back(f.local(x,p));
            }
            uint32_t tag=uint32_t(records.size())*wall_limit+j;
            if(!cache.recall(tag,key,triangles)){
                vector<Loop> parts{outline(f,x,j)};
                for(const auto& cut:cuts)if(cut.face==j)subtract_face(parts,cut.rim,cut.normal);
                for(const Loop& loop:parts)for(size_t k=2;k<loop.size();k++){
                    if((loop[k-1]-loop[0]).cross(loop[k]-loop[0]).norm2()<1.e-21f)continue;
                    for(Vec p:{loop[0],loop[k-1],loop[k]})triangles.push_back(f.local(x,p));
                }
                cache.remember(tag,key,triangles);
            }
            for(Vec p:triangles)append(p,n);
        }
        records.push_back(row);
    }
    uint32_t header[4]={uint32_t(records.size()),uint32_t(positions.size()),
        uint32_t(a.size()-records.size()),uint32_t(sections.size())};
    Bytes out(sizeof header+sizeof(Range)*records.size()+40*positions.size()+sizeof(Section)*sections.size()+cache.next.size());
    auto dest=out.data();
    auto copy=[&](const void* data,size_t bytes){
        if(bytes)std::memcpy(dest,data,bytes);
        dest+=bytes;
    };
    copy(header,sizeof header);
    copy(records.data(),records.size()*sizeof(Range));
    copy(positions.data(),positions.size()*sizeof(Vec));
    copy(normals.data(),normals.size()*sizeof(Vec));
    copy(chart.data(),chart.size()*sizeof(Wall));
    copy(sections.data(),sections.size()*sizeof(Section));
    copy(cache.next.data(),cache.next.size());
    return out;
}
}
