"""Pleated bodice, wrapped waist, shoulder fastener and the large diagonals."""
from math import sin, cos, pi
from atelier import (Cage, V, X, Y, Z, mix, bell, satin, TAU, shape, path, cloth,
                     finish, cord, orb, line, ring, close, shell)
from figure import fit
from skirts import surface, braid

def radial(a):
    return V((sin(a),cos(a),0))

def shirt(u,v):
    a=TAU*u
    high=1419-61*max(0,cos(a))**2-30*max(0,-cos(a))**3+14*sin(a+.5)
    z=mix(1088+6*sin(4*a),high,v)
    p=fit(a,z)
    grain=a+.055*sin(4*a+v*4.1)+.059*sin(6*a-.42)*sin(v*pi)+.07*v
    b=17*grain+sin(7*grain)
    ripple=(4.15*sin(b)-1.45*cos(2*b)+2.86*cos(11*grain-v*1.4)
            +1.46*sin(grain*24+v*5)+1.18*sin(grain*28-v*2.4))
    tuck=bell(v-.19,.23)+.48*bell(v-.9,.25)
    r=10.6+ripple*(.61+.52*tuck)+4.1*sin(v*37+4*a)*tuck
    r-=satin((v-.84)/.16)*(14+9*max(0,cos(a)))
    return p+radial(a)*r

def waist(a,v,fold=0):
    z=mix(1070-11*sin(a)-6*cos(2*a+.5),1147+5*sin(a)+4*cos(4*a+.4),v)
    r=V(((140+17*(1-v)**2)*sin(a),(111+11*(1-v)**2)*cos(a),z))
    r+=radial(a)*(3.5*sin(5*a+v*5)+1.58*sin(9*a-1.8*v)+1.6*cos(14*v+a)+fold)
    return r

def belt(group):
    cloth('Linen.Underfold',group,'Trunk',shirt,106,33,'Flax',True,2.)
    cloth('Sash.Foundation',group,'Trunk',lambda u,v:waist(TAU*u,v),86,10,
          'Sash',True,3.6)
    # Each pass actually crosses the preceding wrap. Slightly different
    # slopes let the force on the belt change from side to side.
    for i in range(4):
        def winding(u,v):
            a=u*TAU
            k=.073+i*.265+.082*sin(2*a+i*.9)+.061*sin(3*a+1.82*i+.3)
            k+=.37*(v-.5)+.08*sin(a-1.16*i+v)
            p=waist(a,k,3+(4-i)*1.96)
            p+=radial(a)*(2.3*sin(pi*v)+1.7*sin(3*pi*v+a+i)+1.2*cos(2*a+5*v))
            return p
        cloth('Sash.Turn'+str(i),group,'Trunk',winding,72,8,
              ('Bias','Sash','Bias','Sash')[i],True,2.8)

def ground(a,z):
    """Smooth drape carrier. Support moves from clavicle to rib cage to hip."""
    p=fit(a,z)
    dr=radial(a)
    q=surface(a,z,1)
    chest=bell(z-1280,61)*max(0,cos(a))
    p+=dr*(22+chest*3.3+35*bell(z-1101,48))
    p=mix(q+dr*(22+17*bell(z-1042,68)),p,satin((z-1000)/146))
    return p

# Each row fixes the neckline, central fall and outside line in angle-height
# coordinates, as measured from the front. The round fibula gathers them.
FRONT=[
    ((.55,1436,6),(.694,1415,2),(.89,1406,8)),
    ((.27,1409,-3),(.56,1373,4),(.88,1334,1)),
    ((-.13,1388,-6),(.28,1317,7),(.746,1253,5)),
    ((-.59,1372,4),(-.14,1256,9),(.33,1194,8)),
    ((-1.01,1362,5),(-.56,1212,11),(-.17,1143,8)),
    ((-1.39,1353,8),(-.98,1165,11),(-.69,1092,10)),
    ((-1.81,1356,6),(-1.435,1121,14),(-1.09,1026,22)),
    ((-2.05,1367,7),(-1.72,1145,14),(-1.59,972,17))]

def interpolate(grid,t,u):
    start,mid,end=[path([row[i] for row in grid],t) for i in range(3)]
    return mix(start,end,u)+(mid-(start+end)*.5)*4*u*(1-u)

def oblique(t,u):
    a,z,d=interpolate(FRONT,t,u)
    v=u+.042*sin(t*3.2+u*4)+.023*sin(t*9.3)*sin(u*7)+.048*t
    fold=TAU*(4.36*v+.119*sin(8*v+t*3)+.061*sin(7*t+v*4))
    width=(3.41+7.36*satin(t/.39))*(.87+.24*cos(u*8+t*6)+.16*sin(9*t-17*u))
    ridge=sin(fold)-.29*cos(2*fold+.4)+.53*sin(32*v-4*t)+.22*sin(57*v+8*t)
    seam=7*bell(u,.044)+4*bell(1-u,.08)
    r=d+ridge*width+seam+3.13*sin(53*v+8*t)*satin(t/.35)
    r+=6.1*bell(z-1097,56)
    p=ground(a,z)
    p+=radial(a)*(r-11*bell(u,.115)*satin((z-1340)/47))
    p.z+=sin(14*t+u*6.4)*3+1.67*cos(21*t+3*u)
    return p

def shoulder(t,u):
    # Over the shoulder, spreading from the pin onto the back. Independent
    # profiles place the inside rim at the nape and the outer lip on the arm.
    inner=[(92,62,1412),(91,33,1430),(94,-5,1442),(85,-52,1435),
           (64,-92,1409),(12,-112,1371),(-47,-119,1358),
           (-103,-101,1362),(-134,-68,1388),(-152,-20,1424),(-165,46,1414)]
    outer=[(123,65,1393),(175,58,1408),(203,14,1428),(206,-35,1410),
           (178,-75,1350),(130,-96,1265),(67,-107,1200),
           (-32,-126,1183),(-103,-119,1222),(-158,-78,1287),(-185,-5,1382)]
    root=path(inner,t)
    lip=path(outer,t)
    p=mix(root,lip,u)
    toward=V((cos(3.26*t),-sin(pi*t)*1.8+.36,1.63*bell(t-.22,.14)+.83*bell(t-.93,.11))).normalized()
    k=TAU*(3.8*u+.44*t+.13*sin(6*u-9*t))
    p+=toward*((5.2*sin(k)-1.32*cos(2*k)+2.3*sin(u*37+5*t))*satin(t/.22)
               +8*sin(u*pi)+9.8*bell(t-.22,.22))
    return p

FALL=[
    ((1.66,1419,20),(2.14,1424,7),(2.6,1412,-4)),
    ((1.79,1358,34),(2.27,1348,26),(2.84,1327,26)),
    ((1.86,1253,38),(2.43,1242,42),(3.16,1230,28)),
    ((2.02,1148,26),(2.73,1135,30),(3.54,1154,16)),
    ((2.25,1014,27),(3.04,1042,32),(3.83,1117,9)),
    ((2.57,916,33),(3.37,966,29),(4.31,1048,12)),
    ((3.03,781,31),(3.76,851,27),(4.64,981,21)),
    ((3.45,664,32),(4.06,773,31),(4.81,930,31)),
    ((3.89,557,37),(4.39,683,32),(5.03,887,25)),
    ((4.21,536,33),(4.59,681,35),(5.19,874,21))]

def behind(t,u):
    a,z,d=interpolate(FALL,t,u)
    p=ground(a,z)
    n=radial(a)
    w=3.38*u+.71*t+.22*sin(t*3.9+u*4)+.042*sin(16*t+3*u)
    fold=TAU*w
    r=(sin(fold)-.245*cos(2*fold)+.5*cos(36*u+6*t)+.23*sin(66*u+15*t))
    p+=n*(d+(9+3*sin(t*6-3*u))*r+6*bell(u,.039)+7*satin((t-.49)/.15))
    p.z+=3.5*sin(16*t+u*5)+1.6*sin(32*t+6*u)
    return p

def brooch(group):
    center=oblique(.034,.46)+V((-1,11,1))
    n=V((.275,.863,.43)).normalized()
    along=V((1,-.32,0)).normalized()
    high=along.cross(n).normalized()
    def polar(a,r,h):
        return center+(along*cos(a)+high*sin(a))*r+n*h
    for name,tint,profile in [
        ('Base','Bronze',[(15,-11),(19,-9),(19.8,-4),(19.4,0),(18.6,1),(16,1.4),(2,1.6)]),
        ('Rim','Gilt',[(16,1),(17.2,.7),(18.5,1.7),(18.41,3),(17.6,3.5),(16.5,3.4),(16,1)]),
        ('Field','Seal',[(15.8,1),(15.9,2.2),(14,2.4),(5,2.6)]),
        ('Bead','Gilt',[(5,2),(6,3),(5,6),(2.5,7.1),(.7,7.4)])]:
        c=Cage()
        close(c,[[polar(a,r,h) for a in ring(40)] for r,h in profile])
        finish(c,'Fibula.'+name,tint,group,'Chest',1)
    c=Cage()
    for i,a in enumerate(ring(8)):
        def v(t):
            return polar(a+.47*sin(t*pi)+.29*t,5.1+8.1*t,2.35+.81*sin(t*pi))
        cord(c,[v(t) for t in line(12)],lambda t:.49+1.04*sin(t*pi),7,n)
        orb(c,polar(a-.08,13.3,2.5),(1.47,1.47,1.47))
    finish(c,'Fibula.Palmette','Gilt',group,'Chest',1)

def make(group):
    belt(group)
    cloth('Drape.Oblique',group,'Trunk',oblique,67,43,'Ivory',False,3.4,
          [(.046,.064,'Thread'),(.082,.093,'Thread')])
    braid('Edge.Oblique',oblique,group,(0,0),(1,0),'Trunk')
    cloth('Drape.Mantle',group,'Trunk',shoulder,85,41,'Ivory',False,3.4,
          [(.052,.075,'Thread'),(.096,.108,'Thread')])
    cloth('Drape.Fall',group,'Mantle',behind,86,53,'Ivory',False,3.2,
          [(.045,.058,'Thread'),(.076,.083,'Thread')])
    braid('Edge.Fall',behind,group,(0,0),(1,0),'Mantle',95)
    brooch(group)

