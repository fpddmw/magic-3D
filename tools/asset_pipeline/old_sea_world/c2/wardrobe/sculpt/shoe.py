"""05 soft split-front ankle boots. 781 last in mm, flat plantar field, turned edge.

The centre of the ball moves with the corrective fields of the foot. The
upper and the fastenings share the same graded last, including the throat.
"""
from cut import *
from press import mapping, normals
from metalwork import wire, group, surface
from scipy.spatial import cKDTree
from scipy.interpolate import CubicSpline, PchipInterpolator
from fibula.fibre import bell


# Fitted sections in foot space. The outward and inward sides are
# intentionally different. A round heel, narrow instep and longer first toe.
# height, heel, toe, x from the toe to the heel at intervals of pi/8 and back.
SHAPE = [
    (8,-55.5,205,  -3,31,53,63,57,44,39,30,5, -21,-28,-29,-32,-37,-37,-29),
    (15,-56,205.7,-3,31,54,63,58,44,39,31,5, -21,-28,-30,-33,-38,-38,-29),
    (23,-56,204.5,-3,30,52,62,57,44,38,31,5, -21,-28,-30,-33,-38,-38,-28),
    (30,-56,199.5,-3,27,49,59,55,43,37,30,5, -21,-28,-30,-33,-37,-37,-26),
    (37,-55.8,180,-2,23,45,55,50,41,36,29,5, -21,-28,-30,-32,-36,-35,-23),
    (45,-55,151,    0,21,42,49,44,38,34,26,5, -20,-27,-30,-32,-34,-32,-21),
    (57,-52,122,    1,19,35,40,39,36,33,24,4, -18,-26,-30,-32,-32,-28,-18),
    (71,-49,96,     2,19,33,38,37,36,32,22,3, -16,-25,-31,-33,-32,-27,-16),
    (84,-47,74,     2,19,31,36,38,37,31,21,3, -15,-25,-32,-35,-33,-27,-16),
    (96,-46,56,     2,18,29,35,38,37,29,20,3, -14,-25,-32,-35,-34,-27,-15),
    (107,-45,49,    3,18,29,34,37,35,28,18,3, -12,-23,-31,-34,-33,-25,-13),
    (121,-44,43,    3,17,28,34,37,34,27,16,3, -12,-23,-29,-32,-30,-23,-12),
    (139,-44,42,    4,18,28,35,38,35,28,17,4, -11,-22,-29,-32,-29,-21,-11),
    (159,-45,43,    5,19,30,37,39,36,28,18,5, -10,-22,-30,-32,-29,-21,-10),
    (180,-46,45,    6,21,32,39,42,39,31,20,6,  -9,-22,-31,-33,-30,-21,-10)]
LEVELS = np.array(SHAPE,float)
FORM = CubicSpline(LEVELS[:,0],LEVELS[:,1:],axis=0)
TAU = 2*np.pi


def outline(theta,h,side):
    theta,h = np.broadcast_arrays(theta,h)
    back,fore,*row = FORM(h).transpose((-1,*range(h.ndim)))
    # Periodic cubic around a horizontal section.
    t = theta*16/TAU
    a = np.floor(t).astype(int)
    s = t-a
    control = np.stack(row)
    at = lambda i: np.take_along_axis(control,((a+i)%16)[None,...],0)[0]
    a0,a1,a2,a3 = at(-1),at(0),at(1),at(2)
    x = a1+.5*s*((a2-a0)+s*(2*a0-5*a1+4*a2-a3+s*(3*(a1-a2)+a3-a0)))
    z = back+(fore-back)*(.5+.5*np.cos(theta))
    # The legs do not rise vertically from the two different stances.
    x += (3.1 if side=='Left' else -8.9)*fade(h,115.,188.)
    z += (4. if side=='Right' else -.7)*fade(h,90.,178.)
    return np.stack((x,h,z),axis=-1)


class Cobbler:
    def __init__(self,press,side):
        self.press,self.side=press,side
        self.key,self.sign=('A3',1) if side=='Left' else ('A2',-1)
        last=press.last
        self.origin=last.bones[side+'Foot'][:3,3]*1000
        self.origin[1]=0.
        u=last.bones[side+'ToeBase'][:3,3]*1000-self.origin
        u[1]=0.
        u=unit(u)
        self.axes=np.array([[u[2]*self.sign,0,-u[0]*self.sign],[0.,1.,0.],u])
        self.bones=np.array([last.actor.joint(side+n) for n in ['Leg','Foot','ToeBase']])
        x,f,skin,delta=press.blank('skin')
        v=(x-self.origin)@self.axes.T
        mask=(np.abs(v[:,0])<72.)&(v[:,1]<17.)
        v=v[mask]
        self.low=cKDTree(v*[1.,.43,1.])
        self.correction=delta[mask]
        self.toes=skin[mask][:,self.bones[2]].toarray().ravel()

    def hang(self, x, contact=False):
        u,h,z=x.T
        # Gradient on the ankle roll. In the toe use the real oblique
        # crease on the plantar surface, extended up the vamp.
        leg=fade(h-.205*np.maximum(z-4.,0.)+.02*u,42.,135.)
        toe=fade(z+.05*(u-10.),92.,138.)
        area=(z>=80.)&(z<=159.)
        if contact:area[:]=True
        d,i=self.low.query(np.column_stack((u[area],.43*np.minimum(h[area],6.),z[area])),k=12)
        w=(.65+d*d)**-1.45
        w/=w.sum(1,keepdims=True)
        v=np.sum(self.toes[i]*w,1)
        toe[area] += (v-toe[area])*fade(h[area],34.,2.)
        weight=np.column_stack((leg,(1-leg)*(1-toe),(1-leg)*toe))
        skin=mapping(np.broadcast_to(self.bones,weight.shape),weight,len(self.press.basis))
        if not contact:return skin,None
        target=np.einsum('ij,ijab->iab',w,self.correction[i])
        # The outsole is much stiffer along its length than soft tissue.
        # Keep the material point correspondence at the tread and recede
        # from the foot along the edge, not by unweighting the joint.
        target*=fade(h,11.,2.)[:,None,None]
        return skin,target

    def set(self,title,x,t,tone,contact=False,steps=None,fields=None):
        if contact:
            code=self.key+'Bed'
            self.press.accessory(code,self.side+' · 分掌底',correctives=True)
        else:code=self.key
        end=x.copy()
        displacements={}
        for layer,change in (steps or {}).items():
            end+=change
            displacements[layer]=change@self.axes
        skin,target=self.hang(end,contact)
        return self.press.part(code,title,x@self.axes+self.origin,t if self.sign==1 else t[:,::-1],
                               skin,tone,targets=target,steps=displacements,fields=fields)

    def sole(self):
        # Two rounded half-lasts joined across the ball. Paired vertices
        # cover the entire bend, including the centre of the sole.
        n,m=84,24
        angles=np.linspace(np.pi,0.,n+1)
        a,b=outline(-angles,8.,self.side),outline(angles,8.,self.side)
        u=np.linspace(0.,1.,m+1)
        bed=a[:,None]*(1.-u[None,:,None])+b[:,None]*u[None,:,None]
        bed[:,:,1]=-.86
        # Marginal rise along the waist and the toe. The heel and ball
        # carry the original ground contact.
        z=bed[:,:,2]
        bed[:,:,1]+=.42*bell(z-41.,16.)+3.7*fade(z,179.,209.)
        deck=bed.copy()
        deck[:,:,1]+=.39
        one=np.arange(bed.shape[0]*bed.shape[1]).reshape(bed.shape[:2])
        one[[0,-1]]=one[[0,-1],0,None]
        keep,num=np.unique(one.ravel(),return_inverse=True)
        grid=num.reshape(one.shape)
        points=bed.reshape(-1,3)[keep]
        top=deck.reshape(-1,3)[keep]
        # Rounded edge. Caps have reversed winding.
        _,face=surface(bed,False)
        face=num[face]
        face=face[(np.diff(np.sort(face,axis=1),axis=1)>0).all(1)]
        border=np.r_[grid[-1:0:-1,-1],grid[:-1,0]]
        p=points[border]
        out=unit(np.cross(np.roll(p,-1,0)-np.roll(p,1,0),[0,1,0]))
        mid=[]
        for d,h in [(.89,.05),(1.56,.57),(1.85,1.39),(1.9,3.),(1.85,4.9),(1.68,6.1),
                    (1.13,7.7),(.6,8.36),(-.05,8.5),(-.42,8.3),(-.47,6.),(-.5,1.4)]:
            q=p+out*d
            q[:,1]+=h
            mid.append(q)
        x=np.vstack((points,top,*mid))
        idx=np.vstack((border,np.arange(len(points)*2,len(x)).reshape(-1,len(p)),border+len(points)))
        _,wall=surface(x[idx])
        t=np.vstack((face,face[:,::-1]+len(points),idx.ravel()[wall]))
        self.set('承重与推蹬',x,t,'outsole',True,fields={'tread':grid.astype('i')})
        # Visible split at the welt, flush inner ledge and turned lip.
        angle=np.linspace(0,TAU,320,endpoint=False)
        q=outline(angle,8.,self.side)
        out=unit(np.cross(np.roll(q,-1,0)-np.roll(q,1,0),[0,1,0]))
        welt=[]
        for r,h in [(.5,5.),(1.,5.6),(1.96,6.2),(2.34,6.98),(2.47,8.43),(2.99,8.86),
                    (3.09,9.4),(2.92,10.4),(2.37,11.4),(1.66,11.84),(.14,11.93),(-.52,11.47),(-.61,8.8)]:
            p=q+r*out
            p[:,1]=h+2.86*fade(q[:,2],179.,209.)
            welt.append(p)
        self.set('双层沿条',*surface(np.asarray(welt),True,True),'welt')

    def leather(self, theta, v, blank=False):
        theta,v=np.broadcast_arrays(theta,v)
        u=np.arctan2(np.sin(theta),np.cos(theta))
        s=np.sin(u)
        c=np.cos(u)
        # Split-front tongue rises above the quarter. The thrown-back
        # collar follows the pitch of the calf.
        up=fade(v,134.,180.)
        h=v+up*(-3.8+6.3*c+3.*s+4.6*bell(u,.44)+2.1*np.sin(4*u+.64))
        x=outline(u,h,self.side)
        if blank:return x
        across=self.vector(u,h)
        sign=self.sign
        def crease(a,w,z):
            return z*(bell(a,w)-.46*bell(a-1.46*w,.87*w))
        # Short compressed folds high over the instep and at the back
        # of the heel. Leave the counter, toe and the tongue quiet.
        roll=(crease(v-79.-16.*c+5.9*s,5.8,2.63)
              +crease(v-93.-18.*c-9.*s,6.2,2.07)
              +crease(v-111.-7.1*np.sin(2*u-.1)-10.*s,4.6,1.90)
              +crease(v-129.-13.*np.sin(2*u+sign*.37),6.0,2.28)
              +crease(v-148.-10.*np.cos(3*u-.43),5.9,1.67))
        roll*=.25+.77*fade(np.abs(u),.35,1.16)
        roll+=crease(v-158.-5.*s-5.*c,4.3,1.36)
        fore=bell(u,.99)
        pinch=(crease(v-47.-1.7*s+10.*s*s,1.9,1.27)
              +crease(v-51.+1.2*s+9.*s*s,1.39,.69)
              +crease(v-55.+1.1*s+15.*s*s,2.1,1.03))
        pinch*=fore
        pinch+=.68*crease(v-35.+2.*s+14.*s*s,1.32,.85)*bell(u,.65)
        welt=.48*bell(v-13.,1.77)-.28*bell(v-16.,1.6)
        # Slightly asymmetric pulls from the stitched quarters.
        pleat=(.69*bell(u-.69-.005*(v-125.),.075)
               +.54*bell(u+.79+.003*(v-122.),.095)
               -.6*bell(abs(u)-.97,.072))*fade(v,92.,155.)
        soft=roll+pleat+pinch*1.22+welt
        return x+across*soft[...,None]

    def vector(self,u,h):
        x=outline(u+.002,h,self.side)-outline(u-.002,h,self.side)
        y=outline(u,h+.1,self.side)-outline(u,h-.1,self.side)
        return unit(np.cross(x,y))

    def edge(self,u,v,dist):
        return self.leather(u,v)+self.vector(u,v)*np.asarray(dist)[...,None]

    def upper(self):
        v,theta=np.meshgrid(np.linspace(8.,180.,132),np.arange(184)*(TAU/184),indexing='ij')
        original=outline(theta,v,self.side)
        blank=self.leather(theta,v,True)
        points=self.leather(theta,v)
        x,t=surface(original)
        steps={'S4_踝口':(blank-original).reshape(-1,3),'S4_屈折':(points-blank).reshape(-1,3)}
        self.set('鞋面',x,t,'boot',steps=steps,
                 fields={'last':np.column_stack((theta.ravel(),v.ravel())).astype('f')})
        self.trim()

    def trim(self):
        # Turn in the collar and return the leather down the inside.
        turn=np.arange(224)*TAU/224
        rolled=[]
        for d,h in [(.09,156.),(1.56,155.43),(2.76,155.69),(3.14,156.29),(3.18,157.4),
                    (2.52,160.),(2.12,164.1),(2.62,169.),(3.43,174.),(3.63,178.),
                    (3.27,179.9),(2.41,181.),(.88,181.5),(-.91,181.28),
                    (-2.12,180.42),(-2.75,179.),(-2.67,175.),(-2.05,167.),(-1.61,156.)]:
            rolled.append(self.edge(turn,h,d))
        self.set('反口',*surface(np.array(rolled),True,True),'tongue')
        # Overlapping tongue and boot counter. These pieces are sewn
        # on the last, so the ties around them may sit at different heights.
        u,v=np.meshgrid(np.linspace(-1.,1.,42),np.linspace(0.,1.,77))
        a=u*(.57+.09*np.sin(6*v)-.07*v)
        h=47.+134.4*v+1.9*u*u-4.*u*u*fade(v,.8,.99)
        foot=fade(v,0.,.048)*fade(np.abs(u),1.,.90)
        tip=fade(v,.76,.838)
        tab=self.edge(a,h,1.54*foot-.3+.45*bell(u,.49)+3.63*tip)
        # The counter is lower at the instep, higher over the heel.
        b=np.pi+1.62*u
        y=10.+v*(28.+17.*np.cos(1.67*u)+2.13*np.cos(4.4*u))*fade(abs(u),1.,.74)
        y+=v*2.5
        patch=self.edge(b,y,-.18+1.43*fade(abs(u),1.,.87)*fade(v,1.,.95))
        self.set('软舌与后跟',*group([surface(tab,False),surface(patch,False)]),'tongue')

        folds=[]
        cords=[]
        seams=[]
        for sign in [-1.,1.]:
            lin=np.linspace(0.,1.,108)
            h=49.+129.*lin
            ang=sign*(.46+.035*np.sin(lin*8.)+.09*(1.-lin))
            d=1.51+4.04*fade(lin,.76,.844)
            line=self.edge(ang,h,d)
            start=fade(lin,0.,.052)
            end=fade(lin,1.,.985)
            scale=.21+start*end*.91
            folds.append(wire(line,self.vector(ang,h),2.64*scale,1.17*scale,sides=10,capped=True))
            # The tab is folded over its seam allowance.
            ang+=sign*.09
            seams.append(wire(self.edge(ang,h,d*.53),self.vector(ang,h),.59*scale,sides=8,capped=True))
        # A short arched seam above the toe breaks before joining the welt.
        angle=np.linspace(-1.025,1.025,123)
        h=40.-26.*angle**2+1.53*np.sin(3.*angle)
        d=.49-.65*fade(abs(angle),.88,1.)
        folds.append(wire(self.edge(angle,h,d),self.vector(angle,h),1.12,.62,capped=True))
        # A rolled back seam, with a pair of smaller ridges.
        h=np.linspace(10.,157.,123)
        for dx,wide in [(-.12,.51),(.12,.54),(0.,2.81)]:
            ang=np.pi+.015*np.sin(h*.037)+dx
            d=.42+1.12*fade(h,61.,50.)
            folds.append(wire(self.edge(ang,h,d),self.vector(ang,h),wide,wide*.59,capped=True))
        # Narrow edge stitching across the top of the counter.
        b,h=b[-1],y[-1]-2.84
        seams.append(wire(self.edge(b,h,1.46*fade(abs(u[-1]),.95,.7)),self.vector(b,h),.53,sides=8,capped=True))
        self.set('压脚与后缝',*group(folds),'boot')
        self.set('锁缝',*group(seams),'thong')

        # Broad diagonal crossings. The lower cord wraps behind the leg,
        # the other tucks into a sewn loop at the outside of the collar.
        cuffs=[]
        for h,phase,w in [(73.,.39,6.55),(113.,1.32,7.88),(151.,2.57,6.08)]:
            t=np.linspace(-.89,TAU-.73,204)
            y=h+9.67*np.sin(t+phase)+1.35*np.cos(3.*t-phase)
            d=1.24+1.54*fade(np.cos(t),.54,.94)+2.91*fade(y,151.,161.)
            d*=fade(t,-.89,-.68)*fade(t,TAU-.73,TAU-.99)
            p=self.edge(t,y,d)
            cuffs.append(wire(p,self.vector(t,y),w*(1.+.061*np.sin(4.*t+phase)),1.29,capped=True))
        self.set('绕踝带',*group(cuffs),'boot')
        # The more horizontal a section lies on the toe, the smaller
        # the height interval between the pairs.
        holes=[(49.6,.42),(60.,.47),(70.2,.51),(86.,.50),(105.,.52),(127.,.57),(149.,.49)]
        u=np.linspace(0.,1.,52)
        inlay=[]
        for i,(v,a) in enumerate(holes):
            for sign in [-1.,1.]:
                if i==0 and sign<0:continue
                q,b=holes[max(0,i-1)]
                axis=((b+.029)*(1.-u)-(a+.024)*u)*sign
                lift=fade(u,0.,.118)*fade(u,1.,.881)
                h=q*(1.-u)+v*u-1.29*np.sin(u*np.pi)
                z=2.82+lift*((2.68 if sign<0 else .82)+.17*np.sin(u*np.pi))
                z+=1.63*bell(h-77.,8.)+1.61*bell(h-121.,9.)+1.5*bell(h-150.,7.)
                p=self.edge(axis,h,z)
                out=self.vector(axis,h)
                cords.append(wire(p,out,(1.22+1.31*lift),.87,sides=10,capped=True))
        for h,a in holes:
            for sign in [-1.,1.]:
                t=np.linspace(-1.,1.,25)
                q=sign*(a+.067*np.cos(t*1.58))
                v=h+5.85*t
                z=-.61+(5.31+1.67*bell(h-75.,9.)+1.4*bell(h-119.,7.)
                       +1.86*bell(h-147.,8.))*(1.-t*t)
                inlay.append(wire(self.edge(q,v,z),self.vector(q,v),1.67,1.49,capped=True))
        # Both ends tuck behind the lip.
        for sign in [-1.,1.]:
            q=sign*(.5+.29*u-.22*u*u)
            v=149.+10.*u+3.1*np.sin(np.pi*u)
            d=(3.42+2.31*np.sin(np.pi*u))*fade(u,1.,.69)
            cords.append(wire(self.edge(q,v,d),self.vector(q,v),2.02,.94,capped=True))
        self.set('穿带环',*group(inlay),'tongue')
        self.set('扁革绳',*group(cords),'thong')
        self.stitch()

    def stitch(self):
        chain=[]
        for h,d,pitch in [(159.,3.08,5.1),(178.,3.71,4.9),(9.7,3.16,6.73)]:
            arc=np.linspace(0,TAU,640)
            if h>150:
                def lift(a):return self.edge(a,h,d)
            else:
                def lift(a):
                    p=outline(a,8.,self.side)
                    p+=unit(np.cross(outline(a+.001,8.,self.side)-
                                     outline(a-.001,8.,self.side),[0,1,0]))*d
                    p[:,1]=h+2.86*fade(p[:,2],179.,209.)
                    return p
            dist=np.r_[0.,np.cumsum(np.linalg.norm(np.diff(lift(arc),axis=0),axis=1))]
            count=round(dist[-1]/pitch)
            t=np.linspace(0.,1.,7)
            a=np.interp((np.arange(count)[:,None]+t[None,:]*.7)*dist[-1]/count,dist,arc)
            p=lift(a.ravel()).reshape(count,len(t),3)
            out=self.vector(a,h)
            for v,n in zip(p,out):
                pos=v+n*(.19-.83*(t-.5)**2*4.)[:,None]
                chain.append(wire(pos,n,.36,.27,sides=6))
        self.set('沿条针脚',*group(chain),'stitch')


def boots(press):
    for side in ['Left','Right']:
        maker=Cobbler(press,side)
        maker.sole()
        maker.upper()
