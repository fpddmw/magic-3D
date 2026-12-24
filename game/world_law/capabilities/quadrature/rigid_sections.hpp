#pragma once
#include "reference.hpp"
#include <map>

namespace matter {
// A section belongs to material, not to its packed address, the view, or
// the source of the flux. The least surviving uid is its motion address.
// A changed signature invalidates cached hulls and any outstanding lease.
struct Island {
    vector<int> members;
    // Geometry is unchanged when the substrate loses volatile mass.
    // Keep the mass-sensitive signature for Jolt and lease validation.
    uint32_t key=0,signature=2166136261u,exterior=2166136261u;
    int anchor=-1;
    int64_t mg=0;
    Vec p,linear,spin;
    Basis axes;
    static uint32_t mix(uint32_t hash,uint32_t value){return (hash^value)*16777619u;}
    void metric(float value){
        uint32_t word;
        std::memcpy(&word,&value,sizeof word);
        signature=mix(signature,word);exterior=mix(exterior,word);
    }
    void add(const Cell& c,int i){
        if(!key||key>c.uid){key=c.uid;anchor=i;}
        signature=mix(mix(mix(signature,c.uid),uint32_t(c.mg)),c.face_id);
        exterior=mix(mix(mix(exterior,c.uid),c.face_id),c.revision);
        metric(c.area);
        if(c.revision)signature=mix(signature,c.revision);
        if(c.scar>0){
            metric(c.cut_offset);
            metric(c.cleavage.x);metric(c.cleavage.y);metric(c.cleavage.z);
        }
        members.push_back(i);mg+=c.mg;
    }
    void frame(const Domain& d){
        // Geometry, not its pose. A new wall can redirect a convex face
        // at constant volume. Film thickness also depends on density.
        metric(d.par.h);metric(d.par.solid_rho);
        const Cell& cell=d.a[anchor];
        axes=carrier_axes(d,cell);
        Vec r=cell.p;
        p=linear={};
        for(int i:members){
            const Cell& c=d.a[i];
            if(c.facet){
                const auto& shell=d.facets[c.facet-1].shell;
                signature=mix(signature,shell.count);exterior=mix(exterior,shell.count);
                for(int j=0;j<shell.count;j++){
                    const auto& f=shell.planes[j];
                    metric(f.n.x);metric(f.n.y);metric(f.n.z);metric(f.d);
                }
            }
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
// Signed clearance against one finite mechanical element. Positive is
// outside. Optical overlap in a reconstruction filter is not a collider.
static float surface_gap(const Domain& d,const Cell& c,Vec point){
    if(c.facet){
        int face=0;
        return d.facets[c.facet-1].distance(c,point,face);
    }
    Vec v=point-c.p;
    float t=v.dot(c.normal);
    float side=(v-c.normal*t).length()-d.par.reach(c);
    return rim_distance(d,c,point,std::max(std::abs(t)-.5f*d.par.depth(c),side));
}
// Keep only points which add resolved support to a convex proxy.
// Very similar extrema from several tangent directions are a common
// source of nearly coincident edges during erosion. The reduced hull
// is inscribed: not a single support point is moved or extrapolated.
static bool condition_hull(vector<Vec>& points,float width){
    if(points.size()<4)return false;
    Vec pivot=points.front();
    auto farthest=[&](auto distance){
        float high=0;int k=0;
        for(int j=0;j<int(points.size());++j){
            float q=distance(points[j]-pivot);
            if(q>high){high=q;k=j;}
        }
        return k;
    };
    auto radial=[](Vec a){return a.norm2();};
    int i=farthest(radial);
    pivot=points[i];
    int j=farthest(radial);
    Vec line=(points[j]-pivot).unit();
    int k=farthest([&](Vec a){return a.cross(line).norm2();});
    Vec normal=line.cross(points[k]-pivot);
    // Minimum independent area as well as height. Extremely thin
    // support triangles cannot initialize a Jolt convex hull even when
    // all three lengths exceed the skin. Leave them in matter.
    if(normal.length()<width||normal.length()*(points[j]-pivot).length()<2.5e-6f)return false;
    normal=normal.unit();
    int l=farthest([&](Vec a){return std::abs(normal.dot(a));});
    if(std::abs(normal.dot(points[l]-pivot))<width)return false;
    if(points.size()==4)return true;
    Vec center=(pivot+points[j]+points[k]+points[l])*.25f;
    struct Triangle {int a,b,c;Vec n;};
    vector<Triangle> skin;
    skin.reserve(points.size()*2);
    auto insert=[&](int a,int b,int c){
        Vec n=(points[b]-points[a]).cross(points[c]-points[a]);
        if(n.norm2()<1.e-24f)return;
        if(n.dot(center-points[a])>0){std::swap(a,b);n=-n;}
        skin.push_back({a,b,c,n.unit()});
    };
    insert(i,j,k);insert(i,k,l);insert(j,k,l);insert(i,l,j);
    vector<std::pair<int,int>> rim;
    vector<uint8_t> taken(points.size());
    taken[i]=taken[j]=taken[k]=taken[l]=1;
    for(size_t count=4;count<points.size();count++){
        float high=std::min(.00085f,.57f*width);
        int outer=-1;
        for(auto& t:skin){
            Vec at=points[t.a];
            for(int s=0;s<int(points.size());++s)if(!taken[s]){
                float gap=t.n.dot(points[s]-at);
                if(gap>high){outer=s;high=gap;}
            }
        }
        if(outer<0)break;
        taken[outer]=1;
        rim.clear();
        auto edge=[&](int a,int b){
            auto it=std::find(rim.begin(),rim.end(),std::make_pair(b,a));
            if(it==rim.end())rim.emplace_back(a,b);
            else{*it=rim.back();rim.pop_back();}
        };
        skin.erase(std::remove_if(skin.begin(),skin.end(),[&](auto& t){
            if(t.n.dot(points[outer]-points[t.a])<=1.e-7f)return false;
            edge(t.a,t.b);edge(t.b,t.c);edge(t.c,t.a);
            return true;
        }),skin.end());
        for(auto [a,b]:rim)insert(a,b,outer);
    }
    // Keep input order so a rigid motion does not reorder hull vertices.
    size_t n=0;
    for(size_t s=0;s<points.size();++s)if(taken[s])points[n++]=points[s];
    points.resize(n);
    return true;
}
// Fit small *local* convex supports. Never hull a complete connected
// component: that would bridge a doorway, arch, shell or hole. Project
// each finite lamina onto support directions before taking extrema.
struct CookedBlock {
    struct Disc { uint32_t uid,revision;int64_t mg;float area;Vec origin,normal,tangent; };
    vector<Disc> shape;
    Bytes data;
    uint32_t count=0;
    bool matches(const Domain& d,const vector<int>& block,Vec pivot,Basis frame)const{
        if(block.size()!=shape.size())return false;
        // At most 1/8 of the representation token resolution, measured
        // from the ORIGINAL fit. Do not accumulate tolerance every tick.
        float eps=sq(.00025f*d.par.h);
        for(size_t k=0;k<block.size();++k){
            auto& c=d.a[block[k]];auto& old=shape[k];
            if(c.uid!=old.uid||c.revision!=old.revision||c.mg!=old.mg||c.area!=old.area||
                (frame.local(c.p-pivot)-old.origin).norm2()>eps||
                (frame.local(c.normal)-old.normal).norm2()*c.area>eps||
                (c.scar>0&&(frame.local(c.tangent)-old.tangent).norm2()*(c.area+sq(d.par.depth(c)))>eps))return false;
        }
        return true;
    }
};
using CookedIsland=std::unordered_map<uint32_t,CookedBlock>;
struct CookedSupports {
    float h=0,rho=0;
    std::unordered_map<uint32_t,CookedIsland> islands;
};
static void collision_hulls(const Domain& d,const Island& g,Bytes& out,CookedIsland& old){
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
    auto add=[&](vector<Vec>& points,uint32_t uid){
        if(!condition_hull(points,std::clamp(.04f*d.par.h,.00035f,.0016f)))return;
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
    auto lamina=[&](auto&& fit,const vector<int>& block)->void{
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
                if(tangent.norm2()>1.e-8f)v+=tangent.unit()*d.par.reach(c);
                if(v.dot(n)>high){best=v;high=v.dot(n);}
            }
            bool duplicate=false;
            for(auto& w:points)if((best-w).norm2()<1.e-12f){duplicate=true;break;}
            if(!duplicate)points.push_back(best);
        }
        // A connected patch can still curl around an empty region.
        // Check chords of the proposed support and subdivide locally
        // when the fit would span a resolved opening. Never fill the
        // other side of a gap merely because the owner is the same.
        if(block.size()>1){
            // These are uncut laminae. Compute the two support lengths
            // once per disc rather than once for every pair of directions.
            struct Disc {Vec p,n;float r,h;};
            vector<Disc> discs;
            float tolerance=.32f*d.par.h;
            discs.reserve(block.size());
            for(int i:block){
                const auto& c=d.a[i];
                discs.push_back({c.p,c.normal,d.par.reach(c),.5f*d.par.depth(c)});
            }
            for(size_t j=0;j<points.size();++j)for(size_t k=0;k<j;++k){
                Vec chord=points[j]-points[k];
                if(chord.norm2()<=sq(tolerance*2))continue;
                Vec mid=g.p+(points[k]+points[j])*.5f;
                bool covered=false;
                for(auto& v:discs){
                    Vec a=mid-v.p;
                    float t=a.dot(v.n);
                    if(std::abs(t)-v.h<=tolerance&&(a-v.n*t).length()-v.r<=tolerance){covered=true;break;}
                }
                if(covered)continue;
                vector<int> left,right;
                for(int i:block)((d.a[i].p-mid).dot(chord)<0?left:right).push_back(i);
                if(left.empty()||right.empty())continue;
                fit(fit,left);
                fit(fit,right);
                return;
            }
        }
        // The pressure-disc overlap used to close an intact film would
        // interlock the two new rigid bodies. Trim the block at its
        // cleaved material boundary before handing it to the contact solver.
        for(int i:block){
            auto& c=d.a[i];
            if(!c.scar)continue;
            // Clipped witnesses get their own convex support. Contract
            // each sample ray toward its own centre, which belongs to
            // every half-space. Later cuts cannot undo an earlier one.
            Vec center=c.p-g.p;
            each_lip(d,c,[&](const Lip& lip){
                for(auto& p:points){
                    float distance=(p-center).dot(lip.n);
                    if(distance>lip.h)p=center+(p-center)*(lip.h/distance);
                }
            });
        }
        for(auto& p:points)p=g.axes.local(p);
        add(points,d.a[block.front()].uid);
    };
    CookedIsland current;
    current.reserve(blocks.size());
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
                if(x.scar>0)continue;
                for(int& j:block){
                    if(j<0)continue;
                    auto& y=d.a[j];
                    if(y.scar>0)continue;
                    Vec v=y.p-x.p;
                    if(!d.reaches(x,y,v,v.norm2())||d.open(x,y))continue;
                    part.push_back(j);j=-1;
                }
            }
            auto& cell=d.a[part.front()];
            // Each cut is its own support. Refit if its lip revision or
            // material frame changed. No previous hull can close a gap.
            auto& saved=current[cell.uid];
            auto it=old.find(cell.uid);
            if(it!=old.end()&&it->second.matches(d,part,pivot,g.axes)){
                saved=std::move(it->second);
                if(saved.count&&!total)emit(out,offset);
                total+=saved.count;
                out.insert(out.end(),saved.data.begin(),saved.data.end());
                continue;
            }
            uint32_t count=total;
            size_t start=out.size();
            lamina(lamina,part);
            saved.count=total-count;
            if(!count&&total)start+=sizeof(offset);
            saved.data.assign(out.begin()+start,out.end());
            saved.shape.reserve(part.size());
            for(int i:part){
                auto& c=d.a[i];
                saved.shape.push_back({c.uid,c.revision,c.mg,c.area,g.axes.local(c.p-pivot),
                    g.axes.local(c.normal),g.axes.local(c.tangent)});
            }
        }
    }
    old.swap(current);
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
    int count=r.integer(point_limit*48);
    Bytes out;
    while(count--){
        auto k=r.integer(2147483647);
        Vec point=r.vec();
        uint32_t witness=0;
        float best=.36f*par.h+.00035f;
        auto found=by_id.find(k);
        if(found!=by_id.end())for(int i:found->second->members){
            const auto& c=a[i];
            float gap=surface_gap(*this,c,point);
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
    if(!supports||supports->h!=par.h||supports->rho!=par.solid_rho){
        supports=std::make_shared<CookedSupports>();
        supports->h=par.h;supports->rho=par.solid_rho;
    }
    auto& history=supports->islands;
    // Keep only the last published assembly, even across many fissions.
    for(auto it=history.begin();it!=history.end();){
        if(!known.count(it->first))it=history.erase(it);
        else ++it;
    }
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
        else collision_hulls(*this,g,out,history[g.key]);
    }
    return out;
}
void Domain::append_marks(Bytes& out,bool structural)const{
    if(!structural||!islands)return;
    vector<uint32_t> owners(a.size());
    size_t damaged=0;
    for(auto& c:a)if(c.solid()&&c.body&&c.body<=owners.size()){
        auto& id=owners[c.body-1];
        if(!id||c.uid<id)id=c.uid;
        damaged+=c.scar>0;
    }
    // The relative displacement is observable, never a second pose.
    // Pack a variable number of actual finite cut supports after the
    // fixed rows. The readout bound limits optical detail only.
    struct Mark {
        Vec normal;
        float plane=0;
        float damage=0,exposed=0;
        uint32_t range=0,owner=0;
        Vec flex;
        float ratio=0;
    };
    struct View { Vec n;float d;Vec p;float area; };
    static_assert(sizeof(Mark)==48&&sizeof(View)==32);
    auto start=out.size();
    emit(out,uint32_t(0));
    vector<View> views,visible;
    ExposureMap exposure(*this);
    size_t capacity=(point_limit*240-a.size()*sizeof(Mark))/sizeof(View);
    size_t maximum=std::min<size_t>(wall_limit,capacity/std::max<size_t>(1,damaged));
    for(auto& c:a){
        Mark m;
        if(c.solid()&&c.body&&c.body<=owners.size()){
            m.owner=owners[c.body-1];
            auto axes=carrier_axes(*this,c);
            m.flex=axes.world(c.flex);
            m.ratio=std::min(65504.f,c.stress);
            if(c.damage>0){
                m.normal=axes.world(c.cleavage).unit();
                m.plane=m.normal.dot(c.p)+c.cut_offset-c.cleavage.dot(c.rest);
                m.damage=c.damage;
            }
            if(c.scar>0){
                visible.clear();
                each_lip(*this,c,[&](const Lip& lip){
                    visible.push_back({lip.n,lip.n.dot(c.p)+lip.h,lip.at,
                        exposure.external(c,lip)?lip.area:-lip.area});
                });
                if(visible.size()>maximum){
                    std::partial_sort(visible.begin(),visible.begin()+maximum,visible.end(),
                        [](auto& x,auto& y){return std::abs(x.area)>std::abs(y.area);});
                    visible.resize(maximum);
                }
                if(!visible.empty()){
                    m.exposed=1;
                    m.range=(uint32_t(a.size()*3+2*views.size())<<8)|uint32_t(visible.size());
                    views.insert(views.end(),visible.begin(),visible.end());
                }else m.damage=0;
            }
        }
        emit(out,m);
    }
    size_t position=out.size();
    if(!views.empty()){
        out.resize(position+views.size()*sizeof(View));
        std::memcpy(out.data()+position,views.data(),views.size()*sizeof(View));
    }
    uint32_t length=uint32_t(out.size()-start-sizeof(uint32_t));
    std::memcpy(out.data()+start,&length,sizeof length);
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
            // This pose closes the PREVIOUS interval. resolve_motion
            // chooses the next owner after heat, supply and loads. If the
            // lease survives, LEASED already suppresses material travel.
            // Carrying a time debt here would drop the first returning
            // interval, including any one-shot impulse on the handoff.
            c.delay=0;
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

