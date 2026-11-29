"""Lay out captured pixels and check ArtKit, optical and WorldLaw observations."""
import io
import json
import math
from pathlib import Path
import struct
import subprocess

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFont, ImageOps

PAPER = "#191c20"
WHITE = "#eeebe3"
MUTED = "#afaea8"
METAL = "#c7aa79"
LINE = "#484a4b"
ROOT = Path(__file__).resolve().parents[2]
FONT = next((str(p) for p in [Path("/System/Library/Fonts/Hiragino Sans GB.ttc"),
    Path("/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc")] if p.exists()), "DejaVuSans.ttf")


def label(board, xy, text, size=22, fill=WHITE):
    ImageDraw.Draw(board).text(xy, text, font=ImageFont.truetype(FONT, size), fill=fill, anchor="lt")


def sheet(w,h,title,caption):
    board = Image.new("RGB",(w,h),PAPER)
    label(board,(30,24),title,35)
    label(board,(32,80),caption,18,MUTED)
    ImageDraw.Draw(board).line((30,116,w-30,116),fill=LINE,width=1)
    return board


def frame(board,im,x,y,w,h):
    board.paste(ImageOps.fit(im.convert("RGB"), (w,h),method=Image.Resampling.LANCZOS), (x,y))


def load(p):
    with Image.open(p) as im: return im.convert("RGB")


def gray_plate(p,dst):
    b=sheet(1668,1158,"凝聚核  /  灰模与局部拓扑","F01    ·    同一载体、漫反射灰材质、无辉光；后方刻度每小格 0.25 m。所有视角保持相同焦距。")
    ids=[2,1,0,3,4,5]
    titles=["正面   -Z","侧面   -X","背面   +Z","岩壳斜视   38°","视界成形   43%","岩壳分离   53%"]
    for n,(idx,name) in enumerate(zip(ids,titles)):
        x,y=30+n%3*540,139+n//3*327
        im=load(p/f"gray_{idx}.png")
        if n<4:
            w,h=im.size
            im=im.crop((w*.18,h*.18,w*.82,h*.82))
        frame(b,im,x,y,527,268)
        label(b,(x,y+279),name,22)
    label(b,(30,811),"分层灰模",23,METAL)
    for i,name in enumerate(["Core   视界球","PressureShell   密合岩壳","Mist   三层贴球雾壳","Lens   折射载体"]):
        x=30+i*405
        frame(b,load(p/f"layer_{i}.png"),x,856,393,223)
        label(b,(x,1093),name,21)
    b.save(dst/"f01_gray_review.png",optimize=True)


def modes_plate(p,dst):
    b=sheet(1668,856,"凝聚核  /  表现包","F01-02    ·    55%    /    同机位、同光照、同一组形变权重。柱棱和背尺提供空间参照。")
    for i,title in enumerate(["V1   视界与尘带","V2   岩壳与内火","V3   静冕"]):
        x=30+i*540
        frame(b,load(p/f"pack_{i}.png"),x,144,527,372)
        label(b,(x,530),title,24,METAL)
    label(b,(30,597),"同帧开关对照",22)
    for i,(f,title) in enumerate([("control_0","负光关"),("pack_0","负光开"),("control_2","折射偏移关"),("pack_2","折射偏移开")]):
        x=30+i*405
        im=load(p/(f+".png"))
        w,h=im.size
        # Identical crop within each pair.
        box=(.235,.295,.38,.615) if i<2 else (.572,.32,.68,.65)
        frame(b,im.crop(tuple(round(v*(w if j%2==0 else h)) for j,v in enumerate(box))),x,642,393,155)
        label(b,(x,809),title,18)
    b.save(dst/"f01_viewer_modes.png",optimize=True)


def interrupts(p,dst):
    checks=json.loads((p/"interrupt.json").read_text())
    assert {(int(r["variant"]),int(r["from"]),round(100*r["fraction"]),int(r["to"])) for r in checks} == {
        (variant,src,cut,end) for variant in (1,2,3) for src in range(1,7) for cut in (25,55,85) for end in (5,6)}
    assert len(checks)==108
    for c in checks:
        prefix="v%d_cut_%d_%02d_%d"%(c["variant"],c["from"],round(c["fraction"]*100),c["to"])
        delta=ImageChops.difference(load(p/(prefix+"_before.png")),load(p/(prefix+"_at.png")))
        c["entry_rgb8_max"]=max(hi for lo,hi in delta.getextrema())
        assert c["max_entry_delta"]==0 and c["entry_rgb8_max"]==0, c
    (dst/"f01_interrupt_trace.json").write_text(json.dumps(checks,indent=2)+"\n")
    b=sheet(2130,1260,"六段打断  /  双出口连续性","每组三格依次为切入帧、闭合 +0.48 s、爆散 +0.48 s。三种变奏共 108 组逐像素与实例状态比较。")
    for j,cut in enumerate((25,55,85)):
        x=168+651*j
        label(b,(x,146),f"V{j+1}    /    {cut}% 中途切入",24,METAL)
        for k,title in enumerate(["切入帧","→ F01-05","→ F01-06"]):
            label(b,(x+k*211,188),title,18,MUTED)
    for i,name in enumerate(["多源收束","凝滞悬心","压缩饱和","脱离拉长","内陷闭合","开裂爆散"],1):
        y=228+(i-1)*160
        label(b,(29,y+37),f"F01-0{i}",22,METAL)
        label(b,(29,y+77),name,20)
        for j,cut in enumerate((25,55,85)):
            for k,(dest,suffix) in enumerate([(5,"at"),(5,"after"),(6,"after")]):
                f=p/f"v{j+1}_cut_{i}_{cut:02d}_{dest}_{suffix}.png"
                frame(b,load(f),168+651*j+211*k,y,207,149)
    label(b,(30,1208),"最大切入跳变   0     /     RGB8 最大通道差   0     /     108 组实机观测",23)
    b.save(dst/"f01_interrupt_check.png",optimize=True)


def movie_frame(ffmpeg,path,t):
    raw=subprocess.check_output([ffmpeg,"-v","error","-ss",str(t),"-i",str(path),"-frames:v","1",
                                 "-f","image2pipe","-c:v","png","-"])
    return load(io.BytesIO(raw))


def hall_frames(dst,ffmpeg):
    rows=[
        ("V1   坍缩沉星",[(1.10,"成核"),(3.84,"静置与入流"),(5.76,"碎石起浮"),(7.52,"维持牵引"),(8.57,"银带收紧"),(9.44,"视界闭合中"),(10.52,"石块触地")]),
        ("V2   玄岩蓄压",[(.13,"石阵"),(1.28,"致密岩壳"),(2.58,"微抽热尘"),(3.33,"紧缩蓄压"),(3.60,"开壳与尘浪"),(3.86,"震飞翻滚"),(7.76,"抛散落定")]),
        ("V3   静冕",[(.36,"火盆柱影"),(1.54,"视界成形"),(3.02,"冕边显现"),(3.80,"柱棱折光"),(5.43,"光晕持续"),(6.30,"主动闭合"),(7.64,"光照恢复")])]
    b=sheet(2510,1064,"天体与奇点  /  大殿三对照","GODOT 4.5.1   ·   FORWARD+   ·   JOLT 60 Hz   /   图像取自交付 MP4，同一大殿、角色骨架与八个刚体。")
    for r,(title,frames) in enumerate(rows):
        y=141+r*302
        label(b,(30,y),title,25,METAL)
        for c,(t,desc) in enumerate(frames):
            x=30+350*c
            im=movie_frame(ffmpeg,dst/f"f01_hall_v{r+1}.mp4",t)
            frame(b,im,x,y+42,342,193)
            label(b,(x,y+251),f"{t:.2f} s   {desc}",19)
    b.save(dst/"f01_hall_keyframes.jpg",quality=94,subsampling=0)


def optics(p,dst):
    enabled=load(p/"opt_both.png")
    nolight=load(p/"opt_absorption.png")
    nobend=load(p/"opt_refraction.png")
    b=sheet(1640,1268,"冷暗干涉  /  石面吸光与柱棱位移","V3  ·  3.80 s    /    锁定相机、姿态、场景光源与物理步，仅切换所示光学通道。")
    for k,(im,title) in enumerate([(nolight,"负光关  /  折光开"),(nobend,"负光开  /  折光关"),(enabled,"负光开  /  折光开")]):
        x=30+k*532
        frame(b,im,x,144,515,290)
        label(b,(x,452),title,21,METAL)
    b1=(794,189,906,331)
    b2=(581,380,749,502)
    b3=(587,149,677,329)
    for i,(box,title,control) in enumerate([(b1,"火盆周边受光石面",nolight),(b2,"柱座与地砖",nolight),(b3,"光晕外缘与拱柱",nobend)]):
        x=30+i*532
        label(b,(x,532),title,23)
        scaled=tuple(b*2 for b in box)
        for j,im in enumerate((control,enabled)):
            frame(b,im.crop(scaled),x+j*256,582,249,299)
            label(b,(x+j*256,896),"关" if j==0 else "开",19,MUTED)
    nomarks=load(p/"opt_marks.png")
    mark_roi=(1370,835,1690,990)
    label(b,(30,975),"H07   场域与地面的交线",22,METAL)
    label(b,(30,1024),"局部缺口投射在受场石面上。",19)
    label(b,(30,1064),"右侧为相同地砖的两次抓取。",19,MUTED)
    for j,im in enumerate((nomarks,enabled)):
        x=562+j*532
        frame(b,im.crop(mark_roi),x,966,515,201)
        label(b,(x,1178),"H07  关" if j==0 else "H07  开",18,MUTED)
    label(b,(30,1224),"原帧 RGB 取样与差值范围见 f01_optics_trace.json。",18,MUTED)
    b.save(dst/"f01_hall_optics.png",optimize=True)
    def luma(im,box):
        data=np.asarray(im.crop(tuple(b*2 for b in box)),dtype=float)
        return round(float(np.mean(data @ np.array([.2126,.7152,.0722]))),3)
    values={}
    for key,box in [("brazier_lit_stone",(823,200,868,234)),("pier",(618,345,672,414)),("floor",(595,452,710,483))]:
        values[key]={"rect_xyxy_1920":[b*2 for b in box],"off_rgb8_luma":luma(nolight,box),"on_rgb8_luma":luma(enabled,box)}
        assert values[key]["on_rgb8_luma"] < values[key]["off_rgb8_luma"]
    dif=np.max(np.abs(np.asarray(enabled,dtype=int)-np.asarray(nobend,dtype=int)),axis=-1)
    y,x=np.where(dif>4)
    assert len(x)>1000
    mark_delta=np.max(np.abs(np.asarray(enabled,dtype=int)-np.asarray(nomarks,dtype=int)),axis=-1)
    my,mx=np.where(mark_delta>4)
    assert len(mx)>100 and int(my.min())>enabled.height//2
    values["h07"]={"pixels_over_4":len(mx),"max_rgb8_delta":int(mark_delta.max()),
                   "affected_xyxy":[int(mx.min()),int(my.min()),int(mx.max()),int(my.max())]}
    values.update({"refraction_rgb8_max":int(dif.max()),"refraction_pixels_over_4":len(x),
                   "affected_xyxy_over_4":[int(x.min()),int(y.min()),int(x.max()),int(y.max())],
                   "time_s":3.8,"frame_size":list(enabled.size)})
    (dst/"f01_optics_trace.json").write_text(json.dumps(values,indent=2)+"\n")


def build_plates(p,dst,ffmpeg):
    gray_plate(p/"bench",dst)
    modes_plate(p/"bench",dst)
    interrupts(p/"bench",dst)
    optics(p,dst)
    hall_frames(dst,ffmpeg)


def validate_recordings(dst,ffprobe):
    info={}
    for key in ("v1","v2","v3"):
        d=json.loads((dst/f"f01_trace_{key}.json").read_text())
        bodies=d["bodies"]
        assert d["physics"]=="Jolt Physics" and len({b["rid"] for b in bodies})==8
        assert all(b["alive"] for b in bodies)
        assert len(d["samples"])>=80
        path=dst/f"f01_hall_{key}.mp4"
        tracks=json.loads(subprocess.check_output([ffprobe,"-v","error","-show_streams","-of","json",str(path)]))["streams"]
        v=next(s for s in tracks if s["codec_type"]=="video")
        assert (v["width"],v["height"],v["r_frame_rate"])==(1920,1080,"30/1")
        assert any(s["codec_type"]=="audio" for s in tracks)
        info[key]={"frames":int(v["nb_frames"]),"duration_s":float(v["duration"]),"video":v["codec_name"],
                   "audio":next(s["codec_name"] for s in tracks if s["codec_type"]=="audio")}
        assert min(d["remaining_budget"].values())>=0
        def state(t):
            return next(r["bodies_x_v"] for r in d["samples"] if math.isclose(r["t"],t))
        if key=="v1":
            formed = next(e["t"] for e in d["events"] if e.get("phase")==2)
            tightening = next(e["t"] for e in d["events"] if e.get("phase")==3)
            first_force = next(e["t"] for e in d["events"] if e.get("field")=="confinement")
            closing = next(e["t"] for e in d["events"] if e.get("phase")==5)
            release = next(e["t"] for e in d["events"] if e.get("field")=="preserve_world")
            assert formed < first_force < tightening < closing < release
            rest = [sample for sample in d["samples"] if formed <= sample["t"] < first_force]
            before = rest[0]["bodies_x_v"]
            drift = max(math.dist(a[0],b[0]) for sample in rest for a,b in zip(before,sample["bodies_x_v"]))
            assert first_force-formed >= 2. and drift < .015
            assert all(b["apex_m"]-b["spawn_m"][1]>.65 and b["floor_contact_s"]>release
                       and b["final_speed_m_s"]<.05 for b in bodies)
            info[key].update(formed_s=formed, first_field_s=first_force, tighten_start_s=tightening, close_start_s=closing,
                             field_release_s=release, max_rock_drift_before_force_m=drift)
        elif key=="v2":
            assert all(b["measured_peak_m_s2"]>0 and math.dist(b["spawn_m"],b["final_m"])>1. for b in bodies)
            assert min(math.hypot(*v) for p,v in state(3.6))>6.
            assert min(b["max_spin_rad_s"] for b in bodies)>5.
        else:
            assert d["delivered_impulses"]==0
            # Compare after natural settling with the post-release frame.
            early=d["samples"][6]["bodies_x_v"]
            late=d["samples"][-1]["bodies_x_v"]
            assert max(math.dist(a[0],b[0]) for a,b in zip(early,late))<.03
    with (ROOT/"game/art_kit/families/F01_core/F01_core.glb").open("rb") as f:
        f.seek(12)
        length,tag=struct.unpack("<II",f.read(8))
        gltf=json.loads(f.read(length))
        binary_length,_=struct.unpack("<II",f.read(8))
        binary=f.read(binary_length)
    def points(accessor):
        acc=gltf["accessors"][accessor]
        view=gltf["bufferViews"][acc["bufferView"]]
        assert acc["componentType"]==5126 and acc["type"]=="VEC3"
        return np.ndarray((acc["count"],3),dtype="<f4",buffer=binary,
                          offset=view.get("byteOffset",0)+acc.get("byteOffset",0),
                          strides=(view.get("byteStride",12),4))
    shells={"Core":[.953],"PressureShell":[.976,1.],"Mist":[1.008,1.065,1.13],"Lens":[1.21]}
    assert {m["name"] for m in gltf["meshes"]}==set(shells)
    keys=["gather_inward","hover_breathe","compress_saturation","launch_stretch","implode_close","fracture_burst"]
    info["meshes"]={}
    for mesh in gltf["meshes"]:
        prim=mesh["primitives"][0]
        assert mesh["extras"]["targetNames"]==keys and len(prim["targets"])==6
        assert {"TEXCOORD_0","TEXCOORD_1"}<=set(prim["attributes"])
        info["meshes"][mesh["name"]]={"vertices":gltf["accessors"][prim["attributes"]["POSITION"]]["count"],"morphs":6,"uv_sets":2}
        name=mesh["name"]
        basis=points(prim["attributes"]["POSITION"])
        radius=np.linalg.norm(basis,axis=1)
        if name=="PressureShell":
            assert radius.min()>=.9759 and radius.max()<=1.0001
        else:
            error=np.min(np.abs(radius[:,None]-shells[name]),axis=1)
            assert error.max()<.0001
        # All pre-fracture morphs are continuous transformations of this carrier.
        # Only the detached basalt cells move independently during the burst.
        scale=[.045,1.027,.84,np.array([.95,.95,1.09]),.012,.24]
        for i,target in enumerate(prim["targets"]):
            if name=="PressureShell" and i==5: continue
            assert np.max(abs(basis+points(target["POSITION"])-basis*scale[i]))<.0001
        info["meshes"][name]["rest_radius_m"]=[round(float(radius.min()),5),round(float(radius.max()),5)]
    (dst/"f01_validation.json").write_text(json.dumps(info,indent=2)+"\n")
