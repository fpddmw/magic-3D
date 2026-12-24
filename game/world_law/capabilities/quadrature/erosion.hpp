#pragma once
namespace matter {
// Local thermal refinement splits the *occupied* region in its material
// chart. The cut is shared, not a second deposit. Cold, untouched regions
// retain their original geometry, frame and mass.
void Domain::refine_hot_zone(const ThermalSite& site){
    if(facets.empty()||site.cooling||site.phase==1)return;
    const float h=par.h;
    // Do not partition a receding boundary into sub-resolution slivers
    // on every submillimetre movement of the support. The original grain
    // keeps those milligrams and can still exchange its remaining heat.
    const int64_t minimum=std::max<int64_t>(1,std::llround(.28*par.solid_rho*1.e6*h*h*h));
    for(size_t i=0;i<a.size()&&facets.size()<facet_limit&&a.size()<point_limit;++i){
        if(!a[i].facet)continue;
        while(facets.size()<facet_limit&&a.size()<point_limit){
            auto& f=facets[a[i].facet-1];
            Cell& cell=a[i];
            Shell& s=f.shell;
            if(s.count+1>=wall_limit||cell.mg<2*minimum||s.radius<1.14f*h)break;
            if(site.clearance(cell.p)<-s.radius)break;
            Vec center=f.local(cell,site.center);
            // Remove whole dry pieces with the supporting planes of the
            // source. Refine the small part *inside* its footprint, never
            // a uniform subdivision of the two banks on either side.
            float tolerance=std::min(.55f*h,.24f*site.half.high());
            bool missed=false;
            if(site.shape!=Region::Path)for(int k=0;k<s.count;k++){
                Wall w=s.planes[k];
                Vec n=site.frame.local(f.axes.world(w.n));
                float offset=site.shape==Region::Sphere?site.half.x:n.abs().dot(site.half);
                if(w.side(center)>=offset-tolerance*.42f){missed=true;break;}
            }
            if(missed)break;
            float over=tolerance;
            Vec axis;
            float split=0;
            if(site.shape==Region::Cylinder||site.shape==Region::Path){
                // Subdivide only across a boundary. A bend of a swept path
                // cannot be described by a single global clipping plane.
                for(int k=0;k<s.size;k++){
                    Vec q=f.vertex(cell,k);
                    auto hit=site.sample(site.local(q));
                    if(hit.distance>over){
                        auto n=f.axes.local(site.frame.world(hit.normal));
                        float plane=n.dot(s.points[k])-hit.distance;
                        if(plane+s.bound(-n)<=tolerance)continue;
                        over=hit.distance;axis=n;split=plane;
                    }
                }
            }else if(site.shape==Region::Sphere){
                for(int k=0;k<s.size;k++){
                    Vec radial=s.points[k]-center;
                    float excess=radial.length()-site.half.x;
                    if(excess>over){
                        axis=radial.unit();over=excess;
                        split=axis.dot(center)+site.half.x;
                    }
                }
            }else{
                for(Vec u:{site.frame.x,site.frame.y,site.frame.z})for(float sign:{-1.f,1.f}){
                    Vec n=f.axes.local(u)*sign;
                    float distance=n.dot(center)+site.frame.local(u).abs().dot(site.half);
                    float excess=s.bound(n)-distance;
                    if(excess>over){axis=n;over=excess;split=distance;}
                }
            }
            if(axis.norm2()>.5f){
                if(-s.bound(-axis)>split-tolerance*.42f)break;
            }else{
                // Limit the size of the first mobile droplet when the core
                // melts. Inside the heat source the cut follows the grain.
                if(s.volume<6.f*h*h*h||s.radius<1.48f*h)break;
                float longest=0;
                for(Vec u:{Vec{1,0,0},Vec{0,1,0},Vec{0,0,1}}){
                    float span=s.bound(u)+s.bound(-u);
                    if(span>longest){longest=span;axis=u;}
                }
                split=.5f*(s.bound(axis)-s.bound(-axis));
            }
            if(!cell.region)cell.region=cell.uid;
            if(!divide_grain(int(i),axis,split,minimum))break;
        }
    }
}
// A single plane partitions the actual occupied volume. Thermal detail
// and structural resolution both use these two complementary shells.
bool Domain::divide_grain(int i,Vec axis,float split,int64_t minimum){
    if(a.size()>=point_limit||facets.size()>=facet_limit)return false;
    Cell& cell=a[i];
    Crystal& f=facets[cell.facet-1];
    Shell& s=f.shell;
    if(s.count+1>=wall_limit||cell.mg<2*minimum)return false;
    Planes pp;pp.copy(s);
    Crystal other=f;
    Shell left;
    pp.add(axis,split);
    float radius=2*(s.center.length()+s.radius);
    if(!pp.intersect(left,radius))return false;
    pp.copy(s);pp.add(-axis,-split);
    if(!pp.intersect(other.shell,radius))return false;
    float fraction=left.volume/(left.volume+other.shell.volume);
    int64_t m=std::llround(cell.mg*double(fraction));
    if(m<minimum||cell.mg-m<minimum)return false;
    Vec root=f.origin(cell);
    Vec spin=local_spin(*this,cell);
    // Both pieces retain the same material origin and complementary
    // half spaces. A bound point can therefore follow either child.
    cell.source_chart=cell.chart_id();
    Cell second=cell;
    second.uid=next_id++;
    inherit_edges(cell.uid,second.uid);
    f.shell=left;
    f.sealed=other.sealed=true;
    f.pinned=other.pinned=0;
    cell.energy=std::llround(double(second.energy)*(double(m)/cell.mg));
    cell.bound.partition(second.bound,double(m)/cell.mg);
    cell.mg=m;second.mg-=m;
    second.energy-=cell.energy;
    f.place(cell,root);other.place(second,root);
    partition_motion(cell,second,second.p-cell.p,spin,f.shell.intrinsic,other.shell.intrinsic);
    cell.bond_area*=fraction;
    second.bond_area-=cell.bond_area;
    facets.push_back(other);
    second.facet=uint32_t(facets.size());
    partition_seams(cell,second,axis,split);
    a.push_back(second);
    dirty=true;
    return true;
}
// Move one exposed boundary towards the remaining core until its measured
// lost volume equals the paid transfer. distribute() restores the first
// moment by moving the remaining centre by the opposite amount.
Vec Domain::erode(int i,Cell& liquid,Vec hot){
    auto& c=a[i];
    auto& f=facets[c.facet-1];
    liquid.facet=0;
    liquid.area=0;
    liquid.p=c.p;liquid.rest=c.p;
    if(liquid.mg==c.mg)return {};
    f.sealed=true;
    f.pinned=0;
    float keep=float(c.mg-liquid.mg)/float(c.mg);
    float target=f.shell.volume*keep;
    int face=0;
    f.distance(c,hot,face);
    Vec n=f.shell.planes[face].n;
    Planes pp;pp.copy(f.shell);
    float low=-f.shell.bound(-n),high=f.shell.planes[face].d;
    Shell best=f.shell;
    float radius=2*(f.shell.center.length()+f.shell.radius);
    for(int k=0;k<18;k++){
        Shell candidate;
        pp.plane[face].d=.5f*(low+high);
        if(!pp.intersect(candidate,radius)||candidate.volume<target)low=pp.plane[face].d;
        else{high=pp.plane[face].d;best=candidate;}
    }
    Vec shift=f.axes.world(best.center-f.shell.center);
    // Keep the lever arm local even when only a milligram remains.
    Vec separation=(-shift*(double(c.mg)/liquid.mg)).limit(2.f*f.shell.radius);
    liquid.p+=separation*keep;
    liquid.rest=liquid.p;
    f.shell=best;
    c.area=best.area*.5f;
    c.rest=f.chart+f.shell.center;
    return separation;
}
}
