#pragma once
namespace matter {
// Internal conduction. Every edge sees the same enthalpies. Do not
// mutate either reservoir during traversal, or select one donor to pay
// for its neighbours. Proposals and settlement use integer microjoules.
struct HeatTransfer {
    struct Pair {
        int hot,cold;
        double equilibrium;
        float fraction;
        Vec hot_side,cold_side;
    };
    struct Local {
        double share=0;
        int64_t heat=0;
        Vec moment;
        int receiver=-1;
        float distance=1.e30f;
    };
    Domain& d;
    const Params& law;
    vector<Pair> pairs;
    vector<Local> local;
    vector<double> initial_k;
    bool wet=false,dry=false,external=false;

    explicit HeatTransfer(Domain& domain):d(domain),law(d.par){
        bool solid=false,liquid=false,warm=false,cold=false;
        for(auto& x:d.a){
            solid|=x.solid();liquid|=!x.solid();
            cold|=x.energy< -law.latent*x.mg;
            warm|=x.energy!=law.warm*x.mg;
        }
        if(law.dry){
            check(!liquid);
            if(!d.a.empty()){
                const auto temperature=law.temperature(d.a.front());
                dry=law.diffusivity>0&&std::any_of(d.a.begin(),d.a.end(),[&](const Cell& x){
                    return std::abs(law.temperature(x)-temperature)>1.e-5;
                });
            }
            if(dry)local.resize(d.a.size());
            return;
        }
        wet=liquid&&law.conduction>0&&(warm||solid);
        dry=solid&&law.diffusivity>0&&cold;
        if(wet||dry){
            local.resize(d.a.size());
            // All proposals read the same heat state until commit.
            initial_k.reserve(d.a.size());
            for(const auto& c:d.a)initial_k.push_back(law.temperature(c));
        }
    }
    // Signed heat that can pass from a to b before their temperatures
    // coincide. Each enthalpy uses its OWN zero at the liquidus. Sweep
    // the two melting plateaux in order, including zero-width dry laws.
    // At a common plateau keep as much of each phase history as possible.
    static double equilibrium(const Params& f,const Cell& a,const Params& g,const Cell& b){
        if(f.melt>g.melt)return -equilibrium(g,b,f,a);
        double e=double(a.energy)+double(b.energy);
        double lx=double(a.mg)*f.latent,ly=double(b.mg)*g.latent;
        double xs=double(a.mg)*f.cp_solid,ys=double(b.mg)*g.cp_solid;
        double xl=double(a.mg)*f.cp,yl=double(b.mg)*g.cp;
        double gap=double(g.melt)-f.melt;
        double lower=-ly-gap*ys,upper=gap*xl; // b at Tm(a); a at Tm(b)
        double end;
        if(e<lower-lx)end=lower+(e-lower+lx)*ys/(xs+ys);
        else if(e>upper)end=(e-upper)*yl/(xl+yl);
        else if(!gap)end=std::clamp(double(b.energy),std::max(-ly,e),std::min(0.,e+lx));
        else if(e<=lower)end=lower;
        else if(e>=upper-ly)end=e-upper;
        else end=lower+(e-lower)*ys/(xl+ys);
        return end-double(b.energy);
    }
    void offer(int i,int j,float rate,Vec axis){
        if(!(rate>0))return;
        auto& a=d.a;
        double delta=law.dry?law.temperature(a[i])-law.temperature(a[j]):initial_k[i]-initial_k[j];
        if(std::abs(delta)<1.e-8)return;
        if(delta<0){std::swap(i,j);delta=-delta;axis=-axis;}
        const auto& hot=a[i];const auto& cold=a[j];
        // Same-law reduction of equilibrium() on the piecewise-linear
        // enthalpy curve. On its plateau do only the work needed to
        // bring both to the melting point. No latent exchange at equal T.
        int64_t e=hot.energy+cold.energy,m=hot.mg+cold.mg;
        double equilibrium=e>0||e< -law.latent*m
            ?hot.energy-double(e)*(double(hot.mg)/m)
            :double(std::max(hot.energy,-cold.energy-law.latent*cold.mg));
        if(equilibrium<1.)return;
        double ca=double(hot.mg)*(hot.solid()?law.cp_solid:law.cp);
        double cb=double(cold.mg)*(cold.solid()?law.cp_solid:law.cp);
        double power=rate*std::min(ca,cb)*delta;
        float fraction=std::min(1.,law.dt*power/equilibrium);
        if(equilibrium*fraction<1.)return;
        local[i].share+=fraction;local[j].share+=fraction;
        // Proposals are made before motion. Material normals travel
        // with the receiver until settlement after the mechanical step.
        auto to_local=[&](const Cell& c,Vec n){
            return c.solid()?carrier_axes(d,c).local(n):n;
        };
        pairs.push_back({i,j,equilibrium,fraction,to_local(hot,axis),to_local(cold,-axis)});
    }
    void meet(int i,int j,float extent,Vec axis){
        if(!wet)return;
        const auto& x=d.a[i];const auto& y=d.a[j];
        if(x.solid()&&x.serial==y.serial&&x.material_mask==y.material_mask){
            // A neighbour may receive released mass regardless of which
            // hot neighbours supplied the heat. Preserve its provenance.
            auto receiver=[&](int s,int r){
                if(d.a[r].facet||d.a[r].scar>0)return;
                float distance=(x.p-y.p).norm2();
                auto& q=local[s];
                if(distance<q.distance||(distance==q.distance&&q.receiver>=0&&d.a[r].uid<d.a[q.receiver].uid)){
                    q.receiver=r;q.distance=distance;
                }
            };
            receiver(i,j);receiver(j,i);
        }
        offer(i,j,extent*law.conduction,axis);
    }
    void solid_contacts(){
        if(!dry)return;
        // Heat can cross a dry face under actual contact, even if that
        // face no longer has tensile capacity. A gap cannot conduct.
        const auto& a=d.a;
        auto patch=[&](int i,int j,float area,Vec n){
            float volume=std::min(law.volume(a[i]),law.volume(a[j]));
            float length=std::max(.22f*law.h,std::abs(n.dot(a[i].p-a[j].p)));
            offer(i,j,law.diffusivity*area/(volume*length),n);
        };
        auto cold=[&](const Cell& c){return law.dry||c.energy< -law.latent*c.mg;};
        d.grid.visit<Grid::Join>(a,2.15f*law.h,[&](int i,int j,Vec delta,float d2){
            const auto& x=a[i];const auto& y=a[j];
            if((!cold(x)&&!cold(y))||!d.reaches(x,y,delta,d2))return;
            Patch face;
            if(common_section(d,i,j,face))patch(i,j,face.area,face.normal);
        });
        if(d.facets.empty())return;
        for(int i=0;i<int(a.size());i++)if(a[i].facet){
            const auto& x=a[i];const auto& f=d.facets[x.facet-1];
            for(int j=0;j<int(a.size());j++){
                const auto& y=a[j];
                if(!y.solid()||(y.facet&&j<=i)||(!cold(x)&&!cold(y)))continue;
                Patch face;
                if(y.facet){
                    if(!shared_face(x,f,y,d.facets[y.facet-1],face))continue;
                }else if(!film_section(x,f,y,d,face))continue;
                patch(i,j,face.area,face.normal);
            }
        }
    }
    void phase(int i){
        auto& c=d.a[i];const auto& entry=local[i];
        int64_t amount=c.solid()?c.mg-(std::max<int64_t>(0,-c.energy)+law.latent-1)/law.latent:
                            std::min<int64_t>(c.mg,-c.energy/law.latent);
        if(amount<=0)return;
        int target=entry.receiver;
        Vec n=entry.moment.unit();
        if(c.solid())n=carrier_axes(d,c).world(n);
        if(n.norm2()<.5f)n=c.normal;
        if(n.norm2()<.5f)return;
        auto& a=d.a;
        if(target>=0){
            auto& other=a[target];
            if(!wet_pair(d,c,other)||(other.p-c.p).dot(n)<0||
                (other.p-c.p).norm2()>sq(1.36f*law.h)||other.mg+amount>2.1f*law.rho*std::pow(law.h,3)*1.e6||
                (other.solid()?other.energy> -other.mg*law.latent:other.energy<0))target=-1;
        }
        // Sub-grid phase fractions stay in the local enthalpy, never
        // as a credit against a donor which may no longer be present.
        if(target<0&&amount<c.mg){
            // Passive cooling without a receiving face cannot resolve a
            // separate moving platelet every time heat crosses the same
            // contact. Retain the mush in this carrier until its smallest
            // dimension is resolvable. A continuous growing surface and
            // the last remainder of a donor are never quantised.
            if(a.size()>=point_limit||!law.resolves_split(c,amount))return;
        }
        Vec spin,separation;
        Cell moved=c;
        moved.mg=amount;
        moved.energy=c.solid()?0:-amount*law.latent;
        if(amount==c.mg)moved.energy=c.energy;
        if(c.solid()){
            spin=local_spin(d,c);
            if(c.facet){
                separation=d.erode(i,moved,c.p+n*d.facets[c.facet-1].shell.radius*2);
            }else{
                float side=n.dot(c.normal)<0?-.5f:.5f;
                separation=c.normal*(side*law.depth(c));
                moved.p+=separation*(float(c.mg-amount)/c.mg);
                moved.rest=moved.p;moved.area=0;
            }
        }else{
            moved.area=std::pow(law.volume(c),2.f/3.f);
            moved.normal=moved.chart_normal=n;
            moved.tangent=tangent_basis(n,c.tangent).x;
            float fraction=float(c.mg-amount)/c.mg;
            separation=n*(.5f*(law.volume(c)*fraction/moved.area+law.depth(moved)));
            moved.p+=separation*fraction;
            moved.rest=moved.p;moved.wet=1;
        }
        d.distribute(i,target,moved,c.energy,separation,spin);
    }
    void commit(){
        if(pairs.empty()&&!external)return;
        auto& a=d.a;
        for(auto& p:pairs){
            auto& x=local[p.hot];auto& y=local[p.cold];
            double scale=std::max({1.,x.share,y.share});
            int64_t q=int64_t(p.equilibrium*p.fraction/scale);
            if(!q)continue;
            x.heat-=q;y.heat+=q;
            x.moment+=p.hot_side*float(q);
            y.moment+=p.cold_side*float(q);
        }
        vector<int> crossings;
        for(int i=0;i<int(local.size());i++){
            auto& c=a[i];auto q=local[i].heat;
            c.energy+=q;
            if(law.dry)continue;
            if((q>0&&c.solid()&&c.energy> -c.mg*law.latent)||
               (q<0&&!c.solid()&&c.energy<0))crossings.push_back(i);
        }
        std::sort(crossings.begin(),crossings.end(),[&](int i,int j){return a[i].uid<a[j].uid;});
        for(int i:crossings)phase(i);
        if(d.dirty)a.erase(std::remove_if(a.begin(),a.end(),[](auto& x){return !x.mg;}),a.end());
    }
};
}
