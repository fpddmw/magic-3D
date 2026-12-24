"""05 full size sample, shape work on the sewn mesh at frame 781.

S1 is never replaced. Coordinates in this room are mm, X towards the empty
hand, Y forward and Z up. Sketch points for S3 refer to this piece's actual
paper. Folds stay independent of the action and the viewpoint.
"""
import argparse
import json
import sys
from pathlib import Path

import numpy as np
from mathutils.bvhtree import BVHTree

HERE=Path(__file__).resolve().parent
sys.path.insert(0,str(HERE))
from fall import ORDER,LAYERS,last_surfaces
import balance
from studio import drape, fitting, tailoring, wardrobe
from scipy.sparse import coo_matrix
from scipy.spatial import cKDTree

SIGN=np.array([1.,-1.,1.])


def fade(x,a,b):
    t=np.clip((x-a)/(b-a),0.,1.)
    return t*t*(3.-2.*t)


def bell(x,c,w):
    return np.exp(-((x-c)/w)**2)


def fair_direction(d,delta,repeat,weight=None):
    amount=np.full(len(delta),.43) if weight is None else weight
    return drape.fair(delta,d["tri"],amount,repeat)


def trace(d):
    return fitting.average(d["uv"],d["mapping"]).T


def ease(k,d):
    """Balance the free perimeter separately from the interior."""
    raw=d["xyz"]
    u,v=trace(d)
    free=1.-d["pins"]
    if k[0] in "EFG":
        dist=cKDTree(d["flat"][d["pin"]>.9]).query(d["flat"])[0]
        # The tack is a short run of stitches. Its neighbours on both
        # sides enter the loose edge gradually as one moves down the cut.
        free*=fade(dist,2.,72. if k[0]=="G" else 44.)
    hard=k[0]=="D"
    if hard:return raw.copy()
    # Softening a contact dent must not cut the edge across its neighbour.
    passes=dict(B=4,C=12,G=15,F=16,E=12)[k[0]]
    q=drape.fair(raw,d["tri"],free*.41,passes)
    short=raw+.64*(q-raw)
    if k=="B1":short=raw+.33*(q-raw)
    x,y,z=raw.T
    broad=drape.fair(q,d["tri"],free*.47,34)
    dent={
        "E1":.40*bell(z,1140,92),
        "F1":.85*bell(z,752,138)+.58*bell(z,1076,77),
        "C1":.61*bell(z,622,252)*fade(x,74,176),
        "C2":.51*bell(z,825,182),
        "C3":.77*bell(z,681,132),
        "C4":.59*bell(z,752,217),
        "C5":.88*bell(z,896,104),
        "C6":.67*bell(z,550,237),
        "G1":.44*bell(z,1109,143),
        "G2":.78*bell(z,1165,115)
    }.get(k,np.zeros(len(u)))
    p=short+(broad-short)*dent[:,None]
    # Keep the grain on the two sides of a diagonal corner. A raw edge can
    # carry small construction creases even after the sewing springs let go.
    if k[0] in "CF":
        blend=fade(z,1020,675)
        p+=(q-p)*(.37*blend)[:,None]
    h=np.zeros_like(raw)
    left,forward,high=h.T
    if k=="B1":
        # Let the centre pleats and two side seams finish at different levels.
        rim=fade(z,492,143)
        left-=rim*x*.037
        forward-=rim*(y+41)*.022
        high+=rim*(4.*bell(x,96,56)-3.8*bell(x,-59,88)+.14*(q[:,1]-y))
    if k[0]=="C":
        edge=fade(z,825,259)
        left-=edge*x*.019
        forward-=edge*(y+40)*.014
        if k=="C1":
            high-=edge*bell(u,.29,.156)*13.
            left+=fade(z,810,430)*bell(u,.0,.084)*8.
        if k=="C2":
            # Recover the unweighted front point, just right of the opening.
            left-=fade(z,783,428)*bell(u,1.,.167)*13.
            high-=fade(z,787,420)*bell(u,.96,.202)*20.
            forward+=fade(z,613,229)*bell(u,.54,.109)*4.
        if k=="C3":
            high-=fade(z,818,499)*(6.+18.*bell(u,.165,.241))
            forward+=fade(z,793,534)*bell(u,.82,.183)*7.
        if k=="C4":
            high-=fade(z,944,558)*(9.+13.*bell(u,.514,.294))
            left-=fade(z,854,536)*bell(u,.49,.156)*4.
        if k=="C5":
            forward-=bell(x,48,132)*bell(z,895,80)*10.
            high-=bell(u,.25,.17)*fade(z,942,780)*14.
        if k=="C6":
            # Drop the back corner towards the left shoe. Keep the return
            # over the long underpanel, outside the strapped waist.
            high-=fade(z,828,412)*bell(u,.79,.205)*18.
            left+=fade(z,821,437)*bell(u,1.,.15)*7.
            forward+=fade(z,799,506)*bell(u,.68,.23)*5.
    if k=="E1":
        forward+=bell(z,1166,61)*fade(x,110,167)*(-6.5)
        left-=bell(z,1160,50)*fade(x,107,162)*3.
        forward+=fade(y,36,99)*bell(z,1227,78)*6.4
        left-=bell(z,1137,44)*fade(x,94,148)*5.
        high-=fade(v,.45,.992)*fade(u,.45,.95)*5.
        high+=fade(v,.57,.19)*bell(u,.0,.11)*5.
    if k=="F2":
        high-=fade(v,.08,.88)*bell(u,.55,.33)*14.
        forward-=bell(z,1266,76)*5.
    if k=="F1":
        # The long edge is carried by the shoulder then tacked at the
        # right waist. The opposite edge remains free to descend.
        fall=fade(z,1105,661)
        left-=fall*(11.*bell(u,.21,.30)-7.*bell(u,.95,.245))
        forward-=bell(z,1186,147)*fade(y,-25,-110)*5.5
        forward+=bell(z,732,85)*bell(x,-67,115)*7.
        high-=fall*(13.+23.*bell(u,.77,.23))
        high+=bell(z,1356,48)*2.
    if k[0]=="G":
        side=1 if k=="G1" else -1
        # Keep the arm loop on the forward edge. The lower edge opens
        # outwards and behind the elbow, never ahead of the fingers.
        root=fade(v,.025,.425)
        point=fade(v,.53,.99)*fade(u,.24,.60)
        rim=fade(v,.61,.99)
        left+=side*(root*bell(u,.56,.32)*bell(v,.45,.32)*8.+point*12.)
        forward-=point*(22. if side>0 else 31.)
        high-=point*(15. if side>0 else 18.)
        high+=rim*bell(u,.16,.17)*(19. if side>0 else 13.)
        forward+=rim*bell(u,.18,.185)*(4. if side>0 else 10.)
        if side<0:
            left+=bell(u,.355,.137)*bell(z,1157,54)*8.
            high-=bell(u,.42,.12)*bell(z,1143,67)*14.
        else:
            high+=bell(z,986,86)*bell(u,.26,.19)*9.
    q=p+fair_direction(d,h,3)*free[:,None]
    if k[0]=="G":
        q=drape.fair(q,d["tri"],(1.-d["pins"])*.28,4)
    if k in ("B1","C1","C3","C6"):
        hand=fade(x,150,207)*fade(y,-100,-38)*fade(y,107,56)*bell(z,896,148)
        q+=(raw-q)*hand[:,None]
    return q


def bvh(p,t):
    return BVHTree.FromPolygons(p*SIGN,t,all_triangles=t.shape[1]==3)


def lifted_edges(k,p,d,trees):
    # An open edge can cross the other piece between samples. Find the two
    # faces and extend their own normal displacement into the surrounding
    # patch. Keep the neighbouring plug under the thumb in the sewn order.
    if k[0] not in "CFG":return p
    loose=1.-d["pins"]
    a=d["tri"]
    for step in range(4):
        top=bvh(p,a)
        correction=np.zeros_like(p)
        for label,below in trees.items():
            if label not in LAYERS[k].split():continue
            crosses=top.overlap(below)
            if not crosses:continue
            ii=np.unique(a[np.asarray(crosses)[:,0]])
            for i in ii:
                if not loose[i]:continue
                if k=="C1" and p[i,0]>157 and p[i,2]>740 and p[i,1]>-58: continue
                if k=="G1" and p[i,2]>1314:continue
                nearest,n,_,distance=below.find_nearest(p[i]*SIGN)
                n=np.array(n)*SIGN
                if abs(n[2])>.79:continue
                d0=(p[i]-np.array(nearest)*SIGN)@n
                push=np.clip(1.9-d0,0.,7.)
                # The apex of a pleat on the lower layer can cut across
                # the centre of a triangle even with its corners outside.
                if k in ("C2","C4","C6","F1") and p[i,2]<962:
                    push=max(push,1.65)
                if push>np.linalg.norm(correction[i]):correction[i]=n*push
        if not np.any(correction):break
        # Continue each offset smoothly beyond the immediate lips.
        blur=fair_direction(d,correction,5)
        p=p+loose[:,None]*(.77*correction+.87*blur)
    return p


def pressures(k,p,d,trees,hand):
    """Resolve the artist's displacement with the same boundaries as F2.

    A nearest point beyond an open edge is not a contact plane. Pressure
    goes to the next layer only where two facing patches actually overlap.
    """
    if k[0]=="D":return p
    q=p*SIGN
    softness=np.clip(1.-d["pins"],0.,1.)[:,None]
    gap={"B":1.95,"C":1.8,"E":3.35,"F":2.1,"G":2.45}[k[0]]
    for repeat in range(4):
        ids,n,limit=balance.planes(q,trees,k,gap,True)
        if k in ("C1","C3","C6"):
            ii,nn,wall=balance.slip(hand,q)
            wall-=3.1*fade(q[ii,2],815,904)
            ids,n,limit=np.r_[ids,ii],np.vstack([n,nn]),np.r_[limit,wall]
        violation=limit-np.sum(q[ids]*n,axis=1)
        correction=np.zeros_like(q)
        for idx in np.argsort(violation):
            if violation[idx]<=.01:continue
            i=ids[idx]
            m=n[idx]
            correction[i]+=m*max(0.,violation[idx]-correction[i]@m)
        # Keep the centre of a contact exact. Share only its continuation.
        smoothed=fair_direction(d,correction,(9,6,3,2)[repeat])
        length=np.linalg.norm(correction,axis=1)
        correction+=smoothed*(1.-fade(length,.0,2.))[:,None]
        q+=correction*softness
    result=lifted_edges(k,q*SIGN,d,trees)
    return result


def style(last,bases,out,stage):
    out.mkdir(parents=True,exist_ok=False)
    last_geo,hand=last_surfaces(last)
    previous={k:bvh(*q) for k,q in last_geo.items()}
    for k in ORDER:
        origin=next(folder for folder in reversed(bases) if (folder/(k+".npz")).is_file())
        rec=json.loads((origin/("fit-"+k+".json")).read_text())
        d=dict(np.load(origin/(k+".npz")))
        if stage=="S2":
            if rec.get("shape_layers"): raise ValueError("S2 从 S1 开始")
            d["S1"]=d["xyz"].copy()
            q=ease(k,d)
            name="轮廓与压点"
            ops=[]
        else:
            if "S2" not in d: raise ValueError("S3 从 S2 开始")
            from pleat_lines import major
            q,ops=major(k,d,rec)
            name="主褶与自由角"
        lower=list(last_geo)+LAYERS[k].split()
        q=pressures(k,q,d,{key:previous[key] for key in lower},hand)
        previous[k]=bvh(q,d["tri"])
        amount=np.linalg.norm(q-d["xyz"],axis=1)
        print(stage,k,len(q),np.round(np.quantile(amount,[.50,.95,1.]),2),flush=True)
        d[stage]=d["xyz"]=q
        rec.setdefault("shape_layers",[]).append(dict(mesh=stage,operation=dict(
            tool="tailor",name=stage+" · "+name,strokes=ops,from_version=origin.name)))
        rec["stage"]=stage
        np.savez_compressed(out/(k+".npz"),**d)
        (out/("fit-"+k+".json")).write_text(json.dumps(rec,ensure_ascii=False,indent=2)+"\n")


if __name__=="__main__":
    p=argparse.ArgumentParser()
    p.add_argument("stage",choices=["S2","S3"])
    p.add_argument("last",type=Path)
    p.add_argument("out",type=Path)
    p.add_argument("bases",nargs="+",type=Path)
    style(**vars(p.parse_args(sys.argv[sys.argv.index("--")+1:])))

