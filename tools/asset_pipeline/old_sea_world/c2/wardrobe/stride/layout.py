"""S0. Tailoring drawings for the L12 figure. Dimensions are millimetres.

L12 supplies landmarks, not seam lengths. First develop each open surface with
a conformal initialisation and local rotations, then redraft ease, cut lines,
the common opened sleeve and the two full skirt gores. The guide grid serves
only to lay each cut down for the first fitting. No tether to L12 survives.
"""
import argparse
import json
from pathlib import Path

import numpy as np
from scipy.ndimage import map_coordinates, gaussian_filter

HERE = Path(__file__).resolve().parent
PAPER = "B1 C1 C2 C3 C4 C5 C6 D1 D2 D3 E1 F1 F2 G1 G2".split()
WAIST = "B1 C1 C2 C3 C4 C5 C6".split()
SIZES = dict(B1=15, C1=15, C2=15, C3=11, C4=13, C5=11, C6=13, D1=9, D2=8,
             D3=8, E1=9, F1=10, F2=11, G1=11, G2=11)
CUT = dict(C1=1.035, C2=1.035, C3=1.065, C4=1.05, C5=1.043, C6=1.036,
           E1=1.095, F1=1.095, F2=1.06)
FIX = {"B1":"腰头抽省 / 两侧合缝", "D1":"内腰封", "D2":"反缠", "D3":"正缠",
       "E1":"左肩扣 / 右腋底 / 右腰", "F1":"左肩扣 / 右腰单边小袢",
       "F2":"两肩短搭", "G1":"左肩鞍 / 小臂中段", "G2":"右肩鞍 / 小臂中段"}

def control():
    root = HERE.parent / "form/nets"
    def read(label):
        result = {}
        for p in json.loads((root / (label + ".json")).read_text())["pieces"]:
            key = p["id"]
            result[key] = read(p["from"])[key] if "from" in p else p
        return result
    from functools import lru_cache
    read = lru_cache(None)(read)
    return read("L12")


from scipy.sparse import coo_matrix
from scipy.sparse.linalg import factorized,spsolve
def triangles(shape):
 n,m=shape
 r=np.arange(n*m).reshape(n,m)[:-1,:-1].ravel()
 return np.vstack([r[:,None]+[0,1,m],r[:,None]+[1,m+1,m]])
def unfolding(v,it=24):
 n,m=v.shape[:2];p=v.reshape(-1,3)
 ids=triangles((n,m))
 x,y,z=p[ids].transpose(1,0,2)
 ex=y-x;ey=z-x
 a=np.linalg.norm(ex,axis=1);b=np.sum(ex*ey,axis=1)/a
 c=np.linalg.norm(np.cross(ex,ey),axis=1)/a
 w=np.sqrt(a*c*.5)
 def op(q):
  return coo_matrix(((q*w[:,None]).ravel(),(np.arange(len(ids)).repeat(3),ids.flatten())),shape=(len(ids),len(p))).tocsr()
 X=op(np.c_[-1/a,1/a,0*a]);Y=op(np.c_[(b/a-1)/c,-b/(a*c),1/c])
 anchors=[m//2,(n-1)*m+m//2]
 free=np.setdiff1d(np.arange(len(p)),anchors)
 C=X+1j*Y
 A=(C.conj().T@C).tocsc()
 out=np.zeros(len(p),complex);out[anchors[-1]]=1j
 out[free]=spsolve(A[free][:,free],-A[free][:,anchors]@out[anchors])
 def stats(z):
  l,r=(X@z)/w,(Y@z)/w
  return np.imag(l.conj()*r),np.abs(l),np.abs(r)
 out*=np.sqrt(np.sum(w*w)/np.sum(w*w*stats(out)[0]))
 z0=out.copy()
 M=(X.T@X+Y.T@Y).tocsc()
 ff=factorized(M[1:,1:])
 for j in range(it):
  rot=C.conj()@out
  f=C.T@(w*rot/np.maximum(np.abs(rot),1e-10))
  out[0]=0;out[1:]=ff(f[1:].real)+1j*ff(f[1:].imag)
 out*=1j*np.exp(-1j*np.angle(out[anchors[1]]-out[anchors[0]]))
 out-=out[anchors[0]]
 return np.stack((out.real,out.imag),axis=1).reshape(n,m,2),stats(out),stats(z0)


def resample(a,n,m):
    s,t = np.meshgrid(np.linspace(0,len(a)-1,n),np.linspace(0,len(a[0])-1,m),indexing="ij")
    return np.stack([map_coordinates(v,[s,t],mode="nearest",order=1)
                     for v in a.transpose((2,0,1))],axis=-1)


def length(x):
    return np.linalg.norm(np.diff(x,axis=0),axis=1).sum()


def fluted(ctrl, waist, hem, depth):
    # Recut on the *mean* sections. The tucked valley does not become the
    # side seam. Distribute each half circumference by its folded arc length.
    s,t = np.meshgrid(np.linspace(0,1,141),np.linspace(0,1,143))
    fan = (hem-waist)/(2*depth)
    r = (hem*.5)/fan-t*depth
    xy = np.stack([np.sin(fan*(s-.5))*r,(hem*.5)/fan-np.cos(fan*(s-.5))*r],axis=2)
    base = gaussian_filter(ctrl,(0,2.25,0),mode="wrap")
    centre = base.mean(axis=1)
    parts = {}
    for label,origin in (("fore",-.25),("aft",.25)):
        points=[]
        u = np.linspace(0,1,481)
        az = (origin+u*.5)*np.pi*2
        rad = np.c_[np.sin(az),np.cos(az),0*az]
        for i,level in enumerate(t[:,0]):
            z=144+level*927
            section=np.interp(z,centre[:,2],np.arange(len(centre)))
            field=np.stack([map_coordinates(d,[np.full(len(u),section),np.mod(az/np.pi*.5,1)*len(d[0])],
                                           order=1,mode="grid-wrap") for d in base.transpose(2,0,1)],axis=1)
            field[:,2]=z+(field[:,2]-field[:,2].mean())*.6
            # Lay two broader valleys away from the hip and a group of three
            # at the rear quarter. Little bulk under her lowered left hand.
            turn=16*az+.58*np.sin(4*az+1.1)+.35*np.cos(7*az)-level*.6
            flutes=(np.cos(turn)-.10*np.cos(2*turn)+.125*np.cos(9*az-.5))
            flutes*=np.sin(np.pi*u)**.24
            flutes[[0,-1]]=0
            low=np.clip((810-z)/500,0,1)
            field-=rad*(np.sin(np.pi*u)**2*.6+.4)[:,None]*low*19
            extra=(hem*(1-level)+waist*level)*.5
            # Settle the waistband on a separate stay. No outward waist pleats.
            field+=rad*np.clip((1070-z)/140,0,1)*3
            flutes*=1-.82*np.maximum(0,np.sin(az))**14*np.exp(-((z-880)/177)**2)
            a,b=0,40
            for j in range(15):
                mid=(a+b)/2
                if length(field+rad*(flutes*mid)[:,None])<extra:a=mid
                else:b=mid
            amp=(a+b)*.5*np.clip((1071-z)/136,0,1)
            folded=field+rad*(flutes*amp)[:,None]
            dist=np.r_[0,np.linalg.norm(np.diff(folded,axis=0),axis=1).cumsum()]
            points.append(np.stack([np.interp(s[i],dist/dist[-1],q) for q in folded.T],axis=1))
        parts[label]=(xy,np.array(points))
    return parts


def skirt(ctrl, waist, hem, depth):
    # Opening at the left seam is a hook placket. Hooks closed in the 05 sample.
    # Keep the two straight seam edges exactly equal. Front, back share one cutter.
    centre = ctrl.mean(axis=1)
    s,t = np.meshgrid(np.linspace(0,1,97),np.linspace(0,1,145))
    angle = (hem-waist)/(2*depth)
    r = (hem*.5)/angle-t*depth
    xy = np.stack([np.sin(angle*(s-.5))*r,-np.cos(angle*(s-.5))*r],axis=2)
    xy[:,:,1] += (hem*.5)/angle
    row = np.interp(142+t*(1071-142),centre[:,2],np.arange(len(ctrl)))
    extra = np.clip((1071-(142+t*929))/860,0,1)
    src = np.concatenate([ctrl,ctrl[:,:1]],axis=1)
    parts = {}
    for label,offset in (("fore",-.25),("aft",.25)):
        u = np.mod(offset+s*.5,1.)
        place = np.stack([map_coordinates(d,[row,u*ctrl.shape[1]],order=1,mode="nearest")
                          for d in src.transpose((2,0,1))],axis=2)
        az = u*np.pi*2
        # Deeper return pleats behind, shallow over the thigh, none at the waist stay.
        f = (np.sin(18*az+.35*np.sin(5*az)+.6*t) + .27*np.sin(11*az-3*t))
        wave = (2.5+extra*19)*(.93-.15*np.cos(az))*f*(1-t**8)
        shift = wave+3.3*np.minimum(extra*5,1)
        place += np.stack([np.sin(az)*shift,np.cos(az)*shift,0*az],axis=2)
        parts[label]=(xy,place)
    return parts


def trace(q, step, straight=False):
    # Chords shorter than two cells are grouped in fairly straight cuts.
    cuts = []
    for i,arr in enumerate([q[0],q[:,-1],q[-1,::-1],q[::-1,0]]):
        l = np.r_[0, np.cumsum(np.linalg.norm(np.diff(arr,axis=0),axis=1))]
        n = max(1,round(l[-1]/(step*1.75)))
        if straight and i%2: n=1
        u = np.arange(n)*l[-1]/n
        xy = np.stack([np.interp(u,l,k) for k in arr.T],axis=1)
        cuts.append(xy)
    spans = np.cumsum([0]+list(map(len,cuts))).tolist()
    xy = np.vstack(cuts).round(5).tolist()
    return dict(vertices=xy,edges=[dict(endpoints=[i,(i+1)%len(xy)]) for i in range(len(xy))],
                rotation=[0,0,0],translation=[0,0,0]),spans


def pattern(label, pieces, rev, rgb, step):
    panels, sides, pins, joints, flip = {}, {}, [], [], []
    for name,(q,_) in pieces.items():
        panels[name], sides[name] = trace(q,step,label=="B1")
        if rev: flip.append(name)
        edge = 2 if label in WAIST else 0
        a,b = sides[name][edge:edge+2]
        # The small back return hangs from two ends, with the middle edge free.
        for i in range(a,b):
            if label == "F2" and min(i-a,b-1-i) >= 2:continue
            pins.append(dict(panel=name,edge=i))
    if label=="B1":
        for i,j in ((1,3),(3,1)):
            joints.append([dict(panel="fore",edge=sides["fore"][i]),
                           dict(panel="aft",edge=sides["aft"][j])])
    if label[0]=="D":
        # Sashes are tied flat behind the crossing and stay on the belt.
        for i in range(sides[label][2],sides[label][3]):
            pins.append(dict(panel=label,edge=i))
    spec = dict(properties=dict(curvature_coords="relative",units_in_meter=1000,
                                normalize_panel_translation=False, normalized_edge_loops=True),
                pattern=dict(panels=panels,stitches=joints),
                studio=dict(step_mm=step,pins=pins,binding={},tint=rgb,flip=flip))
    return spec,sides


def design(out, waist=802, hem=2350, depth=957, cap=1.135, fold=1.052, flutes=False, seam=None):
    net = control()
    if seam:
        from stay import register,stay_sections,sleeve
        sections=stay_sections(np.load(seam/"B1.npz"))
    out.mkdir(parents=True,exist_ok=False)
    unfolded, drawings, metrics = {}, {}, {}
    for k in [*PAPER[:-2],"G2","G1"]:
        g = np.array(net[k]["rows"],float)
        if k == "B1":
            drawings[k] = (fluted if flutes else skirt)(g,waist,hem,depth)
            continue
        if seam and k[0] in "CD":
            g=register(k,g,sections)
        if k.startswith("D"):
            # Open the casing and the two crossing sashes on the rear side.
            opening = dict(D1=45,D2=34,D3=55)[k]
            g = np.concatenate([g[:,opening:],g[:,:opening+1]],axis=1)
        q,(jac,s,t),_ = unfolding(g,36)
        metrics[k]=dict(inversions=int((jac<=0).sum()),strain=np.quantile(np.r_[s,t],[.02,.98]).tolist())
        unfolded[k] = q
        if k == "G2" and "G1" not in unfolded:
            unfolded["G1"] = unfolding(np.array(net["G1"]["rows"],float),36)[0]
        if k[0] == "G":
            # Same front notch, crown and elbow tail on right and left.
            a,b = resample(unfolded["G1"],75,91),resample(unfolded["G2"],75,91)
            q = .53*a+.47*b
            r = np.linspace(0,1,len(q))[:,None]
            # Suppress the sharp, pose-specific hook on the inside edge.
            q = gaussian_filter(q,[.75,1.55,0],mode="nearest")
            q[:,:,0] *= fold+(cap-fold)*np.exp(-((r-.12)/.295)**2)
            q[:,:,1] *= 1.014
            if seam: q=sleeve(q)
            g = resample(g,len(q),len(q[0]))
        elif k[0] != "D":
            q = q*np.array([({"E1":1.045,"F1":1.058,"C5":1.016}.get(k,CUT[k]) if seam else CUT[k]),1.0])
        drawings[k]={k:(q,g)}
    note=dict(source="L12",units="mm",skirt=[waist,hem,depth],sleeve=[cap,fold],
              development=metrics,pieces={})
    for k,(pairs) in drawings.items():
        spec, spans = pattern(k,pairs,net[k]["reverse"],net[k]["rgb"],12 if flutes and k=="B1" else SIZES[k])
        record = dict(fastening=FIX.get(k,"腰带下缘 / 敞开双侧"),
                      grain=[0,1],sides=spans,spec=spec)
        if seam: record["waist"]=seam.name
        data = {}
        for name,(q,g) in pairs.items():
            data[name+"_xy"] = q
            data[name+"_last"] = g
        np.savez_compressed(out/(k+".npz"),**data)
        (out/(k+".json")).write_text(json.dumps(record,ensure_ascii=False,indent=2)+"\n")
        note["pieces"][k]=dict(fastening=record["fastening"],lengths={
            name:dict(cut=[round(length(a),2) for a in (q[0],q[:,-1],q[-1],q[:,0])],
                      guide=[round(length(a),2) for a in (g[0],g[:,-1],g[-1],g[:,0])])
            for name,(q,g) in pairs.items()})
    (out/"index.json").write_text(json.dumps(note,ensure_ascii=False,indent=2)+"\n")


if __name__=="__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("out",type=Path)
    for arg, val in dict(waist=802,hem=2350,depth=957,cap=1.135,fold=1.052).items():
        parser.add_argument("--"+arg,type=float,default=val)
    parser.add_argument("--flutes",action="store_true")
    parser.add_argument("--seam",type=Path)
    design(**vars(parser.parse_args()))
