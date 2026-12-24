"""Keep the full S3 document intact under independent 781 sculpt collections."""
import json
import sys
from pathlib import Path

import bpy
import numpy as np

HERE = Path(__file__).resolve().parent
sys.path[:0]=[str(HERE), str(HERE.parents[2]/"workbench")]
from take import source, CLOTH
from studio import multires as mr, files, tailoring

NAMES = {'E1':'左肩至右腰','F1':'过肩长披','F2':'短肩披','G1':'左开袖','G2':'持杖开袖','H1':'左肩扣'}
LAYER = {'d01':'扣下收拢','d02':'垂褶与挤压','d03':'缝边与织物','d04':'贴身修正'}
# Axes follow the working copy, positive Z points towards the camera in glTF.
def blender(x):
    return np.ascontiguousarray(x[:,[0,2,1]]*[.001,-.001,.001],dtype='<f4')


def section(parent,name):
    c=bpy.data.collections.new(name)
    parent.children.link(c)
    return c


def land(ob,p):
    ob.data.foreach_set('co',blender(p).ravel())


def mesh(c,name,x,t):
    t=np.ascontiguousarray(t,dtype='<i4')
    m=bpy.data.meshes.new(name)
    m.vertices.add(len(x))
    m.vertices.foreach_set('co',blender(x).ravel())
    m.loops.add(t.size)
    m.loops.foreach_set('vertex_index',t.ravel())
    m.polygons.add(len(t))
    m.polygons.foreach_set('loop_start',np.arange(len(t),dtype='<i4')*3)
    m.polygons.foreach_set('use_smooth',np.ones(len(t),dtype=bool))
    m.update()
    ob=bpy.data.objects.new(name,m)
    c.objects.link(ob)
    return ob


def texture(ob,uv,t):
    layer=ob.data.uv_layers.new(name='Papier')
    paper=uv[t.ravel()].copy()
    paper[:,1]=1.-paper[:,1]
    layer.data.foreach_set('uv',np.asarray(paper,'<f4').ravel())


def cloth(c,k,d):
    game='source' in d
    ob=mesh(c,k+' · '+NAMES[k],d['x'] if game else d.get('base',d['x']),d['t'])
    ob['cloth']=k
    if game:
        ob.data.normals_split_custom_set_from_vertices(blender(d['n']*1000.))
        ob['surface']='游戏面'
    if not game and 'base' in d:
        ob.shape_key_add(name='S3 · 05')
        for key,title in LAYER.items():
            if key not in d:continue
            kb=ob.shape_key_add(name=title,from_mix=False)
            land(kb,d['base']+d[key])
            kb.value=1.
    coords=d['flat']-np.min(d['flat'],axis=0)
    uv=d.get('uv',(coords+8.)/(coords.max()+16.))
    texture(ob,uv,d['t'])
    return ob


def stow(o):
    o.hide_set(True)
    o.hide_render=True


def assemble(parent,version,out):
    r=source(parent)
    s=r.scene
    groups=section(s.collection,'03 · 05 / '+version.name)
    fabric=section(groups,'01 · 扣下与双袖')
    returns=section(groups,'02 · 里口与翻边')
    previous={o['study_layer']:o for o in s.objects if o.get('study_layer')}
    for k in CLOTH:
        d=dict(np.load(version/(k+'.npz')))
        tailoring.edit(r,dict(tool='visible',piece=k,visible=False))
        cloth(fabric,k,d)
        if (version/("Hem_"+k+".npz")).exists():
            g=dict(np.load(version/("Hem_"+k+".npz")))
            o=mesh(returns,'Hem_'+k+' · '+NAMES[k],g['x'],g['t'])
            o['hem']=k
            o['cloth']=k
            texture(o,g['uv'],g['t'])
            o.data.normals_split_custom_set_from_vertices(blender(g['n']*1000.))
    if (version/'H1.npz').exists():
        stow(previous['H1'])
        metal=section(groups,'03 · 左肩日轮')
        for key,title in [('H1','卷边与内座'),('Medallion','日轮浅浮雕')]:
            d=dict(np.load(version/(key+'.npz')))
            o=mesh(metal,key+' · '+title,d['x'],d['t'])
            if 'n' in d:o.data.normals_split_custom_set_from_vertices(blender(d['n']*1000.))
            o['pin']=key
            o['ornament']=key=='Medallion'
            texture(o,d['uv'],d['t'])
    if (version/'locks.json').exists():
        volumes=section(groups,'04 · R14 肩前与披背')
        flyaway=section(groups,'05 · 离束与散发')
        locks=json.loads((version/'locks.json').read_text())
        for key in locks.get('following',[]):
            old=s.objects['Flow_'+key]
            ob=old.copy()
            ob.data=old.data.copy()
            ob.name='Along_'+key
            volumes.objects.link(ob)
            ob['local_hair']=key
            ob['loose']=False
            ob.shape_key_add(name='S3 · 05')
            d=dict(np.load(version/('Along_'+key+'.npz')))
            kb=ob.shape_key_add(name='随肩下卷',from_mix=False)
            land(kb,d['base']+d['delta'])
            kb.value=1.
            stow(old)
        for key in locks['locks']:
            d=dict(np.load(version/('Lock_'+key+'.npz')))
            old=s.objects.get('Flow_'+key)
            if old:stow(old)
            ob=mesh(volumes if old else flyaway,'Lock_'+key,d['rest'],d['t'])
            ob['local_hair']=key
            ob['loose']=not bool(old)
            texture(ob,d['uv'],d['t'])
            if 'n' in d:ob.data.normals_split_custom_set_from_vertices(blender(d['n']*1000.))
            weights=d['w']
            for idx,group in enumerate(locks['bones']):
                v=ob.vertex_groups.new(name=group)
                verts,slot=np.nonzero(d['joints']==idx)
                levels=np.rint(weights[verts,slot]*1024).astype(int)
                for level in np.unique(levels):
                    if level>0:v.add(verts[levels==level].tolist(),float(level)/1024,'REPLACE')
            carrier=s.objects["OldSea_Locks"]
            ob.parent=carrier
            ob.modifiers.new('S3 · 33b','ARMATURE').object=carrier
    s['local_shoulder']=version.name
    s['form_note']='781 定姿。03 下的副本可独立雕刻。原 S3 控制片隐藏保留。'
    bpy.context.view_layer.update()
    r.guard()
    out.mkdir(parents=True,exist_ok=False)
    bpy.context.preferences.filepaths.save_version=0
    files.save_copy(r,out/'edit.blend')


if __name__=='__main__':
    assemble(*[Path(p).resolve() for p in sys.argv[sys.argv.index('--')+1:]])

