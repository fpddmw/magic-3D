"""Temporary C2 posing armature, in rest space. Rigid parts use exactly
one joint. Panels interpolate between adjoining stations on the garment."""
from math import atan2, sin, cos, pi, floor
import bpy
from atelier import (V, X, Y, Z, bpos, point, SIDES, GRIP, HIP, TAU, SHOULDER,
                     ELBOW, WRIST, ANKLE, KNEE, PELVIS, satin, mix)

SECTIONS=16
LEVELS=(734,489,158)
SIDE={-1:'Right',1:'Left'}
ROOT='Hips'

def panel(i,j):
    return 'Skirt_%02d_%d'%(i%SECTIONS,j)

def layout():
    bones={ROOT:(None,(0,0,HIP)), 'Spine':(ROOT,(0,0,1050)),
           'Chest':('Spine',(0,-4,1228)), 'Neck':('Chest',(0,-15,1436)),
           'Head':('Neck',(0,-8,1532))}
    for s,_ in SIDES:
        side=SIDE[s]
        bones[side+'UpperLeg']=(ROOT,PELVIS[s])
        bones[side+'LowerLeg']=(side+'UpperLeg',KNEE[s])
        bones[side+'Foot']=(side+'LowerLeg',ANKLE[s])
        bones[side+'Shoulder']=('Chest',(s*49,-11,1417))
        bones[side+'UpperArm']=(side+'Shoulder',SHOULDER[s])
        bones[side+'LowerArm']=(side+'UpperArm',ELBOW[s])
        bones[side+'Hand']=(side+'LowerArm',WRIST[s])
        bones[side+'Bell']=(side+'LowerArm',ELBOW[s]+V((s*68,67,-229)))
    bones['StaffGrip']=('RightHand',GRIP)
    bones['LockFront']=('Chest',(-87,102,1423))
    bones['LockBack']=('Chest',(0,-122,1459))
    for i in range(SECTIONS):
        a=i*TAU/SECTIONS
        for j,h in enumerate(LEVELS):
            bones[panel(i,j)]=(ROOT if not j else panel(i,j-1),(190*sin(a),154*cos(a),h))
    return {name:(parent,bpos(p)) for name,(parent,p) in bones.items()}

def blend(src,dst,t):
    if t<=.00001:
        return src
    if t>=.99999:
        return dst
    out={k:w*(1-t) for k,w in src.items()}
    for k,w in dst.items():
        out[k]=out.get(k,0)+w*t
    return out

def one(k):
    return {k:1.}

def interval(x,lo,hi):
    return satin((x-lo)/(hi-lo))

def trunk(z):
    if z<1190:
        return blend(one(ROOT),one('Spine'),interval(z,962,1158))
    return blend(one('Spine'),one('Chest'),interval(z,1190,1340))

def cloth_weight(p):
    if p.z>945:
        return trunk(p.z)
    a=(atan2(p.x,p.y*1.196)/TAU*SECTIONS)%SECTIONS
    i=floor(a)
    def row(j):
        if j<0:
            return one(ROOT)
        return {panel(i,j):1-a+i,panel(i+1,j):a-i}
    for j,z in enumerate(LEVELS):
        if p.z>=z:
            prev=LEVELS[j-1] if j else 945
            t=(prev-p.z)/(prev-z)
            return blend(row(j-1),row(j),mix(t,satin(t),.13))
    return row(2)

def assign(label,p,name):
    x,y,z=p
    if label=='Neck' or label=='Curl':
        neck=blend(one('Chest'),one('Neck'),interval(z,1414,1494))
        primary=blend(neck,one('Head'),interval(z,1489,1530))
        if label=='Neck':
            return primary
        return blend(primary,one('LockFront' if y>0 else 'LockBack'),interval(z,1432,1226))
    if label=='Trunk':
        return trunk(z)
    if label in ('Skirt','Mantle'):
        return cloth_weight(p)
    if not label.endswith(('.L','.R')):
        return one(label)
    s=1 if label.endswith('.L') else -1
    side=SIDE[s]
    target=label.split('.')[0]
    if target in ('Foot','Hand'):
        return one(side+target)
    if target in ('Boot','Leg'):
        foot=one(side+'Foot')
        shin=one(side+'LowerLeg')
        thigh=one(side+'UpperLeg')
        if z<287:
            return blend(foot,shin,interval(z,89,219))
        if z<741:
            return blend(shin,thigh,interval(z,410,581))
        return blend(thigh,one(ROOT),interval(z,806,964))
    upper=one(side+'UpperArm')
    lower=one(side+'LowerArm')
    fore=(WRIST[s]-ELBOW[s])
    t=(p-ELBOW[s]).dot(fore)/fore.length_squared
    if name.startswith('Sleeve.Cuff') or name.startswith('Fit.Forearm'):
        return blend(blend(upper,lower,interval(t,-.18,.187)),one(side+'Hand'),interval(t,.86,1.1))
    if target=='Bell':
        elbow=blend(upper,lower,interval(t,-.22,.21))
        # Different bells. The right edge drops vertically from a raised
        # forearm. The left return follows the elbow, then floats off it.
        d=(1112-z)/427 if s<0 else (924-z)/352
        return blend(elbow,one(side+'Bell'),interval(d,0,1))
    base=blend(upper,lower,interval(z,1173,1055))
    if target=='Yoke':
        base=blend(upper,one(side+'Bell'),interval(z,1190,899)*.51)
    if z>1310:
        shoulder=blend(one('Chest'),one(side+'Shoulder'),interval(abs(x),103,161))
        base=blend(base,shoulder,interval(z,1310,1420))
        if target=='Yoke':
            base=blend(base,one('Chest'),interval(abs(x),186,108)*interval(z,1210,1390))
    return base

def create(scene,group):
    data=bpy.data.armatures.new('Drape study')
    rig=bpy.data.objects.new('Figure',data)
    group.objects.link(rig)
    bpy.context.view_layer.objects.active=rig
    rig.select_set(True)
    bpy.ops.object.mode_set(mode='EDIT')
    for name,(parent,p) in layout().items():
        b=data.edit_bones.new(name)
        b.head=p
        b.tail=p+Z*(.033 if name.startswith('Skirt') else .065)
        b.roll=0
        if parent:
            b.parent=data.edit_bones[parent]
    bpy.ops.object.mode_set(mode='OBJECT')
    data.display_type='STICK'
    rig.show_in_front=False
    bpy.context.view_layer.update()
    return rig

def bind(o,rig):
    label=o.get('deform')
    if not label:
        return
    weights={}
    for v in o.data.vertices:
        influence=assign(label,point(v.co),o.name)
        entries=sorted(influence.items(),key=lambda pair:-pair[1])[:4]
        total=sum(w for _,w in entries if w>.0001)
        for bone,w in entries:
            if w>.0001:
                assert rig.data.bones.get(bone) is not None, (o.name,bone)
                value=round(w/total,5)
                weights.setdefault((bone,value),[]).append(v.index)
    for (bone,value),indices in weights.items():
        g=o.vertex_groups.get(bone) or o.vertex_groups.new(name=bone)
        g.add(indices,value,'REPLACE')
    o.parent=rig
    m=o.modifiers.new('C2 study','ARMATURE')
    m.object=rig
    m.use_deform_preserve_volume=False

def model(scene,group,prop):
    # Weight the joined palms after voxel unification. Other pieces keep
    # their editing cages, edge thickness and material boundaries.
    graph=bpy.context.evaluated_depsgraph_get()
    palms={o:bpy.data.meshes.new_from_object(o.evaluated_get(graph))
           for o in scene.objects if o.name.startswith('Hand.')}
    for o,mesh in palms.items():
        o.modifiers.clear()
        o.data=mesh
    rig=create(scene,group)
    for o in list(scene.objects):
        if o.type=='MESH' and o not in list(prop.objects):
            bind(o,rig)
    return rig

