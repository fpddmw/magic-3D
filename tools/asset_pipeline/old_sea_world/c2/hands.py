"""Contact and release hands. Separate metacarpal, thenar and digit profiles
are blended before fitting the nail plates. All sections in millimetres."""
from math import sin, cos, pi, radians
import bpy
from atelier import (GRIP, WRIST, V, X, Y, Z, MM, Cage, path, mix, ring,
                     bell, satin, line, close, finish, orb, sweep)

def digit(c, nails, guide, outer, r, broad=1., thumb=False):
    pts=[V(p) for p in guide]
    rings=[]
    def station(t):
        p=path(pts,t)
        d=(path(pts,t+.005)-path(pts,t-.005)).normalized()
        n=outer(t,p)
        pad=(n-d*n.dot(d)).normalized()
        w=d.cross(pad)
        return p,w,pad
    widths=[(0,1.24),(.14,1.07),(.22,.965),(.31,.976),(.365,1.061),(.43,1.053),
            (.496,.934),(.56,.893),(.616,.933),(.671,.938),(.72,.846),(.83,.85),(.89,.835),(.94,.761),(.985,.466),(1,.06)]
    sections=[]
    for t,radius in widths:
        p,w,pad=station(t)
        size=radius*r
        sections.append([p+w*(size*sin(a)*broad)+pad*(size*cos(a)*
                         (1-.16*max(cos(a),0)**3*satin((t-.6)*3))) for a in ring(12)])
    close(c,sections)
    plate=[]
    for t,scale in [(.759,.21),(.78,.92),(.83,1),(.93,.94),(.961,.67),(.966,.3)]:
        p,w,pad=station(t)
        half=r*(.637 if thumb else .567)*scale
        plate.append([p+half*cos(a)*w+pad*(r*(.71-.137*cos(a)**2-.22*satin((t-.89)/.1))
                                           +.66*sin(a)) for a in ring(12)])
    close(nails,plate)

def grip(c,nails):
    # The grip is a real 22 mm cylinder, the bases sit to its outside and
    # the distal joints curl back to meet the inside face of the wood.
    rows=[]
    for y,x,z,r,h,lean in [(-105,18,-32,14,19,4),(-85,15,-28,17,23,2),
              (-71,10,-23,18.4,24,0),(-57,3,-16,18.2,28,1),
              (-42,-7,-9,18.9,33,1),(-28,-15,-4,18.7,37,0),
              (-19,-21,-2,16.2,38,1),(-7,-24,0,13.1,37.2,2),
              (3,-24,1,12.8,35.9,2.4),(10,-23.6,2,10.9,33.7,1.9),
              (14,-22,3,7.5,30,1.3),(16,-20,4,2,13,0)]:
        def edge(a):
            k=sin(a)
            flare=bell(y,16)
            return GRIP+V((x+r*cos(a)+lean*k+flare*cos(a)*1.3*cos(k*11),
                           y+flare*(3*k-3*k*k),z+h*k))
        rows.append([edge(a) for a in ring(28)])
    close(c,rows)
    def normal(t,p):
        return V((p.x-GRIP.x,p.y-GRIP.y,0)).normalized()
    for j,(z,rad,over,end) in enumerate([(27.4,9.22,1.3,-6.4),(9,9.5,0,-9.4),
                                         (-9.36,9.,-1,-5.5),(-26.2,7.85,-.7,1.4)]):
        offset=j*1.32
        guide=[(-24,-10-offset,z),(-22.6,5-offset,z+over),(-17.5,18.4-offset,z+2.4+over),
               (-8,21.95-j*.55,z+1.5+over),(6,20.25-j*.41,z-.36),(16.5,12.7-j*.34,z-2.4),
               (19.35-j*.39,4.2,z-3),(17.6-j*.32,end,z-3.9)]
        digit(c,nails,[GRIP+V(p) for p in guide],normal,rad)
    # Flexor pad and the opposing thumb angle across the index, not through it.
    orb(c,GRIP+V((6,-43,3)),(14.5,25,20))
    digit(c,nails,[GRIP+V(p) for p in [(5,-48,3),(13,-36,14),(19.9,-24,26),
        (21,-12,34),(18,-1,40),(11,10,41),(3,17,39)]],
        lambda t,p: V((1,.35,.8)).normalized(),11.4,1.01,True)

def relaxed(c,nails):
    def at(dx,dy,dz):
        return WRIST[1]+V((dx,dy,dz))
    rows=[]
    for z,x,y,r,h,slope in [(33,-3,-10,18.7,23.9,0),(9,-1,-3,17.6,24.3,0),
                            (-9,0,1,16.5,24.6,-.5),(-26,2,6,15.4,30.9,-1),
                            (-47,4.8,11,15.9,36,-1.6),(-63,6.7,14,14.6,37.3,-1.6),
                            (-79,7,15,13,37.4,-1.4),(-86,7,15,12.3,36,-1),
                            (-92,6,15,8,32,-.7),(-96,6,15,3,20,0)]:
        def vertex(a):
            k=sin(a)
            arch=satin((-z-52)/29)
            return at(x+r*cos(a)+slope*k-arch*(5*k*k-1.17*cos(k*12)*cos(a)),
                      y+h*k,z+arch*(7*k*k-3*k))
        rows.append([vertex(a) for a in ring(32)])
    close(c,rows)
    # Metacarpals fan out. With a relaxed wrist each fingertip flexes a
    # different amount, starting with the little finger.
    for j,(dy,start,length,r,fall) in enumerate([(41,-79,78,8.8,17),(23,-83,84,9.1,21),
                                                (5,-81,79,8.63,24),(-12,-72,68,7.6,28)]):
        def from_hand(t):
            f=satin(t)
            return at(7-1.1*(j-1)**2+8.1*min(t,.43)-fall*max(0,t-.41)*1.22-fall*max(0,t-.73)*.92,
                      dy+6*t+(1.5-j)*f*2.73,start-length*t+(j+1)*6*t**3*.25)
        digit(c,nails,[from_hand(t) for t in line(6)],
              lambda t,p: V((1,.05*(1-j),0)),r)
    orb(c,at(-5,27,-43),(14,15,26))
    digit(c,nails,[at(*q) for q in [(-4,22,-25),(-9,35,-41),(-12,45,-55),
              (-14,51,-68),(-16,55,-83),(-17,55,-93),(-18,52,-102)]],
          lambda t,p:V((-.4,1,.15)),10.75,1.03,True)

def make(group):
    for name,fn,suffix in [('Grasp',grip,'.R'),('Rest',relaxed,'.L')]:
        c,nails=Cage(),Cage()
        fn(c,nails)
        obj=finish(c,'Hand.'+name,'Skin',group,'Hand'+suffix,1)
        # Join the organic volumes within each hand. Keep adjacent phalanges
        # separate wherever there is an air gap.
        m=obj.modifiers.new('Join palm','REMESH')
        m.mode='VOXEL'
        m.voxel_size=1.05*MM
        m.use_smooth_shade=True
        m=obj.modifiers.new('Webbing','SMOOTH')
        m.factor=.68
        m.iterations=4
        m=obj.modifiers.new('Retain silhouette','DECIMATE')
        m.ratio=.195
        finish(nails,'Nails'+suffix,'Nail',group,'Hand'+suffix,1)

