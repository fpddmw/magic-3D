#pragma once
namespace matter {
// Co-rotating viscoplastic flow. Integrate the excess traction on the
// same finite sections used for damage. Project the increments through
// the connected stiffness matrix so unloaded neighbours can follow.
// A material which specifies no yield curve pays for none of this.
struct RestChange {
    SectionMesh& mesh;
    Domain& d;
    const Island& g;
    struct Seat {int i,j,front,back;Vec point;float area;};
    vector<Seat> patches;
    vector<int> parent;
    vector<Cell> old;
    vector<Crystal> shapes;
    vector<int> shape;
    Vec angular;
    float rotation_energy=0;
    int root(int i){
        while(parent[i]!=i){parent[i]=parent[parent[i]];i=parent[i];}
        return i;
    }
    RestChange(SectionMesh& m,const Island& body):mesh(m),d(m.d),g(body){
        vector<int> ord(d.a.size(),-1);
        for(int i:g.members){
            const auto& c=d.a[i];ord[i]=int(old.size());
            old.push_back(c);
            shape.push_back(c.facet?int(shapes.size()):-1);
            if(c.facet)shapes.push_back(d.facets[c.facet-1]);
            angular+=((c.p-g.p).cross(c.v-g.linear)+c.angular)*(c.mg*1.e-6f);
        }
        rotation_energy=.5f*angular.dot(g.spin);
        parent.resize(shapes.size()*wall_limit);
        for(int i=0;i<int(parent.size());++i)parent[i]=i;
        for(int i:g.members)for(int j:mesh.adjacent[i]){
            if(i>=j)continue;
            auto& a=d.a[i];auto& b=d.a[j];
            if(!a.facet||!b.facet)continue;
            Patch edge;
            if(!shared_face(a,d.facets[a.facet-1],b,d.facets[b.facet-1],edge))continue;
            int u=shape[ord[i]]*wall_limit+edge.face,v=shape[ord[j]]*wall_limit+edge.back;
            parent[root(u)]=root(v);
            patches.push_back({ord[i],ord[j],u,v,edge.point,edge.area});
        }
    }
    void rollback(){
        for(int j=0;j<int(old.size());++j){
            d.a[g.members[j]]=old[j];
            if(old[j].facet)d.facets[old[j].facet-1]=shapes[shape[j]];
        }
    }
    // A wall may be shared with several smaller neighbours. They must
    // all see one plane after the move, including at a T junction.
    bool conform(){
        struct Fit {Vec p,n;float area=0;};
        vector<Fit> fit(parent.size());
        for(auto& q:patches){
            Fit& seam=fit[root(q.front)];
            auto add=[&](int j,int key){
                auto& a=d.a[g.members[j]];auto& f=d.facets[a.facet-1];
                auto& before=shapes[shape[j]];
                Vec p=f.origin(a)+f.axes.world(before.local(old[j],q.point));
                Vec n=f.axes.world(before.shell.planes[key%wall_limit].n);
                if(n.dot(seam.n)<0)n=-n;
                seam.n+=n*q.area;seam.p+=p*q.area;seam.area+=q.area;
            };
            add(q.i,q.front);add(q.j,q.back);
        }
        double volume=0,measured=0;
        for(int j=0;j<int(old.size());++j)if(old[j].facet){
            auto& a=d.a[g.members[j]];auto& f=d.facets[a.facet-1];
            Vec origin=f.origin(a);
            Planes bounds;bounds.copy(f.shell);
            for(int k=0;k<bounds.count;++k){
                auto& plane=bounds.plane[k];auto& target=fit[root(shape[j]*wall_limit+k)];
                if(!target.area)continue;
                Vec n=f.axes.local(target.n.unit());
                if(n.dot(plane.n)<0)n=-n;
                plane={n,n.dot(f.axes.local(target.p/target.area-origin))};
            }
            float range=4*(f.shell.center.length()+f.shell.radius);
            if(!bounds.intersect(f.shell,range))return false;
            float v=d.par.volume(a);
            if(std::abs(f.shell.volume-v)>.075f*v)return false;
            measured+=f.shell.volume;volume+=v;
            // Keep the original material origin on its frame as the
            // geometric centroid moves inside the clipped volume.
            f.place(a,origin);
        }
        return std::abs(measured-volume)<=.012*volume;
    }
    bool apply(const vector<Wrench>& inc,const vector<float>& strain,float scale,float work){
        for(int i:g.members){
            auto& c=d.a[i];int k=mesh.assignment[i];
            auto shift=inc[k]*scale;
            auto center=mesh.nodes[k].center;
            // Cayley rotation keeps the axes orthogonal even when the
            // incremental angle is much smaller than a screen pixel.
            auto turn=[&](Vec v){
                Vec t=shift.m.cross(v);
                return v+(t+shift.m.cross(t)*.5f)/(1+.25f*shift.m.norm2());
            };
            auto point=[&](Vec v){return center+shift.f+turn(v-center);};
            c.p=point(c.p);
            c.normal=turn(c.normal).unit();c.tangent=turn(c.tangent).unit();
            c.plastic=std::min(mesh.w.limit,c.plastic+strain[k]*scale);
            ++c.revision;
            if(c.feed_key){c.feed_origin=point(c.feed_origin);c.feed_axis=turn(c.feed_axis);}
            if(c.facet){
                auto& f=d.facets[c.facet-1];f.site=point(f.site);
                f.aimed=turn(f.aimed);f.axes=tangent_basis(c.normal,c.tangent);
            }
        }
        if(!shapes.empty()&&!conform())return false;
        Vec offset;
        for(int i:g.members)offset+=(d.a[i].p-g.p)*float(double(d.a[i].mg)/g.mg);
        Tensor inertia;
        for(int i:g.members){
            auto& c=d.a[i];
            c.p-=offset;
            if(c.facet)d.facets[c.facet-1].site-=offset;
            if(c.feed_key)c.feed_origin-=offset;
            inertia.add(c.p-g.p,c.mg*1.e-6f,intrinsic_moment(d,c));
            c.motion=(c.motion&~LEASED)|FLOWING|Cell::reshaped;
        }
        // A flow update cannot invent a crack or transport an old
        // impulse a second time. Retry smaller if a thin rim is lost.
        for(int i:g.members)for(int j:mesh.adjacent[i])if(i<j){
            Patch q;
            if(!section_at(d,i,j,q))return false;
        }
        Vec spin=inertia.inverse().world(angular);
        float cost=.5f*angular.dot(spin)-rotation_energy;
        if(cost>work+1.e-6f)return false;
        d.mechanics.dissipated+=std::max(0.f,work-cost);
        for(int i:g.members){
            auto& c=d.a[i];c.v=g.linear+spin.cross(c.p-g.p);
            c.angular=spin*intrinsic_moment(d,c);
        }
        d.dirty=true;
        return true;
    }
};
static void permanent_strain(Compliance& elastic,const vector<uint32_t>& opened){
    auto& m=elastic.mesh;auto& w=m.w;auto& d=m.d;
    auto bodies=inventory(d);
    vector<int> index(d.a.size());
    for(int i=0;i<int(bodies.size());++i)index[d.a[bodies[i].anchor].body-1]=i;
    vector<float> strain(m.nodes.size());
    std::unique_ptr<Compliance> projection;
    const float rate=1-std::exp(-d.par.dt/w.relaxation);
    for(auto& part:m.components){
        if(opened[part.body-1]||part.begin_link==part.end_link)continue;
        bool active=false;
        for(int i=part.begin_link;i<part.end_link;++i){
            auto& e=m.links[i];if(e.area_live<=0)continue;
            const auto& a=elastic.x[e.a];const auto& b=elastic.x[e.b];
            Vec slip=e.gap(a,b),turn=b.m-a.m;
            float portion=0,increment=0;
            for(int j=e.first;j<e.first+e.count;++j){
                auto& f=m.faces[m.order[j]];if(f.loss>=1)continue;
                auto& u=d.a[f.a];auto& v=d.a[f.b];
                float used=.5f*(u.plastic+v.plastic)/w.limit;
                float strength=.5f*(w.hardness(u)+w.hardness(v))*w.yield*(1+2*used);
                float equivalent=0;
                for(Vec p:m.polygons[f.polygon]){
                    Vec traction=Compliance::traction(slip+turn.cross(p-e.point),e.n);
                    float n=e.n.dot(traction);
                    equivalent=std::max(equivalent,3*traction.norm2()-2*n*n);
                }
                float trial=std::sqrt(equivalent)/e.span;
                if(trial*e.modulus<=strength)continue;
                float delta=std::min(std::max(0.f,w.limit*(1-used)),rate*(trial-strength/e.modulus));
                increment=std::max(increment,delta);
                portion+=delta/trial*(f.area*(1-f.loss)/e.area_live);
            }
            if(portion<1.e-5f)continue;
            if(!projection){
                projection=std::make_unique<Compliance>(m);
                projection->b.assign(m.nodes.size(),{});projection->x.assign(m.nodes.size(),{});
            }
            active=true;
            strain[e.a]=std::max(strain[e.a],increment);
            strain[e.b]=std::max(strain[e.b],increment);
            float k=e.modulus*portion/e.span;
            Vec force=Compliance::traction(slip,e.n)*(k*e.area_live),torque=e.moment.apply(turn)*k;
            projection->b[e.a]-=Wrench{force,e.r.cross(force)+torque};
            projection->b[e.b]+=Wrench{force,e.s.cross(force)+torque};
        }
        if(!active)continue;
        projection->solve(part,64);
        auto& move=projection->x;
        float scale=1;
        for(int i=part.first;i<part.end;++i){
            scale=std::min(scale,.025f/std::max(1.e-7f,move[i].m.length()));
            scale=std::min(scale,.085f*w.length/std::max(1.e-8f,move[i].f.length()));
        }
        auto& body=bodies[index[part.body-1]];
        inertia(d,body);
        RestChange plan(m,body);
        // Plastic power is bounded by released elastic potential.
        double linear=0,quadratic=0;
        for(int i=part.begin_link;i<part.end_link;++i){
            auto& e=m.links[i];if(e.area_live<=0)continue;
            Vec gap=e.gap(move[e.a],move[e.b]),turn=move[e.b].m-move[e.a].m;
            Vec force=Compliance::traction(gap,e.n)*e.area_live,moment=e.moment.apply(turn);
            float k=e.modulus/e.span;
            auto& a=elastic.x[e.a];auto& b=elastic.x[e.b];
            linear+=k*(force.dot(e.gap(a,b))+moment.dot(b.m-a.m));
            quadratic+=.5f*k*(force.dot(gap)+moment.dot(turn));
        }
        for(int attempt=0;attempt<5;++attempt,scale*=.5f){
            float work=float(scale*(linear-scale*quadratic));
            if(work<=1.e-9f)break;
            if(plan.apply(move,strain,scale,work)){
                for(int i=part.first;i<part.end;++i)elastic.x[i]-=move[i]*scale;
                break;
            }
            plan.rollback();
        }
    }
}
}
