#pragma once
namespace matter {
// Small-strain, co-rotating compliance of finite material sections.
// The rigid degrees of freedom have already been advanced. Nodes do
// not become game objects, colliders or additional sources of impulse.
struct Compliance {
    SectionMesh& mesh;
    Structure& w;
    Domain& d;
    float inverse_time;
    // Transverse rigidity for an isotropic solid with Poisson ratio .3.
    static constexpr float mu=1.f/2.6f;
    struct Diagonal {
        float p=0;
        Tensor r;
        Basis inverse;
        Wrench apply(Wrench q)const{return {q.f/p,inverse.world(q.m)};}
    };
    vector<Diagonal> inv;
    vector<Wrench> x,b,r,z,p,q;
    explicit Compliance(SectionMesh& m):mesh(m),w(m.w),d(m.d),inverse_time(1/sq(d.par.dt)){
        size_t n=m.nodes.size();
        x.resize(n);b.resize(n);r.resize(n);z.resize(n);p.resize(n);q.resize(n);inv.resize(n);
        // Backward relaxation of the local modes. Keep elastic strain
        // across a change of pose, never across loss of a witness.
        for(int i:m.cells){
            int k=m.assignment[i];auto& c=d.a[i];
            Vec previous=carrier_axes(d,c).world(c.flex);
            x[k]+=Wrench::at(c.p-m.nodes[k].center,previous)*(c.mg*1.e-6f);
        }
        for(int i=0;i<int(n);i++){
            auto& node=m.nodes[i];
            b[i]=node.load+x[i]*inverse_time;
            x[i]={x[i].f/node.mass,node.inertia.inverse().world(x[i].m)};
        }
    }
    // An isotropic deviatoric response plus the normal part. Positive
    // gap pulls on the first element. The Hessian uses the opposite sign.
    static Vec traction(Vec u,Vec n){return u*mu+n*((1-mu)*n.dot(u));}
    static Tensor scale(Tensor t,float k){
        return {t.xx*k,t.yy*k,t.zz*k,t.xy*k,t.xz*k,t.yz*k};
    }
    void diagonal(const Component& c){
        for(int i=c.first;i<c.end;i++){
            auto& n=mesh.nodes[i];
            inv[i].p=n.mass*inverse_time;
            inv[i].r=scale(n.inertia,inverse_time);
        }
        for(int i=c.begin_link;i<c.end_link;i++){
            auto& e=mesh.links[i];
            float k=e.modulus*e.area_live/e.span;
            const auto& t=e.moment;
            auto add=[&](Diagonal& a,Vec r){
                a.p+=k;a.r.add(r,k,0);
                float f=e.modulus/e.span;
                a.r.xx+=t.xx*f;a.r.yy+=t.yy*f;a.r.zz+=t.zz*f;
                a.r.xy+=t.xy*f;a.r.xz+=t.xz*f;a.r.yz+=t.yz*f;
            };
            add(inv[e.a],e.r);add(inv[e.b],e.s);
        }
        for(int i=c.first;i<c.end;i++)inv[i].inverse=inv[i].r.inverse();
    }
    void multiply(const Component& c,const vector<Wrench>& v){
        for(int i=c.first;i<c.end;i++){
            auto& n=mesh.nodes[i];
            q[i]=Wrench{v[i].f*n.mass,n.inertia.apply(v[i].m)}*inverse_time;
        }
        for(int i=c.begin_link;i<c.end_link;i++){
            auto& e=mesh.links[i];
            float k=e.modulus*e.area_live/e.span;
            const auto& a=v[e.a];const auto& b=v[e.b];
            Vec force=traction(e.gap(a,b),e.n)*k;
            Vec torque=e.moment.apply(b.m-a.m)*(e.modulus/e.span);
            q[e.a]-=Wrench{force,e.r.cross(force)+torque};
            q[e.b]+=Wrench{force,e.s.cross(force)+torque};
        }
    }
    double update(const Component& c){
        double length=0;
        for(int i=c.first;i<c.end;i++){
            z[i]=inv[i].apply(r[i]);
            length+=r[i].dot(z[i]);
        }
        return length;
    }
    void solve(const Component& c,int iterations){
        diagonal(c);
        multiply(c,x);
        for(int i=c.first;i<c.end;i++)r[i]=b[i]-q[i];
        double residual=update(c),goal=std::max(1.e-13,residual*1.e-7);
        std::copy(z.begin()+c.first,z.begin()+c.end,p.begin()+c.first);
        for(int j=0;j<iterations&&residual>goal;j++){
            multiply(c,p);
            double product=0;
            for(int i=c.first;i<c.end;i++)product+=q[i].dot(p[i]);
            if(product<1.e-22)break;
            float alpha=float(residual/product);
            for(int i=c.first;i<c.end;i++){
                x[i]+=p[i]*alpha;r[i]-=q[i]*alpha;
            }
            double next=update(c);
            float fraction=float(next/residual);
            for(int i=c.first;i<c.end;i++)p[i]=z[i]+p[i]*fraction;
            residual=next;
        }
    }
    void publish(){
        for(int i:mesh.cells){
            auto& c=d.a[i];int k=mesh.assignment[i];
            Vec displacement=x[k].at(c.p-mesh.nodes[k].center);
            // The linearization is valid below a fraction of a local
            // thickness. Beyond that range release must be rigid motion.
            float reach=c.facet?std::min(w.length,d.facets[c.facet-1].shell.radius):std::min(d.par.depth(c),d.par.h);
            c.flex=carrier_axes(d,c).local(displacement.limit(.12f*reach));
            d.mechanics.max_flex=std::max(d.mechanics.max_flex,c.flex.length());
        }
        for(auto& e:mesh.links){
            Vec jump=e.gap(x[e.a],x[e.b]);
            Vec turn=x[e.b].m-x[e.a].m;
            float energy=jump.dot(traction(jump,e.n))*e.area_live+turn.dot(e.moment.apply(turn));
            d.mechanics.potential+=.5f*energy*e.modulus/e.span;
        }
    }
};
}
