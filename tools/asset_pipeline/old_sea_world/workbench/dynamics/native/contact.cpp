#include "solver.h"
#include <numeric>
#include <map>
#ifdef __APPLE__
#include <dispatch/dispatch.h>
#include <exception>
#endif
namespace drape {
namespace {
// A dispatch block only reads the previous prediction and writes
// disjoint storage. Join before voting, scattering or solving contacts.
#ifdef __APPLE__
constexpr int searchLimit=16;
#else
constexpr int searchLimit=1;
#endif
template <class Task>
void gather(int count,Task task){
#ifdef __APPLE__
    if(count>1){
        struct Call {
            Task& work;
            std::exception_ptr errors[searchLimit+1];
        } call{task,{}};
        dispatch_apply_f(count,DISPATCH_APPLY_AUTO,&call,[](void* ptr,size_t i){
            auto &call=*static_cast<Call*>(ptr);
            try{call.work(int(i));}
            catch(...){call.errors[i]=std::current_exception();}
        });
        for(auto &error:call.errors)if(error)std::rethrow_exception(error);
        return;
    }
#endif
    for(int i=0;i<count;++i)task(i);
}
float parameter(V p,V a,V b){
    V axis=b-a;
    return unit(axis.dot(p-a)/max(eps,axis.norm2()));
}
// Closest feature of a moving face, in its material coordinates.
V weights(V p,V a,V b,V c){
    V x=b-a,y=c-a,u=p-a;
    float s=x.dot(u),t=y.dot(u);
    if(s<=0&&t<=0)return {1,0,0};
    V v=p-b;
    float h=x.dot(v),k=y.dot(v);
    if(h>=0&&k<=h)return {0,1,0};
    float z=s*k-h*t;
    if(z<=0&&s>=0&&h<=0){
        float l=s/max(eps,s-h);
        return {1-l,l,0};
    }
    V w=p-c;
    float l=x.dot(w),m=y.dot(w);
    if(m>=0&&l<=m)return {0,0,1};
    float j=l*t-s*m;
    if(j<=0&&t>=0&&m<=0){
        float u=t/max(eps,t-m);return {1-u,0,u};
    }
    float i=h*m-l*k;
    if(i<=0&&k>=h&&l>=m){
        float u=(k-h)/max(eps,(k-h)+(l-m));return {0,1-u,u};
    }
    float sum=i+j+z;
    if(sum<1e-24f)return {1,0,0};
    return V{i,j,z}/sum;
}
bool projected(V p,V a,V b,V c,V n,V &w){
    V ab=b-a,ac=c-a,ap=p-a;
    float d=ab.cross(ac).dot(n);
    if(fabsf(d)<1.e-12f)return false;
    float u=ap.cross(ac).dot(n)/d,v=ab.cross(ap).dot(n)/d;
    w={1-u-v,u,v};
    return min(w.x,min(w.y,w.z))>=-1e-5f;
}
V shear(V motion,V n,float friction,float depth){
    V tangent=motion-n*motion.dot(n);
    float l=tangent.norm2(),cap=friction*depth;
    return l>cap*cap?tangent*(cap/sqrtf(l)):tangent;
}
}
void Solver::build_tree(){
    // Stackless, refittable face/segment tree. Only topology survives motion.
    int nf=int(faces.size()),n=nf+int(wires.size());
    if(!n)return;
    std::map<std::array<int,2>,int> incidence;
    for(const auto &f:faces){
        int e[]={f.a,f.b,f.c,f.a};
        for(int i=0;i<3;i++)incidence[{min(e[i],e[i+1]),max(e[i],e[i+1])}]++;
    }
    vector<int> roots(pts.size());
    std::iota(roots.begin(),roots.end(),0);
    auto root=[&](int i){
        while(roots[i]!=i){roots[i]=roots[roots[i]];i=roots[i];}
        return i;
    };
    for(const auto &t:faces){
        roots[root(t.a)]=root(t.b);roots[root(t.c)]=root(t.b);
    }
    for(const auto &e:wires)roots[root(e[0])]=root(e[1]);
    for(int i=0;i<int(pts.size());++i)pts[i].component=root(i);
    rim.resize(nf);
    adjoining.resize(nf,{-1,-1,-1});
    std::map<std::array<int,2>,std::array<int,2>> halves;
    for(int i=0;i<nf;i++){
        const auto &t=faces[i];
        auto boundary=[&](int a,int b){return incidence[{min(a,b),max(a,b)}]==1;};
        rim[i]=boundary(t.b,t.c)+2*boundary(t.a,t.c)+4*boundary(t.a,t.b);
        int ids[]={t.a,t.b,t.c,t.a};
        for(int k=0;k<3;k++){
            auto other=halves.find({ids[k+1],ids[k]});
            if(other!=halves.end()){
                auto [j,r]=other->second;
                adjoining[i][k]=j;
                adjoining[j][r]=i;
            }
            halves[{ids[k],ids[k+1]}]={i,k};
        }
    }
    boundaries=wires;
    for(auto &[link,count]:incidence){
        if(count==1)boundaries.push_back(link);
        fan[link[0]].push_back(link[1]);
        fan[link[1]].push_back(link[0]);
    }
    tree.reserve(2*n);
    vector<int> ids(n);
    std::iota(ids.begin(),ids.end(),0);
    vector<V> center(n);
    for(int i=0;i<n;i++){
        if(i<nf){
            auto &f=faces[i];
            center[i]=(pts[f.a].rest+pts[f.b].rest+pts[f.c].rest)*(1.f/3);
        }else{
            auto &e=wires[i-nf];
            center[i]=(pts[e[0]].rest+pts[e[1]].rest)*.5f;
        }
    }
    // Keep connected components together. Neighbours in the fitting
    // pose may separate by metres once the rig starts moving.
    auto part=[&](int id){return pts[id<nf?faces[id].a:wires[id-nf][0]].component;};
    auto branch=[&](auto &self,int low,int high)->void{
        int j=int(tree.size());
        tree.emplace_back();
        if(high-low==1)tree[j].leaf=ids[low];
        else{
            Box b{center[ids[low]],center[ids[low]]};
            bool multi=false;
            for(int i=low+1;i<high;i++){
                b.add(center[ids[i]]);
                multi|=part(ids[i])!=part(ids[low]);
            }
            V size=b.hi-b.lo;
            int d=size.x>size.y?0:1;if(size.z>size.at(d))d=2;
            int mid=(high+low)/2;
            std::nth_element(ids.begin()+low,ids.begin()+mid,ids.begin()+high,[&](int a,int b){
                if(multi&&part(a)!=part(b))return part(a)<part(b);
                float p=center[a].at(d),q=center[b].at(d);
                return p==q?a<b:p<q;
            });
            self(self,low,mid);self(self,mid,high);
        }
        tree[j].stop=int(tree.size());
    };
    branch(branch,0,n);
    approach.resize(pts.size());
}
// Orient nearby patches from the physical approach at the start of
// contact. Points sharing a connected pair vote together to disambiguate
// normals at creases. No list of layer indices enters this calculation.
// Forget the vote on separation, so the back of an open sheet can be
// approached after crossing its lip.
void Solver::survey(int id){
    const auto &p=pts[id];
    int start=int(candidates.size());
    for(const auto &hit:nearby[id]){
        candidates.push_back(hit);
        const auto &t=faces[hit.face];
        const auto &a=pts[t.a],&b=pts[t.b],&c=pts[t.c];
        if(p.component==a.component)continue;
        auto w=hit.weights;
        V normal=(b.prev-a.prev).cross(c.prev-a.prev).normal();
        // A folded edge can present the reverse face while the rest of
        // the same two sheets still touch on the front. Those are two
        // distinct approaches. Exchanging two opposed normals keeps
        // the sign of the signed gap instead of reversing it.
        float alignment=normal.dot(p.smoothed);
        if(fabsf(alignment)<.45f)continue;
        bool opposing=alignment<0;
        float d=(p.prev-a.prev).dot(normal);
        bool interior=min(w.x,min(w.y,w.z))>1.e-5f;
        auto vote=[&](int left,int right,float value){
            auto &list=approach[left];
            auto it=std::find_if(list.begin(),list.end(),[&](const auto &r){return r.region==right&&r.opposing==opposing;});
            if(it==list.end())it=list.insert(list.end(),{right,opposing});
            ++it->seen;
            if(interior&&fabsf(value)>eps){
                it->vote+=value>0.f?1:-1;
                ++it->weight;
            }
        };
        vote(p.component,a.component,d);
        vote(a.component,p.component,opposing?d:-d);
    }
    queries.push_back({id,start,int(candidates.size())});
}
void Solver::conclude(){
    for(auto &list:approach){
        if(list.empty())continue;
        list.erase(std::remove_if(list.begin(),list.end(),[](auto &p){return p.seen==0;}),list.end());
        for(auto &ref:list){
            // A folded portion may roll through a right angle. Never
            // propagate that portion's old sign without local evidence.
            if(ref.sign*ref.vote<.5f*ref.weight)ref.sign=0;
            if(!ref.sign&&ref.weight>=3&&abs(ref.vote)>.82f*ref.weight)
                ref.sign=ref.vote>0?1.f:-1.f;
            ref.weight=ref.vote=ref.seen=0;
        }
    }
    for(const auto &q:queries)patch(q);
}
// A closest point can lie on several triangles at once. Merge only
// incident stencils, preserving independently folded and distant patches.
void Solver::select(int id,int f,V w,V d){
    auto &t=faces[f];
    float d2=d.norm2();
    for(auto &candidate:nearby[id]){
        auto &u=faces[candidate.face];
        if(pts[u.a].component!=pts[t.a].component)continue;
        auto shares=[&](int i){return u.a==i||u.b==i||u.c==i;};
        if(shares(t.a)||shares(t.b)||shares(t.c)){
            if(d2<candidate.d2)candidate={f,w,d2};
            return;
        }
    }
    nearby[id].push_back({f,w,d2});
}
// An edge can pierce the middle of a coarse triangle even when both end
// points clear the thickness band. Inspired by the discrete edge / face
// stencils of UIR (Ye et al.). At a real crossing trace the projection
// towards the offending end. It either stays inside (point / triangle)
// or exits through an edge (segment / segment).
void Solver::resolve_piercing(int id,const Face &t,V normal,float sign){
    const auto &p=pts[id],&a=pts[t.a],&b=pts[t.b],&c=pts[t.c];
    V n=normal*sign;
    float start=(p.x-a.x).dot(n);
    for(int j:fan[id]){
        const auto &q=pts[j];
        float end=(q.x-a.x).dot(n);
        if(start*end>=0)continue;
        float at=start/(start-end);
        V cross;
        if(!projected(mix(p.x,q.x,at),a.x,b.x,c.x,normal,cross))continue;
        int bad=start<0?id:j;
        const auto &tip=pts[bad];
        V w;
        if(projected(tip.x,a.x,b.x,c.x,normal,w)){
            if(!tip.w&&!(a.w+b.w+c.w))continue;
            float r=tip.extent(-n)+a.extent(n)*w.x+b.extent(n)*w.y+c.extent(n)*w.z;
            float d=(tip.x-a.x).dot(n);
            hits.push_back({bad,t.a,t.b,t.c,w,n,min(r,d+2*r),0,0});
        }else{
            int exit=-1;
            float travel=1;
            for(int i=0;i<3;++i)if(w.at(i)<0){
                float v=cross.at(i)/max(eps,cross.at(i)-w.at(i));
                if(v<travel){travel=unit(v);exit=i;}
            }
            if(exit<0)continue;
            int ids[3]={t.a,t.b,t.c};
            int l=(exit+1)%3,r=(exit+2)%3;
            float u=at+travel*((bad==id?0.f:1.f)-at);
            float v=unit(mix(cross,w,travel).at(r));
            auto &one=pts[ids[l]],&two=pts[ids[r]];
            V delta=mix(p.x,q.x,u)-mix(one.x,two.x,v);
            float gap=delta.dot(n);
            float width=(1-u)*p.extent(-n)+u*q.extent(-n)+(1-v)*one.extent(n)+v*two.extent(n);
            if(gap<width)crossings.push_back({id,j,ids[l],ids[r],u,v,n,min(width,gap+2*width),0});
        }
    }
}
void Solver::intersections(){
    // Run a discrete check on the *corrected* geometry. A material pass
    // can push an edge through a neighbouring triangle after prediction.
    // The additional constraints exist only at a measured intersection.
    for(const auto &region:manifold){
        int id=region.point;
        auto test=[&](int f){
            if(f<0)return;
            const auto &t=faces[f];
            V a=pts[t.a].x,b=pts[t.b].x,c=pts[t.c].x;
            V d=pts[id].x-a;
            V n=(b-a).cross(c-a).normal();
            if(pts[id].smoothed.dot(n)*region.orientation<.05f)return;
            if(fabsf(d.dot(n))>longest)return;
            resolve_piercing(id,t,n,region.side);
        };
        test(region.face);
        for(int f:adjoining[region.face])test(f);
    }
}
void Solver::patch(const Query &query){
    int id=query.id;
    Point &p=pts[id];
    auto &acquired=memory[id];
    for(int h0=query.first;h0<query.end;++h0){
        const auto &near=candidates[h0];
        int f=near.face;
        auto &t=faces[f];
        Point &a=pts[t.a],&b=pts[t.b],&c=pts[t.c];
        V w=near.weights;
        V diff=p.x-a.x*w.x-b.x*w.y-c.x*w.z;
        V before=p.prev-a.prev*w.x-b.prev*w.y-c.prev*w.z;
        V face=(b.x-a.x).cross(c.x-a.x).normal();
        V tangent=(a.normal*w.x+b.normal*w.y+c.normal*w.z).normal(face);
        V old=(b.prev-a.prev).cross(c.prev-a.prev).normal();
        float side=old.dot(before)<0?-1.f:1.f;
        bool matched=false;
        for(auto h:prior[id]){
            auto &k=faces[h.face];
            auto shares=[&](int i){return k.a==i||k.b==i||k.c==i;};
            if(shares(t.a)||shares(t.b)||shares(t.c)){
                side=h.side;
                matched=true;
                if(f==h.face)break;
            }
        }
        float radius=p.radius+a.radius*w.x+b.radius*w.y+c.radius*w.z;
        bool border=((rim[f]&1)&&w.x<1e-5f)||((rim[f]&2)&&w.y<1e-5f)||((rim[f]&4)&&w.z<1e-5f);
        V cone=(a.smoothed*w.x+b.smoothed*w.y+c.smoothed*w.z).normal(tangent);
        float alignment=p.smoothed.dot(cone);
        bool consistent=false;
        float orientation=alignment<0?-1.f:1.f;
        if(fabsf(alignment)>.05f){
            for(const auto &ref:approach[p.component])if(ref.region==a.component&&ref.opposing==(orientation<0)&&ref.sign){
                side=ref.sign;matched=true;consistent=true;
                break;
            }
        }
        // An open edge admits a new approach from the opposite side.
        // An established contact wins over a fitting-pose ambiguity, and
        // a clear shoulder of free space invalidates an old witness.
        float prev=before.dot(old);
        if(fabsf(prev)>radius&&prev*side<0){
            side=-side;
            consistent=matched=false;
        }
        float signedGap=diff.dot(face)*side;
        V n;
        if(p.component!=a.component && fabsf(alignment)>.15f &&
           (consistent||(!border&&matched&&fabsf(prev)<radius+reach))){
            manifold.push_back({id,f,side,orientation});
            if(signedGap<radius)resolve_piercing(id,t,face,side);
        }
        if(consistent){
            float taper=border?unit(1-(diff-cone*diff.dot(cone)).norm2()/sq(radius)):1;
            if(taper<=0)continue;
            n=(cone+face*1.2f+p.smoothed*orientation).normal(cone)*side;
            if(diff.dot(n)>radius+reach)continue;
            if(relief)radius=p.extent(-n)+a.extent(n)*w.x+b.extent(n)*w.y+c.extent(n)*w.z;
            if(diff.dot(n)<0)stats.sweeps++;
            radius=diff.dot(n)+min(radius*1.75f,(radius-diff.dot(n))*taper);
            hits.push_back({id,t.a,t.b,t.c,w,n,radius,sqrtf(p.friction*a.friction),0});
            acquired.push_back({f,side});
            continue;
        }
        if(p.component==a.component){
            // Self contact is two-sided. A fold can slip off an edge and
            // meet again from the other side. Never apply a stale signed
            // half-space to a pair that has rotated through a right angle.
            n=diff.normal(before.normal(face*side));
            bool swept=false;
            float end=diff.dot(face);
            if(prev*end<0&&fabsf(prev)>radius*.35f){
                float t=unit(prev/(prev-end));
                V u;
                if(projected(mix(p.prev,p.x,t),mix(a.prev,a.x,t),mix(b.prev,b.x,t),
                   mix(c.prev,c.x,t),mix(old,face,t),u)){
                    n=face*(prev<0?-1.f:1.f);
                    swept=true;
                }
            }
            if(!swept&&near.d2>sq(radius+reach))continue;
        }else if(border){
            // The real perimeter is two-sided. Release a remembered
            // contact when its closest feature moves beyond an open lip.
            float lateral=near.d2-sq(signedGap);
            if(!matched||lateral>sq(radius)){
                if(near.d2>sq(radius+reach))continue;
                n=diff.normal(before.normal(face*side));
            }else{
                n=face*side;
                acquired.push_back({f,side});
            }
        }else{
            if(signedGap>radius+reach)continue;
            V normal=face;
            if(min(w.x,min(w.y,w.z))<.0001f&&face.dot(tangent)>.35f)normal=tangent;
            n=normal*side;
            if(!matched&&signedGap<0){
                float d0=old.dot(before)*side;
                float at=unit(d0/max(eps,d0-signedGap));
                V temp;
                if(!projected(mix(p.prev,p.x,at),mix(a.prev,a.x,at),mix(b.prev,b.x,at),
                     mix(c.prev,c.x,at),mix(old,face,at),temp)){
                    if(near.d2>sq(radius+reach))continue;
                    n=diff.normal(face*side);
                    side=face.dot(n)>0?1.f:-1.f;
                }
            }
            acquired.push_back({f,side});
        }
        if(relief)radius=p.extent(-n)+a.extent(n)*w.x+b.extent(n)*w.y+c.extent(n)*w.z;
        if(diff.dot(n)<0){
            stats.sweeps++;
            radius=min(radius,radius*1.32f+diff.dot(n)*.72f);
        }
        hits.push_back({id,t.a,t.b,t.c,w,n,radius,sqrtf(p.friction*a.friction),0});
    }
}
void Intervals::refit(const vector<Node>& tree){
    if(order.empty()){
        for(int j=0;j<int(tree.size());++j)if(tree[j].leaf>=0)order.push_back(j);
        words=int((order.size()+63)/64);
    }
    if(!words||words>192)return;
    table.assign(words*bins*6,0);
    lo=tree[0].box.lo;
    V size=tree[0].box.hi-lo;
    for(int axis=0;axis<3;++axis){
        float s=(bins-.001f)/max(1.e-6f,size.at(axis));
        auto *minima=&table[(axis*2)*bins*words];
        auto *maxima=minima+bins*words;
        switch(axis){case 0:scale.x=s;break;case 1:scale.y=s;break;default:scale.z=s;}
        for(int j=0;j<int(order.size());++j){
            const auto &b=tree[order[j]].box;
            Mask bit=Mask(1)<<(j%64);
            minima[bin(b.lo.at(axis),lo.at(axis),s)*words+j/64]|=bit;
            maxima[bin(b.hi.at(axis),lo.at(axis),s)*words+j/64]|=bit;
        }
        for(int i=1;i<bins;i++){
            Mask *a=minima+i*words,*b=maxima+(bins-1-i)*words;
            for(int j=0;j<words;++j){a[j]|=a[j-words];b[j]|=b[j+words];}
        }
    }
}

void Intervals::find(const vector<Node>& tree,Box box,vector<int> &result)const{
    result.clear();
    if(!words||words>192){
        for(int j=0;j<int(tree.size());){
            const Node &node=tree[j];
            if(!box.overlaps(node.box)){j=node.stop;continue;}
            if(node.leaf>=0)result.push_back(j);
            ++j;
        }
        return;
    }
    auto row=[&](int k,float p,float a,float s){
        return &table[(k*bins+bin(p,a,s))*words];
    };
    const auto *a=row(0,box.hi.x,lo.x,scale.x),*b=row(1,box.lo.x,lo.x,scale.x);
    const auto *c=row(2,box.hi.y,lo.y,scale.y),*d=row(3,box.lo.y,lo.y,scale.y);
    const auto *e=row(4,box.hi.z,lo.z,scale.z),*f=row(5,box.lo.z,lo.z,scale.z);
    for(int k=0;k<words;k++){
        Mask mask=a[k]&b[k]&c[k]&d[k]&e[k]&f[k];
        while(mask){
            int j=order[64*k+__builtin_ctzll(mask)];
            mask&=mask-1;
            if(box.overlaps(tree[j].box))result.push_back(j);
        }
    }
}

// Local inelastic impact zones after projection (Bridson, Fedkiw and
// Anderson, 2002, sec. 7.5). Use only newly intersecting triangles.
// A previously intersecting pair must remain free to separate.
static bool piercing(V a,V b,V c,V d,V e,V f){
    V n=(b-a).cross(c-a);
    float x=n.dot(d-a),y=n.dot(e-a),z=n.dot(f-a);
    if(min(x,min(y,z))>=0||max(x,max(y,z))<=0)return false;
    V w=(e-d).cross(f-d);
    float p=w.dot(a-d),q=w.dot(b-d),r=w.dot(c-d);
    if(min(p,min(q,r))>=0||max(p,max(q,r))<=0)return false;
    V u=n.cross(w);
    auto section=[&](V v1,V v2,V v3,float d1,float d2,float d3){
        if(d1*d2>0){std::swap(d1,d3);std::swap(v1,v3);}
        else if(d1*d3>0){std::swap(d1,d2);std::swap(v1,v2);}
        else if(d1==0){std::swap(d1,d2);std::swap(v1,v2);}
        float m=u.dot(v1-a);
        float l=m+u.dot(v2-v1)*(d1/(d1-d2));
        float h=m+u.dot(v3-v1)*(d1/(d1-d3));
        return std::array<float,2>{min(l,h),max(l,h)};
    };
    auto i=section(a,b,c,p,q,r),j=section(d,e,f,x,y,z);
    return min(i[1],j[1])>max(i[0],j[0]);
}
struct Zone {
    float mass=0;
    V start{},travel{},moment{},diag{},off{};
    Q rot{};
    void inertia(V x,V dx,float m){
        V r=x-start;
        moment+=r.cross(dx-travel)*m;
        V d{r.x*r.x,r.y*r.y,r.z*r.z};
        diag+=(V{d.y+d.z,d.x+d.z,d.x+d.y})*m;
        off-=V{r.y*r.z,r.x*r.z,r.x*r.y}*m;
    }
    void turn(){
        V a{diag.x,off.z,off.y},b{off.z,diag.y,off.x},c{off.y,off.x,diag.z};
        V line=b.cross(c);
        float det=a.dot(line);
        if(det<=1.e-8f*diag.x*diag.y*diag.z)return;
        V delta=(line*moment.x+c.cross(a)*moment.y+a.cross(b)*moment.z)/det;
        float theta=delta.length();
        if(theta>1.e-7f)rot={delta*(sinf(.5f*theta)/theta),cosf(.5f*theta)};
    }
};
void Solver::impacts(){
    if(!contacts||faces.size()<2)return;
    // A subtree has one component, a mix (-1), or only rods (-2).
    // Only the first pass must refit every material face.
    int size=int(tree.size());
    int nf=int(faces.size());
    if(componentBounds.empty()){
        componentBounds.resize(size);
        for(int j=size-1;j>=0;j--){
            int t=tree[j].leaf;
            if(t<0){
                int a=componentBounds[j+1],b=componentBounds[tree[j+1].stop];
                componentBounds[j]=a==b?a:(a==-2?b:(b==-2?a:-1));
            }else componentBounds[j]=t>=nf?-2:pts[faces[t].a].component;
        }
        islands.resize(pts.size(),-1);
        changed.resize(size);
        candidate.resize(pts.size());
    }
    if(componentBounds[0]!=-1)return;
    active.clear();
    auto find=[&](int i){
        while(islands[i]!=i){islands[i]=islands[islands[i]];i=islands[i];}
        return i;
    };
    vector<Zone> zones;
    auto join=[&](int i,int j){
        i=find(i);j=find(j);
        if(i==j)return false;
        islands[j]=i;
        return true;
    };
    // Allow newly connected strips to join an island. Only changed boxes
    // are visited again. Never move individual points of an accepted
    // island after its rigid correction in the same substep.
    const int rounds=iterations+(preserveLayers?4:0);
    for(int round=0;round<rounds;round++){
        for(int j=size-1;j>=0;j--){
            Node &node=tree[j];
            if(componentBounds[j]==-2)continue;
            int f=node.leaf;
            if(f<0){
                int a=j+1,b=tree[a].stop;
                if(round&&!(changed[j]=changed[a]|changed[b]))continue;
                node.box=tree[a].box;node.box.merge(tree[b].box);
            }else{
                const auto &u=faces[f];
                if(round&&!(changed[j]=islands[u.a]>=0||islands[u.b]>=0||islands[u.c]>=0))continue;
                node.box=span(pts[u.a].x,pts[u.b].x);node.box.add(pts[u.c].x);
            }
        }
        bool enlarged=false;
        auto traverse=[&](auto &self,int i,int j)->void{
            if(componentBounds[i]==-2||componentBounds[j]==-2)return;
            if(round&&!(changed[i]|changed[j]))return;
            if(componentBounds[i]>=0&&componentBounds[i]==componentBounds[j])return;
            if(i==j){
                int a=i+1,b=tree[a].stop;
                self(self,a,a);self(self,a,b);self(self,b,b);
                return;
            }
            auto &l=tree[i],&r=tree[j];
            if(!l.box.overlaps(r.box))return;
            if(l.leaf<0&&(r.leaf>=0||l.stop-i>r.stop-j)){
                self(self,i+1,j);self(self,tree[i+1].stop,j);
            }else if(r.leaf<0){
                self(self,i,j+1);self(self,i,tree[j+1].stop);
            }else{
                const auto &a=faces[l.leaf],&b=faces[r.leaf];
                const auto &v=pts[a.a],&w=pts[a.b],&x=pts[a.c],&y=pts[b.a],&z=pts[b.b],&t=pts[b.c];
                if(!piercing(v.x,w.x,x.x,y.x,z.x,t.x))return;
                if(piercing(v.prev,w.prev,x.prev,y.prev,z.prev,t.prev))return;
                for(int p:{a.a,a.b,a.c,b.a,b.b,b.c}){
                    if(islands[p]<0){islands[p]=p;active.push_back(p);candidate[p]=pts[p].x;}
                    if(join(a.a,p))enlarged=true;
                }
            }
        };
        traverse(traverse,0,0);
        if(!enlarged)break;
        zoneIndex.resize(pts.size());
        zones.clear();
        for(int i:active)if(find(i)==i){zoneIndex[i]=int(zones.size());zones.emplace_back();}
        for(int i:active){
            auto &p=pts[i];
            auto &z=zones[zoneIndex[find(i)]];
            z.mass+=p.mass;z.start+=p.prev*p.mass;z.travel+=(candidate[i]-p.prev)*p.mass;
        }
        for(auto &z:zones){z.start*=1/z.mass;z.travel*=1/z.mass;}
        for(int i:active){
            auto &p=pts[i];
            zones[zoneIndex[find(i)]].inertia(p.prev,candidate[i]-p.prev,p.mass);
        }
        for(auto &z:zones)z.turn();
        for(int i:active){
            auto &p=pts[i];
            if(!p.w)continue;
            auto &z=zones[zoneIndex[find(i)]];
            p.x=z.start+z.travel+z.rot.rot(p.prev-z.start);
        }
        if(!preserveLayers)predict(false);
    }
    for(int i:active)islands[i]=-1;
}
void Solver::detect(){
    hits.clear();
    crossings.clear();
    manifold.clear();
    // Subtract the same translation at the old end of every swept
    // interval. This only changes the query coordinates, never inertia.
    sweepOrigin={};
    for(const auto &p:pts)sweepOrigin+=p.x-p.prev;
    sweepOrigin=sweepOrigin/float(pts.size());
    int nf=int(faces.size());
    for(int j=int(tree.size())-1;j>=0;j--){
        Node &node=tree[j];
        int f=node.leaf;
        if(f<0){
            node.box=tree[j+1].box;
            node.box.merge(tree[tree[j+1].stop].box);
        }else{
            bool tri=f<nf;
            Point &a=pts[tri?faces[f].a:wires[f-nf][0]],&b=pts[tri?faces[f].b:wires[f-nf][1]];
            Box box=span(a.x,a.prev+sweepOrigin);box.add(b.x);box.add(b.prev+sweepOrigin);
            float rad=max(a.radius,b.radius);
            if(tri){
                auto &c=pts[faces[f].c];box.add(c.x);box.add(c.prev+sweepOrigin);
                rad=max(rad,c.radius);
            }
            node.box=box.expand(rad);
        }
    }
    intervals.refit(tree);
    if(!contacts){
        obstacles();
        for(auto &row:memory)row.clear();
        for(auto &row:approach)row.clear();
        return;
    }
    prior.swap(memory);
    queries.clear();candidates.clear();
    int n=int(pts.size()),m=int(boundaries.size());
    int count=std::clamp((n+127)/128,1,searchLimit);
    batches.resize(count);
    // Process swept solids alongside independent point queries. Even
    // when the work is stolen, merge in original point / edge order.
    gather(count+1,[&](int i){
        if(i==0){obstacles();return;}
        proximity(n*(i-1)/count,n*i/count,batches[i-1]);
    });
    for(const auto &b:batches){
        stats.sweeps+=b.sweeps;
        stats.queries+=b.queries;
        hits.insert(hits.end(),b.hits.begin(),b.hits.end());
    }
    for(int id=0;id<n;++id)if(!nearby[id].empty())survey(id);
    conclude();
    if(!m)return;
    count=min(count,(m+63)/64);
    gather(count,[&](int i){
        edges(m*i/count,m*(i+1)/count,batches[i]);
    });
    for(int i=0;i<count;++i){
        const auto &b=batches[i];
        stats.sweeps+=b.sweeps;
        crossings.insert(crossings.end(),b.crossings.begin(),b.crossings.end());
    }
}
void Solver::proximity(int start,int end,Batch &batch){
    int nf=int(faces.size());
    batch.hits.clear();
    batch.sweeps=batch.queries=0;
    auto &neighbours=batch.neighbours;
    neighbours.assign(nf+wires.size(),-1);
    for(int id=start;id<end;++id){
        auto &p=pts[id];
        auto &acquired=memory[id];
        acquired.clear();
        nearby[id].clear();
        if(p.radius<=0)continue;
        for(int k:skip[id])neighbours[k]=id;
        Box box=span(p.x,p.prev+sweepOrigin).expand(p.radius+reach);
        intervals.find(tree,box,batch.found);
        for(int j:batch.found){
            int f=tree[j].leaf;
            bool tri=f<nf;
            int ia=tri?faces[f].a:wires[f-nf][0],ib=tri?faces[f].b:wires[f-nf][1],ic=tri?faces[f].c:ib;
            if(id==ia||id==ib||id==ic||neighbours[f]==id)continue;
            if(!tri&&p.fibre.overlaps(rods[f-nf].fibre))continue;
            Point &a=pts[ia],&b=pts[ib],&c=pts[ic];
            if(!(p.w+a.w+b.w+c.w))continue;
            batch.queries++;
            V w;
            if(tri)w=weights(p.x,a.x,b.x,c.x);
            else{
                float t=parameter(p.x,a.x,b.x);w={1-t,t,0};
            }
            V d=p.x-a.x*w.x-b.x*w.y-c.x*w.z;
            float radius=p.radius+a.radius*w.x+b.radius*w.y+c.radius*w.z;
            V n;
            bool swept=false;
            V before=p.prev-a.prev*w.x-b.prev*w.y-c.prev*w.z;
            if(tri&&incidence[id]){
                if(d.norm2()<sq(radius+reach)
                    ||before.norm2()<sq(radius+reach)||before.dot(d)<=0){
                    select(id,f,w,d);
                }
                continue;
            }
            // Thin rods can strike the triangle interior.
            if(tri&&((d-before).norm2()>sq(.5f*radius)||before.dot(d)<0)){
                V oldN=(b.prev-a.prev).cross(c.prev-a.prev).normal();
                V newN=(b.x-a.x).cross(c.x-a.x).normal();
                float oldD=oldN.dot(p.prev-a.prev),newD=newN.dot(p.x-a.x);
                if(oldD*newD<0){
                    float t=oldD/(oldD-newD);
                    V temp;
                    if(projected(mix(p.prev,p.x,t),mix(a.prev,a.x,t),mix(b.prev,b.x,t),mix(c.prev,c.x,t),
                          mix(oldN,newN,t),temp)){
                        w=temp;
                        n=oldD>0?newN:-newN;
                        swept=true;
                    }
                }
            }
            if(!tri&&before.dot(d)<0){
                V rel=d-before;
                float t=unit(-before.dot(rel)/max(eps,rel.norm2()));
                V close=before+rel*t;
                if(close.norm2()<sq(radius)){
                    n=before.normal();swept=true;
                }
            }
            if(!swept){
                if(d.norm2()>sq(radius+reach))continue;
                n=d.normal(before.normal((b.x-a.x).cross(c.x-a.x).normal({0,1,0})));
            }else{
                batch.sweeps++;
                if(tri)acquired.push_back({f,(b.x-a.x).cross(c.x-a.x).dot(n)>0?1.f:-1.f});
            }
            if(relief)radius=p.extent(-n)+w.x*a.extent(n)+w.y*b.extent(n)+w.z*c.extent(n);
            batch.hits.push_back({id,ia,ib,ic,w,n,radius,sqrtf(p.friction*a.friction),0});
        }
    }
}
// A thin line can slip between cloth vertices, and a free edge can thread
// through a slit. Generate segment pairs at those boundaries, including
// contacts between two guides. Both endpoints take part in the response.
void Solver::edges(int start,int end,Batch &batch){
    int nf=int(faces.size());
    batch.sweeps=0;
    batch.crossings.clear();
    auto &neighbours=batch.neighbours;
    std::fill(neighbours.begin(),neighbours.end(),-1);
    for(int k=start;k<end;++k){
        auto [ia,ib]=boundaries[k];
        const Point &a=pts[ia],&b=pts[ib];
        if(!a.radius&&!b.radius)continue;
        for(int l:skip[ia])neighbours[l]=k;
        for(int l:skip[ib])neighbours[l]=k;
        Box box=span(a.x,b.x);box.add(a.prev+sweepOrigin);box.add(b.prev+sweepOrigin);
        box=box.expand(max(a.radius,b.radius)+reach);
        V u=b.x-a.x;
        float A=u.norm2();
        intervals.find(tree,box,batch.found);
        for(int j:batch.found){
            int f=tree[j].leaf;
            if(f>=nf&&k<int(wires.size())){
                if(f-nf<=k||rods[k].fibre.overlaps(rods[f-nf].fibre))continue;
            }
            if(neighbours[f]==k)continue;
            int ids[4],sides;
            if(f<nf){
                auto &t=faces[f];
                ids[0]=ids[3]=t.a;ids[1]=t.b;ids[2]=t.c;sides=3;
            }else{
                ids[0]=wires[f-nf][0];ids[1]=wires[f-nf][1];sides=1;
            }
            for(int i=0;i<sides;i++){
                int ic=ids[i],id=ids[i+1];
                if(ia==ic||ia==id||ib==ic||ib==id)continue;
                const Point &c=pts[ic],&d=pts[id];
                if(!(a.w+b.w+c.w+d.w))continue;
                V v=d.x-c.x,w=a.x-c.x;
                float B=u.dot(v),C=v.norm2(),D=u.dot(w),E=v.dot(w);
                float denom=A*C-B*B;
                if(denom<1.e-18f)continue;
                float p=(B*E-C*D)/denom,q=(A*E-B*D)/denom;
                if(min(p,q)<0||max(p,q)>1)continue; // ends have their own point contacts
                V delta=w+u*p-v*q;
                V old=mix(a.prev,b.prev,p)-mix(c.prev,d.prev,q);
                float r=a.radius+(b.radius-a.radius)*p+c.radius+(d.radius-c.radius)*q;
                bool crossing=old.dot(delta)<0&&old.norm2()>sq(.35f*r);
                if(delta.norm2()>sq(r+reach)&&!crossing)continue;
                V n=delta.normal(old.normal(u.cross(v).normal()));
                if(crossing){
                    V dir=delta-old;
                    float at=unit(-dir.dot(old)/max(eps,dir.norm2()));
                    if((old+dir*at).norm2()>sq(r)&&delta.norm2()>sq(r))continue;
                    // Only an actual sign change through the ruled
                    // surface may retain a normal against the separation.
                    V oldN=(b.prev-a.prev).cross(d.prev-c.prev);
                    V newN=u.cross(v);
                    if(oldN.dot(old)*newN.dot(delta)<0&&oldN.dot(newN)>0){
                        n=-n;
                        batch.sweeps++;
                    }
                }
                // A perimeter can land on a face of a much coarser mesh.
                // The edge and the adjacent vertex must not apply opposing
                // responses to the same pair of nearly parallel surfaces.
                if(a.component!=c.component){
                    V left=mix(a.smoothed,b.smoothed,p),right=mix(c.smoothed,d.smoothed,q);
                    float alignment=left.dot(right);
                    bool opposing=alignment<0;
                    if(fabsf(alignment)>.05f)for(const auto &s:approach[a.component])if(s.region==c.component&&s.opposing==opposing&&s.sign){
                        V face=(opposing?right-left:right+left).normal(n*s.sign)*s.sign;
                        if(old.dot(face)>-r)n=face;
                        break;
                    }
                }
                if(relief)r=a.extent(-n)*(1-p)+b.extent(-n)*p+c.extent(n)*(1-q)+d.extent(n)*q;
                if(delta.dot(n)>r+reach)continue;
                r=min(r,delta.dot(n)+r*1.75f);
                batch.crossings.push_back({ia,ib,ic,id,p,q,n,r,sqrtf(a.friction*c.friction)});
            }
        }
    }
}
// Convex separation at the beginning of the substep. For a thin moving
// segment the closest feature may be in the interior of a triangle.
// Use the nearest endpoint/face, vertex/axis or edge/axis direction.
// Keep only the facing plane for this substep. Rebuild after sliding.
void Solver::barrier(const Face &f,const Pair &e) {
    V a=e.a-e.deltaA,b=e.b-e.deltaB;
    V axis=b-a;
    const Point &p=pts[f.a],&q=pts[f.b],&r=pts[f.c];
    V v[3]={p.prev-a,q.prev-a,r.prev-a};
    V closest;
    float best=1.e10f;
    auto test=[&](V offset){
        float d=offset.norm2();
        if(d<best){closest=offset;best=d;}
    };
    for(V t:{V{},axis}){
        V w=weights(t,v[0],v[1],v[2]);
        test(v[0]*w.x+v[1]*w.y+v[2]*w.z-t);
    }
    float l2=axis.norm2();
    if(l2>eps)for(int i=0;i<3;i++){
        V w=v[i],u=v[(i+1)%3]-w;
        float k=w.dot(axis);
        test(w-axis*unit(k/l2));
        float d=u.dot(w),g=u.dot(axis),dd=u.norm2();
        float det=dd*l2-g*g;
        if(det<=1.e-18f)continue;
        float s=(g*k-l2*d)/det,t=(dd*k-g*d)/det;
        if(s>0&&s<1&&t>0&&t<1)test(w+u*s-axis*t);
    }
    V travel=e.deltaB-e.deltaA;
    float radius=max(e.ra,e.rb)+max(p.radius,max(q.radius,r.radius));
    float reach2=max((p.x-p.prev-e.deltaA).norm2(),
                   max((q.x-q.prev-e.deltaA).norm2(),(r.x-r.prev-e.deltaA).norm2()));
    if(best>sq(radius+sqrtf(reach2)+travel.length()+reach)||best<eps)return;
    V n=closest.normal();
    V now=e.b-e.a;
    if(l2>eps&&now.norm2()>eps)
        n=Q::between(axis.normal(),now.normal()).rot(n);
    planes.push_back({&f,&e,n,max(e.ra,e.rb+now.dot(n))});
}

// Unilateral. Retain tangential motion and drop this constraint at
// the end of the substep. The next approach may be from the other side.
void Solver::separate(){
    for(const auto &p:planes){
        const Face &f=*p.face;
        const Pair &e=*p.body;
        V n=p.normal;
        for(int i:{f.a,f.b,f.c}){
            Point &q=pts[i];
            if(!q.w)continue;
            float gap=(q.x-e.a).dot(n)-p.height;
            float depth=q.gauge-gap;
            if(depth<=0)continue;
            q.x+=n*depth;
            q.support=n;
            q.supportTravel=mix(e.deltaA,e.deltaB,parameter(q.x,e.a,e.b));
            stats.touches++;
        }
    }
}

// A thin swept obstacle can pass through the interior of a triangle even
// when all its vertices clear the obstacle. Use its end discs against the
// face and its axis against edges; interpolate motion at the actual contact.
void Solver::obstacles(){
    obstacleHits.clear();
    planes.clear();
    const int nf=int(faces.size());
    for(const Pair &e:pairs){
        V axis=e.b-e.a;
        float len=axis.norm2();
        // Points suffice if a full element cannot fit across the diameter.
        // The extra edge test matters most on sparse and narrow contacts.
        if(min(e.ra,e.rb)>2*longest)continue;
        Box bounds=span(e.a,e.b);
        bounds.add(e.a-e.deltaA+sweepOrigin);bounds.add(e.b-e.deltaB+sweepOrigin);
        intervals.find(tree,bounds.expand(max(e.ra,e.rb)),solidFaces);
        for(int j:solidFaces){
            auto &node=tree[j];
            int f=node.leaf;
            const bool tri=f<nf;
            int ids[3]={tri?faces[f].a:wires[f-nf][0],tri?faces[f].b:wires[f-nf][1],tri?faces[f].c:wires[f-nf][1]};
            const auto &a=pts[ids[0]],&b=pts[ids[1]],&c=pts[ids[2]];
            if(!(a.w+b.w+c.w))continue;
            float l2=max((b.x-a.x).norm2(),max((c.x-b.x).norm2(),(a.x-c.x).norm2()));
            if(l2<sq(.55f*min(e.ra,e.rb)))continue;
            // If the full diameter fits inside one edge, point contacts
            // can miss the interior. Carry a separating plane through
            // subsequent projections, preserving only the core thickness.
            if(tri&&l2>4.f*sq(max(e.ra,e.rb)))barrier(faces[f],e);
            auto add=[&](V w,float s){
                V pos=e.a+axis*s;
                V delta=a.x*w.x+b.x*w.y+c.x*w.z-pos;
                float radius=e.ra+(e.rb-e.ra)*s;
                float contact=radius+a.radius*w.x+b.radius*w.y+c.radius*w.z;
                V translation=mix(e.deltaA,e.deltaB,s);
                V before=a.prev*w.x+b.prev*w.y+c.prev*w.z-pos+translation;
                V n;
                if(before.dot(delta)<0){
                    V dir=delta-before;
                    float t=unit(-before.dot(dir)/max(eps,dir.norm2()));
                    if((before+dir*t).norm2()>sq(contact))return;
                    n=before.normal();
                    stats.sweeps++;
                }else{
                    if(delta.norm2()>sq(contact+reach))return;
                    n=delta.normal(before.normal());
                }
                radius+=a.extent(-n)*w.x+b.extent(-n)*w.y+c.extent(-n)*w.z;
                obstacleHits.push_back({ids[0],ids[1],ids[2],w,pos,translation,n,radius,sqrtf(a.friction*e.mu)});
            };
            if(tri){
                for(int k=0;k<(len<eps?1:2);++k){
                    V p=k?e.b:e.a;
                    float r=(k?e.rb:e.ra)+reach;
                    if(!span(p,p-(k?e.deltaB:e.deltaA)+sweepOrigin).expand(r).overlaps(node.box))continue;
                    V w=weights(p,a.x,b.x,c.x);
                    if(max(w.x,max(w.y,w.z))<.9999f)add(w,float(k));
                }
            }else if(curveCaps){
                // A capsule tip can press the middle of a guide even
                // when the line and the capsule axis do not intersect.
                for(int k=0;k<(len<eps?1:2);++k){
                    float t=parameter(k?e.b:e.a,a.x,b.x);
                    if(t>0&&t<1)add({1-t,t,0},float(k));
                }
            }
            if(len<eps)continue;
            for(int k=0;k<(tri?3:1);++k){
                int ia=ids[k],ib=ids[(k+1)%3];
                V u=pts[ib].x-pts[ia].x,w=pts[ia].x-e.a;
                float A=u.norm2(),B=u.dot(axis),D=u.dot(w),E=axis.dot(w),denom=A*len-B*B;
                if(denom<1.e-18f)continue;
                float p=(B*E-len*D)/denom,q=(A*E-B*D)/denom;
                if(p<=0||p>=1||q<=0||q>=1)continue;
                add(k==0?V{1-p,p,0}:(k==1?V{0,1-p,p}:V{p,0,1-p}),q);
            }
        }
    }
}
// The contact envelope includes the relief of pleats on the display
// surface. That relief packs down under pressure. A soft outer layer
// acts in series with its neighbour until the two woven cores meet.
// Keep one unilateral XPBD multiplier per contact within a substep.
static float separation(float depth, float loft, float inverse, float alpha, float &load){
    if(alpha<=0 || loft<=0)return depth;
    float elastic=max(0.f,depth-alpha*load)*inverse/(inverse+alpha);
    float push=max(depth-loft,elastic);
    load+=push/inverse;
    return push;
}
void Solver::respond_contact(float k){
    if(contacts)for(auto &z:hits){
        auto &p=pts[z.i],&a=pts[z.a],&b=pts[z.b],&c=pts[z.c];
        V n=z.n,w=z.weights;
        V d=p.x-a.x*w.x-b.x*w.y-c.x*w.z;
        float depth=z.clearance-n.dot(d);
        if(depth<=0)continue;
        float mp=p.mobile(n),ma=a.mobile(-n),mb=b.mobile(-n),mc=c.mobile(-n);
        float invMass=mp+ma*w.x*w.x+mb*w.y*w.y+mc*w.z*w.z;
        if(invMass<eps)continue;
        // If the closest point is nearly kinematic, the true inverse
        // mass tends to zero quadratically. Permit local compression
        // rather than levering a distant free corner through a pin.
        invMass=max(invMass,max(ma*w.x,max(mb*w.y,mc*w.z)));
        float core=p.gauge+a.gauge*w.x+b.gauge*w.y+c.gauge*w.z;
        float pad=z.clearance-core;
        float series=p.crush+a.crush*w.x+b.crush*w.y+c.crush*w.z;
        depth=separation(depth,pad,invMass,k*pad*.5f*series,z.load);
        if(depth<=0)continue;
        V movement=d-(p.prev-a.prev*w.x-b.prev*w.y-c.prev*w.z);
        V corr=(n*depth-shear(movement,n,z.mu,depth))/invMass;
        p.x+=corr*mp;a.x-=corr*(ma*w.x);b.x-=corr*(mb*w.y);c.x-=corr*(mc*w.z);
        z.pressed=true;
        stats.slides++;
    }
    if(contacts)for(EdgeHit &z:crossings){
        Point &a=pts[z.a],&b=pts[z.b],&c=pts[z.c],&d=pts[z.d];
        V delta=mix(a.x,b.x,z.u)-mix(c.x,d.x,z.v);
        float depth=z.radius-z.n.dot(delta);
        if(depth<=0)continue;
        float ma=a.mobile(z.n),mb=b.mobile(z.n),mc=c.mobile(-z.n),md=d.mobile(-z.n);
        float sum=ma*sq(1-z.u)+mb*sq(z.u)+mc*sq(1-z.v)+md*sq(z.v);
        if(sum<eps)continue;
        sum=max(sum,max(max(ma*(1-z.u),mb*z.u),max(mc*(1-z.v),md*z.v)));
        float core=a.gauge*(1-z.u)+b.gauge*z.u+c.gauge*(1-z.v)+d.gauge*z.v;
        float pad=z.radius-core;
        float series=a.crush*(1-z.u)+b.crush*z.u+c.crush*(1-z.v)+d.crush*z.v;
        depth=separation(depth,pad,sum,k*pad*.5f*series,z.load);
        if(depth<=0)continue;
        V rel=delta-mix(a.prev,b.prev,z.u)+mix(c.prev,d.prev,z.v);
        V corr=(z.n*depth-shear(rel,z.n,z.mu,depth))/sum;
        a.x+=corr*((1-z.u)*ma);b.x+=corr*(z.u*mb);
        c.x-=corr*((1-z.v)*mc);d.x-=corr*(z.v*md);
        z.pressed=true;
        stats.slides++;
    }
}

// Inelastic contacts (Bridson et al., 2002, §7.2). Remove a separating
// kick created by positional depenetration. Keep motion already leaving
// the surface, tangential motion, and the free flight of an unloaded edge.
// Distribute the impulse at the same material coordinates as the load.
void Solver::inelastic(float h){
    auto apply=[](Point &a,Point &b,Point &c,Point &d,float u,float v,float w,float t,V n){
        V in=a.incident*u+b.incident*v+c.incident*w+d.incident*t;
        V out=a.v*u+b.v*v+c.v*w+d.v*t;
        float current=out.dot(n);
        float excess=current-std::clamp(current,0.f,max(0.f,in.dot(n)));
        float inv=a.w*u*u+b.w*v*v+c.w*w*w+d.w*t*t;
        inv=max(inv,max(max(a.w*fabsf(u),b.w*fabsf(v)),max(c.w*fabsf(w),d.w*fabsf(t))));
        if(inv>eps){
            V j=n*(excess/inv);
            a.v-=j*(u*a.w);b.v-=j*(v*b.w);c.v-=j*(w*c.w);d.v-=j*(t*d.w);
        }
    };
    for(const auto &z:hits)if(z.pressed)
        apply(pts[z.i],pts[z.a],pts[z.b],pts[z.c],1,-z.weights.x,-z.weights.y,-z.weights.z,z.n);
    for(const auto &z:crossings)if(z.pressed)
        apply(pts[z.a],pts[z.b],pts[z.c],pts[z.d],1-z.u,z.u,z.v-1,-z.v,z.n);
    for(auto &p:pts)if(p.w&&p.support.norm2()>eps){
        V u=p.supportTravel/h;
        float leaving=max(0.f,(p.incident-u).dot(p.support));
        float current=(p.v-u).dot(p.support);
        p.v-=p.support*(current-std::clamp(current,0.f,leaving));
    }
}
void Solver::constrain(float h,bool lastPass){
    float k=1/(h*h);
    respond_contact(k);
    for(const auto &z:obstacleHits){
        Point &a=pts[z.a],&b=pts[z.b],&c=pts[z.c];
        V w=z.w;
        V p=a.x*w.x+b.x*w.y+c.x*w.z;
        float depth=z.radius-(p-z.position).dot(z.n);
        if(depth<=0)continue;
        V travel=p-a.prev*w.x-b.prev*w.y-c.prev*w.z-z.translation;
        float inv=max(a.w*sq(w.x)+b.w*sq(w.y)+c.w*sq(w.z),max(a.w*w.x,max(b.w*w.y,c.w*w.z)));
        if(inv<=eps)continue;
        V delta=(z.n*depth-shear(travel,z.n,z.friction,depth))/inv;
        a.x+=delta*(a.w*w.x);b.x+=delta*(b.w*w.y);c.x+=delta*(c.w*w.z);
        stats.touches++;
    }
    predict(false);
    separate();
    if(lastPass){
        intersections();
        for(int i=0;i<2;i++){
            respond_contact(k);
            predict(false);
        }
    }
}
// Store only bodies overlapping the swept point and an extra broadphase
// margin. If a material correction leaves that box, query again immediately.
// The margin does not take part in any contact distance.
void Solver::predict(bool first){
    if(first)solids.clear();
    for(int id=0;id<int(pts.size());++id){
        Point &p=pts[id];
        if(!p.w)continue;
        if(first)p.support={};
        auto &cell=ranges[id];
        if(first||!cell.domain.overlaps(Box{p.x,p.x})){
            cell.domain=span(p.prev,p.x).expand(max(reach,.012f));
            const Box bounds=cell.domain.expand(p.radius);
            cell.start=int(solids.size());
            for(int j=0;j<int(solidBounds.size());j++)
                if(bounds.overlaps(solidBounds[j]))solids.push_back(j);
            cell.end=int(solids.size());
        }
        for(int link=cell.start;link<cell.end;link++){
            const Pair &e=pairs[solids[link]];
            if(!span(p.prev,p.x).expand(p.radius).overlaps(e.box))continue;
            V axis=e.b-e.a;
            float rDiff=e.rb-e.ra;
            float t=unit(((p.x-e.a).dot(axis)+rDiff*(e.ra+p.radius))/max(eps,axis.norm2()-sq(rDiff)));
            V delta=p.x-(e.a+axis*t);
            float radius=e.ra+rDiff*t+p.radius;
            V body=mix(e.deltaA,e.deltaB,t);
            V rel=p.x-p.prev-body;
            V n;
            float depth=0;
            if(first&&rel.norm2()>sq(radius*.65f)){
                // Conservative advancement for a translating/rotating segment.
                // Endpoint displacements bound speed anywhere on the segment.
                V da=p.x-p.prev-e.deltaA,db=p.x-p.prev-e.deltaB;
                float speed=max(da.length(),db.length());
                float at=0;
                for(int q=0;q<12&&at<1&&speed>eps;q++){
                    V u=p.prev-e.a+e.deltaA+da*at;
                    V v=axis+(e.deltaA-e.deltaB)*(1-at);
                    float s=unit((u.dot(v)+rDiff*(e.ra+p.radius))/max(eps,v.norm2()-sq(rDiff)));
                    V offset=u-v*s;
                    float minR=e.ra+p.extent(-offset.normal())+rDiff*s;
                    float dist=offset.length();
                    if(dist<=minR+1.e-5f){
                        n=offset.normal(-mix(da,db,s).normal({0,1,0}));
                        float need=minR-(p.x-e.a-axis*s).dot(n);
                        if(need>0){
                            rel=mix(da,db,s);depth=need;stats.sweeps++;
                        }
                        break;
                    }
                    at+=(dist-minR)/speed;
                }
            }
            if(depth<=0){
                float r2=delta.norm2();
                if(r2>=radius*radius)continue;
                n=delta.normal((delta-rel).normal(perp(axis)));
                depth=radius-sqrtf(r2)-p.radius+p.extent(-n);
                if(depth<=0)continue;
            }
            p.support=n;
            p.supportTravel=body;
            p.x+=n*depth-shear(rel,n,sqrtf(p.friction*e.mu),depth);
            stats.maxDepth=max(stats.maxDepth,depth);
            stats.touches++;
        }
        V n=sub.planeNormal;
        if(n.norm2()>.5f){
            float depth=sub.planeHeight+p.extent(-n)-p.x.dot(n);
            if(depth>0){
                p.x+=n*depth-shear(p.x-p.prev-groundTravel,n,p.friction,depth);
                p.support=n;p.supportTravel=groundTravel;
            }
        }
    }
}
}
