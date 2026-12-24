"""Secondary fold strokes on the five accepted pieces.

Control points are on the original grain chart, not projected on the figure.
Numbers before the path are ridge height, start and end half-widths (mm),
and the side on which the cloth turns under. Folds get broader as they leave
a gathering point. The sleeve sheets have different elbow paths in 05.
"""
from scipy.interpolate import LinearNDInterpolator
from scipy.spatial import cKDTree
import numpy as np

from fibre import unit, norm, bell, fade, field, resample, AXIS, CENTRE, frame

BUNCH = {
# The collar fans left across the sternum, then drops towards the right ribs.
'E1': [
    (7.4, 3.4, 22., -1, [(.077,.005),(.080,.095),(.062,.205),(.053,.357),(.078,.502),(.070,.643)]),
    (4.6, 3.1, 11., 1, [(.196,.007),(.159,.078),(.127,.155),(.153,.218),(.16,.307)]),
    (7.9, 5.1, 26., 1, [(.305,.002),(.285,.081),(.236,.198),(.212,.324),(.212,.427),(.193,.600)]),
    (4.7, 3.5, 12., -1, [(.42,.006),(.401,.066),(.354,.168),(.365,.272),(.349,.4)]),
    (8.6, 4.5, 28., 1, [(.61,.002),(.57,.07),(.538,.157),(.497,.325),(.507,.44),(.546,.57),(.660,.70)]),
    (4.0, 4., 13., 1, [(.745,.002),(.691,.086),(.647,.153),(.672,.235)]),
    (6.1, 5., 19., -1, [(.875,.018),(.868,.091),(.845,.167),(.836,.276),(.816,.37)]),
],
# Under the same pin, go over the shoulder, then open across the blade.
'F1': [
    (4.6, 5.2, 21., -1, [(.07,.003),(.113,.078),(.142,.166),(.115,.272),(.17,.405)]),
    (2.65, 4.5, 14., 1, [(.23,.007),(.296,.065),(.32,.143),(.261,.23)]),
    (6.3, 4.9, 21.2, 1, [(.44,.004),(.498,.062),(.491,.159),(.436,.251),(.386,.342),(.392,.403)]),
    (2.75, 4.0, 16., -1, [(.679,.003),(.725,.076),(.742,.12),(.706,.199),(.637,.29)]),
    (5.0, 4.9, 18., 1, [(.91,.012),(.913,.068),(.927,.118),(.886,.216)]),
],
'F2': [
    (4.6, 6., 15., -1, [(.008,.071),(.24,.178),(.496,.224),(.71,.184),(.91,.081),(.999,.054)]),
    (3.2, 5., 14., 1, [(.23,.33),(.49,.45),(.695,.416),(.83,.353),(.986,.182)]),
],
# Left shoulder: the cap springs from the front and lies over the arm.
'G1': [
    (6.5, 5., 25., 1, [(.032,.003),(.15,.054),(.287,.093),(.447,.082),(.617,.063),(.78,.082)]),
    (7.3, 5., 27., -1, [(.009,.027),(.102,.099),(.237,.145),(.418,.168),(.554,.222),(.631,.271)]),
    (4.1, 5., 19.8, 1, [(.009,.092),(.11,.157),(.207,.192),(.308,.215),(.435,.248),(.548,.325)]),
    (5.4, 3.5, 16., -1, [(.064,.120),(.111,.199),(.23,.268),(.284,.326),(.315,.421)]),
],
'G2': [
    (6.5, 7., 24., 1, [(.173,.003),(.161,.101),(.177,.225),(.133,.306),(.111,.42)]),
    (6.4, 6., 20., -1, [(.348,.003),(.376,.074),(.343,.194),(.294,.25)]),
    (7.6, 4., 21., 1, [(.54,.001),(.57,.119),(.566,.21),(.59,.307),(.594,.422)]),
    (6.3, 6.3, 18., 1, [(.745,.006),(.676,.108),(.671,.228),(.737,.288)]),
]}


def relief(a, points, strokes, hanging=False):
    translate=LinearNDInterpolator(a['grain'],a['flat'])
    snap=cKDTree(a['grain'])
    h=np.zeros(len(points))
    for height, narrow, wide, lean, path in strokes:
        b=translate(path)
        bad=~np.isfinite(b).all(axis=1)
        if np.any(bad):
            b[bad]=a['flat'][snap.query(np.array(path)[bad])[1]]
        guide=resample(b,.65)
        if np.linalg.norm(b[-1]-b[0])<2:raise ValueError("空褶线")
        radius=max(narrow,wide)*2.7
        inside=np.all((points>b.min(0)-radius)&(points<b.max(0)+radius),axis=1)
        ok,d,side,t=field(points[inside],guide,radius)
        width=narrow+(wide-narrow)*(1.-(1.-t)**1.37)
        w=side*lean/width
        # A long, soft bank and a narrow return. The occluded furrow is
        # weaker than the crest so the lining keeps its ease.
        crown=np.exp(-np.square(w*np.where(w>0.,2.14,1.17)))
        return_fold=-.368*bell(w-.68,.35)-.094*bell(w+1.22,.46)
        begin=np.clip(8./len(guide),.037,.16)
        if hanging:
            # A loose fall starts over several widths before cresting. Only
            # the pleats actually held under the brooch can break abruptly.
            length=np.sum(norm(np.diff(guide,axis=0)))
            lead=max(narrow*3.6,height*5.6,wide*1.63)
            begin=np.clip(lead/length,.103,.396)
            crown*=.54+.46*fade(t,0.,begin*.91)
        pressure=fade(t,0.,begin)*fade(t,1.,.662)*(.87+.13*bell(t-.30,.25))
        h[np.flatnonzero(inside)[ok]]+=height*pressure*(crown+return_fold)
    return h


def press(k,x):
    """Turn under the disc in physical space, following the original clasp plane."""
    if k not in ('E1','F1','G1'): return x
    p=(x-CENTRE)@frame(AXIS).T
    r=norm(p[:,:2])
    pressure=fade(r,39.,12.)*fade(p[:,2],-34.,-18.)
    ceiling=(-4.25 if k=='E1' else -10.70 if k=='F1' else -7.3)
    depth=ceiling-.0023*r*r
    d=depth-p[:,2]
    shift=pressure*np.clip(d,-14.,11.)
    return x+shift[:,None]*AXIS


def turn_in(k,x,u):
    s,v=u.T
    offset=np.zeros_like(x)
    if k=='E1':
        take=fade(s,.79,1.)*fade(v,.0,.073)*fade(v,.332,.122)
        offset[:,0]=take*8.
        offset[:,2]=-take*4.
        offset[:,0]-=fade(s,.64,.82)*fade(v,.104,.155)*fade(v,.26,.183)*4.4
    if k=='F1':
        take=fade(v,.0,.064)*fade(v,.212,.06)
        offset[:,1]-=4.*take*fade(s,.55,.0)
    if k=='G1':
        take=fade(s,.29,.0)*fade(v,.0,.147)*fade(v,.39,.197)
        offset[:,0]=take*(-8.+2.*bell(s-.07,.067))
        offset[:,2]=take*(8.+8.3*bell(s-.067,.069))
        offset[:,1]+=3.*take
        # The sleeve cap wraps OVER the back cloth, not through it.
        # Set a single broad seam allowance on the cap and turn the front
        # edge away before the open underarm. Keep the forearm notch free.
        wrap=fade(v,.219,.0)*fade(s,.013,.137)*fade(s,.98,.685)
        offset[:,0]+=wrap*(8.-2.6*fade(s,.16,.73))
        offset[:,1]+=wrap*6.2
        offset[:,2]+=wrap*7.3*(1.-2.*fade(s,.196,.57))
        front=fade(s,.14,.0)*fade(v,.126,.29)*fade(v,.43,.345)
        offset[:,0]+=front*10.
        offset[:,2]+=front*4.8
        back=fade(s,.76,.993)*fade(v,.46,.24)
        offset[:,0]+=back*2.
        offset[:,2]-=back*2.8
    if k=='G2':
        # A shaped turn at each end of the shoulder seam. Keep the open
        # underarm and the length over the bent elbow.
        front=fade(s,.245,.0)*fade(v,.016,.18)*fade(v,.365,.193)
        offset[:,0]+=front*4.4
        offset[:,1]-=front*2.9
        offset[:,2]-=front*16.
        back=fade(v,.164,.0)*fade(s,.57,.9)
        centre=bell(s-.87,.087)
        offset[:,0]+=back*(3.1+2.4*centre)
        offset[:,1]-=back*(4.6+3.4*centre)
        offset[:,2]+=back*(4.-7.2*fade(s,.873,.994))
        offset[:,1]-=2.4*fade(v,.1,.0)*bell(s-.51,.075)
    return x+offset


def gathers(k,a,x,flat,u,n):
    h=relief(a,flat,BUNCH[k])
    if k in ('E1','F1','G1'):
        h*=fade(norm(x-CENTRE),13.,39.)
    return press(k,turn_in(k,x,u)+n*h[:,None])

