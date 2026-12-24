"""Publish F2/F3 formed sheets to the existing movement-1 bundle."""
from dataclasses import asdict
from pathlib import Path
from collections import defaultdict
import hashlib
import sys
import json
import shutil

import numpy as np
from scipy.spatial.transform import Rotation

from fabric import Pattern, Weave, Dynamics, IDENTITY
from surface import paper, measure
sys.path.insert(0, str(Path(__file__).resolve().parents[1]/'studio'))
from panel_skin import Bundle


def digest(file):
    return hashlib.sha256(Path(file).read_bytes()).hexdigest()


def dump(path, value):
    path.write_text(json.dumps(value, indent=2, ensure_ascii=False, allow_nan=False)+'\n')


def matrix(rows):
    out=np.eye(4)
    if rows is not None:
        out[:3]=np.asarray(rows, float)[:3]
    return out


def frame(m):
    return [*m[:3,3],*Rotation.from_matrix(m[:3,:3]).as_quat()]


def point(m, coords):
    return np.asarray(coords) @ m[:3,:3].T + m[:3,3]


def strip(source, surfaces):
    """Remove only previous sheet helpers and their animation tracks.

    Old source stays intact. The remaining skin indices and body weights
    are stable. A mixed or interleaved rig must be explicitly re-exported.
    """
    skin=source.skin
    if len(source.g['skins'])!=1:
        raise ValueError('需一副主体骨架')
    slots={source.joint(row['prefix']+str(i)) for row in surfaces for i in range(len(row['points']))}
    if not slots or min(slots)==0 or slots!=set(range(min(slots),len(skin['joints']))):
        raise ValueError('无法安全移除交错的旧支撑')
    count=min(slots)
    cloth={k for row in surfaces for k in row.get('targets',[row['key']])}
    doc=source.g
    for key,record in source.parts.items():
        if key in cloth:continue
        for primitive in doc['meshes'][record['mesh']]['primitives']:
            a=primitive['attributes']
            for tag in ('0','1'):
                if 'JOINTS_'+tag not in a:continue
                j=source.array(a['JOINTS_'+tag])
                weights=source.array(a['WEIGHTS_'+tag])
                if ((j>=count)&(weights>0)).any():
                    raise ValueError('非裁片仍在读取旧支撑 '+key)
    dead=set(skin['joints'][count:])
    names={doc['nodes'][i]['name'] for i in dead}
    if any(doc['nodes'][i].get('children') for i in dead):
        raise ValueError('旧支撑带子骨')
    idx={i:j for j,i in enumerate(i for i in range(len(doc['nodes'])) if i not in dead)}
    doc['nodes']=[doc['nodes'][i] for i in idx]
    for node in doc['nodes']:
        if 'children' in node:
            node['children']=[idx[j] for j in node['children'] if j in idx]
            if not node['children']:node.pop('children')
    for scene in doc['scenes']:
        scene['nodes']=[idx[j] for j in scene['nodes'] if j in idx]
    for record in source.parts.values():record['node']=idx[record['node']]
    skin['joints']=[idx[i] for i in skin['joints'][:count]]
    if 'skeleton' in skin:skin['skeleton']=idx[skin['skeleton']]
    source.ibm=source.ibm[:count]
    source.m['bones']=[n for n in source.m['bones'] if n not in names]
    dynamic_nodes={source.parts[key]['node'] for key in cloth}
    for track in doc.get('animations',[]):
        keep=[];samplers={}
        for ch in track['channels']:
            target=ch['target']
            if target['node'] in dead:continue
            target['node']=idx[target['node']]
            if target['path']=='weights' and target['node'] in dynamic_nodes:
                raise ValueError('自由衣片仍有动画形态驱动')
            ch['sampler']=samplers.setdefault(ch['sampler'],len(samplers))
            keep.append(ch)
        track['channels']=keep
        track['samplers']=[track['samplers'][i] for i in samplers]


def append_controls(source, prefix, anchor, count):
    index=source.joint(anchor)
    joints=source.skin['joints']
    parent=source.g['nodes'][joints[index]]
    first=len(joints)
    if first+count>65535:
        raise ValueError('关节数超出 GLB 范围')
    for i in range(count):
        node=len(source.g['nodes'])
        control=prefix+str(i)
        source.g['nodes'].append(dict(name=control))
        parent.setdefault('children',[]).append(node)
        joints.append(node)
        source.m['bones'].append(control)
    source.ibm=np.vstack((source.ibm,np.repeat(source.ibm[index:index+1],count,axis=0)))
    return first


def fitted_basis(src, name=None):
    """F3 may store an inverse fitting pose in a named metadata record.

    Bind-pose assets have no such record. For older receipts accept the
    unambiguous structural form only, never infer a pose from clip order.
    """
    extra = src.m['extra']
    poses = {key: value for key, value in extra.items()
             if isinstance(value, dict) and isinstance(value.get('inverse'), dict)}
    if name is None and len(poses) > 1:
        raise ValueError('有多个装配基准，请在清单中指定 fitting_basis')
    if name is not None and name not in poses:
        raise ValueError('装配基准不存在 '+str(name))
    basis = poses[name] if name is not None else next(iter(poses.values()), {})
    known = {src.g['nodes'][n]['name'] for n in src.skin['joints']}
    for key, value in basis.get('inverse', {}).items():
        rows = np.asarray(value, float)
        if key not in known or rows.shape not in ((3,4),(4,4)) or not np.isfinite(rows).all():
            raise ValueError('装配基准的骨名或变换无效 '+key)
    return basis


def fit_bones(src, name=None):
    g=src.g
    inverted=fitted_basis(src,name).get('inverse',{})
    return {g['nodes'][n]['name']:np.linalg.inv(matrix(inverted.get(g['nodes'][n]['name']))) @
            np.linalg.inv(src.ibm[i].reshape(4,4).T) for i,n in enumerate(src.skin['joints'])}


def default(src, out, spacing):
    """Take genuine attachment, obstacle and paper data from an F3 publication."""
    bundle=Bundle(src)
    meta=bundle.m['extra']
    wardrobe=meta['wardrobe']
    result=dict(schema=1, source=str(src.resolve()), solver=dict(hz=180,passes=3,margin=.002),
                materials=dict(cloth=asdict(Weave())),sheets=[],obstacles=[])
    # Multiple historical layers sometimes padded a single obstacle by
    # different amounts. Keep just its physical radius; layer gap is material.
    shapes={}
    for i,s in enumerate(wardrobe['surfaces']):
        source=src/f'fit-{i}.npz'
        if not source.exists():
            raise ValueError('此工作包需要指定 F2、F3 文件 '+s['key'])
        result['sheets'].append(dict(key=s['key'],paper=str(source.resolve()),material='cloth',
                                     spacing=spacing,attach=s['anchor']))
        for c in s.get('dynamic',{}).get('capsules',[]):
            key=(c['bone'],*c['a'],*c['b'])
            r=c['radius']*.001
            if key not in shapes or r<shapes[key]['radius']:
                shapes[key]=dict(frames=[c['bone']]*2,
                                 points=(np.array([c['a'],c['b']])[:,[0,2,1]]*.001).tolist(),radius=r)
    result['obstacles']=list(shapes.values())
    for a,b,r,*_ in meta.get('contact_segments',[]):
        result['obstacles'].append(dict(frames=[a,b],radius=r))
    if out.exists():raise FileExistsError(out)
    out.parent.mkdir(exist_ok=True,parents=True)
    dump(out,result)


class Fitting:
    def __init__(self, spec, output):
        self.spec=Path(spec).resolve()
        self.recipe=recipe=json.loads(self.spec.read_text())
        if recipe.get('schema')!=1:raise ValueError('不支持的试穿版本')
        self.out=Path(output).resolve()
        self.actor=Bundle(self.relative(recipe['source']))
        self.meta=extra=self.actor.m['extra']
        if 'dynamics' in extra:raise ValueError('请从未编译的 F3 原件发布')
        old=extra['wardrobe']['surfaces']
        self.previous={item['key']:item for item in old}
        self.needed=extra.get('required_panels',{p['key']:[p['key']] for p in old})
        declared=[p['key'] for p in recipe['sheets']]
        if len(set(declared))!=len(declared) or set(declared)!=set(self.needed) or set(declared)!=set(self.previous):
            raise ValueError('制版、试穿清单与已装配裁片不一致')
        if self.actor.src==self.out or self.out.exists():
            raise ValueError('新版本须另存，保留已有工程')
        strip(self.actor,old)
        self.withdrawn=set(recipe.get('withdraw',[]))
        if not self.withdrawn<=set(self.needed):
            raise ValueError('未挂载的裁片无法撤下')
        if self.withdrawn:
            removed={target for k in self.withdrawn for target in self.needed[k]}
            absent={self.actor.parts[target]['node'] for target in removed}
            if any(self.actor.g['nodes'][j].get('children') for j in absent):
                raise ValueError('撤件带子节点，请先解除挂接')
            for i in absent:
                node=self.actor.g['nodes'][i]
                node.pop('mesh',None)
                node.pop('skin',None)
                node.pop('weights',None)
            for scene in self.actor.g['scenes']:
                scene['nodes']=[i for i in scene['nodes'] if i not in absent]
            for node in self.actor.g['nodes']:
                if node.get('children'):
                    node['children']=[i for i in node['children'] if i not in absent]
                    if not node['children']:node.pop('children')
            self.actor.m['parts']={k:v for k,v in self.actor.m['parts'].items() if v['key'] not in removed}
            self.needed={k:v for k,v in self.needed.items() if k not in self.withdrawn}
        self.bones=fit_bones(self.actor, recipe.get('fitting_basis'))
        self.frames=[]
        self.rig={}
        self.pattern=Pattern(0,len(recipe.get('releases',[])),**recipe['solver'])
        self.schedule=dict(schema=self.pattern.wire,frames=self.frames,gates=recipe.get('releases',[]),
                           surfaces=[],mirrors=recipe.get('mirrors',[]),accessories=[])
        self.sheets={}
        self.records={}
        self.shifts={}
        self.planned={}
        self.files=[]
        self.compiled={}
        self.preview={}
        self.asset_basis=matrix(extra.get('fit_pose'))

    def relative(self,file):
        return (self.spec.parent/file).resolve()

    def frame(self,name):
        if name not in self.rig:
            fitted=self.bones[name]
            self.rig[name]=len(self.frames)
            self.pattern.pivots[len(self.frames)]=fitted[:3,3]
            self.frames.append(dict(bone=name, inverse=np.linalg.inv(fitted)[:3].tolist()))
        return self.rig[name]

    def load_sheet(self, spec):
        k=spec['key']
        src=self.relative(spec['paper'])
        formed=self.relative(spec['formed']) if spec.get('formed') else None
        mesh=paper(src,spec['spacing'],formed,detail=spec.get('detail',0.))
        key=spec['material']
        material=Weave(**self.recipe['materials'][key])
        if 'offset' in spec:
            shift=np.asarray(spec['offset'],float)
            mesh.xyz+=shift;mesh.source+=shift
        if 'paint' in spec:
            with np.load(self.relative(spec['paint'])) as masks:
                if 'position' in masks:
                    if masks['position'].shape!=mesh.xyz.shape:raise ValueError('修改纸样后需重新配准 '+k)
                    mesh.xyz=masks['position'].copy()
                if 'pin' in masks:mesh.pin=masks['pin'].copy()
        if spec.get('register'):
            from arrange import register
            prim=self.actor.prim(self.needed[k][0])
            surface=point(self.asset_basis,self.actor.array(prim['attributes']['POSITION']))
            faces=self.actor.array(prim['indices']).reshape(-1,3)
            mesh.xyz=register(mesh.xyz,mesh.triangles,surface,faces,spec['register'])
        attach=spec['attach']
        fixed={int(i):(attach,-1,0.) for i in np.flatnonzero(mesh.pin>spec.get('threshold',.95))}
        for item in spec.get('holds',[]):
            selection=np.asarray(item['ids'],int)
            if selection.min()<0 or selection.max()>=len(mesh.xyz):
                raise ValueError('挂点超出裁片 '+k)
            for i in selection:
                if not item.get('bone'):fixed.pop(int(i),None)
                else:fixed[int(i)]=(item['bone'],item.get('gate',-1),item.get('compliance',0.))
        anchors=[(i,self.frame(name),gate,c) for i,(name,gate,c) in fixed.items()]
        if not anchors and not spec.get('loose',False):
            raise ValueError('裁片缺固定端 '+k)
        self.planned[k]=(spec,mesh,material,anchors)
        self.records[k]=dict(material=key,vertices=len(mesh.xyz),faces=len(mesh.triangles),
                             paper=digest(src),formed=digest(formed) if formed else None,
                             fixed=len(fixed),anchors=anchors)

    def assemble(self):
        if self.recipe.get('assembly'):
            from arrange import Stack
            setup=self.recipe['assembly'].copy()
            seq=setup.pop('stack')
            if not set(seq)<=set(self.previous):
                raise ValueError('未登记的叠穿件')
            stack=[k for k in seq if k not in self.withdrawn]
            obstacles=[]
            if setup.pop('solids',False):
                for obj in self.recipe.get('obstacles',[]):
                    obstacles.append((self.ends(obj),obj['radius']))
            if len(stack)>1 or (stack and obstacles):
                mesh={k:self.planned[k][1] for k in stack}
                thick={k:self.planned[k][2].thickness for k in stack}
                height={}
                for k in stack:
                    prim=self.actor.prim(self.needed[k][0])
                    src=point(self.asset_basis,self.actor.array(prim['attributes']['POSITION']))
                    height[k]=measure(mesh[k],src,.90)
                self.shifts=Stack(mesh,stack,thick,height,obstacles=obstacles,**setup).clear()
        for k,(spec,mesh,material,anchors) in self.planned.items():
            if k in self.shifts:
                move=self.shifts[k]
                mesh.xyz+=move
                self.records[k]['assembly_mm']=np.percentile(np.linalg.norm(move,axis=1)*1000,[50,95,100]).round(3).tolist()
            self.compile_sheet(k,spec,mesh,material,anchors)

    def compile_sheet(self,k,spec,mesh,material,anchors):
        metric=mesh.metric(spec['developed']) if spec.get('developed') else None
        if spec.get('refine'):
            regions=spec['refine']
            base=len(mesh.xyz)
            mesh,metric=mesh.refine(regions,metric,anchors)
            self.records[k].update(original_vertices=base,vertices=len(mesh.xyz),
                                   faces=len(mesh.triangles),fixed=len(anchors))
        if metric is not None:self.records[k]['area_ratio']=np.percentile(metric,[0,50,100]).round(4).tolist()
        ids=self.pattern.cloth(mesh.xyz,mesh.triangles,material,frame=self.frame(spec['attach']),
                               grain=mesh.grain,fixed=anchors,metric=metric)
        self.sheets[k]=(mesh,ids)
        if 'stays' in spec:
            self.stays(k,spec['stays'])
        self.records[k]['area_mass_kg']=float(sum(self.pattern.points[i][3] for i in ids))

    def corrective(self,terms):
        """Use the actor's own named channels, relative to the fitting pose."""
        if not terms:return
        channels=self.recipe.get('shape_rest',{})
        if not channels or not np.isfinite(list(channels.values())).all():
            raise ValueError('请先记录制版时人体的修形通道')
        self.schedule['shape_rest']=list(channels.items())
        data=[(self.frame(name),channel,*delta) for name,channel,*delta in terms]
        self.pattern.shape(len(self.pattern.eyes)-1,len(channels),data)

    def stays(self,key,anchors):
        """Lock a picked portion of a seam to points on a flexible lining.
        The card stores the fitted coordinates and contributor weights.
        No extra simulation, motion keys or second set of render transforms.
        """
        mesh,ids=self.sheets[key]
        occupied={eye[0] for eye in self.pattern.eyes}
        for row in anchors:
            index=row['index']
            if index<0 or index>=len(ids) or ids[index] in occupied:
                raise ValueError('请检查暗系位置或重复的缝合点 '+key)
            parts=[(self.frame(name),*point,weight) for name,point,weight in row['hold']]
            if not parts or min(p[-1] for p in parts)<=0 or not np.allclose(
                    np.sum([np.asarray(p[1:4])*p[4] for p in parts],axis=0),mesh.xyz[index],atol=1.e-7):
                raise ValueError('暗系贴合点与纸样不对应 '+key)
            self.pattern.hold_skin(int(ids[index]),parts)
            self.corrective(row.get('terms'))
            # A closed stay has no free fold. Its residual contains the
            # lining's curvature, which cannot pack down to a flat chord.
            self.pattern.crush.pop(int(ids[index]),None)
            occupied.add(ids[index])
        self.records[key]['stays']=len(anchors)

    def ends(self,obj):
        if 'local' in obj:
            return [point(self.bones[j],v) for j,v in zip(obj['frames'],obj['local'])]
        if 'points' in obj:return obj['points']
        return [self.bones[j][:3,3] for j in obj['frames']]

    def dress(self):
        for spec in self.recipe['sheets']:
            if spec["key"] not in self.withdrawn:self.load_sheet(spec)
        self.assemble()
        for mount in self.recipe.get('mounts',[]):
            self.mount(mount)
        for obj in self.recipe.get('obstacles',[]):
            a,b=obj['frames']
            self.pattern.capsule(self.frame(a),self.frame(b),*self.ends(obj),obj['radius'],obj.get('friction',.18))
        for seam in self.recipe.get('seams',[]):
            if self.withdrawn.intersection(seam['sheets']):continue
            a,b=(self.sheets[n][1] for n in seam['sheets'])
            for i,j in seam['pairs']:
                if not (0<=i<len(a) and 0<=j<len(b)):raise ValueError('缝点超出原裁片')
                if seam.get('thread'):
                    self.pattern.thread(a[i],b[j],seam['length'],seam.get('compliance',.0005),
                                        seam.get('viscosity',.001))
                else:
                    self.pattern.seam(a[i],b[j],seam.get('length',0.),seam.get('compliance',.00001))
        for item in self.recipe.get('accessories',[]):
            from guides import attach
            attach(self,item)
        for spec in self.recipe['sheets']:
            if spec["key"] not in self.withdrawn:self.map_sheet(spec)
        for shell in self.recipe.get('contact_shells', []):
            self.contact_shell(shell)
        return self

    def contact_shell(self, spec):
        """Sample a fitted, non-simulated lining as a kinematic D3 boundary.

        The triangles share the solver's usual point, edge and swept contacts.
        No extra display, forces or second set of motions is introduced. A
        removable boundary must leave together with the supporting surface.
        """
        if self.withdrawn.intersection(spec.get('with', [])):
            return
        path = self.relative(spec['path'])
        with np.load(path, allow_pickle=False) as shell:
            v = shell['xyz'].astype(float)
            tri = shell['triangles'].astype(int)
            anchors = shell['anchors'].tolist()
            blend = None
            terms = {}
            if 'weight' in shell:
                names = shell['bones']
                local = shell['local']
                weight = shell['weight']
                if (weight.shape!=names.shape or weight.ndim!=2 or
                        local.shape!=(*weight.shape,3) or len(weight)!=len(v)
                        or not np.isfinite(local).all() or np.any(weight<0)
                        or not np.allclose(weight.sum(1),1.)
                        or not np.allclose(np.einsum('ijk,ij->ik',local,weight),v,atol=1.e-6)):
                    raise ValueError('混合贴里接触面与拟合姿势不符')
                if 'offsets' in shell:
                    for i,b,c,dx,dy,dz in shell['offsets']:
                        if not (0<=int(i)<len(v) and 0<=int(b)<names.shape[1]):
                            raise ValueError('接触壳修形挂接越界')
                        terms.setdefault(int(i),[]).append(
                            (str(names[int(i),int(b)]),int(c),dx,dy,dz))
                blend = [[(self.frame(str(b)),*x,float(w)) for b,x,w in zip(row,p,ratio) if w>0]
                         for row,p,ratio in zip(names,local,weight)]
        if (v.ndim != 2 or v.shape[1] != 3 or len(anchors) != len(v)
                or tri.ndim != 2 or tri.shape[1] != 3 or not len(tri)
                or tri.min() < 0 or tri.max() >= len(v) or not np.isfinite(v).all()):
            raise ValueError('贴体边界缺面、点或有效的挂接')
        if len(set(tri.ravel())) != len(v) or spec['thickness'] <= 0:
            raise ValueError('贴体边界有游离点或厚度无效')
        start = len(self.pattern.points)
        half = .5 * spec['thickness']
        friction = spec['friction']
        for i, (pos, name) in enumerate(zip(v, anchors)):
            frame_id = self.frame(name)
            self.pattern.points.append((*pos, 1., half, friction, frame_id))
            if blend is not None:
                self.pattern.hold_skin(start+i,blend[i])
                self.corrective(terms.get(i))
            else:
                self.pattern.hold(start+i, frame_id)
        self.schedule['schema']=self.pattern.wire
        self.pattern.faces.extend((*t, 0., 0.) for t in tri+start)
        self.records.setdefault('contact_shells', []).append(dict(
            first=start, vertices=len(v), faces=len(tri), source=digest(path)))

    def mount(self,record):
        # Re-parent a rigid attachment to the measured frame in the fitting
        # pose. Do not use it to drive or partially double-skin a free sheet.
        key=record['key']
        if key in {s for group in self.needed.values() for s in group}:
            raise ValueError('自由面不能同时作为刚性件 '+key)
        name=record['bone']
        old=record['from']
        def move(n):
            return self.bones[n]@self.actor.ibm[self.actor.joint(n)].reshape(4,4).T
        change=np.linalg.inv(move(name))@move(old)
        mesh=self.actor.g['meshes'][self.actor.parts[key]['mesh']]
        for surface in mesh['primitives']:
            if 'targets' in surface:raise ValueError('带修形的件不可刚接 '+key)
            a=surface['attributes']
            for tag in ('0','1'):
                j='JOINTS_'+tag
                if j not in a:continue
                joint=self.actor.array(a[j])
                weight=self.actor.array(a['WEIGHTS_'+tag])
                mask=weight>0
                if np.any(joint[mask]!=self.actor.joint(old)):
                    raise ValueError('仅可改挂原刚接的件 '+key)
                joint[mask]=self.actor.joint(name)
                a[j]=self.actor.put(joint,5123)
            a['POSITION']=self.actor.put(point(change,self.actor.array(a['POSITION'])),bounds=True)
            for attr in ('NORMAL','TANGENT'):
                if attr not in a:continue
                vec=self.actor.array(a[attr])
                vec[:,:3]=vec[:,:3]@change[:3,:3].T
                a[attr]=self.actor.put(vec)

    def map_sheet(self,spec):
        k=spec['key']
        old=self.previous[k]
        sheet,ids=self.sheets[k]
        prefix=old['prefix']
        anchor=old['anchor']
        index=append_controls(self.actor,prefix,anchor,len(ids))
        slot=len(self.pattern.skins)
        for i in ids:
            self.pattern.bind(i,(1.,0.,0.),frame=self.frame(anchor),bind=frame(self.bones[anchor]))
        spacing=spec['spacing']
        # The intact drape and normal/tangent deltas are preserved. Store
        # P - sum(w_i X_i) relative to a common origin, with X_i in the
        # corresponding inverse bind. At rest the skin recovers P. When
        # moving it yields sum(w_i x_i) + sum(w_i R_i) (P - sum(w_i X_i)).
        # This does not require a shader, an extra bone or a per-frame fit.
        if k in self.shifts:
            # Assembly displacements live on the original pattern.
            register=self.planned[k][1].map_skin(spacing*spec.get('falloff',.98))
        project=sheet.embedding()
        base_to_asset=np.linalg.inv(self.asset_basis)
        origin=sheet.xyz.mean(axis=0)
        rest=point(base_to_asset,sheet.xyz)-point(base_to_asset,origin)
        parent=self.actor.ibm[self.actor.joint(anchor)].reshape(4,4).T
        self.actor.ibm[index:index+len(ids),12:15]+=rest@parent[:3,:3].T
        parts=self.needed[k]
        record=self.records[k]
        record['surface']=[]
        record['embedding']='material-triangle'
        display=[]
        if old.get('targets',parts)!=parts:raise ValueError('裁片与显示件不符 '+k)
        for target in parts:
            geom=self.actor.parts[target]
            for sub,primitive in enumerate(self.actor.g['meshes'][geom['mesh']]['primitives']):
                attrs=primitive['attributes']
                p=point(self.asset_basis,self.actor.array(attrs['POSITION']))
                if k in self.shifts:
                    idx,mass,_=register(p)
                    adjust=np.sum(self.shifts[k][idx]*mass[:,:,None],axis=1)
                    p=p+adjust
                idx,mass,dist=project(p)
                base=np.sum(sheet.xyz[idx]*mass[:,:,None],axis=1)
                residual=p-base
                attrs['POSITION']=self.actor.put(point(base_to_asset,origin+residual),bounds=True)
                display.append(p)
                # Preserve the neutral surface in fitting coordinates for
                # the Blender sidebar, where there is no running skeleton.
                suffix=k+'/'+str(len(record['surface']))
                self.preview[suffix+'/positions']=p.astype('<f4')
                self.preview[suffix+'/faces']=self.actor.array(primitive['indices']).reshape(-1,3)
                if dist.max()>spec.get('max_offset',spacing*2.1):
                    raise ValueError(f'{k} 显示面与裁片距离过大 {dist.max():.4f} m')
                attrs['JOINTS_0']=self.actor.put(index+np.pad(idx,((0,0),(0,1))),5123)
                attrs['WEIGHTS_0']=self.actor.put(np.pad(mass,((0,0),(0,1))))
                attrs.pop('JOINTS_1',None)
                attrs.pop('WEIGHTS_1',None)
                record['surface'].append(dict(key=target,material=sub,vertices=len(p),
                                              max_mm=round(float(dist.max())*1000,3)))
        if spec.get('coverage',.92)>0:
            loft=measure(sheet,np.concatenate(display),spec.get('coverage',.92))
            packing=spec.get('loft',1.)
            if not 0<=packing<=1:raise ValueError('压实褶量应在 0–1')
            # Keep the full relief as well as the load-bearing share.
            # The compressed skin needs the former, the contact law the latter.
            self.pattern.relief.update(zip(ids,loft*packing))
            self.pattern.crest.update(zip(ids,loft.max(axis=1)))
            record['relief_mm']=np.round(np.percentile(loft,[50,90,100],axis=0)*1000,2).tolist()
        self.schedule['surfaces'].append(dict(key=k,anchor=anchor,prefix=prefix,targets=parts,
            start=slot,count=len(ids),first=int(ids[0]),bindings=len(record['surface'])))

    def save(self):
        self.pattern.settings[3]=len(self.frames)
        payload=self.pattern.data()
        self.schedule['schema']=self.pattern.wire
        solver=Dynamics(payload)
        solver.sample([IDENTITY]*len(self.frames),gates=[1]*self.pattern.settings[4],
                      values=np.zeros(self.pattern.values))
        self.schedule.update(file='dynamics.f32',sha256=hashlib.sha256(payload.tobytes()).hexdigest(),
                             points=len(self.pattern.points),controls=len(self.pattern.skins))
        self.meta['required_panels']=self.needed
        self.meta['dynamics']=self.schedule
        self.meta['wardrobe']=dict(items={target:dict(panel=k) for k,group in self.needed.items() for target in group})
        self.meta.pop('contact_segments',None)
        if 'edition' in self.recipe:
            self.actor.m['title']=self.recipe['edition']
            record=fitted_basis(self.actor,self.recipe.get('fitting_basis'))
            if 'edition' in record:record['edition']=self.recipe['edition']
        self.actor.save(self.out)
        for path in self.files:
            shutil.copyfile(path,self.out/path.name)
        for name,data in self.compiled.items():(self.out/name).write_bytes(data)
        payload.tofile(self.out/'dynamics.f32')
        np.savez_compressed(self.out/'supports.npz',**{
            f'{key}/{name}':value for key,(s,ids) in self.sheets.items()
            for name,value in [('xyz',s.xyz),('faces',s.triangles),('pin',s.pin),('selection',s.samples),('owner',s.owner)]})
        if self.pattern.guides:
            raw=np.array([row[:2] for row in self.pattern.guides],int)
            used,lines=np.unique(raw.ravel(),return_inverse=True)
            self.preview['lines']=lines.reshape(-1,2)
            self.preview['guides']=np.array([self.pattern.points[i][:3] for i in used],'<f4')
        np.savez_compressed(self.out/'reference.npz',**self.preview)
        snapshot=json.loads(json.dumps(self.recipe))
        snapshot['source']=str(self.actor.src)
        snapshot['materials']={k:asdict(Weave(**v)) for k,v in snapshot['materials'].items()}
        for row in snapshot['sheets']:
            for name in ('paint','paper','formed'):
                if row.get(name):row[name]=str(self.relative(row[name]))
        for prop in snapshot.get('accessories',[]):prop['path']=str(self.relative(prop['path']))
        for shell in snapshot.get('contact_shells',[]):shell['path']=str(self.relative(shell['path']))
        dump(self.out/'fitting.json',snapshot)
        dump(self.out/'binding.json',dict(input=digest(self.spec),body=self.actor.m['sha256'],
            source=digest(self.actor.src/'motion.json'),panels=self.records,network=self.schedule['sha256']))
        print(self.out.name,len(self.pattern.points),'points',len(self.pattern.faces),'faces',
              len(self.pattern.guides),'segments',len(self.pattern.skins),'controls')
        return self.out
