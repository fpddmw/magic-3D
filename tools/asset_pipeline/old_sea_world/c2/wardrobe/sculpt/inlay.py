"""The 05 fitting. Reuse the formed sheets, root assignments and pressure law.

All dimensions and design choices here refer to rest geometry only. Keep the
same compressed allowance on the cut, physical and high-sculpt surfaces.
"""
import argparse
from cut import *
from finishing.section import Section, sleeve
from finishing.sewn import stitch, panels, transfer


def samples(last,source,slot,chart,joints,weight):
    """Carry the source pose-corrective field to the same seam samples.
    Store the local displacement for each bone already multiplied by weight.
    """
    prim=last.primitives(source)[slot]
    values=np.stack([morph(last.actor,d['POSITION']) for d in prim['targets']],axis=1)
    offsets=(chart @ values.reshape(len(values),-1)).reshape(len(joints),-1,3)
    m=last.rest[joints,:3,:3]
    terms=np.einsum('nkij,nqj->nkqi',m,offsets)*weight[:,:,None,None]
    i,b,c=np.where(np.linalg.norm(terms,axis=3)>1.e-6)
    return np.column_stack([i,b,c,terms[i,b,c]])


class Seam:
    def __init__(self, last, design):
        self.spec = design
        v, f, j, w = last.fixed('A1')
        region = ['Hips','Spine','Spine1','Spine2','LeftUpLeg','RightUpLeg','Neck']
        body = (np.isin(j,[last.actor.joint(k) for k in region])*w).sum(1)
        t = f[body[f].mean(1)>.55]
        self.profile = Section(v,t,np.array(design['origin'])*.001,np.linspace(.780,1.223,123))

        if 'side' in design:
            x,t,j,w=last.fixed('skin',1)
            group=[last.actor.joint(b) for b in design['stack']['frames']]
            use=(np.isin(j,group)*w).sum(1)
            f=t[(use[t].mean(1)>.7)&(x[t,1].min(1)<1.08)&(x[t,1].max(1)>.794)]
            self.lining=Section(x,f,self.profile.center,np.linspace(.82,1.06,151),
                                 steps=228,inner=False,smooth=(.72,.94))
            self.carrier=x,f,j,w

    def fitted(self,key,x):
        card=self.spec.get('side',{})
        if key not in card.get('order',{}):return np.zeros(len(x))
        a,y,r=self.profile.polar(x)
        angle=np.abs(np.degrees(a)-card['azimuth'])
        angle=np.minimum(angle,360.-angle)
        first,last=card['spread']
        axis=fade(angle,last,first)
        lower,upper=card['floor']
        slope=card['rise']*np.minimum(1.,(angle/last)**2)
        return axis*fade(y*1000.-slope,lower,upper)*fade(y,1.04,1.012)

    def grade(self,key,x):
        w=self.fitted(key,x)
        if not w.any():return x
        a,y,r=self.profile.polar(x)
        # The shoulder of the dart dissolves into the original waistband.
        # Match its clearance before the single-frame waist takes over.
        bind=fade(y,.951,1.007)
        top=self.profile.r(y,a)+.001*self.spec['allowance'][key]
        target=self.lining.r(y,a)+self.spec['side']['order'][key]*.001
        target=target*(1.-bind)+top*bind
        return self.profile.xyz(a,y,r*(1.-w)+w*target)

    def fasten(self,last,room):
        from finishing.loft import lift, mapping, palette
        x,f,j,w=self.carrier
        donors=mapping(j,w,len(last.joints))
        occupied={eye[0] for eye in room.pattern.eyes}
        for row in room.recipe['sheets']:
            name=row['key']
            code=name.split('.')[-1]
            if code not in self.spec['side']['order']:continue
            mesh,ids=room.sheets[name]
            weight=self.fitted(code,mesh.xyz)
            live=np.flatnonzero((weight>=.999)&~np.isin(ids,list(occupied)))
            if not len(live):continue
            pos=mesh.xyz[live]
            chart=lift(x,f,pos)
            joint,coef=palette(chart@donors)
            m=last.rest[joint]
            total=np.einsum('nk,nkij->nij',coef,m)
            base=np.linalg.solve(total[:,:3,:3],(pos-total[:,:3,3])[:,:,None])[:,:,0]
            offset=np.einsum('nkij,nj->nki',m[:,:,:3,:3],base)+m[:,:,:3,3]
            row['stays']=[dict(index=int(i),hold=[[last.joints[g],v.tolist(),float(c)]
                         for g,v,c in zip(group,points,mass) if c>0])
                         for i,group,points,mass in zip(live,joint,offset,coef)]
            for i,b,c,*d in samples(last,'skin',1,chart,joint,coef):
                frame=last.joints[joint[int(i),int(b)]]
                row['stays'][int(i)].setdefault('terms',[]).append([frame,int(c),*d])
            room.stays(name,row['stays'])

    def clearance(self, last, envelope):
        """Measure a resting stack between the limb and the torso. Both
        control cloth and sculpture receive the same monotone compression.
        Coordinates and weave allowances in the card are millimetres.
        """
        from finishing.section import PressSpace
        spec = self.spec['stack']
        with np.load(envelope) as data:
            hand = data['xyz']*1000
            faces = data['triangles']
        v,f,j,w = last.fixed('skin',1)
        frame_ids = [last.actor.joint(k) for k in spec['frames']]
        body = (np.isin(j,frame_ids)*w).sum(1)>.6
        pos = v*1000.
        band = (pos[:,0]>spec['min_x']) & (pos[:,1]>spec['bottom']) & (pos[:,1]<spec['top'])
        flank = f[(band & body)[f].all(1)]
        self.gap = PressSpace((pos,flank),(hand,faces),spec['bounds'],1.25)

    def stack(self, key, pts):
        card = self.spec.get('stack',{})
        if key not in card.get('order',{}):
            return pts
        x = pts*1000.
        lo,hi = self.gap.surfaces(x)
        width = np.maximum(hi-lo,.1)
        # Off the contact area the field releases, including outside the
        # projected boundary where there is no opposing surface.
        active = fade(hi-x[:,0],42.,18.)*fade(x[:,0],card['min_x'],card['min_x']+36.)
        active *= fade(x[:,1],card['bottom'],card['bottom']+40.)
        active *= fade(x[:,1],card['top'],card['top']-40.)
        # On a wide gap only the folded cloth at the opposing surface
        # needs pressing. Keep the far contour of the skirt free.
        target = hi-np.minimum(width,44.)*(1.-card['order'][key])
        amount = np.minimum(0.,target-x[:,0])
        x[:,0] += active*amount
        return x*.001

    def sash(self, y):
        bottom, top = self.spec['sash']
        return (top + (bottom-top)*fade(y,1.098,1.052))*.001

    def align(self, key, points):
        a,y,r = self.profile.polar(points)
        ground = self.profile.r(y,a)
        if key in self.spec['allowance']:
            # Open out from the seam. Leave the slack below the join.
            low, high = np.array(self.spec['seam'])*.001
            ease = fade(y,low,high)
            gap = .001*self.spec['allowance'][key]
            radius = r + (ground + gap - r)*ease
        elif key in ['D1','D2','D3']:
            radius = ground + self.sash(y) + .001*self.spec['turns'][int(key[1])-1]
        elif key in ['E1','F1','F2']:
            floor = ground + (self.sash(y)+.010)*fade(y,1.15,1.107)
            floor += .003
            focus = fade(y,1.003,1.03)*fade(y,1.152,1.118)
            radius = r + focus*np.maximum(0.,floor-r)
        else:
            return points
        return self.grade(key,self.stack(key,self.profile.xyz(a,y,radius)))

    def shell(self, folder, rows, band=False):
        steps = self.spec['sectors']
        a = np.arange(steps)*2.*np.pi/steps
        rings = []
        for name, height, mm in rows:
            y = height*.001
            radii = self.profile.r(y,a)+mm*.001
            if band: radii += self.sash(y)
            rings.append((name,self.profile.xyz(a,y,radii)))
        path = folder/('turns.npz' if band else 'shirt.npz')
        sleeve(path,rings,steps)
        return dict(path=str(path), thickness=.0022, friction=.075)


def hip_contact(last, seam, folder):
    """Surrogate on measured horizontal sections. Blend the same contributors
    as the actual fitted undershirt; there is no separate pelvis animation.
    """
    from finishing.loft import lift, mapping, palette
    dress = seam.spec['lining']
    v, t, j, w = last.fixed('A1')
    z = v[t,1]
    keep = np.flatnonzero((z.min(1)<1.049)&(z.max(1)>.733))
    frames = ['Hips','Spine','Spine1','LeftUpLeg','RightUpLeg']
    relevant = np.isin(j,[last.actor.joint(b) for b in frames])
    faces = t[keep][(w*relevant).sum(1)[t[keep]].mean(1)>.7]
    steps = dress['samples']
    a = np.arange(steps)*2*np.pi/steps
    rings = []
    for h,c in dress['rows']:
        y = h*.001
        radii = seam.profile.r(y,a)+c*.001
        rings.append(('Hips',seam.profile.xyz(a,y,radii)))
    path = folder/'inside.npz'
    sleeve(path,rings,steps)
    with np.load(path) as tube:
        p, tri = tube['xyz'],tube['triangles']
    # Keep both point transforms and mass coefficients. Representing all
    # donors by a single fitted foot leads to errors at large joint angles.
    chart = lift(v,faces,p)
    mask = mapping(j,w,len(last.joints))
    ids, weight = palette(chart @ mask)
    matrix_ = last.rest[ids]
    average = np.einsum('ij,ijab->iab',weight,matrix_)
    xyz = np.linalg.solve(average[:,:3,:3],(p-average[:,:3,3])[:,:,None])[:,:,0]
    local = np.einsum('nijk,nk->nij',matrix_[:,:,:3,:3],xyz)+matrix_[:,:,:3,3]
    bones = np.array(last.joints)[ids]
    np.savez_compressed(path,xyz=p,triangles=tri,anchors=bones[:,0],
                        local=local,weight=weight,bones=bones,
                        offsets=samples(last,'A1',0,chart,ids,weight))
    return dict(path=str(path),thickness=dress['gauge']*.001,friction=.075)


def guard(last, spec, path):
    """Use the shared mixed-frame lining format for an articulated support."""
    from finishing.section import envelope
    p,_,j,w=last.fixed(spec['part'],spec['slot'])
    joints=[last.actor.joint(k) for k in spec['bones']]
    v=np.flatnonzero((np.isin(j,joints)*w).sum(1)>=spec['threshold'])
    selected,t=envelope(p[v],spec['error']*.001,spec['limit'])
    indices=v[selected]
    xyz=p[indices]
    ids=j[indices]
    weight=w[indices].copy()
    weight/=weight.sum(1,keepdims=True)
    m=last.rest[ids]
    placed=np.einsum('nk,nkij->nij',weight,m)
    local=np.linalg.solve(placed[:,:3,:3],(xyz-placed[:,:3,3])[:,:,None])[:,:,0]
    offsets=np.einsum('nkij,nj->nki',m[:,:,:3,:3],local)+m[:,:,:3,3]
    bones=np.asarray(last.joints)[ids]
    np.savez_compressed(path,xyz=xyz,triangles=t,anchors=bones[:,0],local=offsets,
                        bones=bones,weight=weight,source=indices)
    return dict(path=str(path),thickness=.001*spec['gauge'],friction=spec['friction'])


def restitch(last, seam, folder):
    folder.mkdir(parents=True)
    spec = read(last.path/'fitting.json')
    spec['solver'].update(seam.spec.get('solve',{}))
    for group,props in seam.spec.get('fibres',{}).items():
        spec['fibres'][group].update(props)
    spec.pop('assembly')  # the actual registered 21 positions already include this pass
    spec['edition'] = folder.name+' · 05'
    for loop in seam.spec.get('loops',[]):
        pair=[last.labels[k] for k in loop['sheets']]
        for i,j,mm in loop['ties']:
            spec.setdefault('seams',[]).append(dict(sheets=pair,pairs=[[i,j]],thread=True,
                   length=mm*.001,compliance=loop['compliance']))
    spec['shape_rest'] = {v['name']:float(w) for v,w in zip(
        last.actor.m['correctives'],last.bend,strict=True)}
    guards = [guard(last,shell,folder/f'guard{i}.npz')
              for i,shell in enumerate(seam.spec.get('guards',[]))]
    if 'stack' in seam.spec:
        seam.clearance(last,guards[seam.spec['stack']['envelope']]['path'])
    for row in spec['sheets']:
        key = row['key']
        code = key.split('.')[-1]
        if code in seam.spec.get('refine',{}):
            row['refine']=seam.spec['refine'][code]
        p = last.supports[key+'/xyz']
        if code in seam.spec['allowance']:
            if 'lining' in seam.spec:
                a,y,r = seam.profile.polar(p)
                gain = seam.spec['lining']['ease']*.001
                r += gain*fade(y,.704,.871)*fade(y,1.030,.951)
                p = seam.grade(code,seam.stack(code,seam.profile.xyz(a,y,r)))
            row['attach'] = seam.spec['anchor']
        path = folder/(code+'.npz')
        np.savez_compressed(path, position=p,pin=last.supports[key+'/pin'])
        row['paint'] = str(path)
        row.pop('register',None)
    for change in seam.spec.get('replace', []):
        before = len(spec['obstacles'])
        spec['obstacles'] = [x for x in spec['obstacles'] if x['frames'] != change['frames']]
        if before - len(spec['obstacles']) != change['count']:
            raise ValueError('支承版本与量体记录不匹配')
    for a,b in seam.spec.get('capsules',[]):
        spec['obstacles'].append(dict(frames=[a[0],b[0]],points=(np.array([a[1:4],b[1:4]])*.001).tolist(),
                                      radius=[a[4]*.001,b[4]*.001],friction=.085))
    for acc in spec.get('accessories',[]):
        for guide in acc.get('curves',[]):
            roots=seam.spec.get('roots',{}).get(guide['joints'][0])
            if roots is not None:
                guide['lead']=(np.asarray(roots,float)*.001).tolist()
        for rule in seam.spec.get('tails',[]):
            derived=spec['fibres'][rule['source']].copy()
            derived.update(rule['properties'])
            spec['fibres'][rule['fibre']]=derived
            for piece in list(acc.get('branches',[])):
                if piece['mesh']!=rule['mesh'] or piece['material']!=rule['source']:continue
                old=piece['islands']
                new=[i for i in old if i in rule['islands']]
                if not new:continue
                if len(new)==len(old):
                    piece['material']=rule['fibre']
                else:
                    piece['islands']=[i for i in old if i not in new]
                    acc['branches'].append(dict(piece,material=rule['fibre'],islands=new))
        for piece in acc.get('branches',[]):
            spacing=seam.spec.get('guide_spacing',{}).get(piece['material'])
            if spacing is not None:
                piece['spacing']=spacing*.001
    if seam.spec.get('pendants'):
        from jewel import supports
        spec['obstacles'].extend(supports(last.bones['Head']))
    for mount in spec['mounts']:
        mount['bone'] = seam.spec['anchor']
    spec['contact_shells'] = [seam.shell(folder,seam.spec['bodySupport']),
                              seam.shell(folder,seam.spec['bandSupport'],True)]
    if 'lining' in seam.spec:
        spec['contact_shells'].append(hip_contact(last,seam,folder))
    spec['contact_shells'].extend(boundary for boundary,properties in zip(
        guards,seam.spec.get('guards',[])) if properties.get('contact',True))
    source = folder/'fitting.json'
    dump(source,spec)
    return source


def separate(last, b, spec):
    # Find the three open branches below the armholes. Assign donors by the
    # dominant influence of each whole connected component, never by a pose.
    v,t,j,w = last.fixed('A1')
    sk = last.fixed('skin',1)
    influence = np.zeros(len(v),bool)
    regions = []
    sets = [[last.actor.joint(k) for k in group] for group in spec['branches']]
    for ids in panels(v,t,spec['split']*.001):
        scores = [(np.isin(j[ids],bones)*w[ids]).sum() for bones in sets]
        bones = sets[np.argmax(scores)]
        mask = (w[ids]*~np.isin(j[ids],bones)).sum(1) > .0001
        influence[ids[mask]] = True
        if mask.any(): regions.append((ids[mask],bones))
    def deltas(p):
        return np.stack([morph(last.actor,item['POSITION']) for item in p['targets']],axis=1)
    src = (*sk, deltas(last.primitives('skin')[1]))
    count = len(last.actor.m['extra']['sample_05']['inverse'])
    transfer(b,b.prim('attached.A1'),influence,src,(v,t,j,w),last.rest[:count],last.bend,
             deltas(last.primitives('A1')[0]),undo,regions)


def make(last, seam, source, output):
    room = Fitting(source,output)
    b = room.actor
    for key in room.needed:
        code = key.split('.')[-1]
        for n,p in enumerate(b.g['meshes'][b.parts[key]['mesh']]['primitives']):
            pos, f = last.fabric(code,n)
            if not np.array_equal(f,b.array(p['indices']).reshape(-1,3)):
                raise ValueError('上游纸样不一致 '+key)
            pts = seam.align(code,pos)
            p['attributes']['POSITION'] = b.put(point(np.linalg.inv(room.asset_basis),pts),bounds=True)
    room.dress()
    if 'side' in seam.spec:
        seam.fasten(last,room)
    if 'lining' in seam.spec:
        p = last.primitives('A1')[0]
        q = b.prim(last.labels['A1'])
        for tag,value in p['attributes'].items():
            q['attributes'][tag] = b.put(last.actor.array(value),5123 if 'JOINTS_' in tag else 5126,
                                        bounds=tag=='POSITION')
        q['targets'] = [{'POSITION':b.put(morph(last.actor,v['POSITION']))} for v in p['targets']]
    else:
        separate(last,b,seam.spec)
    anchor = seam.spec['anchor']
    # A narrow, graded attachment in the seam allowance. Preserve the registered
    # solver rest surface outside the sewn material, including the pleat metric.
    for code in seam.spec['allowance']:
        label = last.labels[code]
        vertex = room.preview[label+'/0/positions'].astype(float)
        a = b.prim(label)['attributes']
        start, stop = np.asarray(seam.spec['bound'])*.001
        width = seam.fitted(code,vertex)
        # The end of the dart still enters the full waistband. Even a
        # fitted dart cannot follow the leg all the way up to its top lip.
        handover = fade(vertex[:,1],start+(stop-start)*.34,stop)
        lock = fade(vertex[:,1],start,stop)*(1.-width)+handover*width
        j, w = stitch(b,b.array(a['POSITION']),last.rest[last.actor.joint(anchor)],vertex,
                      b.array(a['JOINTS_0']),b.array(a['WEIGHTS_0']), lock,anchor,'Hem_'+code+'_')
        for i in range(2):
            a['JOINTS_'+str(i)] = b.put(j[:,4*i:4*i+4],5123)
            a['WEIGHTS_'+str(i)] = b.put(w[:,4*i:4*i+4])
    # All turns are anchored to the same waist as the dress seam.
    for tag in ('D1','D2','D3'):
        pts,_,_,_ = last.fixed(tag)
        a = b.prim(last.labels[tag])['attributes']
        to_local = np.linalg.inv(last.rest[last.actor.joint(anchor)])
        a['POSITION'] = b.put(point(to_local,seam.align(tag,pts)),bounds=True)
    room.save()


def build(name, base=BASE, work=ROOM, recipe=HERE/'seam.json'):
    last = Last(base)
    seam = Seam(last,read(recipe))
    if 'lining' in seam.spec:
        separate(last,last.actor,seam.spec)
    spec = restitch(last,seam,work/'panels'/name)
    make(last,seam,spec,work/'actors'/name)


if __name__ == '__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('edition')
    parser.add_argument('--work',type=Path,default=ROOM)
    parser.add_argument('--base',type=Path,default=BASE)
    parser.add_argument('--recipe',type=Path,default=HERE/'seam.json')
    args=parser.parse_args()
    build(args.edition,args.base.resolve(),args.work.resolve(),args.recipe)
