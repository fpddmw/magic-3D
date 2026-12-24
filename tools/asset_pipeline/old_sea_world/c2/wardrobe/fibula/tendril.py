"""Sculpted secondary curls. Points are local 05 landmarks, not billboards.

Each fall picks up a carrier from the fitted volume it grows out of. A quiet
outer strand and thinner separated strand take different paths to the tip.
"""
import numpy as np
from scipy.interpolate import CubicSpline
from fibre import unit,fade,bell,norm
from lay import rest_offset

# Parent carrier, breadth radius in mm, relative value, winding in radians,
# then the shape of each lock. The face stays open on the brooch side.
FRONT=[
 ('ear',3.7,.67,2.1,[(110,1566,3),(116,1551,13),(110,1532,14),(103,1516,9),(104,1503,6),
                    (116,1486,2),(115,1472,3),(103,1457,5),(100,1444,9),(109,1427,14),(114,1411,9),
                    (109,1397,2),(101,1392,5),(97,1396,9)]),
 ('ear',1.75,.60,-2.4,[(116,1545,-27),(125,1530,-25),(122,1514,-18),(114,1497,-13),(114,1481,-8),
                       (122,1458,-12),(130,1442,-15),(131,1424,-11),(118,1411,-5),(116,1401,-7)]),
 ('ear',.81,.74,1.2,[(106,1556,10),(117,1543,21),(120,1514,19),(108,1484,10),(111,1462,11),
                    (123,1442,15),(122,1428,19),(113,1410,12)]),
 ('outer',4.7,.58,-2.4,[(-39,1558,-19),(-44,1538,-9),(-43,1516,-11),(-53,1494,-18),
                        (-63,1473,-9),(-61,1454,6),(-54,1434,-2),(-61,1412,-11),(-82,1396,1),
                        (-94,1381,23),(-93,1360,44),(-71,1346,69)]),
 ('outer',4.95,.61,3.8,[(-64,1450,-78),(-76,1428,-82),(-101,1416,-56),(-118,1400,-23),(-122,1384,11),
                        (-111,1373,34),(-107,1352,59),(-112,1331,78),(-132,1309,83),(-137,1286,71),
                        (-125,1267,66),(-120,1250,69),(-130,1230,61),(-140,1218,68),(-138,1208,79)]),
 ('outer',2.72,.64,-1.4,[(-79,1417,-37),(-109,1409,-31),(-134,1395,-18),(-135,1373,18),
                         (-121,1357,56),(-120,1339,77),(-140,1323,66),(-156,1306,54),(-153,1292,55),
                         (-143,1289,62),(-139,1296,68)]),
 ('fall',4.15,.72,1.9,[(-57,1404,-17),(-62,1398,7),(-54,1380,43),(-63,1361,74),(-87,1341,93),
                       (-87,1316,108),(-63,1295,122),(-44,1275,143),(-40,1255,156),(-54,1232,151),
                       (-62,1216,154),(-53,1195,157),(-52,1182,153),(-64,1169,137),(-62,1159,132)]),
 ('fall',2.95,.56,-3.6,[(-45,1376,41),(-34,1362,63),(-24,1354,81),(-16,1335,110),(-21,1319,121),
                        (-40,1291,131),(-48,1275,146),(-41,1254,151),(-30,1235,161),(-38,1216,159),
                        (-60,1195,154),(-73,1173,139),(-67,1156,120),(-57,1155,119)]),
 ('outer',3.23,.61,2.6,[(-91,1374,19),(-85,1362,60),(-90,1346,96),(-112,1327,108),(-117,1309,113),
                        (-108,1283,107),(-98,1263,119),(-106,1243,120),(-125,1223,104),(-129,1203,90),
                        (-118,1176,91),(-123,1167,91)]),
 ('fall',1.65,.78,1.1,[(-37,1382,44),(-32,1364,66),(-44,1352,88),(-73,1338,100),(-99,1317,119),
                       (-92,1286,131),(-50,1269,146),(-30,1249,168),(-37,1220,166),(-52,1203,153)]),
 ('outer',.95,.65,-3.,[(-55,1497,-73),(-70,1480,-50),(-94,1464,-35),(-100,1441,-13),(-85,1424,-11),
                       (-86,1405,12),(-123,1398,26),(-159,1378,47),(-162,1353,57),(-143,1339,55)]),
 ('fall',6.35,.54,-5.74,[(-36,1379,39),(-44,1360,74),(-58,1341,91),(-69,1313,102),
                       (-72,1296,115),(-60,1271,129),(-62,1251,146),(-75,1234,146),
                       (-89,1213,132),(-88,1196,119),(-79,1184,114),(-73,1173,122)]),
 ('fall',5.24,.50,4.7,[(-33,1366,62),(-28,1356,83),(-28,1344,102),(-39,1322,112),
                       (-66,1299,121),(-87,1281,114),(-93,1259,115),(-82,1230,131),
                       (-62,1210,149),(-45,1204,148),(-38,1196,134)]),
 ('fall',3.8,.61,-4.17,[(-44,1373,41),(-33,1352,72),(-36,1331,103),(-49,1311,121),
                       (-45,1292,134),(-27,1275,143),(-24,1253,158),(-45,1225,156),
                       (-65,1208,147),(-73,1191,141),(-65,1169,136),(-53,1164,131)]),
]

PARENTS={'outer':('Cascade',3),'fall':('Cascade',4),'wake_l':('Current',3),
         'wake_r':('Rapids',3),'lift_l':('Rapids',0),'lift_r':('Rapids',1)}


def roots(doc,source,sides):
    """Return a centre inside a specific mother lock, plus its skin."""
    from lay import offset
    pool=[]
    for key in ('Rim','Temples','Cascade','Current','Rapids','Nape'):
        ref=np.load(source/(key+'.npz'))
        for q in doc['locks'][key]:
            n,m,j=q['rings'],q['sides'],q['begin']
            if m<6:continue
            section=ref['pose'][j:j+n*m].reshape(n,m,3)
            move=offset(section,sides)
            centre=section.mean(1)+move
            r=norm(section-section.mean(1)[:,None]).mean(1)
            weights=ref['weights'][j:j+n*m].reshape(n,m,-1).mean(1)
            for x,w,b in zip(centre,weights,r):
                if b>2.5:pool.append((x,w,float(b)))
    pos=np.stack([p[0] for p in pool])
    rad=np.stack([p[2] for p in pool])
    def seat(near):
        i=np.argmin(norm(near-pos)-.33*rad)
        anchor,w,r=pool[i]
        delta=near-anchor
        u=min(norm(delta),.32*r)
        return anchor+unit(delta)*u,w
    return seat


def uptake(doc,source):
    result={}
    for name,(key,j) in PARENTS.items():
        d=np.load(source/(key+'.npz'))
        q=doc['locks'][key][j]
        n,m,i=q['rings'],q['sides'],q['begin']
        sl=slice(i,i+n*m)
        y=d['pose'][sl,1].reshape(n,m).mean(1)
        groups=d['weights'][sl].reshape(n,m,-1).mean(1)
        order=np.argsort(y)
        result[name]=(y[order],groups[order])
    def transport(link,height):
        if link=='ear':
            w=np.zeros((len(height),len(doc['bones'])))
            ratio=fade(height,1390.,1505.)*.81+.19
            w[:,doc['bones'].index('OnHead')]=ratio
            w[:,doc['bones'].index('OnSpine2')]=1.-ratio
            return w
        y,g=result[link]
        return np.stack([np.interp(height,y,v) for v in g.T],axis=1)
    return transport


def section(v):
    """Rotation-minimising frame so the brush line does not flip at an inflection."""
    tangent=unit(np.gradient(v,axis=0))
    bank=unit(np.cross(tangent[0],[0.,0.,1.]))
    left=[bank]
    for a,b in zip(tangent,tangent[1:]):
        half=unit(a+b)
        bank=bank-2.*half*np.dot(bank,half)
        left.append(unit(bank))
    return np.array(left),np.cross(tangent,left)


def lock(fig,i,k,high,transport,matrices,seat):
    from tresses import make
    name,r,value,twist,points=fig
    p=np.asarray(points,float)
    anchor,root=seat(p[0])
    length=np.r_[0.,np.cumsum(norm(np.diff(p,axis=0)))]
    n=int(np.ceil(length[-1]/(2.3 if high else 6.8)))+1
    n=max(n,len(p)*3)
    wisp=k>0
    t=np.linspace(0.,1.,n)
    phase=i*2.377
    # Each narrow strand takes a different route across the broad stroke.
    frac=1.-(.082+.099*np.sin(phase+k))*(k>0)
    q=CubicSpline(length/length[-1],p,bc_type='natural')(t*frac)
    if wisp:
        u,v=section(q)
        side=1 if k%2 else -1
        lift=fade(t,.0,.25)*(.64+.36*fade(t,1.,.78))
        out=r+.84*k+1.9*np.sin(t*(6.+k)+phase*k)
        b=(out+4.3*bell(t-(.32+.12*k),.19))*(.56 if name=="ear" else 1.)
        q+=u*(side*b*lift)[:,None]+v*(lift*(.77*r+3.*np.sin(t*11.-phase)))[:,None]
        r*=.291 if k==1 else .125 if k==2 else .073
        value+=.06*k
    tied=fade(t*length[-1],43.,0.)[:,None]
    q+=tied*(anchor-q[0])
    weights=transport(name,q[:,1])*(1.-tied)+root*tied
    u,v=section(q)
    sides=(21 if high else 8) if r>1.7 else (10 if high else 5) if r>.55 else (6 if high else 3)
    a=np.linspace(0.,2.*np.pi,sides+1)
    curl=twist*t+phase+.49*np.sin(5.3*t+.2*phase)
    h=(.41+.59*fade(t,0.,.18))*(.79+.16*np.sin(8.*t+phase)+.17*np.sin(t*15.-phase*.6))
    h*=np.maximum(.023,(1.-t**1.55)**.73)
    side=np.cos(curl)[:,None]*u+np.sin(curl)[:,None]*v
    out=np.cos(curl)[:,None]*v-np.sin(curl)[:,None]*u
    rib=np.cos(5.*a[None,:]+2.3*np.sin(t[:,None]*3.2))
    width=h[:,None]*r*(1.+(.04 if wisp else .093)*rib)
    cross=side[:,None,:]*np.cos(a)[None,:,None]+out[:,None,:]*np.sin(a)[None,:,None]*(.78 if wisp else .52)
    grid=q[:,None,:]+cross*width[:,:,None]
    tint=value+.036*rib+.045*np.cos(2.*a[None,:]+.42*phase)-.115*fade(t,.24,.0)[:,None]
    d=make(grid,weights,tint,phase%1.)
    origin=np.einsum('ij,ijk->ik',d['w'],matrices[d['joints'],:3,3])
    delta=d['rest']-origin[:,[0,2,1]]*[1000.,1000.,-1000.]
    d['rest']=rest_offset(delta,d['joints'],d['w'],matrices)
    d['n']=unit(np.einsum('ij,ijk->ik',d['w'],
        np.einsum('ijkl,ik->ijl',matrices[d['joints'],:3,:3],d['n'][:,[0,2,1]]*[1.,-1.,1.])))[:,[0,2,1]]*[1.,1.,-1.]
    return d


def spray(doc,source,path,matrices,high,out,cloth=None):
    from tresses import combine
    from lay import envelopes
    transport=uptake(doc,source)
    seat=roots(doc,source,envelopes(cloth or path))
    for key,figures in [('Tendril',FRONT),('Foam',BACK)]:
        parts=[]
        for i,fig in enumerate(figures):
            if key=="Tendril" and i in (2,9):continue
            count=([3,1,0,3,4,2,3,2,3,0,1,2,2,2] if key=="Tendril" else [4,3,3,3,3,2,2,2])[i]
            for k in range(count):parts.append(lock(fig,i,k,high,transport,matrices,seat))
        combine(parts,matrices,path,key)
        out['locks'].append(key)
BACK=[
 ('wake_l',5.9,.55,3.1,[(109,1532,-120),(107,1509,-125),(125,1488,-124),(138,1466,-136),(136,1440,-155),
                         (119,1416,-171),(100,1393,-183),(101,1372,-191),(124,1346,-204),(137,1325,-216),
                         (133,1303,-212),(115,1277,-192),(110,1248,-188),(128,1203,-196),(125,1182,-182)]),
 ('wake_r',5.,.49,-3.6,[(-24,1512,-159),(-42,1473,-164),(-41,1440,-148),(-27,1413,-136),(-32,1382,-170),
                       (-53,1351,-186),(-63,1319,-196),(-54,1294,-194),(-32,1269,-186),(-37,1232,-183),
                       (-64,1192,-192),(-65,1166,-183),(-54,1142,-172),(-60,1120,-167),(-72,1117,-161)]),
 ('lift_l',4.6,.68,2.7,[(74,1501,-176),(83,1474,-191),(74,1434,-199),(47,1403,-208),(50,1372,-225),
                         (74,1334,-218),(74,1311,-202),(48,1272,-212),(19,1236,-238),(21,1208,-226),
                         (55,1179,-199),(70,1157,-210),(74,1130,-199),(49,1096,-192),(55,1071,-191)]),
 ('lift_r',3.5,.59,2.1,[(19,1493,-176),(2,1466,-190),(-20,1441,-196),(-9,1407,-213),
                         (22,1364,-224),(11,1317,-209),(-17,1291,-196),(-33,1260,-207),(-25,1233,-221),
                         (-8,1210,-207),(-9,1174,-185),(-30,1149,-193),(-22,1127,-194),(9,1093,-182),
                         (7,1074,-172)]),
 ('wake_l',3.8,.58,-2.,[(94,1469,-148),(112,1434,-171),(140,1400,-174),(136,1352,-188),(109,1322,-219),
                        (74,1272,-201),(62,1233,-188),(82,1208,-196),(106,1186,-188),(101,1149,-177),
                        (91,1129,-188),(99,1110,-185),(115,1103,-177)]),
 ('lift_r',2.4,.74,1.2,[(23,1488,-182),(46,1447,-205),(37,1402,-229),(9,1375,-239),(-10,1342,-227),
                        (4,1280,-217),(31,1241,-230),(24,1199,-217),(-14,1150,-191),(-2,1104,-189),
                        (21,1072,-184),(18,1054,-172)]),
 ('lift_l',2.36,.67,-4.1,[(90,1504,-168),(107,1485,-173),(123,1445,-166),(116,1404,-201),(89,1373,-226),
                        (58,1343,-227),(56,1305,-217),(80,1265,-205),(82,1242,-211),(63,1219,-221),
                        (51,1193,-206),(66,1163,-200),(92,1157,-194)]),
 ('wake_r',2.04,.65,2.8,[(-18,1508,-154),(-29,1473,-165),(-14,1435,-187),(-33,1393,-202),
                        (-64,1353,-182),(-71,1313,-181),(-51,1273,-202),(-35,1239,-211),(-37,1190,-202),
                        (-59,1156,-185),(-76,1119,-172),(-66,1094,-158),(-52,1099,-161)]),
]

