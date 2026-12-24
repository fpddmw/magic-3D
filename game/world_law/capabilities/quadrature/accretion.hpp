#pragma once
#include "deposition.hpp"
#include <unordered_map>

namespace matter {
// Integrate the mouth once. Each column may continue a layer or give a
// share to a local nucleation site. Their sum never exceeds the one offer.
struct Column {
    Vec q,bearing;
    Landing surface;
    int head=-1;
    uint32_t key=0;
    float area=0,weight=0,oriented=0;
    bool contact_layer=false;
    double share=0;
    int64_t accepted_offer=0;
};
// Smooth spatial differences in uptake. Measured in the substrate chart,
// not periodic along the mouth and not resampled as the frame advances.
static float local_variation(float x,float z,unsigned seed){
    int i=int(std::floor(x)),j=int(std::floor(z));
    float u=fade(0,1,x-i),v=fade(0,1,z-j);
    auto sample=[&](unsigned a,unsigned b){
        return variation(a*73856093u ^ b*19349663u,seed);
    };
    return ((1-u)*sample(i,j)+u*sample(i+1,j))*(1-v)
          +((1-u)*sample(i,j+1)+u*sample(i+1,j+1))*v;
}
static Landing exposed(const Domain& d,const Flux& source,Vec q,Vec dir,float reach){
    // A new mouth must meet actual matter near the authorised socket. A
    // continuation may only traverse touching intervals of the same island.
    vector<Interval> hits;
    int first=-1;
    float gap=reach;
    for(int j=0;j<int(d.a.size());j++){
        const Cell& c=d.a[j];
        if(!c.solid())continue;
        Interval t;
        if(!occupied_ray(d,j,q,dir,t)||t.high< -reach)continue;
        float close=std::max({0.f,t.low,-t.high});
        if(close<gap){gap=close;first=int(hits.size());}
        hits.push_back(t);
    }
    if(first<0){
        if(!source.needs_host&&dir.y>0&&std::abs(q.y-d.par.bed)<reach)
            return {{q.x,d.par.bed,q.z},{0,1,0},true};
        return {q,dir};
    }
    Interval end=connected_top(d,hits[first],hits);
    return {q+dir*end.high,end.outward,true,end.owner};
}
// Resolve all lanes against the same receiving surface, after directional
// uptake but before any of the ordinary columns advances. A covered mouth
// resumes at the new exterior. An open gap instead limits this increment.
static void resolve_skin(Domain& d,Column& col,const vector<int>& facets){
    auto& root=col.surface;
    Vec p=root.p,n=col.bearing;
    const float tolerance=std::max(weld_epsilon,.025f*d.par.h);
    float highest=tolerance;
    for(int i:facets){
        if(root.parent==i)continue;
        Interval t;
        if(!occupied_ray(d,i,p,n,t)||t.low>tolerance||t.high<=highest)continue;
        highest=t.high;
        root={p+n*t.high,t.outward,true,i};
    }
    if(highest>tolerance&&col.head>=0&&col.oriented<.999999f){
        d.a[col.head].feed_key=0;
        col.head=-1;
    }
}
// Two nearby projections on opposite detached faces do not share
// a collector. A common receiving bed is a continuous source domain.
static bool share_substrate(const Domain& d,const Landing& x,const Landing& y){
    if(x.parent==y.parent)return x.supported==y.supported;
    if(x.parent<0||y.parent<0)return false;
    const auto& a=d.a[x.parent];const auto& b=d.a[y.parent];
    return d.same_surface(a,b);
}
// Redistribute only within a resolved neighbourhood. A grazing face has
// more surface per projected area and receives a thinner coat. Valleys
// accept a greater share of the adjacent supply. No existing mass moves.
static void spread(const Domain& d,vector<Column>& columns,int nu,int nv,float h,float wetting,bool bed){
    vector<int> address(nu*nv,-1);
    for(int i=0;i<int(columns.size());i++)address[columns[i].key-1]=i;
    vector<double> transfer(columns.size());
    for(auto& c:columns)c.share=c.weight*(1-c.oriented);
    float spread=sat(wetting/(2+wetting));
    for(int i=0;i<int(columns.size());i++){
        Column& c=columns[i];
        if(c.share<=0)continue;
        int x=(c.key-1)%nu,z=(c.key-1)/nu;
        double sum=0,area[9]={};
        int other[9],count=0;
        for(int iz=std::max(0,z-1);iz<=std::min(nv-1,z+1);++iz){
            for(int ix=std::max(0,x-1);ix<=std::min(nu-1,x+1);++ix){
                int j=address[ix+iz*nu];
                if(j<0||columns[j].share<=0)continue;
                auto& to=columns[j];
                if(!bed&&i!=j&&!share_substrate(d,c.surface,to.surface))continue;
                float rise=(to.surface.p-c.surface.p).dot(c.bearing)/h;
                float incidence=sat(to.surface.normal.dot(to.bearing));
                double weight=(.09f+.91f*incidence)*std::exp(-std::clamp(rise*spread,-3.f,3.f));
                weight*=i==j?3.f:1.f;
                sum+=weight;area[count]=weight;other[count++]=j;
            }
        }
        if(sum>0)for(int j=0;j<count;j++)transfer[other[j]]+=area[j]/sum*c.share;
    }
    for(int i=0;i<int(columns.size());i++)columns[i].share=transfer[i];
}
static void fit_offer(Domain& d,Column& col,const vector<int>& facets,float grid_width,int row){
    auto& root=col.surface;
    auto& par=d.par;
    const float tolerance=std::max(weld_epsilon,.025f*par.h);
    Vec p=root.p,n=col.bearing;
    if(col.head>=0)col.area=d.a[col.head].area;
    double mg_per_m=1.e6*par.solid_rho*col.area;
    float depth=col.accepted_offer/mg_per_m;
    float gap=depth+tolerance;
    auto clip=[&](int i){
        auto& c=d.a[i];
        if(i==root.parent||!c.solid())return;
        Interval t;
        if(!occupied_ray(d,i,p,n,t)||t.high<=tolerance||t.low>gap)return;
        // Tangent discs overlap laterally in a continuous skin. Only
        // an obstructing exterior ahead of the advancing plane can stop it.
        if(!c.facet&&std::abs(n.dot(c.normal))>.7f){
            if(t.low< -tolerance)return;
            if(c.serial==unsigned(row)&&(c.p-p).cross(n).norm2()>sq(.56f*par.h))return;
        }
        gap=std::min(gap,std::max(0.f,t.low));
    };
    for(int i:facets)clip(i);
    for(float u=0;u<gap;u+=grid_width*.5f){
        d.grid.nearby(p+n*u,grid_width,[&](int i){
            if(!d.a[i].facet)clip(i);
        });
    }
    if(gap<depth)col.accepted_offer=int64_t(std::floor(mg_per_m*gap));
}
static float permitted_depth(const Domain& d,const Flux& f,Vec p,Vec n,float request){
    // A physical obstacle closes the mouth only where it actually cuts
    // the proposed increment. Removing it cannot release stored credit.
    if(p.y<d.par.bed-.0001f||f.limit.clearance(p)<-.00001f)return 0;
    if(n.y<0)request=std::min(request,(p.y-d.par.bed)/-n.y);
    for(auto& box:f.blocks){
        float start=0,end=request;
        auto axis=[&](float x,float v,float a,float b){
            if(std::abs(v)<1.e-7f){if(x<a||x>b)end=-1;return;}
            float ta=(a-x)/v,tb=(b-x)/v;
            start=std::max(start,std::min(ta,tb));end=std::min(end,std::max(ta,tb));
        };
        axis(p.x,n.x,box.min.x,box.max.x);
        axis(p.y,n.y,box.min.y,box.max.y);
        axis(p.z,n.z,box.min.z,box.max.z);
        if(start<end)request=start;
    }
    if(f.limit.clearance(p+n*request)<0){
        float low=0;
        for(int j=0;j<15;j++){
            float x=(request+low)*.5f;
            if(f.limit.contains(p+n*x))low=x;
            else request=x;
        }
        request=low;
    }
    return std::max(0.f,request);
}
// Advance a finite coat along a weakly varying local direction. Bound
// the accumulated lateral drift in the socket's material coordinates.
// Adjacent columns share the same slow variation. A single tilt is kept
// for a layer's lifetime so additions cannot distort its inner surface.
static Vec layer_axis(const Params& par,const Flux& f,const Column& col,Vec p){
    Basis frame=tangent_basis(col.bearing,f.frame.x);
    Vec pos=frame.local(col.q-f.p);
    Vec step=frame.local(p-col.q);
    float w=std::max(f.coherence,par.h*2.2f);
    float d=(step.y+par.h)/w;
    float u=pos.x/(2.31f*w),v=pos.z/(2.31f*w);
    float growth=fade(0.f,1.8f,d);
    float mobility=std::min(.67f,.78f*f.variation/(1.f+f.wetting*.11f));
    float x=local_variation(.56f*v+.26f*u,d*.8f-.26f*v,94)
        +.42f*local_variation(v*1.51f,d*1.13f+.17f*u,95);
    float z=local_variation(.83f*u-.34f*v,d*.82f+.28f*u,93)
        +.39f*local_variation(u*1.77f,d*1.11f-.25f*v,96);
    Vec rest=Vec{x,0,z}*(mobility*growth*par.h);
    Vec correction=(rest-Vec{step.x,0,step.z}).limit(par.h*.32f);
    Vec offset=frame.world(correction);
    Vec gravity=par.gravity-col.bearing*par.gravity.dot(col.bearing);
    // On a wet surface gravity levels vertical differences before a
    // deposit sets. Keep the cross-slope variation on the free side.
    float level=sat(gravity.length()*.13f)*sat(f.wetting*.28f);
    offset-=gravity.unit()*(level*offset.dot(gravity.unit()));
    return (col.bearing+offset/par.h).unit();
}


// Each full thickness leaves its own material chart behind. Increasing
// depth at the tip shifts only its mass centre, preserving the inner face.
// The same finite patches are already used by cooling, erosion, contact,
// rigid connectivity and the volume renderer.
static int64_t thicken(Domain& d,const Flux& f,Column& col,int row,int64_t offer,Vec v){
    auto& a=d.a;const auto& par=d.par;
    auto root=col.surface;
    // A surface normal is local. It cannot launch an indefinitely long
    // spoke away from the supply. Conform the first coat to that normal
    // and return successive layers to the incident cross-section.
    Vec n=col.head>=0?root.normal:(root.normal+col.bearing).unit();
    if(n.dot(col.bearing)<.5f)n=col.bearing;
    float area=col.head>=0?a[col.head].area:col.area;
    if(area<=0)return 0;
    int64_t accepted=0;
    double rate=1.e6*par.solid_rho*area;
    int64_t capacity=std::max<int64_t>(1,std::llround(rate*par.h));
    while(offer>0){
        int head=col.head;
        bool append=head<0||a[head].mg>=capacity||a[head].damage>0;
        if(append&&a.size()>=point_limit)break;
        int64_t prior=append?0:a[head].mg;
        int64_t paid=std::min(offer,capacity-prior);
        if(append&&head>=0)n=layer_axis(par,f,col,root.p);
        float depth=paid/rate;
        float free=permitted_depth(d,f,root.p,n,depth);
        if(free<depth)paid=std::min<int64_t>(paid,std::floor(free*rate));
        if(paid<1)break;
        depth=paid/rate;
        Vec added=root.p+n*(.5f*depth);
        if(append){
            if(head>=0){
                a[head].feed_key=0;
            }
            Cell c;
            c.serial=row;c.area=area;c.normal=c.chart_normal=n;
            c.tangent=tangent_basis(n,f.frame.x).x;
            c.uid=d.next_id++;
            c.feed_base=head>=0?a[head].feed_base:c.uid;
            c.feed_key=col.key;c.feed_origin=col.q;c.feed_axis=-f.frame.z;
            c.p=c.rest=added;c.v=v;
            c.strain=sat(.055f+.2f*(1-n.dot(-f.frame.z)));
            col.head=int(a.size());
            a.push_back(c);
        }
        Cell& c=a[col.head];
        float w=float(paid)/float(prior+paid);
        Vec diff=added-c.p;
        c.angular=c.angular*(1-w)+diff.cross(v-c.v)*(w*(1-w));
        c.p+=diff*w;c.v+=(v-c.v)*w;
        c.rest+=c.chart_normal*(prior?.5f*depth:0.f);
        c.delay*=1.f-w;
        c.mg+=paid;c.energy-=paid*par.latent;
        if(c.body)c.cap_plus+=depth;
        root.p+=n*depth;
        accepted+=paid;offer-=paid;
        if(paid<capacity-prior)break;
    }
    return accepted;
}

static int64_t advance_grain(Domain& d,const Flux& f,MouthSite& feed,int row,int64_t offer,Vec v){
    if(feed.live>=0){
        Cell& c=d.a[feed.live];Crystal& g=d.facets[c.facet-1];
        return grow_region(d,f,g,c,g.origin(c),feed.live,offer,v);
    }
    if(d.facets.size()>=facet_limit||d.a.size()>=point_limit)return 0;
    const Landing& root=feed.root;
    Crystal g=nucleate(d,f,root,feed);
    Cell c;c.serial=row;
    int64_t added=grow_region(d,f,g,c,root.p,-1,offer,v);
    if(!added)return 0;
    if(root.parent>=0){
        const Cell& support=d.a[root.parent];
        Patch joint;
        if(support.facet){
            if(!shared_face(c,g,support,d.facets[support.facet-1],joint))return 0;
        }else if(!film_section(c,g,support,d,joint))return 0;
    }
    d.facets.push_back(g);
    c.facet=uint32_t(d.facets.size());
    d.a.push_back(c);
    return added;
}

// A convex front boxed in by competing faces can expose a step beyond
// their contact. Only that free area may accept the rejected part of this
// offer. Keep the entire old chart and move the active site to the new
// finite face after the section test succeeds.
static int64_t continue_front(Domain& d,const Flux& f,MouthSite& feed,int row,int64_t offer,Vec velocity){
    int64_t paid=advance_grain(d,f,feed,row,offer,velocity);
    if(feed.live<0||paid>=.24*offer||d.facets.size()>=facet_limit)return paid;
    const Cell& c=d.a[feed.live];
    const Crystal& g=d.facets[c.facet-1];
    Vec axis=g.axes.world(g.advance()).unit();
    Vec base=g.origin(c);
    float height=(g.front(c)-base).dot(axis);
    if(height<3.6f*f.coherence||d.par.volume(c)<.35f*std::pow(f.coherence,3.f))return paid;
    float best=0;
    MouthSite step=feed;
    step.live=-1;
    for(int j=0;j<g.shell.count;j++){
        Vec n=g.axes.world(g.shell.planes[j].n);
        float contact=n.dot(feed.dir);
        if(contact<.26f||contact>.91f)continue;
        auto start=g.shell.start(j);
        Vec root,area,a=g.vertex(c,start);
        for(int k=start;k<g.shell.ends[j];k++){
            root+=g.vertex(c,k);
            if(k>=start+2)area+=(g.vertex(c,k-1)-a).cross(g.vertex(c,k)-a);
        }
        root=root/float(g.shell.ends[j]-start);
        float reach=(root-base).dot(axis)/height;
        float value=fade(.16f,.49f,reach)*(1.f-fade(.57f,.86f,reach))*std::sqrt(contact)*fade(.85f,2.88f,.5f*area.length()/sq(f.coherence));
        if(value<=best||preference_at(f.bias,root).dot(feed.dir)<.05f)continue;
        bool closed=false;
        for(const Cell& x:d.a)if(x.facet&&x.facet!=c.facet){
            const auto& b=d.facets[x.facet-1];
            if((root-x.p).norm2()>sq(b.shell.radius+.002f))continue;
            int surface=0;
            if(b.distance(x,root+n*.001f,surface)<.0002f){closed=true;break;}
        }
        if(!closed){best=value;step.root={root,n,true,feed.live};}
    }
    if(best<=0)return paid;
    int64_t transitioned=advance_grain(d,f,step,row,offer-paid,velocity);
    if(transitioned)d.facets[d.a[feed.live].facet-1].sealed=true;
    return paid+transitioned;
}

// The side of an exposed grain may collect part of the same flux. Sectors
// are addresses in its material frame. They bound the search for a patch,
// never the number of faces, position of a tip or its date of appearance.
static int64_t advance_front(Domain& d,const Flux& f,MouthSite& feed,int row,int64_t offer,Vec velocity,
        const vector<int>& siblings,Fronts& active){
    if(feed.live<0)return continue_front(d,f,feed,row,offer,velocity);
    const auto& c=d.a[feed.live];
    const Crystal& stem=d.facets[c.facet-1];
    const Shell& s=stem.shell;
    Vec axis=stem.axes.world(stem.advance()).unit();
    float length=s.bound(stem.axes.local(axis));
    float reach=std::min(f.coherence,stem.limit);
    float exposure=fade(3.45f,6.41f,length/reach)*feed.strength;
    // Thin edges have less room to split than a broad exposed facet.
    exposure*=1.f-fade(.28f,.68f,stem.anisotropy);
    if(exposure<=0)return continue_front(d,f,feed,row,offer,velocity);
    struct Side {MouthSite site;float score=0;};
    constexpr unsigned sectors=8;
    std::array<Side,sectors> sides;
    int live=0;
    for(int i:siblings){
        const auto& x=d.a[i];
        const auto& g=d.facets[x.facet-1];
        auto& p=sides[(g.key>>16)-1];
        if(x.body!=c.body||!x.body||preference_at(f.bias,active.tip(g,x)).dot(feed.dir)<=0.f)continue;
        p.site.live=i;
        p.score=std::max(.02f,reach_gain(d,g,x,feed.dir,active))*fade(0.f,1.f,1.f-g.length/(.81f*length));
        ++live;
    }
    // Large free facets have more potential attachment area. Measure the
    // patch in its own frame, so a tilted surface and a curved substrate
    // use exactly the same landing rule.
    for(int j=0;j<s.count;j++){
        Vec n=stem.axes.world(s.planes[j].n);
        float incidence=n.dot(feed.dir);
        if(incidence<-.28f||incidence>.56f||n.dot(axis)>.085f||j<stem.pinned)continue;
        Vec local=s.planes[j].n;
        int slot=std::clamp(int((std::atan2(local.z,local.x)/pi+1.f)*(.5f*sectors)),0,int(sectors)-1);
        Side& p=sides[slot];
        if(p.site.live>=0)continue;
        int begin=s.start(j);
        Vec a=stem.vertex(c,begin);
        Vec area,centroid;
        for(int k=begin;k<s.ends[j];k++){
            centroid+=stem.vertex(c,k);
            if(k>=begin+2)area+=(stem.vertex(c,k-1)-a).cross(stem.vertex(c,k)-a);
        }
        uint32_t key=feed.key|(unsigned(slot+1)<<16);
        float nucleation=sq(reach)*(.86f+2.77f*stratified(key+501));
        float access=.5f*area.length()/nucleation;
        if(access<1.f)continue;
        centroid=centroid/float(s.ends[j]-begin);
        float height=(centroid-stem.origin(c)).dot(axis)/length;
        float score=fade(1.f,2.8f,access)*fade(.025f,.24f,height)*(1-fade(.63f,.9f,height));
        score*=(.36f+.81f*stratified(key+81))*fade(-.28f,.15f,incidence);
        if(score<=p.score||preference_at(f.bias,centroid).dot(feed.dir)<=0.f)continue;
        p.score=score;
        p.site.root={centroid,n,true,feed.live};
        p.site.q=stem.site;p.site.branch=c.uid;
        p.site.wide=stem.axes.world(stem.transverse);
        p.site.anisotropy=stem.anisotropy;
        p.site.dir=(axis*.58f+feed.dir*.42f+n*(.059f+.21f*stratified(key+7))).unit();
        p.site.strength=feed.strength;
        p.site.key=key;
    }
    // Keep paying the exposed edge as it recedes into the shadow of
    // the main face. The finite size of the collector limits new sites.
    float budget=exposure*.31f;
    float capital=std::max(.0f,s.area/sq(reach)*.066f-live);
    float sum=0;
    int choice=-1;
    for(unsigned i=0;i<sectors;++i){
        auto& p=sides[i];
        if(p.site.live>=0)sum+=p.score;
        else if(p.score>0&&(choice<0||p.score>sides[choice].score))choice=i;
    }
    if(choice>=0){
        sides[choice].score*=sat(capital);
        sum+=sides[choice].score;
    }
    if(sum<=.0001f)return continue_front(d,f,feed,row,offer,velocity);
    int64_t side=std::llround(offer*budget*sat(sum));
    int64_t paid=continue_front(d,f,feed,row,offer-side,velocity);
    // If the stem has hit an obstacle, some of the rejected matter
    // can still reach an unblocked shoulder in the same step.
    side+=std::llround((offer-side-paid)*.64f*exposure*sat(sum));
    for(int i=0;i<int(sectors)&&side>0&&sum>.00001f;i++){
        auto& p=sides[i];
        if(p.score<=0||(p.site.live<0&&i!=choice))continue;
        int64_t amount=std::min<int64_t>(side,std::llround(side*p.score/sum));
        side-=amount;sum-=p.score;
        if(p.site.live<0){
            Interval hit;
            auto& root=p.site.root;
            if(!occupied_ray(d,feed.live,root.p,root.normal,hit)||hit.high<-.0001f)continue;
            root.p+=root.normal*hit.high;
            root.normal=hit.outward;
            if(preference_at(f.bias,root.p).dot(feed.dir)<=0.f)continue;
        }
        if(amount>0)paid+=advance_grain(d,f,p.site,row,amount,velocity);
    }
    return paid;
}

// Project a finite section onto the inlet's local surface. Chosen cell
// spacing follows the domain resolution. Grain spacing instead follows the
// substance. Neither grid has a target height or a fixed number of tips.
void Domain::deposit(Reader& r){
    Flux f(r);
    int row=0;
    while(row<int(rows.size())&&rows[row].serial!=f.serial)++row;
    if(row==row_limit||f.due<=0)return;
    const auto& ap=f.aperture;
    Vec drive=-f.frame.z;
    float reach=std::max(1.3f*par.h,std::min(.42f*ap.depth,3.1f*par.h));
    bool bed=!f.needs_host&&std::abs(f.p.y-par.bed)<reach&&drive.y>.18f;
    Basis base=tangent_basis(bed?Vec{0,1,0}:drive,f.frame.x);
    int nu=std::max(1,int(std::round(ap.width/par.h))),nv=std::max(1,int(std::round(ap.depth/par.h)));
    if(int64_t(nu)*nv>point_limit)return;
    // Nucleation is correlated over the material's lateral reach. A
    // long, narrow patch within that reach can feed one coherent front.
    float coherence=std::max(2.14f*f.coherence,1.5f*par.h);
    int nx=std::max(1,int(std::round(ap.width/coherence)));
    int nz=std::max(1,int(std::round(ap.depth/coherence)));
    vector<int> heads(nu*nv,-1);
    vector<MouthSite> grains(nx*nz);
    vector<vector<int>> sides(grains.size());
    vector<float> nearest(grains.size(),1.e9f);
    vector<Column> columns;
    // Heating may remove the base while an old tip still lies inside the
    // field. An address is reusable only on a connected piece of material.
    std::unordered_map<uint32_t,uint32_t> bodies;
    for(const auto& c:a)if(c.solid()&&c.uid&&c.body)bodies.emplace(c.uid,c.body);
    // Find collectors by their advected material location. Grid indices
    // here are only for this integration, never the identity of a crystal.
    vector<float> gap(grains.size(),1.e10f);
    float lane_u=ap.width/nx,lane_v=ap.depth/nz;
    Vec broad=lane_u>lane_v?base.x:base.z;
    float taper=1.f-std::min(lane_u,lane_v)/std::max(lane_u,lane_v);
    Fronts active;
    active.tips.reserve(facets.size()+1);
    vector<int> branches;
    for(int i=0;i<int(a.size());i++){
        const auto& c=a[i];
        // Growing an already selected packet would silently enlarge
        // the selected mass. Its exterior can receive a new packet.
        if(c.serial!=unsigned(row)||c.material_mask)continue;
        if(c.feed_key&&c.feed_key<=heads.size()&&c.feed_axis.dot(drive)>.985f){
            auto base_body=bodies.find(c.feed_base);
            if(base_body!=bodies.end()&&base_body->second==c.body)heads[c.feed_key-1]=i;
        }
        if(!c.facet||!c.body)continue;
        const auto& g=facets[c.facet-1];
        if(!f.feeding(g))continue;
        if(g.host){
            auto h=bodies.find(g.host);
            if(h==bodies.end()||h->second!=c.body)continue;
        }
        if(g.branch){branches.push_back(i);continue;}
        Vec at=base.local(g.site-f.p);
        float u=(at.x/ap.width+.5f)*nx,v=(at.z/ap.depth+.5f)*nz;
        if(u<0||u>=nx||v<0||v>=nz||std::abs(at.y)>f.binding_radius())continue;
        int slot=int(u)+int(v)*nx;
        float offset=sq(u-std::floor(u)-.5f)+sq(v-std::floor(v)-.5f);
        // Two generations can occupy the same socket after a turn.
        // Prefer a compatible collector before breaking a positional tie.
        Vec prior=g.axes.world(g.preferred),forward=preference_at(f.bias,active.tip(g,c)).unit();
        float orientation=std::abs(broad.dot(g.axes.world(g.transverse)));
        if(taper*g.anisotropy>.22f&&orientation<.78f)continue;
        if(forward.norm2()>.01f&&prior.dot(forward)<f.alignment(g))continue;
        offset+=.3f*(1.f-g.aimed.dot(drive))+.4f*g.anisotropy*taper*(1-orientation);
        if(offset<gap[slot]){
            gap[slot]=offset;
            grains[slot].live=i;
        }
    }
    if(!branches.empty()){
        std::unordered_map<uint32_t,int> stems;
        for(int i=0;i<int(grains.size());i++)if(grains[i].live>=0)
            stems.emplace(a[grains[i].live].uid,i);
        for(int i:branches){
            const auto& g=facets[a[i].facet-1];
            auto k=stems.find(g.branch);
            if(k!=stems.end()&&(g.key>>16)>0&&(g.key>>16)<=8)sides[k->second].push_back(i);
        }
    }
    double total=0,oriented=0;
    for(int iz=0;iz<nv;++iz)for(int ix=0;ix<nu;++ix){
        int k=ix+iz*nu;
        float u=2.f*(ix+.5f)/nu-1,v=2.f*(iz+.5f)/nv-1;
        float radial=ap.radial(u,v);
        if(radial>1)continue;
        Column pt;pt.key=k+1;pt.bearing=base.y;
        float x=.5f*ap.width*(u+.075f*variation(pt.key,55)/nu);
        float z=.5f*ap.depth*(v+.075f*variation(pt.key,72)/nv);
        pt.q=f.p+base.x*x+base.z*z;
        pt.head=heads[k];
        if(pt.head>=0&&(a[pt.head].feed_origin-pt.q).norm2()>sq(f.binding_radius()))pt.head=-1;
        int gx=std::min(nx-1,int((u+1)*.5f*nx)),gz=std::min(nz-1,int((v+1)*.5f*nz));
        int index=gx+gz*nx;
        MouthSite& grain=grains[index];
        // A broad source has small continuous changes of local supply.
        // These are spatial, so changing the frame rate never re-seeds it.
        float edge=fade(.46f,1.f,radial);
        float variability=std::min(.36f,(.29f+.35f*edge)*f.variation/(1+f.wetting*.21f));
        float ripple=1.12f*local_variation(x/(2.8f*coherence),z/(2.8f*coherence),30)
            +.6f*local_variation(x/coherence,z/coherence,59)+.17f*variation(pt.key,63);
        float exposure=1-.29f*edge*sat((f.variation+.25f)/(1+.14f*f.wetting));
        pt.weight=ap.density(radial)*exposure*std::max(.14f,1+variability*ripple);
        total+=pt.weight;
        if(pt.head>=0){
            const Cell& c=a[pt.head];
            pt.surface={c.p+c.normal*(par.depth(c)*.5f),c.normal,true,pt.head};
        }else{
            pt.surface=exposed(*this,f,pt.q,base.y,reach);
        }
        if((f.needs_host&&pt.surface.parent<0)||pt.surface.p.y<par.bed-.0001f){
            pt.weight=0;
            columns.push_back(pt);continue;
        }
        // The paid field is sampled where the next mass can arrive.
        Vec point=pt.surface.p;
        if(grain.live>=0){
            const auto& c=a[grain.live];
            auto& g=facets[c.facet-1];
            point=active.tip(g,c);
        }
        Vec axis=preference_at(f.bias,point);
        // An inward preference cannot grow through the back of a host.
        // Keep its supply on the ordinary surface where it actually lands.
        Vec face=grain.live>=0?facets[a[grain.live].facet-1].axes.y:pt.surface.normal;
        float directed=sat(axis.length())*fade(0,.28f,axis.unit().dot(face));
        // Project oblique delivery on the tangent section. The footprint
        // retains its quoted area. The local rates, not the budget, move.
        float skew=axis.dot(pt.q-f.p)/std::max(coherence,.5f*std::max(ap.width,ap.depth));
        double before=pt.weight;
        pt.weight*=std::exp(std::clamp(2.23f*skew,-2.f,2.f));
        total+=pt.weight-before;
        // Wetting a dry mouth takes a finite share even in a strongly
        // directional field. This creates an actual load-bearing contact
        // layer. Once locally filled, the exposed growth receives the flow.
        float depth=(pt.surface.p-pt.q).dot(pt.bearing);
        float foundation=std::min(.23f*par.h,.14f*f.coherence)*std::clamp(.8f+.42f*ripple,.2f,1.16f);
        // At a curved socket the distance from the aperture to the
        // existing surface is not the thickness of newly deposited ice.
        if(pt.head>=0){
            const auto& end=a[pt.head];
            depth=end.uid==end.feed_base?par.depth(end):par.h;
        }else if(pt.surface.parent>=0&&a[pt.surface.parent].serial!=unsigned(row)){
            depth=0;
        }
        float affinity=ripple*.27f+.41f*variation(index+1,5)-.79f*edge;
        float coat=sat(.25f*f.wetting)*fade(-.29f,.61f,affinity)*(1-fade(.24f*foundation,foundation,depth));
        // A pre-existing material surface can take a finite collar of
        // new matter. A point in the air has no surface on which to wet.
        if(pt.surface.parent>=0&&!a[pt.surface.parent].facet){
            float foot=std::min(.95f*par.h,.52f*f.coherence);
            float side=sat(pt.surface.normal.dot(pt.bearing));
            float adhesion=sat(.17f*f.wetting)*(.32f+.68f*side);
            coat=std::max(coat,adhesion*(1-fade(.45f*foot,foot,depth)));
        }
        if(grain.live>=0&&directed>0){
            auto& c=a[grain.live];
            auto& shell=facets[c.facet-1];
            float distance=(pt.q-shell.origin(c)).length();
            float width=std::min(1.45f*f.coherence,std::sqrt(shell.shell.area)*.34f);
            coat=std::max(coat,sat(.23f*f.wetting)*(1-fade(.24f*foundation,foundation,depth))
                *(1-fade(.48f,1.f,distance/std::max(.00001f,width))));
        }
        if(!pt.surface.supported||(pt.surface.parent>=0&&a[pt.surface.parent].facet))coat=0;
        // A material patch selects a habit. Once anisotropic uptake
        // dominates, a weaker bias makes the *same* crystal wider. Do
        // not keep painting over every advancing tip with an isotropic
        // film. Below that threshold the ordinary coat wins locally.
        float onset=.29f+.19f*variation(index+1,902);
        bool uptake=directed>=onset*(grain.live>=0?.68f:1.f);
        pt.contact_layer=uptake&&coat>0;
        pt.oriented=uptake?1.f-coat:0.f;
        if(pt.oriented>.999999f)pt.oriented=1;
        if(pt.oriented>0){
            float du=(u+1)*nx*.5f-gx-.5f-.26f*variation(index+1,3);
            float dv=(v+1)*nz*.5f-gz-.5f-.26f*variation(index+1,2);
            if(sq(du)+sq(dv)<nearest[index]){
                grain.q=pt.q;grain.root=pt.surface;
                grain.dir=axis.unit();grain.key=index+1;
                grain.strength=directed;
                nearest[index]=sq(du)+sq(dv);
            }
            grain.footprint.add(x,z,ap.width/nu,ap.depth/nv,pt.oriented*pt.weight);
            grain.gain+=pt.oriented*pt.weight;
            oriented+=pt.oriented*pt.weight;
        }
        columns.push_back(pt);
    }
    if(total<=0||columns.empty())return;
    // Each site draws from a finite neighbourhood on the section. A cold,
    // bare aperture activates the best exposed sites first. A neighbouring
    // deposit raises the local contact area. Measure that history again at
    // the next offer, so withdrawal, melting or loss of contact cannot leave
    // behind a timer, mass debt or a fictitious seed.
    const float pitch2=ap.area()/(nx*nz);
    auto neighbours=[&](int i,auto action){
        int x=i%nx,z=i/nx;
        for(int v=std::max(0,z-2);v<=std::min(nz-1,z+2);v++)
            for(int u=std::max(0,x-2);u<=std::min(nx-1,x+2);u++){
                int j=u+v*nx;
                if(grains[j].gain<=0)continue;
                if(!bed&&j!=i){
                    if(!share_substrate(*this,grains[i].root,grains[j].root))continue;
                    // A missing landing between two occupied cells is an
                    // opening, even when an island wraps around it.
                    int mid=(x+u)/2+((z+v)/2)*nx;
                    if(grains[mid].gain<=0||!share_substrate(*this,grains[i].root,grains[mid].root))continue;
                }
                float r=(grains[i].q-grains[j].q).norm2()/sq(coherence);
                if(r<=5.3f)action(grains[j],r);
            }
    };
    for(auto& grain:grains){
        if(grain.gain<=0)continue;
        grain.anisotropy=grain.footprint.axes(base,grain.wide);
        if(grain.live>=0){
            auto& c=a[grain.live];auto& g=facets[c.facet-1];
            Vec prior=g.axes.world(g.preferred);
            Vec cross=g.axes.world(g.transverse);
            bool turned=grain.anisotropy*g.anisotropy>.22f&&std::abs(grain.wide.dot(cross))<.78f;
            if(turned||grain.dir.dot(prior)<f.alignment(g)){
                grain.live=-1;
            }else{
                grain.exposed=reach_gain(*this,g,c,grain.dir,active);
                grain.height=par.volume(c)/pitch2;
            }
        }
        float facing=sat(grain.dir.dot(grain.root.normal));
        Vec q=base.local(grain.q-f.p)/coherence;
        // Locally coherent bed, with grain-scale differences in mobility.
        float bedrock=local_variation(q.x*.43f,q.z*.43f,19);
        float alignment=grain.dir.dot(grain.q-f.p)/std::max(.5f*ap.width,coherence);
        grain.affinity=(.38f+.62f*facing)*std::exp(std::clamp(
            (1.35f*variation(grain.key,4)+1.55f*bedrock)*f.variation+4.3f*alignment,-3.f,3.f));
    }
    for(int k=0;k<int(grains.size());k++){
        auto& g=grains[k];
        if(g.gain<=0)continue;
        float peak=0,pressure=0,w=0;
        neighbours(k,[&](const MouthSite& other,float r){
            float a=1.f/(1.f+.68f*r*r);
            peak=std::max(peak,other.affinity);
            pressure+=other.height*a;w+=a;
        });
        float deficit=sat(1-g.affinity/peak);
        g.competition=deficit*deficit;
        float barrier=f.coherence*deficit*(.27f+1.1f*stratified(g.key+117));
        float rise=pressure/std::max(.01f,w);
        // The shoulder in front of a grain first pays for a broad foot.
        // If its neighbours get ahead, their tips screen its incident flux.
        float open=deficit==0.f?1.f:fade(barrier,barrier+.38f*f.coherence,rise);
        if(g.live>=0)open=std::max(open,.02f);
        g.mobility=open*std::pow(g.affinity,.79f)*g.exposed;
    }
    // Divide each funded share locally. No new material crosses an empty
    // part of the aperture or a masked part of the receiving substrate.
    for(int k=0;k<int(grains.size());k++){
        auto& g=grains[k];
        if(g.gain<=0)continue;
        auto affinity=[](const MouthSite& n,float r){return n.mobility/(1.f+.46f*r*r);};
        float total_gain=0;
        neighbours(k,[&](const MouthSite& n,float r){total_gain+=affinity(n,r);});
        if(total_gain>0.f){
            // A wet contact can absorb part locally before another
            // projecting surface intercepts the remainder.
            float retained=.29f*sat(f.wetting*.41f)*sat(g.mobility*3.1f);
            g.allocated+=double(g.gain)*retained;
            neighbours(k,[&](MouthSite& n,float r){
                n.allocated+=double(g.gain)*(1-retained)*affinity(n,r)/total_gain;
            });
        }else g.allocated+=g.gain;
    }
    double competition=0;
    for(const auto& grain:grains)competition+=grain.allocated;
    int64_t available=f.due;
    auto velocity=[&](Vec q){return f.linear+f.spin.cross(q-f.p);};
    int64_t share=std::llround(f.due*oriented/total);
    double cumulative=0;
    int64_t allocated=0;
    if(competition>0)for(auto& g:grains){
        if(g.allocated<=0)continue;
        cumulative+=g.allocated;
        int64_t offer=std::min<int64_t>(available,std::llround(share*cumulative/competition)-allocated);
        if(offer<=0)continue;
        allocated+=offer;available-=offer;
        Vec v=velocity(g.q);
        if(v.length()>f.max_speed)continue;
        int64_t paid=advance_front(*this,f,g,row,offer,v,sides[g.key-1],active);
        exchange+=paid;
        g.refused=offer-paid;
        if(g.live>=0&&!facets[a[g.live].facet-1].sealed)
            g.access=fade(.34f,.96f,float(paid)/offer)*std::sqrt(g.mobility);
    }
    // One additional wetting pass for unused material. A receiver must
    // have accepted its own offer and share the actual bonded substrate.
    // No spill into the air, across a crack, or into a later timestep.
    if(f.wetting>0&&competition>0){
        for(int k=0;k<int(grains.size());k++){
            auto& g=grains[k];
            if(!g.refused||g.live<0)continue;
            const auto& base_cell=a[g.live];
            auto weight=[&](const MouthSite& n,float r){
                if(!n.access||n.live==g.live||!base_cell.body)return 0.f;
                const auto& other=a[n.live];
                if(base_cell.body!=other.body||open(base_cell,other))return 0.f;
                return n.access*std::exp(-.75f*r);
            };
            double sum=0;
            neighbours(k,[&](const MouthSite& n,float r){sum+=weight(n,r);});
            if(sum<=0)continue;
            double taken=0;int64_t count=0;
            double spare=g.refused*sat(f.wetting/(.8f+f.wetting));
            neighbours(k,[&](MouthSite& n,float r){
                taken+=weight(n,r);
                int64_t amount=std::llround(spare*taken/sum);
                n.second+=amount-count;count=amount;
            });
        }
        for(auto& g:grains)if(g.second){
            Vec v=velocity(g.q);
            if(v.length()<=f.max_speed)exchange+=advance_grain(*this,f,g,row,g.second,v);
        }
    }
    cumulative=0;allocated=0;
    float area=ap.area()/columns.size();
    if(available>0){
        vector<int> boundaries;
        for(int i=0;i<int(a.size());++i)if(a[i].facet)boundaries.push_back(i);
        float width=3.5f*par.h;
        grid.index(a,width);
        if(!boundaries.empty())for(auto& pt:columns)if(pt.weight>0&&!pt.contact_layer)
            resolve_skin(*this,pt,boundaries);
        spread(*this,columns,nu,nv,par.h,f.wetting,bed);
        for(auto& pt:columns){
            if(pt.share<=0)continue;
            cumulative+=pt.share;
            int64_t offer=std::min<int64_t>(available,std::llround(f.due*cumulative/total)-allocated);
            if(offer<=0)continue;
            allocated+=offer;available-=offer;
            if(velocity(pt.q).length()>f.max_speed)continue;
            pt.area=area;
            pt.accepted_offer=offer;
            fit_offer(*this,pt,boundaries,width,row);
        }
        for(auto& pt:columns)if(pt.accepted_offer>0)
            exchange+=thicken(*this,f,pt,row,pt.accepted_offer,velocity(pt.q));
    }
    if(exchange){
        if(row==int(rows.size())){rows.emplace_back();rows.back().serial=f.serial;}
        dirty=true;
    }
}
}
