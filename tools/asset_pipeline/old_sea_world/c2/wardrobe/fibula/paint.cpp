// Local colour, accents and thread normals in the flat pattern. No lighting
// direction, view, frame, projected marks or pre-baked shadows of other pieces.
#include "relief.cpp"
#include <vector>
using std::cos;
using std::sin;
using std::floor;
using std::abs;

namespace chalk {
constexpr float TAU=6.28318530718f;
inline V mix(V a,V b,float f){return a+(b-a)*f;}
inline float mix(float a,float b,float f){return a+(b-a)*f;}
inline V sample(const byte* d){return V{float(d[0]),float(d[1]),float(d[2])}*(1.f/255.f);}
inline float rnd(int i,int j){
    uint32_t h=uint32_t(i)*0x761fb4du+uint32_t(j)*0x5e057ac5u;
    h=(h^(h>>15))*0x90184f7bu;
    h=(h^(h>>14))*0xa948957du;
    return float(h^(h>>16))*(1.f/2147483648.f)-1.f;
}

inline float daub(float u,float v,float hardness=.83f){
    int x=int(floor(u)),y=int(floor(v));
    float a=ease(.5f-hardness*.5f,.5f+hardness*.5f,u-x);
    float b=ease(.5f-hardness*.5f,.5f+hardness*.5f,v-y);
    return mix(mix(rnd(x,y),rnd(x+1,y),a),mix(rnd(x,y+1),rnd(x+1,y+1),a),b);
}
inline float weft(float v,float t){return sin(v+t*.26f+.24f*sin(t*.36f));}
inline float bump(float x){return std::exp(-x*x);}
inline float seam(float d,float middle,float width){
    return bump((d-middle)/width);
}
inline float fleck(float u,float v,float tau){
    // Broken, tapered bristle ends. Do not just lay noise on top.
    int y=int(floor(v));
    u+=.47f*rnd(y,21);
    int x=int(floor(u));
    float s=u-x, t=v-y-.5f;
    t+=.19f*(s-.5f)*rnd(y,x)+.045f*sin(tau);
    float thick=.31f+.10f*rnd(x,y);
    float k=ease(.53f,.23f,abs(s-.5f)+.28f*abs(t));
    return rnd(x+53,y)*ease(thick+.1f,thick-.03f,abs(t)+.12f*sq(2.f*s-1.f))*k;
}

inline void plate(const float*p,V sig,V old,V&base,V&n){
    float u=(p[10]-.5f)*37.f,v=(p[11]-.5f)*37.f;
    float a=std::atan2(v,u),r=sqrt(sq(u)+sq(v));
    float tooth=daub(u*5.f,v*5.f);
    float rub=daub(u*.59f,v*.59f);
    float polish=sin(81.f*r+rub)+sin(116.f*r+tooth);
    float burr=sin(119.f*a+1.31f*r)*ease(1.f,7.f,r);
    float spot=daub(2.5f*u+sin(v),2.72f*v);
    float wear=saturate(.98f*sig.x+.048f*tooth+.062f*rub+.03f*burr+.006f*polish);
    V raw=mix({.214f,.149f,.104f},{.741f,.476f,.236f},ease(.09f,.91f,wear));
    raw=mix(raw,{.974f,.851f,.576f},.62f*ease(.73f,.96f,wear)+.09f*sig.y);
    V oxide={.298f,.306f,.223f};
    base=mix(raw,oxide,ease(.57f,.96f,rub*.63f+spot*.49f)*(1.f-sig.x));
    n=old+V{.023f*polish+.031f*spot,.038f*burr+.026f*tooth,0.f};
}

inline void cloth(int piece, int x, int y, float mm, const float*p, V&sig, V old,
                  float ridge, V&base,V&n) {
    float u=x*mm+piece*59.f,v=y*mm-71.f*piece;
    float border=p[6],along=p[7],d=p[8],s=p[9];
    float warp=daub(u*.047f,v*.021f);
    float flank=daub(u*.031f+37.f,v*.037f-.23f*warp);
    float thin=daub(u*.41f+.56f*warp,v*.13f);
    float h=u+2.45f*warp+.17f*thin+2.73f*sin(.016f*v);
    float broad=daub(h*.033f,v*.009f,.29f);
    float butter=daub(h*.092f,v*.019f,.21f);
    float coat=daub(u*.237f+v*.043f+warp*.41f,v*.068f,.53f);
    float dry=daub(h*.81f,v*.46f);
    // The warp runs down the cut chart. A few angled strokes cross a plane
    // and break up the lit side, but stop at the separately turned selvage.
    float brush=fleck(.031f*v+.016f*h,.178f*h-.014f*v+.45f*warp,thin*713.f);
    float glint=fleck(.100f*v-.050f*h,.41f*h+.20f*v,coat*67.f);
    float lint=fleck(.27f*v-.103f*h,.61f*h+.032f*v,thin*501.f);
    float plane=.48f*broad+.36f*butter+.22f*coat+.218f*brush+.16f*glint;
    float umber=(1.f-sig.z);
    float dune=.50f+.47f*flank+.17f*warp+.28f*plane-.34f*umber;
    V ivory={.885f,.810f,.741f}, lilac={.806f,.775f,.824f};
    V apricot={.912f,.770f,.621f}, highlight={1.f,.971f,.919f};
    V fill=mix(lilac,ivory,saturate(.59f+.35f*dune+.46f*plane-.23f*sig.y));
    fill=mix(fill,apricot,.56f*ease(.57f,1.19f,dune+.21f*butter));
    fill=mix(fill,lilac,.33f*ease(-.22f,.51f,coat*.55f-.32f*dune+glint));
    V dark={.567f,.463f,.437f};
    fill=mix(fill,dark,saturate(.415f*umber+.18f*(1.f-ease(.0f,12.f,border))));
    float rise=ease(.02f,.74f,ridge+plane*.36f);
    fill=mix(fill,highlight,saturate(.49f*rise+.44f*ease(.34f,.78f,brush)));
    // Thin unbleached ground and denser woven facing. The dashes are
    // registered to the actual folded edge and follow its arc length.
    d+=.33f*sin(.076f*s+.83f)+.18f*cos(.12f*s)+.27f*cos(.023f*s+1.5f);
    if(!piece)d*=1.16f;
    float tape=sig.y;
    float twill=sin(d*3.46f+s*2.38f+thin*.33f);
    float stitch=seam(border,5.2f,.425f)*ease(-.5f,.26f,sin(along*1.56f+.1f*thin));
    float laid=seam(d,26.f,.53f)*ease(-.4f,.24f,sin(s*1.39f));
    float bar=seam(d,15.6f,.97f)*(.55f+.45f*cos(2.12f*s+1.4f*d));
    float twist=.62f*daub(s*.062f,.41f*d)+.38f*daub(.341f*s,.72f*d);
    float tag=seam(d,23.5f,.41f)*ease(-.37f,.68f,twist);
    float weftline=seam(d,14.f,.24f)*ease(.22f,.68f,twist);
    float bobbin=daub(.034f*s,3.2f);
    float slub=daub(.108f*s,d*.38f,.41f);
    float offset=.33f*twist+.24f*bobbin+.16f*dry;
    float raised=stripe(20.22f+offset,1.82f+.48f*bobbin+.32f*slub,d);
    float fine=stripe(11.67f-offset,.94f+.38f*slub,d);
    float spall=ease(.26f,.81f,twist*.49f+slub*.56f+.15f*dry);
    float skip=.36f*ease(.41f,.77f,daub(s*.07f,d*.27f)-dry*.31f);
    float cord=sin(4.08f*s+1.55f*d+twist);
    float yellow=saturate(max(raised,fine)+.50f*tag+.37f*weftline);
    sig.x=saturate(yellow*(.97f-.41f*spall-skip+.156f*cord+.064f*rnd(x,y)));
    sig.x*=ease(2.f,8.4f,border);
    sig.y=tape*(.947f+.046f*twill);
    fill=mix(fill,{.803f,.699f,.576f},saturate(.36f*tape+.58f*laid+.39f*stitch+.31f*bar));
    float strand=TAU*(u*.709f+.049f*thin+.29f*flank);
    float pick=TAU*(v*.85f+.085f*warp+.068f*coat);
    float over=.5f+.5f*cos((strand+pick)*.5f);
    float wu=weft(strand,pick*.61f)*(.38f+.62f*over);
    float wv=weft(pick,strand*.61f)*(.96f-.49f*over);
    float tooth=rnd(x,y);
    float trace=.013f*(wu+wv)+.010f*dry+.010f*tooth+.024f*lint;
    float accent=.057f*brush+.057f*glint+.011f*butter+.022f*coat;
    // Broken highlights stay on the raised side of the fold. Change
    // the stroke length at the hem to pick up the denser woven return.
    float chalk=fleck(u*.164f+v*.072f+flank*.117f,h*.55f-v*.14f,thin*3.4f);
    float strand_tip=ease(.19f,.83f,glint+.36f*chalk+.17f*lint);
    float glimmer=(.71f*ease(.35f,.79f,brush)+.56f*strand_tip)*(.45f+.42f*rise);
    float drypoint=ease(.36f,.86f,chalk-.25f*butter);
    base=fill*(1.f+.035f*plane+trace+accent+.024f*rise);
    base=mix(base,highlight,saturate(glimmer+.63f*drypoint));
    base=mix(base,dark,.29f*ease(.27f,.82f,-brush*.73f-.41f*coat-.27f*glint));
    float density=1.f-.42f*tape-.30f*sig.x;
    float tx=(.072f*wu+.018f*tooth+.024f*thin)*density+.073f*twill*tape+.179f*cord*sig.x;
    float ty=(.067f*wv-.022f*dry+.021f*lint)*density+.064f*twist*tape-.165f*cord*sig.x;
    n=old+V{tx+.032f*brush,-ty-.042f*glint+.036f*stitch,0.f};
}
}

extern "C" void illuminate(int w,int h,int piece,float mm,const float*hi,
                const byte*valid,const byte*sculpt,byte*mask,byte*ground,byte*woven) {
    for(int y=0;y<h;y++) for(int x=0;x<w;x++){
        int j=y*w+x;
        if(!valid[j])continue;
        const float *p=hi+j*12;
        V sig=chalk::sample(mask+j*3);
        V old=chalk::sample(sculpt+j*3)*2.f-V{1.f,1.f,1.f};
        V base,n;
        if(piece==5)chalk::plate(p,sig,old,base,n);
        else{
            float ridge;
            horizon(w,h,x,y,hi,valid,false,read(p),unit(read(p+3)),ridge);
            chalk::cloth(piece,x,y,mm,p,sig,old,ridge,base,n);
        }
        set(mask+j*3,sig);
        set(ground+j*3,base);
        normal(woven+j*3,n);
    }
}

// Stroke colour is in sRGB, stroke thickness in mm. This short-range
// layer affects the tangent normal of the paint and fabric only.
extern "C" void scumble(int w,int h,int count,float mm,const float*brush,
        const byte*valid,const byte*mask,byte*ground,byte*woven,byte*ink) {
    using namespace chalk;
    std::vector<float> height(w*h,0.f);
    const V glaze[]={{1.f,.996f,.961f},{.924f,.682f,.396f},{.675f,.699f,.859f},{.57f,.442f,.404f}};
    for(int k=0;k<count;k++) {
        const float *q=brush+10*k;
        float dx=q[4]-q[0],dy=q[5]-q[1];
        float length=sqrt(sq(dx)+sq(dy));
        float tx=dx/length,ty=dy/length;
        float bend=(q[3]-q[1])*tx-(q[2]-q[0])*ty;
        float width=q[6], pressure=q[8], seed=q[9];
        int slot=int(q[7]);
        float envelope=width+abs(bend)+4.f;
        int x1=max(0,int((min(q[0],q[4])-envelope)/mm));
        int x2=min(w,int((max(q[0],q[4])+envelope)/mm)+1);
        int y1=max(0,int((min(q[1],q[5])-envelope)/mm));
        int y2=min(h,int((max(q[1],q[5])+envelope)/mm)+1);
        for(int y=y1;y<y2;y++) for(int x=x1;x<x2;x++){
            int j=y*w+x;
            if(!valid[j])continue;
            float u=(x+.5f)*mm-q[0],v=(y+.5f)*mm-q[1];
            float a=(tx*u+ty*v)/length;
            if(a<0.f||a>1.f)continue;
            float across=tx*v-ty*u;
            float middle=4.f*a*(1.f-a)*bend;
            float taper=.17f+.54f*sin(3.14159f*a)+.26f*(1.f-a);
            float edge=(across-middle)/width+.058f*cos(seed+11.f*a);
            if(abs(edge)>.74f)continue;
            float b=daub(a*3.6f+seed,edge*width*1.36f,.44f);
            float fan=ease(.61f,.23f,abs(edge-.032f*b)/taper);
            float lobe=ease(.014f,.19f,a)*ease(1.f,.707f,a);
            float scratch=sin((edge*width+seed)*4.9f+1.4f*b);
            float flow=pressure*(.88f+.12f*scratch+.37f*b+.107f*rnd(x,y))*fan*lobe;
            float support=1.f-sample(mask+3*j).y*.92f;
            flow=saturate(flow*support);
            if(flow<.01f)continue;
            V base=sample(ground+3*j);
            set(ground+3*j,mix(base,glaze[slot],flow*(slot==3?.56f:.89f)));
            int swatch=j*3+min(slot,2);
            ink[swatch]=max(ink[swatch],pack(flow));
            float scale=slot==0?.263f:(slot==3?-.124f:.045f);
            height[j]+=flow*scale;
        }
    }
    for(int y=1;y<h-1;y++) for(int x=1;x<w-1;x++){
        int j=y*w+x;
        if(!valid[j])continue;
        V old=sample(woven+3*j)*2.f-V{1.f,1.f,1.f};
        V slope={height[j-1]-height[j+1],height[j+w]-height[j-w],0.f};
        normal(woven+3*j,old+slope*(.5f/mm));
    }
}

