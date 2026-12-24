#include "solver.h"
#include <memory>
#include <numeric>

namespace drape {
static Q surface(V a,V b,V c){
    V x=(b-a).normal({1,0,0});
    V z=x.cross(c-a).normal(perp(x));
    return Q::basis(x,z.cross(x),z);
}
Solver::Solver(Reader &r){
    int version=r.count(wire,4403);
    preserveLayers=version>=4408;
    hz=r.scalar(30,1500);
    iterations=r.count(32,1);
    reach=r.scalar(0,.05f);
    int f=r.count(10000), gates=r.count(10000);
    int n=r.count(200000,1),e=r.count(n),t=r.count(),h=r.count();
    int m=r.count(),k=r.count(n),o=r.count(4096),s=r.count(),ex=r.count();
    auto index=[&](){return r.index(n);};
    for(auto pose:{&last,&sub,&now}){
        pose->frames.resize(f);
        pose->held.resize(gates);
    }
    pts.resize(n);
    indent.resize(n);retained.resize(n,1);
    skip.resize(n);
    memory.resize(n);prior.resize(n);fan.resize(n);
    for(auto &p:pts){
        p.x=p.rest=r.vec();
        p.mass=r.scalar(1e-10f,1e5f);p.w=1/p.mass;
        p.radius=p.gauge=r.scalar(0,1);
        p.friction=r.scalar(0,3);
        p.frame=r.index(f,true);
    }
    eyes.resize(e);
    vector<bool> occupied(n);
    for(auto &x:eyes){
        x.i=index();x.frame=r.index(f);x.gate=r.index(gates,true);
        Reader::need(!occupied[x.i]);occupied[x.i]=true;
        x.local=r.vec();x.compliance=r.scalar(0);
    }
    ties.resize(t);
    for(auto &x:ties){
        x.a=index();x.b=index();Reader::need(x.a!=x.b);
        x.length=r.scalar(0);
        x.compliance=r.scalar(0);x.viscosity=r.scalar(0,1);
        int kind=r.count(version>=4411?2:1);
        x.unilateral=kind!=0;
        x.needsAnchor=kind==1;
    }
    hinges.resize(h);
    for(auto &x:hinges){
        x.a=index();x.b=index();x.c=index();x.d=index();
        x.theta=r.scalar(-3.142f,3.142f);x.compliance=r.scalar(0);x.viscosity=r.scalar(0,1);
    }
    faces.resize(m);
    incidence.resize(n);
    for(auto &x:faces){
        x.a=index();x.b=index();x.c=index();
        x.drag=r.scalar(0,20);x.skin=r.scalar(0,20);
        V a=pts[x.a].rest,b=pts[x.b].rest,c=pts[x.c].rest;
        Reader::need((b-a).cross(c-a).norm2()>1e-20f);
        x.invRest=surface(a,b,c).inv();
        x.minArea=.5f*(b-a).cross(c-a).length();
        longest=max(longest,max((a-b).length(),max((b-c).length(),(c-a).length())));
        for(int j:{x.a,x.b,x.c}) incidence[j]++;
    }
    rods.resize(k);
    for(int i=0;i<k;i++){
        auto &x=rods[i];
        x.a=index();x.b=index();x.parent=r.index(i,true);x.root=r.index(f,true);
        if(x.parent>=0)Reader::need(rods[x.parent].b==x.a);
        V u=pts[x.b].rest-pts[x.a].rest;
        x.length=u.length();longest=max(longest,x.length);
        Reader::need(x.length>1e-6f);
        x.natural=Q::between({0,0,1},u/x.length);
        if(x.parent>=0){
            Q prev=rods[x.parent].natural;
            x.natural=(Q::between(prev.director(),u/x.length)*prev).normal();
            x.intrinsic=prev.inv()*x.natural;
        }
        x.invInertia=r.scalar(0);
        x.axial=r.scalar(0);x.bend=r.scalar(0);x.torsion=r.scalar(0);
        x.width=r.scalar(1e-6f,1);x.drag=r.scalar(0,20);x.viscosity=r.scalar(0);
        wires.push_back({x.a,x.b});
    }
    pairs.resize(o);capsules.resize(o);
    solidBounds.resize(o);ranges.resize(n);nearby.resize(n);
    for(auto &x:capsules){
        x.i=r.index(f);x.j=r.index(f);
        x.a=r.vec();x.b=r.vec();
        x.ra=r.scalar(0,20);x.rb=r.scalar(0,20);x.friction=r.scalar(0,3);
    }
    skin.resize(s);
    for(auto &x:skin){
        x.a=index();x.b=index();x.c=index();x.weights=r.vec();x.pivot=r.vec();
        Reader::need(fabsf(x.weights.x+x.weights.y+x.weights.z-1)<1.e-4f);
        x.parent=r.index(f,true);x.relative=r.frame();
    }
    for(int i=0;i<ex;i++){
        int a=index(),b=r.index(m+k);skip[a].push_back(b);
    }
    if(version>=4404)for(auto &p:pts){
        p.front=r.scalar(0,1);
        p.back=r.scalar(0,1);
        p.radius=p.gauge+max(p.front,p.back);
        if(p.radius>p.gauge)relief=true;
    }
    pivots.resize(f);
    if(version>=4405){
        for(auto &v:pivots)v=r.vec();
        for(const auto &x:ties){
            float extension=r.scalar(0,5.f);
            if(extension>0&&!x.unilateral&&x.length>0)
                fibreLimits.push_back({x.a,x.b,x.length*(1+extension)});
        }
    }
    if(version>=4406)for(auto &p:pts)p.crush=r.scalar(0);
    crest.reserve(n);
    for(const auto &p:pts){
        float full=version>=4407 ? p.gauge+r.scalar(0,1) : p.radius;
        crest.push_back(max(p.radius,full));
    }
    // A fitted support spanning a joint follows the underlying skin.
    // Use its existing frame transforms, including at intermediate substeps.
    if(version>=4409){
        const int count=r.count(e);
        for(int i=0;i<count;i++){
            auto &pin=eyes[r.index(e)];
            Reader::need(pin.parts.empty());
            pin.parts.resize(r.count(16,1));
            float total=0;
            V origin{};
            for(auto &a:pin.parts){
                a.frame=r.index(f);
                a.pos=r.vec();
                a.weight=r.scalar(0,1);
                total+=a.weight;
                origin+=a.pos*a.weight;
            }
            Reader::need(fabsf(total-1)<1.e-4f&&(origin-pin.local).norm2()<1.e-8f);
        }
    }
    if(version>=4410){
        curveCaps=true;
        for(auto &rod:rods){
            rod.fibre={r.count(65535),bool(r.count(1))};
            Reader::need(!rod.fibre.loose||rod.fibre.id);
            // A junction belongs to its parent. A fine branch may
            // share the point, never weaken the parent's contact.
            if(rod.parent<0)pts[rod.a].fibre=rod.fibre;
            pts[rod.b].fibre=rod.fibre;
        }
    }
    if(version>=4411){
        // Preweighted, sparse displacements in each contributor's fitted
        // frame. Reuse the rig samples, including the actual morph values.
        int channels=r.count(2048);
        for(auto pose:{&last,&sub,&now})pose->values.resize(channels);
        const int count=r.count(e);
        for(int i=0;i<count;i++){
            auto &pin=eyes[r.index(e)];
            Reader::need(pin.shape.empty());
            pin.shape.resize(r.count(channels*16,1));
            for(auto &s:pin.shape){
                s.frame=r.index(f);
                s.channel=r.index(channels);
                s.delta=r.vec();
            }
        }
    }
    r.done();
    for(auto &x:skip)std::sort(x.begin(),x.end());
    rotation.resize(n);avg.resize(n);display.resize(s);impulse.resize(n);
    build_tree();
}
void Solver::read_pose(Reader &r){
    now.gravity=r.vec();now.wind=r.vec();now.density=r.scalar(0,100);
    now.planeNormal=r.vec().normal();now.planeHeight=r.scalar();
    contacts=r.count(1);
    for(auto &a:now.frames)a=r.frame();
    for(float &v:now.held)v=r.count(1);
    for(float &v:now.values)v=r.scalar();
    now.sources.resize(r.count(256));
    for(auto &a:now.sources){a.position=r.vec();a.velocity=r.vec();a.radius=r.scalar(1e-6f);}
    r.done();
}
// Keep the subtraction used to recover velocities at fabric scale. An
// exact, integral translation changes neither velocity nor contact history.
void Solver::rebase(){
    V sum{};
    for(const auto &p:pts)sum+=p.x;
    V centre=sum/float(pts.size());
    // Single precision spacing below 8 metres stays below 1 micrometre.
    if(max(fabsf(centre.x),max(fabsf(centre.y),fabsf(centre.z)))<8.f)return;
    V offset{roundf(centre.x),roundf(centre.y),roundf(centre.z)};
    distance[0]+=offset.x;distance[1]+=offset.y;distance[2]+=offset.z;
    origin+=offset;
    for(auto &p:pts){p.x-=offset;p.prev-=offset;}
    for(auto *a:{&last,&sub}){
        for(auto &f:a->frames)f.p-=offset;
        for(auto &g:a->sources)g.position-=offset;
        a->planeHeight-=offset.dot(a->planeNormal);
    }
}
void Solver::localize(float dt){
    distance[0]+=double(drift.x)*dt;
    distance[1]+=double(drift.y)*dt;
    distance[2]+=double(drift.z)*dt;
    origin={float(distance[0]),float(distance[1]),float(distance[2])};
    // Gust velocities are local increments on top of the ambient flow.
    now.wind-=drift;
    for(auto &f:now.frames)f.p-=origin;
    for(auto &g:now.sources)g.position-=origin;
    now.planeHeight-=origin.dot(now.planeNormal);
}
void Solver::place(V initial){
    drift=initial;
    distance={};
    localize(0.f);
    last=sub=now;
    airAge=0;
    std::fill(retained.begin(),retained.end(),1.f);
    for(auto &f:faces)f.exposure=1;
    for(auto &r:rods)r.exposure=1;
    for(auto &row:memory)row.clear();
    for(auto &row:prior)row.clear();
    for(auto &row:approach)row.clear();
    for(auto &p:pts){
        p.prev=p.x=p.frame<0?p.rest:now.frames[p.frame](p.rest);
        p.v={};p.w=1.f/p.mass;
    }
    for(const Eye &e:eyes)if(e.compliance==0&&(e.gate<0||now.held[e.gate])){
        Point &p=pts[e.i];p.w=0;p.prev=p.x=e.position(now.frames,now.values);
    }
    for(auto &r:rods){
        int f=r.root<0?pts[r.a].frame:r.root;
        r.old=r.rotation=f<0?r.natural:now.frames[f].q*r.natural;
        r.spin={};
    }
    rebase();
    ready=true;
}
void Solver::advance(float dt){
    Reader::need(ready);
    localize(dt);
    int count=max(1,int(ceilf(dt*hz-1e-5f)));
    float h=dt/count;
    groundTravel=drift*(-h);
    sub.sources=now.sources;
    sub.held=now.held;
    for(int step=1;step<=count;step++){
        float t=float(step)/count;
        for(size_t i=0;i<now.values.size();i++)
            sub.values[i]=step==count?now.values[i]:last.values[i]+(now.values[i]-last.values[i])*t;
        sub.wind=mix(last.wind,now.wind,t);
        sub.gravity=mix(last.gravity,now.gravity,t);
        sub.density=now.density;
        sub.planeNormal=now.planeNormal;
        sub.planeHeight=now.planeHeight+drift.dot(now.planeNormal)*(dt*(1-t));
        for(size_t i=0;i<sub.sources.size();i++)if(last.sources.size()==now.sources.size()){
            auto &g=sub.sources[i];
            g.position=mix(last.sources[i].position,now.sources[i].position,t);
            g.velocity=mix(last.sources[i].velocity,now.sources[i].velocity,t);
        }
        for(size_t j=0;j<capsules.size();++j){
            const auto &c=capsules[j];auto &p=pairs[j];
            p.deltaA=sub.frames[c.i](c.a);
            p.deltaB=sub.frames[c.j](c.b);
        }
        // Frame samples map from the fitting pose into the world. Blend
        // about the moving joint, not about the arbitrary model origin.
        for(size_t i=0;i<sub.frames.size();i++){
            const auto &a=last.frames[i],&b=now.frames[i];V v=pivots[i];
            Q q=mix(a.q,b.q,t);
            sub.frames[i]=step==count?b:Frame{mix(a(v),b(v),t)-q.rot(v),q};
        }
        for(size_t j=0;j<capsules.size();++j){
            const auto &c=capsules[j];auto &p=pairs[j];
            p.a=sub.frames[c.i](c.a);p.b=sub.frames[c.j](c.b);
            p.box=span(p.a,p.b);p.box.add(p.deltaA);p.box.add(p.deltaB);
            p.deltaA=p.a-p.deltaA;p.deltaB=p.b-p.deltaB;
            p.ra=c.ra;p.rb=c.rb;p.mu=c.friction;
            p.box=p.box.expand(max(p.ra,p.rb));
            solidBounds[j]=p.box;
        }
        integrate(h);
        if(contacts||relief){
            for(auto &p:pts)p.normal={};
            for(const auto &f:faces){
                auto &a=pts[f.a],&b=pts[f.b],&c=pts[f.c];
                V n=(b.x-a.x).cross(c.x-a.x);
                a.normal+=n;b.normal+=n;c.normal+=n;
            }
            for(auto &p:pts)p.normal=p.normal.normal();
            for(size_t i=0;i<pts.size();i++){
                V n=pts[i].normal*2.f;
                for(int j:fan[i])n+=pts[j].normal;
                pts[i].smoothed=n.normal(pts[i].normal);
            }
        }
        // Apply motion of kinematic colliders before the material solve,
        // so the load at contact can travel into neighbouring elements.
        predict(true);
        float k=1.f/(h*h);
        for(int i=0;i<iterations;i++){
            project(k,i);
            flex(k,i);
            filament(k,i);
            limit_strain(i);
            if(!i)detect();
            constrain(h,i+1==iterations);
        }
        // A last unilateral push on only one surface can cross a neighbour
        // trapped between two obstacles. Resolve that push before the
        // inelastic zones. Keep the ordering of previously published cuts.
        if(preserveLayers)separate();
        impacts();
        if(!preserveLayers)separate();
        finish(h);
        compress(h);
        stats.steps++;
    }
    std::swap(now,last);
    rebase();
}
void Solver::integrate(float h){
    for(auto &p:pts)p.prev=p.x;
    for(auto &e:eyes){
        auto &p=pts[e.i];
        bool hold=e.gate<0||sub.held[e.gate];
        e.lambda={};
        p.w=hold&&e.compliance==0?0.f:1.f/p.mass;
        if(!p.w){
            p.x=e.position(sub.frames,sub.values);
            p.v=(p.x-p.prev)/h;
        }
    }
    if(sub.density>0){
        exposure(h);
        // Integrate traction on the *current* triangle, with a per-vertex
        // impulse limit derived from its adjacent area and relative velocity.
        std::fill(impulse.begin(),impulse.end(),V{});
        for(const auto &f:faces){
            const auto &a=pts[f.a],&b=pts[f.b],&c=pts[f.c];
            V norm=(b.prev-a.prev).cross(c.prev-a.prev);
            float twice=norm.length();
            if(twice<1e-10f)continue;
            norm*=1.f/twice;
            V wind=sub.air((a.prev+b.prev+c.prev)*(1.f/3));
            V rel=wind-(a.v+b.v+c.v)*(1.f/3);
            float vn=rel.dot(norm);
            V lateral=rel-norm*vn;
            V force=(norm*(vn*fabsf(vn)*f.drag)+lateral*(lateral.length()*f.skin))*(h*sub.density*twice*f.exposure/12);
            for(int i:{f.a,f.b,f.c}){
                float w=pts[i].w;
                float speed=w*incidence[i];
                float den=max(1.f,force.norm2()*sq(speed)/max(eps,rel.norm2()));
                impulse[i]+=force*(w/sqrtf(den));
            }
        }
        for(const auto &r:rods){
            auto &a=pts[r.a],&b=pts[r.b];
            V axis=(b.prev-a.prev).normal();
            V flow=sub.air((a.prev+b.prev)*.5f)-(a.v+b.v)*.5f;
            V cross=flow-axis*flow.dot(axis);
            float airmass=.25f*h*sub.density*r.width*r.length*r.drag*cross.length()*r.exposure;
            for(int i:{r.a,r.b}){
                float k=airmass*pts[i].w;
                impulse[i]+=cross*(k/(1+2*k));
            }
        }
        for(size_t i=0;i<pts.size();i++)pts[i].v+=impulse[i];
    }
    for(auto &p:pts)if(p.w){
        p.v+=sub.gravity*h;
        p.x+=p.v*h;
    }
    for(auto &r:rods){
        r.old=r.rotation;
        r.stretchLambda=r.twistLambda={};
        r.rotation=r.root>=0?sub.frames[r.root].q*r.natural:(r.spin*r.rotation).normal();
    }
}
void Solver::finish(float h){
    for(auto &p:pts){
        p.incident=p.v;
        p.v=(p.x-p.prev)/h;
        if(!(p.v.norm2()<1e12f))throw std::runtime_error("invalid dynamics");
    }
    inelastic(h);
    for(auto &r:rods){
        Q delta=r.rotation*r.old.inv();
        r.spin=mix(Q{},delta,expf(-h*r.viscosity));
    }
}
// Compressed fine folds are part of the physical thickness budget. Their
// high-resolution shape is stored relative to the material triangle. Track
// the fraction of that relief which actually fits between opposing cores.
// This field is read only by the skin. Do not move a simulated vertex.
void Solver::compress(float h){
    if(!relief)return;
    std::fill(indent.begin(),indent.end(),0.f);
    auto reduce=[&](int i,float amount,float weight){
        if(pts[i].crush>0)indent[i]=max(indent[i],unit(amount*weight));
    };
    if(contacts){
        for(const auto &z:hits){
            auto &p=pts[z.i],&a=pts[z.a],&b=pts[z.b],&c=pts[z.c];
            V w=z.weights;
            float wide=crest[z.i]+crest[z.a]*w.x+crest[z.b]*w.y+crest[z.c]*w.z;
            float gap=(p.x-a.x*w.x-b.x*w.y-c.x*w.z).length();
            if(gap>=wide)continue;
            float core=p.gauge+a.gauge*w.x+b.gauge*w.y+c.gauge*w.z;
            float amount=unit((wide-gap)/max(eps,wide-core));
            // Project the deficit along the barycentric gradient. Saturate
            // the final displacement, not the gradient at the dominant corner.
            float norm=1/w.norm2();
            reduce(z.i,amount,1);reduce(z.a,amount,w.x*norm);
            reduce(z.b,amount,w.y*norm);reduce(z.c,amount,w.z*norm);
        }
        for(const auto &z:crossings){
            auto &a=pts[z.a],&b=pts[z.b],&c=pts[z.c],&d=pts[z.d];
            float u=z.u,v=z.v;
            float wide=crest[z.a]*(1-u)+crest[z.b]*u+crest[z.c]*(1-v)+crest[z.d]*v;
            float gap=(mix(a.x,b.x,u)-mix(c.x,d.x,v)).length();
            if(gap>=wide)continue;
            float core=a.gauge*(1-u)+b.gauge*u+c.gauge*(1-v)+d.gauge*v;
            float amount=unit((wide-gap)/max(eps,wide-core));
            float j=1/(sq(1-u)+sq(u)),k=1/(sq(1-v)+sq(v));
            reduce(z.a,amount,(1-u)*j);reduce(z.b,amount,u*j);
            reduce(z.c,amount,(1-v)*k);reduce(z.d,amount,v*k);
        }
    }
    // Elastic recovery on unloading, using the measured compressibility
    // and the mass of each patch. Exchange no impulse with the coarse mesh.
    for(size_t i=0;i<pts.size();++i){
        auto &p=pts[i];
        if(p.crush<=0||crest[i]<=p.gauge)continue;
        float target=indent[i];
        for(int j:fan[i])target=max(target,.5f*indent[j]);
        float age=2*sqrtf(p.mass*p.crush*(crest[i]-p.gauge));
        float release=(1-retained[i])*age/(age+h);
        // Avoid a singular skin transform at full compression.
        retained[i]=max(1.e-3f,1-max(target,release));
    }
}
void Solver::map(bool pack){
    std::fill(avg.begin(),avg.end(),Q{{},0});
    for(const Face &f:faces){
        Q q=surface(pts[f.a].x,pts[f.b].x,pts[f.c].x)*f.invRest;
        for(int i:{f.a,f.b,f.c}){
            avg[i]=avg[i]+(avg[i].dot(q)<0?-q:q);
        }
    }
    for(size_t i=0;i<pts.size();++i)rotation[i]=avg[i].normal();
    for(const Rod &r:rods){
        Q q=r.rotation*r.natural.inv();
        if(r.parent<0)rotation[r.a]=q;
        rotation[r.b]=q;
    }
    for(size_t i=0;i<skin.size();i++){
        auto &s=skin[i];
        Q a=rotation[s.a],b=rotation[s.b],c=rotation[s.c];
        V w=s.weights;
        Q q=(a*w.x+b*(a.dot(b)<0?-w.y:w.y)+c*(a.dot(c)<0?-w.z:w.z)).normal();
        V pos=pts[s.a].x*w.x+pts[s.b].x*w.y+pts[s.c].x*w.z;
        V ref=pts[s.a].rest*w.x+pts[s.b].rest*w.y+pts[s.c].rest*w.z;
        if(s.pivot.norm2()>eps){
            V from=q.rot(s.pivot).normal();
            V along=(pts[s.b].x-pts[s.a].x).normal(from);
            q=(Q::between(from,along)*q).normal();
        }
        Frame delta{pos-q.rot(ref),q};
        if(s.parent>=0)delta=last.frames[s.parent].inv()*delta;
        else delta.p+=origin;
        display[i]=s.relative.inv()*delta*s.relative;
        if(pack&&loft_scale(s)<1.f){
            // The inverse bind stores the offset to this material point.
            // Scale about that point, keeping its interpolation exact.
            V anchor=s.relative.inv()(ref);
            display[i].p+=display[i].q.rot(anchor)*(1-loft_scale(s));
        }
    }
}
void Solver::respond(vector<float>& out,int mode){
    out.clear();
    for(float n:{float(stats.steps),float(stats.queries),float(stats.touches),float(stats.slides),float(stats.sweeps),
        stats.stretch,stats.maxDepth,float(pts.size()),float(skin.size())})out.push_back(n);
    if(mode&1)for(auto &p:pts)emit(out,p.x+origin);
    if(mode&2){map((mode&8)!=0);for(auto &x:display){emit(out,x.p);emit(out,x.q);}}
    if(mode&4)for(auto &p:pts)emit(out,p.v+drift);
    if(mode&8)for(const auto &s:skin)out.push_back(loft_scale(s));
}
const float* Session::request(const float *src,size_t count,size_t &n) noexcept{
    n=0;
    try{
        Reader r(src,count);
        int op=r.count(3);
        int mode=r.count(15);
        if(!op){
            Reader::need(mode==0);
            auto temp=std::make_unique<Solver>(r);
            delete world;world=temp.release();
        }else{
            Reader::need(world);
            world->stats={};
            if(op==1){
                V v=r.vec();world->read_pose(r);world->place(v);
            }else if(op==2){
                float dt=r.scalar(1.e-6f,.5f);world->read_pose(r);world->advance(dt);
            }else{r.done();Reader::need(world->ready);}
        }
        world->respond(result,mode);
        n=result.size();return result.data();
    }catch(...){return nullptr;}
}
}
#define EXPOSE extern "C" __attribute__((visibility("default")))
EXPOSE drape::Session* drape_create(){return new drape::Session;}
EXPOSE void drape_free(drape::Session *p){delete p;}
EXPOSE const float* drape_request(drape::Session *p,const float *data,size_t length,size_t *n){
    return p->request(data,length,*n);
}
