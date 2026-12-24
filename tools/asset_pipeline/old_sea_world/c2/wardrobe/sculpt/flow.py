"""S5. Following the comb, carve a broad flute and a finer, parting groove.

The coordinate around each section is material, so the groove and its tone
can move together, even if the cross-section rotates under wind.
"""
from cut import *
from fibula.fibre import normals,norm,bell
from scipy.ndimage import gaussian_filter1d

TAU=2.*np.pi


def grove(points, key, order):
    rows,sides=points.shape[:2]
    centre=points.mean(1)
    offset=points-centre[:,None]
    widths=np.mean(norm(offset),axis=1)
    distance=np.r_[0.,np.cumsum(norm(np.diff(centre,axis=0)))]
    length=distance[-1]
    t=distance[:,None]/length
    angle=TAU*np.arange(sides)[None,:]/sides
    phase=order*2.399963+sum((i+1)*ord(c)for i,c in enumerate(key))*.015
    # Sweep broad masses and let thinner groups slip around their sides.
    section=angle+.16*np.sin(4.19*t+phase)+.051*np.sin(10.6*t-phase)+.26*t
    turns=np.clip(int(round(sides/8.)),3,7)
    curl=section*turns+phase+.4*np.sin(3*angle+1.38*t)
    line=section*(turns+3)+.61*phase-.43*np.sin(8.5*t+angle*2.)
    split=(turns*2.+1.)*section+.93*np.cos(5*t+phase+angle)
    marks=np.cos(curl)
    fine=np.cos(line)
    cut=np.square(np.maximum(np.cos(split),0.))
    clump=.73*marks+.32*fine-.39*cut
    strength=fade(widths,.55,5.1)[:,None]
    run=(.49+.42*np.sin(3.1*t+phase)**2)
    carve=strength*run*(.088*clump-.027*bell(fine+.9,.14))
    # Taper the exposed end in physical arc length. Keep breadth and
    # direction at the roots, and retain terminals woven into a knot.
    tail=np.minimum(.28*length,6.+2.19*widths.max())
    resolve=fade(distance,length-tail,length)
    fall=1.-.79*resolve*fade(widths[-1],.21,2.48)
    start=1.-.32*fade(distance,.06*length,0.)*fade(widths[0],.1,2.9)
    shrink=(fall*start-1.)[:,None,None]*offset
    # Soften short knots only (maximum 0.38 mm of stem drift).
    shift=gaussian_filter1d(centre,.95,axis=0,mode='nearest')-centre
    shift*=np.minimum(1.,.38/np.maximum(norm(shift),1.e-6))[:,None]
    shift*=fade(distance,0.,4.8)[:,None]
    retreat=unit(np.gradient(centre,axis=0))*(resolve*fade(widths[-1],.4,4.)*.73)[:,None]
    taper=shrink+shift[:,None]+retreat[:,None]
    delta=carve[:,:,None]*offset*fall[:,None,None]
    # Directional value on the old four-pigment hair ramp. The groove
    # never lights up by itself and there is no view-dependent colour.
    tint=((- .014+.027*marks+.019*fine-.035*cut)*strength+.007*np.cos(2.*section+phase))
    tint-=.016*fade(t,.22,.01)
    tint+=.008*fade(t,.68,.93)
    return taper,delta,tint



def overlocks(p,order):
    """Short, flat tufts crossing a changing ridge in the parent lock.

    Pick the exposed section in hair space. Return its material coordinates
    as well as a buried rest and a combed version, so it can be lifted
    independently on the sculpture and follows the same D7 cage.
    """
    n,m=p.shape[:2]
    centre=p.mean(1)
    radial=p-centre[:,None]
    widths=norm(radial).mean(1)
    distance=np.r_[0.,np.cumsum(norm(np.diff(centre,axis=0)))]
    length=distance[-1]
    if length<58. or widths.max()<4.15:
        return
    phase=order*2.399963+(widths.mean()+length*.014)*.63
    count=1+int(widths.max()>9.5)+int(length>310.)
    for index in range(count):
        phi=phase+index*4.479
        part=(index+.35+.14*np.sin(phi))/count
        extent=min(length*(.51+.16*np.cos(phi)),149.)
        extent=min(extent,(1.-part)*length*1.68,part*length*1.77)
        if extent<25.:continue
        mid=part*length
        samples=int(np.clip(np.ceil(extent/2.3),21,78))
        close=np.argmin(abs(distance-mid))
        if widths[close]<2.21:continue
        d=centre[close].copy()
        # At the back, the long hair faces away from the nape.
        d[1]=max(0.,d[1]-1572.)
        d[2]-=19.
        side=np.argmax(unit(radial[close])@unit(d))/m
        u=np.linspace(0.,1.,samples)
        turn=side+.101*np.sin(phi)+.091*(u-.45)*np.cos(2.7*phi)
        turn+=.026*np.sin(6.1*u-phi)
        along=np.interp(mid+extent*(u-.5),distance,np.arange(n))
        uv=np.column_stack((turn%1.,along/(n-1)))
        from scipy.ndimage import map_coordinates
        arc=np.vstack((along,(turn%1.)*m))
        point=np.column_stack([map_coordinates(x,arc,order=1,mode='grid-wrap')for x in p.transpose(2,0,1)])
        stem=np.column_stack([np.interp(along,np.arange(n),x)for x in centre.T])
        out=unit(gaussian_filter1d(point-stem,1.4,axis=0))
        finish=fade(u,.007,.21)*fade(u,.986,.76)
        crown=(1.37+.74*np.cos(phi)+.44*np.sin(5.*u+phi))*finish
        seat=gaussian_filter1d(point,.64,axis=0)-.57*out
        bridge=seat+crown[:,None]*out
        along=unit(np.gradient(bridge,axis=0))
        right=unit(np.cross(along,out))
        away=unit(np.cross(right,along))
        t=TAU*np.arange(6)/6.
        fullness=(.067+(.294+.119*np.cos(phi*2.))*finish)*(.97+.14*np.sin(u*7.+phi))
        thread=(right[:,None]*np.sin(t)[None,:,None]+.63*away[:,None]*np.cos(t)[None,:,None])
        thread*=fullness[:,None,None]
        yield (uv,seat[:,None]+thread,bridge[:,None]+thread,
               .015+.043*np.sin(phi)+.026*np.cos(t)[None,:]+.013*finish[:,None])
