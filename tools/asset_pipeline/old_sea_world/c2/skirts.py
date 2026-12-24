"""Ankle-length blue petticoat, open linen robe and two bias-cut overfolds."""
from math import pi,sin,cos
from atelier import (Cage, V, X, Y, Z, TAU, mix, bell, satin, line, path, shape,
                     cloth, finish, cord, ring)
# These are envelope radii before the flutes, from hem through high waist.
FORM=[(88,201,166,180),(145,201,164,181),(290,195,158,177),(440,189,152,174),
      (578,184,146,170),(712,178,132,167),(840,176,120,163),(904,173,110,156),
      (971,163,102,133),(1021,148,95,111),(1092,119,83,91),(1132,113,81,86)]

def envelope(a,z):
    w,front,rear=shape(z,FORM)
    return V((w*sin(a),(front if cos(a)>0 else rear)*cos(a),z))

def pleat(a,z):
    # Drapery follows the grain at the waist. Below the knee individual
    # gathers open, drifting out of phase instead of forming a regular cone.
    v=satin((1088-z)/906)
    b=a+.043*sin(4*a+z/253)+.019*sin(5*a-z/155)+.038*v*sin(2*a+1)
    t=b*17+.48*sin(b*7+.2)+.39*sin(b*4+3)
    deep=(.72+.26*sin(b*8+z/163)+.21*sin(b*5+.8))
    return ((4.15+10.7*v)*deep*(sin(t)-.275*cos(2*t+.4))+
            (1.38+v*2.24)*sin(24*b+.9*sin(5*b+1)+z/240)+
            (.75+1.1*v)*sin(31*b+z/171)+
            3.84*sin(5*b+z/267)+2.62*sin(9*b-z/216))

def surface(a,z,layer=0):
    amount=satin((1085-z)/132)
    gain=.42+.58*amount
    extra=0
    if layer:
        extra=(5+gain*(layer*14-1))*(.16+.84*satin((1091-z)/77))
    d=pleat(a,z)*gain
    if layer:
        t=14*a+1.36*sin(a*4+1.3)+z/194
        d*=.89
        d+=gain*(5.4*sin(t)-1.91*cos(2*t+.4)+2.88*sin(21*a+z/98)+1.5*sin(33*a-z/112))
    gathers=bell(z-1014,113)
    d+=gathers*(4.2*sin(26*a+.57*sin(10*a)+z/112)+1.41*sin(39*a-z/110))
    d+=gain*(1.37*sin(37*a+sin(5*a+z/77))+.85*cos(45*a-z/62.7))
    return envelope(a,z)+V((sin(a),cos(a),0))*(d+extra)

def petticoat(u,v):
    a=u*TAU
    hem=129+9*sin(3*a+.5)+6*sin(7*a)+8*cos(2*a-1)+4*sin(17*a+.9)
    z=mix(1093+4*sin(3*a),hem,v)
    return surface(a,z)

def linen(u,v):
    a=u*TAU
    k=min(a,TAU-a)
    side=1 if a<pi else -1
    edge=shape(k,[(0,393,486),(.48,274,365),(1.24,212,252),
                  (1.82,235,197),(2.25,279,216),(2.82,248,237),
                  (pi,254,254)])[0 if side>0 else 1]
    hem=edge+14*sin(4*a+.3)+6*sin(11*a+.3)+3*sin(22*a)
    z=mix(1085+5*cos(3*a),hem,v)
    # The upper edges lap at the waist, then separate above the knees.
    gap=side*(.29*satin((835-z)/476)-.119*satin((z-756)/247))
    a+=gap*(1-satin(k/1.46))+.036*sin(pi*v)*sin(3*a+v*2)
    p=surface(a,z,1)
    p+=V((sin(a),cos(a),0))*(side*2.2*bell(k,.22)+
                             7*bell(k,.058)*sin(pi*v)**.49)
    return p

def wrap(u,v):
    # The leading edge crosses the petticoat from her left waist to right
    # knee. A loose upper selvedge reveals blue high on the right hip.
    a0=mix(.71,-2.35,u)
    a1=mix(-1.31,-3.65,u)
    a=mix(a0,a1,v**1.12)+.054*sin(pi*v)*sin(6*u+.4)
    hem=shape(u,[(0,633),(.16,597),(.35,493),(.62,363),(.77,331),(1,420)])[0]
    hem+=11*sin(14*u)+7*sin(31*u)
    waist=1089-112*satin((u-.24)/.81)-23*sin(4*u)
    z=mix(waist,hem,v)
    p=surface(a,z,3)
    gather=satin((1080-z)/117)
    k=2*pi*(3.85*u+.56*v+.38*sin(pi*v))+.6*sin(8*u+.1)
    wave=(8.23*sin(k)+2.76*cos(2*k)+2*sin(12*u-4*v)+2.7*sin(11*u+17*v+sin(u*11)))
    p+=V((sin(a),cos(a),0))*gather*(wave+7*bell(u,.036)+5*bell(u-1,.07))
    return p

def apron(u,v):
    a=mix(-.049,3.37,u)
    a+=.153*v*(1-u)+.054*sin(2*v+5*u)*sin(pi*v)
    hem=shape(u,[(0,681),(.156,627),(.37,543),(.5,491),(.68,423),(.76,438),(1,642)])[0]
    z=mix(1086-12*sin(u*pi),hem+9*cos(u*19)+6*sin(u*43),v)
    p=surface(a,z,2)
    t=21*u+.62*sin(9*u)+1.62*v
    return p+V((sin(a),cos(a),0))*satin((1086-z)/166)*(3.1*sin(t)-1.56*cos(2*t)+1.57*sin(16*v-4*u))

def braid(label,f,group,start,end,bind='Skirt',n=70):
    # The narrow turned edge catches a highlight at grazing angles.
    c=Cage()
    cord(c,[f(*mix(V(start),V(end),t)) for t in line(n)],1.55,6)
    finish(c,label,'Ivory',group,bind)

def make(group):
    cloth('Sea.Pleats',group,'Skirt',petticoat,158,39,'Sea',True,2.5,
          [(.973,.977,'Hem'),(.981,.983,'Hem')])
    cloth('Linen.Open',group,'Skirt',linen,174,42,'Fold',False,2.46,
          [(.945,.950,'Thread'),(.958,.961,'Thread')])
    for edge in (0,1):
        braid('Turn.'+str(edge),linen,group,(edge,0),(edge,1))
    cloth('Linen.Anterior',group,'Skirt',apron,80,36,'Ivory',False,2.5,
          [(.916,.926,'Thread'),(.94,.945,'Thread')])
    # Transpose the bias panel to turn the double cord down the diagonal.
    cloth('Linen.Diagonal',group,'Skirt',lambda u,v:wrap(v,u),58,89,
          'Ivory',False,2.63,[(.037,.046,'Thread'),(.059,.064,'Thread')])
    braid('Turn.Bias',wrap,group,(0,0),(0,1))
    braid('Turn.BiasReturn',wrap,group,(0,1),(1,1))

