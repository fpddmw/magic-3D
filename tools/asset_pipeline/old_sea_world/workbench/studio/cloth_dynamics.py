"""F4 editing on a copy in the existing 旧海 sidebar. The compiler stays external."""
from pathlib import Path
import json
import subprocess

import bpy
import bmesh
import numpy as np
from mathutils import Vector

from .files import fresh, unique, load_recipe
from .rig import WORK, dump

HERE = Path(__file__).resolve().parents[1]
EDIT = WORK/'dynamics'/'edits'
PIN = 'F4 固定'
PROPS = {
    'density': ('面密度 kg/m²', .001, 5.),
    'thickness': ('织物厚度 m', .0001, .05),
    'packing': ('褶面压缩柔度 1/Pa', 0., 5.),
    'bend': ('弯曲刚度 N·m', .000001, .1),
    'fold': ('保留原褶', 0., 1.),
    'warp': ('经向刚度 N/m', 1., 100000.),
    'weft': ('纬向刚度 N/m', 1., 100000.),
    'bias': ('斜向刚度 N/m', 1., 100000.),
    'friction': ('摩擦系数', 0., 2.),
    'pressure': ('正向风阻', 0., 4.),
    'skin': ('切向风阻', 0., 1.),
}


def call(args, log):
    with log.open('x') as stream:
        result = subprocess.run([HERE/'studio.command','dynamics',*args],stdout=stream,stderr=subprocess.STDOUT)
    if result.returncode:
        raise RuntimeError('未发布，工作副本已保留。' + str(log))


def layers(scene):
    return [ob for ob in scene.objects if 'f4_sheet' in ob]


def reference(scene, folder, binding):
    """Neutral, unskinned F3 surfaces and actual rod axes for editing F4."""
    library=folder/'reference.npz'
    if not library.exists():return
    def add(name,kind,verts,edges,faces,color):
        mesh=bpy.data.meshes.new(name)
        mesh.from_pydata(verts[:,[0,2,1]]*[1,-1,1],edges,faces)
        mesh.update()
        ob=bpy.data.objects.new(name,mesh)
        scene.collection.objects.link(ob)
        ob['f4_reference']=kind
        ob.color=(*color,1.)
        ob.hide_select=True
        ob.hide_render=True
        if faces is not None and len(faces):
            mesh.polygons.foreach_set('use_smooth',np.ones(len(mesh.polygons),bool))
        else:
            ob.show_in_front=True
            ob.show_wire=True
        return ob
    with np.load(library,allow_pickle=False) as src:
        if 'drape_origin' not in scene:
            for key,row in binding['panels'].items():
                for i,surface in enumerate(row['surface']):
                    prefix=key+'/'+str(i)
                    ob=add('F3  '+surface['key'],'fit',src[prefix+'/positions'],[],
                           src[prefix+'/faces'],(.64,.59,.49))
                    ob['f4_part']=key
        if 'guides' in src:
            add('F4  引导线','axes',src['guides'],src['lines'],[],(.63,.22,.028))


def load_surface(scene, folder):
    project = load_recipe(folder/'fitting.json')
    binding = load_recipe(folder/'binding.json')
    reference(scene,folder,binding)
    scene['f4_pack'] = str(folder)
    scene['f4_compare'] = str(folder)
    objects = []
    with np.load(folder/'supports.npz',allow_pickle=False) as archive:
        for spec in project['sheets']:
            key = spec['key']
            if key in project.get('withdraw',[]):continue
            mesh = bpy.data.meshes.new('F4 '+key)
            v = archive[key+'/xyz'][:,[0,2,1]]*[1,-1,1]
            mesh.from_pydata(v, [], archive[key+'/faces'])
            mesh.update()
            ob = bpy.data.objects.new('F4  '+key,mesh)
            scene.collection.objects.link(ob)
            ob['f4_sheet'] = key
            ob['f4_anchor'] = spec['attach']
            for field,(_,lo,hi) in PROPS.items():
                ob[field] = float(project['materials'][spec['material']].get(field,0.))
                ob.id_properties_ui(field).update(min=lo,max=hi,precision=6)
            group = ob.vertex_groups.new(name=PIN)
            pins = binding['panels'][key]['anchors']
            if pins:group.add([int(x[0]) for x in pins],1.,'REPLACE')
            ob.show_in_front=True
            ob.show_wire=True
            ob.show_all_edges=True
            ob.display_type='WIRE'
            ob.color=(.017,.37,.41,1.)
            ob.hide_render=True
            objects.append(ob)
    if not objects:raise ValueError('未找到 F4 裁片')
    bpy.context.view_layer.update()
    if bpy.context.mode!='OBJECT':bpy.ops.object.mode_set(mode='OBJECT')
    bpy.ops.object.select_all(action='DESELECT')
    first=objects[0]
    first.select_set(True)
    bpy.context.view_layer.objects.active=first
    return objects


def publish(scene):
    folder=Path(scene['f4_pack'])
    spec=load_recipe(folder/'fitting.json')
    dest=fresh(unique(EDIT))
    active={str(o['f4_sheet']):o for o in layers(scene)}
    loaded=load_recipe(folder/'binding.json')['panels']
    with np.load(folder/'supports.npz',allow_pickle=False) as src:
        for index,s in enumerate(spec['sheets']):
            key=s['key']
            if key in spec.get('withdraw',[]):continue
            ob=active[key]
            v=src[key+'/xyz']
            if len(ob.data.vertices)!=len(v):
                raise ValueError('拓扑已改动，请回 F3 重建 '+key)
            p=np.array([ob.matrix_world @ vert.co for vert in ob.data.vertices])
            if not np.allclose(p,v[:,[0,2,1]]*[1,-1,1],atol=.00001):
                raise ValueError('支撑位置已移动，请在雕刻面上改形再重建 '+key)
            group=ob.vertex_groups[PIN].index
            mask=np.array([any(g.group==group and g.weight>.5 for g in vert.groups)
                           for vert in ob.data.vertices],float)
            s['attach']=ob['f4_anchor']
            # A read-only round trip must preserve the source pin order,
            # including sparse additions and release handles supplied by F3.
            if {p[0] for p in loaded[key]['anchors']}!=set(np.flatnonzero(mask)):
                mask_file=dest/f'pin-{index:02d}.npz'
                changes={}
                if s.get('paint'):
                    with np.load(s['paint'],allow_pickle=False) as old:
                        changes.update({k:old[k] for k in old.files})
                changes['pin']=mask
                np.savez_compressed(mask_file,**changes)
                s['paint']=str(mask_file)
                holds=[]
                for item in s.get('holds',[]):
                    selected=[int(i) for i in item['ids'] if mask[i] and item.get('bone')]
                    if selected:holds.append(dict(item,ids=selected))
                s['holds']=holds
            original=spec['materials'][s['material']]
            edits={field:float(ob[field]) for field in PROPS if float(ob[field])!=original.get(field,0.)}
            if edits:
                token='sheet-'+str(index)
                while token in spec['materials']:token+='_'
                s['material']=token
                spec['materials'][token]={**original,**edits}
    target=dest/'fit'
    dump(dest/'fitting.json',spec)
    bpy.ops.wm.save_as_mainfile(filepath=str(dest/'edit.blend'),copy=True,compress=True)
    call(['fit',dest/'fitting.json',target],dest/'publish.log')
    scene['f4_compare']=scene['f4_pack']
    scene['f4_pack']=str(target)
    return target


class OS_OT_cloth_dynamics(bpy.types.Operator):
    bl_idname = 'os.cloth_dynamics'
    bl_label = '布面动力学'
    action:bpy.props.StringProperty()
    key:bpy.props.StringProperty()

    def execute(self,context):
        sc=context.scene
        try:
            if self.action=='pin' or self.action=='free':
                obj=context.object
                group=obj.vertex_groups[PIN]
                bm=bmesh.from_edit_mesh(obj.data)
                layer=bm.verts.layers.deform.verify()
                for pt in bm.verts:
                    if pt.select:pt[layer][group.index]=1. if self.action=='pin' else 0.
                bmesh.update_edit_mesh(obj.data)
                return {'FINISHED'}
            if context.mode!='OBJECT':bpy.ops.object.mode_set(mode='OBJECT')
            if self.action=='prepare':
                src=Path(sc.get('drape_result',sc['drape_origin']))
                dest=fresh(unique(EDIT))
                call(['prepare',src,dest/'fitting.json'],dest/'prepare.log')
                call(['fit',dest/'fitting.json',dest/'fit'],dest/'publish.log')
                load_surface(sc,dest/'fit')
            elif self.action=='select':
                ob=sc.objects[self.key]
                bpy.ops.object.select_all(action='DESELECT')
                for item in layers(sc):item.hide_set(item!=ob)
                ob.select_set(True)
                context.view_layer.objects.active=ob
                ob.vertex_groups.active_index=ob.vertex_groups[PIN].index
                bpy.ops.object.mode_set(mode='EDIT')
                bpy.ops.mesh.select_mode(type='VERT')
                bpy.ops.mesh.select_all(action='DESELECT')
                bpy.ops.object.vertex_group_select()
                for area in context.screen.areas:
                    if area.type=='VIEW_3D':area.spaces.active.overlay.show_overlays=True
            elif self.action in ('axes','fit'):
                group=[ob for ob in sc.objects if ob.get('f4_reference')==self.action]
                visible=any(not ob.hide_get() for ob in group)
                for ob in group:ob.hide_set(visible)
            elif self.action=='show':
                for item in layers(sc):item.hide_set(False)
            elif self.action=='hide':
                for item in layers(sc):item.hide_set(True)
            elif self.action=='publish':
                self.report({'INFO'},str(publish(sc)))
            elif self.action in {'play','compare'}:
                command=[HERE/'Motion.command',sc['f4_pack']]
                if self.action=='compare':command.append(sc['f4_compare'])
                subprocess.Popen(command)
        except Exception as error:
            self.report({'ERROR'},str(error))
            return {'CANCELLED'}
        return {'FINISHED'}


class OS_PT_cloth_dynamics(bpy.types.Panel):
    bl_space_type='VIEW_3D'
    bl_region_type='UI'
    bl_category='旧海'
    bl_label='F4–F5 · 受力面与试穿'

    def draw(self,context):
        sc=context.scene
        ui=self.layout
        def button(ui,cmd,title):
            op=ui.operator('os.cloth_dynamics',text=title)
            op.action=cmd
            return op
        if 'f4_pack' not in sc:
            button(ui,'prepare','从已发布的游戏面建立受力网')
            return
        row=ui.row(align=True)
        button(row,'show','显示全部支撑')
        button(row,'hide','隐藏支撑')
        row=ui.row(align=True)
        if any(ob.get('f4_reference')=='fit' for ob in sc.objects):button(row,'fit','造型面显隐')
        if any(ob.get('f4_reference')=='axes' for ob in sc.objects):button(row,'axes','引导线显隐')
        ui.label(text='选中裁片后，橙点表示当前挂点')
        grid=ui.grid_flow(columns=2,align=True)
        for item in layers(sc):
            button(grid,'select',item['f4_sheet']).key=item.name
        ob=context.object
        if ob and 'f4_sheet' in ob:
            if context.mode=='EDIT_MESH':
                row=ui.row(align=True)
                button(row,'pin','固定所选')
                button(row,'free','松开所选')
            ui.prop(ob,'["f4_anchor"]',text='主挂点')
            for field,(label,_,_) in PROPS.items():
                ui.prop(ob,'["'+field+'"]',text=label)
        button(ui,'publish','另存受力网、材料和试穿包')
        row=ui.row(align=True)
        button(row,'play','Godot 试穿')
        button(row,'compare','同动作对照')


def register():
    for cls in (OS_OT_cloth_dynamics,OS_PT_cloth_dynamics):
        if not getattr(bpy.types,cls.__name__,None):bpy.utils.register_class(cls)


def install(folder):
    project=load_recipe(folder/'fitting.json')
    src=Path(project['source'])
    if (src/'S4.blend').exists():
        from . import drape_panel
        drape_panel.install(src)
    else:
        bpy.ops.wm.read_factory_settings(use_empty=True)
    register()
    sc=bpy.context.scene
    meshes=load_surface(sc,folder)
    points=np.concatenate([np.asarray([p.co[:] for p in m.data.vertices]) for m in meshes])
    for area in bpy.context.screen.areas:
        if area.type!='VIEW_3D':continue
        space=area.spaces.active
        space.show_region_ui=True
        space.overlay.show_overlays=True
        space.shading.color_type='MATERIAL' if 'drape_origin' in sc else 'OBJECT'
        view=space.region_3d
        view.view_perspective='ORTHO'
        view.view_rotation=Vector((.28,1,-.08)).to_track_quat('-Z','Y')
        view.view_location=Vector((points.max(0)+points.min(0))*.5)
        view.view_distance=float(np.linalg.norm(points.max(0)-points.min(0))*.93)
    print('F4',len(meshes),folder)
