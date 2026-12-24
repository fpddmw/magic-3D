#pragma once
// Included by bearing.hpp. Reduce only resolved branches. Along a plain
// continuous limb we retain the exact finite slices, including cut crystal
// polygons. A layer with a void can carry several independent resultants.
namespace matter {
using Link=std::pair<int,int>;
static Wrench plus_wrench(Wrench a,Wrench b,float scale=1.f){
    return {a.linear+b.linear*scale,a.moment+b.moment*scale};
}

// Six compliance coordinates about the *same* centre. These are virtual
// displacements used in the balance equation only. No poses are integrated.
struct Ligament {
    int left,right;
    CrossSection section;
    vector<Link> links;
    Wrench flow;
    Vec axis,arm;
    float height=0,span=0,aa=0,bb=0,ab=0;
    explicit Ligament(int l,int r,Vec n):left(l),right(r),section(n),axis(n){}
    void measure(const Domain& d,const Island& g,float station,float length){
        auto& p=d.par;
        span=length;
        std::unordered_map<int,int> degree;
        float sum=0;
        for(auto [i,j]:links)if(!d.a[i].facet&&!d.a[j].facet){
            degree[i]++;degree[j]++;
        }
        // One quadrature weight per footprint, shared by all incident
        // contacts. Counting the area for every neighbour overstates the
        // capacity of a dense sample relative to a coarse one.
        for(auto [i,j]:links){
            auto& a=d.a[i];auto& b=d.a[j];
            Patch face;
            if(a.facet||b.facet){
                bool ok=false;
                if(a.facet&&b.facet)ok=shared_face(a,d.facets[a.facet-1],b,d.facets[b.facet-1],face);
                else {
                    auto& f=a.facet?a:b;
                    ok=film_section(f,d.facets[f.facet-1],a.facet?b:a,p,face);
                }
                if(!ok)continue;
                section.polygon(face.rim,g.p);
                sum+=face.area*axis.dot(face.point-g.p);
                continue;
            }
            for(int k:{i,j}){
                auto& c=d.a[k];
                Vec r=c.p-g.p;
                float s=std::abs(axis.dot(r)-station);
                float half=std::max(.51f*p.h,.5f*(extent_in(d,c,axis)+extent_in(d,c,-axis)));
                float width=std::min(p.h,std::max(0.f,half+.5f*p.h-s));
                float area=p.volume(c)*width/(2*half*p.h*degree[k]);
                if(area<=0)continue;
                area*=1-.62f*c.damage;
                section.sample(r,area,std::sqrt(area/pi));
                sum+=area*station;
            }
        }
        double a=std::max(1.e-12,section.area);
        height=sum/a;
        arm=axis*height+section.u*float(section.sx/a)+section.v*float(section.sy/a);
        double floor=a*sq(p.h)*.03;
        aa=std::max(floor,section.xx-sq(float(section.sx))/a);
        bb=std::max(floor,section.yy-sq(float(section.sy))/a);
        ab=std::clamp(float(section.xy-section.sx*section.sy/a),-.995f*std::sqrt(aa*bb),.995f*std::sqrt(aa*bb));
    }
    Wrench compliance(Wrench w)const{
        Vec f=w.linear,m=w.moment-arm.cross(f);
        float x=m.dot(section.u),y=m.dot(section.v);
        float det=aa*bb-ab*ab;
        Vec rot=section.u*((aa*x+ab*y)/det)+section.v*((bb*y+ab*x)/det)
            +axis*(2.6f*axis.dot(m)/(aa+bb));
        Vec shift=(f*2.6f-axis*(1.6f*f.dot(axis)))/float(section.area);
        return {(shift+arm.cross(rot))*span,rot*span};
    }
};

// A spanning tree carries the exact external resultant of each branch.
// A redundant path adds one six-dimensional loop, not six DOFs per grain.
// Minimise the sum of elastic work around each loop without violating
// force or torque balance, including when one route is thinner or longer.
struct LoadLoop {
    vector<Link> loop; // (edge, orientation)
    double l[6][6]={};
    Wrench response(const vector<Ligament>& net,Wrench delta,bool residual)const{
        Wrench sum;
        for(auto [i,sign]:loop){
            const auto& edge=net[i];
            auto w=edge.compliance(residual?edge.flow:delta);
            sum=plus_wrench(sum,w,residual?sign:1);
        }
        return sum;
    }
    bool factor(const vector<Ligament>& net){
        for(int j=0;j<6;j++){
            Wrench q;
            (j<3?q.linear:q.moment)=axial(j%3);
            auto v=response(net,q,false);
            for(int i=j;i<6;i++){
                double a=coord(i<3?v.linear:v.moment,i%3);
                for(int k=0;k<j;k++)a-=l[i][k]*l[j][k];
                if(i==j){
                    if(!(a>0))return false;
                    l[i][j]=std::sqrt(a);
                }else l[i][j]=a/l[j][j];
            }
        }
        return true;
    }
    void relax(vector<Ligament>& net)const{
        Wrench r=response(net,{},true),delta;
        double x[6];
        for(int i=0;i<6;i++){
            x[i]=-coord(i<3?r.linear:r.moment,i%3);
            for(int j=0;j<i;j++)x[i]-=l[i][j]*x[j];
            x[i]/=l[i][i];
        }
        for(int i=5;i>=0;i--){
            for(int j=i+1;j<6;j++)x[i]-=l[j][i]*x[j];
            x[i]/=l[i][i];
            (i<3?delta.linear:delta.moment)+=axial(i%3)*float(x[i]);
        }
        for(auto [i,sign]:loop)net[i].flow=plus_wrench(net[i].flow,delta,sign);
    }
};

static bool balance_routes(vector<Ligament>& net,vector<Wrench>& loads){
    int count=int(loads.size());
    vector<vector<Link>> adjacency(count);
    for(int i=0;i<int(net.size());++i){
        auto& e=net[i];
        adjacency[e.left].emplace_back(e.right,i);
        adjacency[e.right].emplace_back(e.left,i);
    }
    vector<int> order{0},parent(count,-1),via(count,-1),depth(count);
    parent[0]=0;
    for(size_t j=0;j<order.size();j++){
        int k=order[j];
        for(auto [v,i]:adjacency[k])if(parent[v]<0){
            parent[v]=k;via[v]=i;depth[v]=depth[k]+1;
            order.push_back(v);
        }
    }
    if(int(order.size())!=count)return false;
    for(int j=count-1;j>0;--j){
        int k=order[j];
        auto& edge=net[via[k]];
        edge.flow=plus_wrench({},loads[k],edge.left==k?1:-1);
        loads[parent[k]]=plus_wrench(loads[parent[k]],loads[k]);
    }
    vector<LoadLoop> loops;
    for(int i=0;i<int(net.size());++i){
        int a=net[i].left,b=net[i].right;
        if(via[a]==i||via[b]==i)continue;
        auto& path=loops.emplace_back();
        path.loop.emplace_back(i,1);
        while(a!=b){
            bool up=depth[b]>=depth[a];
            int& v=up?b:a;
            int sign=net[via[v]].left==v?1:-1;
            path.loop.emplace_back(via[v],up?sign:-sign);
            v=parent[v];
        }
        if(!path.factor(net))return false;
    }
    for(int pass=0;pass<(loops.size()==1?1:8);++pass)for(auto& path:loops)path.relax(net);
    return true;
}

struct LoadPaths {
    vector<vector<Link>> contacts;
    vector<int> bands,parent;
    explicit LoadPaths(Structure& world){
        Domain& d=world.d;
        if(d.a.empty())return;
        contacts.resize(d.a.size());
        bands.resize(d.a.size());
        parent.resize(d.a.size());
        // Dry contacts between adjacent but detached bodies are collected
        // separately. They can compress, never form parallel tensile links.
        auto join=[&](int i,int j){contacts[d.a[i].body-1].emplace_back(i,j);};
        if(!world.links.empty()){
            for(auto [i,j]:world.links)join(i,j);
        }else material_connections(d,[&](int i,int j){return d.a[i].body==d.a[j].body;},join);
    }
    int root(int i){
        while(parent[i]!=i){parent[i]=parent[parent[i]];i=parent[i];}
        return i;
    }
    // Return the stations occupied by distinct paths, so the straight
    // beam solver does not also load the air between them.
    struct Coverage {
        float lo=0,width=0;
        uint32_t mask=0;
        bool split(float s)const{
            return mask&&(mask&(1u<<std::clamp(int((s-lo)/width),0,30)));
        }
    };
    Coverage resolve(Structure& world,const Island& g,Vec n,const vector<Wrench>& free,SectionTest& best){
        auto& d=world.d;
        int id=d.a[g.anchor].body-1;
        auto& bonds=contacts[id];
        if(bonds.empty())return {};
        float lo=1.e10f,hi=-lo,h=d.par.h;
        for(int k:g.members){
            float s=(d.a[k].p-g.p).dot(n);
            lo=std::min(lo,s);hi=std::max(hi,s);
        }
        int count=std::min(20,int((hi-lo)/(3.15f*h)));
        if(count<2)return {};
        float width=(hi-lo)/count;
        for(int k:g.members){
            bands[k]=std::clamp(int(((d.a[k].p-g.p).dot(n)-lo)/width),0,count-1);
            parent[k]=k;
        }
        for(auto [i,j]:bonds)if(bands[i]==bands[j]){
            int a=root(i),b=root(j);
            if(a!=b)parent[std::max(a,b)]=std::min(a,b);
        }
        int nodes=0;
        for(int k:g.members)nodes+=parent[k]==k;
        if(nodes<=count)return {};
        vector<int> index(d.a.size(),-1),slab;
        vector<Wrench> loads(nodes);
        vector<int64_t> mass(nodes);
        for(int k:g.members){
            auto& key=index[root(k)];
            if(key<0){key=int(slab.size());slab.push_back(bands[k]);}
            index[k]=key;
            loads[key]=plus_wrench(loads[key],free[k]);
            mass[key]+=d.a[k].mg;
        }
        for(auto& hit:world.actions[id])loads[index[hit.cell]].add(hit.impulse,hit.point-g.p);
        int hits[20]={};
        Coverage coverage{lo,width,0};
        for(int i=0;i<nodes;++i)if(mass[i]>.0025*g.mg&&++hits[slab[i]]>1)coverage.mask|=1u<<slab[i];
        if(!coverage.mask)return {};
        std::map<Link,int> groups;
        vector<Ligament> net;
        for(auto [i,j]:bonds){
            if(bands[i]==bands[j])continue;
            if(bands[i]>bands[j])std::swap(i,j);
            auto group=std::make_pair(index[i],index[j]);
            auto [it,created]=groups.emplace(group,int(net.size()));
            if(created)net.emplace_back(group.first,group.second,n);
            net[it->second].links.emplace_back(i,j);
        }
        for(auto& e:net){
            float length=(slab[e.right]-slab[e.left])*width;
            e.measure(d,g,lo+(slab[e.left]+.5f)*width+.5f*length,length);
            if(e.section.area<1.e-12)return {};
        }
        if(!balance_routes(net,loads))return {};
        for(auto& e:net){
            if(hits[slab[e.left]]<2&&hits[slab[e.right]]<2)continue;
            if(std::min(mass[e.left],mass[e.right])<.0025*g.mg)continue;
            auto trial=e.section.resolve(world,g.p,n,e.height,e.flow,h);
            if(trial.ratio<=best.ratio)continue;
            trial.links=std::move(e.links);
            for(auto [i,j]:trial.links){trial.boundary.push_back(i);trial.boundary.push_back(j);}
            trial.sort_boundary();
            best=std::move(trial);
        }
        return coverage;
    }
};
}
