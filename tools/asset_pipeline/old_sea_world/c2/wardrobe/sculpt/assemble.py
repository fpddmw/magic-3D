"""Open a guarded 781 S3 copy and add editable, full-density S4–S5 pieces.

The stage carries the original head and hand, controls, actions, paper and
Multires. Only the new sculpt objects are fitted-pose meshes. Their layers
are additive shape keys. Godot receives its own live derivative from Press.
"""
from pathlib import Path
import sys
import struct
import json
import hashlib

import bpy
import numpy as np
from mathutils import Vector

HERE=Path(__file__).resolve().parent
sys.path.insert(0,str(HERE.parent/'fibula'))
from take import source
from dress import blender, land, section, mesh, stow
from studio import form, tailoring, files

LEVELS=['01 · 贴里','02 · 腰带','03 · 蓝裙','04 · 反襟与回片','05 · 披与袖',
        '06 · 左靴','07 · 右靴','08 · 日轮','09 · 单珠','10 · 冠辫',
        '11 · 肩前与背后长绺','12 · 离束与梢丝']
BINS={'A1':0,'D':1,'B':2,'C':3,'E':4,'F':4,'G':4,'A3':5,'A2':6,'H':7,'J':8}
LONG={'Cascade','Current','Nape','Rapids','Tendril','Foam'}
FINE={'Arcs','Strays','Relief','Drift','Zephyr'}


def group(key):
    if key.startswith('发-'):
        k=key[2:]
        return 11 if k in FINE else 10 if k in LONG else 9
    return BINS[key[:2] if key[0]=='A' else key[0]]


def read(p):
    return json.loads(p.read_text())


def rgb(s):
    value=np.asarray(list(bytes.fromhex(s)))/255.
    return np.where(value<.04045,value/12.92,((value+.055)/1.055)**2.4)


class Swatches:
    def __init__(self,pack):
        card=read(pack/'zones.json')
        study=read(pack/'05.json')
        self.slots=card['slots']
        self.inks={k:rgb(study['colours'].get(k,v['base'])) for k,v in card['tones'].items()}
        self.ramps={**card.get('ramps',{}),**study.get('ramps',{})}
        self.dyes={}

    def paint(self,k):
        if k in self.dyes:return self.dyes[k]
        mat=bpy.data.materials.new('05 / '+k)
        mat.use_nodes=True
        mat.diffuse_color=(*self.inks[k],1.)
        mat.roughness=.8
        tree=mat.node_tree
        bsdf=tree.nodes.get('Principled BSDF')
        bsdf.inputs['Base Color'].default_value=mat.diffuse_color
        bsdf.inputs['Roughness'].default_value=mat.roughness
        bsdf.inputs['Specular IOR Level'].default_value=.24
        if k in self.ramps:
            tone=tree.nodes.new('ShaderNodeVertexColor')
            tone.layer_name='Value'
            tone.location=(-800,140)
            sep=tree.nodes.new('ShaderNodeSeparateColor')
            sep.location=(-620,140)
            ramp=tree.nodes.new('ShaderNodeValToRGB')
            ramp.location=(-423,145)
            ramp.color_ramp.interpolation='EASE'
            chips=ramp.color_ramp.elements
            chips.remove(chips[1])
            for i,(position,swatch) in enumerate(self.ramps[k]):
                e=chips.new(position) if i else chips[0]
                e.position=position
                e.color=(*self.inks[swatch],1.)
            tree.links.new(tone.outputs[0],sep.inputs[0])
            tree.links.new(sep.outputs[0],ramp.inputs[0])
            tree.links.new(ramp.outputs[0],bsdf.inputs['Base Color'])
        self.dyes[k]=mat
        return mat

    def assign(self,o,tones):
        for i,k in enumerate(tones):
            mat=self.paint(k)
            name='os_mat_'+str(i)
            if name in o:o['before_05_'+str(i)]=o[name]
            if len(o.material_slots)>i:o.material_slots[i].material=mat
            else:o.data.materials.append(mat)
            o[name]=mat

    def originals(self,rig,folder):
        self.assign(rig.face,self.slots['skin'])
        self.assign(rig.scene.objects['Flow_Cap'],self.slots['hair/Flow_Cap'])
        for k,v in self.slots.items():
            if k.startswith('eye.'):self.assign(rig.scene.objects[k[4:]],v)
        rod=rig.scene.objects['05 · 月桂与海蓝石']
        # Keep the Blender staff, in its 781 grip. It carries the ordered
        # faces of the original GLB under the one old white study material.
        with (folder/'body.glb').open('rb') as fh:
            fh.seek(12)
            length=struct.unpack('<I',fh.read(4))[0]
            fh.seek(20)
            meta=json.loads(fh.read(length))
        part=next(x for x in read(folder/'motion.json')['parts'].values()if x['key']=='rod')
        sub=meta['meshes'][part['mesh']]['primitives']
        lengths=[meta['accessors'][a['indices']]['count']//3 for a in sub]
        if sum(lengths)!=len(rod.data.polygons):raise ValueError("05 原杖已变")
        self.assign(rod,self.slots['rod'])
        rod.data.polygons.foreach_set('material_index',np.repeat(np.arange(len(sub),dtype='i'),lengths))


def vector(mesh,name,field,scope='POINT'):
    """Keep cut coordinates as named attributes, without making a texture chart."""
    if field.ndim==2:
        att=mesh.attributes.new(name=name,type='FLOAT_VECTOR',domain=scope)
        x=np.zeros((len(field),3),'f')
        x[:,:field.shape[1]]=field
        att.data.foreach_set('vector',x.ravel())
    else:
        att=mesh.attributes.new(name=name,type='FLOAT',domain=scope)
        att.data.foreach_set('value',np.ascontiguousarray(field,'f'))


def sculpt(folio,record,cloth,swatches):
    name=record['name']
    p=folio/(name+'.npz')
    if hashlib.sha256(p.read_bytes()).hexdigest()!=record['sha256']:raise ValueError(name)
    with np.load(p) as z: raw=dict(z)
    layers=[(tag,raw.get('fit_'+tag,raw[tag]))for tag in record['layers']if np.any(raw[tag])]
    x=raw['block'].astype(float)
    if 'mounted' in raw:
        x=raw['mounted'].astype(float)-sum(d.astype(float)for _,d in layers)
    o=mesh(cloth,name,x,raw['tri'])
    o['sheet']=record['object']
    o['piece']=name
    o['paper_sha256']=record['sha256']
    o['fitting_frame']=781
    if layers:
        o.shape_key_add(name='原坯 · 781',from_mix=False)
        for tag,delta in layers:
            k=o.shape_key_add(name=tag,from_mix=False)
            land(k,x+delta)
            k.value=1.
        o.active_shape_key_index=len(layers)
    if 'dye' in raw:
        c=o.data.color_attributes.new(name='Value',domain='POINT',type='FLOAT_COLOR')
        rgba=np.ones((len(x),4),'f')
        rgba[:,:3]=raw['dye'][:,None]
        c.data.foreach_set('color',rgba.ravel())
    mat=[record['material']]
    if 'inlay' in raw:
        mat+=['bronze','gold']
        vector(o.data,'织边 · 分区',raw['inlay'],'FACE')
    swatches.assign(o,mat)
    if 'inlay' in raw:
        o.data.polygons.foreach_set('material_index',np.ascontiguousarray(raw['inlay'],'i'))
    for key,title in [('paper','纸样 · mm'),('grain','经纬'),('dist','自由边 · mm'),
                      ('last','鞋楦'),('section','车削'),('work','錾刻'),('chart','翻边')]:
        if key in raw:vector(o.data,title,raw[key])
    o.data.update()
    return o



def layout(s,selected,label):
    # Set up an ordinary Blender viewport. No load handlers or drivers.
    for o in bpy.context.selected_objects:o.select_set(False)
    bpy.context.view_layer.objects.active=selected
    selected.select_set(True)
    for area in bpy.context.screen.areas:
        if area.type!='VIEW_3D':continue
        a=area.spaces.active
        a.shading.type='SOLID'
        a.shading.light='STUDIO'
        a.shading.color_type='MATERIAL'
        a.shading.show_cavity=True
        a.shading.cavity_type='WORLD'
        a.shading.curvature_ridge_factor=1.
        a.overlay.show_overlays=False
        a.clip_start=.002
        a.clip_end=150.
        a.region_3d.view_location=Vector((0.,0.,.865))
        a.region_3d.view_distance=2.08
        a.region_3d.view_perspective='ORTHO'
        a.region_3d.view_rotation=Vector((.29,1.,-.055)).to_track_quat('-Z','Y')
    s.name='旧海  /  05   ·   '+label+'   ·   781'
    s['sculpt_folio']=label
    s['sculpt_plate']='05 · 781 造型定姿。可选衣片，在绿色三角形的形态键中收放 S4 / S5。'
    s.timeline_markers.new('05 · 立体裁剪与雕刻',frame=781)
    s.frame_preview_start=s.frame_preview_end=781
    s.use_preview_range=True
    s.cycles.samples=12
    s.cycles.use_denoising=True
    note=bpy.data.texts.new('读我 · 05')
    note.write('旧海之下  /  05   ·   '+label+'\n\n'
        '781 定姿雕刻。原衣片、发组、身体雕刻、首饰背销都在。原件已独立保留。\n'
        '展开 04 目录。选择新衣片，绿色三角形页下可逐笔撤回 S4 次褶、S5 装饰和发绺。\n'
        '双线使用本片面分区。收回 S5_双线会压平浮雕。看纯衣面请同时用单色白泥。\n'
        '这是可编辑高模，时间轴固定在 781。请在同版 Godot 试衣间检视动作和天气。\n'
        '色块用 05，未制作成衣纹理、烘焙或正式的游戏拓扑。另存后再修改。\n')


def assemble(dress,shop,label):
    target=shop/'bench'/label/'edit.blend'
    if target.exists():raise FileExistsError(str(target))
    sourcefile=shop/'actors'/label
    bank=shop/'forms'/label
    notes=read(bank/'catalogue.json')
    if notes['frame']!=781 or notes['units']!='mm':raise ValueError("非 781 制版空间")
    rig=source(dress/'stride')
    s=rig.scene
    collection=section(s.collection,'04 · '+label+' / 05  整身高模')
    bins=[section(collection,level)for level in LEVELS]
    swatches=Swatches(sourcefile)
    originals={o['study_layer']:o for o in s.objects if o.get('study_layer')}
    visible=rig.state()['pattern']
    for key,o in originals.items():
        if key in visible:tailoring.edit(rig,dict(tool='visible',piece=key,visible=False))
        else:stow(o)
    for o in s.objects:
        if o.name.startswith('Flow_') and o.name!='Flow_Cap':stow(o)
    swatches.originals(rig,sourcefile)
    built=[]
    for name,info in notes['items'].items():
        print('781',name,info['points'],flush=True)
        built.append(sculpt(bank,info,bins[group(name)],swatches))
    main=next(o for o in built if o['piece'].startswith('E1-00'))
    form.display(s,'full')
    layout(s,main,label)
    bpy.context.view_layer.update()
    rig.guard()
    target.parent.mkdir(parents=True,exist_ok=True)
    bpy.context.preferences.filepaths.save_version=0
    files.save_copy(rig,target)
    print(target,flush=True)


if __name__=='__main__':
    root,stage,tag=sys.argv[sys.argv.index('--')+1:]
    assemble(Path(root).resolve(),Path(stage).resolve(),tag)
