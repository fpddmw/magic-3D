"""Capture the isolated Godot bench/hall and assemble the review boards."""
import argparse
import hashlib
import json
import math
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
sys.dont_write_bytecode=True
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageOps
from build_net_sigil_checks import ROOT,EVIDENCE,NAMES,read,carriers,pixels,interruption,hall,verify

BUILD=EVIDENCE/'build'
SHOTS=BUILD/'shots'
RECIPES=ROOT/'game/art_lab/f13_f16/recipes'
PAPER='#171c1e'
PANEL='#252e32'
IVORY='#e8e4d6'
SAND='#c3aa78'
ASH='#a8b8b4'

def run(args,log=None):
    result=subprocess.run([str(a) for a in args],capture_output=True,timeout=600)
    output=(result.stdout+result.stderr).decode(errors='replace')
    if log: log.write_text(output)
    if result.returncode or 'SCRIPT ERROR:' in output or '\nERROR:' in output:
        raise RuntimeError(output[-5000:])
    return output

def capture(godot,driver):
    with tempfile.TemporaryDirectory(prefix='review-game-',dir=BUILD) as sandbox:
        project=Path(sandbox)
        shutil.copytree(ROOT/'game',project,dirs_exist_ok=True,ignore=shutil.ignore_patterns('.godot'))
        (BUILD/'traces').mkdir(exist_ok=True)
        run([godot,'--headless','--path',project,'--import'],BUILD/'import.log')
        common=[godot,'--path',project,'--rendering-driver',driver,'--resolution','320x180','--fixed-fps','30']
        loader='res://art_lab/f13_f16/record.tscn'
        run(common+[loader,'--',f'--shots={SHOTS}'],BUILD/'bench.log')
        gate1()
        capture_halls(common, loader)
        capture_probes(godot, project)

def capture_halls(common, loader):
    (BUILD/'traces').mkdir(exist_ok=True)
    for name in NAMES:
        frames=BUILD/'frames'/name
        run(common+['--write-movie',BUILD/(name+'_audio.avi'),loader,'--',
            f'--recipe=res://art_lab/f13_f16/recipes/{name}.json',f'--frames={frames}',
            f'--trace={BUILD}/traces/{name}.json'],BUILD/(name+'.log'))

def font(size,serif=False):
    paths=[os.getenv('NET_SERIF_FONT' if serif else 'NET_FONT'),
           '/System/Library/Fonts/Supplemental/Songti.ttc' if serif else '/System/Library/Fonts/STHeiti Light.ttc',
           '/usr/share/fonts/opentype/noto/NotoSerifCJK-Regular.ttc' if serif else '/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc']
    return ImageFont.truetype(next(s for s in paths if s and Path(s).is_file()),size)

def txt(board,xy,s,size,color=IVORY,serif=False):
    ImageDraw.Draw(board).text(xy,s,font=font(size,serif),fill=color)

def rule(board,y):
    ImageDraw.Draw(board).line((42,y,board.width-42,y),fill='#48514d',width=1)

def head(w,h,kicker,title,note):
    b=Image.new('RGB',(w,h),PAPER)
    txt(b,(42,21),kicker,17,SAND)
    txt(b,(40,47),title,50,IVORY,True)
    txt(b,(42,119),note,20,ASH)
    rule(b,165)
    return b

def picture(b,im,rect):
    x,y,w,h=rect
    im=ImageOps.contain(im.convert('RGB'),(w,h),Image.Resampling.LANCZOS)
    b.paste(im,(x+(w-im.width)//2,y+(h-im.height)//2))

def shot(name):
    return Image.open(SHOTS/(name+'.png'))

ATOMS = EVIDENCE.parent/'F13_F16_atoms'

def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def stage_board(family, entries):
    rows = (len(entries)+1)//2
    b = head(1570, 184+rows*279, 'GATE 1    /    GODOT   ·   FORWARD+', family+'  单件关键帧',
             '同一中性看台。各格定格于该片段时长的 55%，单独照亮的传输带取自同一份 X_path_pulse。')
    counts = {}
    for i, (key, title) in enumerate(entries):
        im = shot('solo_'+key if key in ('F13-01','F16-01') else key).convert('RGB')
        rgb = np.asarray(im, dtype='int16')
        mask = np.abs(rgb-rgb[0,0]).max(axis=2)>10
        counts[key] = int(mask.sum())
        assert counts[key] > 180, (key, counts[key])
        x, y = 42+(i%2)*747, 183+(i//2)*279
        # Fixed framing within a family keeps the visible stroke/edge lengths comparable.
        crop = (120,375,1800,735) if family=='F13' else (480,20,1440,1060)
        ImageDraw.Draw(b).rectangle((x,y,x+721,y+216), fill=im.getpixel((0,0)))
        picture(b, im.crop(crop), (x,y,721,216))
        txt(b,(x,y+224),key+'   '+title,22,SAND)
    b.save(ATOMS/(family.lower()+'_stages.jpg'), quality=94, subsampling=0)
    return counts

def gate1():
    ATOMS.mkdir(exist_ok=True)
    data = read(SHOTS/'interrupt.trace.json')
    interruption(data)
    measurements = pixels(SHOTS)
    stages = stage_board('F13', [('F13-01','独立载体 · 主干贯通'),('F13-02','分支展线'),('F13-03','在途关系束'),
        ('F13-04','受力张紧'),('F13-05','两侧余线'),('X_path_pulse','隐藏载体后的传输带')])
    stages.update(stage_board('F16', [('F16-01','独立载体 · 按笔序建立'),('F16-02','寄托待发'),
        ('F16-03','沿已刻区域激活'),('F16-04','从笔端收退')]))
    b = head(1812,917,'GATE 1    /    H08   ·   表面合法样本','同一束光，三处合法落点',
             '三块石面共用 F16 与 X_path_pulse。上排为脉冲抵达笔序 0.55 的实机画面，下排放大同一局部。')
    mounts = [r for r in data if 'host' in r]
    assert [r['host'] for r in mounts] == ['slab','block','wall']
    assert len({(r['carrier'],r['effect']) for r in mounts}) == 1
    for i, r in enumerate(mounts):
        key = r['host']
        assert r['denied_without_sample'] and not r['unsampled']['written'] and r['launched']
        assert abs(r['heads'][0]-.55)<1e-5 and max(r['lost_heads'])<0
        assert r['denied_after_loss'] and r['in_flight_after_loss']==0 and r['drift_m']==r['drift_before_loss_m']==0
        def capture(k):
            return shot('host_'+key+'_'+k).convert('RGB')
        def diff(k,j):
            return np.abs(np.asarray(capture(k),dtype='int16')-np.asarray(capture(j),dtype='int16')).max(axis=2)
        lit = diff('live','base')>12
        support = Image.fromarray((diff('base','empty')>2).astype('uint8')*255).filter(ImageFilter.MaxFilter(3))
        spill = int((lit & (np.asarray(support)==0)).sum())
        residual = int(diff('lost','lost_control').max())
        assert int(lit.sum())>100 and spill==0 and residual==0
        r.update({'lit_pixels':int(lit.sum()),'outside_stroke_pixels':spill,'lost_overlay_max_rgb8_delta':residual})
        x = 42+i*581
        txt(b,(x,186),['地面整石面','孤立浮空石块','墙柱表面'][i],28,IVORY,True)
        picture(b,capture('live'),(x,238,562,316))
        ys,xs=np.nonzero(lit)
        cx,cy=int(xs.mean()),int(ys.mean())
        crop=(cx-185,cy-115,cx+185,cy+115)
        for j,(tag,title) in enumerate([('base','通路待发'),('live','关系脉冲')]):
            picture(b,capture(tag).crop(crop),(x+282*j,584,273,170))
            txt(b,(x+282*j,758),title,18,ASH)
        txt(b,(x,814),f"笔画外亮点  {spill} px",21,SAND)
        txt(b,(x,854),f"失联后最大色差  {residual} / 255",18,ASH)
    b.save(ATOMS/'f13_f16_atom_reuse.jpg',quality=94,subsampling=0)
    controls, = (r for r in data if 'route_controls' in r)
    frozen = controls['on_future_edge_loss']
    assert not frozen['packets'] and all(max(e['heads'])<0 for e in frozen['edges'].values())
    assert not any(controls[k] for k in ['discontinuous_admitted','unknown_admitted','stale_grant_admitted'])
    beyond, = (r['cut_beyond_front'] for r in data if 'cut_beyond_front' in r)
    assert beyond['left']==beyond['right']==beyond['front']
    solo, = (r for r in data if 'isolated' in r)
    assert solo['effect_count']==solo['overlay_count']==0 and min(solo['bare_fronts'])>0
    accepted = dict(solo['isolated'], pulse=mounts[0]['effect'])
    assert accepted['mark']==mounts[0]['carrier']
    report = {'gate':1,'passed':True,'verified_resources':accepted,'isolated_carriers':solo,'stage_ink_pixels':stages,'mounts':mounts,
        'h06_controls':controls,'cut_beyond_front':beyond,'interrupt_pixels':measurements,
        'handoffs':{'F13':15,'F16':12,'time_fractions':[.25,.55,.85]},
        'pixel_method':'1080p RGB8. Pulse-on minus pulse-off >12 channels. Support is base minus bare stone >2, dilated one FXAA pixel. Loss compared against same frame with overlay detached.',
        'bench_trace_sha256':sha(SHOTS/'interrupt.trace.json'),
        'images':{p.name:sha(p) for p in sorted(ATOMS.glob('*.jpg'))}}
    (ATOMS/'gate1.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n')


def modes():
    b=head(1860,1268,'F13  /  F16     ·     中性验货台','同一拓扑上的三种轮廓','列内保持镜位与形态键不变。灰模显示体积，着色行使用同一束编带和端部束箍。')
    for j,label in enumerate(['细亮丝束','张开的宽索','扁平刻线']):
        txt(b,(203+j*542,183),label,27,IVORY,True)
    for i,(pack,tag,sub) in enumerate([('clay','灰模','漫反射'),('P02','古金刻蚀','P02'),('P18','奥术细丝','P18')]):
        y=231+i*215
        txt(b,(42,y+58),tag,25)
        txt(b,(43,y+99),sub,18,SAND)
        for j,shape in enumerate(['filament','cord','incision']):
            x=201+j*542
            area=(x,y,x+525,y+192)
            ImageDraw.Draw(b).rectangle(area,fill=PANEL)
            picture(b,shot(pack+'_'+shape).crop((48,200,1840,835)),(x,y,525,192))
    rule(b,888)
    txt(b,(42,904),'七笔封记',34,IVORY,True)
    txt(b,(235,918),'F16-01     笔顺权重沿各自笔画递增',20,ASH)
    for i in range(5):
        x=42+i*358
        ImageDraw.Draw(b).rectangle((x,971,x+341,1209),fill=PANEL)
        picture(b,shot('stroke_'+str(i+1)).crop((590,115,1320,950)),(x,971,341,238))
        txt(b,(x,1220),f'{(i+1)*20}% 时长',17,SAND)
    b.save(EVIDENCE/'net_sigil_gray_modes.png')

def interrupts(measure):
    b=head(1840,1050,'F13-05  /  F16-04     ·     中性验货台','在笔尖与断口处交接','每格左侧放大同一条中支，右侧保留封记。各行断点取已展开边长的一半，交接后三行均持续采样至完全收退。')
    labels=['断前 · 两束同向行进','断边瞬间 · 两束撤销','420 ms · 两端收退']
    for j,title in enumerate(labels):txt(b,(185+j*541,185),title,25,IVORY,True)
    trace=read(EVIDENCE/'interrupt.trace.json')
    for i,p in enumerate([25,55,85]):
        y=235+i*237
        txt(b,(43,y+54),f'{p}%',40,SAND,True)
        txt(b,(43,y+107),'中途打断',18,ASH)
        xmax=measure[str(p)]['before']['x_intervals'][-1][1]+22
        for j,k in enumerate(['before','cut','retreat']):
            x=184+j*541
            img=shot(f'break_{p}_{k}')
            ImageDraw.Draw(b).rectangle((x,y,x+520,y+174),fill=PANEL)
            picture(b,img.crop((68,490,xmax,690)),(x+6,y+5,336,163))
            picture(b,img.crop((1180,190,1740,870)),(x+350,y+4,162,166))
            row=next(r for r in trace if r.get('percent')==p and r['sample']==k)
            edge=row['net']['edges']['middle']
            if j==0:
                desc='脉冲 u   '+'  /  '.join(f"{a['u']:.2f}" for a in row['net']['packets'])
            else:
                gap=measure[str(p)][k]['x_intervals']
                width=gap[1][0]-gap[0][1] if len(gap)==2 else 0
                desc=f"断口 {width} px     保留笔顺 {row['sigil']['written']:.2f}"
            txt(b,(x+3,y+184),desc,19,ASH)
    rule(b,958)
    txt(b,(42,982),'1.01 s 终帧',23,SAND)
    txt(b,(222,986),'三组全幅均回到背景色。断后两侧材质发光为零，退线边界与在途脉冲分别记录。',20,IVORY)
    b.save(EVIDENCE/'net_sigil_interrupt_check.png')

def mounts():
    b=head(1560,660,'F16     ·     表面承载','封记贴合面','同一份 GLB 和笔顺贴图。前两格采用平面基形，圆柱器物启用半径 0.96 m 的包覆形态键。')
    for i,(key,title) in enumerate([('slab','贴地'),('wall','立壁'),('relic','器物弧面')]):
        x=42+i*498
        im=shot('mount_'+key)
        picture(b,im.crop((205,40,1630,1030)),(x,190,480,360))
        txt(b,(x+5,567),title,30,IVORY,True)
    b.save(EVIDENCE/'surface_mounts.png')

HALL_STILLS=[
    [(.79,'逐笔刻入'),(1.53,'低亮待发'),(3.21,'石块入区，转交'),(5.16,'逆序封记')],
    [(.84,'掌间寄托'),(3.62,'新旧束分路'),(6.48,'高支断口'),(8.52,'门楣续收')],
    [(2.58,'三支活动'),(3.64,'中支受抑'),(4.85,'下支断边'),(7.65,'中支复供')]]
def hall_board():
    b=head(2048,1275,'F13  /  F16  /  H06     ·     暗殿实机','刻文、抽离与外术抑制','同一座大殿中的三份 JSON 配方。时间标记对应随包影片，所有画格均从交付的 MP4 解码。')
    for i,name in enumerate(NAMES):
        y=187+i*357
        txt(b,(42,y),['V1    守卫刻文待发与触发','V2    性质抽离与传递','V3    外术抑制与余支撑恢复'][i],29,IVORY,True)
        for j,(t,label) in enumerate(HALL_STILLS[i]):
            x=42+j*494
            frame=Image.open(BUILD/(name+f'_{j}.png'))
            picture(b,frame,(x,y+47,478,269))
            txt(b,(x,y+315),f'{t:.2f} s    {label}',18,SAND)
    b.save(EVIDENCE/'hall_keyframes.jpg',quality=94,subsampling=0)

def movies(ffmpeg):
    info={}
    for i,name in enumerate(NAMES):
        out=EVIDENCE/(name+'.mp4')
        frames=BUILD/'frames'/name
        expected=math.ceil(read(RECIPES/(name+'.json'))['duration']*30)
        raw_count=len(list(frames.glob('*.jpg')))
        assert expected<=raw_count<=expected+2
        # Detect frozen viewport captures before encoding. Motion must survive window occlusion.
        hashes=[hashlib.sha256((frames/f'{j:04}.jpg').read_bytes()).digest() for j in range(expected)]
        assert len(set(hashes))>expected*.87, (name,len(set(hashes)),expected)
        run([ffmpeg,'-loglevel','error','-y','-framerate','30','-i',frames/'%04d.jpg','-i',BUILD/(name+'_audio.avi'),
             '-map','0:v','-map','1:a','-t',str(expected/30),'-c:v','libx264','-preset','fast','-crf','17',
             '-pix_fmt','yuv420p','-c:a','aac','-b:a','160k','-movflags','+faststart',out])
        for j,(t,_) in enumerate(HALL_STILLS[i]):
            run([ffmpeg,'-loglevel','error','-y','-ss',str(t),'-i',out,'-frames:v','1',BUILD/(name+f'_{j}.png')])
        meta=run([ffmpeg,'-hide_banner','-i',out,'-map','0:a','-af','volumedetect','-f','null','-'])
        assert '1920x1080' in meta and '30 fps' in meta and 'Audio: aac' in meta
        def db(field):
            return float(meta.split(field+': ')[-1].split(' dB')[0])
        peak=db('max_volume')
        assert -35<peak<0
        info[name]={'frames':expected,'distinct_source_frames':len(set(hashes)),'peak_dBFS':peak,'mean_dBFS':db('mean_volume')}
    return info

def capture_probes(godot, project):
    dest = BUILD/'probes'
    dest.mkdir(exist_ok=True)
    for name in NAMES:
        for percent in (25,55,85):
            key = f'{name}_{percent}'
            run([godot,'--headless','--path',project,'--fixed-fps','60',
                 'res://art_lab/f13_f16/interrupt_probe.tscn','--',
                 f'--recipe=res://art_lab/f13_f16/recipes/{name}.json',
                 f'--fraction={percent/100}',f'--probe={dest}/{key}.json'], dest/(key+'.log'))

def interrupt_metrics(trial):
    before = np.asarray(trial['before'])
    handoff = np.asarray(trial['handoff'])
    frames = np.asarray(trial['frames'])
    change = np.diff(frames[:,:3], axis=0)
    jump = float(np.max(abs(before[:3]-handoff[:3])))
    # left endpoint and total length decrease, right endpoint increases.
    reverse = float(max(0,change[:,0].max(),-change[:,1].min(),change[:,2].max()))
    assert frames.shape[0] >= 49 and frames.shape[1] == 4
    assert jump == 0 and reverse<1e-6 and not trial['relaunch']
    assert before[3]>=0 and handoff[3]<0 and np.max(frames[:,3])<0
    assert frames[-1,0]==0 and abs(frames[-1,2])<1e-6
    assert frames[24,0]<handoff[0] and frames[24,1]>handoff[1] and frames[24,2]>0
    return {'t_s':trial['t'], 'phase_at_physics_tick':trial['clock_fraction'],
        'sampled_cut_u':trial['at'],'ticks_checked':len(frames),
        'handoff_jump_u':jump,'largest_reverse_step_u':reverse,
        'relaunch_admitted':trial['relaunch'],'max_head_after_loss':float(frames[:,3].max()),
        'before':trial['before'],'handoff':trial['handoff'],'after_24_ticks':frames[24].tolist(),
        'end':frames[-1].tolist()}

def composition_audit():
    hall()
    gate = read(ATOMS/'gate1.json')
    assert gate['passed'] and gate['bench_trace_sha256']==sha(EVIDENCE/'interrupt.trace.json')
    result = {}
    for name in NAMES:
        recipe_path = RECIPES/(name+'.json')
        recipe = read(recipe_path)
        paths = recipe['composition']
        assert paths==gate['verified_resources']
        assert recipe['birth_grammar']=='edge_tear'
        for role,path in paths.items():
            prefix = 'curves' if role.endswith('_curve') else 'effects' if role=='pulse' else 'families'
            suffix = '.tres' if role.endswith('_curve') else '.tscn'
            assert path.startswith('res://art_kit/'+prefix+'/') and path.endswith(suffix)
            assert '..' not in path.split('/') and (ROOT/'game'/path[len('res://'):]).is_file()
        # Reject an undeclared scene/curve anywhere in the score, including events.
        def refs(v):
            if isinstance(v,dict):
                for child in v.values(): yield from refs(child)
            elif isinstance(v,list):
                for child in v: yield from refs(child)
            elif isinstance(v,str) and (v.startswith('res://') or v.endswith(('.tscn','.tres'))):
                yield v
        assert sorted(refs(recipe))==sorted(paths.values())
        trace_path = EVIDENCE/(name+'.trace.json')
        trace = read(trace_path)
        bindings = trace['bindings']
        assert len(bindings)==3+len(recipe['terminals'])
        assert [b['carrier'] for b in bindings].count(paths['net'])==1
        assert all(b['carrier'] in [paths['mark'],paths['net']] and b['effect']==paths['pulse'] for b in bindings)
        assert all(b[k]==paths[k] for k in ('birth_curve','exit_curve') for b in bindings)
        assert all(b['effect']==gate['mounts'][0]['effect'] for b in bindings)
        heads_checked = 0
        dark_samples = 0
        for frame in trace['samples']:
            for id,edge in frame['edges'].items():
                actual = sorted(x for x in edge['heads'] if x>=0)
                expected = sorted(p['u'] for p in frame['packets'] if p['route'][p['index']]==id and edge['front']>0)
                assert len(actual)==len(expected) and np.allclose(actual,expected,atol=1e-5)
                assert all(0<=u<=edge['front']+1e-5 for u in actual)
                heads_checked += len(actual)
                if not edge['powered']:
                    dark_samples += 1
                    assert not actual
        assert heads_checked>0
        birth = next(e for e in recipe['events'] if e.get('clip')=='F16-01')
        birth_end = round(birth['t']+birth['duration'],5)
        assert .8<=birth_end<=1.6
        probes = {}
        for percent in (25,55,85):
            raw = read(BUILD/'probes'/f'{name}_{percent}.json')
            assert raw['fraction']==percent/100 and set(raw['trials'])=={'stroke','stem'}
            probes[str(percent)] = {k:interrupt_metrics(v) for k,v in raw['trials'].items()}
            for case in probes[str(percent)].values():
                assert percent/100<=case['phase_at_physics_tick']<percent/100+.04
        result[name] = {'recipe_sha256':sha(recipe_path),'trace_sha256':sha(trace_path),
            'composition':paths,'live_bindings':bindings,'birth_end_s':birth_end,'rendered_heads_checked':heads_checked,
            'unpowered_edge_samples':dark_samples,'unauthorized_heads':0,'interruptions':probes,
            'events':{k:sum(e['event']==k for e in trace['events'])
                for k in ['body_entered','launch','cancel','arrival','denied','separation']}}
    report = {'gate':2,'passed':True,'gate1_sha256':sha(ATOMS/'gate1.json'),
        'physics':'Godot 4.5.1 / Jolt, 60 Hz','normal_trace_hz':20,
        'interrupt_observation':'Each score replayed in its hall at 60 Hz. At the first physics tick crossing each time fraction, revoke H08 on the source seal and H06 on the stem at half their respective realized extent. Observe every remaining tick. V1 uses the physical body_entered trigger.',
        'sample_columns':['left_u','right_u','visible_length_u','max_rendered_head_u'],
        'recipes':result}
    (EVIDENCE/'f13_f16_composition_audit.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n')


def assemble(ffmpeg):
    shutil.copy2(SHOTS/'interrupt.trace.json',EVIDENCE/'interrupt.trace.json')
    for name in NAMES:
        shutil.copy2(BUILD/'traces'/(name+'.json'),EVIDENCE/(name+'.trace.json'))
    gate1()
    composition_audit()
    measure=pixels(SHOTS)
    modes()
    interrupts(measure)
    mounts()
    media=movies(ffmpeg)
    hall_board()
    report={'carriers':carriers(),'movies':media,'bench_pixels':measure}
    report['sha256']={p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in sorted(EVIDENCE.iterdir())
                      if p.suffix in {'.mp4','.png','.jpg'} or p.name.endswith(('.trace.json','_audit.json'))}
    (EVIDENCE/'validation.json').write_text(json.dumps(report,indent=2)+'\n')
    verify()

if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--capture',action='store_true',help='copy the project and recapture the bench and all scores before assembly')
    parser.add_argument('--godot',default='godot')
    parser.add_argument('--driver',default='metal' if sys.platform=='darwin' else 'vulkan')
    parser.add_argument('--ffmpeg',default='ffmpeg')
    args=parser.parse_args()
    BUILD.mkdir(exist_ok=True)
    if args.capture: capture(args.godot,args.driver)
    assemble(args.ffmpeg)
    print('Verified capture files against their recorded data.')
