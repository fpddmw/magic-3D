"""Long inset sleeves with a gathered elbow and unequal hanging bells."""
from math import sin, cos, pi
from atelier import (V, X, Y, Z, SIDES, ELBOW, SHOULDER, WRIST, line, ring,
                     satin, bell, TAU, mix, shape, path, cloth, finish, Cage, cord)

def under(group,s,suf):
    p,q,r=SHOULDER[s],ELBOW[s],WRIST[s]
    forward=(r-q).normalized()
    outside=(X-forward*forward.x).normalized()*s
    across=outside.cross(forward)*s
    def tube(u,t):
        a=TAU*u
        center=mix(q,r,t*1.13-.117)
        end=satin((t-.85)/.11)
        w=42-22*satin((t-.25)/.7)
        b=4.65*sin(42*t+1.4*cos(a+.4)+sin(2*a+t*8)) + 2.8*cos(68*t+.85*sin(3*a+t))
        b*=satin(t/.21)*(1-.86*end)
        b+=1.62*cos(5*a+t*7)+1.67*sin(3*a+t)
        b+=2.1*bell(t-.94,.017)+.87*bell(t-.994,.018)
        return center+outside*((w+b)*sin(a))+across*((w+5.5+b)*cos(a))
    cloth('Sleeve.Cuff'+suf,group,'Arm'+suf,tube,35,49,'Flax',True,2.1,
          [(.938,.951,'Fold'),(.982,.994,'Fold')])
    def upper(u,t):
        a=TAU*u
        ax=shape(t,[(0,4),(.067,41),(.16,57),(.28,60),(.52,54),(.78,45),
                    (.84,49),(.929,47),(1,43)])[0]
        t2=t*1.287-.158
        center=mix(p,q,t2)
        center.z-=14*bell(t-.12,.17)
        elbow=satin((t-.48)/.361)
        yoke=satin(t/.21)
        roll=TAU*(t*5.47+.23*sin(a-.9)+.14*sin(2*a+t*5)+.31*cos(a+t))
        ax+=((5.12*sin(6*a+3*t)+2.42*cos(11*a+t*6))*(1-.3*elbow)+
             elbow*(5.9*sin(roll)-2.46*cos(1.87*roll))+2.91*sin(3*a+9*t))*yoke
        center.z+=elbow*(6*sin(3*a+t)+4*cos(2*a+t*8))
        center.x+=s*4*sin(pi*t)
        return center+V((s*ax*sin(a),(ax+3.35)*cos(a),s*ax*.13*sin(a)*s))
    cloth('Sleeve.Flax'+suf,group,'Arm'+suf,upper,52,46,'Fold',True,2.36)
    # A turned pleat pulls the loose outer sleeve into the elbow.
    def seam(t,u):
        a=TAU*t
        k=.88+.053*cos(a+.5)+.016*sin(3*a)
        v=k+.068*(u-.5)
        return upper(t,v)+V((s*sin(a),cos(a),0))*(5+4.9*sin(u*pi))
    cloth('Sleeve.Gather'+suf,group,'Arm'+suf,seam,50,6,'Ivory',True,1.85)

def bell_left(u,v):
    a=u*TAU
    # The short edge lifts above the hand. Most of the fabric hangs behind
    # the wrist. The rearmost corner falls almost to the knee.
    s,c=sin(a),cos(a)
    pendulum=(1-c)*.5
    low=964-465*pendulum**1.77-28*sin(2*a)+21*sin(3*a+.4)+6*cos(7*a+.7)
    high=1143+11*sin(a)+9*cos(3*a)
    z=mix(high,low,v)
    k=satin((1145-z)/217)
    x=214+25*v+28*pendulum*k+16*pendulum*sin(v*2)+6*sin(4*v)
    y=-37+29*v-14*v*v-24*pendulum*k
    radius=49+43*v**1.21+10*pendulum*v
    l=a+.13*sin(4*v+a)+.041*cos(6*v-2*a)+v*.26
    phase=8*l+.58*sin(3*l+v*3)
    wave=sin(phase)-.31*cos(2*phase)
    wave+=.46*sin(13*l+1.1*cos(3*l))+.22*cos(18*l-1.9*v)
    wave*=5+v*9
    wave+=sin(v*24+cos(4*a)*3)*4.4*bell(v-.09,.19)
    free=satin((z-836)/166)
    inner=satin(-s)
    # Keep the return at the body side behind the skirts, leaving clearance
    # for the descending thumb and the forward swing.
    x+=(radius+wave)*s*(1-.74*inner*(1-free))
    y+=(radius+8*v+wave)*c-39*inner*k+48*k*pendulum**3
    return V((x,y,z))

def bell_right(u,v):
    a=TAU*u
    s,c=sin(a),cos(a)
    low=(1-c)*.5
    onset=ELBOW[-1]+V((-s*51,12,47*c-1))
    corner=V((-271-s*(51+33*low)-34*low,
              174-125*low-38*s*low,
              1147+44*c-552*low**2.12+27*sin(a*2)*low+9*sin(6*a)*low))
    k=.61*v+.39*v**1.74
    p=mix(onset,corner,k)
    p.y+=12*sin(pi*v)*(1-low)-22*sin(pi*v)*low
    p.x-=24*sin(pi*v)*low+14*s*sin(pi*v)
    p.z+=33*sin(pi*v)*c
    # Vertical flutes hanging from the crook and shallow compression
    # wrinkles along the top of the raised forearm.
    b=a+.19*k+.077*cos(4*a+3*v)
    fold=sin(9*b+.53*cos(4*b+v))-.23*cos(17*b)+.47*cos(14*b+3*v)
    fold*=3.3+10*k+4*low
    fold+=sin(29*v+1.34*cos(2*a)+sin(4*a+v))*5*(1-low)
    p.x-=fold*s
    p.y+=fold*low*.84+v**2*(10*sin(6*a)+3*cos(11*a))
    p.z+=fold*c
    return p

def top(s,u,t):
    # A separate stole end over the upper arm starts at the shoulder and
    # releases behind the elbow. It must not rotate rigidly with the wrist.
    a=mix(-.38,3.24,u)+.22*t
    p=SHOULDER[s]
    origin=V((s*(104+26*u),71-126*u,1403+27*sin(u*pi)-10*u))
    apex=V((s*(139+46*sin(a)),81*cos(a)-9,1381+65*sin(a)+3*cos(a)))
    upper=V((s*(183+57*sin(a)),85*cos(a)-16,1313+19*cos(a+.44)))
    elbow=V((s*(210+55*sin(a)),72*cos(a)-27,1201+59*cos(a+.47)))
    edge=V((s*(221+68*sin(a)),89*cos(a)-42,1034+119*cos(a)+14*sin(6*a)))
    q=path([origin,apex,upper,elbow,edge],t)
    n=V((s*sin(a),cos(a),1.86*bell(t-.19,.18))).normalized()
    v=u-.46*t+.24*sin(t*3+u*2)+.049*sin(t*6-.5)
    r=7.7*sin(29*v+1.2*cos(7*u+4*t))+5.7*sin(17*v+2*t)+3.41*sin(48*v-2*t)
    r+=3.92*sin(t*24-6*u)*bell(t-.61,.2)
    r*=.45+.55*satin(t/.37)
    return q+n*(r+6.2*sin(pi*t))

def make(group):
    for s,suf in SIDES:
        under(group,s,suf)
        cloth('Robe.Bell'+suf,group,'Bell'+suf,
              bell_left if s>0 else bell_right,78,42,'Ivory',True,2.67,
              [(.889,.908,'Thread'),(.934,.945,'Thread')])
        cloth('Robe.Epaulet'+suf,group,'Yoke'+suf,
              lambda u,v:top(s,u,v),42,44,'Ivory',False,2.8,
              [(.919,.931,'Thread'),(.951,.958,'Thread')])

