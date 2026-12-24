#pragma once
#include "mechanics.hpp"
#include "phenomenon.hpp"

namespace matter {
// A bounded air volume. Cell centres carry pressure. f[i].x lives on
// the positive X face of cell i (likewise Y and Z). One halo for open
// boundaries. All positions are metres in the same space as the solids.
struct Air {
    struct Block {
        Vec p,half,v,spin,centre;
        Basis axes;
        int member=0;
        uint32_t uid=0;
        vector<std::array<float,4>> planes;
        bool contains(Vec point,float margin=0)const{
            Vec d=axes.local(point-p);
            if((d.abs()-half).high()>margin)return false;
            for(auto n:planes)if(d.x*n[0]+d.y*n[1]+d.z*n[2]-n[3]>margin)return false;
            return true;
        }
        Vec speed(Vec site)const{return v+spin.cross(site-centre);}
    };
    struct Force {
        Vec impulse,angular;
        double cost=0,used=0,work=0;
        void write(Bytes& b)const{
            for(float x:{impulse.x,impulse.y,impulse.z,angular.x,angular.y,angular.z,
                    float(cost),float(used),float(work)})append(b,x);
        }
    };
    struct Wind {
        Mechanical law;
        Force result;
        struct Request {int i;Vec dv;};
        struct Sample {Vec centre;float weight;};
        vector<Sample> measure;
        vector<Region> frames;
        Vec lower,upper;
        vector<Request> requests;
        float scale=0;
        void read(Reader& r,float dt){
            law.read(r);
            measure.resize(r.integer(48));
            check(law.support==Mechanical::Distributed&&law.kind!=Mechanical::Attitude&&
                law.extent<=1000&&law.focus.abs().high()<1.e6f&&law.accel*dt<200);
            if(measure.empty()){
                // A moving path frames one request, independent of the
                // count of segments, poses or occupied cells.
                check(law.kind==Mechanical::Tangent||law.kind==Mechanical::Radial||
                      law.kind==Mechanical::Inside||law.kind==Mechanical::Outside);
                frames.resize(r.integer(5));
                check(!frames.empty());
                lower={1.e8f,1.e8f,1.e8f};upper=-lower;
                for(auto& frame:frames){
                    frame.read_region(r);
                    check(frame.shape==Region::Path&&std::abs(law.extent-frame.half.x)<.0001f);
                    for(Vec p:frame.path){
                        Vec v=frame.center+frame.frame.world(p);
                        lower=lo(lower,v-frame.half);upper=hi(upper,v+frame.half);
                    }
                }
                return;
            }
            double total=0;
            for(auto& site:measure){
                site.centre=r.vec();site.weight=r.real();
                check(site.centre.abs().high()<1.e6f&&site.weight>=0&&site.weight<=1);
                total+=site.weight;
            }
            check(std::abs(total-1)<1.e-5);
        }
        // Same projection for a face of the wind grid or a moving
        // portion. Only the amount actually inside acquires a lease.
        template<class Visit>float along(Vec p,Visit visit)const{
            float sum=0;
            for(const auto& f:frames){
                Location hit=f.sample(f.local(p));
                if(hit.distance>=0)continue;
                if(law.kind==Mechanical::Tangent&&hit.beyond>0)continue;
                float w=1-fade(.55f*law.extent,law.extent,hit.distance+law.extent);
                sum+=w;
                visit(f,hit,w);
            }
            return sum/float(frames.size());
        }
        float coverage(Vec p)const{
            if(!frames.empty())return along(p,[](auto&,auto&,float){});
            float radius=law.extent,cover=0;
            for(auto& t:measure){
                float d=(p-t.centre).norm2();
                if(d<sq(radius))cover+=t.weight*(1-fade(.42f*radius,radius,std::sqrt(d)));
            }
            return cover;
        }
        Vec project(Vec p,Vec v,float dt,bool& covered)const{
            Vec dv;
            covered=along(p,[&](const Region& f,Location& hit,float w){
                hit.normal=f.frame.world(hit.normal);
                hit.tangent=f.frame.world(hit.tangent);
                hit.curvature=f.frame.world(hit.curvature);
                dv+=law.change(p,v,{},dt,true,&hit)*w;
            })>0;
            return dv/float(frames.size());
        }
    };
    template<class T>static void append(Bytes& b,const T& x){
        auto p=reinterpret_cast<const uint8_t*>(&x);
        b.insert(b.end(),p,p+sizeof(x));
    }
    static float get(Vec v,int d){return d==0?v.x:(d==1?v.y:v.z);}
    static float& part(Vec& v,int d){return d==0?v.x:(d==1?v.y:v.z);}
    static Vec product(Vec a,Vec b){return {a.x*b.x,a.y*b.y,a.z*b.z};}
    Vec corner,ambient,gravity;
    const Vec axis[3]={{1,0,0},{0,1,0},{0,0,1}};
    int nx,ny,nz,row,slab,size,stride[3],iterations;
    float h,rho,kg,c,drag;
    bool ground=true;
    vector<Vec> position,flow,front,mid,tmp,open,wall;
    vector<float> p,pressure,div,weight,escape;
    struct Port { int cell,face,d; float sign; };
    vector<Port> ports;
    vector<int> solid;
    // Rays between two lattice centres depend only on this grid's
    // face mask and the start cell. Cache no moving point, weight or heat.
    struct Sight {uint32_t from=0,block=0,known=0,clear=0;};
    mutable vector<Sight> sight;
    vector<Vec> prior_faces;
    vector<Vec> concentration; // kg/m3 vapour, suspended liquid, other suspended mass
    vector<Block> blocks;
    vector<Force> bodies;
    vector<Wind> winds;
    phenomena::Exchange phenomena;
    vector<Vec> support;
    vector<int> affected;
    float wave_peak=0,peak=0,div_rms=0,interval=0;
    bool wave=false;
    uint64_t generation=0;
    int ix(int x,int y,int z)const{return x+y*row+z*slab;}
    Vec lattice(Vec q)const{return (q-corner)/h+Vec{.5f,.5f,.5f};}
    bool inside(Vec a)const{
        Vec q=(a-corner)/h;
        return q.x>=0&&q.x<nx&&q.y>=0&&q.y<ny&&q.z>=0&&q.z<nz;
    }
    int cell(Vec q)const{return index_at((q-corner)/h);}
    int index_at(Vec q)const{
        return ix(std::clamp(int(q.x)+1,1,nx),std::clamp(int(q.y)+1,1,ny),std::clamp(int(q.z)+1,1,nz));
    }
    template<class F>void cells(F fn)const{
        for(int z=1;z<=nz;++z)for(int y=1;y<=ny;++y)
            for(int i=ix(1,y,z),e=i+nx;i<e;++i)fn(i);
    }
    template<class F>void region(Vec centre,Vec half,F fn)const{
        Vec a=lattice(centre-half),b=lattice(centre+half);
        int x1=std::max(int(std::ceil(a.x)),1),x2=std::min(int(b.x),nx);
        int y1=std::max(int(std::ceil(a.y)),1),y2=std::min(int(b.y),ny);
        int z1=std::max(int(std::ceil(a.z)),1),z2=std::min(int(b.z),nz);
        for(int z=z1;z<=z2;z++)for(int y=y1;y<=y2;y++)
            for(int i=ix(x1,y,z),e=i+x2-x1+1;i<e;i++)fn(i);
    }
    explicit Air(Reader& r){
        corner=r.vec();nx=r.integer(160);ny=r.integer(160);nz=r.integer(160);
        h=r.real();rho=r.real();c=r.real();drag=r.real();iterations=r.integer(64);ground=r.integer(1);
        ambient=r.vec();
        check(!r.left&&nx>=4&&ny>=4&&nz>=4&&nx*ny*nz<=262144&&h>=.04f&&h<=4&&
            rho>=.01f&&rho<=40&&c>=1&&c<=120&&drag>=0&&drag<100&&iterations>0&&ambient.length()<=100);
        row=nx+2;slab=row*(ny+2);size=slab*(nz+2);
        stride[0]=1;stride[1]=row;stride[2]=slab;kg=h*h*h*rho;
        position.resize(size);flow.assign(size,ambient);front.resize(size);
        mid.resize(size);tmp.resize(size);open.resize(size);wall.resize(size);
        p.resize(size);pressure.resize(size);weight.resize(size);div.resize(size);solid.resize(size);
        for(int z=0;z<nz+2;z++)for(int y=0;y<ny+2;y++)for(int x=0;x<nx+2;x++)
            position[ix(x,y,z)]=corner+Vec{x-.5f,y-.5f,z-.5f}*h;
        // Each port has exactly one interior owner. Edges and corners
        // have two or three faces sharing one pressure unknown.
        int extent[3]={nx,ny,nz};
        inlet([&](int i,int d){
            ports.push_back({i+stride[d],i,d,-1});
            int j=i+stride[d]*extent[d];
            ports.push_back({j,j,d,1});
        });
        obstacles();
        centres();
    }
    // Resolve even a sheet narrower than the spacing by intersecting the
    // segment between two cell centres with its local slab, not by growing
    // a collider in the artist's scene.
    struct Entry {float t=1;Vec normal;};
    static bool cuts(const Block& b,Vec p0,Vec segment,Entry* entry=nullptr){
        Vec a=b.axes.local(p0-b.p),v=b.axes.local(segment);
        float t0=0,t1=1;Vec face;
        for(int k=0;k<3;k++){
            float x=get(a,k),dx=get(v,k),s=get(b.half,k);
            if(std::abs(dx)<1.e-8f){if(std::abs(x)>s)return false;continue;}
            float t=(-s-x)/dx,u=(s-x)/dx;
            if(std::min(t,u)>t0){
                t0=std::min(t,u);
                if(entry){face={};part(face,k)=dx>0?-1.f:1.f;}
            }
            t1=std::min(t1,std::max(t,u));
            if(t1<t0)return false;
        }
        for(auto n:b.planes){
            Vec normal={n[0],n[1],n[2]};
            float l=n[3]-normal.dot(a),s=normal.dot(v);
            if(std::abs(s)<1.e-9f){if(l<0)return false;continue;}
            if(s>0)t1=std::min(t1,l/s);
            else if(l/s>t0){t0=l/s;if(entry)face=normal;}
            if(t1<t0)return false;
        }
        if(entry&&t0<entry->t)*entry={t0,b.axes.world(face).unit()};
        return true;
    }
    // One coarse index for exposed surfaces, inlet taps and moving stock.
    struct Barriers {
        const Air& a;
        vector<vector<int>> near;
        vector<Vec> radii;
        Vec minimum={1.e9f,1.e9f,1.e9f},maximum=-minimum;
        int nx,ny,nz;
        float scale;
        explicit Barriers(const Air& grid):a(grid),nx((a.nx+2)/3),ny((a.ny+2)/3),nz((a.nz+2)/3),scale(1/(3*a.h)){
            if(a.blocks.size()>4)near.resize(nx*ny*nz);
            radii.reserve(a.blocks.size());
            for(int i=0;i<int(a.blocks.size());i++){
                auto& b=a.blocks[i];
                Vec half=b.axes.x.abs()*b.half.x+b.axes.y.abs()*b.half.y+b.axes.z.abs()*b.half.z;
                radii.push_back(half+Vec{weld_epsilon,weld_epsilon,weld_epsilon});
                minimum=lo(minimum,b.p-radii.back());
                maximum=hi(maximum,b.p+radii.back());
                if(near.empty())continue;
                // Covers a surface probe plus a half-cell diagonal.
                // A longer flight falls back to the full set below.
                half+=Vec{2.1f,2.1f,2.1f}*a.h;
                Vec low=(b.p-half-a.corner)*scale,high=(b.p+half-a.corner)*scale;
                for(int z=std::max(int(low.z),0);z<=std::min(int(high.z),nz-1);z++)
                for(int y=std::max(int(low.y),0);y<=std::min(int(high.y),ny-1);y++)
                for(int x=std::max(int(low.x),0);x<=std::min(int(high.x),nx-1);x++)
                    near[x+nx*(y+ny*z)].push_back(i);
            }
        }

        // Reject an entire neighbourhood at once if even its nearest
        // face cannot reach the bounds of any solid. Excludes the ground.
        bool nearby(Vec p,float reach)const{
            return !a.blocks.empty()&&(p-maximum).high()<=reach&&(minimum-p).high()<=reach;
        }
        template<class Test> bool blocked(Vec p,Vec q,Test test)const{
            if(a.blocks.empty())return false;
            if((lo(p,q)-maximum).high()>0||(minimum-hi(p,q)).high()>0)return false;
            Vec mid=(p+q)*.5f;
            if(near.empty()||!a.inside(mid)||(q-p).abs().high()>4.2f*a.h)
                return std::any_of(a.blocks.begin(),a.blocks.end(),test);
            Vec v=(mid-a.corner)*scale;
            int x=std::min(int(v.x),nx-1),y=std::min(int(v.y),ny-1),z=std::min(int(v.z),nz-1);
            // Most short sweeps miss the box even in a densely split solid.
            // Keep the existing plane test for all possible intersections.
            Vec extent=(q-p).abs()*.5f;
            for(int i:near[x+nx*(y+ny*z)]){
                if(((a.blocks[i].p-mid).abs()-extent-radii[i]).high()>0)continue;
                if(test(a.blocks[i]))return true;
            }
            return false;
        }
        bool separates(Vec p,Vec q)const{
            return blocked(p,q,[&](const Block& b){return cuts(b,p,q-p);});
        }
        // A free point and the centre of its gas cell can be on
        // opposite sides of a lip. Move only the gas exchange, never
        // the point. No exchange through a wall in a neighbouring cell.
        int vent(Vec p,int preferred)const{
            if(!a.solid[preferred]&&!separates(p,a.position[preferred]))return preferred;
            int best=-1;
            float d=sq(1.65f*a.h);
            a.region(p,Vec{1.5f,1.5f,1.5f}*a.h,[&](int i){
                if(a.solid[i])return;
                float r=(p-a.position[i]).norm2();
                if(r<d&&!separates(p,a.position[i])){best=i;d=r;}
            });
            return best;
        }
        // Only the pressure grid uses closed voxel faces. A moving
        // point intersects the very shapes from which they were built.
        float sweep(Vec p,Vec q,Vec& normal)const{
            normal={};
            Vec delta=q-p;
            Entry hit;
            if(a.ground&&q.y<a.corner.y&&delta.y<0)
                hit={sat((a.corner.y-p.y)/delta.y),{0,1,0}};
            blocked(p,q,[&](const Block& b){
                cuts(b,p,delta,&hit);
                return hit.t==0;
            });
            if(hit.t>=1)return 1;
            normal=hit.normal;
            // Keep a point on the incident side even after rounding.
            float pad=weld_epsilon+4*std::numeric_limits<float>::epsilon()*p.abs().high();
            return std::max(0.f,hit.t-pad/std::max(-delta.dot(normal),1.e-9f));
        }
    };
    void obstacles(){
        if(!sight.empty()){
            prior_faces.resize(size);
            prior_faces.swap(open);
        }
        std::fill(open.begin(),open.end(),Vec{1,1,1});
        std::fill(solid.begin(),solid.end(),0);
        std::fill(wall.begin(),wall.end(),Vec{});
        if(ground)for(int z=1;z<=nz;z++)for(int x=1;x<=nx;x++)open[ix(x,0,z)].y=0;
        for(int n=0;n<int(blocks.size());n++){
            auto& b=blocks[n];
            Vec half=b.axes.x.abs()*b.half.x+b.axes.y.abs()*b.half.y+b.axes.z.abs()*b.half.z;
            region(b.p,half+Vec{h,h,h},[&](int i){
                Vec q=position[i];
                if(b.contains(q)){solid[i]=n+1;p[i]=pressure[i]=0;}
                for(int d=0;d<3;d++){
                    // Include the negative outer face if the wall touches an inlet.
                    for(int j=i;j>=i-stride[d];j-=stride[d]){
                        if(j!=i&&get(position[j]-corner,d)>0)break;
                        if(!cuts(b,position[j],axis[d]*h))continue;
                        part(open[j],d)=0;
                        part(wall[j],d)=get(b.speed(position[j]+axis[d]*(h*.5f)),d);
                    }
                }
            });
        }
        if(!sight.empty()&&std::memcmp(prior_faces.data(),open.data(),size*sizeof(Vec)))
            std::fill(sight.begin(),sight.end(),Sight{});
        for(int i=0;i<size;i++){
            flow[i]=product(flow[i],open[i])+wall[i];
            front[i]=product(front[i],open[i]);
        }
        cells([&](int i){
            float count=open[i].x+open[i-1].x+open[i].y+open[i-row].y+open[i].z+open[i-slab].z;
            weight[i]=count>0?1/count:0;
        });
    }
    Vec center(const vector<Vec>& f,int i)const{
        return (f[i]+Vec{f[i-1].x,f[i-row].y,f[i-slab].z})*.5f;
    }
    float divergence(const vector<Vec>& f,int i)const{
        return f[i].x-f[i-1].x+f[i].y-f[i-row].y+f[i].z-f[i-slab].z;
    }
    Vec gradient(const vector<float>& f,int i)const{
        return {f[i+1]-f[i],f[i+row]-f[i],f[i+slab]-f[i]};
    }
    void centres(){
        peak=0;
        cells([&](int i){
            mid[i]=center(flow,i)+(wave?center(front,i):Vec{});
            peak=std::max(peak,mid[i].norm2());
        });
        peak=std::sqrt(peak);
    }
    // Tri-linear interpolation at a face (or cell). Along an impermeable
    // interface, do not advect tangential motion across the blocked face.
    Vec upstream(const vector<Vec>& f,int i,Vec back)const{
        int x=back.x<0?-1:1,y=back.y<0?-row:row,z=back.z<0?-slab:slab;
        Vec b=back.abs();
        b.x=std::min(1.f,b.x)*open[x<0?i+x:i].x;
        b.y=std::min(1.f,b.y)*open[y<0?i+y:i].y;
        b.z=std::min(1.f,b.z)*open[z<0?i+z:i].z;
        auto pair=[&](int j){return f[j]*(1-b.x)+f[j+x]*b.x;};
        return (pair(i)*(1-b.y)+pair(i+y)*b.y)*(1-b.z)+(pair(i+z)*(1-b.y)+pair(i+y+z)*b.y)*b.z;
    }
    Vec velocity(Vec a)const{
        if(!inside(a))return ambient;
        int i=cell(a);
        return solid[i]?blocks[solid[i]-1].speed(a):upstream(mid,i,(a-position[i])/h);
    }
    // Only exterior inflow is prescribed. Re-use outgoing values and
    // solve the pressure correction with a zero-pressure open exterior.
    template<class F>void inlet(F fn)const{
        for(int z=1;z<=nz;z++)for(int y=1;y<=ny;y++)fn(ix(0,y,z),0);
        for(int z=1;z<=nz;z++)for(int x=1;x<=nx;x++)fn(ix(x,0,z),1);
        for(int y=1;y<=ny;y++)for(int x=1;x<=nx;x++)fn(ix(x,y,0),2);
    }
    void drift(float dt){
        float keep=std::exp(-drag*dt);
        inlet([&](int i,int d){
            float a=get(ambient,d),v=get(flow[i+stride[d]],d);
            part(flow[i],d)=get(open[i],d)*(v>=0?a:v)+get(wall[i],d);
        });
        cells([&](int i){
            Vec v=upstream(flow,i,center(flow,i)*(-dt/h))*keep;
            // Mild sub-grid mixing. Do not constrain still air outside
            // the drive to the source velocity.
            v+=ambient*(1-keep);
            if(i%row==nx&&v.x<0)v.x=ambient.x;
            if((i%slab)/row==ny&&v.y<0)v.y=ambient.y;
            if(i/slab==nz&&v.z<0)v.z=ambient.z;
            tmp[i]=product(v,open[i])+wall[i];
        });
        cells([&](int i){flow[i]=tmp[i];});
    }
    void project(){
        cells([&](int i){div[i]=divergence(flow,i);p[i]*=.83f;});
        // Warm-started SOR. Pressure here is a correction in velocity
        // units. It is never interpreted as a travelling shock.
        for(int k=0;k<iterations;k++)cells([&](int i){
            // Factor out the only loop-carried neighbour. The other
            // five terms and the local part can overlap on the CPU.
            float sum=open[i].x*p[i+1]+open[i].y*p[i+row]+open[i-row].y*p[i-row]+
                open[i].z*p[i+slab]+open[i-slab].z*p[i-slab];
            float local=p[i]+1.56f*((sum-div[i])*weight[i]-p[i]);
            p[i]=local+(1.56f*weight[i]*open[i-1].x)*p[i-1];
        });
        cells([&](int i){flow[i]-=product(gradient(p,i),open[i]);});
        inlet([&](int i,int d){part(flow[i],d)-=get(open[i],d)*p[i+stride[d]];});
        float sum=0;
        cells([&](int i){sum+=sq(divergence(flow,i));});
        div_rms=std::sqrt(sum/(nx*ny*nz))/h;
    }
    void propagate(float dt){
        if(!wave)return;
        // Linear pressure/velocity pair. The characteristic speed is a
        // scene-scale material parameter, subject to a 3D Courant bound.
        int count=int(std::ceil(c*dt/(.53f*h)));
        float t=dt/count,decay=std::exp(-(drag+1.25f)*t);
        // Radiation u_n = p/(rho*c) has to use the *same midpoint*
        // pressure at all openings of a cell. Explicit outgoing values
        // can amplify a corner mode, even below the interior CFL bound.
        escape.assign(size,0.f);
        for(auto& e:ports)escape[e.cell]+=.5f*(c*t/h)*get(open[e.face],e.d);
        for(int n=0;n<count;n++){
            cells([&](int i){
                Vec v=front[i]-gradient(pressure,i)*(t/(rho*h));
                front[i]=product(v,open[i])*decay;
            });
            for(auto& e:ports)part(front[e.face],e.d)=0;
            wave_peak=0;
            cells([&](int i){
                float half=(pressure[i]-.5f*rho*c*c*(t/h)*divergence(front,i))/(1+escape[i]);
                pressure[i]=(2*half-pressure[i])*decay;
                div[i]=half/(rho*c);
                wave_peak=std::max(wave_peak,std::max(std::abs(pressure[i])/(rho*c),front[i].abs().high()));
            });
            for(auto& e:ports)part(front[e.face],e.d)=e.sign*div[e.cell]*get(open[e.face],e.d);
        }
        if(wave_peak<.0001f){
            wave=false;std::fill(front.begin(),front.end(),Vec{});std::fill(pressure.begin(),pressure.end(),0.f);
        }
    }

    // All distributed motion uses the same joint limit. A receiver only
    // supplies the sites, effective loads and velocities it actually owns.
    // Opposing requests pay separately, even if their net impulse is zero.
    template<class Loads,class Mass,class Place,class Velocity>
    static void resolve(Loads& loads,vector<Vec>& sum,float dt,Mass mass,Place place,Velocity velocity){
        std::fill(sum.begin(),sum.end(),Vec{});
        for(auto& w:loads){
            auto& out=w.result;
            for(auto& q:w.requests)out.cost+=mass(q.i)*q.dv.length();
            w.scale=w.law.fraction(out.cost,0,dt);
            for(auto& q:w.requests)sum[q.i]+=q.dv.abs()*w.scale;
        }
        for(auto& w:loads){
            double bound=0;
            for(auto& q:w.requests)bound+=mass(q.i)*q.dv.abs().dot(velocity(q.i).abs()+sum[q.i]*.5f);
            w.scale=std::min(w.scale,w.law.fraction(w.result.cost,bound,dt));
        }
        std::fill(sum.begin(),sum.end(),Vec{});
        for(auto& w:loads)for(auto& q:w.requests)sum[q.i]+=q.dv*w.scale;
        for(auto& w:loads)for(auto& q:w.requests){
            auto& out=w.result;
            Vec j=q.dv*(w.scale*mass(q.i));
            out.impulse+=j;out.used+=j.length();
            out.angular+=(place(q.i)-w.law.focus).cross(j);
            out.work+=std::abs(j.dot(velocity(q.i)+sum[q.i]*.5f));
        }
    }
    void drive(float dt){
        for(auto& wind:winds){
            auto& law=wind.law;
            float r=law.extent;
            if(!wind.frames.empty()){
                Vec pad{h,h,h};
                region((wind.lower+wind.upper)*.5f,(wind.upper-wind.lower)*.5f+pad,[&](int i){
                    Vec dv,v=flow[i]+front[i];
                    for(int k=0;k<3;k++)if(get(open[i],k)>0){
                        auto site=position[i]+axis[k]*(h*.5f);
                        bool covered=false;
                        part(dv,k)=get(wind.project(site,v,dt,covered),k);
                    }
                    if(dv.norm2()>0)wind.requests.push_back({i,dv});
                });
                continue;
            }
            // Average the spatial kernel before applying the one paid
            // acceleration, impulse and work limit. No budget per tap.
            support.resize(size);
            affected.clear();
            for(const auto& sample:wind.measure){
                region(sample.centre,Vec{r+h,r+h,r+h},[&](int i){
                    Vec s;
                    for(int k=0;k<3;k++)if(get(open[i],k)>0){
                        float d=(position[i]+axis[k]*(h*.5f)-sample.centre).length();
                        part(s,k)=sample.weight*(1-fade(.42f*r,r,d));
                    }
                    if(s.norm2()==0)return;
                    if(support[i].norm2()==0)affected.push_back(i);
                    support[i]+=s;
                });
            }
            for(int i:affected){
                Vec q=position[i],v=flow[i]+front[i],dv;
                for(int k=0;k<3;k++)if(get(support[i],k)>0){
                    Vec site=q+axis[k]*(h*.5f);
                    part(dv,k)=get(support[i],k)*get(law.change(site,v,gravity,dt,true),k);
                }
                support[i]={};
                if(dv.norm2()==0)continue;
                wind.requests.push_back({i,dv});
            }
        }
        resolve(winds,tmp,dt,[&](int){return kg;},[&](int i){return position[i];},
                [&](int i){return flow[i]+front[i];});
        for(auto& wind:winds)for(auto& req:wind.requests){
            bool pulse=wind.law.kind==Mechanical::Pulse;
            wave|=pulse;
            (pulse?front:flow)[req.i]+=req.dv*wind.scale;
        }
    }
    // An exposed patch can either displace the grid (wall pressure), or
    // be smaller than a voxel (relative drag). Never count both normal
    // loads on one patch. tangential stress survives either choice.
    struct Patch {
        Vec point,normal,velocity,arm;
        float area=0,rough=0,drag=0;
        int body=0;
        bool resolved=false;
    };
    struct Transfer {
        Vec j,slow,acoustic;
        int i=-1;
    };
    vector<Vec> recoil;
    Transfer load(const Patch& a,float dt)const{
        Vec point=a.point+a.normal*(h*(a.resolved?.68f:.2f));
        if(!inside(point))return {};
        int i=cell(point);
        if(solid[i]){
            if(!a.resolved)return {};
            point+=a.normal*(h*.64f);
            if(!inside(point)||solid[i=cell(point)])return {};
        }
        Vec relative=mid[i]-a.velocity;
        float speed=relative.length(),vn=relative.dot(a.normal);
        Vec tangent=relative-a.normal*vn;
        Vec shear=tangent*(a.rough*speed*.5f*rho);
        Vec normal=a.normal*(a.resolved?-p[i]*rho*h/dt:
                (vn<0?.5f*rho*a.drag*speed*vn:0.f));
        Vec j=(shear+normal)*(a.area*dt);
        Vec pulse=a.normal*(-pressure[i]*a.area*dt);
        if(!a.resolved){
            // The incident pressure acts on both sides. Resolved solids
            // already received their opposing air reaction via projection.
            j=j.limit(kg*speed*.42f);
        }
        return {j+pulse,a.resolved?shear*(a.area*dt):j,a.resolved?Vec{}:pulse,i};
    }
    void react(const Transfer& t){
        if(t.i>=0)recoil[t.i]+=t.slow+t.acoustic;
    }
    void return_loads(){
        cells([&](int i){
            if(!recoil[i].norm2())return;
            Vec dv=recoil[i]*(-.5f/kg);
            for(int d=0;d<3;d++){
                int j=i-stride[d];
                float denom=get(open[i],d)+get(open[j],d);
                if(!denom)continue;
                float v=get(dv,d)*2.f/denom;
                part(flow[i],d)+=v*get(open[i],d);
                part(flow[j],d)+=v*get(open[j],d);
            }
            recoil[i]={};
        });
        centres();
    }
    void rigid(const vector<Patch>& faces,const vector<float>& mass,float dt){
        vector<Transfer> transfers;
        transfers.reserve(faces.size());
        vector<float> demand(bodies.size(),0),cap(bodies.size(),0);
        for(auto& a:faces){
            auto t=load(a,dt);
            transfers.push_back(t);
            demand[a.body]+=t.j.length();
            float speed=t.i>=0?(mid[t.i]-a.velocity).length()+std::abs(pressure[t.i])/(rho*c):0;
            cap[a.body]=std::max(cap[a.body],mass[a.body]*speed*.8f);
        }
        for(size_t k=0;k<faces.size();k++){
            auto& a=faces[k];auto& out=bodies[a.body];
            auto t=transfers[k];
            float s=demand[a.body]>0?std::min(1.f,cap[a.body]/demand[a.body]):0;
            Vec j=t.j*s;
            out.impulse+=j;out.angular+=a.arm.cross(j);
            out.used+=j.length();out.cost+=t.j.length();out.work+=j.dot(a.velocity);
            t.slow*=s;t.acoustic*=s;react(t);
        }
        if(!faces.empty())return_loads();
    }
    // Integrate dilute drag against the *same* carrier mass for shares
    // within one cell. Solve the implicit air recoil before giving the
    // caller the terminal velocity. The transport interval, including a
    // partial birth, and the analytic gravity term must match the cloud.
    Bytes dilute(Reader& r){
        float dt=r.real(),rate=r.real();Vec g=r.vec();
        int count=r.integer(32768);
        bool variable=r.left==size_t(count)*88;
        check(dt>0&&dt<=.101f&&rate>0&&rate<=1000&&(variable||r.left==size_t(count)*64));
        struct Share {Vec u,j;float scale;int i;};
        vector<Share> items;
        vector<Vec> sum(size);
        vector<float> beta(size);
        for(int k=0;k<count;k++){
            Vec x=r.vec(),v=r.vec();
            float mass=r.real()*1.e-6f,age=std::max(0.f,dt-float(r.real()));
            check(mass>0&&age<=dt);
            if(variable)g=r.vec();
            float gain=-std::expm1(-age*rate);
            int i=inside(x)?cell(x):-1;
            Vec u=velocity(x),j=((u-v)*gain+g*(gain/rate-age))*mass;
            items.push_back({u,j,mass*gain,i});
            if(i>=0){sum[i]+=j;beta[i]+=mass*gain;}
        }
        if(recoil.empty())recoil.resize(size);
        Bytes result;
        for(auto& item:items){
            Vec dv;
            if(item.i>=0){
                dv=sum[item.i]/(kg+beta[item.i]);
                recoil[item.i]+=item.j-dv*item.scale;
            }
            append(result,item.u-dv);
        }
        return result;
    }
    // An energy-weighted observation valid with or without a source.
    // The gradient integral measures spatial variation. The carrier
    // energy and acoustic pressure are separate from paid work.
    void statistics(Bytes& result)const{
        Vec mean;
        double linear=0,variation=0,acoustic=0,weight_sum=0;
        cells([&](int i){
            if(solid[i])return;
            float v2=mid[i].norm2(),p2=sq(pressure[i]/(rho*c));
            mean+=(position[i]-corner)*(v2+p2);
            weight_sum+=v2+p2;
            linear+=v2;
            variation+=(mid[i]-mid[i-1]).norm2()*open[i-1].x+
                (mid[i]-mid[i-row]).norm2()*open[i-row].y+
                (mid[i]-mid[i-slab]).norm2()*open[i-slab].z;
            acoustic+=p2;
        });
        append(result,weight_sum>1.e-12?corner+mean/float(weight_sum):corner+Vec{nx*h,ny*h,nz*h}*.5f);
        append(result,float(.5*kg*linear));
        append(result,float(.5*kg*variation/(h*h)));
        append(result,float(.5*kg*acoustic));
    }
    Bytes step(Reader& r,vector<Block> geometry={}){
        float dt=r.real();check(dt>0&&dt<=.101f);
        Vec far=r.vec(),g=r.vec();
        check(far.length()<=100);
        vector<Wind> next(r.integer(drive_limit));
        for(auto& w:next)w.read(r,dt);
        size_t first=geometry.size();
        geometry.resize(first+r.integer(1024));
        for(size_t k=first;k<geometry.size();++k){
            auto& b=geometry[k];
            b.p=r.vec();b.axes=r.axes();b.half=r.vec();b.v=r.vec();b.spin=r.vec();b.centre=r.vec();
            check(b.p.abs().high()<1.e6f&&b.half.abs().high()<1.e5f&&b.half.x>0&&b.half.y>0&&b.half.z>0);
            b.planes.resize(r.integer(256));
            for(auto& n:b.planes)for(auto& x:n)x=r.real();
        }
        int count=r.integer(256);
        vector<float> mass(count);
        vector<Patch> patches;
        for(int j=0;j<count;j++){
            mass[j]=r.real();check(mass[j]>0);
            Vec p0=r.vec(),v=r.vec(),spin=r.vec();
            float cd=r.real(),friction=r.real();
            bool resolved=r.integer(1);
            int num=r.integer(4096);
            check(cd>=0&&cd<=5&&friction>=0&&friction<=2&&patches.size()+num<=65536);
            for(int k=0;k<num;k++){
                Vec point=r.vec(),normal=r.vec();float area=r.real();
                check(area>0&&area<1000&&std::abs(normal.norm2()-1)<.01f);
                Vec arm=point-p0;
                patches.push_back({point,normal,v+spin.cross(arm),arm,area,friction,cd,j,resolved});
            }
        }
        phenomena.read(r,generation);
        ++generation;
        winds.swap(next);blocks.swap(geometry);bodies.assign(count,Force{});recoil.resize(size);
        interval=dt;gravity=g;ambient=far;
        // Include the previous interval's returned momentum before this
        // interval's boundary conditions, projection and paid inputs.
        return_loads();
        obstacles();
        if(!phenomena.requests.empty())phenomena.brake(*this);
        drive(dt);
        float maxv=0;
        cells([&](int i){maxv=std::max(maxv,flow[i].abs().high());});
        int parts=std::clamp(int(std::ceil(maxv*dt/h)),1,12);
        for(int k=0;k<parts;k++)drift(dt/parts);
        project();
        propagate(dt);
        centres();
        rigid(patches,mass,dt);
        Bytes result;
        append(result,peak);append(result,wave_peak);append(result,div_rms);append(result,float(parts));
        statistics(result);
        if(!concentration.empty())std::fill(concentration.begin(),concentration.end(),Vec{});
        for(auto& w:winds)w.result.write(result);
        for(auto& b:bodies)b.write(result);
        return result;
    }
    // Sample a single completed field for precipitation, suspended media
    // or observers. Traces stop at a closed face even for a thin baffle.
    float reach(Vec a,Vec b,int* normal=nullptr)const{
        // Work in exactly the coordinates used by cell(). Nudging a
        // slow trace along its direction can put its origin on the far
        // side of a sealed face before the first crossing is tested.
        Vec from=(a-corner)/h,to=(b-corner)/h,dir=to-from;
        if(int(from.x)==int(to.x)&&int(from.y)==int(to.y)&&int(from.z)==int(to.z)
           &&from.x>=0&&to.x>=0&&from.y>=0&&to.y>=0&&from.z>=0&&to.z>=0
           &&from.x<nx&&from.y<ny&&from.z<nz)return solid[index_at(from)]?0.f:1.f;
        float start=0,end=1;
        Vec extent{float(nx),float(ny),float(nz)};
        for(int d=0;d<3;d++){
            float x=get(from,d),v=get(dir,d);
            if(!v){if(x<0||x>=get(extent,d))return 1;continue;}
            float u=-x/v,w=(get(extent,d)-x)/v;
            start=std::max(start,std::min(u,w));end=std::min(end,std::max(u,w));
        }
        if(end<=start)return 1;
        int i=index_at(from+dir*start);
        if(solid[i])return start;
        Vec t,ds;
        int ids[3]={i%row,i%slab/row,i/slab};
        for(int d=0;d<3;d++){
            float v=get(dir,d);
            float face=float(ids[d]-(v<0));
            part(t,d)=v?(face-get(from,d))/v:2.f;
            part(ds,d)=v?1.f/std::abs(v):2.f;
        }
        for(int n=0;n<nx+ny+nz;++n){
            int d=t.x<t.y?(t.x<t.z?0:2):(t.y<t.z?1:2);
            if(get(t,d)>end)break;
            int s=stride[d]*(get(dir,d)>0?1:-1);
            if(!get(open[s>0?i:i+s],d)){
                if(normal)*normal=(d+1)*(s>0?-1:1);
                // A distance on the incident side, independent of this
                // step's speed. Allow for rounding at large coordinates.
                float scale=std::max(std::abs(get(a,d)),std::abs(get(corner,d)));
                float pad=.00008f+4*std::numeric_limits<float>::epsilon()*scale/h;
                return std::max(0.f,get(t,d)-pad*get(ds,d));
            }
            ids[d]+=s>0?1:-1;
            if(ids[d]<1||ids[d]>get(extent,d))break;
            i+=s;part(t,d)+=get(ds,d);
        }
        return 1;
    }
    bool visible(int i,int j)const{
        if(i==j||blocks.empty())return true;
        if(solid[i])return false;
        // Neighbouring emitters share a cache line, never the result of
        // a ray. A collision can only force the exact same query again.
        constexpr unsigned slots=1<<16;
        if(sight.empty())sight.resize(slots);
        uint32_t from=uint32_t(i),block=uint32_t(j)>>5,bit=1u<<(j&31);
        auto& entry=sight[(from*2654435761u+block)&(slots-1)];
        if(entry.from!=from||entry.block!=block)entry={from,block};
        if(!(entry.known&bit)){
            entry.known|=bit;
            if(reach(position[i],position[j])>=1)entry.clear|=bit;
        }
        return (entry.clear&bit)!=0;
    }
    // The shared boundary can be thinner than a voxel. Closed faces
    // count even when neither incident cell centre lies in a solid.
    int closed_faces(int i)const{
        return (!open[i-1].x)|(!open[i].x<<1)|(!open[i-row].y<<2)|
               (!open[i].y<<3)|(!open[i-slab].z<<4)|(!open[i].z<<5);
    }
    // Conservative density observation, independent of drawing. A share
    // remains in its physical owner even when it leaves the local grid.
    // Do not smear it across a wall or double count its gas fraction.
    Bytes observe(Reader& r){
        int n=r.integer(32768);
        check(r.left==size_t(n)*56);
        if(concentration.empty())concentration.resize(size);
        struct Entry {int index;float weight;};
        vector<Entry> kernels;
        for(int k=0;k<n;k++){
            Vec point=r.vec(),mass=r.vec();
            float radius=std::clamp(float(r.real())*1.7f,1.2f*h,3.2f*h);
            if(!inside(point))continue;
            kernels.clear();
            float denominator=0;
            region(point,Vec{radius,radius,radius},[&](int i){
                float u=1-(position[i]-point).norm2()/sq(radius);
                if(u<=0||solid[i]||reach(point,position[i])<1)return;
                float w=sq(u);denominator+=w;
                kernels.push_back({i,w});
            });
            for(auto e:kernels)concentration[e.index]+=mass*(e.weight/(denominator*h*h*h));
        }
        return {1};
    }
    Bytes queries(int op,Reader& r,const uint8_t* data,size_t bytes)const{
        constexpr int limit=262144;
        check(bytes%sizeof(Vec)==0&&bytes<=limit*sizeof(Vec));
        int num=int(bytes/sizeof(Vec));
        vector<Vec> q(num);
        if(bytes)std::memcpy(q.data(),data,bytes);
        for(auto v:q)check(v.valid()&&v.abs().high()<1.e6f);
        if(op==35){
            for(auto& v:q)v=velocity(v);
        }else if(op==36){
            // The grid transports air. A free material flight touches
            // the actual boundary, even if it shares an occupied cell.
            check(num%2==0&&!r.left);
            num/=2;
            Barriers walls(*this);
            Bytes hits;
            hits.reserve(num*4*sizeof(float));
            for(int i=0;i<num;i++){
                Vec normal;
                float fraction=walls.sweep(q[i],q[num+i],normal);
                append(hits,fraction);
                append(hits,normal);
            }
            return hits;
        }else if(op==37){
            float dt=r.real();check(dt>0&&dt<=.101f);
            for(auto& a:q){
                Vec v=velocity(a),dir=velocity(a+v*(.5f*dt))*dt;
                float t=reach(a,a+dir);
                if(t<1){
                    // Slip along the wall where the tangential path is open.
                    Vec q0=a+dir*t;
                    for(int d=0;d<3;d++){
                        Vec sub=axis[d]*(get(dir,d)*(1-t));
                        q0+=sub*reach(q0,q0+sub);
                    }
                    a=q0;
                }else a+=dir;
            }
        }else if(op==44){
            for(auto& a:q)a=!inside(a)||concentration.empty()?Vec{}:upstream(concentration,cell(a),(a-position[cell(a)])/h);
        }else if(op==38){
            for(auto& a:q){
                if(!inside(a)){a={};continue;}
                int i=cell(a);
                a={pressure[i],p[i],float(solid[i])};
            }
        }else check(false);
        check(!r.left);
        Bytes out(num*sizeof(Vec));
        if(num)std::memcpy(out.data(),q.data(),out.size());
        return out;
    }
};

static Bytes air_command(std::unique_ptr<Air>& air,int op,Reader& r,const uint8_t* data,size_t bytes){
    if(op==33){
        check(!bytes);air=std::make_unique<Air>(r);
        return {1};
    }
    check(bool(air));
    if(op==34){check(!bytes);return air->step(r);}
    if(op==39){check(!bytes);return air->dilute(r);}
    if(op==42){
        check(!bytes&&!r.left);
        // A central, wall-aware derivative of the instantaneous overpressure.
        // Do not differentiate a ray clipped by scene depth in screen space.
        Bytes data;data.reserve(air->nx*air->ny*air->nz*16);
        air->cells([&](int i){
            Vec slope;
            for(int d=0;d<3;d++){
                int s=air->stride[d];
                float left=Air::get(air->open[i-s],d),right=Air::get(air->open[i],d);
                Air::part(slope,d)=(left*(air->pressure[i]-air->pressure[i-s])
                              +right*(air->pressure[i+s]-air->pressure[i]))/(2*air->h);
            }
            Air::append(data,slope);
            Air::append(data,air->pressure[i]);
        });
        return data;
    }
    if(op==43){check(!bytes);return air->observe(r);}
    return air->queries(op,r,data,bytes);
}
}
