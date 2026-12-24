"""Old Sea / C1. Authored section cage with orbital, alar and perioral insets.
The drawing origin lies on the eye line in the coronal plane of the ears.
Sections below the cheek turn under the mandible, then flare into the bust.
Each side of the control cage is joined on the sagittal plane before subdivision.
"""
from math import pi, cos, sin, sqrt
from sculpt import V, Cage, bell, grad, mix, satin

# Equal vertex counts keep the brow, temple, zygomatic arch and mandibular
# planes individually editable. Widths contract around the tip of the nose.
FORE = [0,3,6,9,13,17,21,26,32,38,44,50,55,59,63,66,68]
BASE = [0,3,6,9,12,15,18,22,27,33,40,46,51,56,60,63,65]
LOW = [0,4,8,12,16,20,24,28,32,37,42,47,51,54,57,59,60]
NAPE = 12


def sculpt():
    head = Cage()
    rows = {}
    def row(key, x, y, z, back, height, bulge=0.):
        assert len(x) == len(y) == 17, key
        if isinstance(z,(float,int)):
            z=[z]*17
        if len(z) != 17:
            z=[grad(i,z) for i in range(17)]
        line = [V(a) for a in zip(x,y,z)]
        # Mastoid, occiput and rear neckline. The front half turns gently
        # around the ear, with extra width over the parietal bone.
        for j in range(1,NAPE+1):
            a = .5*pi*j/NAPE
            s = sin(a)
            line.append(V(((x[-1]+bulge*s)*cos(a),mix(y[-1],back,s),
                           mix(z[-1],height,s*s))))
        rows[key] = line

    # Crown and forehead.
    for z, w, f, rear, turn, zh, rise in [
        (112, 9, -2,-26,-14,112,0), (110,22,13,-41,-14,110,0),
        (104,37,34,-60,-11,104,0), (94,50,55,-77,-6,94,0),
        (81,59,70,-90,0,81,1), (67,64,79.6,-99,6,67,3),
        (54,66.6,84,-104,10,54,4), (42,67.9,85.5,-106,13,42,5),
        (32,68,85.4,-107,15,32,6)]:
        # Round skull with a broader frontal plane as it descends.
        t = satin((106-z)/65)
        ax = [0,.05,.1,.152,.21,.27,.337,.409,.495,.58,.66,.74,.82,.884,.942,.984,1]
        dep = [1,.999,.998,.995,.990,.982,.970,.952,.926,.89,.84,.768,.664,.53,.365,.18,0]
        a=[mix(v,u/68,t) for v,u in zip(ax,FORE)]
        row(z,[w*u for u in a],
            [mix(turn, f, mix(sqrt(max(0,1-u*u)), d,t)) for u,d in zip(a,dep)],
            z, rear, zh, rise)
    # Eyebrow and forehead. The midface cutout between cols 3 and 12
    # is filled by complete loops wrapping both the tarsus and lid folds.
    row(25,FORE,[86,85.9,85.7,85.4,85,84.4,83.6,82.5,81,78.7,75,69.3,62.1,53.5,42.8,30.3,16],
        [(0,25),(3,25),(7,27),(9,27),(13,25)],-107,25,7)
    row(20,FORE,[87.1,87,86.6,86,85.5,84.7,83.7,82.7,81.5,79.5,76,70,62.4,53.8,42.8,30.3,16],
        [(0,20),(3,19),(7,21),(9,22),(12,20),(16,19)],-107,19,7)
    row(14,FORE,[87.3,86.6,86.1,85.1,0,0,0,0,0,0,0,0,62.6,54,43,30.4,16],14,-106,14,7)
    row(8,FORE,[86,85,83.7,82.2,0,0,0,0,0,0,0,0,62,53.8,43,30.3,16],8,-105,8,7)
    row(1,FORE,[86.4,85.2,82,79.7,0,0,0,0,0,0,0,0,62.2,54.1,43,30.2,16],1,-104,1,7)
    row(-6,FORE,[89.3,87.9,83.7,79.9,0,0,0,0,0,0,0,0,64,55.4,44,30.3,16],-6,-102,-6,6)
    row(-13,FORE,[93,91.8,87.5,81.5,0,0,0,0,0,0,0,0,66,58,46.9,31,16],-13,-100,-13,5)
    row(-20,FORE,[97.3,96,91.1,84.9,80.1,78.4,78.6,79.3,79.9,79,76.6,73.2,68,60,48.8,32.2,16],
        [(0,-20),(3,-20),(6,-19),(9,-20),(12,-19),(16,-20)],-97,-20,4)
    # Nose base and malar mound. Z bends around the nostril rim below.
    row(-25,FORE,[101,100,94.4,87.4,81,79,79.6,80.2,80.7,79.9,77.4,73.9,68.1,59.8,48.2,32,16],
        -25,-94,-25,3)
    nx = [0,3,6,8.6,11.4,14,17,21,26,32,39,46,52,58,62,65,66.5]
    row(-29,nx,[105,104.3,99.3,92.6,87.8,83.3,80,79.4,80.4,80.5,79.2,76,70.4,61,48.2,32,16],
        [(0,-29.6),(2,-29.1),(4,-29.2),(7,-30),(16,-30)],-91,-30,3)
    row(-33,nx,[107.5,106.8,103.7,97.12,91.34,85.7,81.5,79.3,79.8,79.7,78.2,74.7,69.2,60,47.9,31.6,16],
        [(0,-33.4),(3,-31.73),(5,-30.67),(6,-32.68),(10,-35),(16,-35)],-87,-35,3)
    row(-36,nx,[107.2,106.4,103.9,100.42,94.2,87.6,81.9,79.2,79.1,78.6,77.1,73.6,68.3,59,47.4,31.2,16],
        [(0,-36.4),(2,-35.1),(3,-33.52),(4,-32.23),(5,-32.28),(6,-35.08),(10,-39),(16,-39)],-83,-39,2)
    # Cols 1..6 and 3 transverse spans form the boundary of the alar inset.
    row(-39,nx,[102,101.5,0,0,0,0,82.1,79.5,78.4,77.7,75.8,72.5,67,57.8,46.1,31.1,16],
        [(0,-39.5),(1,-38.4),(6,-40.4),(10,-43),(16,-42)],-79,-42,2)
    row(-42,nx,[96,95.2,0,0,0,0,81.81,80,78.1,76.8,74.7,71.5,65.9,56.6,45.8,31,16],
        [(0,-42.5),(1,-42),(6,-43.6),(10,-46),(16,-45)],-74,-45,1.5)
    row(-45,BASE,[89.8,90.8,89.7,88.7,87.9,86.5,82.2,79.5,77.6,75.7,73.3,69.7,64.7,55,44.2,30.7,16],
        [(0,-45),(1,-44.9),(4,-45.4),(6,-46.4),(10,-49),(16,-48)],-70,-48,1)
    row(-49,BASE,[89.3,90.3,89.6,88.5,87.1,85.6,83.4,80.5,77.3,74.9,72.5,68.7,63.3,53.3,43.1,30,16],
        [(0,-48.2),(2,-48),(5,-48.8),(7,-50.1),(10,-52),(16,-51)],-65,-51,1)
    # Orbicularis oris inlet, the corner of the mouth and ramus.
    row(-52,LOW,[90.1,91.2,89.7,87.8,85.7,83.2,80.7,78.2,75.6,73.4,70.2,66.3,60.4,51.6,41,29.3,16],
        [(0,-51.3),(1,-50.3),(3,-51.6),(5,-53),(8,-55),(12,-55),(16,-54)],-60,-54,.5)
    row(-58,LOW,[0]*8+[75.4,72.8,69.3,64.4,58,50,40.2,28.7,16],
        [(0,-58),(8,-58.4),(14,-58),(16,-57)],-56,-57,0)
    row(-62,LOW,[0]*8+[74.7,71.6,68.4,63.1,56.5,48.2,39,28,16],
        [(0,-62),(8,-62.1),(12,-62),(16,-60)],-53,-60,0)
    row(-68,LOW,[0]*8+[73.8,70.3,66.7,61,54.4,46.8,38.2,27,16],
        [(0,-68),(8,-67.5),(12,-66),(16,-63)],-51,-63,0)
    row(-74,LOW,[0]*8+[72.5,68.8,64.2,58.6,52.5,45,37.4,26.9,16],
        [(0,-74),(8,-73),(12,-70),(16,-66)],-50,-66,0)
    row(-79,[u*.976 for u in LOW],[85,84.7,84.3,83.1,81.2,79.6,77.3,74.2,70.7,66.4,61.6,56,50,43,35.8,26.5,16],
        [(0,-80),(3,-80),(6,-79.8),(8,-78.5),(12,-74),(16,-68.6)],-49,-69,0)
    # The underside of the jaw turns in towards the throat. The nuchal
    # lines descend much more gradually than the chin.
    row(-86,[u*.944 for u in LOW],[86.3,86.1,85.4,84.4,82.4,79.4,75.9,71.9,67.4,62.7,57.8,52.2,46.1,40,33,25.4,16],
        [(0,-86),(3,-86),(8,-84),(12,-78),(16,-71)],-48,-72,0)
    row(-94,[u*.9 for u in LOW],[86.4,86.1,85.4,83.9,81.4,77.8,73.9,69.2,64.4,59.5,54.1,48,41.7,35.3,29,22,15],
        [(0,-94),(3,-93.5),(6,-92),(8,-89.6),(12,-82),(16,-73.5)],-47,-75,-1)
    row(-100,[u*.848 for u in LOW],[84.9,84.7,84.1,82.6,79.6,75.9,71.4,66.1,60.4,55,49.2,43,36.2,30.2,24.8,18.5,12.5],
        [(0,-100),(3,-99.6),(6,-97),(8,-94),(12,-85),(16,-76)],-46,-78,-1)
    row(-105,[u*.797 for u in LOW],[81.5,81.1,80,78.3,75.6,71.7,67.1,61.4,55.4,49.1,42.8,36.4,30.6,25.3,20.2,14.6,9],
        [(0,-105),(3,-104.5),(6,-101.4),(8,-97),(12,-88),(16,-79)],-46,-82,-2)
    row(-108,[u*.757 for u in LOW],[75.4,75.1,74,72.2,69.3,65.2,60.6,55.6,49.6,43.3,37.5,31.1,25.5,20.5,16.2,11.3,6.3],
        [(0,-108),(3,-107.5),(6,-104.6),(8,-100),(12,-91),(16,-82)],-46,-87,-2)
    row(-109,[u*.71 for u in LOW],[65.4,65.2,64.4,63,60.9,57.8,53.2,48.9,44.2,39.2,34,28.2,22.4,17.6,13.5,9.5,4.5],
        [(0,-109),(3,-108.7),(6,-106.5),(8,-103),(12,-95),(16,-87)],-46.5,-93,-2)


    row(-112,[u*.666 for u in LOW],[50.2,50,49.5,48.5,47.1,45.2,42.9,40.1,37,33.6,30,26,21,16.7,12.2,7.8,3],
        [(0,-112),(3,-112),(6,-110),(8,-107),(12,-100),(16,-94)],-47.5,-100,-2)
    # Throat, paired sternocleidomastoids and clavicular notches.
    for z, width, depth, side, rear, zside, zback, ridge, ridge_at in [
        (-118,39,39,0,-49,-105,-110,2,36),
        (-130,39.3,35,-3,-51,-122,-124,3.2,30),
        (-144,41,34,-6,-55,-138,-136,3.4,24),
        (-158,44,35,-9,-62,-149,-146,3.8,19),
        (-172,53,37,-11,-69,-158,-154,3,14),
        (-184,69,39.4,-12,-75,-166,-163,2.7,10),
        (-190,90,40,-13,-81,-172,-170,1.8,10),
        (-196,114,40,-14,-85,-179,-180,1,10),
        (-202,139,46,-14,-90,-190,-190,0,10),
        (-210,156,51,-14,-92,-205,-202,0,10),
        (-222,166,54,-14,-93,-222,-222,0,10),
        (-224,166,54,-14,-93,-224,-224,0,10)]:
        X=[]; Y=[]; Z=[]
        for i in range(17):
            k=i/16
            u=mix(k,k**1.37,satin((width-40)/70))
            a=u*pi/2
            x=width*sin(a)
            y=side+(depth-side)*cos(a)
            h=mix(z,zside,sin(a*1.45)**1.4)
            y += ridge*bell((x-ridge_at),7.5) * cos(a*.83)
            y += (.9*bell(x,6)-.8*bell(x-10,5))*bell(z+143,26)
            # S-curve across the clavicle, most pronounced near its inner end.
            cl = -200 + 21*satin(x/130) + 3.5*bell(x-42,30)
            y += (4*bell(h-cl,5.4)-2.8*bell(h-cl-9,8))*satin(x/19)*cos(.92*a)
            y -= 3*bell(h+194,8)*bell(x,10)
            X.append(x); Y.append(y); Z.append(h)
        row(z,X,Y,Z,rear,zback,-2)
    soften(rows)
    # Lay down the unbroken head and shoulder surface, reserving panels.
    keys = list(rows)
    for i,j in zip(keys, keys[1:]):
        omit=set()
        if -20 < i <= 20:
            omit.update(range(3,12))
        if -45 < i <= -36:
            omit.update(range(1,6))
        if -79 < i <= -52:
            omit.update(range(8))
        if -52 < i <=8:
            omit.update(range(16,19))
        head.connect(rows[i],rows[j],skip=omit)
    for z, center in [(112,(0,-14,112.7)),(-224,(0,-14,-224))]:
        a=rows[z]
        if z==-224:
            b=[V((p.x*.985,p.y*.985,p.z)) for p in a]
            head.connect(a,b)
            a=b
        for u,v in zip(a,a[1:]):
            head.face([u,v,center])
    pinna(head,rows)
    orbit(head,rows)
    nostril(head,rows)
    mouth(head,rows)
    head.reflect()
    finish_cage(head)
    return head


# The eyelid turns back on itself behind the globe. The relief of the crease
# rises medially and follows the change of direction above the upper tarsus.
EYE = V((30.35,66.8,-.35))
RAD = V((16.55,14.3,14.25))


def cornea(x,z):
    v = ((x-EYE.x)/RAD.x)**2+((z-EYE.z)/RAD.z)**2
    return EYE.y + RAD.y*sqrt(max(0.,1-v))


def orbital_contours(top):
    xs = [14.65,15.5,16.6,18,19.8,22,24.8,27.9,31,34.2,37,39.6,42,44,45.4,46.25]
    zs = ([-2.4,-1.91,-1.66,-.54,.77,2.28,3.51,4.01,4.02,3.69,3.14,2.33,1.34,.03,-.62,-.8]
          if top else [-2.4,-2.89,-3.23,-3.04,-2.87,-3.04,-3.44,-3.89,-4.36,-4.72,-4.48,-4.02,-3.36,-2.76,-1.89,-.8])
    # Coordinates of the outer tarsal fold, soft orbital fat, bony margin.
    if top:
        anchors=[
          ([12.9,13.3,14.2,15.6,17.5,20,23.3,27.1,31,35,38.8,42,44.6,46.6,48,48.65],
           [-1.8,-.05,1.11,3.62,5.73,7.34,8.67,9.54,10.05,9.7,8.8,7.27,5.33,3.03,1.23,.05],
           [77.6,77.8,78.1,78.7,79.5,80.4,81.1,81.3,81.1,80.1,78.9,77.2,75.4,73.4,71.2,69.4]),
          ([11.2,11.5,12.7,14,16,18.4,21.4,25.7,30.9,36,40.7,44.9,48.4,50.4,51.6,52],
           [-1,2,5.4,8.55,11.1,13.5,15.35,16.4,16.85,16.8,15.95,14.2,11.7,8.4,4.3,.6],
           [78.6,79.55,80.8,82,82.8,83.4,83.5,83.4,83,82.2,80.2,77.6,74,70,67.4,65.6])]
    else:
        anchors=[
          ([12.9,13.5,14.8,16.4,18.6,21.2,24.2,27.6,31.4,35,38.3,41.6,44.5,46.7,48,48.65],
           [-1.8,-4.6,-6.8,-8,-8.8,-9.8,-10.8,-11.4,-11.9,-12.1,-11.7,-10.2,-8.1,-5.4,-2.5,.05],
           [77.6,77.1,76.9,76.9,77.35,78.1,78.9,79.1,79.3,78.4,77.4,76.2,74.4,72,70.25,69.4]),
          ([11.2,11.5,12.7,14.8,17.1,20,23.7,27.7,32.1,36.7,41.3,45,48.3,50.25,51.5,52],
           [-1,-5.4,-8.7,-11.4,-13.1,-14.7,-15.7,-16.4,-16.6,-16.4,-15.8,-14.4,-12,-8.25,-4.1,.6],
           [78.6,78.2,77.65,77.1,76.85,76.95,77.5,78.3,78.6,78.1,76.65,74.65,71.95,69.4,67.25,65.6])]
    arc,orbit = [[V((x,y,z)) for x,z,y in zip(*a)] for a in anchors]
    lip=[]
    for i,(x,z) in enumerate(zip(xs,zs)):
        y=max(cornea(x,z), 75.7+.25*i if i<4 else 70.1)
        lip.append(V((x,y+.47,z)))
    rings=[]
    # Distance across the lid, height above the sclera, depth of overhang.
    profile = ([(.0,-2.4,0),(-.045,-.38,0),(-.033,.24,0),(.0,.67,0),
                (.112,1.27,0),(.255,1.57,0),(.46,1.26,0),(.64,.42,.12),
                (.692,-.31,.25),(.748,-.51,.44),(.74,.02,.65),(.81,.36,.88),(1.,0,1)]
               if top else [(.0,-2.4,0),(-.045,-.38,0),(-.033,.24,0),(.0,.67,0),
                (.085,.98,0),(.23,1.13,0),(.40,.78,.04),(.56,.1,.18),
                (.62,-.18,.37),(.69,-.21,.46),(.77,.01,.72),(.88,.03,.88),(1.,0,1)])
    for k,(u,th,inter) in enumerate(profile):
        ring=[]
        for i,(p,q) in enumerate(zip(lip,arc)):
            falloff=satin(min(i,15-i)/4)
            a=mix(p,q,mix((k-3)/9 if k>=4 else u,u,falloff))
            wrap=cornea(a.x,a.z)
            smooth=mix(p.y,q.y,max(0,u))
            margin=mix(smooth,wrap+.38,falloff*satin((1-u)*1.8))
            h=mix([ -2.4,-.38,.24,.40,.52,.60,.59,.46,.33,.26,.20,.08,0][k], th*(.73 if top else .58), falloff)
            a.y=max(wrap+(.2 if k>1 else -6),mix(margin,smooth,inter)+h)
            if not top and k>=4:
                a.y=mix(a.y, mix(p.y,q.y,u)+.54*(1-u)+.25*bell(u-.235,.17)-.11*bell(u-.56,.145),satin(min(i,15-i)/2))
            if top and k>=5:
                # Soften the lid crease as it approaches either canthus.
                a.y=mix(a.y,mix(p.y,q.y,u)+.3*(1-u),.84*(1-falloff))
            if i in (0,15) and k>=4:
                a.y=mix(p.y,q.y,(k-3)/9)+h
            if k==12:
                a=q
            ring.append(a)
        rings.append(ring)
    rings.append(orbit)
    return rings


def orbit(head,rows):
    returns=[]
    for top,step in ((True,(1,8,14,20)),(False,(1,-6,-13,-20))):
        contour=orbital_contours(top)
        border=([rows[z][3] for z in step[:-1]]+rows[step[-1]][3:13]+
                [rows[z][12] for z in reversed(step[:-1])])
        head.strip(contour+[border])
        returns.append(contour[0])
        head.tag(('Upper' if top else 'Lower')+' lid',sum(contour[:7],[]))


    # Join inside the globe, preserving an uninterrupted outer rim.
    inside=[]
    for a,b in zip(*returns):
        p=mix(a,b,.5)
        p.y-=4.2
        inside.append(p)
    head.connect(returns[0],inside)
    head.connect(returns[1],inside)


def nostril(head,rows):
    rim=(rows[-36][1:7]+[rows[i][6] for i in (-39,-42)]+rows[-45][6:0:-1]
         +[rows[i][1] for i in (-42,-39)])
    wing=[
        (4,104.4,-37.1),(6.1,102.85,-36.7),(8.8,100.8,-36.5),(10.73,99.43,-36.65),
        (13.49,96.75,-35.15),(15.76,93.48,-35.93),(17.08,90.36,-38.11),(16.82,89.64,-40.99),
        (15.26,89.56,-43.57),(13.45,89.76,-44.75),(10.9,90.1,-44.79),(8.25,89.85,-44.38),
        (6.1,90.8,-43.65),(4,92.1,-43.2),(3.18,96.35,-41.3),(3.05,100.75,-39.25)]
    roll=[
        (4.4,102.3,-38.3),(6.1,101.9,-37.8),(8.8,100.64,-37.9),(11.45,98.65,-38.6),
        (13.4,97.34,-38.2),(14.62,95.37,-38.41),(15.35,94.4,-40.22),(14.64,93.42,-42.31),
        (13.1,92.71,-43.54),(11.6,91.96,-44.08),(9.93,91.64,-44.04),(7.9,91.55,-43.42),
        (6.25,92.57,-42.23),(4.35,94.14,-41.45),(3.3,97.15,-41),(3.36,100.15,-39.6)]
    opening=[
        (4.26,100.5,-38.6),(5.46,100.6,-38.3),(6.91,100.12,-38),(8.43,99.02,-38.12),
        (9.82,97.55,-38.43),(10.8,95.92,-38.9),(11.3,94.45,-39.6),(11.56,93.36,-40.7),
        (11.2,92.2,-41.5),(10.5,91.9,-42.26),(9.35,92,-42.35),(7.7,92.95,-41.32),
        (6.48,94.5,-40.28),(4.95,96,-39.93),(3.91,97.9,-39.92),(3.8,99.6,-39.53)]
    opening=list(map(V,opening))
    # Roll each nostril toward the cheek, leaving a groove just above the
    # wing. Its lateral plane needs to survive the view in strict profile.
    root=[
        (3.55,105.28,-36.9),(6.20,103.62,-36.2),(8.02,100.04,-35.64),(9.5,96.04,-34.11),
        (11.66,91.35,-33.03),(14.75,87.41,-33.5),(16.43,84.35,-36.89),
        (17.51,83.17,-40.42),(16.09,83.86,-44.7),(13.8,85.61,-45.68),
        (10.43,87.37,-45.7),(8,88.81,-45.07),(6,90.56,-44.13),(4.24,92.6,-43.77),
        (3.42,96.2,-42.1),(3.21,101.31,-39.26)]
    flared=[
        (4,104.37,-37.65),(6.1,103.2,-37.05),(8.3,100.78,-36.81),(10.3,97.6,-35.09),
        (12.44,93.9,-33.66),(15.56,89,-34.3),(17.38,86.24,-37.09),
        (17.44,85.96,-40.62),(16.22,86.75,-44.18),(13.7,87.79,-45.1),
        (10.6,89.3,-45.2),(8.25,90.83,-44.48),(6.1,92.18,-43.49),(4.25,94.2,-43.12),
        (3.25,97.1,-41.9),(3.21,100.75,-40.15)]
    opening=[V((7.12+.86*(p.x-7.3),95.45+.87*(p.y-96),
                -40.81+.245*(p.y-96)+.082*(p.x-7))) for p in opening]
    lip=[mix(V(w),p,.68)+V((.03,-.04,-.85)) for w,p in zip(roll,opening)]
    inlet=[p+V((.09,-1.25,1.63)) for p in opening]
    middle=[mix(p,V((7,91,-31)),.52) for p in inlet]
    end=[mix(p,V((7,88,-27)),.86) for p in middle]
    for j,line in enumerate((root,flared,wing,roll)):
        for i in (13,14,15,0):
            x,y,z=line[i]
            line[i]=(mix(2.65,3.92,j/3)+(.99 if i==13 else .44 if i==0 else 0),y,z)
    head.strip([rim,root,flared,wing,roll,lip,opening,inlet,middle,end],True)
    head.face(end)
    head.tag("Ala",roll)


def mouth(head,rows):
    """Two complete sets of radial loops. Inner edges return into the mouth."""
    topedge = rows[-52][:9]+[rows[-58][8],rows[-62][8]]
    botedge = rows[-79][:9]+[rows[-74][8],rows[-68][8],rows[-62][8]]
    seam=[0,2.95,5.6,8.25,11,14.1,17.3,20.2,22.7,24.6,26]
    height=[-61.7,-61.45,-61.15,-60.98,-61.14,-61.63,-62,-62,-61.65,-61.25,-60.9]
    depth=[92.6,92.4,92.2,91.75,90.9,89.5,87.5,84.96,82.63,81.25,80.7]
    top=[]; bot=[]
    def contour(x, y, z):
        return [V(v) for v in zip(x,y,z)]
    def basic(x,y,z):
        return contour([u*x for u in seam],[v+y for v in depth],
                       [z*(1-(u/26)**4)+v for u,v in zip(seam,height)])
    top += [basic(.87,-8,1),basic(.96,-4,.42),basic(.992,-1.65,.10),basic(1,0,0)]
    bot += [basic(.87,-8,-1),basic(.96,-4,-.61),basic(.992,-1.65,-.33),basic(1,0,-.18)]
    top.append(contour(seam,[93.76,93.5,93.22,92.7,91.85,90.35,88.31,85.46,83.1,81.48,80.7],
                       [-61.35,-61.18,-60.95,-60.8,-60.9,-61.36,-61.89,-61.91,-61.5,-61.1,-60.9]))
    bot.append(contour(seam,[93.37,93.31,93.03,92.56,91.84,90.39,88.31,85.45,83.1,81.48,80.7],
                       [-62.5,-62.3,-62,-61.81,-61.86,-62.12,-62.36,-62.3,-62.08,-61.55,-60.9]))
    mx = [0,3,5.85,8.65,11.7,14.8,18,20.9,23.6,25.1,26.67]
    top.append(contour(mx,[95.26,94.85,94.2,93.75,92.63,91,88.8,85.91,83.9,82,80.29],
                       [-59.4,-59.85,-59.65,-59.2,-59.22,-59.45,-60.82,-61.28,-61.13,-60.85,-60.97]))
    bot.append(contour(mx,[94.14,94.18,93.93,93.3,92.4,90.83,88.36,85.51,83.76,81.73,80.29],
                       [-64.03,-64.24,-64.17,-63.96,-63.8,-63.72,-63.42,-63,-62.57,-61.97,-60.97]))
    mx = [0,3,6.1,9,12,15,18.3,21.38,24.18,26.2,27.68]
    top.append(contour(mx,[94.94,95.18,94.76,93.7,92.4,90.72,88.6,86.25,84.41,82.93,80.47],
                       [-56.18,-56.25,-55.9,-55.82,-56.31,-57.38,-59,-60.28,-60.35,-59.8,-61.14]))
    bot.append(contour(mx,[94.02,94.04,93.81,93.13,91.87,90.1,87.51,84.89,83.18,81.72,80.47],
                       [-66.85,-66.86,-66.7,-66.34,-65.79,-65.26,-64.57,-63.98,-63.27,-62.49,-61.14]))
    mx = [0,3,6.13,9.3,12.52,15.8,19,22,24.88,27.52,28.86]
    top.append(contour(mx,[93.55,94.16,93.98,93.03,91.72,89.65,87.17,85.38,84.49,82.4,79.79],
                       [-54.51,-53.46,-53.34,-54,-55.2,-57,-58.22,-59.22,-59.47,-59.04,-61.36]))
    bot.append(contour(mx,[92.45,92.42,92.12,91.34,89.88,88.07,85.9,83.61,82.41,81.39,79.79],
                       [-69,-69.04,-68.75,-68.51,-67.67,-66.55,-65.39,-64.66,-64,-63.36,-61.36]))
    mx = [0,3.3,6.8,10,13.5,17,20.9,24.33,26.45,28.81,30.11]
    top.append(contour(mx,[92.56,93.18,92.63,91.56,90.21,87.9,85.44,83.71,82.99,80.8,78.13],
                       [-53.96,-52.88,-52.9,-53.36,-54.64,-56.16,-57.42,-58.13,-58.42,-58.93,-61.67]))
    bot.append(contour(mx,[90.56,90.46,90.02,89.1,87.4,85.44,83.19,81.61,80.43,79.23,78.13],
                       [-70.7,-70.64,-70.41,-69.91,-69.14,-68,-66.78,-65.95,-65.06,-64.1,-61.67]))
    mx = [0,3.7,7.2,11,14.5,18.3,22.1,25.9,29.1,30.6,30.93]
    top.append(contour(mx,[90.81,91.83,90.85,89.58,87.63,85.37,83,81.05,79.62,78.08,76.45],
                       [-52.6,-51.65,-51.75,-52.39,-53.58,-54.84,-55.89,-56.72,-56.87,-58.48,-61.93]))
    bot.append(contour(mx,[86.8,86.8,86.7,85.97,84.13,82.61,80.55,78.61,76.84,76.76,76.45],
                       [-74.33,-74.29,-74.24,-73.82,-73,-72,-70.38,-69.85,-68.48,-65.37,-61.93]))
    head.strip(top+[topedge])
    head.strip(bot+[botedge[:9]+botedge[10:]])
    head.face([botedge[8],botedge[9],botedge[10]])
    head.connect(top[0],bot[0])
    head.tag('Cupid bow',sum(top[2:8],[]))
    head.tag('Lower lip',sum(bot[2:8],[]))


def soften(rows):
    """Fair the outer jaw, excluding the orbital and perioral insets."""
    keys=list(rows.keys())
    for iteration in range(16):
        old={k:[p.copy() for p in line] for k,line in rows.items()}
        for n,k in enumerate(keys):
            if not -130 <= k <= 25:
                continue
            for i,p in enumerate(rows[k]):
                if k>=-25 and i<13 or i<7:
                    continue
                if k<=-49 and i<=8:
                    continue
                f=satin((i-7)/7)*satin((k+130)/42)*satin((25-k)/40)
                if i>=16:
                    f*=1-.62*satin((i-17)/5)
                a,b=old[keys[n-1]][i],old[keys[n+1]][i]
                p[:]=mix(p,.5*(a+b),.52*f)
    for k,line in rows.items():
        if k>25 or k< -110:
            continue
        for i,p in enumerate(line):
            if i<8:
                continue
            # Soft fullness under the cheekbone. Pull the masseter inward.
            p.x += (1.3*bell(p.z+43,19)-2.5*bell(p.z+71,22))*satin((i-9)/6)*bell(p.y-22,53)*satin(p.x/30)
            p.y += 1.2*bell(p.x-40,16)*bell(p.z+37,16)


def features(p):
    """Local clay strokes, executed on the control points before subdivision."""
    x,y,z=p
    a=abs(x)
    side=1 if x>=0 else -1
    # Mandibular angle, fullness at the chin and narrow nape.
    p.x += side*(1.61*bell(z+77,20)*bell(y-33,51)*bell(a-44,19)
                 + 2.12*bell(z+96,17)*bell(y-65,34)*bell(a-27,19))
    p.x -= side*1.57*bell(z+39,21)*bell(a-65,14)
    p.z -= .21*bell(z+79,15)*bell(y-34,25)*bell(a-48,16)
    p.y -= 1.71*bell(z+112,12)*bell(a,28)*satin((63-y)/17)*satin(y/26)
    # Define the plane under the mandible separately from the throat.
    p.z -= 3.55*bell(z+119,19)*bell(y-34,19)*bell(a,33)
    p.y -= 1.33*bell(z+104,11)*bell(y-56,18)*bell(a,19)
    p.x -= side*1.45*bell(z+87,13)*bell(y-41,26)*bell(a-42,13)
    p.z += 2.11*bell(z+81,16)*bell(y-23,23)*bell(a-49,11)
    # Hollow beneath the mastoid. Continue the back of the skull into
    # the upper trapezius in one long flowing turn.
    p.y -= 5.8*bell(z+99,26)*bell(y+47,22)*bell(a,37)
    p.y += 1.81*bell(z+114,21)*bell(y+46,12)*bell(a-31,11)
    p.z -= 1.64*bell(z+104,12)*bell(y-69,12)*bell(a,27)
    p.x -= side*4.1*bell(z+102,23)*bell(y-12,26)*bell(a-39,11)
    p.y -= 3.76*bell(z+138,23)*bell(y-36,17)*bell(a,39)
    p.y += 2.7*bell(z+103,17)*bell(y-74,14)*bell(a,28)
    if y<25 or z>65 or z<-124:
        return p
    def mark(x0, z0, w, h, slope=0.):
        return bell(a-x0,w)*bell(z-z0-slope*(a-x0),h)*satin((y-25)/35)
    # Cheek transition, lower orbit, temple.
    p.y += 1.87*mark(37,-31,20,15,.2) + 1.42*mark(24,-24,11,17,.45)
    p.y += 1.36*mark(36,15,18,6,.0)-1.2*mark(49,5,11,8,-.4)
    p.y += 1.22*mark(2,19,11,11) - .32*mark(16,9,7,4)
    # The nasal bridge is slim. A rounded domal tip overhangs the columella.
    p.y += -.9*mark(0,-18,13,16) + .6*mark(0,-30,7,6)
    p.y += -1.5*mark(8,-24,4.5,10,-.7)
    p.y += .66*mark(13.58,-39.87,3.8,4.35,.05) - .82*mark(18,-38,2.25,5.1,-.68)
    p.y -= 1.4*mark(16.9,-33,3,4,-.58)
    p.y -= 1.9*mark(13.45,-32,2.4,1.87,.4)
    p.y -= .74*mark(12,-45.76,5.2,1.65,.1)
    p.y -= 1.2*mark(10.7,-31.3,4.2,3.1,-.44)
    p.z += -2.44*mark(0,-36,6,5.6) - .41*mark(9.75,-38,6.7,6.9)
    p.z += .41*mark(3,-40,2,3.4)
    # Rounded nostril, wrapped lower rim and septum.
    p.z += (-.81*mark(8.5,-39,4.4,2.6,.14) - .6*mark(0,-40.8,3,3.7)
            - .48*mark(13,-42,3.8,2.55,-.11))
    p.y -= 1.46*mark(0,-31,12,10.1)*satin((y-96)/7)
    p.y -= 1.72*mark(0,-40,4,4.4)*satin((y-96)/7)
    p.x -= side*.62*mark(16.6,-41,2.5,4.5)*satin((92-y)/6)
    p.x += side*(.28*mark(5,-33.45,3.3,5.5) - .35*mark(10.82,-40.2,3.9,3.24))
    # Base of the wings and the two soft pillars above the cupid's bow.
    p.y += .57*mark(3.4,-49,2.55,4.28,.57)-.36*mark(0,-47,3,5)
    p.y -= 1.45*mark(0,-60.8,21,14)
    p.y -= .72*mark(14,-56,10,7.1,-.36)
    p.y += .44*mark(5,-54.9,6.84,1.57,-.18) - .95*mark(9,-52.2,7.9,1.8,-.45)
    p.y += .9*mark(10,-56.75,8,1.9,-.4)
    p.y -= .36*mark(2,-59,8,1.4)
    p.y += .68*mark(11,-69,7.4,1.7,.25)
    p.y -= .55*mark(12,-71,7,1.45,.26)
    p.y -= .9*mark(0,-67.3,16,3.5)
    p.y += .55*mark(18,-59.6,3.5,2.5,-.6)
    p.y += 1.45*mark(7,-67,9,3,.05) + 1.6*mark(4,-74.9,17,6.4)
    p.y += 1.4*mark(15,-82,16,11)
    p.y -= 1.52*mark(24.7,-61.2,5.5,4.81)
    p.y += .84*mark(27.5,-57.45,5.2,5.9,.73)
    p.y += 1.25*mark(22,-70,10,14,-.28)
    p.x -= side*1.24*mark(23.7,-61,10,11)
    p.z += .54*mark(9,-54,4.7,4.6,-.2)
    p.z += (-.76-.26*side)*mark(23,-61,7,6,.13)
    p.y += 1.42*mark(0,-91,19,15)
    p.y += 1.28*mark(35,-46,21,22,-.4)
    p.y += 2.7*mark(32,-61,12,16,-.78)
    p.y -= .44*mark(29,-62,6,3.9,.78)
    p.y += 1.4*mark(17,-73,13,12,.02)
    p.z -= 1.04*mark(0,-62,25,8)
    p.y += -.36*mark(17,-58,6,3.2,-.55)
    p.y += 1.02*mark(0,-54,9,1.28,-.2)
    p.y -= .85*mark(9,-52,8,1.4,-.36)
    p.y -= .32*mark(7.3,-68.6,10,3.5,.13)
    p.y -= .65*mark(12,-71,7,2.6,.48)
    p.z += .28*mark(4,-61,12,4)
    p.z += .54*mark(18,-61,8,4)
    p.z -= .82*mark(0,-70,12,8)
    p.z -= .56*mark(15,-66,6,5,.24)
    # Nasal bulb and alar grooves.
    p.y -= .93*mark(0,-23,10,14)
    p.y += 1.3*mark(5,-30,6,5.1)
    p.z += 1.32*mark(0,-33,11.1,9)
    p.y += -.91*mark(15,-39,3.45,5.54,.05)-.96*mark(17.2,-36,2.17,4.7,-1.3)
    p.z += .57*mark(12,-42,4.52,3.41)
    p.z += 1.16*mark(0,-41,19,12)
    # A clear alar silhouette in three-quarter view and a rounded tip.
    p.x += side*(.32*mark(14.4,-39.7,2.67,5.75)*satin((y-86)/4))
    p.y -= 1.48*mark(10.7,-32,3,5,.18)
    p.y += .94*mark(12.5,-37.42,3.4,3.65,.51)
    p.y -= .96*mark(9.4,-26.45,7,4)
    p.y += 2.96*mark(0,-33.2,8,6)*satin((y-93)/7)
    p.z -= 2.03*mark(0,-40.48,6.4,4.4)*satin((y-93)/7)
    # Curve of the lateral nasal cartilage. The dome and both alae turn
    # through different planes, with a shallow hollow separating them.
    p.y += (-3.12*mark(9.63,-35.53,3.5,6.7,-.31)
            -1.81*mark(13.2,-39.2,5.44,7.13)
            +1.54*mark(0,-37.5,7.5,3.7))
    p.z -= .64*mark(14.1,-36.2,3.7,5.5)
    p.z -= 1.11*mark(12.1,-44.4,5.3,3.51)
    p.z += .67*mark(8,-39.6,4,3.4)
    # Small asymmetries run through adjacent regions rather than isolated points.
    p.z += side*(.55*mark(34,21,23,9) - .42*mark(40,-30,17,18))
    p.x += .50*mark(0,-31,17,12) - .8*mark(0,-94,28,18)
    return p


def pinna(head,rows):
    # Clockwise from the upper attachment. The attachment, helical rim,
    # scapha, bifurcated antihelix, concha, tragus and lobe share one cage.
    keys = [k for k in rows if -52 <= k <= 8]
    border = (rows[8][16:20]+[rows[k][19] for k in keys[1:]]
              +rows[-52][18:15:-1]+[rows[k][16] for k in keys[-2:0:-1]])
    # Anterior distance, height, lateral projection
    outline = [
        (7,2,70),(3,8,71),(-3,11,73),(-9,12,75),
        (-15,11,77),(-20,8,78.1),(-23,4,79),(-24,-1,79.4),
        (-24,-6,79.4),(-23,-11,79.7),(-21.6,-16,79.2),(-20,-20,78.7),
        (-18,-24.7,78),(-15.2,-29.1,77.6),(-12,-33,76),(-9.2,-36.4,75.1),
        (-7.4,-40,74.3),(-6.0,-44,73.5),(-2.8,-47,72.4),(.9,-47.8,71.1),
        (4.7,-46.9,69.8),(8.2,-44.5,68.7),(9.9,-41.2,68.2),(10,-37,67.1),
        (9.3,-32,67.1),(9,-28,67.6),(10,-24,68),(11,-20,68),
        (10.4,-16,68.1),(9.7,-12,68),(10,-7.8,68.5),(9.6,-3,69.4)]
    def mobile(i):
        return satin(i/4)*satin((24-i)/5)
    outline=[V((x,y,z)) for y,z,x in outline]
    attachment=[]; under=[]; edge=[]; lip=[]; fold=[]; floor=[]; shell=[]
    for i,(b,p) in enumerate(zip(border,outline)):
        m=mobile(i)
        inward=V((0,-3-p.y,-18-p.z)).normalized()
        anchor=V((67.6-.11*max(0,-p.z-21),mix(1,p.y,.61),mix(-18,p.z,.73)))
        a=mix(mix(b,p,.46),anchor,.9*m)
        a.x=max(a.x,b.x-.3)
        attachment.append(a)
        under.append(mix(mix(a,p,.53),p+inward*4-V((4.75,0,0)),m))
        edge.append(mix(mix(a,p,.81),p+inward*.5-V((2.3,0,0)),m))
        lip.append(p+V((.9*m,0,0)))
        width=mix(1,3.7,m)
        fold.append(p+inward*width+V((1.24+.77*m,0,0)))
        floor.append(p+inward*(width+.35)+V((.45-2.35*m,0,0)))
        shell.append(p+inward*(width+1.95)+V((1.28-3.7*m,0,0)))
    # Lobe is a thick pad. Let the helical groove peter out above it.
    for i in range(32):
        lobe=bell(i-19.9,4.65)
        fold[i].x+=.6*bell(i-8,9)-1.5*lobe
        lip[i].x-=.96*lobe
        shell[i].x+=2.9*lobe
        floor[i].x+=2.48*lobe
        shell[i].y-=.8*bell(i-7,5)
        floor[i].y-=1.12*bell(i-7,5)
        for ring in (lip,fold,floor,shell):
            ring[i].z-=.7*bell(i-20,5)
    # Internal fold is discontinuous toward the helix crus and tragus.
    relief=[
        (71,4,-8),(72.4,2,-3),(73.2,-2,.8),(74,-7,2.4),
        (74.5,-11,1.58),(74.7,-13.5,-1),(74.9,-15,-3.7),(75.4,-15.7,-6.2),
        (76.5,-16,-10.2),(77.6,-15.6,-13),(78,-14.6,-15.7),(77.4,-13.2,-18.1),
        (77.2,-11.5,-21.7),(76.7,-9.8,-25.7),(76.1,-8,-28.5),(75.3,-6.1,-31),
        (74.6,-4.5,-33.3),(74.4,-3,-35.9),(74.1,-1,-38.7),(73.4,1,-39.8),
        (72.1,3.15,-39.3),(71,5.1,-37.2),(70.4,6.05,-35.4),(70,6.1,-32.2),
        (69.5,5.8,-28),(71.3,5,-25.3),(73.8,4,-22.55),(73.85,3.5,-19.6),
        (71.25,5.6,-17.3),(69.5,5.58,-15),(70.7,5.8,-12.7),(71.2,5.2,-10.6)]
    relief=list(map(V,relief))
    ridge=[]; cup=[]; well=[]
    for i,q in enumerate(relief):
        t=2.4*bell(i-10,4)+1.44*bell(i-15,2.15)+2.3*bell(i-2,2.8)
        r=mix(q,V((q.x,1,-21)),.2)
        r.x+=t+.74-2*bell(i-24,1.5) - 1.55*bell(i-17,3.75)
        ridge.append(r)
        next_p=mix(r,V((67,1,-21)),.26)
        next_p.x=70.45+1.75*bell(i-10,4.6)+3*bell(i-16,2.2)+1.6*bell(i-31,2)
        next_p.x+=4.2*bell(i-6,1.13)+.8*bell(i-1,2)-1.8*bell(i-17,2.7)
        cup.append(next_p)
        end_p=mix(next_p,V((66,2,-21)),.35)
        end_p.x=67.7+bell(i-11,6)+2.6*bell(i-3,2.4)
        well.append(end_p)
    for i in range(32):
        relief[i].x+=1.2*bell(i-20,2.5)-1.1*bell(i-15,3)
        ridge[i].x -= 1.8*bell(i-3,1.55)
    inner=[mix(v,V((65,2.7,-21)),.81) for v in well]
    head.strip([border,attachment,under,edge,lip,fold,floor,shell,relief,ridge,cup,well,inner],True)
    head.face(inner)
    head.tag('Auricle',lip+fold+relief)


def finish_cage(head):
    # Redistribute dense points locally where several contours change
    # direction together. Preserve the nasolabial and oral creases.
    nbr = [set() for p in head.pts]
    for face in head.quads:
        for a,b in zip(face,face[1:]+face[:1]):
            nbr[a].add(b)
            nbr[b].add(a)
    influence={}
    for i,(x,y,z) in enumerate(head.pts):
        if -51<z<-28 and y>80 and abs(x)<22:
            f=bell(z+38,9)*bell(x,22)
            influence[i]=min(.72,f*.73)
        if 62<x<78 and z<-29 and z>-52 and -11<y<13:
            influence[i]=.5*bell(z+42,6)
    for _ in range(4):
        old=head.pts[:]
        for i,w in influence.items():
            m=sum((old[j] for j in nbr[i]),V())/len(nbr[i])
            head.pts[i]=mix(old[i],m,w)
