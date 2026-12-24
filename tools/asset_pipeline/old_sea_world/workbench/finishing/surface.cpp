// Finishing adapters. Unmodified upstream implementations live in library/finish-source.zip.
// All rows cross this boundary as contiguous float32 or uint32 arrays.
#include "xatlas.h"
#include "mikktspace.h"
#include <algorithm>
#include <array>
#include <cmath>
#include <memory>
#include <vector>
#include <cstdint>

using Index = uint32_t;
using namespace std;
namespace {
using Atlas = unique_ptr<xatlas::Atlas, decltype(&xatlas::Destroy)>;
struct Mesh {
    int n;
    const Index *indices;
    const float *pos, *normal, *uv;
    float *out;
};
Mesh &args(const SMikkTSpaceContext *ctx) { return *static_cast<Mesh *>(ctx->m_pUserData); }
template<int dim> void vertex(float *v, const float *data, Index k) {
    copy_n(&data[k*dim], dim, v);
}
}

// With existing parametric UVs pack whole domains, including the unused texels of
// cuts. UV interpolation and loops inside each domain remain untouched.
extern "C" int arrange(Index n, const float *sizes, int res, int gutter, float *frames) {
    Atlas a(xatlas::Create(), xatlas::Destroy);
    const Index idx[] = {0,1,2, 2,3,0};
    // xatlas recognises instances by the complete declaration, including addresses.
    // Each domain needs its own pointer even though AddUvMesh copies the positions.
    vector<array<float,8>> positions(n);
    for (Index i=0; i<n; i++) {
        const float u=sizes[2*i], v=sizes[2*i+1];
        positions[i]={0,0, u,0, u,v, 0,v};
        xatlas::UvMeshDecl m;
        m.vertexUvData=positions[i].data(); m.vertexCount=4; m.vertexStride=2*sizeof(float);
        m.indexData=idx; m.indexCount=6; m.indexFormat=xatlas::IndexFormat::UInt32;
        if (xatlas::AddUvMesh(a.get(),m)!=xatlas::AddMeshError::Success) return -1;
    }
    xatlas::PackOptions op;
    op.resolution=res; op.blockAlign=true; op.padding=gutter;
    xatlas::Generate(a.get(), {}, op);
    if (a->atlasCount!=1 || a->chartCount!=n || a->meshCount!=n) return -2;
    const float edge=float(max(a->width,a->height));
    for (Index i=0; i<n; i++) {
        auto &m=a->meshes[i];
        if(m.vertexCount!=4 || m.chartCount!=1) return -3;
        for(Index k=0;k<4;k++) {
            auto &v=m.vertexArray[k];
            if(v.atlasIndex!=0 || v.xref>3) return -4;
            for(int d=0;d<2;d++) frames[i*8+v.xref*2+d] = v.uv[d]/edge;
        }
    }
    return int(edge);
}

// Retain correspondence per face corner. In particular an automatic seam must
// never average tangents, paint or coordinates from its opposite bank.
extern "C" int unwrap(Index nv, const float *p, const float *norm,
        Index count, const Index *idx, int res, int gutter, float *uv) {
    Atlas a(xatlas::Create(), xatlas::Destroy);
    xatlas::MeshDecl m;
    m.vertexPositionData=p; m.vertexPositionStride=12; m.vertexCount=nv;
    m.vertexNormalData=norm; m.vertexNormalStride=12;
    m.indexData=idx; m.indexCount=count; m.indexFormat=xatlas::IndexFormat::UInt32;
    if (xatlas::AddMesh(a.get(),m)!=xatlas::AddMeshError::Success) return -1;
    xatlas::PackOptions op;
    op.resolution=res; op.blockAlign=true; op.padding=gutter;
    xatlas::Generate(a.get(),{},op);
    if(a->atlasCount!=1 || !a->chartCount || a->meshes[0].indexCount!=count) return -2;
    auto &r=a->meshes[0];
    float extent=max(a->height,a->width);
    for(Index k=0;k<count;k++){
        auto &v=r.vertexArray[r.indexArray[k]];
        if(v.atlasIndex!=0 || v.xref!=idx[k]) return -3;
        uv[2*k]=v.uv[0]/extent;
        uv[2*k+1]=v.uv[1]/extent;
    }
    return int(a->chartCount);
}

extern "C" int tangent(int faces, const Index *idx, const float *p,
                        const float *norm, const float *uv, float *out) {
    Mesh mesh{faces,idx,p,norm,uv,out};
    SMikkTSpaceInterface api{};
    api.m_getNumFaces=[](auto c){return args(c).n;};
    api.m_getNumVerticesOfFace=[](const SMikkTSpaceContext*,int){return 3;};
    api.m_getPosition=[](auto c,float *v,int f,int i){auto &m=args(c);vertex<3>(v,m.pos,m.indices[f*3+i]);};
    api.m_getNormal=[](auto c,float *v,int f,int i){auto &m=args(c);vertex<3>(v,m.normal,m.indices[f*3+i]);};
    api.m_getTexCoord=[](auto c,float *v,int f,int i){auto &m=args(c);vertex<2>(v,m.uv,m.indices[f*3+i]);};
    api.m_setTSpaceBasic=[](auto c,const float *t,float sign,int f,int i){
        auto dst = &args(c).out[(f*3+i)*4]; copy_n(t,3,dst); dst[3]=sign;
    };
    SMikkTSpaceContext ctx{&api,&mesh};
    return genTangSpaceDefault(&ctx);
}

// Shared UV lookup for sampling, baking and authoring attachments. Pixels are
// centres in the unflipped glTF image. Interiors with two owners are reported.
extern "C" int lookup(int side, int count, const Index *tri, const float *st,
                      int *owner, float *weights) {
    int intersections=0;
    for(int f=0;f<count;f++){
        const float *a=&st[2*tri[3*f]],*b=&st[2*tri[3*f+1]],*c=&st[2*tri[3*f+2]];
        double bx=double(b[0])-a[0],by=double(b[1])-a[1];
        double cx=double(c[0])-a[0],cy=double(c[1])-a[1],det=bx*cy-by*cx;
        if(abs(det)<1e-16) continue;
        int x0=max(0,int(floor(min({a[0],b[0],c[0]})*side)));
        int x1=min(side-1,int(ceil(max({a[0],b[0],c[0]})*side)));
        int y0=max(0,int(floor(min({a[1],b[1],c[1]})*side)));
        int y1=min(side-1,int(ceil(max({a[1],b[1],c[1]})*side)));
        for(int y=y0;y<=y1;y++)for(int x=x0;x<=x1;x++){
            const double dx=(x+0.5)/side-a[0], dy=(y+0.5)/side-a[1];
            const double u=(dx*cy-dy*cx)/det,v=(dy*bx-dx*by)/det,w=1.-u-v;
            const int k=y*side+x;
            if(min({u,v,w}) < -1e-7) continue;
            if(owner[k]>=0 && min({u,v,w}) > 1e-5 &&
                min({weights[k*3],weights[k*3+1],weights[k*3+2]})>1e-5f) ++intersections;
            owner[k]=f; weights[3*k]=float(w); weights[3*k+1]=float(u); weights[3*k+2]=float(v);
        }
    }
    return intersections;
}
