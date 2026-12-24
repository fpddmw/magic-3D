#pragma once
namespace matter {
// Mixed-mode cohesive law. On unloading the surviving secant stiffness
// remains. At the end of the triangular traction/separation law the
// irreversible work per original area equals the material fracture energy.
struct Cohesion {
    SectionMesh& mesh;
    Structure& w;
    Domain& d;
    vector<uint32_t> events;
    vector<float> spent_work;
    bool opened=false;
    explicit Cohesion(SectionMesh& m):mesh(m),w(m.w),d(m.d),events(d.a.size()),
        spent_work(d.a.size()){}

    Seam& remember(CutSample& f){
        if(f.history<0){
            f.history=int(d.seams.size());
            d.seams.emplace_back();
        }
        // A partly eroded section can be smaller and have shifted
        // since the first damage. Keep its work and the current rim.
        auto& s=d.seams[f.history];s.key=f.key;s.area=f.area;
        auto record=[&](int i,Vec n){
            auto& c=d.a[i];auto frame=carrier_axes(d,c);
            bool first=c.uid==uint32_t(f.key>>32);
            (first?s.first:s.second)=c.rest+frame.local(f.point-c.p);
            (first?s.out_first:s.out_second)=frame.local(n);
        };
        record(f.a,f.n);record(f.b,-f.n);
        return s;
    }

    void witness(int i,const Seam& s,bool cut){
        auto& c=d.a[i];
        if(cut||(!c.scar&&s.loss>c.damage)){
            bool first=c.uid==uint32_t(s.key>>32);
            c.cleavage=first?s.out_first:s.out_second;
            c.cut_offset=c.cleavage.dot(first?s.first:s.second);
        }
        c.damage=std::max(c.damage,s.loss);
        if(cut){
            c.scar=1;c.face_id=s.face;
            // A fresh lip changes every incident section and the local
            // collision solid. Later rigid motion changes neither.
            c.motion|=Cell::reshaped;
            ++c.revision;
        }
    }

    float weaken(CutSample& f,const Link& e,Vec u,Vec turn){
        Cell& left=d.a[f.a];Cell& right=d.a[f.b];
        // Strength refers to an intact area. Resolving on its average
        // normal avoids reading each oblique quadrature chord as a crack.
        float align=.5f*(std::abs(left.normal.dot(e.n))+std::abs(right.normal.dot(e.n)));
        // A burnt cross section can still carry a small residual load.
        // Changing the material never selects the cut or applies a force.
        float surviving=std::min(left.bound.intact(),right.bound.intact());
        float weak=(1-w.bias*sq(align)*.85f)*(.012f+.988f*sq(surviving));
        float tension=w.strength*weak,shear=w.shear*weak;
        float resistance=.5f*(w.hardness(left)+w.hardness(right));
        // A ductile section flows before tearing. Loss of ultimate load
        // capacity is slower than the fall of its elastic limit.
        float ultimate=std::sqrt(resistance);
        tension*=ultimate;shear*=ultimate;
        float stiffness=e.modulus/e.span;
        float ratio2=0,energy=0;
        auto evaluate=[&](Vec v){
            float normal=v.dot(e.n);
            float shear2=std::max(0.f,v.norm2()-normal*normal);
            float test=sq(normal*stiffness/(normal>0?tension:w.crush*ultimate))+
                       shear2*sq(Compliance::mu*stiffness/shear);
            if(test>ratio2){
                ratio2=test;
                energy=.5f*stiffness*(normal*normal+Compliance::mu*shear2);
            }
        };
        Vec gap=u+turn.cross(f.point-e.point);
        evaluate(gap);
        // Evaluate the finite section, including bending at its rim.
        for(Vec p:mesh.polygons[f.polygon])evaluate(gap+turn.cross(p-f.point)*.67f);
        float ratio=std::sqrt(ratio2);
        left.stress=std::max(left.stress,ratio);
        right.stress=std::max(right.stress,ratio);
        if(ratio<=1||f.loss>=1)return 0;
        float peak_work=energy/ratio2;
        float critical=std::max(1.001f,w.toughness*weak/std::max(1.e-9f,peak_work));
        float progress=sat((ratio-1)/(critical-1));
        float loss=sat(1-(1-progress)/ratio);
        if(loss<=f.loss+1.e-6f&&progress<1)return 0;
        auto& history=remember(f);
        float spent=std::max(history.spent,progress*std::max(peak_work,w.toughness*weak));
        float consumed=(spent-history.spent)*f.area;
        d.mechanics.dissipated+=consumed;
        spent_work[left.body-1]+=consumed;
        history.spent=spent;
        float increment=loss-f.loss;
        f.loss=history.loss=loss;
        if(loss>=1){
            int k=left.body-1;
            // An over-limit trial opening is not stored elastic energy.
            // Bound the recoverable part by the last intact stiffness
            // and by the work left after creating this surface.
            f.recoverable=std::clamp(increment*energy*f.area-consumed,0.f,increment*peak_work*f.area);
            f.peak_density=peak_work/e.span;
            if(!events[k])events[k]=++d.mechanics.sequence;
            history.face=events[k];
            d.open_edges.push_back(f.key);
            opened=true;
        }
        witness(f.a,history,loss>=1);
        witness(f.b,history,loss>=1);
        return increment;
    }
    float update(const Component& c,const vector<Wrench>& x){
        float change=0;
        for(int i=c.begin_link;i<c.end_link;++i){
            auto& e=mesh.links[i];
            if(e.area_live<=0)continue;
            Vec u=e.gap(x[e.a],x[e.b]),turn=x[e.b].m-x[e.a].m;
            float lost=0;
            for(int k=e.first;k<e.first+e.count;k++){
                auto& f=mesh.faces[mesh.order[k]];
                if(f.loss<1)lost+=f.area*weaken(f,e,u,turn);
            }
            if(lost>0)mesh.integrate(e);
            change=std::max(change,lost/e.area);
        }
        return change;
    }
};
}
