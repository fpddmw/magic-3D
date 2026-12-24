"""S4–S5 sculpt ledger, in the 781 fitting frame. Each part is editable alone.
No new bind or chart is generated here. The live study reads the 4.1.3 driver.
"""
import shutil
from copy import deepcopy
from cut import *
from finishing.loft import mapping, palette, collapse, compact_sheet
from fibula.fibre import normals, norm
from swatch import carry


class Press:
    def __init__(self, source, dst):
        self.last = last = Last(source)
        self.output = dst
        self.root = dst.parents[1]/'forms'/dst.name
        if dst.exists() or self.root.exists():
            raise FileExistsError('请另存，不要覆盖已有雕刻')
        self.root.mkdir(parents=True)
        self.bundle = last.actor
        self.motion = read(source/'fitting.json')
        self.basis = last.rest.copy()
        # Reconstruct the actual fitted transform of each residual support.
        # At rest a point on the dynamic sheet must coincide with F3.
        ibm = self.bundle.ibm.reshape(-1,4,4).transpose(0,2,1)
        for key,sheet in last.sheets.items():
            i = self.bundle.joint(sheet['prefix']+'0')
            x = last.supports[key+'/xyz'].astype(float)
            if len(x)!=sheet['count']:
                raise ValueError('受力面改变')
            self.basis[i:i+len(x)] = last.asset
            self.basis[i:i+len(x),:3,3] += x-x.mean(0)
        # Offset children of sewn hems use the frame of the seam only.
        for j,name in enumerate(last.joints):
            if name.startswith('Hem_'):
                code = name.split('_')[1]
                bone = next(s['attach'] for s in self.motion['sheets'] if s['key']==last.labels[code])
                self.basis[j] = last.bones[bone] @ ibm[j]
        self.tones = read(HERE.parent/'colour/zones.json')['slots']
        self.new = {}
        self.items = {}
        self.pending = {}
        self.ref = dict(last.ref)
        self.extra = {}

    def blank(self, code, n=0):
        a = self.last.primitives(code)[n]
        p,t,j,w = self.last.fixed(code,n)
        label = self.last.labels[code]
        if label in self.last.sheets:
            p,f = self.last.fabric(code,n)
            if not np.array_equal(t,f):
                raise ValueError('试穿源面已替换')
        skin = mapping(j,w,len(self.basis))
        targets = None
        if a.get('targets'):
            targets = np.stack([morph(self.bundle,x['POSITION']) for x in a['targets']],axis=1)
        return p*1000,t,skin,targets

    def direct(self, bone, n):
        return mapping(np.full((n,1),self.bundle.joint(bone),int),np.ones((n,1)),len(self.basis))

    def fasten(self, code, bone, skin, x, clamp):
        """F4 for an attachment region on a residual-encoded fitted sheet.
        Keep the original cloth influences everywhere outside the join.
        """
        from finishing.sewn import stitch
        from scipy.sparse import vstack, csr_matrix, hstack
        v = np.flatnonzero(clamp>0.)
        if not len(v): return skin
        b = self.bundle
        anchor = self.last.bones[bone]
        base = self.basis[b.joint(bone)]
        ids,coef = palette(skin[v])
        ids,coef = ids[:,:4],coef[:,:4].astype(float)
        coef /= coef.sum(1,keepdims=True)
        mat = np.einsum('ij,ijkm->ikm',coef,self.basis[ids])
        pos = x[v]*.001
        residual = np.linalg.solve(mat[:,:3,:3],(pos-mat[:,:3,3])[:,:,None])[:,:,0]
        i,a = stitch(b,residual,base,pos,ids,coef,clamp[v],bone,'Join_'+code+'_')
        new = anchor @ b.ibm[-4:].reshape(-1,4,4).transpose(0,2,1)
        self.basis = np.concatenate((self.basis,new))
        patched = mapping(i,a,len(self.basis))
        unpinned = np.flatnonzero(clamp<=0.)
        previous = hstack((skin[unpinned],csr_matrix((len(unpinned),4))),format='csr')
        return vstack((patched,previous),format='csr')[np.argsort(np.r_[v,unpinned])]

    def accessory(self, code, title, *, family="attached", correctives=False):
        """Register an independent, removable skinned object in the existing rig."""
        b = self.bundle
        if code in self.last.labels:
            raise KeyError(code)
        mid, node = len(b.g['meshes']), len(b.g['nodes'])
        label = family+'.'+code
        name = 'Fit_'+code
        mesh = dict(name=name,primitives=[])
        if correctives:
            # A close layer can inherit the body's own bend fields without
            # adding keys to the animation or a second clock to the player.
            src = b.parts['skin']
            ref = b.g['meshes'][src['mesh']]
            mesh.update(weights=ref['weights'][:],extras=deepcopy(ref['extras']))
            for clip in b.g['animations']:
                sampler = next(ch['sampler'] for ch in clip['channels'] if
                               ch['target']==dict(node=src['node'],path='weights'))
                clip['channels'].append(dict(sampler=sampler,target=dict(node=node,path='weights')))
        b.g['meshes'].append(mesh)
        b.g['nodes'].append(dict(mesh=mid,name=name,skin=0))
        b.g['nodes'][b.g['scenes'][0]['nodes'][0]]['children'].append(node)
        info = dict(key=label,vertices=0,node=node,mesh=mid,source=title,
                    preserve_volume=False,color=None)
        b.m['parts'][name] = b.parts[label] = info
        self.last.labels[code] = label
        return label

    def part(self, code, title, x, t, skin, tone=None, *, steps=None, targets=None,
             normal=None, fields=None, source=0, fix_points=None):
        """A neutral block, a named set of signed sculpt layers and one piece of cloth.
        steps are displacements in mm. All are reversible before or after reopening.
        """
        b = self.bundle
        label = self.last.labels.get(code,code)
        cols = self.new.setdefault(label,[])
        no = len(cols)
        title = f'{code}-{no:02}-{title}'
        tone = tone or self.tones[label][source]
        cols.append(tone)
        layers = dict(steps or {})
        end = x.astype('d').copy()
        sculpt = dict(block=x.astype('f'),tri=t.astype('i'))
        for key,d in layers.items():
            end += d
            sculpt[key] = d.astype('f')
        p = end*.001
        if normal is None:
            normal = normals(end,t)
        if len(p)!=len(skin.indptr)-1 or np.any(np.linalg.norm(normal,axis=1)<.98):
            raise ValueError(title+' 缺少挂接或法线')
        if any(s['key']==label and s.get('refine') for s in self.motion['sheets']):
            sheet = self.last.sheets[label]
            skin = compact_sheet(skin,b.joint(sheet['prefix']+'0'),
                                 self.last.supports[label+'/xyz'])
        j,w = palette(skin)
        transform = np.zeros((len(p),4,4))
        for k in range(8):
            ids = np.flatnonzero(w[:,k])
            transform[ids] += self.basis[j[ids,k]]*w[ids,k,None,None]
        rest,normals0 = undo(p,normal,transform)
        data = {}
        if targets is not None:
            rest -= np.einsum('nkd,k->nd',targets,self.last.bend)
            data['targets'] = [{'POSITION':b.put(d)} for d in targets.transpose(1,0,2)]
        attr = dict(POSITION=b.put(rest,bounds=True),NORMAL=b.put(normals0))
        for i in range(2 if w[:,4:].max(initial=0)>0 else 1):
            part = slice(4*i,4*i+4)
            attr['JOINTS_'+str(i)] = b.put(j[:,part],5123)
            attr['WEIGHTS_'+str(i)] = b.put(w[:,part])
        mat = len(b.g['materials'])
        b.g['materials'].append(dict(name=title,doubleSided=True,pbrMetallicRoughness={
            'baseColorFactor':[.63,.58,.51,1.],'metallicFactor':0.,'roughnessFactor':.72}))
        data.update(attributes=attr,indices=b.put(t.ravel(),5125),material=mat)
        self.pending.setdefault(label,[]).append(data)
        if label in self.last.sheets:
            name = label+'/'+str(no)
            self.ref[name+'/positions'] = p.astype('f')
            self.ref[name+'/faces'] = t.astype('i')
        if fields:
            sculpt.update(fields)
        file = self.root/(title+'.npz')
        np.savez(file,**sculpt)
        entry = dict(name=title,object=label,material=tone,slot=no,points=len(p),faces=len(t),
                     layers=list(layers),bounds=np.round([end.min(0),end.max(0)],3).tolist(),
                     sha256=digest(file))
        self.items[title] = entry
        print(title,tone,len(p),len(t),list(layers),flush=True)
        return entry

    def woven(self, code, relief):
        """Use one continuous cut surface in the master. Partition only for
        the live study. A reversible local relief never opens a hole, even
        on the reverse of a flying hem. Boundary samples are copied verbatim.
        """
        b = self.bundle
        label = self.last.labels[code]
        entry = self.pending[label][-1]
        idx = len(self.pending[label])-1
        fields = entry['attributes']
        source = {k:b.array(i) for k,i in fields.items()}
        raw = b.array(entry['indices']).reshape(-1,3)
        marks = relief['colour']
        m = len(raw)
        if len(marks)!=m or np.any(marks<0) or np.any(marks>2):
            raise ValueError('织口分区失配')
        # Solve away the displacement with the actual packed influences.
        ids = np.hstack([v for k,v in source.items() if k.startswith('JOINTS_')])
        w = np.hstack([v for k,v in source.items() if k.startswith('WEIGHTS_')])
        active = np.unique(raw[marks>0].ravel())
        trans = np.einsum('nk,nkij->nij',w[active],self.basis[ids[active],:3,:3])
        dx = np.zeros_like(source['POSITION'])
        dx[active] = np.linalg.solve(trans,(-.001*relief['shift'][active])[:,:,None])[:,:,0]
        dn = np.zeros_like(dx)
        dn[active] = (unit(np.einsum("nij,ni->nj",trans,relief['flat_normal'][active]))-
                      source['NORMAL'][active])
        ink = self.accessory(code+'Selvage','双线 · '+code, family='inlay')
        carving = b.g['meshes'][b.parts[ink]['mesh']]
        carving.update(weights=[0.],extras=dict(targetNames=['Flatten']))
        prims = self.pending[ink] = []
        self.new[ink] = ['bronze','gold']
        self.extra[ink] = dict(parent=label,plain=self.new[label][idx])
        for j in [0,1,2]:
            faces = raw[marks==j]
            used, new = np.unique(faces.ravel(),return_inverse=True)
            attr = {k:b.put(v[used],b.g['accessors'][fields[k]]['componentType'],k=='POSITION')
                    for k,v in source.items()}
            row = dict(attributes=attr,indices=b.put(new,5125),material=entry['material'])
            if j==0:
                self.pending[label][idx] = row
                prefix = label+'/'+str(idx)+'/'
                self.ref[prefix+'positions'] = self.ref[prefix+'positions'][used]
                self.ref[prefix+'faces'] = new.reshape(-1,3).astype('i')
            else:
                row['targets'] = [dict(POSITION=b.put(dx[used],bounds=True),NORMAL=b.put(dn[used]))]
                mat = deepcopy(b.g['materials'][row['material']])
                mat['name'] = code+('_fine' if j==1 else '_main')
                row['material'] = len(b.g['materials'])
                b.g['materials'].append(mat)
                prims.append(row)

    def save(self, parent=None):
        b = self.bundle
        for label,surfaces in self.pending.items():
            meta = b.parts[label]
            mesh = b.g['meshes'][meta['mesh']]
            mesh['primitives'] = surfaces
            meta['vertices'] = sum(b.g['accessors'][p['attributes']['POSITION']]['count']
                                   for p in surfaces)
            if label in self.last.sheets:
                self.last.sheets[label]['bindings'] = len(surfaces)
        record = dict(source=self.last.path.name,parent=parent or self.last.path.name,
                      edition=self.output.name,frame=781,units='mm',scope='4.1',items=self.items)
        dump(self.root/'catalogue.json',record)
        b.m['extra']['sculpt'] = {'frame':781,'edition':self.output.name,'slots':self.new,'inlay':self.extra}
        collapse(b)
        b.save(self.output)
        np.savez(self.output/'reference.npz',**self.ref)
        for f in ('dynamics.f32','fitting.json','supports.npz','binding.json'):
            shutil.copyfile(self.last.path/f,self.output/f)
        if digest(self.last.path/'dynamics.f32')!=digest(self.output/'dynamics.f32'):
            raise ValueError('高模不能同时更改动力输入')
        carry(self.output,self.new)
