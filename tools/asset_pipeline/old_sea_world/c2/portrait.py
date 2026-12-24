"""Continue the existing neck, parting, asymmetric braid and cheek locks.
Nothing above the base of the neck on the C1 face is resculpted here.
"""
import bpy
from math import cos, sin, pi
import build
from waves import locks
from atelier import (Cage, V, X, Y, Z, EYES, SIDES, MM, bpos, point, dye,
                     mix, bell, satin, cord, orb, finish, line, path, ring)

def adapt(o):
    tag=o.name.split('.')[0]
    key={'Face':'Skin','Canthi':'Skin','Lids':'Lash','Eye':'Sclera',
         'Gaze':'Iris','Brows':'Brow','Hair':'Honey'}[tag]
    mat=o.data.materials
    mat[0]=dye(key)
    if tag=='Gaze':
        mat[1],mat[2]=dye('Edge'),dye('Pupil')
    if tag=='Hair':
        if any(s in o.name for s in ['Underlay','Side']):
            mat[0]=dye('Amber')
        elif 'Temples' in o.name or 'Wisps' in o.name:
            mat[0]=dye('Ochre')
    o['deform']='Head'
    # Bake the eye centres and height into the same bind space as the body.
    center=point(o.location)
    o.location=(0,0,0)
    if tag=='Face':
        o['deform']='Neck'
        # Use the two existing lip loops for a soft boundary between swatches.
        tone=mat[0].copy()
        tone.name='C2 | Portrait'
        mat[0]=tone
        colors=o.data.color_attributes.new(name='Wash',type='FLOAT_COLOR',domain='POINT')
        o.data.color_attributes.active_color=colors
        nodes=tone.node_tree.nodes
        vcol=nodes.new('ShaderNodeVertexColor')
        vcol.layer_name='Wash'
        tone.node_tree.links.new(vcol.outputs['Color'],nodes['Principled BSDF'].inputs['Base Color'])
        tags={o.vertex_groups[k].index for k in ('Cupid bow','Lower lip')}
        base=V(dye('Skin').diffuse_color[:3])
        lip=V(dye('Lip').diffuse_color[:3])
        for v in o.data.vertices:
            x,y,z=point(v.co)
            amount=max([g.weight for g in v.groups if g.group in tags] or [0])
            amount*=satin((28-abs(x))/11)
            warm=bell(abs(x)-37,22)*bell(z+25,16)*satin((y-44)/20)
            tint=mix(base,lip,amount)+V((.024,-.053,-.023))*warm
            colors.data[v.index].color=(*tint,1.)
    cascade='Cascade' in o.name or '.Side' in o.name or '.Wisps' in o.name
    if cascade:
        o['deform']='Curl'
    for v in o.data.vertices:
        x,y,z=point(v.co)+center
        if tag=='Face' and z<-193:
            # Carry the small end of the C1 bust down into the linen collar.
            t=satin((-z-193)/33)
            y+=t*(28 if y>0 else -5)*satin(abs(y)/45)
            z-=t*(64-26*satin(abs(x)/144))
            x*=1-.075*t
        if cascade and z<-48:
            back=satin((19-y)/54)
            side=satin((-x-25)/38)*satin((y-1)/40)
            turn=satin((-z-51)/92)
            drop=satin((-z-102)/109)
            # Pull the lower hair clear of the rolled mantle on the shoulders.
            z-=drop*(74*back+57*side)
            y+=turn*(side*25-back*(14+47*drop)) + side*42*drop
            x+=side*(-17*turn-11*drop)
            y-=turn*bell(x,57)*9
        v.co=bpos((x,y,z+EYES))
    o.data.update()

def mane(hair):
    # The longer locks overlap the old, shorter ones. Each rhythm changes
    # width, section, pitch and direction on the way from the braid to the tip.
    rear=[
      [(12,-107,-36,9,6,4),(2,-118,-90,21,14,-9),(17,-139,-146,26,15,-25),
       (23,-158,-174,26,15,-13),(7,-169,-211,24,17,16),(-4,-177,-244,23,15,34),
       (9,-179,-277,22,14,-8),(27,-170,-308,21,15,-36),(25,-154,-339,19,13,-12),
       (2,-147,-375,18,11,26),(-7,-145,-406,11,8,41),(-2,-151,-438,7,5,12),
       (12,-149,-456,2,2,-33),(19,-135,-459,.22,.23,-39)],
      [(28,-112,-73,4,3,19),(40,-126,-117,15,15,25),(49,-142,-142,19,15,8),
       (46,-157,-180,21,17,-9),(23,-168,-226,24,19,-43),(26,-163,-263,24,15,-15),
       (49,-146,-297,18,13,22),(52,-133,-330,17,14,32),(32,-127,-363,12,10,-11),
       (20,-123,-393,9,6,-32),(31,-120,-415,7,5,13),(45,-138,-425,2,2,43),
       (50,-141,-423,.22,.2,53)],
      [(49,-84,-89,6,5,36),(65,-103,-136,20,14,8),(71,-116,-172,21,16,-18),
       (57,-123,-213,18,15,-37),(55,-129,-253,17,13,-14),(73,-121,-281,13,10,19),
       (78,-104,-303,12,10,45),(65,-112,-331,11,8,-4),(54,-117,-356,8,5,-16),
       (63,-115,-379,4,3,8),(75,-111,-381,.22,.2,39)],
      [(6,-129,-91,3,2,8),(25,-143,-134,13,8,15),(24,-162,-170,14,10,26),
       (-6,-186,-209,13,10,-26),(-14,-196,-234,10,7,10),(2,-190,-269,9,6,25),
       (17,-192,-296,9,5,-5),(14,-175,-320,7,4,-19),(-8,-168,-344,6,4,21),
       (-12,-158,-368,4,2,5),(-3,-156,-387,1,1,35),(4,-160,-388,.2,.2,52)]]
    for sign,suffix in SIDES:
        for k,guide in enumerate(rear):
            c=Cage()
            pts=[]
            for j,(x,y,z,w,h,r) in enumerate(guide):
                t=j/(len(guide)-1)
                x+=sign*(13*sin(9.4*t+k)*sin(t*pi)+5.7*cos(15*t+k))
                y+=sign*(8*sin(12*t+k+.6)+6*sin(t*pi))
                z+=sign*t*(23+7*k)
                pts.append((x,y,z+EYES,w,h,r+sign*12*sin(k+9*t)))
            locks(pts,sign,304+11*sign+k,c,'back',2)
            finish(c,'Ringlets.'+str(k)+suffix,['Honey','Amber','Honey','Ochre'][k],
                   hair,'Curl')
    front=[
      [(69,50,-119,3,4,-12),(92,75,-163,17,12,23),(111,86,-187,19,16,33),
       (119,100,-213,18,14,8),(106,137,-244,18,13,-9),(97,159,-277,19,12,-31),
       (105,169,-309,20,12,-48),(130,162,-340,18,13,6),(135,146,-364,15,12,36),
       (114,142,-397,14,9,52),(102,149,-426,10,7,23),(112,153,-448,7,3,-6),
       (128,147,-455,2,1,-47),(133,139,-451,.28,.2,-69)],
      [(94,49,-91,4,3,-29),(106,72,-135,13,10,31),(104,90,-161,15,11,51),
       (85,111,-204,16,13,11),(83,145,-241,15,12,-26),(102,161,-265,18,14,-21),
       (119,154,-293,16,12,8),(115,170,-324,14,10,25),(96,178,-353,12,8,-5),
       (94,172,-376,10,8,-26),(104,158,-401,6,4,-4),(120,147,-399,3,2,22),
       (125,146,-387,.12,.12,46)],
      [(86,63,-125,3,2,12),(75,85,-168,10,7,3),(87,119,-200,13,8,-18),
       (114,146,-232,12,9,-27),(128,147,-256,10,8,23),(126,166,-291,9,7,38),
       (104,183,-317,8,5,-13),(101,184,-347,7,4,-31),(113,177,-369,5,4,13),
       (120,163,-389,2,1,67),(118,156,-399,.23,.22,76)]]
    for i,g in enumerate(front):
        c=Cage()
        locks([(x,y,z+EYES,w,h,r) for x,y,z,w,h,r in g],-1,422+i,c,'forelock',3)
        finish(c,'Corkscrew.'+str(i),['Honey','Amber','Ochre'][i],hair,'Curl')

def jewels(group):
    for sign,suf in SIDES:
        c=Cage()
        anchor=V((71.7*sign,4.5,EYES-44))
        dir=V((.094*sign,.148,-1)).normalized()
        orb(c,anchor,(3.1,3.2,3.1))
        cord(c,[anchor+dir*t for t in (0,9,17)],.78,8,X)
        for i in (7,13,18):
            orb(c,anchor+dir*i,(1.96,1.96,2.27))
        finish(c,'Drop.Gilt'+suf,'Gilt',group,'Head',1)
        c=Cage()
        p=anchor+dir*25
        c.strip([[p+V((r*cos(t),r*sin(t),z)) for t in ring(16)]
                 for z,r in [(-7,0),(-6.5,2.4),(-5.3,4.62),(-2.7,5.7),(.9,5.3),
                             (4.9,3.3),(7.1,2),(7.5,0)]],True)
        finish(c,'Drop.Pearl'+suf,'Pearl',group,'Head',1)

def make():
    scene=build.make()
    for obj in list(scene.objects):
        adapt(obj)
    mane(bpy.data.collections['04 | Hair'])
    jewels(build.group('05 | Earrings'))
    return scene

