#pragma once
#include "grain_contact.hpp"

namespace matter {
// An already occupied, closed convex volume. The import can refuse an
// unsupported shape, but never fills a void by taking the convex hull.
// A material chart is retained by the ordinary solid and by every child.
static Shell stock_shell(Reader& r,Vec& low,Vec& high){
    int count=r.integer(4096);
    check(count>=4);
    vector<Vec> vertices;
    vector<std::array<int,3>> triangles;
    std::map<std::pair<int,int>,int> uses;
    auto vertex=[&](Vec v){
        check(v.abs().high()<100);
        for(int i=0;i<int(vertices.size());++i)
            if((vertices[i]-v).norm2()<1.e-12f)return i;
        vertices.push_back(v);
        return int(vertices.size())-1;
    };
    for(int i=0;i<count;++i){
        std::array<int,3> t{vertex(r.vec()),vertex(r.vec()),vertex(r.vec())};
        for(int k=0;k<3;++k){
            int u=t[k],v=t[(k+1)%3];
            check(u!=v&&++uses[{u,v}]==1);
        }
        triangles.push_back(t);
    }
    for(auto& e:uses)check(uses.count({e.first.second,e.first.first}));
    check(vertices.size()+triangles.size()==2+uses.size()/2);
    Vec mean;
    low=high=vertices.front();
    for(Vec v:vertices){mean+=v;low=lo(low,v);high=hi(high,v);}
    mean=mean/float(vertices.size());
    float diameter=(high-low).length();
    float tolerance=std::clamp(diameter/4096.f,2.e-6f,.0002f);
    // Imported vertices may be quantized. Reconstruct each supporting
    // plane from its widest triangle before testing the narrow tips of
    // the same polygon. Test all original points and the closed volume.
    auto area=[&](const auto& t){
        return (vertices[t[1]]-vertices[t[0]]).cross(vertices[t[2]]-vertices[t[0]]).norm2();
    };
    std::stable_sort(triangles.begin(),triangles.end(),[&](const auto& a,const auto& b){return area(a)>area(b);});
    Planes body;
    double mass=0;
    for(auto t:triangles){
        Vec a=vertices[t[0]],b=vertices[t[1]],c=vertices[t[2]];
        Vec n=(b-a).cross(c-a);
        if(n.dot(a-mean)<0)n=-n;
        check(n.norm2()>1.e-19f);
        mass+=n.dot(a-mean)/6.;
        n=n.unit();
        float offset=n.dot(a);
        bool duplicate=false;
        for(int j=0;j<body.count;j++){
            auto& w=body.plane[j];
            if(n.dot(w.n)>.997f&&std::abs(w.side(a))<tolerance&&
                std::abs(w.side(b))<tolerance&&std::abs(w.side(c))<tolerance)duplicate=true;
        }
        if(duplicate)continue;
        for(Vec v:vertices)check(v.dot(n)-offset<=tolerance);
        check(body.add(n,offset));
    }
    Shell s;
    check(body.intersect(s,4*(high.abs().high()+low.abs().high()+diameter)));
    check(std::abs(mass-s.volume)<=.002*mass);
    return s;
}

// Clip a space-filling Voronoi partition by the measured skin. No cell
// owns an independent pose or a predicted break. All finite common
// sections enter the same tensile network as a deposited volume.
void Domain::stock(Reader& r){
    check(a.empty()&&rows.empty());
    int serial=r.integer(2147483647);
    int64_t issued=r.integer(2000000000);
    double temperature=r.real();
    float pitch=std::max(par.h,float(r.real()));
    check(pitch>=.0001f&&pitch<=1);
    Vec pose=r.vec();Basis frame=r.axes();Vec velocity=r.vec(),spin=r.vec();
    check(serial>0&&temperature>=0&&temperature<=5000&&(par.dry||temperature<=par.melt));
    check(std::abs(frame.x.norm2()-1)<1.e-4f&&std::abs(frame.y.norm2()-1)<1.e-4f&&
        std::abs(frame.x.dot(frame.y))<1.e-4f&&(frame.x.cross(frame.y)-frame.z).norm2()<1.e-8f);
    Vec low,high;
    Shell skin=stock_shell(r,low,high);
    double material_mg=skin.volume*double(par.solid_rho)*1.e6;
    check(material_mg>=1.&&material_mg<=2000000000.);
    if(!issued)issued=std::llround(material_mg);
    check(std::abs(material_mg-issued)<=std::max(1.,material_mg*.002));
    Vec span=high-low;
    int nx=std::max(1,int(std::round(span.x/pitch)));
    int ny=std::max(1,int(std::round(span.y/pitch)));
    int nz=std::max(1,int(std::round(span.z/pitch)));
    check(int64_t(nx)*ny*nz<=facet_limit*4);
    vector<Vec> sites;
    for(int i=0;i<nx*ny*nz;++i){
        auto offset=[&](int k){return .5f+.67f*(stratified(i*3+k+107)-.5f);};
        Vec v=low+Vec{span.x*(i%nx+offset(0))/nx,span.y*((i/nx)%ny+offset(1))/ny,
                       span.z*(i/(nx*ny)+offset(2))/nz};
        int face=0;
        if(skin.gap(v,face)<0)sites.push_back(v);
    }
    if(sites.empty())sites.push_back(skin.center);
    check(sites.size()<=facet_limit);
    double total=0;
    const float range=4.f*(low.abs().high()+high.abs().high()+span.length());
    facets.reserve(sites.size());
    // Start from a strict outer box, cut nearby bisectors first, and
    // apply the measured skin last. A many-sided exterior should not
    // consume the per-region plane budget of every interior cell.
    Shell bounds;
    Planes box;
    box.add({1,0,0},high.x+par.h);box.add({-1,0,0},par.h-low.x);
    box.add({0,1,0},high.y+par.h);box.add({0,-1,0},par.h-low.y);
    box.add({0,0,1},high.z+par.h);box.add({0,0,-1},par.h-low.z);
    check(box.intersect(bounds,range+4*par.h));
    for(int i=0;i<int(sites.size());++i){
        vector<std::pair<float,int>> neighbours;
        for(int j=0;j<int(sites.size());++j)if(i!=j)
            neighbours.emplace_back((sites[i]-sites[j]).norm2(),j);
        std::sort(neighbours.begin(),neighbours.end());
        Crystal part;
        part.axes=frame;part.sealed=1;part.key=serial;
        part.shell=bounds;
        auto reduce=[&](Vec n,float half){
            auto& s=part.shell;
            if(s.bound(n)<=half+1.e-7f)return;
            Planes clip;
            clip.copy(s);
            check(clip.add(n,half)&&clip.intersect(s,range+4*par.h));
        };
        for(auto [d2,j]:neighbours){
            auto& s=part.shell;
            if(d2>sq(2*(s.radius+(sites[i]-s.center).length())))break;
            Vec n=(sites[j]-sites[i]).unit();
            float half=(sites[i]+sites[j]).dot(n)*.5f;
            reduce(n,half);
        }
        for(int t=0;t<skin.count;++t)reduce(skin.planes[t].n,skin.planes[t].d);
        total+=part.shell.volume;
        facets.push_back(part);
    }
    check(std::abs(total-skin.volume)<.0003*skin.volume);
    int64_t counted=0;
    double volume=0;
    double specific=par.dry?temperature*par.cp_solid:
        (temperature-par.melt)*par.cp_solid-par.latent;
    for(auto& f:facets){
        Cell c;
        volume+=f.shell.volume;
        auto to=std::llround(issued*(volume/total));
        c.mg=to-counted;counted=to;
        check(c.mg>0&&std::abs(specific*c.mg)<4.e15);
        c.energy=std::llround(specific*c.mg);
        c.uid=next_id++;
        c.facet=uint32_t(a.size()+1);
        f.place(c,pose);
        c.chart_normal=c.normal;c.tangent=frame.x;
        c.v=velocity+spin.cross(c.p-pose-frame.world(skin.center));
        c.angular=spin*f.shell.intrinsic;
        a.push_back(c);
    }
    rows.resize(1);rows[0].serial=serial;
    Groups graph;
    dirty=true;graph.build(*this);
    islands=graph.count;
    check(counted==issued&&islands==1);
}

// Return only surfaces of the present components. This is a readout of
// real material faces. Rebuild the triangles on membership changes, not
// for a moving rigid pose. Internal faces have no visible second skin.
Bytes Domain::stock_state()const{
    Bytes rows;
    // Clustered by current island. Do not average heat across a
    // fracture, even while the original material charts coincide.
    for(auto& g:inventory(*this))for(int i:g.members){
        const auto& c=a[i];
        check(c.facet>0);
        auto& f=facets[c.facet-1];
        Air::append(rows,f.shell.center+f.chart);
        Air::append(rows,float(g.key));
        Air::append(rows,c.bound.exterior(float(par.temperature(c)),par.cp_solid*c.mg*1.e-6f));
        Air::append(rows,1-c.bound.intact());
        Air::append(rows,float(c.bound.carbon)/float(c.mg));
        Air::append(rows,float(c.bound.moisture)/float(c.mg));
    }
    return rows;
}
Bytes Domain::stock_surface(Reader& r)const{
    std::map<uint32_t,uint32_t> known;
    int n=r.integer(point_limit);
    while(n--){
        auto key=uint32_t(r.integer(2147483647));
        known[key]=uint32_t(r.real());
    }
    check(!r.left);
    auto bodies=inventory(*this);
    Bytes out;
    emit(out,uint32_t(bodies.size()));
    for(auto& g:bodies){
        const Cell& anchor=a[g.anchor];check(anchor.facet);
        auto& root=facets[anchor.facet-1];
        emit(out,g.key);emit(out,g.exterior);
        emit(out,root.origin(anchor));emit(out,g.axes);emit(out,g.mg);
        int64_t heat=0;
        for(int i:g.members)heat+=a[i].energy;
        emit(out,heat);
        size_t start=out.size();uint32_t count=0;
        emit(out,count);
        if(known.count(g.key)&&known[g.key]==g.exterior)continue;
        for(int i:g.members){
            auto& c=a[i];check(c.facet);
            const auto& f=facets[c.facet-1];const auto& s=f.shell;
            vector<vector<Patch>> covered(s.count);
            for(int j:g.members)if(i!=j){
                auto& b=a[j];check(b.facet);
                Patch joint;
                if(shared_face(c,f,b,facets[b.facet-1],joint))covered[joint.face].push_back(std::move(joint));
            }
            for(int k=0;k<s.count;++k){
                auto face=outline(f,c,k);
                Vec normal=f.axes.world(s.planes[k].n);
                vector<Loop> exposed{std::move(face)};
                for(auto& q:covered[k])subtract_face(exposed,q.rim,q.normal);
                float fresh=0;
                each_lip(*this,c,[&](const Lip& lip){
                    if(lip.n.dot(normal)>.999f)fresh=1;
                });
                for(auto& loop:exposed){
                    for(int t=2;t<int(loop.size());++t){
                        Vec a=loop[0],b=loop[t-1],e=loop[t];
                        if((b-a).cross(e-a).norm2()<1.e-16f)continue;
                        // Clockwise winding in the engine. Coordinates
                        // are in the original, unbroken material frame.
                        for(Vec v:{a,e,b})emit(out,f.local(c,v)+f.chart);
                        emit(out,s.planes[k].n);emit(out,fresh);
                        ++count;
                    }
                }
            }
        }
        std::memcpy(out.data()+start,&count,sizeof count);
    }
    return out;
}
}
