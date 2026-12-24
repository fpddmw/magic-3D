"""Build the 781 wardrobe studies as native attachments in the existing Old Sea workbench.
The saved nets are posed design geometry, never patterns, solver output or skinned meshes.
"""
import argparse
import json
import sys
from pathlib import Path

import bpy
import numpy as np

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parents[2] / 'workbench'))
from studio import form, form_inspect, history, native, revisions, views

BODY = HERE.parents[1] / 'studio-finish/FemaleMage-C23-Hair.blend'
STAFF = HERE.parent / 'p08/master/Staff.glb'
BODY_ID = '38d291a84b5b618c6cede1dc62460b88b12ebd71e7261a712f049d4e418b7e7b'
STAFF_ID = '9363aa6fc293aa047b093b0b144f3c7082313951e2bd808a1d1d910c29faf1c4'


def group(scene, label, obj):
    collection = scene.collection.children.get(label)
    if not collection:
        collection = bpy.data.collections.new(label)
        scene.collection.children.link(collection)
    collection.objects.link(obj)
    for old in tuple(obj.users_collection):
        if old != collection:
            old.objects.unlink(obj)


def load_master(*, initial=False):
    if history.checksum(BODY) != BODY_ID or history.checksum(STAFF) != STAFF_ID:
        raise ValueError('Archive changed. Resolve the source before appending a revision.')
    bpy.ops.wm.open_mainfile(filepath=str(BODY), load_ui=False, use_scripts=False)
    scene = bpy.context.scene
    rig = form.FormRig(scene)
    scene.frame_set(781)
    rig.set_view(2)
    rig.guard()
    if rig.state()['pattern']:
        raise ValueError('The starting body must be R14b without garments.')
    probe = next(o for o in scene.objects if o.get('os_part') == 'rod')
    xyz, _, _ = form_inspect.gather(probe)
    axis = ((xyz.min(0) + xyz.max(0)) * .5).tolist()
    # The probe has animated visibility. Keep the original and its keys off-scene.
    if initial:  # Reproduce only the archived preflight.
        rig.parts(dict(role='guide', objects=[probe.name], visible=False))
    else:
        rig.controller['study_original_axis'] = probe
        for old in tuple(probe.users_collection):
            old.objects.unlink(probe)
    bpy.ops.object.select_all(action='DESELECT')
    bpy.ops.import_scene.gltf(filepath=str(STAFF), import_pack_images=False)
    staff, = [o for o in bpy.context.selected_objects if o.type=='MESH']
    staff.location = (axis[0]/1000, -axis[1]/1000, float(xyz[:,2].min())/1000)
    staff.name='05 · 月桂与海蓝石'
    group(scene,'05 · 杖',staff)
    staff['source_sha256']=STAFF_ID
    # Inspection shades only. Do not modify the material or shape of the GLB.
    staff.data.materials.clear()
    staff.data.materials.append(native.material('05 · 直杖',(.285,.198,.108)))
    rig.parts(dict(role='rod',objects=[staff.name],visible=True))
    return rig


def attach(rig, records):
    tints = {}
    for piece in records:
        p = np.array(piece['rows'],float)
        faces = piece.get('quads',[])
        n, m = (0,0) if faces else p.shape[:2]
        for j in range(n - 1):
            for i in range(m if piece['wrap'] else m - 1):
                a, b = m*j+i, m*j+(i+1)%m
                ring = [a,b,b+m,a+m]
                faces.append(ring[::-1] if piece.get('reverse') else ring)
        if piece.get('cap'):
            faces.append(list(reversed(range(m))))
            if piece['cap'] != 'sole':
                faces.append(list(range(m*(n-1),m*n)))
        key = piece['tone']
        if key not in tints:
            tints[key] = native.material('立裁 · '+key, piece['rgb'])
        obj = native.mesh(rig.scene,piece['name'],p.reshape(-1,3),faces,[tints[key]],smooth=2)
        group(rig.scene, piece['group'], obj)
        obj['study_layer']=piece['id']
        obj['pose_frame']=781
        sub=obj.modifiers[-1]
        sub.levels=2
        sub.boundary_smooth='PRESERVE_CORNERS'
        # The editable form is a single surface. The thin rim is removable for edge tracing.
        if piece.get('rim',0):
            rim=obj.modifiers.new('薄边占位 · 非缝份','SOLIDIFY')
            rim.thickness=piece['rim']*.001
            rim.offset=0.
            rim.use_even_offset=False
        obj.show_all_edges=True
    if records:
        rig.parts(dict(role='attached',objects=[piece['name'] for piece in records],visible=True))


def study(doc):
    rig=load_master(initial=doc['id']=='L00')
    attach(rig,doc['pieces'])
    rig.update({**rig.state(),'name':'女法师 · 05 / '+doc['id']+' · '+doc['title']})
    scene=rig.scene
    views.projection(scene,'ORTHO')
    views.illumination(scene,'reference')
    views.view(scene,'front')
    views.set_layers(scene,'full')
    scene['form_revision']=doc['id']
    scene['form_note']='只在 781 观察这版。衣片为独立的定姿控制网，无动态绑定。'
    scene.use_preview_range=True
    scene.frame_preview_start=781
    scene.frame_preview_end=781
    bpy.ops.object.select_all(action='DESELECT')
    bpy.context.view_layer.objects.active=rig.face
    bpy.context.view_layer.update()
    rig.guard()
    return rig


def read_net(path):
    """Unchanged panels refer to the earlier construction drawing by name."""
    doc = json.loads(path.read_text(encoding='utf-8'))
    parents = {}
    for n, record in enumerate(doc['pieces']):
        if 'from' in record:
            src = history.valid_id(record['from'])
            if src >= doc['id']:
                raise ValueError('A control net must precede its reuse.')
            if src not in parents:
                earlier = read_net(path.parent/(src+'.json'))
                parents[src] = {q['id']:q for q in earlier['pieces']}
            doc['pieces'][n] = parents[src][record['id']]
    return doc


def store(project, doc):
    rig=study(doc)
    return revisions.save(
        rig, project, project/'versions'/doc['parent'] if doc['parent'] else None,
        ref=doc['id'],origin=revisions.origin(BODY),
        required=('front','side','left','back','three','other','rear'),
        notes=dict(aim=doc['title'],reference=doc['reference'],protect='33b / R14b / 7.8 / 05 781 / Staff',
                   reason=doc['reason']),size=760,samples=6)


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('--standalone', action='store_true',
                        help='Rebuild one editable .blend instead of appending a workbench history.')
    parser.add_argument('project', type=Path, help='New .blend with --standalone, otherwise workbench project')
    parser.add_argument('inputs',nargs='+',type=Path)
    args=parser.parse_args(sys.argv[sys.argv.index('--')+1:])
    target = args.project.expanduser().absolute()
    if args.standalone:
        if len(args.inputs) != 1 or target.suffix != '.blend':
            parser.error('--standalone requires a new .blend path and exactly one control net')
        if target.exists() or target.is_symlink():
            parser.error('Keep the old study. Choose a new path.')
        study(read_net(args.inputs[0]))
        target.parent.mkdir(parents=True, exist_ok=True)
        bpy.context.preferences.filepaths.save_version = 0
        if 'FINISHED' not in bpy.ops.wm.save_as_mainfile(filepath=str(target), copy=True, check_existing=False):
            raise RuntimeError('Could not write the new study')
    else:
        for path in args.inputs:
            print(store(target.resolve(), read_net(path)))

