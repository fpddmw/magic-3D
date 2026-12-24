"""Material-section experiments in metres. No guide curves, camera or sampled poses.
The only time-varying inputs are the outlet and an optional release of lift.
Sections stretch as they travel. Detached beads retain the local derivative.
"""
import gzip
import numpy as np
from numpy import sin, cos, pi, exp
from pathlib import Path
root=Path(__file__).resolve().parents[3]/'.local/water_motion'

def bobj(name,i):
    with gzip.open(root/name/'mesh'/f'fluid_mesh_{i:04}.bobj.gz','rb') as f:
        def read(t):
            return np.frombuffer(f.read(int.from_bytes(f.read(4),'little')*12), t).reshape(-1,3)
        p=read('<f4')*3.36
        p[:,2]+=1.02
        read('<f4')
        faces=read('<i4')
    return p,faces

def smooth(x):
    a=np.clip(x,0,1)
    return a*a*(3-2*a)

def inlet(t,mode):
    if mode=='fan':
        angle=1.21-1.7*smooth((t-.05)/.43)
        return cos(angle)*7.1, 1.36*sin(8*t), 7.1*sin(angle)
    return 3.82+.088*sin(t*11),.32*cos(t*7.7),2.26+.14*sin(t*7)+.071*cos(t*16.2)

def point(t,age,v,mode,side,face):
    # The material coordinate t belongs to a row of water, even beyond cut-off.
    fan=mode=='fan'
    end=.52 if fan else 1.76
    vx,vy,vz=inlet(t,mode)
    a=age
    u=t*8+side*4.3
    s=u*2.18+2.33*v-.95*a
    fil=sin(1.5*u-3*v+1.25*sin(s))
    w=sin(s*1.76+fil*.89+2*v+1.67*a)
    wrinkle=cos(s*4.13+6*v+1.6*w)+.55*cos(s*7.73+11*v+1.2*w)+.37*sin(13.12*s+19*v+1.5*fil)+.24*sin(24.94*s-11*v+2*w)
    q=sin(3*u+3.2*v-2*a+sin(s)*1.31)
    spread=(.045+.31*smooth(a*3)+.16*a) if not fan else (.04+.41*a)
    if side: spread*=.34/side
    # A thick rolling lip with two membranes. The rim folds and thins.
    pulse=(.83+.24*sin(u*1.22)+.10*q+.11*fil+.035*wrinkle)
    width=spread*pulse*(1.15 if not fan else 1.83)
    edge=np.abs(v)**3
    length=smooth((t+.002)/.065)*smooth((end+.003-t)/.09)
    taper=.04+.96*np.sqrt(length)
    d=width*(v+.13*edge*(q+.55*w)+.032*edge*wrinkle)*taper
    # Uneven ligament at the rim, pulled apart by a thinner neck.
    neck=np.exp(-((np.abs(v)-.79)*8)**2)
    radius=(.037+.116*smooth(3*a))*(1.13-.68*edge+.26*w+.21*fil+.075*wrinkle)
    radius=np.maximum(.018,radius*(1.-.76*neck)+.034*edge*(1.+q))
    if side: radius*=.35/side
    r=radius*face*taper
    angle=.9+3.44*a+.66*sin(u*.61)+.42*v+.14*q+side*1.31+v*.62*sin(u+2*a)
    n=(.022+.018*a)*(.89*w+.80*fil+.34*wrinkle+.49*q)*taper
    if side:n*=.49
    y=d*cos(angle)-(n+r)*sin(angle)
    z=d*sin(angle)+(n+r)*cos(angle)
    # Integrate flight from initial velocity, gravity and the drop of support.
    lag=np.maximum(0.,t+a-end)
    lag=np.minimum(lag,a)
    x=-2.13+vx*a+.056*q*a
    y+=vy*a*.58
    unfold=smooth(a*3.6)
    if fan:
        y,z=(z,.88*y+.41*z)
        z+=1.15+vz*a-4.3*a*a
        x-=z*.23
    else:
        g=2.46 if mode=="figure" else 4.24
        z+=.85+vz*a-.5*g*a*a-(9.81-g)*lag*lag*.5
        z+=.39*sin(a*4.61+side*1.4*unfold)+side*.095*unfold
        y+=.4*cos(a*5.6+side*2*unfold)+.11*side*sin(t*8)*unfold
        x+=.17*sin(a*5.3)+side*.34*a
    # Stretch and split the end of the sheet. Never move the whole surface at once.
    x+=smooth(a*2.)*edge*(.127*fil+.061*w+.024*wrinkle)
    return np.stack([x,y,z],-1)


def ribbon(frame,mode,layer,steps=450,n=76):
    now=frame/60
    end=.52 if mode=='fan' else 1.76
    t=np.arange(1, min(int(now*steps),int(end*steps))+1)[:,None]/steps
    if len(t)<2:return np.empty((0,3)),np.empty((0,3),np.int32)
    a=now-t
    # Two sides use the same centre and rolled transverse coordinate
    phi=np.arange(n)[None,:]*(2*pi/n)
    p=point(t,a,np.sin(phi),mode,layer,np.cos(phi))
    k=np.arange((len(t)-1)*n)
    j=k+1-(k%n==n-1)*n
    faces=np.vstack([np.stack([k,j,k+n],-1),np.stack([k+n,j,j+n],-1)])
    # Open membranes may tear at widely separated rows
    p=p.reshape(-1,3)
    faces=faces[(p[faces,2].max(axis=1)>.008)&(np.linalg.norm(p[faces[:,2]]-p[faces[:,0]],axis=1)<.24)]
    return p,faces

def spray(frame,mode):
    now=frame/60
    rng=np.random.default_rng(534)
    m=9000
    t=rng.uniform(.01,.515 if mode=='fan' else 1.74,m)
    a=rng.uniform(.065,.85,m)
    life=now-t-a
    mask=(life>0)&(life<.59)
    v=rng.choice([-1,1],m)*.97
    v=v[mask];t=t[mask];a=a[mask];life=life[mask]
    p=point(t,a,v,mode,0,0)
    vel=(point(t,a+.001,v,mode,0,0)-p)*1000
    vel+=rng.normal(0,.67,p.shape)
    p+=vel*life[:,None]
    p[:,2]-=4.905*life**2
    vel[:,2]-=9.81*life
    r=.0019+.015*rng.uniform(size=len(p))**5
    r*=smooth(life*45)*smooth((.59-life)*10)
    d=np.array([[1,0,0],[-1,0,0],[0,1,0],[0,-1,0],[0,0,1],[0,0,-1]])
    f=np.array([[0,2,4],[2,1,4],[1,3,4],[3,0,4],[2,0,5],[1,2,5],[3,1,5],[0,3,5]])
    p=p[:,None,:]+r[:,None,None]*(d+vel[:,None,:]*np.sign(d@vel.T).T[:,:,None]*.19)
    return p.reshape(-1,3),(f+np.arange(len(p))[:,None,None]*6).reshape(-1,3)

def sample(mode,i):
    if mode in ('burst','lift'):return bobj(mode,i)
    if mode.startswith('lab'):
        z=np.load(root/mode/f'{i:04d}.npz')
        return z['p'],z['f']
    return combine([ribbon(i,mode,0),ribbon(i,mode,1),ribbon(i,mode,2),spray(i,mode)])

def combine(pairs):
    vs,fs=[],[]
    start=0
    for p,f in pairs:
        vs.append(p);fs.append(f+start)
        start+=len(p)
    return np.concatenate(vs),np.concatenate(fs)
