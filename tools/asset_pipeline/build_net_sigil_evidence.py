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
from PIL import Image, ImageDraw, ImageFont, ImageOps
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
        txt(b,(x,1220),f'{(i+1)*20}% 已刻',17,SAND)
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
                desc=f"断口 {gap[1][0]-gap[0][1]} px     保留笔顺 {row['sigil']['written']:.2f}"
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
    [(1.23,'逐笔刻入'),(3.12,'低亮待发'),(5.53,'石块入区，转交'),(7.48,'逆序封记')],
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

def assemble(ffmpeg):
    shutil.copy2(SHOTS/'interrupt.trace.json',EVIDENCE/'interrupt.trace.json')
    for name in NAMES:
        shutil.copy2(BUILD/'traces'/(name+'.json'),EVIDENCE/(name+'.trace.json'))
    interruption()
    hall()
    measure=pixels(SHOTS)
    modes()
    interrupts(measure)
    mounts()
    media=movies(ffmpeg)
    hall_board()
    report={'carriers':carriers(),'movies':media,'bench_pixels':measure}
    report['sha256']={p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in sorted(EVIDENCE.iterdir())
                      if p.suffix in {'.mp4','.png','.jpg'} or p.name.endswith('.trace.json')}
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
