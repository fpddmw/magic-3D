#pragma once
#include "cells.hpp"
#include "grain_contact.hpp"
namespace matter {
// Immutable 4 x vec4 per sample. Positive mass in mg denotes liquid,
// negative denotes solid. The fourth normal component is a tangent
// area (m2) on solids, a subcell elevation (m) on liquids.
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
        if(!x.solid())q.area=x.flex.x;
        if(x.dispersed())q.air=x.surface_work; // represented by the dispersed projection only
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
    for(auto& c:a){
        if(!c.solid()&&c.v.y<0&&c.mg<=room&&(lower-c.p).high()<=0&&(c.p-upper).high()<0){
            room-=c.mg;exchange+=c.mg;c.mg=0;
        }
    }
    if(exchange)compact_rows();
}
void Domain::compact_rows(){
    vector<int> used(rows.size(),0);
    for(auto& c:a)if(c.mg)used[c.serial]=1;
    // Only liquid left. Compact transient component labels as well as
    // row indices. The owner's uid and the relative member order survive,
    // including on readback before the next connectivity evaluation.
    vector<uint32_t> map(a.size(),0);
    uint32_t labels=0;
    for(auto& c:a)if(c.body&&c.solid()){
        // A thermal front can merge cells before the next connectivity
        // pass. A surviving label still indexes the previous population.
        check(c.body<=point_limit);
        if(c.body>map.size())map.resize(c.body,0);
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
                float gap=std::max(std::abs(along)-.5f*par.depth(c),side-par.reach(c));
                distance[1]=std::min(distance[1],rim_distance(*this,c,p,gap));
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
    int requested;
    Bytes next;
    struct Face { uint32_t tag,inputs,vertices; };
    explicit Exposure(Reader r):old(r),requested(r.left?old.integer(2):0){}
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
// A subcell is not a new optical medium. Keep its physical walls for
// ownership, but identify actual creases and continuous straight chords.
Bytes Domain::boundaries(Reader& input)const{
    Exposure cache(input);
    struct Range {
        Vec lower;float count;
        Vec upper;float index;
        Vec chart;float air;
        Vec layout;float strain; // visible, physical exterior, continuous total
        Wall walls[wall_limit];
    };
    static_assert(sizeof(Range)==512);
    vector<Range> records;
    vector<Vec> positions,normals;
    vector<Wall> chart;
    vector<Section> sections;
    struct Cut { int face; Vec normal; Loop rim; int other; };
    vector<vector<Cut>> buried(facets.size());
    vector<int> link(facets.size());
    for(int i=0;i<int(link.size());++i)link[i]=i;
    auto root=[&](int slot){
        while(link[slot]!=slot)slot=link[slot];
        return slot;
    };
    // Only a live joint can bury a face. Revisit its two witnesses
    // in packet order, even when a split has compacted the cell rows.
    vector<vector<int>> neighbours(facets.size());
    each_joint(*this,[&](int i,int j){
        if(!a[i].facet&&!a[j].facet)return;
        if(!a[i].facet||(a[j].facet&&i>j))std::swap(i,j);
        if(a[i].body&&a[i].body==a[j].body&&!cut(a[i],a[j]))
            neighbours[a[i].facet-1].push_back(j);
    });
    for(int i=0;i<int(a.size());++i)if(a[i].facet&&a[i].body){
        const Cell& x=a[i];
        const Crystal& f=facets[x.facet-1];
        auto& row=neighbours[x.facet-1];
        std::sort(row.begin(),row.end());
        for(int j:row){
            const Cell& y=a[j];
            Patch joint;
            if(y.facet){
                const Crystal& other=facets[y.facet-1];
                if(!shared_face(x,f,y,other,joint))continue;
                // Rim is CCW around joint.normal, on both sides.
                int left=int(x.facet)-1,right=int(y.facet)-1;
                buried[left].push_back({joint.face,joint.normal,joint.rim,right});
                buried[right].push_back({joint.back,joint.normal,std::move(joint.rim),left});
                if(f.key==other.key&&f.stream==other.stream&&(f.chart-other.chart).norm2()<1.e-12f)
                    link[root(left)]=root(right);
            }else if(!film_section(x,f,y,*this,joint))continue;
            sections.push_back({unsigned(i),unsigned(j),joint.area,unsigned(!y.facet),joint.point,joint.normal});
        }
    }
    // Optional nodal temperature is an observation only. Collect the
    // material cells that actually meet at each exposed corner. Do not
    // filter through a crack or across an unrelated body in the same texel.
    vector<float> temperature,corner;
    vector<int> owners,incident;
    if(cache.requested==2&&!facets.empty()){
        owners.resize(facets.size());
        temperature.resize(facets.size());
        for(int i=0;i<int(a.size());++i)if(a[i].facet){
            int id=a[i].facet-1;
            owners[id]=i;
            temperature[id]=float(par.temperature(a[i]));
        }
        auto range=std::minmax_element(temperature.begin(),temperature.end());
        if(*range.second-*range.first<.1f)temperature.clear();
    }
    auto interpolate=[&](int first,Vec point){
        incident={first};
        float sum=0,weights=0;
        for(size_t k=0;k<incident.size();++k){
            int id=incident[k];
            const Cell& c=a[owners[id]];
            float weight=1.f/std::max(.01f*par.h*par.h,(point-c.p).norm2());
            sum+=temperature[id]*weight;
            weights+=weight;
            for(auto& cut:buried[id]){
                if(std::abs((point-cut.rim.front()).dot(cut.normal))>weld_epsilon||
                    std::find(incident.begin(),incident.end(),cut.other)!=incident.end())continue;
                const auto& f=facets[cut.other];
                int face=0;
                if(f.distance(a[owners[cut.other]],point,face)<=weld_epsilon)
                    incident.push_back(cut.other);
            }
        }
        return sum/weights;
    };
    vector<vector<int>> kin(facets.size());
    for(int i=0;i<int(a.size());++i)if(a[i].facet){
        const auto& x=a[i];
        const Crystal& f=facets[x.facet-1];
        const Shell& s=f.shell;
        Range row{};
        row.index=float(i);
        row.count=float(s.count);
        row.lower=row.upper=x.p;
        row.chart=x.rest;row.air=x.air;
        row.strain=x.strain;
        int group=root(x.facet-1);
        kin[group].push_back(int(records.size()));
        Wall contact[wall_limit],inside[wall_limit];
        int exposed=0,adjacent=0,internal=0;
        for(int k=0;k<s.size;k++){
            Vec p=f.vertex(x,k);
            row.lower=lo(row.lower,p);row.upper=hi(row.upper,p);
        }
        auto append=[&](Vec local,Vec n){
            positions.push_back(x.p+f.axes.world(local-s.center));normals.push_back(n);
            // Index within this packet, never the lifetime ID of a grain.
            // The raster side uses these same planes for the exit chord.
            chart.push_back({f.chart+local,float(records.size())});
            if(!temperature.empty())corner.push_back(interpolate(x.facet-1,positions.back()));
        };
        for(int j=0;j<s.count;j++){
            Wall wall=boundary_at(f,x,j);
            Vec n=wall.n;
            const auto& cuts=buried[x.facet-1];
            const Vec* begin=s.points+s.start(j);
            const Vec* end=s.points+s.ends[j];
            if(std::none_of(cuts.begin(),cuts.end(),[&](const Cut& c){return c.face==j;})){
                row.walls[exposed++]=wall;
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
            // Clipping coincident faces can leave a sub-micron sliver.
            // It must not catch a bevel spanning several display pixels.
            float twice_area=0,total=0;
            for(size_t k=0;k<triangles.size();k+=3)
                twice_area+=(triangles[k+1]-triangles[k]).cross(triangles[k+2]-triangles[k]).length();
            for(auto k=begin+2;k<end;++k)total+=(*k-*begin).cross(*(k-1)-*begin).length();
            if(twice_area>std::max(2.e-10f,.00012f*total)){
                // A clipped face still has visible triangles and limits
                // optical exit. Its extended supporting plane is not a
                // free edge across the entire uncut neighbouring skin.
                contact[adjacent++]=wall;
                for(Vec p:triangles)append(p,n);
            }else if(std::any_of(cuts.begin(),cuts.end(),[&](const Cut& c){
                return c.face==j&&root(c.other)!=group;
            }))contact[adjacent++]=wall;
            else inside[internal++]=wall;
        }
        std::copy_n(contact,adjacent,row.walls+exposed);
        std::copy_n(inside,internal,row.walls+exposed+adjacent);
        row.layout={float(exposed),float(exposed+adjacent),float(s.count)};
        records.push_back(row);
    }
    // Extend the analytic chord only when all remaining boundary planes
    // support *all* vertices of a connected family. A re-entrant corner,
    // missing fragment or hole therefore keeps the exact per-piece path.
    for(auto& group:kin)if(group.size()>1){
        vector<Wall> outer;
        for(int i:group){
            auto& r=records[i];
            for(int j=0;j<int(r.layout.y);++j){
                auto w=r.walls[j];
                if(std::none_of(outer.begin(),outer.end(),[&](Wall a){
                    return (a.n-w.n).norm2()<1.e-9f&&std::abs(a.d-w.d)<1.e-5f;
                }))outer.push_back(w);
            }
        }
        if(outer.size()<4||outer.size()>wall_limit)continue;
        bool convex=true;
        for(int i:group){
            const Cell& x=a[int(records[i].index)];
            const Crystal& f=facets[x.facet-1];
            for(Wall w:outer)if(w.side(x.p)+f.support(w.n)>1.e-5f){convex=false;break;}
            if(!convex)break;
        }
        if(!convex)continue;
        for(int i:group){
            auto& r=records[i];
            int count=int(r.count);
            for(Wall w:outer){
                if(std::any_of(r.walls,r.walls+int(r.layout.y),[&](Wall a){return (a.n-w.n).norm2()<1.e-9f;}))
                    continue;
                if(count==wall_limit){count=-1;break;}
                r.walls[count++]=w;
            }
            if(count>0){
                // Negate the exterior count to flag the convex path.
                // Offset by one to include fully enclosed regions.
                r.layout.y=-r.layout.y-1;
                r.layout.z=float(count);
            }
        }
    }
    uint32_t header[4]={uint32_t(records.size()),uint32_t(positions.size()),
        uint32_t(a.size()-records.size()),uint32_t(sections.size())};
    Bytes out(sizeof header+sizeof(Range)*records.size()+40*positions.size()+sizeof(Section)*sections.size()+cache.next.size()+
        (cache.requested==2?sizeof(uint32_t)+sizeof(float)*corner.size():0));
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
    if(cache.requested==2){
        uint32_t count=uint32_t(corner.size());
        copy(&count,sizeof count);
        copy(corner.data(),count*sizeof(float));
    }
    copy(cache.next.data(),cache.next.size());
    return out;
}
}
