"""Three cycles for judging the silhouette in motion. Actual joint space
keys, not facial poses or a locomotion controller. Inputs are in Blender's
right-handed metre frame (forward is -Y)."""
from math import sin, cos, radians, sqrt, pi
import bpy
from mathutils import Quaternion as Q, Matrix
from atelier import (X,Y,Z,V, SIDES, TAU, bell, satin, mix, path)
from binding import ROOT, LEVELS, SECTIONS, SIDE, panel, layout

REST={name:p for name,(_,p) in layout().items()}
CYCLE=1.036
CLIPS={'Still':144, 'Stride':34, 'Lift':126}
FPS=30

def turn(x=0,y=0,z=0):
    return Q(Z,radians(z)) @ Q(Y,radians(y)) @ Q(X,radians(x))

def ease(t,start,end):
    return satin((t-start)/(end-start))

def solve(a,b,c,start,end,pole):
    """Bend the two links towards a pole, preserving both rest lengths."""
    ab,bc=b-a,c-b
    l,r=ab.length,bc.length
    aim=(end-start).normalized()
    length=min(l+r-.0001,max(abs(l-r)+.0001,(end-start).length))
    cut=(length*length+l*l-r*r)/(2*length)
    off=sqrt(max(0,l*l-cut*cut))
    q=(pole-aim*pole.dot(aim)).normalized()
    center=start+aim*cut+q*off
    tip=start+aim*length
    return (center,tip,ab.rotation_difference(center-start),bc.rotation_difference(tip-center))

def toe(s,t):
    # During stance the heel and then the forefoot are anchors. The preview
    # travels CYCLE metres per stride. Only the swing foot advances in space.
    dwell=.612
    def plantar(phase):
        angle=-12.5*(1-ease(phase,0,.115))+24*ease(phase,.421,dwell)
        q=turn(angle)
        pivot=V((0,.057,-.083)) if angle<0 else V((0,-.176,-.079))
        delta=pivot-q@pivot
        return V((.054*s,(phase-.258)*CYCLE+delta.y,.083+delta.z)),q
    if t<=dwell:
        return plantar(t)
    a,_=plantar(dwell)
    b,_=plantar(0)
    u=(t-dwell)/(1-dwell)
    contact=(1-dwell)*CYCLE
    p=mix(a,b,satin(u))+Y*(contact*u*(1-u)*(1-2*u))
    p.x+=s*.013*sin(pi*u)**2
    p.z+=.043*sin(pi*u)**2-.005*bell(u-.86,.134)*sin(pi*u)
    angle=24+7.6*ease(u,.0,.22)-44.1*ease(u,.21,.88)
    return p,turn(angle,0,-s*1.8*sin(pi*u)**2)

def plant(s,clip):
    p=REST[SIDE[s]+'Foot'].copy()
    p.x+=s*.009
    p.y+=s*.058
    return p,turn(0,0,s*4)

class Study:
    def __init__(self,clip,t):
        self.clip=clip
        self.t=t
        self.phase=t*TAU
        self.walk=clip=='Stride'
        self.lift=(ease(t,.101,.44)-ease(t,.60,.932)) if clip=='Lift' else 0.
        self.windup=(ease(t,.002,.146)-ease(t,.146,.329)) if clip=='Lift' else 0.
        self.breath=0 if self.walk else .5-.5*cos(self.phase)
        self.joints={}
        self.torso()
        self.legs()
        self.arms()
        self.silk()
        self.locks()
    def put(self,name,p,q):
        self.joints[name]=(p,q)
    def attach(self,name,parent,q=None,offset=None):
        p,rot=self.joints[parent]
        rest=p+rot@(REST[name]-REST[parent])
        if offset is not None:
            rest+=offset
        self.put(name,rest,q if q is not None else rot)
    def torso(self):
        a=self.phase
        if self.walk:
            side=-sin(a-.085)
            hip=V((.021*side,-.006*sin(2*a-.34),.904-.013*cos(2*a-.51)))
            hips=turn(-1.6+1.04*sin(2*a),-3.26*side,6.6*cos(a+.03))
            spine=turn(1.4,-1.17*side,1.6*cos(a-.37))
            chest=turn(-.36+.68*sin(2*a-.88),2.32*side,-4.87*cos(a-.25))
            neck=turn(-.4,1.43*side,-1.8*cos(a-.6))
            head=turn(-1.67+.65*sin(2*a-1.36),.52*side,1.25*cos(a-.78))
        else:
            l,b,w=self.lift,self.breath,self.windup
            hip=V((.021+ .007*sin(a)-.032*l-.006*w,.005+.012*w-.013*l,
                   .924+.001*b-.011*w-.006*l))
            hips=turn(-1,-2.1+1.81*l,4.1-4.36*l)
            spine=turn(-.15+1.11*w,1.6-2*l,-.76+3.2*l)
            chest=turn(.5-1.6*b+3.2*w-1.17*l,1+1.32*l,-3.65+10*l+.6*sin(a))
            neck=turn(-1-.1*b,1.87-1.33*l,1.6+6*l)
            head=turn(-1.4+.56*sin(a)-3.6*l+.91*w,1.78+1.18*b-2.86*l,
                      4.2+1.67*sin(a-.54)+6.5*l)
        self.put(ROOT,hip,hips)
        self.attach('Spine',ROOT,spine)
        self.attach('Chest','Spine',chest,Z*.003*self.breath)
        self.attach('Neck','Chest',neck)
        self.attach('Head','Neck',head)
    def legs(self):
        for s,_ in SIDES:
            side=SIDE[s]
            h,k,f=[side+n for n in ('UpperLeg','LowerLeg','Foot')]
            foot,rot=toe(s,(self.t+(.5 if s>0 else 0))%1) if self.walk else plant(s,self.clip)
            origin,hip=self.joints[ROOT]
            start=origin+hip@(REST[h]-REST[ROOT])
            pole=V((s*(.13 if self.walk else .23),-1,0))
            knee,tip,u,v=solve(REST[h],REST[k],REST[f],start,foot,pole)
            self.put(h,start,u)
            self.put(k,knee,v)
            self.put(f,tip,rot)
    def arms(self):
        a=self.phase
        l,w=self.lift,self.windup
        for s,_ in SIDES:
            side=SIDE[s]
            shoulder=side+'Shoulder'
            f,g,h=[side+n for n in ('UpperArm','LowerArm','Hand')]
            q=self.joints['Chest'][1]
            self.attach(shoulder,'Chest',q@turn(0,s*(3.48 if s>0 else 1.6),0))
            surge=sin(a-.73) if self.walk else 0
            offset=V((s*.003, .008*s*surge, .005*surge*s))
            if s<0:
                offset+=V((-.009,-.024,.047))*l
            self.attach(f,shoulder,q,offset)
            shoulder_pt=self.joints[f][0]
            if s<0:
                # One rigid grip. At rest the small rotations pivot on the
                # grounded ferrule. For the step the whole staff leaves it.
                if self.walk:
                    qr=turn(15.8+4.6*cos(a-.47),-1.7-1.68*sin(a),-2.6*cos(a))
                    target=V((-.298-.024*sin(a-.8),-.277+.052*cos(a-.45),
                              1.211-.012*cos(2*a-.85)+.014*sin(a-.37)))
                else:
                    qr=turn(.56*sin(a)+21*l-1.22*w,-1.41*l+.38*sin(a),-4*l)
                    target=V((-.287,-.295,0))+qr@(Z*1.186)
                    target+=V((-.061,.28,.265))*l+V((.013,.011,.007))*w
                goal=target-qr@(REST['StaffGrip']-REST[h])
                elbow,tip,u,v=solve(REST[f],REST[g],REST[h],shoulder_pt,goal,
                                     V((-.226-.45*l,.47+.51*l,-1)))
                self.put(f,shoulder_pt,u)
                self.put(g,elbow,v)
                self.put(h,tip,qr)
                self.attach('StaffGrip',h)
            else:
                if self.walk:
                    # Upper arm and forearm follow each other a fraction
                    # apart. The hand opens the silhouette at each passing.
                    u=turn(-13.3*cos(a-.16),-2.16-1.7*sin(a),-3)
                    v=turn(-16.9*cos(a-.44)-2.84,-1.4-1.76*cos(a+.84),-2)
                    palm=turn(-14.1*cos(a-.62)-2.36,-.8,2.64*sin(a-.75))
                else:
                    u=turn(-2.4*self.breath-21*l+4*w,-2.81-13*l,-3.1*l)
                    v=turn(-2-2*self.breath-48*l,-1.65-5*l,-26*l)
                    palm=turn(-1.6-57*l,1.47+14*l,-44*l)
                self.put(f,shoulder_pt,u)
                self.attach(g,f,v)
                self.attach(h,g,palm)
            # Follow the support point, letting the long hanging edge trail.
            p,arm=self.joints[g]
            delay=.033*sin(a-.94)*s if self.walk else -.038*l
            root=REST[side+'Bell']-REST[g]
            pivot=V((root.x,.091 if s<0 else .043,0))
            q=turn((5.6*sin(a-1.1)*s if self.walk else -6*l),-2*s,0)
            self.put(side+'Bell',p+arm@pivot+q@(root-pivot)+Y*delay,q)

    def silk(self):
        hip,rotation=self.joints[ROOT]
        a=self.phase
        def center(s,kind):
            name=SIDE[s]+kind
            return self.joints[name][0]-REST[name]
        for j,level in enumerate(LEVELS):
            feet={}
            for s,_ in SIDES:
                knee=center(s,'LowerLeg')
                leg=center(s,'UpperLeg')
                foot=center(s,'Foot')
                feet[s]=[mix(leg,knee,.46),knee,mix(knee,foot,.809)][j]
            for i in range(SECTIONS):
                key=panel(i,j)
                p=REST[key]
                angle=i*TAU/SECTIONS
                x,y=sin(angle),cos(angle)
                carried=hip+rotation@(p-REST[ROOT])
                # At the front follow the advancing knee. At the back allow
                # room for the trailing shin. Ease into the adjoining gore on
                # either side instead of shearing down the centre of the hem.
                right,left=feet[-1],feet[1]
                mid=(right+left)*.5
                dif=(left-right)*.5
                near=mid+dif*(2*ease(x,-.7,.7)-1)
                far=mid.y-sqrt(dif.y**2+.0003)*(1 if y>=0 else -1)
                weight=ease(abs(y),.1,.86)
                follow=mix(near.y,far,weight)
                drape=mix(hip-REST[ROOT],near,[.25,.42,.61][j])
                shift=V((drape.x*.58,follow*(.91 if self.walk else .61),
                         (hip.z-REST[ROOT].z)*.93))
                if self.walk:
                    wave=a-.46-.42*j
                    shift.z+=abs(follow)*(.144+.071*j)+.009*j*sin(2*wave+x*2)
                    shift.x+=.013*j*sin(wave+.74*y)
                    shift.y+=.015*j*(.51+.49*cos(3*angle))*cos(wave+x)
                    shift+=V((x,-y,0))*.007*j*sin(wave+angle*4)
                else:
                    shift.x+=.004*j*sin(a-.4*j)-.011*j*self.lift
                    shift.y+=.0027*j*sin(a-.46*j+2*x)
                k=(.74,.93,1)[j]
                q=rotation.slerp(Q(),k)
                self.put(key,mix(carried,p+shift,k),q)
    def locks(self):
        a=self.phase
        for sign,key in [(-1,'LockFront'),(1,'LockBack')]:
            p,q=self.joints['Chest']
            root=p+q@(REST[key]-REST['Chest'])
            if self.walk:
                follow=turn(3.3*sin(a+.38*sign)+1.7*sin(2*a-.74),-5.1*sin(a-1),2*sin(a))
                root+=Y*sign*.006
            else:
                follow=turn(1.7*sin(a-.8)-1.5*self.lift,1.67*cos(a)+2.6*self.lift)
            self.put(key,root,q@follow)

def clips(scene,rig):
    """Convert the rest-space solutions into local FK keys. Local bone +Y
    points up in Blender. The glTF Y-up conversion leaves a vertical grip."""
    scene.render.fps=FPS
    layout_order=layout()
    local={b.name:b.matrix_local.copy() for b in rig.data.bones}
    rel={}
    for name,(parent,_) in layout_order.items():
        basis=local[name] if not parent else local[parent].inverted()@local[name]
        rel[name]=basis.inverted()
    anim=rig.animation_data_create()
    for name,frames in CLIPS.items():
        act=bpy.data.actions.new(name)
        act.use_fake_user=True
        anim.action=act
        prior={}
        for index in range(frames+1):
            pose=Study(name,index/frames)
            world={}
            for key,(parent,_) in layout_order.items():
                p,q=pose.joints[key]
                m=(q@local[key].to_quaternion()).to_matrix().to_4x4()
                m.translation=p
                world[key]=m
                basis=rel[key]@(world[parent].inverted()@m if parent else m)
                bone=rig.pose.bones[key]
                bone.location=basis.translation
                rot=basis.to_quaternion()
                if key in prior and prior[key].dot(rot)<0:
                    rot.negate()
                prior[key]=rot
                bone.rotation_quaternion=rot
                bone.keyframe_insert('location',frame=index+1,group=key)
                bone.keyframe_insert('rotation_quaternion',frame=index+1,group=key)
        for fc in act.fcurves:
            for k in fc.keyframe_points:
                k.interpolation='LINEAR'
    anim.action=bpy.data.actions['Still']
    scene.frame_start=1
    scene.frame_end=CLIPS['Still']+1
    scene.frame_set(1)

