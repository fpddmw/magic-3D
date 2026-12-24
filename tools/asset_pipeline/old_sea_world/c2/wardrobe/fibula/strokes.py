"""Lay short planes of cool scumble, linen and ochre along the cut cloth.

The guide positions belong to the underlying S3 paper. A stroke can travel
either with a wrinkle or across a quiet panel, never between two islands.
Lengths and widths below are mm. The scatter is fixed in the cutting room.
"""
import ctypes as ct
import numpy as np
from scipy.interpolate import LinearNDInterpolator
from scipy.spatial import cKDTree

from fibre import resample, norm, unit
from weft import FALL
from tension import BUNCH

# Accent paths beyond the main folds. (Pigment, width, guide in grain space)
# 0 flake white, 1 straw, 2 lavender, 3 unbleached thread
SCUMBLE={
'E1':[
 (0,6,[(.11,.13),(.084,.30),(.118,.386),(.095,.485)]),
 (1,9,[(.24,.24),(.27,.37),(.233,.518),(.184,.639)]),
 (0,5,[(.33,.17),(.31,.303),(.383,.438)]),
 (2,12,[(.395,.25),(.396,.389),(.48,.53),(.488,.601)]),
 (0,11,[(.63,.195),(.532,.34),(.571,.477),(.619,.54),(.731,.56)]),
 (2,9,[(.52,.523),(.615,.61),(.716,.729)]),
 (1,7,[(.071,.478),(.061,.613),(.132,.746)]),
 (2,8,[(.738,.338),(.683,.363),(.65,.487),(.70,.55)]),
 (0,9,[(.94,.334),(.956,.431),(.893,.676),(.921,.818)]),
 (0,5,[(.282,.408),(.265,.511),(.345,.619),(.50,.696)])],
'F1':[
 (1,7,[(.93,.43),(.954,.646),(.94,.774),(.96,.879)]),
 (0,11,[(.771,.37),(.742,.512),(.621,.682),(.583,.854)]),
 (2,15,[(.405,.454),(.468,.528),(.45,.587),(.31,.684),(.3,.726)]),
 (1,7,[(.19,.266),(.083,.50),(.19,.62)]),
 (0,12,[(.193,.504),(.22,.686),(.265,.799),(.396,.87)]),
 (2,8,[(.838,.643),(.665,.76),(.711,.925)]),
 (0,5,[(.482,.761),(.456,.851),(.51,.899),(.465,.986)])],
'F2':[
 (2,9,[(.019,.218),(.36,.508),(.633,.58),(.904,.36)]),
 (0,7,[(.966,.461),(.788,.73),(.664,.785),(.20,.614)])],
'G1':[
 (1,5,[(.162,.217),(.184,.374),(.163,.445)]),
 (2,11,[(.413,.257),(.384,.343),(.322,.418),(.329,.561)]),
 (0,9,[(.643,.25),(.616,.36),(.638,.435),(.631,.543)]),
 (2,9,[(.05,.708),(.194,.655),(.378,.606),(.455,.56)]),
 (0,6,[(.108,.824),(.214,.725),(.368,.641),(.527,.603)]),
 (1,8,[(.535,.502),(.476,.689),(.433,.801),(.424,.945)]),
 (0,12,[(.78,.319),(.733,.409),(.751,.49),(.734,.686),(.78,.86)]),
 (0,7,[(.452,.705),(.432,.769),(.486,.841),(.471,.956)]),
 (2,11,[(.72,.669),(.735,.84),(.805,.992)])],
'G2':[
 (0,9,[(.44,.185),(.324,.26),(.263,.421),(.244,.57)]),
 (2,9,[(.853,.172),(.79,.288),(.616,.375),(.54,.562)]),
 (1,7,[(.289,.194),(.236,.354),(.077,.484)]),
 (0,5,[(.038,.827),(.29,.68),(.507,.558)]),
 (2,13,[(.153,.716),(.189,.794),(.145,.86),(.166,.95)]),
 (0,12,[(.509,.606),(.524,.733),(.587,.84),(.56,.98)]),
 (1,8,[(.675,.45),(.627,.599),(.637,.765),(.733,.942)]),
 (0,6,[(.744,.632),(.786,.779),(.721,.978)])],
}


def brushes(k,d,uv):
    # Keep the same mark with an edited high-res fold if its chart is intact.
    # Coordinates below are physical flat coordinates with the island offset.
    sample=np.arange(len(uv))[::11]
    interp=LinearNDInterpolator(d['grain'][sample],uv[sample])
    snap=cKDTree(d['grain'])
    rng=np.random.default_rng(6025+list(SCUMBLE).index(k))
    def path(points):
        q=interp(points)
        m=~np.isfinite(q).all(1)
        if np.any(m):q[m]=uv[snap.query(np.asarray(points)[m])[1]]
        return resample(q,2.8)
    def broad(q,slot,width,power):
        # A stroke is one long tapered blade or a group of staggered shorter
        # ones. Each brush keeps a common lay and a different amount of paint.
        i=0
        while i<len(q)-4:
            j=min(i+rng.integers(8,27),len(q)-1)
            if norm(q[j]-q[i])>=6:
                yield (*q[i],*q[(i+j)//2],*q[j],width*float(rng.uniform(.74,1.22)),
                       slot,power*float(rng.uniform(.53,1.0)),rng.uniform(-11.,15.))
            i=j-rng.integers(0,3)
    for pigment,width,line in SCUMBLE[k]:
        q=path(line)
        yield from broad(q,pigment,width*1.21,.78)
        tangent=unit(np.gradient(q,axis=0))
        across=tangent[:,[1,0]]*[1.,-1.]
        yield from broad(q+across*width*.45,0,2.16,.89)
        # A few dry slivers run off the outer edge of the loaded brush.
        trail=q-across*width*.28
        yield from broad(trail,3,1.46,.45)
        for i in range(1,len(q)-4,5):
            p=q[i]+across[i]*width*rng.uniform(-1.5,1.5)
            b=p+tangent[i]*rng.uniform(3.,19.)+across[i]*rng.uniform(-6.,2.)
            yield (*p,*((p+b)*.5+across[i]*.50),*b,rng.uniform(.9,2.8),
                   0,.98,rng.uniform(-13.,15.))
    for i,(_,narrow,wide,side,line) in enumerate(FALL[k]+BUNCH[k]):
        q=path(line)
        s=np.linspace(0.,1.,len(q))
        tangent=unit(np.gradient(q,axis=0))
        across=tangent[:,[1,0]]*[side,-side]
        span=(narrow*(1.-s)+wide*s)[:,None]
        for pigment,offset,width,power in [(2,-.55,8.,.55),(0,-.14,4.7,.74),
                                          (0,.04,1.7,.96),(3,.65,2.1,.62),
                                          (1,.84,4.2,.39)]:
            brush=q+across*(span*offset+np.sin(s[:,None]*8.+i)*.80)
            if pigment in (1,3) and i%2:continue
            yield from broad(brush[1:-1],pigment,width,power)


def apply(lib,k,d,local,mm,cover,plates,pointer):
    h,w=cover.shape
    b=np.ascontiguousarray(list(brushes(k,d,local*mm)),dtype='f')
    lib.scumble.argtypes=[ct.c_int]*3+[ct.c_float]+[ct.c_void_p]*6
    lib.scumble.restype=None
    ink=np.zeros((h,w,3),'u1')
    lib.scumble(w,h,len(b),mm,*pointer(b,cover,plates['Mask'],plates['Ground'],plates['Woven'],ink))
    plates['Brushwork']=ink

