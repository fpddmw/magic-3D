#pragma once
#include "reference.hpp"
#include <map>

namespace matter {
// A section belongs to material, not to its packed address, the view, or
// the source of the flux. The least surviving uid is its motion address.
// A changed signature invalidates cached hulls and any outstanding lease.
struct Island {
    vector<int> members;
    uint32_t key=0,signature=2166136261u;
    int anchor=-1;
    int64_t mg=0;
    Vec p,linear,spin;
    Basis axes;
    static uint32_t mix(uint32_t hash,uint32_t value){return (hash^value)*16777619u;}
    void add(const Cell& c,int i){
        if(!key||key>c.uid){key=c.uid;anchor=i;}
        // A local crack can change collision coverage without changing
        // member ids or mass. Neither stress nor pose invalidates a hull.
        uint32_t footprint;
        std::memcpy(&footprint,&c.area,4);
        signature=mix(mix(mix(mix(signature,c.uid),uint32_t(c.mg)),footprint),c.face_id);
        members.push_back(i);mg+=c.mg;
    }
    void frame(const Domain& d){
        const Cell& cell=d.a[anchor];
        axes=carrier_axes(d,cell);
        Vec r=cell.p;
        p=linear={};
        for(int i:members){
            const Cell& c=d.a[i];
            float ratio=double(c.mg)/mg;
            p+=(c.p-r)*ratio;
            linear+=c.v*ratio;
        }
        p+=r;
    }
};
static vector<Island> inventory(const Domain& d){
    vector<int> slot(d.a.size(),-1);
    vector<Island> bodies;
    for(int i=0;i<int(d.a.size());i++){
        const auto& c=d.a[i];
        if(!c.solid())continue;
        check(c.uid&&c.body&&c.body<=slot.size());
        int &k=slot[c.body-1];
        if(k<0){k=int(bodies.size());bodies.emplace_back();}
        bodies[k].add(c,i);
    }
    for(auto& q:bodies)q.frame(d);
    return bodies;
}
static float intrinsic_moment(const Domain& d,const Cell& c){
    return c.facet?d.facets[c.facet-1].shell.intrinsic:
        c.area/(3*pi)+sq(d.par.depth(c))/18.f;
}
// Partition velocities about the mass centre, never about the hit point.
// The two children still carry the parent's v and specific spin on entry.
// Retain the unresolved part after the separation has taken up its orbit.
static void partition_motion(Cell& a,Cell& b,Vec delta,Vec spin,float il,float ir){
    const double mass=double(a.mg)+b.mg;
    const float u=a.mg/mass,v=b.mg/mass;
    Vec relative=spin.cross(delta);
    Vec rest=a.angular-delta.cross(relative)*(u*v);
    Vec omega=rest/std::max(1.e-15f,il*u+ir*v);
    b.v=a.v+relative*u;
    a.v-=relative*v;
    a.angular=omega*il;
    b.angular=omega*ir;
}

static Vec local_spin(const Domain& d,const Cell& c){
    return c.angular/std::max(1.e-15f,intrinsic_moment(d,c));
}

struct Tensor {
    float xx=0,yy=0,zz=0,xy=0,xz=0,yz=0;
    void add(Vec r,float m,float radius2){
        xx+=m*(sq(r.y)+sq(r.z)+radius2);
        yy+=m*(sq(r.x)+sq(r.z)+radius2);
        zz+=m*(sq(r.x)+sq(r.y)+radius2);
        xy-=m*r.x*r.y;xz-=m*r.x*r.z;yz-=m*r.y*r.z;
    }
    Vec apply(Vec v)const{
        return {xx*v.x+xy*v.y+xz*v.z,xy*v.x+yy*v.y+yz*v.z,xz*v.x+yz*v.y+zz*v.z};
    }
    Basis inverse()const{
        const float scale=xx+yy+zz;
        check(scale>0);
        Vec u=Vec{xx,xy,xz}/scale,v=Vec{xy,yy,yz}/scale,w=Vec{xz,yz,zz}/scale;
        Vec a=v.cross(w),b=w.cross(u),c=u.cross(v);
        float det=scale*std::max(1.e-12f,u.dot(a));
        return {a/det,b/det,c/det};
    }
};
// Principal moments in the moving material basis. A body can be handed
// off to a diagonal-inertia solver without changing its angular momentum.
static Vec principal(Tensor t,Basis& frame){
    double a[3][3]={{t.xx,t.xy,t.xz},{t.xy,t.yy,t.yz},{t.xz,t.yz,t.zz}};
    Vec axes[3]={frame.x,frame.y,frame.z};
    for(int iter=0;iter<9;iter++){
        int i=0,j=1;
        if(std::abs(a[0][2])>std::abs(a[i][j]))j=2;
        if(std::abs(a[1][2])>std::abs(a[i][j])){i=1;j=2;}
        if(std::abs(a[i][j])<1.e-9*(t.xx+t.yy+t.zz))break;
        double ang=.5*std::atan2(2*a[i][j],a[i][i]-a[j][j]);
        double c=std::cos(ang),s=std::sin(ang);
        for(int k=0;k<3;k++){
            double l=a[k][i],r=a[k][j];
            a[k][i]=c*l+s*r;a[k][j]=c*r-s*l;
        }
        for(int k=0;k<3;k++){
            double l=a[i][k],r=a[j][k];
            a[i][k]=c*l+s*r;a[j][k]=c*r-s*l;
        }
        Vec l=axes[i],r=axes[j];
        axes[i]=l*c+r*s;axes[j]=r*c-l*s;
    }
    frame={axes[0],axes[1],axes[2]};
    return {float(a[0][0]),float(a[1][1]),float(a[2][2])};
}
static Tensor inertia(const Domain& d,Island& g){
    Tensor local;
    Vec l;
    for(int i:g.members){
        auto& c=d.a[i];
        Vec r=c.p-g.p;
        float m=c.mg*1.e-6f;
        local.add(g.axes.local(r),m,intrinsic_moment(d,c));
        l+=(r.cross(c.v-g.linear)+c.angular)*m;
    }
    g.spin=g.axes.world(local.inverse().world(g.axes.local(l)));
    return local;
}

template<class T> static void emit(Bytes& out, const T& value){
    size_t start=out.size();
    out.resize(start+sizeof(T));
    std::memcpy(out.data()+start,&value,sizeof(T));
}
// Fit small *local* convex supports. Never hull a complete connected
// component: that would bridge a doorway, arch, shell or hole. Project
// each finite lamina onto support directions before taking extrema.
static void collision_hulls(const Domain& d,const Island& g,Bytes& out){
    using Key=std::array<int,3>;
    std::map<Key,vector<int>> blocks;
    const float width=d.par.h*3.f;
    size_t size=out.size();
    uint32_t total=0;
    emit(out,total);
    // Anchor the partition to matter. Changing the COM when feeding
    // one end must not shift every existing cell to another grid block.
    Vec pivot=carrier_origin(d,d.a[g.anchor]);
    Vec offset=g.axes.local(pivot-g.p);
    auto add=[&](const vector<Vec>& points,uint32_t uid){
        if(points.size()<4)return;
        // A partially supplied film may be micrometres thick. Validate a
        // finite tetrahedral support before invoking the engine's hull
        // builder. Skip the unresolved contact, never inflate the matter.
        Vec origin=points[0],edge,normal;
        for(auto p:points)if((p-origin).norm2()>edge.norm2())edge=p-origin;
        for(auto p:points){
            Vec n=edge.cross(p-origin);
            if(n.norm2()>normal.norm2())normal=n;
        }
        float width=std::clamp(.04f*d.par.h,.00035f,.0016f);
        if(normal.length()<width*edge.length())return;
        normal=normal.unit();
        float thickness=0;
        for(auto p:points)thickness=std::max(thickness,std::abs(normal.dot(p-origin)));
        if(thickness<width)return;
        if(!total)emit(out,offset);
        ++total;
        // A component's pose and inertia still update as a whole. The
        // actual convex resources are cached by local geometry and uid.
        uint32_t hash=2166136261u;
        float unit=.002f*d.par.h;
        for(Vec v:points){
            v=(v-offset)/unit;
            for(float q:{v.x,v.y,v.z})hash=Island::mix(hash,uint32_t(std::llround(q)));
        }
        emit(out,uint32_t(points.size()));
        emit(out,uid);emit(out,hash);
        for(auto& p:points)emit(out,p-offset);
    };
    for(int i:g.members){
        const Cell& x=d.a[i];
        if(x.facet){
            const auto& f=d.facets[x.facet-1];
            vector<Vec> points;
            for(int j=0;j<f.shell.size;j++){
                Vec v=g.axes.local(f.vertex(x,j)-g.p);
                bool duplicate=false;
                for(auto& w:points)if((v-w).norm2()<1.e-12f){duplicate=true;break;}
                if(!duplicate)points.push_back(v);
            }
            add(points,x.uid);
        }else{
            if(d.par.depth(x)<std::clamp(.03f*d.par.h,.00035f,.0012f))continue;
            Vec q=g.axes.local(x.p-pivot)/width;
            blocks[{int(std::round(q.x)),int(std::round(q.y)),int(std::round(q.z))}].push_back(i);
        }
    }
    auto lamina=[&](const vector<int>& block){
        vector<Vec> points;
        for(int x=-1;x<=1;x++)for(int y=-1;y<=1;y++)for(int z=-1;z<=1;z++){
            if(!(x||y||z))continue;
            Vec n=g.axes.world({float(x),float(y),float(z)});
            Vec best;float high=-1.e20f;
            for(int i:block){
                const auto& c=d.a[i];
                float dot=n.dot(c.normal);
                Vec tangent=n-c.normal*dot;
                Vec v=c.p-g.p+c.normal*std::copysign(d.par.depth(c)*.5f,dot);
                if(tangent.norm2()>1.e-8f)v+=tangent.unit()*(1.20f*d.par.reach(c));
                if(v.dot(n)>high){best=v;high=v.dot(n);}
            }
            bool duplicate=false;
            for(auto& w:points)if((best-w).norm2()<1.e-12f){duplicate=true;break;}
            if(!duplicate)points.push_back(best);
        }
        // The pressure-disc overlap used to close an intact film would
        // interlock the two new rigid bodies. Trim the block at its
        // cleaved material boundary before handing it to the contact solver.
        for(int i:block){
            auto& c=d.a[i];
            if(!c.scar)continue;
            Vec outward=carrier_axes(d,c).world(c.cleavage);
            float end=outward.dot(c.p-g.p)+c.cut_offset-c.cleavage.dot(c.rest);
            float inner=1.e8f;
            for(auto p:points)inner=std::min(inner,p.dot(outward));
            if(end-inner<.065f*d.par.h)continue;
            for(auto& p:points)p-=outward*std::max(0.f,p.dot(outward)-end);
        }
        for(auto& p:points)p=g.axes.local(p);
        add(points,d.a[block.front()].uid);
    };
    vector<int> part;
    for(auto& entry:blocks){
        auto& block=entry.second;
        // Subdivide the block at open lips, voids and separate sheets.
        // Proximity in a coarse bin is never proof of a material path.
        for(auto& index:block){
            if(index<0)continue;
            part.clear();part.push_back(index);index=-1;
            for(size_t a=0;a<part.size();++a){
                auto& x=d.a[part[a]];
                for(int& j:block){
                    if(j<0)continue;
                    auto& y=d.a[j];
                    Vec v=y.p-x.p;
                    if(!d.reaches(x,y,v,v.norm2())||d.open(x,y))continue;
                    bool across=false;
                    if(y.scar>0)for(int k:part)if(d.cut(d.a[k],y)){across=true;break;}
                    if(across)continue;
                    part.push_back(j);j=-1;
                }
            }
            lamina(part);
        }
    }
    std::memcpy(out.data()+size,&total,4);
}
}


namespace matter {
// Cache stamp only controls the collision representation. Every request
// still reports the exact mass, current frame and motion of each island.
// A point on a collision proxy belongs to local material. Resolve it
// before an inlet, erosion or a phase front can retire the island key.
// A removed witness cannot later load a distant fragment of the island.
Bytes Domain::contact_sites(Reader& r)const{
    auto groups=inventory(*this);
    std::map<uint32_t,const Island*> by_id;
    for(const auto& g:groups)by_id[g.key]=&g;
    int count=r.integer(4096);
    Bytes out;
    while(count--){
        auto k=r.integer(2147483647);
        Vec point=r.vec();
        uint32_t witness=0;
        float best=1.35f*par.h;
        auto found=by_id.find(k);
        if(found!=by_id.end())for(int i:found->second->members){
            const auto& c=a[i];
            Vec offset=point-c.p;
            float gap;
            if(c.facet){
                int wall=0;
                gap=facets[c.facet-1].distance(c,point,wall);
            }else{
                float along=c.normal.dot(offset);
                float radial=(offset-c.normal*along).length()-par.reach(c);
                gap=std::max(std::abs(along)-.5f*par.depth(c),radial);
            }
            if(gap<best){best=gap;witness=c.uid;}
        }
        emit(out,witness);
    }
    check(!r.left);
    return out;
}
Bytes Domain::rigid_sections(Reader& r)const{
    std::map<uint32_t,uint32_t> known;
    int cached=r.integer(point_limit);
    while(cached--){
        auto key=uint32_t(r.integer(2147483647));
        known[key]=uint32_t(r.real());
    }
    check(!r.left);
    auto groups=inventory(*this);
    Bytes out;
    emit(out,uint32_t(groups.size()));
    for(auto& g:groups){
        Tensor t=inertia(*this,g);
        Basis frame=g.axes;
        Vec moments=principal(t,frame);
        emit(out,g.key);emit(out,g.signature);emit(out,g.mg);
        emit(out,g.p);emit(out,g.axes);
        emit(out,g.linear);emit(out,g.spin);
        emit(out,frame);emit(out,moments);
        const auto& c=a[g.anchor];
        emit(out,c.motion);
        float peak=0,injury=0; Vec point;
        uint32_t fresh=0;
        for(int k:g.members){
            auto& x=a[k];
            if(x.stress>peak){peak=x.stress;point=x.p;}
            injury=std::max(injury,x.damage);
            fresh=std::max(fresh,x.face_id);
        }
        emit(out,peak);emit(out,injury);emit(out,point);emit(out,fresh);
        if(known.count(g.key)&&known.at(g.key)==g.signature)emit(out,uint32_t(0));
        else collision_hulls(*this,g,out);
    }
    return out;
}
void Domain::append_marks(Bytes& out,bool structural)const{
    // Optional per-sample history, aligned with sample(). The signed
    // distance travels with the original chart. There is no projection
    // radius or age here. A dry old surface never gains a fictitious cut.
    if(structural&&islands){
        vector<uint32_t> owners(a.size());
        for(auto& c:a)if(c.solid()&&c.body&&c.body<=owners.size()){
            auto& id=owners[c.body-1];
            if(!id||c.uid<id)id=c.uid;
        }
        struct Mark {
            Vec normal;
            float plane=0;
            float damage=0,exposed=0;
            uint32_t pair=0,owner=0;
        };
        static_assert(sizeof(Mark)==32);
        for(auto& c:a){
            Mark m;
            if(c.solid()&&c.body&&c.body<=owners.size())m.owner=owners[c.body-1];
            if(c.solid()&&(c.scar>0||c.damage>0)){
                m.normal=carrier_axes(*this,c).world(c.cleavage).unit();
                m.plane=m.normal.dot(c.p)+c.cut_offset-c.cleavage.dot(c.rest);
                m.damage=c.damage;m.exposed=c.scar;
                m.pair=c.face_id;
                if(c.facet&&c.scar>0){
                    float exterior=facets[c.facet-1].support(m.normal)+m.normal.dot(c.p);
                    if(m.plane-exterior>.03f*par.h)m.exposed=0;
                }
            }
            emit(out,m);
        }
    }
}
// Import a single rigid displacement at a world-step boundary. Formation
// coordinates, heat and dose stay in their own chart during free motion.
void Domain::restore_motion(Reader& r){
    auto groups=inventory(*this);
    std::map<uint32_t,Island*> by_id;
    for(auto& g:groups)by_id[g.key]=&g;
    int count=r.integer(point_limit);
    while(count--){
        uint32_t id=r.integer(2147483647);
        auto it=by_id.find(id);
        check(it!=by_id.end());
        auto& g=*it->second;
        check(g.signature==r.real());
        Vec center=r.vec();Basis turn=r.axes();
        check(std::abs(turn.x.cross(turn.y).dot(turn.z)-1)<.0001f);
        Vec v=r.vec(),spin=r.vec();
        for(int i:g.members){
            Cell& c=a[i];
            Vec offset=turn.world(c.p-g.p);
            // Jolt has spent this interval. Carry the elapsed time with
            // the imported mass, even if an operation now melts it, adds
            // material or invalidates the old island's motion lease.
            c.delay=par.dt;
            c.p=center+offset;
            c.v=v+spin.cross(offset);
            c.angular=spin*intrinsic_moment(*this,c);
            c.normal=turn.world(c.normal).unit();
            c.tangent=turn.world(c.tangent).unit();
            if(c.feed_key){
                c.feed_origin=center+turn.world(c.feed_origin-g.p);
                c.feed_axis=turn.world(c.feed_axis);
            }
            if(c.facet){
                auto& f=facets[c.facet-1];
                f.site=center+turn.world(f.site-g.p);
                f.aimed=turn.world(f.aimed);
                f.axes=tangent_basis(c.normal,turn.world(f.axes.x));
            }
        }
        by_id.erase(it);
    }
}
}

