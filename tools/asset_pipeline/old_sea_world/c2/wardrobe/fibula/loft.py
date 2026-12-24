"""Local 05 sculpt layers. Input comes from take.py on the S3 workbench file."""
import argparse
from pathlib import Path
import numpy as np
from fibre import PANELS, refine, normals, body, archive
import tension, clasp, weft, selvage


def sculpt(source, target, k, level):
    a=dict(np.load(source/(k+'.npz')))
    x,t,flat,u=refine(a,a['t'],level)
    nx=normals(x,t)
    y=tension.gathers(k,a,x,flat,u,nx)
    z=weft.direction(k,a,y,t,flat,u)
    edge,paths=selvage.hemline(k,flat,u,z,t)
    lay=selvage.mounting(k,z+edge,u)
    data=body(z+edge+lay,t,base=x,flat=flat,grain=u,d01=y-x,d02=z-y,d03=edge,d04=lay,paths=paths)
    archive(target,"Hem_"+k,**selvage.turn(k,data["x"],t,flat))
    archive(target,k,**data)
    print('·',k,len(t),flush=True)


if __name__=="__main__":
    p=argparse.ArgumentParser()
    p.add_argument('source', type=Path)
    p.add_argument('target', type=Path)
    p.add_argument('--level',type=int,default=3)
    args=p.parse_args()
    for code in PANELS:sculpt(args.source,args.target,code,args.level)
    clasp.generate(args.target,True)

