"""Personal S4. Tailoring marks are in the cloth, never in an animation track."""
from cut import *
from press import Press
from inlay import Seam
from finishing.sewn import panels
from finishing.section import Section, PressSpace
from finishing.loft import loop, rings, lift, mapping, press_relief
from fibula.fibre import normals, norm, bell, cloud
from scipy.spatial import cKDTree
sys.path.insert(0,str(HERE.parent/'fibula'))
from selvage import turn


def brush(chart, shapes, scale=(1.,1.)):
    # Each path has one firm and one yielding side. Fade at both ends.
    paths = []
    for width,height,knots in shapes:
        knots = [list(p) for p in knots]
        if len(knots[0])==2:
            for i,k in enumerate(knots):
                k.append(0. if i==0 or i==len(knots)-1 else 1.)
        paths.append(dict(width=width,height=height,path=knots))
        paths.append(dict(width=width*1.26,height=-height*.38,
                          path=[[x,y-width*1.20/scale[1],z*.87] for x,y,z in knots]))
    return stroke_field(chart,scale,paths)


def lip(press, k, x, t, cloth, skin, corrections=None, tone=None, high=True, tone0=0):
    for path in rings(t):
        if k=='A1' and np.ptp(x[path,0])>170 and x[path,1].mean()<1000:
            continue    # tucked inside the waist, leave a flat selvedge
        if k=='B1' and x[path,1].min()>990:
            continue    # compressed seam already folded into the belt
        roll = turn(k,x,t,cloth,ring=path,high=high)
        ids = roll['idx']
        press.part(k,'翻口',roll['x'],roll['t'],skin[ids],tone= tone,
                   normal=roll['n'],source=tone0,
                   targets=None if corrections is None else corrections[ids],
                   fields=dict(foot=ids.astype('i'),chart=roll['uv'].astype('f')))


def aperture(x,rim):
    """Distance measured from the cut wrist or neck, on this panel only."""
    return cKDTree(x[rim]).query(x)[0]


def fit_gap(last):
    p,t,j,w = last.fixed('skin',1)
    p *= 1.e3
    hand = [last.actor.joint(name) for name in ('LeftHand','LeftForeArm','LeftForeRoll','LeftArm')]
    arm = (w*np.isin(j,hand)).sum(1)
    area = (p[:,0]>120)&(p[:,1]>740)&(p[:,1]<1095)&(np.abs(p[:,2])<135)
    faces = t[area[t].all(1)]
    inside = faces[arm[faces].mean(1)<.32]
    outside = faces[arm[faces].mean(1)>.68]
    return PressSpace((p,inside),(p,outside),[(830.,1048.),(-103.,84.)],1.4)


def fitting(press, x, factor, active=None, outer=False):
    """Compress just the folded fabric in the measured clearance."""
    low,high = press.space.surfaces(x)
    width = np.maximum(high-low,.5)
    v,y,z = x.T
    near = fade(width,27.,9.)*fade(v,140.,186.)*fade(y,848.,890.)*fade(y,1048.,998.)
    if active is not None:
        near *= active
    dx = low+width*factor-v
    if outer:
        near *= fade(v-high,6.,0.)
        dx = np.maximum(dx,0.)
    else:
        dx = np.minimum(dx,0.)
    shift = np.zeros_like(x)
    shift[:,0] = dx*near
    return shift


def tucked(press,x,trunk,skin,shapes):
    """Regrade the tucked end up the hips. Pull its drivers from the same
    points on the fitted lining as its shape, including the body correctives.
    """
    from scipy.sparse import diags
    lining,faces,bind,correctives=press.blank('skin',1)
    frame_names=('Hips','Spine','Spine1','Spine2','LeftUpLeg','RightUpLeg')
    frame_ids=[press.bundle.joint(name) for name in frame_names]
    trunk_mass=np.asarray(bind[:,frame_ids].sum(1)).ravel()
    fabric=faces[(trunk_mass[faces].mean(1)>.7) &
                 (lining[faces,1].min(1)<1080.) & (lining[faces,1].max(1)>781.)]
    profile=press.seam.profile
    body=Section(lining*.001,fabric,profile.center,np.linspace(.819,1.058,157),
                 steps=228,inner=False,smooth=(.72,.94))
    a,y,r=profile.polar(x*.001)
    lift_weight=trunk*fade(y,1.049,1.005)
    ids=np.flatnonzero(lift_weight>0.)
    # Shorten on the original grain lines and preserve coverage under the
    # wrapped skirt. A fixed vertical shift would cut the seat and carry
    # the thigh rotation into a point now closer to the pelvis.
    rise=.084*fade(y,1.005,.755)*trunk
    row=y+rise
    r0=profile.r(row,a)
    r1=body.r(row,a)+.00158
    ease=np.maximum(0.,r1-r0)*lift_weight
    radius=r+(r0-profile.r(y,a))*trunk+ease
    radius+=fade(y,.823,.779)*trunk*(profile.r(y,a)-r)*.91
    path=profile.xyz(a,row,radius)*1000.
    net=lift(lining,fabric,path[ids])
    blend=lift_weight[ids,None]
    patch=diags(1.-lift_weight)@skin
    place=mapping(ids[:,None],np.ones_like(blend),len(x))
    patch+=place.T @ diags(blend[:,0]) @ net @ bind
    src=net @ correctives.reshape(len(lining),-1)
    shapes[ids]+=blend[:,:,None]*(src.reshape(len(ids),-1,3)-shapes[ids])
    return path-x,patch


def shirt(press):
    x0,t0,skin,shapes = press.blank('A1')
    t,h = loop(t0,len(x0),1,.56)
    x = h @ x0
    skin = h @ skin
    delta = (h @ shapes.reshape(len(x0),-1)).reshape(len(x),-1,3).astype('f')
    normal = normals(x,t)
    heat = cloud(x,t,5.)
    n = heat(normal)
    bend = fade(np.sum(n*normal,axis=1),.61,.965)
    r = list(rings(t))
    cuffs = [i for i in r if np.ptp(x[i,0])<90]
    neck = max(r,key=lambda i:x[i,1].mean())
    if len(cuffs)!=2:raise ValueError('请核对里衫开口')
    neck_dist = aperture(x,neck)
    # Keep the shirt edge fine enough to rest beneath the shoulder and clasp.
    binding = 1.15*bell(neck_dist-1.1,3.1)+.86*bell(neck_dist-8.,4.5)
    binding -= .35*bell(neck_dist-12,2.)
    fold = np.zeros(len(x))
    trunk = np.ones(len(x),bool)
    for patch in panels(x,t,1180.):
        if np.ptp(x[patch,0])<170:
            trunk[patch] = False
    for rim in cuffs:
        wrist = x[rim].mean(0)
        hand = 'Left' if wrist[0]>0 else 'Right'
        elbow = press.last.bones[hand+'ForeArm'][:3,3]*1.e3
        shoulder = press.last.bones[hand+'Arm'][:3,3]*1.e3
        axis = unit(elbow-wrist)
        b = unit(np.cross(axis,shoulder-elbow))
        c = unit(np.cross(axis,b))
        distance = aperture(x,rim)
        active = (~trunk)&(distance<313.)&((x[:,0]-30)*np.sign(wrist[0])>0)
        pos = x[active]-wrist
        a = np.arctan2(pos@b,pos@c)
        d = distance[active]
        u = np.column_stack([a*40.,d])
        binding[active] += 1.35*fade(d,22.,12.)+1.2*bell(d-2.,3.4)+.8*bell(d-15.,2.8)
        # A soft bias-cut wrist. Two short ridges run out across the grain.
        work = brush(u,[
            (6.2,2.65,[(-105,53),(-48,39),(4,32),(39,40),(74,39)]),
            (5.3,1.73,[(-93,63),(-38,58),(6,42),(21,41)]),
            (8.1,2.1,[(-30,55),(10,64),(54,86),(87,104),(116,102)]),
            (7.0,2.45,[(-103,99),(-67,85),(-14,78),(39,104)]),
            (5.2,1.45,[(-99,123),(-78,114),(-44,112),(-27,98)]),
            (10.,2.3,[(-99,200),(-56,203),(-20,196),(12,205),(81,258)]),
            (7.5,3.1,[(-83,242),(-44,234),(-5,228),(37,206),(64,199)]),
            (5.2,2.,[(-43,257),(-13,247),(10,241),(61,235)])])
        work += .94*bell(d-28.+3.*np.sin(a*2.),7.)+1.3*bell(d-79.+12.*np.cos(2.*a),11.)
        # The outer elbow is stretched, the inner bend gathers.
        span = np.minimum(1.,1.06-.45*np.cos(a))
        fold[active] = (1.1+work*span*1.22)*fade(d,275.,211.)*fade(d,7.,17.)
    # Gentle, offset drag from the inner strip into the waist, then silence.
    a = np.arctan2(x[:,0]-34,x[:,2]+15.)
    uv = np.c_[a*145.,x[:,1]]
    paths = [(11.,1.7,[(-222,1212),(-188,1188),(-91,1145),(-32,1130)]),
             (7.1,1.95,[(-241,1180),(-177,1151),(-126,1144),(-27,1113)]),
             (9.,1.75,[(28,1140),(83,1156),(140,1153),(241,1196)]),
             (8.,2.35,[(-405,1143),(-338,1159),(-303,1217),(-309,1279)]),
             (14.,2.45,[(361,1113),(322,1161),(303,1194),(251,1238)]),
             (8.5,1.6,[(-26,1370),(21,1336),(46,1318),(109,1294)])]
    fold[trunk] += (brush(uv,paths)*fade(x[:,1],1100.,1137.))[trunk]
    # Cloth may rise off the arm, but the sculpt must not cut into its wearer.
    fold = np.maximum(fold,0.)*bend
    margin = heat(n*fold[:,None])
    tucked_edge,skin=tucked(press,x,trunk,skin,delta)
    inset = fitting(press,x+margin,.835,~trunk,True)+fitting(press,x+tucked_edge,.17,trunk)
    tuck=tucked_edge
    bound,sleeve,cut = press_relief(x+tuck,t,[n*binding[:,None],margin,inset])
    press.part('A1','贴袖',x,t,skin,steps={'S4_缘':bound,'S4_肘腕':sleeve,'S4_缝份':cut,
                                       'S4_入裙':tuck},targets=delta)
    done=x+bound+sleeve+cut+tuck
    lip(press,'A1',done,t,x,skin,delta)
    floor=np.min(done[trunk,1])*.001
    press.casing=Section(done*.001,t[trunk[t].all(1)],press.seam.profile.center,
                         np.linspace(max(.855,floor+.015),1.054,123),steps=202,
                         inner=False,smooth=(.71,.72))


def under(press):
    press.space = fit_gap(press.last)
    press.seam = Seam(press.last,read(HERE/'seam.json'))
    p,t = press.last.fabric('B1')
    press.pleat = Section(p,t,press.seam.profile.center,np.linspace(.78,1.05,76),
                          steps=212,smooth=(.62,.83))


def hip(press,x):
    profile = press.seam.profile
    a,y,r = profile.polar(x*.001)
    ease = fade(y,.78,.867)*fade(y,1.007,.964)
    dist = press.pleat.r(y,a)-profile.r(y,a)
    extra = np.maximum(0.,.0048-dist)*ease
    return (profile.xyz(a,y,r+extra)-x*.001)*1000.


def dart(press,key,x):
    """Turn the seam allowances away from the central, pressed stay.
    The two fabrics turn together at the side. The outer ply also rolls
    out along the lower edge, above the first free pleats.
    """
    card=press.seam.spec['side']
    if key not in card['order']:
        return np.zeros_like(x)
    a,y,r=press.seam.profile.polar(x*.001)
    bearing=np.degrees(a)-card['azimuth']
    side=np.abs((bearing+180.)%360.-180.)
    edge,release=card['spread']
    across=(side-edge)*np.pi/180.*r*1000.
    bottom=card['floor'][1]+card['rise']*np.minimum(1.,(side/release)**2)
    depth=y*1000.-bottom
    inner=fade(across,-10.,-42.)*fade(depth,6.,42.)*fade(y,.987,.944)
    around=bell(across-3.,24.)*fade(depth,-27.,12.)*fade(y,1.014,.98)
    lower=bell(depth-3.,18.)*fade(across,24.,-4.)
    rim=1.64*around-.65*inner
    if key=='C1':
        rim+=.79*around+1.87*lower-.85*inner
    return np.column_stack((np.sin(a)*rim,np.zeros_like(rim),np.cos(a)*rim))


def wraps(press):
    for i,k in enumerate(('D1','D2','D3')):
        x0,t0,skin,_ = press.blank(k)
        t,h = loop(t0,len(x0),2,.74)
        x = h @ x0
        skin = h @ skin
        v = cloud(x,t,2.9)(normals(x,t))
        rim = next(rings(t))
        d = aperture(x,rim)
        a = np.arctan2(x[:,0]-36.,x[:,2]+12.)
        y = x[:,1]
        u = a*126.
        edge = .69*bell(d-1.,1.7)+.25*bell(d-4.8,2.)-.33*bell(d-7.,1.42)
        edge += .34*bell(d-12.7,3.)
        # Three different tensions. Do not emboss a stamp round the belt.
        marks = [
         [(6.,1.03,[(-296,1101),(-207,1091),(-93,1092),(50,1074),(178,1080)]),
          (4.8,.84,[(-276,1056),(-170,1071),(-62,1063),(-16,1059)]),
          (8.,1.4,[(44,1095),(175,1091),(219,1097),(347,1079)])],
         [(6.9,1.36,[(-310,1065),(-207,1087),(-62,1083),(97,1061),(201,1030)]),
          (4.2,1.3,[(-222,1100),(-152,1098),(-74,1090),(12,1083)]),
          (5.8,.93,[(-172,1074),(-32,1068),(97,1043),(161,1039)]),
          (5.7,1.19,[(207,1049),(264,1053),(308,1041),(380,1039)])],
         [(5.2,1.5,[(-94,1042),(-8,1057),(86,1079),(168,1087),(240,1116)]),
          (4.,.86,[(-181,1038),(-102,1044),(-47,1041),(19,1055),(49,1054)]),
          (5.4,1.15,[(-93,1062),(2,1075),(52,1080),(116,1095),(187,1107)]),
          (6.4,1.06,[(69,1061),(129,1072),(179,1085),(264,1083),(313,1066)]),
          (5.1,1.05,[(-380,1059),(-273,1063),(-212,1052),(-119,1058)])]]
        slip = brush(np.c_[u,y],marks[i])*fade(d,1.5,5.)
        pinch = (.37*np.sin(2.*a+.16*y+i)+.16*np.sin(4.*a-.31*y+1.1*i))*fade(d,2.,7.)
        drape = (.78*slip+pinch)*(.62+.38*fade(y,1125.,1113.))
        focus = fade(y,1091.,1126.)
        ends = fade(y,1048.,1020.)
        inward = np.column_stack((np.sin(a),np.zeros_like(a),np.cos(a)))
        shift = -inward*(focus*1.15+ends*4.15)[:,None]
        tuck,border,steps = press_relief(x,t,[shift,v*edge[:,None],v*drape[:,None]*1.27])
        press.part(k,'缠带',x,t,skin,steps={'S4_收口':tuck,'S4_反折':border,'S4_斜收':steps})
        lip(press,k,x+tuck+border+steps,t,x,skin)


def blue(press):
    x0,t0,skin,_ = press.blank('B1')
    t,h = loop(t0,len(x0),1,.78)
    x = h @ x0
    skin = h @ skin
    allowance = hip(press,x)
    allowance += fitting(press,x+allowance,.371)
    allowance *= (1.-press.seam.fitted('B1',x*.001))[:,None]
    a,levels,r=press.casing.polar((x+allowance)*.001)
    needed=press.casing.r(levels,a)+.00235-r
    extra=np.maximum(0.,needed)*fade(levels,.841,.875)*fade(levels,1.04,1.009)
    allowance=press.casing.xyz(a,levels,r+extra)*1000.-x
    face = x+allowance
    n = cloud(face,t,4.75)(normals(face,t))
    bottom = min(rings(t),key=lambda r:x[r,1].mean())
    d = aperture(x,bottom)
    a = np.arctan2(x[:,0]-(.034*x[:,1]),x[:,2]+49.)
    y = x[:,1]
    # Secondary valleys hang off selected fold shoulders. Retain broad
    # quiet fields and let the lower edge follow the varying fold depth.
    wave = np.zeros_like(y)
    for pos,base,width,ridge,lean,start,finish in [
        (-2.77,1.1,11,3.,-.041,832,135),(-2.16,3.2,9,2.7,.089,701,173),
        (-1.66,4.,10,2.4,.07,742,121),(-1.17,1.6,11,3.8,-.03,656,174),
        (-.93,2.9,9,3.,.035,817,110),(-.48,.52,12,4.,-.097,731,128),
        (-.26,1.3,9,2.75,-.044,576,87),(-.01,2.4,8,3.6,.045,799,106),
        (.37,.43,10,3.4,-.073,808,105),(.61,1.,8,2.4,-.081,519,102),
        (.92,4.,10,3.,.157,840,134),(1.25,1.8,10,3.,-.127,708,155),
        (1.49,0.,8.,3.5,.044,630,147),(1.99,3.7,12,3.65,.24,831,176),
        (2.27,5.,10,2.44,-.035,648,154),(2.85,1.,9,3.45,.063,708,115)]:
        z = (y-finish)/(start-finish)
        bend = (a-pos+lean*z+.017*np.cos(base+y*.009))*182.
        fadeout = fade(z,1.,.46)*fade(z,-.115,.32)
        wave += (bell(bend,width)-.667*bell(bend+1.5*width,width*.9))*ridge*fadeout
    close = .74*bell(d-2.,2.9)-.53*bell(d-8.,3.7)+.58*bell(d-15.,5.)
    drift = (1.35*np.sin(17.*a+2.)+1.12*np.cos(29.*a+.9))*fade(d,62.,0.)
    roll = n*close[:,None]
    roll[:,1] += drift
    turn=dart(press,'B1',face)
    tuck,pleat,edge,seam = press_relief(x,t,[allowance,n*wave[:,None]*1.55,roll*1.32,turn])
    press.part('B1','内裙',x,t,skin,steps={'S4_围量':tuck,'S4_分褶':pleat,'S4_挽边':edge,'S4_省缝':seam})
    lip(press,'B1',x+tuck+pleat+edge+seam,t,x,skin)


def inner(press):
    under(press)
    shirt(press)
    wraps(press)
    blue(press)
