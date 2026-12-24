"""Second pass over the facial planes. Retain one editable subdivision level.

All cues here are changes to the surface itself, including the labial roll
and the shallow channel between nose and cheek. Units are millimetres.
"""
import bpy
from sculpt import MM, V, satin, bell, mix


def refine(face):
    bpy.context.view_layer.objects.active=face
    mod=face.modifiers[0]
    mod.levels=1
    bpy.ops.object.modifier_apply(modifier=mod.name)
    for v in face.data.vertices:
        x,y,z=v.co/MM
        p=planes(V((x,-y,z)))
        v.co=V((p.x,-p.y,p.z))*MM
    blend_contours(face.data)
    profile(face.data)
    face.data.update()
    mod=face.modifiers.new("Finish | one level", "SUBSURF")
    mod.levels=mod.render_levels=1
    mod.show_only_control_edges=True


def blend_contours(mesh):
    """Smooth the changes from ala to cheek and from lip to mouth corner.
    Keep rim thickness by relaxing the inner return much less than the outside.
    """
    centers=[v.co/MM for v in mesh.vertices]
    masks={}
    for i,(x,y,z) in enumerate(centers):
        a=abs(x)
        if -54 < z < -24 and a < 25 and y < -72:
            power=(.78*bell(a-12,6.8)*bell(z+38.4,7.8)
                   +.26*bell(a-6,9)*bell(z+38,6.2))
            masks[i]=.59*power*(1-.69*bell(a-7,4.9)*bell(y+94,4.7)*bell(z+39,4.3))
        if -77 < z < -49 and a < 35 and y < -70:
            masks[i]=(.46*bell(a-22,7.4)*bell(z+62,6.3)
                      +.13*bell(a-8,11.7)*bell(z+56.9,4))
    adj={i:[] for i in masks}
    for edge in mesh.edges:
        a,b=edge.vertices
        if a in adj: adj[a].append(b)
        if b in adj: adj[b].append(a)
    for _ in range(5):
        old=centers[:]
        for i,neighbors in adj.items():
            avg=sum((old[j] for j in neighbors),V())/len(neighbors)
            centers[i]=mix(old[i],avg,masks[i])
    for i in masks:
        mesh.vertices[i].co=centers[i]*MM


def profile(mesh):
    """Round the philtrum, central tubercle and lower labial roll in profile."""
    for v in mesh.vertices:
        x,depth,z=v.co/MM
        y=-depth
        if y<62 or z>-38 or z<-112:
            continue
        a=abs(x)
        def dab(c,h,w,d,slope=0.0):
            return bell(a-c,w)*bell(z-h-slope*(a-c),d)*satin((y-62)/18)
        shift=1.41*dab(2.6,-49.15,8.8,3.35,-.3)
        shift+=1.27*dab(.4,-57.8,9.11,3.92,-.11)
        shift-=.39*dab(1.9,-53.4,8,1.8,-.14)
        shift+=.42*dab(9.2,-57.6,6.2,2.6,-.24)
        shift-=.31*dab(5.3,-62.4,11,2.26,-.18)
        shift-=1.67*dab(.2,-72.74,14.6,4.54,.13)
        shift+=.14*dab(6.2,-66.47,11.2,2.86,.22)
        shift-=.27*dab(1.8,-75.87,11.7,3.7,-.13)
        shift+=1.11*dab(1.4,-90.21,16.1,7.3,.15)
        v.co.y-=shift*MM


def planes(p):
    x,y,z=p
    a=abs(x)
    side=1 if x>0 else -1
    if y < 30 or z>53 or z<-125:
        return p
    def mark(u,v,w,h,s=0):
        return bell((a-u)/w)*bell((z-v-s*(a-u))/h)*satin((y-35)/28)
    # Plane changes inside and below the orbit. Keep a smooth surface
    # over the zygoma, with a shallow notch at the inner corner.
    p.y += .39*mark(16,-9.1,10,3.4,-.34) - .33*mark(18,-13,10.6,3.6,-.55)
    p.y += .24*mark(34,-10,12,4.4,.1) + .43*mark(46,-8,8,6,.23)
    p.y -= .52*mark(42,8,9.8,3.64,-.46)
    p.y += .72*mark(26,13,16,4.4,.15) + .48*mark(17,16,5,7.8,.3)
    p.y -= .98*mark(10,1,4.7,10,.21) + .43*mark(49,1,5,1.4,.07)
    p.y += 1.15*mark(43,-23,14,14,.34)
    p.y -= .21*mark(47,-40,11,18,.36)
    # Lateral nasal plane. The alar apex sits behind the tip. Soften
    # the end of the ridge down to the two separate lobules.
    p.y -= .74*mark(0,-20,10,9)
    p.y += .51*mark(2,-29.3,6,4.16)
    p.y -= .86*mark(10,-31.8,4.25,4.1,-.67)
    p.y += .56*mark(5,-33.5,2.7,3.04)
    p.y -= .58*mark(2.7,-38,5,2.21)*satin((y-93)/7)
    p.y += 1.4*mark(13,-38,3.73,4.56,-.41)
    p.y -= 1.32*mark(15.65,-34,3.06,2,-.85)
    p.y -= .96*mark(17.1,-40,1.91,4.1,.18)
    p.y -= 1.94*mark(12.83,-44.64,4.64,1.82,-.21)
    p.x += side*(1.05*mark(14.6,-39.75,2.3,4.9)*bell(y-92,5.4)
                 - .97*mark(6,-36.5,2.9,3.4)*bell(y-101,7))
    p.z -= .81*mark(11.7,-41.2,4.4,2.8,-.2)*bell(y-94.3,4.12)
    p.z += 1.09*mark(8,-40.32,2.22,2.35,-.14)*bell(y-97.4,4.9)
    p.z += .81*mark(0,-42.24,22,12)
    p.y -= .87*mark(0,-31,6,5.1)
    p.y += .69*mark(4.3,-31,3.4,4.4)-1.14*mark(8.8,-34,2.07,4.6,.11)
    p.z -= .62*mark(0,-34,6,6)*bell(y-104,4)
    p.z += .6*mark(7,-40,3,2.5)*bell(y-94.4,3.3)
    # Paired pyriform margins. Arc the wing around the lumen.
    p.z -= .31*mark(13.3,-38.3,4.1,6)*bell(y-93.4,7.8)
    p.y += .57*mark(12.1,-41.7,3.9,3.16)*bell(y-91.4,4)
    p.y -= .72*mark(14.66,-35.2,4,3.2,.0)*bell(y-94.55,3)
    p.x += side*(.5*mark(15,-40,3,3.7) - .73*mark(15.2,-36,3.6,1.8,.2))
    p.y -= .45*mark(3.25,-42.3,1.6,3.4,.14)
    p.z += .66*mark(3.66,-42,1.7,3.8,.34)
    if a < 21 and -52 < z < -23 and y > 77:
        # Fit the outside of the cartilage to a soft oval. Leave the
        # internal nasal passage and the inner edge of the sill alone.
        dx,dy,dz=(abs(p.x)-11.17)/5.34,(p.y-89.33)/6.75,(p.z+39.55)/6.24
        r=(dx*dx+dy*dy+dz*dz)**.5
        w=satin((a-8.95)/3.25)*satin((y-82)/4)*satin((1.87-r)/.79)
        adjust=.91*(1/max(.68,r)-1)*w
        p.x+=side*dx*adjust*5.34
        p.y+=dy*adjust*6.75
        p.z+=dz*adjust*6.24
        p.z-=1.84*mark(0,-41.24,4.74,6.35)
        p.y+=.54*mark(0,-40,3.25,4)
        p.y-=1.51*mark(0,-31,10,11.4)*satin((y-91)/8)
        p.y-=1.15*mark(10.3,-33.5,2.66,3.5,-1.16)
        p.z-=.8*mark(4,-38.56,2.53,4.71)
        p.z+=1.08*mark(14.5,-43,4.1,5)
        p.z+=.61*mark(6.35,-40.35,3.2,4.1)
        p.y+=.76*mark(7.6,-34.23,4.8,4.1,.35)
        p.x-=side*.56*mark(13.42,-41,4.45,6)
        p.y-=.75*mark(0,-36.1,2.87,4.9)
    # Two rounded banks from the columella, tapering at the vermilion.
    p.y += .48*mark(4.2,-50,1.65,4.8,-2) - .47*mark(0,-48.7,3.8,5)
    p.y -= .82*mark(15.7,-46,2.4,5.3,-1.47)
    p.y += .82*mark(24,-48,5.2,10,-.98)
    # Sculpt the lip boundary along its double curve, independent of colour.
    rim=-54.06+1.19*bell(a-4.9,3.6)-.023*max(0,a-5)**2
    roll=-71.78+.0168*a*a
    mask=satin((23.1-a)/5.8)*satin((y-78)/7)
    p.y += (.38*bell(z-rim,1.18)-.39*bell(z-rim-1.4,1.35))*mask
    p.y += (.75*bell(z-roll-.66,1.31)-.62*bell(z-roll+1.31,1.6))*mask
    # The upper lip leans back into the line of closure. The lower
    # lip rolls out from underneath with a gentle central depression.
    p.y += .59*mark(6,-55.55,10,1.75,-.19)
    p.y -= .39*mark(5.1,-60,12,2.62,-.15) + .43*mark(16,-61.2,7,1.94,-.48)
    p.y += .32*mark(0,-61.6,3,1.4,.12)
    p.y -= .48*mark(0,-67,4,4) + .44*mark(17,-64,6,2.31,.01)
    p.y += .42*mark(6.75,-67.1,7.3,3.7,.26)
    p.y -= .55*mark(24.4,-62,2.16,1.26,.18)
    p.y += .87*mark(26,-58.5,4.3,4,.52)
    p.y -= .43*mark(12,-76,11,4,.23)
    p.y += .61*mark(0,-92,19,8)
    p.z -= .45*mark(11,-61.55,11,4.4,-.11)
    p.z -= .8*mark(13,-64.25,10,4.1,-.1)
    p.y += .71*mark(13.66,-68,6.68,3.8,.37)
    p.y += .54*mark(10,-67.4,9,2.1,.14)
    p.z += .58*mark(8,-54,5,2.4,-.2)
    p.y -= .55*mark(0,-54,3.5,2.88)
    p.y += .85*mark(14,-55.6,6,2.28,-.55)
    p.y -= .32*mark(21,-56.84,2.3,2.6,-.44)
    p.z -= .17*mark(23,-62,7,6,.18)
    p.x -= side*1.46*mark(26,-61.5,11,8)
    p.y += 1.37*mark(0,-82,21,11)
    p.x -= side*1.04*mark(42,-73,17,19)
    p.z += 1.57*mark(0,-107,35,9)
    p.z -= .26*mark(19,-71.3,13,12)
    p.y += .29*mark(24,-60,11,5.3,-.3)
    # Roll both lips gently into the modiolus.
    p.y += .84*mark(20.5,-66.1,5,3.3,.43)
    p.y += .16*mark(4.5,-55.31,5.4,1.53,-.23)
    p.y += .86*mark(16.7,-58.54,5.3,2.22,-.65)
    p.y -= .31*mark(0,-58.1,5,1.8)
    p.y += .51*mark(4,-62.17,12,2.5,-.17)
    p.z -= .35*mark(12,-62.8,7,3.5)
    p.z += .35*mark(16,-60,6,3)
    p.z += .09*mark(0,-63.4,10.6,4.3)
    p.z -= .34*mark(0,-71,14,5.8)
    p.y -= .75*mark(0,-68,13,4.7)
    p.y += .78*mark(16,-72.8,11,5,.45)
    p.z -= .68*mark(23.5,-62.1,8,7.8)
    p.y += .53*mark(21.5,-68.6,8.4,4.75,.48)
    p.y -= .21*mark(12.3,-67.4,4.94,3.49,.65)
    p.z -= .04*mark(3,-64.1,16,5.3)
    p.y += .43*mark(0,-64.66,9,1.7)
    p.y -= .52*mark(21,-58.6,5.1,6,.29)
    p.y -= .69*mark(20.1,-64.6,3.1,2.68)
    p.z += .65*mark(16,-63.4,5,5)
    p.y -= .38*mark(0,-56.34,14,4.9)
    p.y += .85*mark(0,-70.56,8.2,3.09)
    p.z += .12*mark(0,-71.21,3.45,3.41)
    p.z -= .53*mark(10,-70.17,6,3.49)
    p.z += .83*mark(0,-97.5,12,10)
    p.y += .39*mark(0,-78.9,14,7)
    # Broader transition into the nasolabial plane. Lower the leading
    # edge of the nostril a little while retaining an opening in profile.
    p.y += .81*mark(14.3,-44.6,5.1,2.94,-.36)
    p.y += .51*mark(15,-40.3,4.4,5.4,.31)
    p.z += .33*mark(7.4,-38.4,4.3,4.8)*bell(y-98,4.3)
    p.z += .27*mark(11.7,-43.4,3.2,3.5)*bell(y-91,4.7)
    p.x += side*.55*mark(10.7,-37.8,3.6,5.8)
    p.y -= .53*mark(5.1,-39.5,3.4,4.8)
    p.y += .48*mark(21.4,-62.2,6.8,4.1)
    p.z -= .53*mark(23.7,-61.4,4.3,5.1)
    p.z += .42*mark(17.6,-63.4,4.5,3.6)
    p.z -= .32*mark(0,-62.2,4.9,2.46)
    p.y += .28*mark(0,-61.2,4.1,2.18)
    p.y -= .26*mark(12,-73.8,8,2.9,.3)
    p.y += .42*mark(0,-36.1,6,5.3)*satin((y-99)/5)
    p.z -= .87*mark(8.7,-42,2.78,3.3)*bell(y-93.6,3.15)
    p.x -= side*.54*mark(7.2,-39.4,3.8,4.3)*bell(y-97.7,4.7)
    p.z += .81*mark(3,-37,9,8)
    p.z -= .77*mark(0,-41.6,4.7,6)*bell(y-96,6)
    p.y += .79*mark(5.4,-38.25,3.66,5.9)
    p.z -= .71*mark(12.5,-61.68,10.9,3.5,-.09)
    p.z += .3*mark(18,-64.6,4.7,2.9,-.4)
    p.z += .68*mark(8,-55.23,12,4.3,-.36)
    p.y += .47*mark(7,-59.97,11,2.13,-.25)
    p.y += .44*mark(15,-58,6,2.4,-.68)
    p.y -= .37*mark(0,-64.5,9,2.55)
    p.y += .98*mark(12.9,-47.1,11.45,4,.54)
    p.y -= .7*mark(3.1,-55,11,12)
    p.y += 1.4*mark(3.1,-76.2,12,5)
    p.z -= 1.34*mark(0,-99.8,29.2,14)
    p.y -= .63*mark(0,-96.8,12,10)
    p.y += .62*mark(22,-88.7,13,12)
    p.y += 1.16*mark(26,-46.3,12,13,-.58)
    p.y -= .6*mark(43,-21.56,16,13,.21)
    p.y += .69*mark(26,-8.5,11,3,-.09)
    p.y += .38*mark(38,-7.2,5.8,2.1,.21)
    p.y -= .26*mark(28,-10.3,9,3.1,-.21)
    p.y -= .42*mark(14.5,-3,4.1,6.2,.74)
    # Deepen the lateral orbit slightly. Ease the transition from the
    # lacrimal notch into the cheek and return the mouth corners upward.
    p.y -= .69*mark(44.3,5.9,8,4.27,-.72)
    p.y += .55*mark(41,9.2,11,3.5,-.58)
    p.y += .27*mark(21.2,8.8,7,3.3,.46)
    p.y -= .18*mark(26.6,-10,7.6,1.42,-.17)
    p.z += .61*mark(21.25,-62.6,6.79,4.27)
    p.z += .31*mark(7.45,-62.5,8.9,2.8)
    p.y += .28*mark(15,-64.56,8.2,1.97,.21)
    p.y += .6*mark(5,-68.1,7,3.1)
    p.z -= .69*mark(5.74,-69.9,9,3.48,.02)
    p.y += .47*mark(18,-61.1,6.56,1.82,-.32)
    p.y += .37*mark(24.26,-65,3.4,2.5,.21)
    p.y -= .45*mark(23.25,-62.4,4.2,1.61,.24)
    p.y -= .49*mark(27.4,-61.4,4.2,6.1,.44)
    p.z += .86*mark(11.91,-43.38,3.37,3.55)*bell(y-89.4,4.1)
    p.y += .77*mark(12,-43.34,3.37,3.28)*bell(y-89.4,3.8)
    p.z -= .42*mark(8.1,-40,2.84,4.55)*bell(y-99.2,4.)
    p.z += .64*mark(4.4,-38.9,1.69,3.93)*bell(y-99.,5.)
    p.y += .46*mark(0,-40.4,4.71,3.19)
    p.y += .98*mark(10.93,-34,3.71,4.17,-.34)
    p.y -= .49*mark(14.5,-37.57,2.4,4.27,.14)
    p.z += .56*mark(7.48,-41.9,2.41,2.17)*bell(y-92.2,4.9)
    # The centres of the two lips turn in different directions. Preserve
    # a slight tilt to the smile and an arc to the line of closure.
    p.z += (.54-.36*side)*mark(8.2,-62.5,7,3.14,-.22)
    p.z -= .34*mark(0,-62.2,5,3.7)
    p.z -= .13*mark(16.5,-64.8,9,2.26,-.4)
    p.y += .46*mark(4.2,-59.45,8,2.12,-.31)
    p.y -= .28*mark(10.5,-61.25,6.24,1.41,-.23)
    p.y += .22*mark(14.4,-59.07,5.73,1.93,-.56)
    p.y += .69*mark(1.2,-65.7,7.2,1.91,-.14)
    p.y -= .31*mark(8,-69.41,12,3.46,.27)
    p.y -= .62*mark(32,8.7,12,4.14,-.22)
    p.y += .74*mark(38,13.8,11,4.66,-.52)
    p.y += .41*mark(22,9.45,6.3,3,.54)
    p.y += .56*mark(24,-6.74,5.31,1.9,-.13)
    p.y -= .37*mark(18,-8.6,7,2.21,-.41)
    p.y -= .37*mark(11.21,-41.44,4.52,3.19,.52)*bell(y-93,4.15)
    p.z += .34*mark(13.91,-42.8,3.85,3.88,-.3)
    p.y += .27*mark(11.71,-42.65,4.15,3.74,-.37)
    p.z -= .43*mark(14.6,-39.8,3.42,6.4,-.23)
    return p

