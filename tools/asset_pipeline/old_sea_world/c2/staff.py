"""One staff for both characters. Model space starts on the ferrule."""
from math import cos, sin, pi
from atelier import (V, X, Y, Z, Cage, cord, close, finish, ring, line,
                     TAU, path, satin, mix, shape, orb, dye, shell, SIDES)

HEIGHT = 1545

def turned(group,name,profile,mat):
    cage=Cage()
    loops=[[V((r*cos(a),r*sin(a),z)) for a in ring(32)] for z,r in profile]
    close(cage,loops)
    return finish(cage,name,mat,group,sub=1)

def make(group):
    turned(group,'Ash',[(8,9),(24,9),(36,9.08),(254,9.2),(640,10.05),
            (950,10.91),(1100,11),(1260,11),(1351,11),(1364,11)],'Wood')
    c=Cage()
    for i,a in enumerate(ring(9)):
        def vein(t):
            th = a + .17*sin(6*t+i*2.1)+.14*t+.05*sin(14*t+i)
            z=36+t*1310
            r=9.08+1.93*satin(t*1.3)
            return V((r*cos(th),r*sin(th),z))
        cord(c,[vein(t) for t in line(45)],.11+(i%4)*.061,6,X,taper=True)
    finish(c,'Ash.Grain','Grain',group)
    turned(group,'Ferrule',[(0,12),(0,13.1),(.9,14.6),(2.3,15),(5,15),(6.6,14.2),
           (7,12.8),(9,12.4),(24,11.4),(36,12.7),(37,13.3),(38,13.7),(40,13.7),
           (41,13),(42,11.4),(43,11.3),(44,12),(45,12),(46,11),(46,8)],'Gilt')
    turned(group,'Ferrule.Incise',[(7.1,12.8),(7.8,13),(8.7,13),(9.7,12.4)],'Bronze')
    turned(group,'Collar',[(1352,10),(1352,12),(1353,12.4),(1356,12.5),(1357,11.8),
            (1358,11.7),(1359,13.6),(1360,13.82),(1362,13.62),(1363,12),
            (1365,11.96),(1372,12.5),(1374,14.1),(1375,14.95),(1378,14.88),
            (1379,14.2),(1380,12.8),(1381,12.55),(1383,13.45),(1384,13.5),
            (1385,12.6),(1386,11.9),(1399,12.2),(1414,15.1),(1420,10)],'Gilt')
    turned(group,'Collar.Incise',[(1363,11.9),(1364,12.5),(1365,12.6),(1366,12)],'Bronze')
    gem(group)
    leaves(group)

def gem(group):
    # Diamond facets meet staggered half rings. The stone is lenticular in
    # section, not a flat insert. Shade the main cuts separately from the tips.
    c=Cage()
    profiles=[(1406,1,1),(1422,12,8.3),(1443,23,13.8),(1467,28,16),
              (1490,27,15.8),(1512,20,12.4),(1529,9.5,6.7),(1541,.95,.9)]
    rows=[]
    n=16
    for i,(z,w,h) in enumerate(profiles):
        rows.append([V((w*sin(t), h*cos(t),z)) for t in ring(n)])
    cuts=[]
    def face(points,tag):
        cuts.append(tag)
        c.face(points)
    # The longer diagonal of each lozenge runs along the crystal.
    for i in range(len(rows)):
        b=rows[i]
        for j in range(n):
            if (i+j)%2:
                continue
            a=rows[max(i-1,0)]
            d=rows[min(i+1,len(rows)-1)]
            k=(j+1)%n
            level=(3,3,2,1,0,1,1,0)[i]
            tone=max(0,min(3,level+(1,0,-1,0,0,1,0,0,-1,0,0)[(j+4*i)%11]))
            face((a[j],b[k],d[j],b[j-1]),tone)
    c.face(rows[0])
    c.face(rows[-1])
    obj=finish(c,'Stone','Indigo',group)
    for tag in ['Lapis','Sea glass','Cyan']:
        obj.data.materials.append(dye(tag))
    for poly,index in zip(obj.data.polygons,cuts):
        poly.material_index=index
        poly.use_smooth=False
    c=Cage()
    for sign,_ in SIDES:
        edge=[(sign*(x+1),0,z) for z,x,h in profiles]
        cord(c,[path(edge,t) for t in line(53)],lambda t:3.4-.99*t,12,Y,depth=.81)
    orb(c,(0,0,1540.85),(4.9,4.3,4.15))
    finish(c,'Bezel','Gilt',group,sub=1)

def leaves(group):
    # Overlapping chased leaves, four different surfaces around the cup.
    # The profiles are the two margins and the raised midrib of one sepal.
    inside=[(0,12.4,1386),(.1,13.5,1401),(2,16.4,1417),(7.4,18,1432),
            (19,17.4,1443),(28,12.7,1450),(34,7.4,1458),(34.6,3,1467)]
    vein=[(8.1,10,1386),(9.8,10.8,1402),(14.5,15.2,1416),(20,18,1426),
          (28,16.9,1437),(33.7,13,1448),(36,7,1458),(34.6,3,1467)]
    outside=[(12.1,-1,1386),(13,-1,1400),(19.1,-3,1414),(29.7,-3.5,1423),
             (34.5,-3,1434),(36.5,-1,1447),(37.2,1,1458),(34.6,3,1467)]
    for sx,suffix in SIDES:
        for sy,title in [(-1,'Reverse'),(1,'Obverse')]:
            c=Cage()
            def vertex(u,t):
                p=path(inside,t)
                r=path(outside,t)
                q=path(vein,t)
                blend=mix(p,r,u)
                blend+=(q-(p+r)*.5)*(1-abs(2*u-1)**1.28)
                v=blend+V((u,1-u,0))*1.1*sin(u*pi*4)*sin(t*pi)
                return V((v.x*sx,v.y*sy,v.z))
            c.strip([[vertex(u,t) for u in line(12)] for t in line(30)])
            shell(finish(c,'Leaf.'+title+suffix,'Gilt',group,sub=1),2.8)
            c=Cage()
            cord(c,[vertex(.47,t) for t in line(34)],1.38,8,Y,taper=True)
            finish(c,'Leaf.Rib.'+title+suffix,'Gilt',group,sub=1)

