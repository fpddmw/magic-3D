"""Primary tensions and compression on the actual garments, before secondary detail.

Normalised coordinates follow the material through cutting and fitting. Width
and height are in millimetres. The front and back of the underskirt have their
own grain. Sleeve wrist and elbow are different on the two sides of 05.
"""
import bpy
import numpy as np
from scipy.interpolate import LinearNDInterpolator
from scipy.spatial import cKDTree
from studio import drape, fitting, multires, native, tailoring


# (load line, half width, crest height, path along the cut)
LINES={
"E1":[
    ("颈侧",39,7.3,[(.035,.005),(.094,.171),(.094,.296),(.107,.463),(.105,.70)]),
    ("肩扣 · 向腋前分量",55,10.,[(.288,.002),(.266,.187),(.245,.364),(.214,.55),(.167,.722)]),
    ("过胸廓 · 落到右腰",68,16.,[(.362,.012),(.494,.226),(.509,.423),(.563,.598),(.678,.785),(.824,.966)]),
    ("右侧掖入",49,10.,[(.633,.028),(.861,.315),(.843,.46),(.772,.63),(.866,.776),(.91,.903)]),
    ("右肋受压",47,7.,[(.268,.587),(.354,.75),(.538,.92)])],
"F1":[
    ("左肩 · 过肩胛",60,9.,[(.242,.053),(.232,.249),(.21,.365),(.147,.45),(.09,.583)]),
    ("肩下放量",69,13.,[(.621,.177),(.559,.317),(.486,.454),(.319,.57),(.354,.689),(.341,.804)]),
    ("游边的弧线",66,11.,[(.948,.22),(.823,.386),(.797,.496),(.856,.69),(.80,.837),(.813,.934),(.84,1.)]),
    ("腰袢 · 挤压后展开",83,12.,[(.038,.595),(.154,.714),(.148,.86),(.211,1.)]),
    ("离开右髋",94,13.,[(.472,.605),(.566,.771),(.49,.87),(.462,.995)])],
"F2":[
    ("肩胛间的悬褶",70,15.,[(.008,.067),(.214,.265),(.506,.37),(.735,.33),(.99,.04)]),
    ("背中受重",59,9.,[(.108,.308),(.38,.61),(.588,.695),(.821,.57),(.995,.336)])],
"G1":[
    ("肩鞍向前",58,10.,[(.107,.011),(.11,.215),(.125,.423),(.104,.636),(.179,.839)]),
    ("锁骨到肘外",64,14.,[(.395,.021),(.358,.208),(.332,.388),(.274,.594),(.257,.706)]),
    ("肩后舒展",87,13.,[(.721,.038),(.676,.261),(.622,.382),(.57,.493),(.536,.707)]),
    ("臂内暗袢",61,10.5,[(.121,.928),(.227,.784),(.40,.592),(.638,.507),(.817,.314)]),
    ("肘后折向长角",83,16.,[(.21,.644),(.416,.639),(.541,.718),(.628,.816),(.718,.937),(.748,1.)]),
    ("悬边放量",66,15.,[(.17,.999),(.30,.895),(.431,.866),(.49,.933),(.536,1.)]),
    ("肩后下放",69,11.,[(.685,.46),(.798,.614),(.853,.788),(.899,.98)])],
"G2":[
    ("从肩过上臂",74,16.,[(.293,.006),(.312,.174),(.317,.317),(.251,.475),(.163,.627)]),
    ("肩鞍外翻",69,11.,[(.496,.019),(.523,.151),(.521,.301),(.434,.425),(.267,.567)]),
    ("后根舒展",89,12.,[(.863,.057),(.781,.217),(.705,.353),(.662,.531)]),
    ("肘前压褶",64,14.,[(.132,.792),(.323,.628),(.526,.521),(.731,.414)]),
    ("臂袢以下",76,14.,[(.148,.976),(.348,.755),(.493,.741),(.609,.805),(.684,.898),(.742,.997)]),
    ("长角游边",61,13.,[(.214,.962),(.358,.88),(.442,.895),(.525,.999)]),
    ("肘后展开",82,14.,[(.534,.483),(.666,.577),(.741,.67),(.814,.822),(.86,.993)])],
"C1":[
    ("内襟口",87,10.,[(.033,.8),(.046,.571),(.057,.307),(.04,.078),(.027,.0)]),
    ("承手处以下",96,11.,[(.205,.51),(.187,.347),(.18,.148),(.149,.0)]),
    ("后侧重力",98,14.,[(.72,.74),(.66,.495),(.547,.252),(.515,.0)]),
    ("背向内折",93,9.,[(.812,.713),(.812,.49),(.751,.283),(.69,.04)])],
"C2":[
    ("背覆离胯",86,10.,[(.294,.653),(.274,.538),(.192,.366),(.144,.178),(.125,.0)]),
    ("侧摆展开",104,15.,[(.341,.602),(.416,.456),(.411,.259),(.352,.0)]),
    ("前跨牵向内裙",111,13.,[(.803,.682),(.803,.553),(.763,.362),(.701,.19),(.62,.0)]),
    ("前口斜线",91,15.,[(.986,.66),(.982,.546),(.926,.346),(.84,.156),(.794,.017)])],
"C3":[
    ("侧挂",77,13.,[(.253,.722),(.264,.45),(.218,.259),(.188,.0)]),
    ("手侧放量",84,11.,[(.461,.486),(.528,.34),(.493,.169),(.505,.0)]),
    ("后侧游边",72,9.,[(.797,.27),(.783,.176),(.827,.025)])],
"C4":[
    ("右上襟过髋",98,19.,[(.878,.689),(.847,.546),(.722,.342),(.598,.207),(.415,.077),(.214,.005)]),
    ("托住外缘",87,15.,[(.994,.458),(.935,.31),(.85,.17),(.728,.055),(.656,.012)]),
    ("髋下",84,12.,[(.519,.736),(.445,.556),(.30,.34),(.103,.094)])],
"C5":[
    ("掖在腰带下",68,9.,[(.753,.535),(.651,.363),(.463,.306),(.319,.214),(.116,.044)]),
    ("抽向左髂",55,5.,[(.303,.585),(.448,.484),(.586,.491),(.725,.723)])],
"C6":[
    ("背回片落线",89,13.,[(.436,.761),(.376,.536),(.315,.35),(.246,.134),(.22,.005)]),
    ("放松的后角",108,15.,[(.722,.731),(.82,.588),(.781,.366),(.703,.219),(.575,.053),(.517,.004)]),
    ("掩住左后开边",85,10.,[(.945,.68),(.93,.543),(.943,.276),(.944,.038)])]}


def ramp(z):
    z=np.clip(z,0.,1.)
    return z*z*(3.-2.*z)


def linework(d,rec,k,tag,paper):
    i,j=rec["curves"]["panels"][tag]["range"]
    uv=d["uv"][i:j]
    interpolate=LinearNDInterpolator(uv,d["flat"][i:j])
    for name,r,h,path in paper:
        coords=interpolate(path)
        lost=np.any(~np.isfinite(coords),axis=1)
        if lost.any():
            coords[lost]=d["flat"][i+cKDTree(uv).query(np.asarray(path)[lost])[1]]
        # The pinned side tapers to zero. On a free edge extend the path
        # a little past the cutting line so that a fold can end in silhouette.
        if (k[0] in "GF" and path[-1][1]>.957) or (k[0]=="C" and path[-1][1]<.027):
            tangent=coords[-1]-coords[-2]
            coords=np.vstack([coords,coords[-1]+tangent/np.linalg.norm(tangent)*(.72*r)])
        if k=="G2" and name in ("臂袢以下","长角游边"):
            first=coords[0]-coords[1]
            coords=np.vstack([coords[0]+first/np.linalg.norm(first)*(.45*r),coords])
        scale=dict(B=1.,C=.90,E=.83,F=.89,G=.87)[k[0]]
        yield dict(name=name,path=coords.round(4).tolist(),width=r*scale,height=h,
                   valley=.39,pinch=.13,taper=.126,curved=True,panel=tag,smooth=1)


def major(k,d,rec):
    q=d["xyz"].copy()
    if k[0]=="D":return q,[]
    if k=="B1":
        patterns={"fore":[
            ("前跨旁的长褶",91,6.,[(.584,.61),(.583,.327),(.579,.105),(.567,0.)]),
            ("前跨回折",80,5.,[(.511,.45),(.454,.263),(.409,.035)])],
            "aft":[("跟后放量",89,6.,[(.503,.57),(.49,.274),(.433,.029)])]}
    else:
        patterns={k:LINES[k]}
    sample=native.mesh(bpy.context.scene,"原解-"+k,q,d["tri"],[])
    design=[]
    delta=np.zeros_like(q)
    for key,paper in patterns.items():
        for op in linework(d,rec,k,key,paper):
            delta+=tailoring.crease(sample,rec,d,op)
            design.append(op)
    multires.discard(sample)
    away=cKDTree(d["flat"][d["pin"]>.98]).query(d["flat"])[0]
    free=fitting.average(ramp((away-1.)/49.)[:,None],d["mapping"])
    delta=drape.fair(delta,d["tri"],np.full(len(q),.29),1)
    normals=np.zeros_like(q)
    a,b,c=d["tri"].T
    face=-np.cross(q[b]-q[a],q[c]-q[a])
    for ix in (a,b,c):np.add.at(normals,ix,face)
    normals/=np.maximum(1.e-6,np.linalg.norm(normals,axis=1)[:,None])
    # Weight takes a crest below its root. Keep the upward-facing side
    # longer and put the steeper flank underneath the overhang.
    gravity=normals*normals[:,2,None]-[0.,0.,1.]
    ridge=np.einsum('ij,ij->i',delta,normals)
    amount=.68 if k[0]=="G" else (.61 if k[0]=="E" else .44)
    delta+=gravity*(ridge*amount)[:,None]
    if k=="F1":
        free*=ramp((1388.-q[:,2,None])/108.)
    if k=="G1":
        free*=ramp((1384.-q[:,2,None])/52.)
    # Individual hem turns associated with the major fold above it.
    u,v=fitting.average(d["uv"],d["mapping"]).T
    if k[0]=="G":
        rim=ramp((v-.638)/.362)
        buff=lambda a,w:np.exp(-((u-a)/w)**2)
        empty=k=="G1"
        sign=1 if empty else -1
        delta[:,0]+=rim*sign*(buff(.41,.071)*15.-buff(.657,.065)*11.+buff(.85,.067)*14.)
        delta[:,1]+=rim*(buff(.38,.083)*12.-buff(.54,.086)*14.-buff(.879,.058)*9.)
        delta[:,2]+=rim*(buff(.44,.062)*15.-buff(.536,.056)*7.-buff(.895,.047)*7.)
        if not empty:
            delta[:,1]-=ramp((v-.595)/.398)*ramp((u-.224)/.449)*22.
            delta[:,2]+=ramp((v-.31)/.23)*buff(.467,.173)*np.exp(-((v-.60)/.148)**2)*18.
    if k=="C2":
        delta[:,0]-=ramp((u-.786)/.213)*ramp((.467-v)/.296)*15.
        delta[:,2]+=ramp((u-.72)/.265)*ramp((.313-v)/.301)*19.
    if k=="C3":
        delta[:,0]+=ramp((.282-u)/.278)*ramp((.389-v)/.331)*8.
    if k=="C4":
        delta[:,0]-=np.exp(-((u-.317)/.17)**2)*np.exp(-((v-.078)/.171)**2)*6.
    return q+delta*free,design

