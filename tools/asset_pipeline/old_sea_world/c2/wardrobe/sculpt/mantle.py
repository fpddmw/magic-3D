"""High studies on the registered grain charts. No atlas or bake."""
from fold import *
import weaving
from fibula.fibre import strips, channels, CENTRE, PANELS
from tension import relief
from fibula.fibre import AXIS,frame
from falls import FLOW, RETURN


def layout(k):
    sealed = np.load(DRESS/f'stride/panels/20-sweep/{k}.npz')
    paper = np.load(DRESS/f'stride/20-sweep/{k}.npz')
    p = sealed['x']*1.e3
    m = lift(sealed['cut_points']*1000,paper['faces'],p)
    return sealed, m @ paper['flat'], m @ sealed['grain'], paper


def curves(x,t,flat,grain):
    ring = next(rings(t))
    measure = channels(flat,grain,ring)
    d,a = measure[np.arange(len(x)),np.argmin(measure[:,:,0],axis=1)].T
    return d,a,measure


def make(press,k,x,t,skin,flat,grain,parts,name,edges):
    """The turn begins on the actual final outline, and retains its parent
    coefficients on all rows, even at the sharp free corners.
    """
    fields = dict(paper=flat.astype('f'),grain=grain.astype('f'),
                  selvage=edges.astype('f'))
    if getattr(press,'inlay',False) and k in weaving.TRIM:
        weaving.band(press,k,name,x,t,skin,parts,fields)
    else:
        press.part(k,name,x,t,skin,steps=parts,fields=fields)
    shape = x+sum(parts.values())
    lip(press,k,shape,t,flat,skin,tone0=int(k in PANELS))


def flaps(press):
    for k in FLOW:
        p,f,weights,_=press.blank(k)
        parent,uv,s,paper = layout(k)
        if not np.array_equal(f,parent['t']): raise ValueError('母纸样与拟合面不成对 '+k)
        t,h = loop(f,len(p),2,.79)
        x,flat,g = h @ p, h @ uv, h @ s
        skin = h @ weights
        # Use the measured clearance of the collective stack, not an
        # independent outward displacement on each successive leaf.
        shift = hip(press,x)
        if k in ('C1','C3','C6'):
            allowance = {'C1':.565,'C3':.707,'C6':.689}[k]
            shift += fitting(press,x+shift,allowance)
        stitched = press.seam.fitted(k,x*.001)
        shift *= (1.-stitched)[:,None]
        field = x+shift
        u,v = g.T
        heat = cloud(field,t,3.8)
        n = heat(normals(field,t))
        d,a,edges = curves(x,t,flat,g)
        marks = relief(dict(grain=paper['uv'],flat=paper['flat']),flat,FLOW[k],hanging=True)
        short = relief(dict(grain=paper['uv'],flat=paper['flat']),flat,RETURN[k],hanging=True)
        y = x[:,1]
        # The open leaves may develop a fuller fold than the trapped tail.
        loose = fade(y,1014.,861.)
        free = (.29+.71*fade(d,1.5,27.))*loose
        marks *= free
        # A few oblique compression folds release where the tie ends.
        tension = (2.35*np.sin(33*u+2.86*v)+.92*np.sin(58*u-3.*v)
                   +.64*np.sin(101*u+5.*v))*bell(y-992,64.)*fade(y,1038.,1002.)
        power = (1.-stitched)*(.6+.4*fade(d,0.,32.))*fade(y,1044.,1014.)
        tension *= power*(.17+.83*bell(u-.79,.265) if k in ('C2','C4','C5') else .69)
        # Roll into the existing fold, and a channel for the return foot.
        fold = (.65*bell(d-1.8,2.61)-.42*bell(d-5.2,1.73)+.28*bell(d-7.4,1.35))
        fold += (.5*np.sin(.039*a+.43)+.22*np.sin(.096*a))*bell(d-11.,6.8)*loose
        fold *= .36+.64*loose
        # Ease added to the hem allows the hanging edge to wave slightly;
        # four long cut edges deliberately end at different heights.
        low = fade(y,814.,380.)*fade(d,144.,11.)
        run = g[:,0]+g[:,1]*.14
        edge = (2.9*np.cos(39.*run+2.*v)+1.39*np.sin(78.*run+.5*v)+.94*np.cos(104.*run))*low
        ends = n*((short*loose)+edge)[:,None]
        ends[:,1] += (2.55*np.sin(67.*run-2.*v)-2.19*np.cos(27.*run))*low
        enough,crease,tie,turning,curls,seam = press_relief(x,t,[shift,n*marks[:,None],
                                     n*tension[:,None],n*fold[:,None],ends,dart(press,k,field)])
        steps={'S4_围量':enough,'S4_腰褶':tie,'S4_斜落':crease,'S4_挽边':turning,'S4_回折':curls}
        if np.any(seam):steps['S4_省缝']=seam
        make(press,k,x,t,skin,flat,g,steps,'反搭' if k in ('C2','C4','C5') else '侧垂',edges)

def shoulders(press):
    # The high fabric has not been through the old motion-surface reduction.
    # Bring back all C07 sculpt levels. Move through the paper chart, not
    # through nearest positions in a pressed or folded shoulder.
    for k in PANELS:
        npz = DRESS/'fibula/versions/C07'/(k+'.npz')
        ref = HERE.parent/'fibula/transfer'/(k+'.npz')
        with np.load(npz) as src,np.load(ref) as held:
            p,f,skin,_ = press.blank(k)
            at = held['source']
            if not (np.array_equal(f,held['t']) and np.array_equal(held['flat'],src['flat'][at])):
                raise ValueError('旧高模与活动裁片不成对 '+k)
            flat = src['flat'].astype(float)
            grain = src['grain'].astype(float)
            saved = src['x'].astype(float)
            t = src['t'].astype(int)
            v = src['base'].astype(float)
            steps = {name:src[op].astype(float) for name,op in [
                ('S4_聚拢','d01'),('S4_纬向','d02'),('S4_反折','d03'),('S4_入扣','d04')]}
        path = lift(flat[at],f,flat)
        # Restore the original attachment where a sample was retained.
        # Exact one-hot rows also keep the first ring of the lip welded.
        lock = np.zeros(len(v))
        lock[at] = 1.
        path = path.multiply((1.-lock)[:,None]).tocsr()
        from scipy.sparse import csr_matrix
        path += csr_matrix((np.ones(len(at)),(at,np.arange(len(at)))),shape=path.shape)
        skin = path @ skin
        shift = path @ (p-saved[at])
        steer = cloud(saved,t,3.4)
        shift = .45*shift+.55*steer(shift)
        d,a,edges = curves(saved,t,flat,grain)
        normal = steer(normals(saved,t))
        body = np.zeros(len(v))
        if k[0]=='G':
            # Preserve the opening. Only the outer arch over the arm
            # receives extra ease. The cuff, button and returns do not move.
            bias = fade(norm(saved-CENTRE),28.,59.)*fade(d,2.,34.)
            body = 2.25*fade(saved[:,1],1112.,1225.)*bias
        if k=='E1':
            # Ease the bottom roll over the raised edge of the sash.
            body = 1.46*bell(saved[:,1]-1120.,51.)*fade(d,.4,12.)
        if k=='F1':
            body = (2.4*np.sin(34.*grain[:,0]+2.*grain[:,1])+1.18*np.sin(56.*grain[:,0]))*fade(saved[:,1],743.,461.)*fade(d,123.,7.)
        tuck,ease = press_relief(saved,t,[shift,normal*body[:,None]],.135)
        steps.update({'S4_重穿':tuck,'S4_宽放':ease})
        if k in ('E1','F1','G1'):
            # Fixed hardware stitches. Only the footprint of the disc
            # is pinned to the same socket as the seat. The easing annulus
            # is carried jointly by the hardware and the folded panel.
            contact=saved+tuck+ease
            local=(contact-CENTRE)@frame(AXIS).T
            r=norm(local[:,:2])
            z=local[:,2]
            bind=fade(r,73. if k=='G1' else 58.,25.)*fade(z,-54.,-18.)
            if k=='F1':
                # The short load-bearing portion is laid over the shoulder
                # ridge from the pin to the start of the falling back panel.
                # Support fades over the scapula, leaving the long tail free.
                ax,ay,az=contact.T
                ridge=fade(ay,1196.,1312.)*fade(ax,48.,100.)*fade(ax,223.,179.)
                ridge*=fade(az,-197.,-124.)*fade(az,15.,-27.)
                bind=np.maximum(bind,.926*ridge)
                # Extra length across the outside of the armhole.
                # The allowance is cut on a radial section, so it turns
                # towards the side and dies before the hanging edge.
                normal=np.column_stack((np.zeros_like(ay),ay-1312.,az+46.))
                direction=unit(normal)
                arc=np.arctan2(-normal[:,2],normal[:,1])
                width=bell(ax-179.,21.)*bell(arc-.816,.72)
                width=3.97*width+4.6*bell(ax-182.,22.)*bell(arc-1.20,.57)
                room=direction*width[:,None]
                room,=press_relief(contact,t,[room],.32)
                steps['S4_肩弧']=room
                contact=contact+room
            rise=fade(r,28.,18.)*fade(z,-25.,-16.)
            depth={'E1':-4.68,'F1':-10.84,'G1':-7.63}[k]
            press_in=np.minimum(depth-z,0.)*rise
            seating,=press_relief(contact,t,[press_in[:,None]*AXIS],.28)
            steps['S4_扣座']=seating
            skin=press.fasten(k,'LeftShoulder',skin,contact+seating,bind)
        if k.startswith('G'):
            # Soft bearing against the back of the upper sleeve. This
            # stops before the sleeve slit, with nothing sewn to the elbow.
            side='Left' if k=='G1' else 'Right'
            anchor=side+'Arm'
            a=press.last.bones[anchor][:3,3]*1000.
            b=press.last.bones[side+'ForeArm'][:3,3]*1000.
            axis=unit(b-a)
            here=v+sum(steps.values())
            along=(here-a)@axis
            out=here-a-along[:,None]*axis
            reach=norm(out)
            support=(fade(along,-19.,37.)*fade(along,147.,84.)*
                     fade(reach,132.,82.)*fade(out[:,2],41.,-31.)*fade(d,0.,17.))
            extra=unit(out)*(2.87*support)[:,None]
            bridge,=press_relief(here,t,[extra],.28)
            steps['S4_袖山']=bridge
            skin=press.fasten(k+'Cuff',anchor,skin,here+bridge,.178*support)
        make(press,k,v,t,skin,flat,grain,steps,'开袖' if k[0]=='G' else '披布',edges)
