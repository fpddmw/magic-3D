#pragma once
#include "gas_transport.hpp"
#include "transport.hpp"
#include "live_flame.hpp"
namespace matter {
// One reaction domain per active Air, staged with the same material owners
// as the heat/contact solve. Only exchanged quantities enter the receipt.
// Wood, supplied gas and paid creation all deliver to the same fire.
struct ReactingAir: GasTransport {
    static constexpr float water_j_mg=2.26f,pyro_j_mg=.36f;
    float fuel_j_mg=0;
    static constexpr float room=288.f;
    // Width of a flame's contact footprint in world space. Surface
    // quadrature, sweeping and absorption use the same length.
    static constexpr float footprint=.108f;
    // Effective thickness of the exposed, fast-heating layer. The
    // underlying piece retains the same mass, heat and ignition law.
    static constexpr float rind=.00050f;
    LiveFlame fire;
    struct Law {
        float fraction,carbon,onset,flux,moisture;
        explicit Law(Reader& r):fraction(r.real()),carbon(r.real()),onset(r.real()),flux(r.real()),moisture(r.real()){
            check(fraction>=0&&fraction<=.96f&&carbon>=0&&carbon<=.8f&&onset>=375&&onset<=2000&&
                flux>0&&flux<=5&&moisture>=0&&moisture<=.85f);
        }
    };
    struct Feed {Vec p;float radius,j,mg;Vec velocity;bool excite,conditional,create;};
    vector<uint8_t> accepted;
    struct Skin {
        Vec p,n,edge;
        float area;
        int gas;
    };
    struct Surface {
        MotionStep* m;
        int index,owner,first,last;
        float area;
        Cell& point()const{return m->a[index];}
        float bulk()const{return float(m->par.temperature(point()));}
        // Invert the same exposed volume used by exchange(). Resolve
        // location at the material point, not the whole fuel object. A
        // thin point that heated through has no colder second surface.
        float coverage()const{
            auto& c=point();
            if(!c.bound.basis||c.bound.skin>=1)return 1;
            return std::min(1.f,c.bound.skin*m->par.volume(c)/(rind*area));
        }
        float temperature()const{
            auto& c=point();
            return c.bound.exterior(bulk(),c.mg*1.e-6f*m->par.cp_solid);
        }
    };
    struct Glow {
        Vec moment,drift;
        float radiant=0,release=0,mobile=0,reacted=0;
        int first=-1;
        void add(Vec p,float j,float luminous,float fraction){
            moment+=p*luminous;release+=luminous;radiant+=j*fraction;
        }
    };
    // Point observations of the same release accumulated by Glow. Not a
    // second inventory. A mobile portion may be compacted or entirely gone
    // by the time a reader asks what it released during this interval.
    struct Emission {Vec p;float j;Vec v;float mobile;};
    struct Entry {Emission value;int next;};
    vector<Entry> emissions;
    void emit(int i,Vec p,Vec v,float j,bool moving){
        if(j<=0)return;
        auto& g=glow[i];
        emissions.push_back({{p,j,v,moving?1.f:0.f},g.first});
        g.first=int(emissions.size()-1);
        g.add(p,j,j,moving?.43f:.53f);
        if(moving){g.drift+=v*j;g.mobile+=j;}
    }
    struct Cinder {
        Vec p,v;
        float heat,mg,cp; // carried material, in J and J/(mg K)
        float temperature()const{return room+heat/(cp*mg);}
    };
    struct Change {
        int64_t loss=0,heat=0,volatile_mg=0,carbon=0,water=0,remaining=0;
    };
    // Water already has an owner for its gas phase. Transfer to that
    // owner after all contacts settle, never into the combustion products.
    vector<Domain::Vaporize> vapours;
    vector<Cinder> embers;
    vector<Glow> glow;
    vector<phenomena::Request> shares;
    vector<Change> changes;
    float dt=0;
    uint64_t generation=0;
    double direct=0,extracted=0,flaming=0,smoulder=0,emitted=0,discard=0;
    double feed=0,burned=0,moisture=0,latent=0,reference=0;
    double fuel=0,soot=0,energy=0,steam=0;
    double peak_k=room,peak_w=0,ash=0,carried=0,ember_heat=0;
    uint32_t seed=317153;
    // Instantaneous excess, relative to incoming fresh gas at room K.
    float temperature(int i)const{return room+mix[i].heat/capacity;}
    Vec origin(const Air& a,int i)const{
        return glow[i].release>1.e-9f?glow[i].moment/glow[i].release:a.position[i];
    }
    static void receive(Surface s,Vec inward,int64_t heat){
        if(!heat)return;
        auto& p=*s.m->heat;
        p.external=true;
        if(p.local.empty())p.local.resize(s.m->n);
        auto& c=s.point();
        auto v=c.solid()?carrier_axes(s.m->d,c).local(inward):inward;
        p.local[s.index].heat+=heat;
        p.local[s.index].moment+=v*float(std::abs(heat));
    }
    // Measure exposed facets, then sample the adjacent open side. Internal
    // cuts remain sealed while two pieces are still touching.
    static void surfaces(const Air& a,const Air::Barriers& walls,MotionStep& m,int k,const Law& law,
                         vector<Surface>& surface,vector<Skin>& skin){
        for(int i=0;i<m.n;i++){
            auto& c=m.a[i];
            if(law.fraction>0&&!c.bound.basis){
                check(m.par.dry&&c.facet);
                auto& b=c.bound;
                b.moisture=uint32_t(c.mg*double(law.moisture));
                b.basis=b.raw=uint32_t((c.mg-b.moisture)*double(law.fraction));
            }
            int begin=int(skin.size());
            float area=0;
            auto offer=[&](Vec p,Vec n,float area_m2){
                if(area_m2<1.e-8f||p.y<m.par.bed+.00006f)return;
                // The cell centre can fall behind a lip even when the
                // actual face is in open air. Look first at its immediate
                // exterior. Never spawn on the far side of a thin wall.
                Vec start=p+n*.00006f;
                auto blocked=[&](Vec to){
                    return walls.blocked(start,to,[&](const Air::Block& b){
                        if(b.member==k+1&&b.uid==c.uid)return false;
                        if(!c.solid()&&b.member<0&&b.contains(start))return false;
                        return Air::cuts(b,start,to-start);
                    });
                };
                Vec edge=p+n*std::min(.012f,a.h*.21f);
                if(!a.inside(edge)||blocked(edge))return;
                int j=walls.vent(edge,a.cell(edge));
                if(j<0)return;
                if(c.facet){
                    Vec probe=p+n*.00015f;
                    for(int t=0;t<m.n;t++){
                        auto& b=m.a[t];
                        if(i==t||!b.facet)continue;
                        auto& f=m.facets[b.facet-1];
                        if((probe-b.p).norm2()>sq(f.shell.radius+.0003f))continue;
                        int plane=0;
                        if(f.shell.gap(f.local(b,probe),plane)<.00002f)return;
                    }
                }
                skin.push_back({p,n,edge,area_m2,j});area+=area_m2;
            };
            if(c.facet){
                auto& f=m.facets[c.facet-1];auto& s=f.shell;
                for(int u=0;u<s.count;u++){
                    int b=s.start(u),end=s.ends[u];
                    Vec p=f.vertex(c,b),moment;
                    float total=0;
                    for(int v=b+2;v<end;v++){
                        Vec q=f.vertex(c,v-1),t=f.vertex(c,v);
                        float w=.5f*(q-p).cross(t-p).length();
                        moment+=(p+q+t)*(w/3);total+=w;
                    }
                    if(total<=1.e-8f)continue;
                    Vec center=moment/total,n=f.axes.world(s.planes[u].n);
                    float radius2=0;
                    for(int v=b;v<end;v++)
                        radius2=std::max(radius2,(f.vertex(c,v)-center).norm2());
                    // A long sliver can miss a moving flame even if its
                    // area is small. Integrate the polygon itself. Refine
                    // only while its face centre is a poor witness.
                    if(radius2<=sq(.68f*footprint)){
                        offer(center,n,total);continue;
                    }
                    auto triangle=[&](auto&& self,Vec a,Vec b,Vec c,float area,int depth)->void{
                        float ab=(a-b).norm2(),ac=(a-c).norm2(),bc=(b-c).norm2();
                        if(!depth||std::max({ab,ac,bc})<=sq(1.28f*footprint)){
                            offer((a+b+c)/3,n,area);return;
                        }
                        if(ac>ab&&ac>bc)std::swap(b,c);
                        else if(bc>ab)std::swap(a,c);
                        Vec m=(a+b)*.5f;
                        self(self,a,m,c,area*.5f,depth-1);
                        self(self,m,b,c,area*.5f,depth-1);
                    };
                    for(int v=b+2;v<end;v++){
                        Vec q=f.vertex(c,v-1),r=f.vertex(c,v);
                        triangle(triangle,p,q,r,(q-p).cross(r-p).length()*.5f,5);
                    }
                }
            }else if(c.solid()){
                float r=m.par.reach(c),thickness=m.par.depth(c);
                for(float sign:{-1.f,1.f})offer(c.p+c.normal*(.5f*thickness*sign),c.normal*sign,c.area);
                auto basis=carrier_axes(m.d,c);
                for(Vec n:{basis.x,-basis.x,basis.z,-basis.z})offer(c.p+n*r,n,r*thickness*1.414f);
            }else{
                float r=m.par.reach(c);
                Vec n=c.normal.norm2()>.5f?c.normal:Vec{0,1,0};
                offer(c.p+n*r,n,4*r*r*(c.dispersed()?1.f:std::max(.08f,c.wet)));
            }
            if(c.bound.basis){
                // A hot face cools into its own bulk even if later covered.
                // Keep only recent, still available heat. No second debit.
                auto& b=c.bound;
                float cap=m.par.cp_solid*c.mg*1.e-6f;
                float warm=std::max(0.f,float(c.energy*1.e-6)-cap*room);
                b.recent_j=std::min(b.recent_j,warm)*std::exp(-m.par.dt*.46f);
                if(area>0){
                    // A fresh surface starts uniform. Subsequent hot
                    // footprints are carried by the point, even in motion.
                    if(!b.recent_j)b.skin=std::min(1.f,area*rind/m.par.volume(c));
                }
            }
            if(area>0)surface.push_back({&m,i,k,begin,int(skin.size()),area});
        }
    }
    // Each source pays for the integral over its distribution. Moving a
    // source never teleports already released gas. Closed faces shadow it.
    void supply_at(const Air::Barriers& walls,Feed f,vector<Air::Transfer>& loads){
        const Air& a=walls.a;
        struct Tap {int i;float w;Vec p;};
        vector<Tap> taps;
        float sum=0;
        // A narrow aperture repeatedly deposited on cell centres splits
        // a steady jet into parallel rails. Resolve its central moments
        // in source space. The seven equal points integrate the radial
        // (1-r²)² kernel through second order, independent of orientation.
        // Turn the quadrature, not the velocity or the source. No position
        // is moved through an obstacle to complete the stencil.
        // Air owns gas deposits. A flame aperture instead belongs to
        // the moving fire: keep its moments and spacing in source space.
        float spacing=std::max(1.5f*FlameFlow::width,.25f*f.radius);
        float resolved=f.create?fade(1.25f,2.25f,f.radius/spacing):1.f;
        auto offer=[&](int i,Vec p,float w){
            // A moving release occupies its true point, just like a
            // burning surface. Only gas deposits require an open centre.
            if(w<=0||(!f.create&&(a.solid[i]||a.reach(f.p,p)<1))||walls.separates(f.p,p))return;
            sum+=w;taps.push_back({i,w,p});
        };
        if(resolved<1){
            auto point=[&](Vec p){
                if(a.inside(p))offer(a.cell(p),p,(1.f-resolved)/7.f);
            };
            point(f.p);
            float u=float(a.generation%4096)*(2.f*pi/4096.f);
            Vec e{std::cos(1171*u),std::sin(1171*u),0};
            Vec b{-e.y*std::cos(677*u),e.x*std::cos(677*u),std::sin(677*u)};
            for(Vec axis:{e,b,e.cross(b)}){
                Vec d=axis*(.62360956f*f.radius);
                point(f.p+d);point(f.p-d);
            }
        }
        if(f.create&&resolved>0){
            float ratio=spacing/f.radius;
            float normal=resolved*105.f/(32.f*pi)*sq(ratio)*ratio;
            int count=int(f.radius/spacing);
            for(int z=-count;z<=count;z++)for(int y=-count;y<=count;y++)for(int x=-count;x<=count;x++){
                Vec offset=Vec{float(x),float(y),float(z)}*spacing;
                float q=1-offset.norm2()/sq(f.radius);
                Vec p=f.p+offset;
                if(q>0&&a.inside(p))offer(a.cell(p),p,sq(q)*normal);
            }
        }else if(!f.create){
            float r=std::max(f.radius,1.08f*a.h);
            a.region(f.p,Vec{r,r,r},[&](int i){
                float q=1-(a.position[i]-f.p).norm2()/sq(r);
                if(q>0)offer(i,a.position[i],sq(q));
            });
        }
        // Reserved transfers remain in escrow when the proposed receiver
        // has no open site. Settle only on the jointly accepted gas step.
        if(f.conditional){
            accepted.push_back(sum>0);
            if(!sum)return;
        }
        if(!sum){
            if(f.j>0)discard+=f.j;
            escaped_fuel+=f.mg;discharged+=f.mg;
        }
        direct+=std::max(0.f,f.j);feed+=f.mg;
        for(auto t:taps){
            int i=t.i;float w=t.w/sum;
            auto& g=mix[i];
            float mg=f.mg*w,j=f.j*w;
            if(mg>0){
                g.fuel+=mg;
                auto impulse=(f.velocity-a.mid[i])*std::min(mg*1.e-6f,a.kg);
                loads.push_back({impulse,-impulse,{},i});
            }
            if(j>0){
                if(f.create){
                    fire.feed(walls,i,t.p,f.velocity,j);
                    continue;
                }
                // Sensible heat alone cannot be mistaken for an excited
                // emitter. This split belongs to the receiving gas law.
                Vec p=f.p+(t.p-f.p)*fade(.52f,1.9f,f.radius/a.h);
                if(f.excite)emit(i,p,a.mid[i],j,false);
                g.heat+=(f.excite?.47f:1.f)*j;
            }else if(j<0){
                float take=std::min(-j,g.heat);
                g.heat-=take;extracted+=take;
            }
        }
    }
    // Release hot stock at the actual source. Only explicitly supplied
    // volatile gas has a free fuel path. Unresolved residue leaves the
    // active inventory; the visible smoke remains subject to the air.
    void ignite(const Air::Barriers& walls,int i,Vec p,Vec v,float mg){
        if(mg<=0)return;
        float smoke=mg*(.021f+.084f*sq(1-ventilation));
        mix[i].soot+=smoke;
        discharged+=mg-smoke;
        float j=mg*fuel_j_mg;
        burned+=mg;flaming+=j;
        int site=walls.a.cell(p);
        glow[site].reacted+=j;
        fire.feed(walls,site,p,v,j);
    }
    void devolatilise(const Air::Barriers& walls,const Surface& s,const Law& law,const vector<Skin>& skin,
                      vector<Air::Transfer>& loads){
        const Air& a=walls.a;
        Cell& c=s.point();auto& b=c.bound;
        if(!b.basis)return;
        auto& record=changes[s.owner];
        float K=s.temperature(),cp=s.m->par.cp_solid;
        float active=cp*c.mg*1.e-6f*b.skin;
        if(K<373)return;
        int water=0,raw=0,coal=0,vol=0;
        // The hot part can release immediately. The rest only joins
        // when the underlying material can sustain that release too.
        float heated=s.area*s.coverage();
        float threshold=b.moisture?373.f:law.onset;
        float exposed=heated+(s.area-heated)*fade(threshold,threshold+155,s.bulk());
        float rate=std::min(exposed*law.flux*dt*1.e6f,.085f*c.mg);
        if(b.moisture){
            float surplus=(K-373)*active;
            water=int(std::min({double(b.moisture),double(surplus/water_j_mg),double(rate*3)}));
            b.moisture-=water;
        }else if(K>law.onset&&b.raw){
            float surplus=(K-law.onset)*active;
            raw=int(std::min({double(b.raw),double(surplus/pyro_j_mg),
                       double(rate*fade(law.onset,law.onset+155,K)*fade(.01f,.56f,ventilation))}));
            int charred=int(std::round(raw*law.carbon));
            b.raw-=raw;b.carbon+=charred;vol=raw-charred;
        }
        float sunk=water*water_j_mg+raw*pyro_j_mg;
        latent+=sunk;
        int available=int(std::min<double>(b.carbon,rate*.115f*fade(446,776,K)*ventilation));
        float fraction=0;
        int used=0;
        for(int k=s.first;k<s.last;k++){
            auto& patch=skin[k];int j=patch.gas;
            auto& g=mix[j];float w=patch.area/s.area;
            fraction+=w;
            int amount=k+1==s.last?available:int(std::round(available*fraction));
            int take=std::clamp(amount-used,0,available-coal);
            used=amount;
            float reaction=take*fuel_j_mg;
            coal+=take;
            discharged+=take;smoulder+=reaction;
            g.heat+=reaction*.26f;
            g.steam+=water*w;
            glow[j].add(patch.p,reaction,0,.19f);
            // A flame starts in the moving boundary air. The wood and
            // soot keep their own momentum. Never inject a component
            // pointing back into the emitting face.
            Vec wind=a.velocity(patch.edge)-c.v;
            wind-=patch.n*std::min(0.f,wind.dot(patch.n));
            ignite(walls,j,patch.edge,c.v+wind*.5f,vol*w);
            float gas=(water+vol)*w+take;
            auto impulse=c.v*(gas*1.e-6f);
            if(impulse.norm2()>0)loads.push_back({impulse,-impulse,{},j});
            g.heat+=gas*cp*(s.bulk()-room)*1.e-6f;
        }
        b.carbon-=coal;
        // A small loose part of the char may be lofted by the actual
        // shear on the surface. Debit before transferring its momentum.
        int fragment=0;
        if(b.carbon>1&&K>640&&embers.size()<192){
            auto& patch=skin[s.first+int(stratified(seed++)*(s.last-s.first))%(s.last-s.first)];
            Vec slip=a.mid[patch.gas]-c.v;
            float pickup=dt*s.area*std::max(0.f,slip.length()-.17f)*208;
            if(stratified(seed++)<pickup){
                fragment=std::min(int(b.carbon),int(1+stratified(seed++)*8));
                b.carbon-=fragment;
                // The fragment starts at the surface velocity. Drag gives
                // it any later lift. No ballistic fan or target point.
                embers.push_back({patch.p+patch.n*.004f,c.v,fragment*cp*(s.bulk()-room)*1.e-6f,float(fragment),cp*1.e-6f});
            }
        }
        int loss=water+vol+coal+fragment;
        if(!loss&&!raw)return;
        check(loss<c.mg);
        double sensible=double(c.energy)*loss/c.mg;
        reference+=double(loss)*cp*room*1.e-6;
        c.energy+=std::llround((coal*fuel_j_mg*.55-sunk)*1.e6-sensible);
        b.recent_j=std::max(0.f,b.recent_j*(1-float(loss)/c.mg)-sunk);
        c.mg-=loss;
        record.loss+=loss;record.volatile_mg+=vol;record.water+=water;
        moisture+=water;
        auto& flags=s.m->structure.flags[c.body-1];
        flags=(flags&~LEASED)|COUPLED;
    }
    void cinders(const Air::Barriers& walls,const vector<Surface>& surface,const vector<Skin>& skin,
                 vector<Air::Transfer>& loads){
        const Air& a=walls.a;
        size_t kept=0;
        for(auto e:embers){
            int i=a.cell(e.p);
            Vec v=a.velocity(e.p);
            Vec dv=(v-e.v)*(1-std::exp(-dt*19));
            loads.push_back({dv*(e.mg*1.e-6f),dv*(e.mg*1.e-6f),{},i});
            e.v+=dv+a.gravity*dt;
            Vec end=e.p+e.v*dt;
            Vec normal;
            float travel=walls.sweep(e.p,end,normal);
            bool hit=travel<1;
            e.p+=(end-e.p)*travel;
            if(!a.inside(e.p)&&!hit){
                discharged+=e.mg;cooling+=e.heat;escaped_fuel+=e.mg;
                continue;
            }
            i=a.cell(e.p);auto& g=mix[i];
            float K=e.temperature();
            float burn=e.mg*std::min(.85f,dt*2.8f)*fade(520,810,K)*ventilation;
            discharged+=burn;smoulder+=burn*fuel_j_mg;
            float exchange=e.heat*(1-std::exp(-dt*4.f));
            e.heat+=burn*.38f-exchange;e.mg-=burn;
            g.heat+=burn*(fuel_j_mg-.38f)+exchange;
            if(hit||e.mg<.09f||K<400){
                // No recipient behind the surface that stopped this particle.
                int ix=-1;float d=sq(a.h);
                if(hit)for(int n=0;n<int(surface.size());n++){
                    auto& s=surface[n];
                    for(int b=s.first;b<s.last;b++){
                        if(skin[b].n.dot(e.v)>0)continue;
                        float r=(skin[b].p-e.p).norm2();
                        if(r<d){ix=n;d=r;}
                    }
                }
                if(ix>=0){
                    int64_t q=std::llround(e.heat*1.e6);
                    receive(surface[ix],e.v.unit(),q);
                    changes[surface[ix].owner].heat+=q;
                }
                else g.heat+=e.heat;
                ash+=e.mg;
            }else embers[kept++]=e;
        }
        embers.resize(kept);
    }
    void burn_gas(const Air::Barriers& walls){
        const Air& a=walls.a;
        if(ventilation<=.01f)return;
        float rate=1-std::exp(-dt*53*fade(.01f,.56f,ventilation));
        a.cells([&](int i){
            auto& g=mix[i];if(g.fuel<1.e-8f||a.solid[i])return;
            float amount=g.fuel*fade(562,799,temperature(i))*rate;
            g.fuel-=amount;
            ignite(walls,i,a.position[i],a.mid[i],amount);
        });
    }
    // One short-range share of the existing release. Index the receiving
    // patches, not the moving fire. This is a contact footprint in metres,
    // independent of the pitch of the background air. A grazing or distant
    // pass leaves the unused heat in the same gas reservoir.
    struct Contact {
        const Air::Barriers& walls;
        const vector<Skin>& skin;
        vector<float> received;
        struct Link {int patch,next;};
        struct Share {int patch;float weight;};
        vector<int> head;
        vector<Link> links;
        vector<Share> shares;
        static constexpr float width=footprint;
        Contact(const Air::Barriers& obstacles,const vector<Skin>& patches):
            walls(obstacles),skin(patches),received(skin.size()){
            if(skin.empty())return;
            const auto& a=walls.a;
            head.assign(a.size,-1);
            float r=width+.5f*a.h;
            for(int k=0;k<int(skin.size());k++){
                const auto& b=skin[k];
                a.region(b.p,{r,r,r},[&](int i){
                    links.push_back({k,head[i]});
                    head[i]=int(links.size()-1);
                });
            }
        }
        float deposit(Vec p,float available){
            int entry=head[walls.a.cell(p)];
            if(entry<0)return 0;
            shares.clear();
            float sum=0;
            for(;entry>=0;entry=links[entry].next){
                int k=links[entry].patch;
                const auto& b=skin[k];
                Vec v=p-b.p;
                float r2=v.norm2()/sq(width);
                if(r2>=1||v.dot(b.n)<0)continue;
                if(walls.separates(b.p+b.n*.00006f,p))continue;
                float w=b.area*sq(1-r2);
                shares.push_back({k,w});sum+=w;
            }
            // Finite receptive area. Competing faces divide this one share.
            float scale=available/(.0018f+sum);
            for(auto x:shares)received[x.patch]+=scale*x.weight;
            return sum*scale;
        }
        float leg(Vec p,Vec q,float available){
            if(available<=0)return 0;
            Vec d=q-p;
            int n=std::clamp(int(d.length()/(width*.5f))+1,1,12);
            float total=0;
            for(int k=0;k<n;k++)total+=deposit(p+d*((k+.5f)/n),available/n);
            return total;
        }
        float sweep(Vec p,Vec bend,Vec q,float t,float gas){
            if(skin.empty())return gas;
            // Time, not distance. Fire stopped at a face still heats it.
            float absorbed=leg(p,bend,gas*t)+leg(bend,q,gas*(1-t));
            return std::max(0.f,gas-absorbed);
        }
    };
    // Bound every proposed contact by the *same* gas reservoir. Each
    // patch sees the initial state. A shared fire does not grant each
    // neighbour another copy of either the hot gas or its radiation.
    void exchange(const Air::Barriers& walls,const vector<Surface>& surface,const vector<Skin>& skin,vector<float>& incoming){
        const auto& a=walls.a;
        struct Pair {int i,gas;float weight;};
        vector<Pair> pairs;
        if(skin.empty()){
            for(auto& l:glow)emitted+=l.radiant;
            return;
        }
        vector<float> projected(a.size),cool(a.size),convection(skin.size());
        vector<int> bright;
        // Very weak tails escape as unprojected radiation. Keep them
        // in the output energy balance, without tracing subwatt pairs.
        a.cells([&](int j){if(glow[j].radiant>.22f*dt)bright.push_back(j);});
        vector<Vec> origins;
        origins.reserve(bright.size());
        vector<int> outlets;
        outlets.reserve(bright.size());
        for(int j:bright){
            Vec p=origin(a,j);
            origins.push_back(p);
            outlets.push_back(walls.vent(p,j));
        }
        for(auto& s:surface){
            // The excess over bulk is exchanged on the same footprint.
            // Counting all exposed faces as hot erases small ignitions.
            float bulk=s.bulk(),K=bulk+(s.temperature()-bulk)*s.coverage();
            for(int k=s.first;k<s.last;k++){
                auto& b=skin[k];int i=b.gas;
                float slip=(a.mid[i]-s.point().v).length();
                // Unresolved gas is a slow ambient bath. Direct flame
                // contact above already pays for the short-range pulse.
                // Sample the same bounded temperature used for exhaust.
                float bath=std::min(room+2160.f,temperature(i));
                float q=(bath-K)*b.area*(76+38*std::sqrt(slip))*dt;
                // Hot material also loses heat in still, ambient air.
                float cap=s.point().mg*1.e-6f*s.m->par.cp_solid;
                q=std::max(q,-.24f*cap*s.point().bound.skin*std::max(0.f,K-room)*b.area/s.area);
                convection[k]=q;
                cool[i]+=std::max(0.f,q);
                for(size_t u=0;u<bright.size();++u){
                    int j=bright[u];
                    Vec r=origins[u]-b.p;
                    float d=r.norm2();
                    if(d>sq(1.85f)||r.dot(b.n)<-.05f*footprint)continue;
                    float w=b.area*std::max(.1f,r.dot(b.n)/std::sqrt(d+.00001f))/
                            (4*pi*(d+.1f*sq(footprint)));
                    if(w<.000007f)continue;
                    // A wall can cut a single cell in two. Use the
                    // measured surface and release near the contact.
                    // Beyond that neighbourhood keep the cached rays
                    // between their reachable air samples.
                    if(d<=sq(3.f*a.h)){
                        if(walls.separates(b.p+b.n*.00006f,origins[u]))continue;
                    }else if(outlets[u]<0||!a.visible(i,outlets[u]))continue;
                    pairs.push_back({k,j,w});projected[j]+=w;
                }
            }
        }
        for(auto pair:pairs){
            float q=glow[pair.gas].radiant*pair.weight/std::max(1.f,projected[pair.gas]);
            incoming[pair.i]+=q;
        }
        a.cells([&](int i){
            emitted+=glow[i].radiant*(1-sat(projected[i]));
            cool[i]=cool[i]>0?std::min(1.f,.8f*mix[i].heat/cool[i]):1;
        });
        for(auto& s:surface){
            auto& c=s.point();
            float cap=c.mg*1.e-6f*(c.solid()?s.m->par.cp_solid:s.m->par.cp);
            float room_k=s.m->par.dry?1700.f:s.m->par.boil;
            // The surplus is settled below against this liquid's own
            // latent heat. A solid must first cross its fusion front.
            auto& vapour=vapours[s.owner];
            if(!c.solid()&&vapour.room&&vapour.latent>0)
                room_k+=float(vapour.latent)/s.m->par.cp;
            float available=std::max(0.f,room_k-s.temperature())*cap*c.bound.skin;
            // A saturated receiver shares its remaining room across all
            // incident patches. Visiting one triangle first grants it no
            // priority (or influence over the apparent contact area).
            float offered=0;
            for(int k=s.first;k<s.last;k++){
                int i=skin[k].gas;
                if(convection[k]>0)convection[k]*=cool[i];
                offered+=std::max(0.f,incoming[k]+convection[k]);
            }
            float take=offered>available?available/offered:1.f;
            float hot=0,concentration=0;
            for(int k=s.first;k<s.last;k++){
                auto& b=skin[k];int i=b.gas;
                float q=convection[k];
                mix[i].heat=std::max(0.f,mix[i].heat-q);
                q+=incoming[k];
                float delivered=q>0?q*take:q;
                if(delivered>0&&c.bound.basis){
                    hot+=delivered;
                    concentration+=delivered*delivered/b.area;
                }
                if(q>delivered)mix[i].heat+=q-delivered;
                int64_t amount=std::llround(double(delivered)*1.e6);
                receive(s,-b.n,amount);
                changes[s.owner].heat+=amount;
            }
            if(c.bound.basis){
                // The pulse heats the exposed part it reached, not the
                // entire surface of a material point. The participation
                // area (integral q)^2/integral(q^2) is independent of
                // subdivision. Allow lateral spread in the same rind.
                auto& b=c.bound;
                if(hot>0&&concentration>0){
                    float area=std::min(s.area,hot*hot/concentration);
                    float covered=(area+.25f*(s.area-area))*rind;
                    float fraction=std::min(1.f,covered/s.m->par.volume(c));
                    b.skin+=(fraction-b.skin)*(hot/(b.recent_j+hot));
                }
                const auto& q=s.m->heat->local;
                if(!q.empty())c.bound.recent_j=std::max(0.f,c.bound.recent_j+float(q[s.index].heat*1.e-6));
            }
        }
    }
    void advance(const Air& a,const vector<std::unique_ptr<MotionStep>>& steps,
                 Reader& r,vector<Air::Transfer>& loads,const ReactingAir* live){
        check((!live||live->generation!=a.generation)&&a.interval>0);
        if(live){
            seed=live->seed;
            embers=live->embers;
        }else{
            seed=317153;
            embers.clear();
        }
        generation=a.generation;dt=a.interval;
        for(auto& m:steps)check(std::abs(m->par.dt-dt)<.000001f);
        float yield=float(r.real()*1.e-6);
        check(yield>0&&yield<=100&&(!live||live->fuel_j_mg==yield));
        fuel_j_mg=yield;
        float outside=r.real(),initial=r.real(),diffusion=r.real();
        check(outside>=0&&outside<=1&&initial>=0&&initial<=1&&diffusion>=0&&diffusion<=.1f);
        vector<Law> laws;
        vapours.clear();
        for(auto& m:steps){
            laws.emplace_back(r);
            check(!laws.back().fraction||m->par.dry);
            Domain::Vaporize v{int64_t(r.real()),int64_t(r.real()),r.integer(4096),{}};
            check(v.hot>=0&&v.hot<=100000000&&v.latent>=0&&v.latent<=100000000);
            check(!v.latent||!m->par.dry);
            vapours.push_back(std::move(v));
        }
        int count=r.integer(512);
        vector<Feed> sources;
        accepted.clear();
        for(int i=0;i<count;i++){
            Feed f{r.vec(),float(r.real()),float(r.real()),float(r.real()),r.vec(),false,false,false};
            int flags=r.integer(4);
            f.excite=flags&1;f.conditional=flags&2;f.create=flags&4;
            check(!(f.excite||f.conditional||f.create)||(f.j>0&&!f.mg));
            check(f.radius>=.002f&&f.radius<=10&&f.mg>=0&&f.mg<=1.e6f&&std::abs(f.j)<=1.e7f&&
                    f.velocity.length()<=120&&f.p.abs().high()<1.e5f);
            sources.push_back(f);
        }
        Air::Barriers walls(a);
        fire.begin(r,walls,dt,live?&live->fire:nullptr);
        check(!r.left);
        direct=extracted=flaming=smoulder=emitted=discard=0;
        feed=burned=moisture=latent=reference=0;
        fuel=soot=energy=steam=peak_w=ash=carried=ember_heat=0;
        peak_k=room;
        changes.assign(steps.size(),Change{});
        glow.assign(a.size,Glow{});
        emissions.clear();
        shares=a.phenomena.requests;
        // Transfer from the last committed state. The entire withdrawn
        // portion is absent from this step's advection and new feeds.
        GasTransport reduced;
        const GasTransport* previous=live;
        if(live&&std::any_of(shares.begin(),shares.end(),[](auto& d){return d.type!=phenomena::Rotation;})){
            reduced.mix=live->mix;reduced.ventilation=live->ventilation;
            extracted+=a.phenomena.cool(a,reduced.mix,shares);
            previous=&reduced;
        }
        transport(a,dt,outside,initial,diffusion,previous);
        vector<Surface> surface;
        vector<Skin> skin;
        for(int i=0;i<int(steps.size());i++)surfaces(a,walls,*steps[i],i,laws[i],surface,skin);
        cinders(walls,surface,skin,loads);
        for(auto& f:sources)supply_at(walls,f,loads);
        for(auto& s:surface){
            auto before=s.point().energy;
            devolatilise(walls,s,laws[s.owner],skin,loads);
            changes[s.owner].heat+=s.point().energy-before;
        }
        for(size_t i=0;i<steps.size();i++)for(auto& c:steps[i]->a){
            changes[i].remaining+=c.bound.raw;
            changes[i].carbon+=c.bound.carbon;
        }
        burn_gas(walls);
        Contact contact(walls,skin);
        fire.move(walls,dt,[&](int i,Vec p,Vec v,float j,Vec start,Vec bend,float t){
            emit(i,p,v,j,true);
            float gas=contact.sweep(start,bend,p,t,j*.57f);
            int target=walls.vent(p,i);
            if(target>=0)mix[target].heat+=gas;
            else cooling+=gas;
        });
        discard+=fire.escaped;
        exchange(walls,surface,skin,contact.received);
        a.cells([&](int i){
            auto& g=mix[i];auto& l=glow[i];
            // Unresolved far-field heat and radiation. Capping the air
            // temperature must record the energy leaving the local model.
            float loss=std::max(g.heat-capacity*2160.f,g.heat*(1-std::exp(-dt*.46f)));
            g.heat-=loss;cooling+=loss;
            peak_k=std::max<double>(peak_k,temperature(i));
            peak_w=std::max<double>(peak_w,l.release/dt);
            fuel+=g.fuel;soot+=g.soot;steam+=g.steam;energy+=g.heat;
        });
        for(auto& e:embers){carried+=e.mg;ember_heat+=e.heat;}
        check(std::isfinite(energy+soot+fuel+steam+fire.stored+carried));
    }
    void settle_vapour(const Air& a,Domain& d,int owner){
        auto& vapour=vapours[owner];
        if(!vapour.latent)return;
        for(auto& c:d.a){
            if(c.solid()||c.energy<=vapour.hot*c.mg||!a.inside(c.p))continue;
            int64_t amount=vapour.offer(c,c.energy,2.6f*d.par.h);
            c.energy-=amount*(vapour.hot+vapour.latent);
            c.mg-=amount;
            // If the vapour owner is full, or the very last mg leaves
            // with heat to spare, return surplus to the local gas.
            int64_t surplus=c.energy-c.mg*vapour.hot;
            if(surplus>0&&(!c.mg||surplus>=vapour.latent)){
                auto& g=mix[a.cell(c.p)];
                float j=1.e-6*surplus;
                g.heat+=j;energy+=j;
                changes[owner].heat-=surplus;
                c.energy-=surplus;
            }
        }
        if(!vapour.groups.empty())d.compact_rows();
    }
    void buoyancy(Air& a)const{
        a.cells([&](int i){
            if(!a.solid[i]&&mix[i].heat>0){
                Vec impulse=a.gravity*(a.kg*dt*sat(1-room/temperature(i)));
                a.recoil[i]+=impulse;
            }
        });
    }
    void receipt(Bytes& b)const{
        for(auto x:changes){
            Air::append(b,x.loss);Air::append(b,x.heat);Air::append(b,x.volatile_mg);
            Air::append(b,x.carbon);Air::append(b,x.water);Air::append(b,x.remaining);
        }
        for(double v:{direct,extracted,flaming,smoulder,emitted,discard,feed,burned,
            moisture,latent,reference,fuel,soot,energy,steam,double(ventilation),peak_k,peak_w,
            ash,carried,ember_heat,discharged,cooling,escaped_fuel,fire.stored,fire.spent})Air::append(b,v);
        for(auto& w:fire.loads)w.result.write(b);
        b.insert(b.end(),accepted.begin(),accepted.end());
    }
    // One packed, read-only span per cell, in the same order as the gas
    // field. A prefix of uint32 offsets, padded to 16 bytes, followed by
    // two vec4 per release: cell-relative offset / W m^-3, velocity / flag.
    // The observer filters contributions over one host cell. A blocked
    // cell centre does not tell which side of a thin solid can be seen.
    // Use at most one actual emission per octant as a witness. A dark
    // subcell here is an interpolation limit, never a change to the fire.
    uint64_t hidden(const Air::Barriers& walls,int i)const{
        const auto& a=walls.a;
        const Emission* witness[8]={};
        for(int k=glow[i].first;k>=0;k=emissions[k].next){
            auto& e=emissions[k].value;
            Vec d=e.p-a.position[i];
            auto& best=witness[(d.x>0)+2*(d.y>0)+4*(d.z>0)];
            if(!best||e.j>best->j)best=&e;
        }
        // The outer bits are also exits into neighbouring cells. Test
        // the faces themselves: a sliver of open space can be narrower
        // than half a reconstruction sample.
        constexpr float at[4]={-.5f,-.125f,.125f,.5f};
        uint64_t mask=0;
        for(int k=0;k<64;k++){
            Vec q={at[k%4],at[(k/4)%4],at[k/16]};
            Vec p=a.position[i]+q*a.h;
            bool visible=false;
            for(auto e:witness)if(e&&!walls.separates(e->p,p)){visible=true;break;}
            if(!visible)mask|=uint64_t(1)<<k;
        }
        return mask;
    }
    Bytes released(const Air& a)const{
        if(emissions.empty())return {};
        static_assert(sizeof(Emission)==32);
        size_t cells=size_t(a.nx)*a.ny*a.nz;
        size_t prefix=(cells/4+1)*16;
        size_t end=prefix+emissions.size()*sizeof(Emission);
        // Optional tail, two words per host cell. The terminal CSR offset
        // still counts emissions only. Omit it on a completely open field.
        Air::Barriers walls(a);
        Bytes out(end+(a.blocks.empty()?0:((cells+1)/2)*16));
        uint8_t *index=out.data(),*write=out.data()+prefix;
        uint32_t offset=0;
        const float inv=1.f/(dt*a.h*a.h*a.h);
        a.cells([&](int i){
            if(out.size()>end&&glow[i].first>=0&&a.closed_faces(i)){
                uint64_t bits=hidden(walls,i);
                std::memcpy(out.data()+end+2*(index-out.data()),&bits,8);
            }
            std::memcpy(index,&offset,4);index+=4;
            for(int k=glow[i].first;k>=0;k=emissions[k].next){
                auto e=emissions[k].value;
                e.p=(e.p-a.position[i])/a.h;
                e.j*=inv;
                std::memcpy(write,&e,sizeof(e));
                write+=sizeof(e);++offset;
            }
        });
        std::memcpy(index,&offset,4);
        check(offset==emissions.size());
        return out;
    }
    Bytes observe(const Air& a,Reader& r)const{
        check(generation==a.generation);
        Bytes out;
        // Optional inspection only. No resampling, claim IDs or write access.
        // The ordinary render packet never pays for a second copy.
        if(r.left){
            int kind=r.integer(2);
            check(kind&&!r.left);
            if(kind==2)return released(a);
            out.reserve(32*fire.cloud.size());
            for(const auto& c:fire.cloud){
                Air::append(out,c.p);Air::append(out,c.left);
                Air::append(out,c.v);Air::append(out,float(c.claims!=0));
            }
            return out;
        }
        struct Sample {Vec velocity;float temperature,power,soot,steam,closed;Vec centre;float mobile;Vec drift;float yield;};
        static_assert(sizeof(Sample)==64);
        size_t length=sizeof(Sample)*a.nx*a.ny*a.nz;
        out.reserve(length+32*embers.size()+4+16*std::min(a.size,512));
        out.resize(length);
        auto* write=out.data();
        Bytes sources;
        // Optical samples carry no authority. Empty air and occupied
        // voxels are distinct even where they have the same temperature.
        const float volume=a.h*a.h*a.h;
        a.cells([&](int i){
            auto& g=mix[i];
            auto p=origin(a,i);
            // A partly occupied cell can host a release on the exposed side.
            // Its blocked faces remain closed to transport and reconstruction.
            Sample cell{a.mid[i],a.solid[i]&&!glow[i].release?-1.f:g.heat/capacity,
                glow[i].release/(dt*volume),g.soot/volume,g.steam/volume,float(a.closed_faces(i)),
                (p-a.position[i])/a.h,glow[i].mobile/std::max(glow[i].release,1.e-12f),
                glow[i].drift/std::max(glow[i].mobile,1.e-12f),glow[i].reacted/(dt*volume)};
            std::memcpy(write,&cell,sizeof(cell));
            write+=sizeof(cell);
            if(glow[i].release>0){
                Air::append(sources,p);Air::append(sources,glow[i].release/dt);
            }
        });
        out.insert(out.end(),sources.begin(),sources.end());
        for(auto& e:embers){
            Air::append(out,e.p);Air::append(out,e.v);Air::append(out,e.temperature());Air::append(out,e.mg);
        }
        Air::append(out,uint32_t(embers.size()));
        return out;
    }
};
}
