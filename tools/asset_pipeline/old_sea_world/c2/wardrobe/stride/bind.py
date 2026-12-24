"""Make an independent 05 motion study on the unaltered Hair-M10 actions.

The garment follows the workbench panel skin contract. The existing head,
body, hand animation, corrective channels, locks and prop socket stay in the
source GLB. Additional nodes are cut pieces and their temporary supports.
"""
import argparse
import json
import sys
from pathlib import Path

import numpy as np
from scipy.spatial import cKDTree

HERE=Path(__file__).resolve().parent
sys.path[:0]=[str(HERE.parents[2]/"workbench/studio"),str(HERE.parent/"p08")]
from panel_skin import Bundle,DTYPES
from set_stones import fit_staff

ORDER="A1 A2 A3 B1 C1 C2 C3 C4 C5 C6 D1 D2 D3 E1 F2 F1 G1 G2 H1".split()
NAMES="贴袖底衫 右靴 左靴 内裙 左内襟 右反襟 左短披 右上襟 腰斜搭 背回片 腰封 反缠带 正缠带 前斜披 短肩披 背长披 空手袖 持杖袖 肩扣".split()
SEGMENTS=[
    [side+a,side+b,r,outer]
    for a,b,r,outer in [
        ("UpLeg","Leg",.089,False),("Leg","Foot",.067,False),
        ("Foot","ToeBase",.061,False),("Hand","HandMiddle1",.045,True),
        ("ForeArm","Hand",.046,True),("Arm","ForeArm",.055,True)]
    for side in ("Left","Right")
]
UNDER=dict(C1="B1",C2="B1",C3="C1",C4="C2",C5="C4",C6="C1",F1="C2")
OVERLAP=dict(C2="C1",C4="C1",C6="C2",F1="C1")


def smooth(x):
    x=np.clip(x,0,1)
    return x*x*(3-2*x)


def undo(x,n,xf):
    p=np.linalg.solve(xf[:,:3,:3],(x-xf[:,:3,3])[:,:,None])[:,:,0]
    v=np.einsum("nij,ni->nj",xf[:,:3,:3],n)
    return p,v/np.maximum(np.linalg.norm(v,axis=1)[:,None],1.e-9)


def morph(b,i):
    a=b.g["accessors"][i]
    if "sparse" not in a:return b.array(i)
    sparse=a["sparse"]
    res=b.array(i) if "bufferView" in a else np.zeros((a["count"],3),"<f4")
    def take(v,columns,dtype):
        block=b.g["bufferViews"][v["bufferView"]]
        return np.frombuffer(b.buf,dtype,count=columns*sparse["count"],
                    offset=block.get("byteOffset",0)+v.get("byteOffset",0)).reshape(-1,columns)
    ix=sparse["indices"]
    res[take(ix,1,DTYPES[ix["componentType"]]).ravel()]=take(sparse["values"],3,"<f4")
    return res


def lining(b,v,tri,frames):
    # Transfer the same volume corrections across the undershirt. Keep all
    # source skin primitives and the indexed mesh of the shirt intact.
    meta=b.parts["skin"]
    body=b.g["meshes"][meta["mesh"]]
    clip=b.g["animations"][0]
    sampler=next(c["sampler"] for c in clip["channels"] if
                 c["target"]==dict(node=meta["node"],path="weights"))
    weights=b.array(clip["samplers"][sampler]["output"]).ravel()[:len(body["weights"])]
    pos=[];wj=[];idx=[];shapes=[]
    for prim in body["primitives"]:
        attr=prim["attributes"]
        origin=b.array(attr["POSITION"])
        part=(origin[:,1]>.68)&(origin[:,1]<1.47)
        delta=np.stack([morph(b,d["POSITION"])[part] for d in prim["targets"]],axis=1)
        joints=np.hstack([b.array(attr["JOINTS_"+str(i)])[part] for i in range(2)])
        blend=np.hstack([b.array(attr["WEIGHTS_"+str(i)])[part] for i in range(2)])
        xf=np.einsum("nk,nkij->nij",blend,frames[joints])
        fit=origin[part]+np.einsum("nkd,k->nd",delta,weights)
        pos.append(np.einsum("nij,nj->ni",xf[:,:3,:3],fit)+xf[:,:3,3])
        wj.append(blend);idx.append(joints);shapes.append(delta)
    dist,ids=cKDTree(np.vstack(pos)).query(v,k=6)
    coefficients=1./(.000004+dist*dist)
    coefficients/=np.sum(coefficients,axis=1)[:,None]
    skin=np.zeros((len(v),len(frames)))
    np.add.at(skin,(np.arange(len(v))[:,None,None],np.vstack(idx)[ids]),
              coefficients[:,:,None]*np.vstack(wj)[ids])
    delta=np.einsum("nb,nbij->nij",coefficients,np.vstack(shapes)[ids])
    # Smooth just the transition from one arm to the next influence.
    a,c=tri.ravel(),np.roll(tri,1,axis=1).ravel()
    count=np.bincount(a)
    for _ in range(2):
        avg=np.zeros_like(skin)
        np.add.at(avg,a,skin[c])
        skin=.65*skin+.35*avg/np.maximum(1,count[:,None])
    return skin,delta,weights


def mesh_key(k):
    return ("attached." if k[0] in "AH" else "fabric.")+k


def put_piece(b,k,d,xf,frames):
    v,t,n=d["x"],d["t"],d["n"]
    skin=np.zeros((len(v),len(frames)))
    skin[:,b.joint("Hips")]=1.
    if k=="H1":
        skin[:]=0
        skin[:,b.joint("LeftShoulder")]=1.
    if k in ("A2","A3"):
        side="Left" if k=="A3" else "Right"
        skin[:]=0
        shin=smooth((v[:,1]-.082)/.058)
        toe=smooth((v[:,2]-(.077 if k=="A2" else -.010))/.075)*(1-shin)
        skin[:,b.joint(side+"Leg")]=shin
        skin[:,b.joint(side+"ToeBase")]=toe
        skin[:,b.joint(side+"Foot")]=1-shin-toe
    if k=="A1":skin,delta,w=lining(b,v,t,frames)
    j=np.argsort(-skin,axis=1,kind="stable")[:,:8]
    weights=np.take_along_axis(skin,j,axis=1)
    weights/=np.sum(weights,axis=1,keepdims=True)
    aff=np.einsum("nk,nkij->nij",weights,frames[j])
    x,norm=undo(v,n,aff)
    if k=="A1":x-=np.einsum("nkd,k->nd",delta,w)
    attr=dict(POSITION=b.put(x,bounds=True),NORMAL=b.put(norm))
    if k[0] in "ADH":
        for u in range(2):
            span=slice(4*u,4*u+4)
            attr["JOINTS_"+str(u)]=b.put(j[:,span],5123)
            attr["WEIGHTS_"+str(u)]=b.put(weights[:,span])
    color={"B":(.24,.32,.405),"D":(.18,.245,.316),"F":(.58,.51,.425),
           "G":(.57,.53,.5),"A":(.395,.382,.359),"H":(.5,.34,.19)}.get(k[0],(.63,.59,.53))
    mat=len(b.g["materials"])
    b.g["materials"].append(dict(name="Sample_"+k,doubleSided=True,pbrMetallicRoughness=dict(
                baseColorFactor=[*color,1.],roughnessFactor=.85,metallicFactor=0.)))
    surface=dict(attributes=attr,indices=b.put(t.reshape(-1,1),5125),material=mat)
    label="Fit_"+k
    mid=len(b.g["meshes"]);node=len(b.g["nodes"])
    mesh=dict(name=label,primitives=[surface])
    if k=="A1":
        src=b.parts["skin"]
        body=b.g["meshes"][src["mesh"]]
        mesh.update(weights=body["weights"][:],extras=body["extras"].copy())
        surface["targets"]=[dict(POSITION=b.put(d,bounds=True)) for d in delta.transpose(1,0,2)]
        for clip in b.g["animations"]:
            sampler=next(ch["sampler"] for ch in clip["channels"] if
                         ch["target"]==dict(node=src["node"],path="weights"))
            clip["channels"].append(dict(sampler=sampler,target=dict(node=node,path="weights")))
        b.m["extra"]["lining"]=dict(key=mesh_key(k),targets=body["extras"]["targetNames"])
    b.g["meshes"].append(mesh)
    b.g["nodes"].append(dict(mesh=mid,name=label,skin=0))
    b.g["nodes"][b.g["scenes"][0]["nodes"][0]]["children"].append(node)
    row=dict(key=mesh_key(k),vertices=len(x),node=node,mesh=mid,
             source=NAMES[ORDER.index(k)],preserve_volume=False,color=None)
    b.m["parts"][label]=row
    b.parts[row["key"]]=row


def slip_map(k,ctrl,lining):
    """Material travel over the unposed drape, not samples of an animation.

    Find the free lip in the 05 pattern. Chart the adjacent fitted pleats in
    both directions from that lip, using their measured eccentricity. The
    parameter is dimensionless slip. The player computes it from actual load.
    """
    sense=dict(C1=1.,C2=-1.,C3=1.,C4=-1.,C5=-1.,C6=1.).get(k,0.)
    if not sense:return {}
    x,y,z=ctrl.T
    axle=lining[:,1]
    def scan(y,dim):
        lo,hi=[],[]
        for a in y:
            span=lining[np.abs(axle-a)<.043,dim]
            lo.append(np.percentile(span,3));hi.append(np.percentile(span,97))
        mid=np.add(lo,hi)*.5
        radius=np.subtract(hi,lo)*.5
        return mid,radius
    levels=np.linspace(.147,1.046,51)
    cx,rx=scan(levels,0)
    cz,rz=scan(levels,2)
    from scipy.ndimage import gaussian_filter1d
    def gauge(values):return np.interp(y,levels,gaussian_filter1d(values,2.8))
    cx,cz=gauge(cx),gauge(cz)
    ratio=gauge(rz)/gauge(rx)
    a=np.arctan2((x-cx)*ratio,z-cz)
    span=smooth((.92-y)/.495)*smooth((np.cos(a)+.975)/1.77)
    sweep=span*sense*dict(C1=.653,C2=.691,C3=.72,C4=.757,C5=.684,C6=.44)[k]
    up=span*dict(C1=.041,C2=.043,C3=.046,C4=.051,C5=.035,C6=.015)[k]
    result=np.c_[cx,cz,ratio,sweep,up]
    tree=cKDTree(lining)
    # Pre-index the original grain traversed by a sliding edge. At run time
    # the edge samples the moving lower surface at the interpolated address.
    slices=7
    neighbours=[]
    for phase in np.linspace(0.,1.,slices):
        c=np.cos(sweep*phase);s=np.sin(sweep*phase)
        xy=np.c_[cx+(x-cx)*c+(z-cz)*s/ratio, y+up*phase,
                 cz+(z-cz)*c-(x-cx)*s*ratio]
        neighbours.append(tree.query(xy,k=3)[1])
    return dict(grain=result.round(6).tolist(),travel=np.stack(neighbours).tolist())


class Sample(Bundle):
    """Keep the F4 skin and joint layout, balance the controls across deep folds."""
    def panel(self,spec,order,supports,spacing):
        key=spec["key"]
        k=key.split(".")[-1]
        spacing*=dict(B1=.74,C1=.92,C2=.92,C3=.687,C4=.704,C5=.537,C6=.813,F1=.75,G1=.719,G2=.746,E1=.88).get(k,1.)
        super().panel(spec,order,supports,spacing)
        cfg=self.m["extra"]["wardrobe"]["surfaces"][-1]
        ctrl=supports[key]
        count=len(ctrl)
        start=len(self.skin["joints"])-count
        attrs=self.prim(key)["attributes"]
        fit=np.array(self.m["extra"]["fit_pose"])
        x=self.array(attrs["POSITION"])@fit[:,:3].T+fit[:3,3]
        # Reassign, average, project to the original face. Tie breaks keep
        # the prior anchor. No other piece supplies points for this step.
        tree=cKDTree(x)
        for _ in range(8):
            ids=cKDTree(ctrl).query(x)[1]
            n=np.bincount(ids,minlength=count)
            avg=ctrl.copy()
            np.add.at(avg,ids,x)
            avg/=n[:,None]+1
            new=tree.query(avg,k=4)[1]
            taken=set()
            for i,candidate in enumerate(new):
                j=next((j for j in candidate if j not in taken),None)
                if j is None:continue
                taken.add(j)
                ctrl[i]=x[j]
        if len(np.unique(ctrl,axis=0))!=count:raise ValueError("重复支点 "+k)
        forest=cKDTree(ctrl)
        d,j=forest.query(ctrl,k=7)
        links={tuple(sorted((a,int(b)))) for a in range(count)
               for b,h in zip(j[a,1:],d[a,1:]) if h<1.83*spacing}
        cfg.update(points=ctrl.round(6).tolist(),edges=sorted(links),
                   depth=np.clip((spec["top"]-ctrl[:,1])/(spec["top"]-spec["bottom"]),0,1).round(6).tolist())
        if "under" in spec:
            # The lining provides the local stride, a neighbouring overlap
            # transmits compression only. Don't integrate its velocity twice.
            cfg["bearings"]=cKDTree(supports["fabric.B1"]).query(ctrl,k=3)[1].tolist()
            cfg.update(slip_map(k,ctrl,supports["fabric.B1"]))
            cfg["links"]=cKDTree(supports[spec["under"]]).query(ctrl,k=3)[1].tolist()
        if "overlap" in spec:
            d,j=cKDTree(supports[spec["overlap"]]).query(ctrl,k=3)
            cfg["adjacent"]=np.where(d<1.60*spacing,j,-1).tolist()
        # A compact smooth kernel goes to zero at the first excluded
        # neighbour. Deep flutes then keep their slope as the support
        # set changes across a triangle.
        d,j=forest.query(x,k=9)
        w=np.square(np.maximum(0.,1.-np.square(d[:,:8]/np.maximum(d[:,8:9],1.e-6))))
        d=d[:,:8];j=j[:,:8]
        w/=w.sum(axis=1)[:,None]
        for i in range(2):
            for a,rows in [("JOINTS_",start+j),("WEIGHTS_",w)]:
                acc=self.g["accessors"][attrs[a+str(i)]]
                view=self.g["bufferViews"][acc["bufferView"]]
                data=rows[:,4*i:4*i+4].astype(DTYPES[acc["componentType"]]).tobytes()
                offset=view["byteOffset"]
                assert len(data)==view["byteLength"]
                self.buf[offset:offset+len(data)]=data
        cfg["reach_mm"]=round(d[:,0].max()*1000,2)


def seam_pressure(bundle,layer,pieces):
    """Read the actual fit at a short overlap in the sash.

    Each piece keeps its own skin. Carry the inner face's motion across
    that overlap only. Once contact is lost the free edge can keep going.
    """
    key=layer["sample"]
    points_by_layer={"C3":["C1"],"C4":["C3","C2"],"C5":["C4"]}
    if key not in points_by_layer:return
    points=np.asarray(layer["points"])
    # Centred on the fitted garment, independent of the global pose.
    home=np.array([.039,0.,-.026])
    layer["contact_stays"]=[]
    for k in points_by_layer[key]:
        under=pieces[k]
        attr=bundle.prim(mesh_key(k))["attributes"]
        j0=bundle.joint(next(s["prefix"]+"0" for s in
                     bundle.m["extra"]["wardrobe"]["surfaces"] if s["key"]==mesh_key(k)))
        j=np.hstack([bundle.array(attr["JOINTS_"+str(i)]) for i in range(2)]).astype(int)-j0
        w=np.hstack([bundle.array(attr["WEIGHTS_"+str(i)]) for i in range(2)])
        d,ids=cKDTree(under["x"]).query(points)
        rows=[]
        for i,p in enumerate(points):
            if p[1]<.77 or p[1]>1.023 or d[i]>.046:continue
            q=ids[i]
            gap=p-under["x"][q]
            n=p-home
            n[1]=0.
            n/=max(1e-7,np.linalg.norm(n))
            if gap@n<-.005:continue
            width=np.linalg.norm(gap-(gap@n)*n)
            f=smooth((.029-width)/.016)*smooth((.042-d[i])/.023)
            if f<=.01:continue
            rows.append([i,round(float(f),5),j[q].tolist(),w[q].round(7).tolist()])
        if rows:layer["contact_stays"].append([mesh_key(k),rows])


def fit(source,last,panels,out,through,spacing,locks):
    b=Sample(source)
    edition=json.loads((panels/"edition.json").read_text())
    bones=json.loads((last/"bones.json").read_text())
    delta={k:np.array(p)@np.linalg.inv(a) for k,(a,p) in bones.items()}
    transforms=np.stack([delta[b.g["nodes"][key]["name"]] for key in b.skin["joints"]])
    extra=b.m["extra"]
    if not locks:extra.pop("hair",None)
    extra["fit_pose"]=delta["Hips"][:3].tolist()
    extra["sample_05"]=dict(edition=edition["stage"],last=edition["checksum"],
          inverse={k:np.linalg.inv(v)[:3].round(8).tolist() for k,v in delta.items()})
    b.m["title"]="女法师 · "+edition["stage"]+" 运动白模"
    fit_staff(b,HERE.parent/"p08/master")
    spec=[]
    raw={}
    for k in ORDER[:ORDER.index(through)+1]:
        raw[k]=d=dict(np.load(panels/(k+".npz")))
        put_piece(b,k,d,delta["Hips"],transforms)
        if k[0] not in "BCEFG": continue
        top=1.046 if k[0] in "BC" else 1.35
        rec=dict(key=mesh_key(k),anchor="Hips",top=top,bottom=float(d["x"][:,1].min()),
                 response=dict(gain=108.,drag=11.,mass=1.,bend=.038))
        if k in UNDER:rec["under"]=mesh_key(UNDER[k])
        if k in OVERLAP:rec["overlap"]=mesh_key(OVERLAP[k])
        spec.append(rec)
    b.dress(dict(spacing=spacing,panels=spec,segments=SEGMENTS))
    for layer in extra["wardrobe"]["surfaces"]:
        k=layer["key"].split(".")[1]
        d=raw[k]
        points=np.asarray(layer["points"])
        dist=cKDTree(d["pins"]).query(points)[0]
        if "cut_points" in d:
            nearest,ix=cKDTree(d["cut_points"]).query(points,k=4)
            w=np.exp(-(nearest/.011)**2)
            w/=w.sum(axis=1)[:,None]
            layer["paper_uv"]=np.einsum("ij,ijk->ik",w,d["grain"][ix]).round(6).tolist()
            if k=="G1":
                # Follow each warp line through two sections of the flat
                # pattern. In flexion the material has to cross the elbow
                # over the arm, not continue through its middle.
                from scipy.interpolate import LinearNDInterpolator
                field=LinearNDInterpolator(d["grain"],d["cut_points"])
                u=np.asarray(layer["paper_uv"])[:,0].clip(.0004,.9996)
                strip=np.stack([field(u,np.full_like(u,v)) for v in (.195,.998)],axis=1)
                if not np.isfinite(strip).all():raise ValueError("衣袖布纹超出纸样")
                layer["cuff"]=strip.round(7).tolist()
        if k[0] in "EFG":
            dist2,q=cKDTree(d["x"]).query(points,k=13)
            axis=d["n"][q].mean(axis=1)
            axis/=np.maximum(np.linalg.norm(axis,axis=1)[:,None],.01)
            layer["cut_normal"]=axis.round(6).tolist()
        if k[0] in "BC":
            freedom=smooth((1.016-points[:,1])/.14)
        else:
            freedom=smooth((dist-.015)/(.145 if k[0]=="G" else .12))
        layer["pins"]=(1-freedom).round(6).tolist()
        layer["sample"]=k
        seam_pressure(b,layer,raw)
    b.save(out)


if __name__=="__main__":
    p=argparse.ArgumentParser()
    for name in ("source","last","panels","out"):
        p.add_argument(name,type=Path)
    p.add_argument("--through",choices=ORDER[3:],default="H1")
    p.add_argument("--spacing",type=float,default=.057)
    p.add_argument("--locks",action="store_true")
    fit(**vars(p.parse_args()))
