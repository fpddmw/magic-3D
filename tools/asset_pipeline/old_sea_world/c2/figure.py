"""Understructure, hose and soft travelling boots. The upper-body fitting
forms remain in the editable file. Clothing replaces covered volume in glTF."""
from math import cos, sin, pi
from atelier import (SIDES, SHOULDER, ELBOW, WRIST, ANKLE, KNEE, PELVIS, TAU,
                     V, X, Y, Z, Cage, mix, ring, line, satin, bell, shape, grad,
                     close, cord, finish, banded, path, orb, sweep)

# Chest, waist and hip sections from the same fit used by the over-garment.
BODY=[(763,138,87,92),(813,156,94,113),(892,172,91,139),(963,162,91,123),
      (1015,145,88,102),(1068,123,80,87),(1119,112,77,82),
      (1161,118,86,87),(1223,135,103,97),(1267,143,122,101),
      (1309,147,107,104),(1363,149,78,99),(1408,165,58,89),
      (1425,153,44,72),(1439,109,27,60),(1451,57,19,46)]

def fit(a,z):
    w,f,b=shape(z,BODY)
    s,c=sin(a),cos(a)
    x=w*s
    y=(f if c>0 else b)*c
    if c>0:
        y+=bell(z-1278,58)*(14*bell(abs(x)-68,34)-7*bell(x,28))
    return V((x,y,z))

def base(group):
    banded('Fit.Torso',group,'Trunk',[[fit(a,z) for a in ring(48)]
        for z in range(764,1452,11)],'Flax')
    for sign,suf in SIDES:
        s,e,w=SHOULDER[sign],ELBOW[sign],WRIST[sign]
        # The acromion sits under the upper fold. Radius and ulna gradually
        # turn towards the lateral plane of the wrist.
        for bone,p,q,widths in [('UpperArm',s,e,[
                (-.13,6,6),(-.09,36,37),(.02,51,56),(.16,56,59),
                (.33,48,52),(.5,44,51),(.69,40,46),(.82,35,39),
                (.96,31,36),(1.056,28,29),(1.099,6,7)]),
               ('Forearm',e,w,[(-.121,6,6),(-.084,27,28),(.015,33,33),
               (.18,34,38),(.28,33,37),(.45,29,34),(.72,21,28),
               (.85,18,25),(.96,17,24),(1.052,16,22),(1.09,8,14)])]:
            c=Cage()
            ctr=[mix(p,q,t)+V((sign*4,3,0))*sin(pi*t) for t,_,_ in widths]
            sweep(c,ctr,[X]*len(widths),[(r,h) for t,r,h in widths],24)
            finish(c,'Fit.'+bone+suf,'Flax',group,'Arm'+suf,1)

def hose(group):
    sections=[(100,27,32,-2),(146,33,36,0),(206,36,41,-6),(251,45,49,-11),
              (312,54,57,-10),(352,57,62,-9),(386,53,58,-7),(455,44,49,1),
              (490,47,55,3),(522,49,57,2),(565,57,62,1),(627,64,74,3),
              (713,74,83,5),(793,78,92,-3),(863,81,99,-7),
              (916,78,96,-7),(944,65,87,-3),(973,39,50,0)]
    for sign,suf in SIDES:
        rings=[]
        for z,r,h,offset in sections:
            p=mix(ANKLE[sign],KNEE[sign],satin((z-83)/414))
            p=mix(p,PELVIS[sign],satin((z-497)/438))
            rings.append([V((p.x+r*sin(a),p.y+offset+h*cos(a),z)) for a in ring(32)])
        banded('Hose'+suf,group,'Leg'+suf,rings,'Sash')

def boot(group,sign,suf):
    toe=V((sign*.085,.99638,0))
    lateral=V((sign*.99638,-.085,0))
    origin=V((ANKLE[sign].x,0,0))
    foot='Foot'+suf
    def last(a,z,w=1,scale=1):
        s,c=sin(a),cos(a)
        k=(1+c)*.5
        y=-66+252*k
        width=34*(1-k)+41*k+9*bell(k-.79,.225)-7*bell(k-.35,.16)
        width+=15*bell(k-.06,.106)+24*bell(k-.953,.12)
        x=(s*width-8*k**3)*w
        z+=7*satin((y-121)/62)+13*satin((74-y)/57)+8*bell(y-39,33)-6*satin((y-108)/76)*satin(z/40)
        return origin+toe*y*scale+lateral*x+Z*z
    def sole(label,levels,mat):
        banded(label+suf,group,foot,
               [[last(a,z,w,t) for a in ring(40)] for z,w,t in levels],mat)
    sole('Sole',[(0,.95,.974),(0,1,1),(2,1.04,1.02),(8,1.05,1.02),
                 (12,1.05,1.016),(15,.999,1.01),(16,.97,1)],'Welt')
    sole('Welt',[(12,.982,1),(14,1.05,1.021),(17,1.05,1.025),
                 (20,1.015,1.013),(21,.967,1)],'Saddle')
    c=Cage()
    close(c,[[origin+toe*(d+h*cos(a))+lateral*(w*sin(a))+Z*z for a in ring(24)]
          for z,d,h,w in [(0,-26,32,28),(0,-26,34,32),(3,-26,36,34),
                           (18,-24,38,35),(24,-24,36,31)]])
    finish(c,'Heel'+suf,'Welt',group,foot,1)
    # The vamp rolls over the toe and rises up the instep. The ankle folds
    # cut across the shaft at different heights on the inner and outer seam.
    def ankle(a,z,d,r,h):
        wrinkle=satin((z-60)/77)*satin((290-z)/65)
        x=r*sin(a)
        y=d+h*cos(a)
        return origin+lateral*(x-2)+toe*y+Z*(z+wrinkle*(6*sin(2*a+z/32)+7*sin(a+.4)))
    rows=[[last(a,z,w,t) for a in ring(40)]
          for z,w,t in [(14,.96,.96),(20,1,1),(28,.992,.996),(39,.948,.959)]]
    for z,d,r,h in [(56,48,41,102),(62,35,39,86),(77,12,38,69),(92,6,37,54),
                    (106,5,37,50),(110,5,40,54),(119,4,40,51),(126,2,35,42),
                    (133,1,34,42),(141,0,39,47),(149,1,40,49),(159,0,38,44),
                    (176,-1,35,40),(191,-2,38,44),(203,-2,39,43),(217,-6,42,48),
                    (240,-7,45,52),(274,-9,52,56),(280,-9,52,56),(285,-9,49,54)]:
        rows.append([ankle(a,z,d,r,h) for a in ring(40)])
    banded('Boot'+suf,group,'Boot'+suf,rows,'Hide')
    # Quarter, overlapping strap and narrow bound edges.
    for k,(startr,starth,z) in enumerate([(39,49,125),(51,57,259)]):
        def edge(a,v):
            p=ankle(a,z+v,0 if k==0 else -8,startr+2,starth+2)
            return p+Z*((sign*4+16)*sin(a+.08)+8*cos(a))*(1-k*.58)
        loops=[[edge(a,v) for a in ring(32)] for v in (-10,-9,-7,6,9,10)]
        c=Cage()
        c.strip(loops,True)
        from atelier import shell
        shell(finish(c,'Spiral'+str(k)+suf,'Saddle',group,'Boot'+suf,1),2)
        c=Cage()
        for v in (-7,7):
            cord(c,[edge(t*TAU,v) for t in line(44)],.89,6)
        finish(c,'Winding'+str(k)+suf,'Stitch',group,'Boot'+suf)
    c=Cage()
    def seam(t):
        a=(t-.5)*2.81
        return last(a,31+1.6*sin(2*a),.966,.966)
    cord(c,[seam(t) for t in line(35)],1.27,8,taper=True)
    for d in [-1,1]:
        track=[origin+lateral*d*x+toe*y+Z*z for x,y,z in [(31,119,50),(36,92,55),
                     (33,62,71),(26,46,90),(24,42,108),(28,37,127)]]
        cord(c,[path(track,t) for t in line(16)],1.65,7,X,taper=True)
    finish(c,'Vamp'+suf,'Saddle',group,foot)
    c=Cage()
    pos=origin+toe*21+lateral*36+Z*144
    orb(c,pos,(6,6,6))
    finish(c,'Stud'+suf,'Bronze',group,'Boot'+suf)

def make(forms,group):
    base(forms)
    hose(group)
    for s,suf in SIDES:
        boot(group,s,suf)

