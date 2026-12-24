"""05 · knot comb. Brush handles on the existing crown, in millimetres.

Arc fraction, falloff, translation and change of section radius. Opposite
sides were braided in different directions in 33b; preserve that asymmetry.
"""
from cut import *
from fibula.fibre import norm


BRUSH={
    # The broadest free strand graduates just under the earlobe.
    ('Tendril',4):[(.212,.128,0.,0.,0.,-.403)],
    # Lead a pair of temple highlights over and around the thicker return.
    ('Silk',6):[(.72,.174,5.7,-1.7,-1.7,-.136),(.85,.128,4.,-2.,-6.,-.19)],
    ('Silk',2):[(.84,.168,3.5,2.6,-2.,.02),(.942,.131,6.,-1.,-5.,-.05)],
    ('Temples',5):[(.62,.139,3.2,-2.8,-1.,-.02),(.805,.158,7.3,1.,-2.,-.091)],
    ('Turn',3):[(.76,.162,2.8,2.,.4,.042),(.866,.118,7.4,2.1,-2.1,-.012)],
    ('Turn',4):[(.765,.16,5.5,1.,-3.,-.033)],
    ('Knot',2):[(.214,.196,-9.5,-4.,-4.5,-.36),(.29,.148,-3.,0.,-3.,-.12),(.483,.124,0.,2.4,-2.,-.08)],
    ('Sweeps',3):[(.27,.192,-7.5,-4.,-1.,-.13),(.36,.173,-3.,-4.,-7.,-.097)],
    # Break up the bookmatched shapes around the back of the part.
    ('Crest',7):[(.539,.22,-1.2,.4,-3.9,-.07)],
    ('Turn',6):[(.47,.24,-3.2,1.,-5.9,.06),(.702,.18,-.7,.5,-4.,-.13)],
    ('Turn',7):[(.29,.23,2.,2.3,-1.,-.06),(.609,.23,2.,.6,-7.8,-.05)],
    ('Sweeps',4):[(.498,.21,2.,.1,-3.,-.09)],
    ('Knot',0):[(.268,.182,5.7,.9,-1.,-.18)],
    ('Sweeps',7):[(.29,.192,3.5,1.6,-3.8,-.09)],
    ('Silk',3):[(.69,.161,-3.8,1.,-.4,.05)],
    ('Silk',5):[(.721,.169,-3.1,1.8,-2.,-.021)],
    ('Turn',1):[(.81,.17,-3.,.4,-2.,-.07)],
}


def comb(p,key,index):
    c=p.mean(1)
    arc=np.r_[0.,np.cumsum(norm(np.diff(c,axis=0)))]
    t=arc/arc[-1]
    shift=np.zeros_like(p)
    for at,width,x,y,z,r in BRUSH.get((key,index),()):
        fall=np.exp(-((t-at)/width)**2)*fade(t,0.,.122)*fade(t,1.,.934)
        shift+=fall[:,None,None]*([x,y,z]+(p-c[:,None])*r)
    return shift
