"""Verify the shipped carriers, read-only observations and recorded pixels."""
import hashlib
import json
import struct
from pathlib import Path
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
EVIDENCE = ROOT/'docs/art_assets/evidence/F13_F16'
NAMES = ('v1_guard','v2_extract','v3_suppress')

def read(path):
    return json.loads(path.read_text())

def near(a,b):
    return abs(a-b)<1e-5

def carriers():
    report={}
    for family in ['F13_branch_net','F16_sigil']:
        raw=(ROOT/f'game/art_kit/families/{family}/{family}.glb').read_bytes()
        n=struct.unpack_from('<I',raw,12)[0]
        gltf=json.loads(raw[20:20+n])
        blob=raw[28+n:]
        sizes={}
        for mesh in gltf['meshes']:
            prim=mesh['primitives'][0]
            uv=gltf['accessors'][prim['attributes']['TEXCOORD_1']]
            pos=gltf['accessors'][prim['attributes']['POSITION']]
            view=gltf['bufferViews'][uv['bufferView']]
            arr=np.ndarray((uv['count'],2),dtype='<f4',buffer=blob,
                offset=view.get('byteOffset',0)+uv.get('byteOffset',0),strides=(view.get('byteStride',8),4))
            assert uv['count']==pos['count'] and uv['componentType']==5126
            assert 'TEXCOORD_0' in prim['attributes'] and np.all((arr>=0)&(arr<=1))
            assert near(arr[:,0].min(),0) and near(arr[:,0].max(),1)
            assert len(np.unique(arr[:,0]))>=150
            expected=(['wide_cord','incised_line','tension'] if family.startswith('F13') else ['wrap_relic'])
            assert mesh['extras']['targetNames']==expected
            assert all(gltf['accessors'][k['POSITION']]['count']==uv['count'] for k in prim['targets'])
            sizes[mesh['name']]={'vertices':pos['count'],'triangles':gltf['accessors'][prim['indices']]['count']//3}
        report[family]=sizes
    assert set(report['F13_branch_net'])=={'stem','upper','middle','lower'}
    return report

def interruption(data=None):
    if data is None:
        data=read(EVIDENCE/'interrupt.trace.json')
    for row in data:
        if 'fraction' not in row: continue
        for key in ['written','activation','burin_at','burin_gain','relay_gain','fill_bind']:
            assert near(row['before'][key],row['handoff'][key])
        assert row['after']['written']<row['handoff']['written']
    assert len([r for r in data if 'fraction' in r])==12
    lifecycle=[r for r in data if 'branch_clip' in r]
    assert len(lifecycle)==15
    for row in lifecycle:
        id=row['edge']
        initial,cut,after=[row[k]['edges'][id] for k in ['before','handoff','after']]
        assert near(initial['front'],cut['front']) and near(initial['tension'],cut['tension'])
        assert cut['dead'] and cut['feedback']==1 and after['feedback']==1
        assert max(cut['heads'])<0 and max(after['heads'])<0
        if row['branch_clip']=='F13-05':
            assert near(initial['left'],cut['left']) and near(initial['right'],cut['right'])
        if row['branch_clip']=='F13-03': assert near(initial['heads'][0],row['p'])
        if row['branch_clip']=='F13-04': assert near(initial['tension'],row['p'])
        assert after['left']<=cut['left'] and after['right']>=cut['right']
    lost=[r for r in data if 'lost_trunk' in r]
    assert len(lost)==3
    for row in lost:
        assert not row['after']['packets'] and not any(e['powered'] for e in row['after']['edges'].values())
    for percent in [25,55,85]:
        case={r['sample']:r for r in data if r.get('percent')==percent}
        pre,cut,mid,end=[case[k] for k in ['before','cut','retreat','end']]
        for a,b in zip(case['approach']['net']['packets'],pre['net']['packets']):
            assert b['id']==a['id'] and b['u']>a['u']
        edge=pre['net']['edges']['middle']
        assert len(pre['net']['packets'])==2
        boundary=cut['net']['edges']['middle']['cut']
        assert min(p['u'] for p in pre['net']['packets'])<boundary<max(p['u'] for p in pre['net']['packets'])
        assert near(edge['birth_time'],percent/100)
        assert near(pre['sigil']['written'],edge['front'])
        assert abs(edge['front'] - percent/100) > .025
        for state in (cut['net']['edges']['middle'],cut['sigil']):
            assert near(state['left'], state['right'])
        for step in (cut,mid,end):
            m=step['net']['edges']['middle']
            assert not m['powered'] and m['feedback']==1 and not step['net']['packets'] and max(m['heads'])<0
            assert near(m['tension'],edge['tension']) and near(m['front'],edge['front'])
        assert cut['net']['edges']['middle']['left']>mid['net']['edges']['middle']['left']>0
        assert cut['net']['edges']['middle']['right']<mid['net']['edges']['middle']['right']<edge['front']
        assert near(pre['sigil']['written'],cut['sigil']['written']) and cut['sigil']['written']>mid['sigil']['written']>0
        assert near(end['sigil']['written'],0)

def hall():
    logs=[read(EVIDENCE/(v+'.trace.json')) for v in NAMES]
    for log in logs:
        assert log['physics']=='Jolt Physics' and near(log['step_s'],1/60)
        samples=log['samples']
        assert {a['B12'] for a in samples}>={'enter','loop','release','recovery'}
        assert min(a['palm_gap_m'] for a in samples)<.20 and max(a['palm_gap_m'] for a in samples)>.70
        previous={}
        for frame in samples:
            for p in frame['packets']:
                pos=p['index']+p['u']
                assert pos>=previous.get(p['id'],0)-1e-5
                previous[p['id']]=pos
                edge=frame['edges'][p['route'][p['index']]]
                assert edge['powered'] and p['u']<=edge['front']+.00001
            for state in frame['edges'].values():
                if not state['powered']: assert max(state['heads'])<0
        packets={e['id']:e for e in log['events'] if e['event']=='launch'}
        for e in log['events']:
            if e['event'] in ('cancel','arrival'):
                p=packets.pop(e['id'])
                assert (e['to'],e['payload'])==(p['to'],p['payload'])
        assert not packets
    v1,v2,v3=[l['events'] for l in logs]
    def events(seq,key):
        return [e for e in seq if e['event']==key]
    entry,=events(v1,'body_entered')
    launch,=events(v1,'launch')
    delivery,=events(v1,'arrival')
    assert entry['body']=='WardStone' and entry['t']<launch['t']<delivery['t']
    assert delivery['to']=='lintel' and logs[0]['samples'][-1]['sigil']['written']==0
    assert logs[0]['samples'][-1]['receiver_fill']['lintel']==.5
    route_change=[e for e in v2 if e['event']=='input' and e['data']['op']=='route'][1]['t']
    launch=events(v2,'launch')[0]
    first=events(v2,'arrival')[0]
    assert launch['t']<route_change<first['t'] and launch['to']==first['to']=='crown'
    canceled,=events(v2,'cancel')
    assert canceled['edge']=='upper' and 0<canceled['u']<1 and events(v2,'arrival')[-1]['to']=='lintel'
    assert near(logs[1]['samples'][-1]['receiver_fill']['crown'],.16)
    assert near(logs[1]['samples'][-1]['receiver_fill']['lintel'],.48)
    separation,=events(v3,'separation')
    assert separation['edge']=='lower'
    moved,=events(v3,'anchor_pose')
    assert moved['before']!=moved['after'] and moved['node']=='sill'
    frozen=[]
    dead=[]
    for s in logs[2]['samples']:
        mid=s['edges']['middle']
        if 3.05<s['t']<5.78:
            assert mid['suppressed'] and not mid['powered']
            frozen.append(mid['phase'])
        if 5.85<s['t']<6.75:
            assert not mid['suppressed'] and not mid['supply'] and not mid['powered']
        if s['t']>separation['t']:
            low=s['edges']['lower']
            assert low['dead'] and low['feedback']==1 and max(low['heads'])<0
            dead.append(tuple(low['tip_offset']))
        if s['t']>6.8:
            assert mid['powered'] and s['edges']['upper']['powered']
    assert len(frozen)>20 and len(set(frozen))==1 and len(set(dead))==1
    assert len(events(v3,'denied'))==3

def pixels(shots):
    measurements={}
    for percent in [25,55,85]:
        tracks={}
        for key in ['before','cut','retreat','end']:
            im=np.asarray(Image.open(shots/f'break_{percent}_{key}.png').convert('RGB'),dtype=int)
            net=im[:,:948]
            visible=np.max(np.abs(net-net[0,0]),axis=2)>9
            spans=np.where(np.diff(np.r_[False,visible.any(axis=0),False]))[0].reshape(-1,2)
            tracks[key]={'x_intervals':spans.tolist(),'peak_rgb8':int(net.max())}
            if key=='end': assert np.max(abs(im-im[0,0]))<=2
        pre,cut,mid,end=[tracks[k]['x_intervals'] for k in ['before','cut','retreat','end']]
        assert len(pre)==1 and pre==cut and len(mid)==2 and len(end)==0
        assert cut[0][0]<=mid[0][1]<mid[1][0]<=cut[0][1]
        assert tracks['cut']['peak_rgb8']<175 and tracks['retreat']['peak_rgb8']<175
        measurements[str(percent)]=tracks
    return measurements

def verify():
    interruption()
    hall()
    report=read(EVIDENCE/'validation.json')
    assert report['carriers']==carriers()
    atom_dir=EVIDENCE.parent/'F13_F16_atoms'
    gate=read(atom_dir/'gate1.json')
    audit=read(EVIDENCE/'f13_f16_composition_audit.json')
    def digest(path):
        return hashlib.sha256(path.read_bytes()).hexdigest()
    assert gate['passed'] and audit['passed']
    assert gate['bench_trace_sha256']==digest(EVIDENCE/'interrupt.trace.json')
    assert audit['gate1_sha256']==digest(atom_dir/'gate1.json')
    for name, expected in gate['images'].items():
        assert digest(atom_dir/name)==expected, name
    assert len(gate['mounts'])==3
    for mount in gate['mounts']:
        assert mount['outside_stroke_pixels']==mount['lost_overlay_max_rgb8_delta']==0
    assert set(audit['recipes'])==set(NAMES)
    for name in NAMES:
        result=audit['recipes'][name]
        recipe=ROOT/'game/art_lab/f13_f16/recipes'/(name+'.json')
        assert result['recipe_sha256']==digest(recipe)
        assert result['trace_sha256']==digest(EVIDENCE/(name+'.trace.json'))
        assert result['composition']==read(recipe)['composition']
        assert result['unauthorized_heads']==0
        assert set(result['interruptions'])=={'25','55','85'}
        for probe in result['interruptions'].values():
            assert set(probe)=={'stem','stroke'}
            for case in probe.values():
                assert case['handoff_jump_u']==0 and case['largest_reverse_step_u']<1e-6
                assert case['max_head_after_loss']<0 and case['end'][2]==0
    for name,expected in report['sha256'].items():
        assert hashlib.sha256((EVIDENCE/name).read_bytes()).hexdigest()==expected, name

if __name__=='__main__':
    verify()
    print('Verified carrier data, trace invariants and evidence hashes.')
