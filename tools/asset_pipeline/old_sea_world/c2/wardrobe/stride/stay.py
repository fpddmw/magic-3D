"""Cut and register the common waist seam on the settled inner skirt.

The seam occupies the actual short sewn region only. Never offset the entire
outer garment from a radial hull or make the belt a support below the waist.
"""
import numpy as np
from scipy.ndimage import gaussian_filter1d


def stay_sections(inner):
    p,t=inner["xyz"],inner["tri"]
    step=np.arange(192)
    rings=[]
    for h in [974,992,1008,1024,1034,1044,1054,1064,1069]:
        a,b=p[t.ravel()],p[np.roll(t,1,axis=1).ravel()]
        ok=(a[:,2]>h)!=(b[:,2]>h)
        a,b=a[ok],b[ok]
        c=a+(b-a)*((h-a[:,2])/(b[:,2]-a[:,2]))[:,None]
        r=c[:,:2]-[34,-3]
        u=np.arctan2(r[:,0],r[:,1])*(len(step)/(2*np.pi))
        f=np.interp(step,u,np.linalg.norm(r,axis=1),period=len(step))
        rings.append((h,gaussian_filter1d(f,2.8,mode="wrap")))
    return np.array([h for h,_ in rings]),np.array([a for _,a in rings])


def register(k,grid,sections):
    h,rings=sections
    p=grid.reshape(-1,3).copy()
    xy=p[:,:2]-[34,-3]
    n=np.linalg.norm(xy,axis=1)
    radial=xy/n[:,None]
    theta=np.arctan2(xy[:,0],xy[:,1])
    z=p[:,2]
    idx=np.clip(np.searchsorted(h,z),1,len(h)-1)
    angular=np.arange(rings.shape[1])
    r=np.stack([np.interp(theta*(len(angular)/(2*np.pi)),angular,f,period=len(angular)) for f in rings])
    j=np.arange(len(p))
    t=np.clip((z-h[idx-1])/(h[idx]-h[idx-1]),0,1)
    lining=r[idx-1,j]*(1-t)+r[idx,j]*t
    # The waist stay rises clear of the skirt. Take its top contour from L12.
    if k[0]=="D":
        m=np.clip((z-1069)/25,0,1)
        fluting=n-gaussian_filter1d(n.reshape(grid.shape[:2]),2,axis=1,mode="wrap").ravel()
        layer={"D1":9.4,"D2":12.5,"D3":15.1}[k]
        target=lining+layer+.3*fluting
        upper=n+{"D1":.5,"D2":2.0,"D3":3.4}[k]
        new=target*(1-m)+upper*m
    else:
        # Starting at the waist, two deep overlaps and shorter, staggered returns.
        allowance={"C1":1.9,"C2":3.6,"C3":5.1,"C4":5.4,"C5":7.1,"C6":5.0}[k]
        strength=np.clip((z-981)/56,0,1)
        strength=strength**2*(3-2*strength)
        new=n+strength*(lining+allowance-n)
    p[:,:2]=radial*new[:,None]+[34,-3]
    return p.reshape(grid.shape)


def sleeve(q):
    # Deliberate points, not the mean of the two posed hems. Blend into the
    # original crown. The shoulder-to-loop path stays continuous on both arms.
    u=np.linspace(0,1,q.shape[1])
    v=np.linspace(0,1,q.shape[0])
    outline=np.array([[0,-227,413],[.14,-142,366],[.211,-119,372],[.31,-110,490],
                      [.43,-52,608],[.575,69,710],[.72,235,842],[.82,307,694],
                      [1,284,495]])
    hem=np.column_stack([np.interp(u,outline[:,0],a) for a in outline[:,1:].T])
    return q+(hem-q[-1])[None,:,:]*(v**3)[:,None,None]
