"""Audit lossless framebuffer pairs; lay out fixed-camera crops without grading."""
import json
import re
import subprocess
from functools import lru_cache
from pathlib import Path
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

OUT = Path(sys.argv[1])
RAW = OUT / ".work" / "frames"
AUDIT = OUT / "atom_bench_v0_4_audit.json"
data = json.loads(AUDIT.read_text())
font_dir = Path("/System/Library/Fonts")
BG = "#10191e"
TEXT = "#e6edee"
SUB = "#b0c2c8"
ACCENT = "#89c3c7"


@lru_cache(maxsize=12)
def font(size, mono=False):
    return ImageFont.truetype(str(font_dir / ("Menlo.ttc" if mono else "STHeiti Medium.ttc")), size)


def rgb(name):
    with Image.open(RAW / (name + ".webp")) as im:
        assert im.size == (1920, 1080), (name, im.size)
        return np.array(im.convert("RGB")).astype(np.int16)


def lens_audit():
    ref, pin = rgb("paired_off"), rgb("pinhole")
    diff = np.abs(ref - pin).max(2)
    yy, xx = np.ogrid[:1080, :1920]
    cx, cy = data["projection"]["focus_px"]
    ppm = data["projection"]["px_per_m"]
    distance = np.hypot(xx + .5 - cx, yy + .5 - cy)
    deck = (xx < 625) & (yy > 585) & (yy < 1030)
    curved = (distance < ppm*1.85) & (distance > ppm*.24)
    core = distance < ppm*data["phase_states"][4]["horizon_radius_m"]*.68
    closed = rgb("phase4")
    ids_off, ids_on = rgb("id_off"), rgb("id_on")

    def segment(im):
        return ((im[..., 0]-im[..., 1]) > 52) & ((im[..., 2]-im[..., 1]) > 52)

    m = Image.fromarray((segment(ids_off)*255).astype(np.uint8))
    inside = np.array(m.filter(ImageFilter.MinFilter(7))) != 0
    outside = np.array(m.filter(ImageFilter.MaxFilter(7))) == 0
    field = distance < ppm*2.42
    protected = inside & field
    lit, unlit = rgb("phase2"), rgb("unlit_melt")
    deck_change = (lit-unlit)[725:825, 620:740]
    pillar_xy = data.get("pillar_receiver_px", [575,370])
    x, y = [round(k) for k in pillar_xy]
    pillar_change = (lit-unlit)[y-8:y+9,x-8:x+9]
    report = {
        "comparison": "Lossless Metal readback; RGB8 after AgX. Field off/on at identical projection and source clock.",
        "deck_rect_xyxy": [0,586,625,1030], "deck_pixels": int(deck.sum()),
        "deck_changed_pixels": int(np.count_nonzero(diff[deck])), "deck_max_code_delta": int(diff[deck].max()),
        "warped_pixels_delta_ge_5": int(np.count_nonzero(diff[curved] >= 5)),
        "centre_protected_pixels": int((distance < ppm*.14).sum()),
        "centre_delta_max": int(diff[distance < ppm*.14].max()),
        "phase0_centre_rgb": pin[round(cy),round(cx)].tolist(),
        "phase0_centre_black_fraction": float((pin[core].max(1)==0).mean()),
        "phase4_interior_pixels": int(core.sum()), "phase4_interior_max_rgb": int(closed[core].max()),
        "foreground_id_pixels": int(protected.sum()),
        "foreground_id_changed_pixels": int(np.any(ids_off[protected]!=ids_on[protected],axis=1).sum()),
        "foreground_id_ghost_pixels": int((segment(ids_on) & outside & field).sum()),
        "deck_red_gain_median": float(np.median(deck_change[...,0])),
        "pillar_red_gain_median": float(np.median(pillar_change[...,0])),
        "pillar_sample_px": [x,y]
    }
    timeline_chroma={}
    x,y=round(cx),round(cy)
    for i in (12,14,15,16,17,18,19):
        sample=rgb(f"step_{i:02d}")[y-1:y+2,x-1:x+2]
        timeline_chroma[str(i)]=np.median(sample,axis=(0,1)).astype(int).tolist()
    report["transition_core_rgb"]=timeline_chroma
    hx,hy=data["release_center_px"]
    annulus=np.hypot(xx-hx,yy-hy)
    surround=(annulus>28)&(annulus<68)
    dark=rgb("horizon_collapse_draw")[surround]
    day=ref[surround]
    report["pre_release_median_rgb"]=np.median(dark,axis=0).astype(int).tolist()
    report["pre_release_luma_ratio"]=float(dark.mean()/max(1.,day.mean()))
    data["checks"].update({
        "redshift crosses blue white, amber and dark wine in the native centre":timeline_chroma["12"][2]>timeline_chroma["12"][0] and timeline_chroma["15"][0]>timeline_chroma["15"][2] and timeline_chroma["17"][0]>timeline_chroma["17"][1] and max(timeline_chroma["17"])<110,
        "first completed horizon with external gravel absorbs the centre":max(timeline_chroma["18"])<3,
        "release extinction retains blue over green":float(np.median(dark[:,2]-dark[:,1]))>5 and report["pre_release_luma_ratio"]<.80,
    })
    data["pixel_readback"] = report
    data["checks"].update({
        "deck outside the field is bit-identical": report["deck_changed_pixels"] == 0,
        "bare field bends visible background without black centre": report["warped_pixels_delta_ge_5"]>10000 and max(report["phase0_centre_rgb"])>25 and report["phase0_centre_black_fraction"]<.01,
        "open well preserves the central stone": report["centre_delta_max"] <= 1,
        "closed horizon absorbs the central radiance": report["phase4_interior_max_rgb"]==0 and report["phase4_interior_pixels"]>3000,
        "foreground column clips at both ends of the ray": report["foreground_id_pixels"]>20000 and report["foreground_id_changed_pixels"]==0 and report["foreground_id_ghost_pixels"]==0,
        "actual reactor light reaches paving and pillar": report["deck_red_gain_median"]>8 and report["pillar_red_gain_median"]>2
    })
    return report


def board(title, sub):
    im = Image.new("RGB", (1920,1080), BG)
    d = ImageDraw.Draw(im)
    d.text((32,18), title, font=font(40), fill=TEXT)
    d.text((34,74), sub, font=font(22), fill=SUB)
    d.text((1475,30), "ATOM BENCH   /   METAL 1080p", font=font(22, True), fill=ACCENT)
    d.line((32,113,1888,113), fill="#36474f", width=2)
    return im


def panel(im, label, desc, name, rect, crop):
    x,y,w,h=rect
    img_h=h-67
    with Image.open(RAW/(name+".webp")) as shot:
        # Identical framing within a comparison; preserve the camera aspect.
        cx,cy,crop_w=crop
        crop_h=crop_w*img_h/w
        box=(cx-crop_w/2,cy-crop_h/2,cx+crop_w/2,cy+crop_h/2)
        tile=shot.convert("RGB").resize((w,img_h), Image.Resampling.LANCZOS, box)
    im.paste(tile,(x,y))
    d=ImageDraw.Draw(im)
    d.text((x+2,y+img_h+8),label,font=font(26),fill=TEXT)
    d.text((x+2,y+img_h+40),desc,font=font(20),fill=SUB)


def grid(im, cells):
    for index, (label,desc,name,crop) in enumerate(cells):
        rect=(32+(index%3)*624,131+(index//3)*459,608,444)
        panel(im,label,desc,name,rect,crop)


def save(im,name):
    im.save(OUT/name,"JPEG",quality=95,subsampling=0,optimize=True)


def compact_panel(im,name,rect,crop,label,note):
    x,y,w,h=rect
    image_h=h-49
    cx,cy,cw=crop
    ch=cw*image_h/w
    with Image.open(RAW/(name+".webp")) as src:
        im.paste(src.convert("RGB").resize((w,image_h),Image.Resampling.LANCZOS,(cx-cw/2,cy-ch/2,cx+cw/2,cy+ch/2)),(x,y))
    d=ImageDraw.Draw(im)
    d.text((x,y+image_h+2),label,font=font(21),fill=TEXT)
    d.text((x,y+image_h+26),note,font=font(17),fill=SUB)


def nucleation_photometry():
    # Use one fixed physical aperture for all six frames. Undo the sRGB
    # transfer only; these are displayed luminances after the AgX curve.
    cx, cy = data["projection"]["focus_px"]
    radius = data["projection"]["px_per_m"] * .65
    yy, xx = np.ogrid[:1080, :1920]
    aperture = (xx+.5-cx)**2 + (yy+.5-cy)**2 < radius**2
    luminance = []
    for i in range(6):
        pix = rgb(f"step_{i:02d}")[aperture] / 255.
        linear = np.where(pix <= .04045, pix/12.92, ((pix+.055)/1.055)**2.4)
        luminance.append(float(np.mean(linear[...,0]*.2126+linear[...,1]*.7152+linear[...,2]*.0722)))
    lamp = np.array(data["lamp_curve_60hz"])
    data["nucleation_photometry"] = {"radius_m": .65, "pixels": int(aperture.sum()),
        "mean_display_Y_after_AgX": luminance, "light_energy_at_captures": lamp[::12].tolist(),
        "max_lamp_step_fraction_of_peak": float(np.diff(lamp).max()/lamp.max())}
    data["checks"]["fixed-aperture six-frame display luminance rises through nucleation"] = bool(np.all(np.diff(luminance)>0))
    return luminance, lamp


def draw_trace(im, rect, values, title, scale, color):
    x,y,w,h = rect
    d = ImageDraw.Draw(im)
    d.text((x,y),title,font=font(19),fill=TEXT)
    left, top, right, bottom = x+62,y+40,x+w-54,y+h-16
    for level in (0, .5, 1):
        gy = bottom-(bottom-top)*level
        d.line((left,gy,right,gy),fill="#36474f")
        d.text((x,gy-8),f"{scale*level:.2f}",font=font(13,True),fill=SUB)
    points=[(left+(right-left)*i/(len(values)-1),bottom-(bottom-top)*v/scale) for i,v in enumerate(values)]
    d.line(points,fill=color,width=3)
    for i in range(0,len(points),max(1,(len(points)-1)//5)):
        px,py=points[i]
        d.ellipse((px-3,py-3,px+3,py+3),fill=color)
    d.text((right+7,bottom-8),"1.0 s",font=font(13,True),fill=SUB)


def boards(q):
    close=(951,444,785)
    optics=board("空间光线弯折", "固定透视相机 · 52.5° / 18 m / FOV 30°　　对照保留石缝、水沿、火光与前景石柱")
    grid(optics,[
        ("关闭场 · 校准底片", f"亮区石板逐像素对照  {q['deck_pixels']:,} px", "paired_off",close),
        ("无形针孔 · 同机位开启",f"场外石板变化  {q['deck_changed_pixels']} px　｜　χ = 0","pinhole",close),
        ("热压前锋 · 无实体", "相同输运采样，用有符号压强推动波面","thermal_refraction",close),
        ("简并热核 · 未闭合", "χ = 0.45　｜　蓝白热源后的石缝偏折","partial",close),
        ("闭合视界 · 吞光", f"视界内部最高 RGB  {q['phase4_interior_max_rgb']} / 255","phase4",close),
        ("柱后遮挡 · 同一视界", f"前景有效样本  {q['foreground_id_pixels']:,} px　｜　串色  {q['foreground_id_ghost_pixels']} px","occ_on",close)
    ])
    save(optics,"atom_01_optical_lens_matrix.jpg")
    history=data["time_strip"]
    nucleation=board("裂隙成核与熔沸","连续加载 · 同一矿体与同一灯光　　左至右、上至下每格间隔 0.20 s；热量沿三维矿脉扩展")
    header=ImageDraw.Draw(nucleation)
    header.rectangle((1410,0,1919,104),fill=BG)
    header.text((1430,28),"双源同场",font=font(24),fill=TEXT)
    header.text((1430,60),"引力炉 / 火土热源",font=font(18),fill=SUB)
    with Image.open(RAW/"suns.webp") as shot:
        nucleation.paste(shot.resize((250,94),Image.Resampling.LANCZOS,(610,318,1300,578)),(1638,9))
    labels=["压实矿岩","暗红种子","裂隙连通","熔脉扩展","热解与沸腾","熔融矿核"]
    luminance,lamp=nucleation_photometry()
    for i,s in enumerate(history[:6]):
        panel(nucleation, f"{s['seconds']:.2f} s　{labels[i]}　·　成核 {s['melt_nucleation']:.2f}",
              f"{s['temperature_K']:,.0f} K　｜　显示 Y {luminance[i]:.3f}　｜　灯能 {s['lamp']:.2f}", f"step_{i:02d}",
              (32+(i%3)*624,127+(i//3)*378,608,367),(950,443,500))
    draw_trace(nucleation,(33,893,896,160),luminance,"同一 0.65 m 取样圆 · 平均显示亮度 Y（AgX 后，白 = 1）",max(.1,np.ceil(max(luminance)*10)/10),"#edaa78")
    draw_trace(nucleation,(965,893,919,160),lamp,"辐射灯能 · 60 Hz 实测，圆点对应六次截图",np.ceil(max(lamp)),"#8acbd1")
    save(nucleation,"atom_02a_nucleation_to_molten_strip.jpg")
    crush=board("心跳坍缩、简并与红移","延续同一时间轴 · 每格 0.20 s　　读数为压缩度、红移量和实测绘制半径；下两行角窗将核心水平放大 3 倍")
    pen=ImageDraw.Draw(crush)
    pen.rectangle((1360,0,1919,107),fill=BG)
    pen.text((1370,16),f"核半径脉冲倍率 · 60 Hz 实测 {data['crush_pulses']} 次回胀",font=font(20),fill=TEXT)
    beat=data["heartbeat_curve_60hz"]
    pen.line((1370,76,1884,76),fill="#4b5a62")
    pen.line([(1370+i*514/(len(beat)-1),76-(v-1)*126) for i,v in enumerate(beat)],fill="#9bcce0",width=3)
    for j,s in enumerate(history[4:20]):
        i=j+4
        compact_panel(crush,f"step_{i:02d}",(32+(j%4)*468,126+(j//4)*235,453,227),(953,450,548),
                      f"{s['seconds']:.2f} s　压缩 {s['degenerate_crush']:.2f}　红移 {s['redshift_quench']:.2f}",
                      f"半径 {s['radius_drawn_m']:.3f} m　｜　闭合 {s['horizon_closure']:.2f}　｜　碎砾 {s['grain_count']}")
        if j>=8:
            x,y=32+(j%4)*468,126+(j//4)*235
            # Magnify the optical centre, preserving the original captured pixels.
            native_width=548/453*99/3
            with Image.open(RAW/f"step_{i:02d}.webp") as shot:
                cx,cy=data["projection"]["focus_px"]
                crop=(cx-native_width/2,cy-native_width/3,cx+native_width/2,cy+native_width/3)
                detail=shot.resize((99,66),Image.Resampling.LANCZOS,crop)
            crush.paste(detail,(x+350,y+104))
            ImageDraw.Draw(crush).rectangle((x+350,y+104,x+449,y+170),outline=SUB)
    save(crush,"atom_02b_crush_to_horizon_strip.jpg")
    tears=board("地质断口、二次切片与螺旋粉碎","实际移除受击面内的犬牙状区域　　双平面切出闭合碎片，宽承载面在致密体穿落后继续承托")
    host=(913,525,815)
    qf=data["fracture"]
    top=[
        ("砂浆石床 · 犬牙断口",f"匹配孔缘和截面　｜　深 {qf['depth_m']:.2f} m","cavity",(765,580,455)),
        ("应力碎片 · 斜向剥离",f"{qf['native_parent_count']} 种母片　｜　{qf['convex_fragments']} 块双切面碎片","flakes",(780,525,706)),
        ("风压木茬 · 应力沿纤维撕开","木枋榫床的破口与外翻纤维","sockets",(944,684,475)),
    ]
    for i,(title,desc,frame,crop) in enumerate(top):
        panel(tears,title,desc,frame,(32+624*i,128,608,316),crop)
    for i,s in enumerate(qf["infall"]):
        compact_panel(tears,"roche_"+str(i+1),(32+370*i,470,357,295),(952,422,633),
                      f"{s['seconds']:.2f} s　"+["入潮汐带","劈理分离","内圈消融"][i],
                      f"余 {s['remaining_kg']:.2f} kg　·　{int(s['grain_count'])} 颗砾")
    compact_panel(tears,"supported",(1142,470,357,295),host,"F08 承托 · X13 应力裂纹","宽板 4.4 kPa　·　集中 277.3 kPa")
    compact_panel(tears,"veil_open",(1512,470,369,295),host,"局部穿落 · 宽板仍受托",f"宽板高度 {data['veil_support']['broad_y_m']:.2f} m")
    pen=ImageDraw.Draw(tears)
    pen.text((33,795),"16 种母片的双斜切实物",font=font(26),fill=TEXT)
    pen.text((34,836),"每格为独立的闭合切面 · 复用母片保留原有厚涂 UV 和棱边磨损",font=font(19),fill=SUB)
    for i,item in enumerate(qf["specimens"]):
        with Image.open(RAW/f"specimens_{item['shelf']}.webp") as shot:
            x=32+116*i
            cx,cy=item["x"],item["y"]
            side=152
            tears.paste(shot.resize((111,130),Image.Resampling.LANCZOS,(cx-side/2,cy-side*.585,cx+side/2,cy+side*.585)),(x,875))
            name={"stone":"岩片","timber":"木刺","ice":"冰片"}[item["kind"]]
            pen.text((x,1015),f"{name} {int(item['parent'])+1:02}",font=font(19),fill=SUB)
    save(tears,"atom_03_irregular_tear_and_shards.jpg")
    shocks=board("释放账单与地面余迹","横向为同机位取样时序　　冷核撞击 / 有焓热爆 / 视界坍缩　　环境声在坍缩时下沉 18 dB")
    header=ImageDraw.Draw(shocks)
    header.rectangle((1265,0,1919,107),fill=BG)
    header.text((1280,21),"双源同场释放",font=font(25),fill=TEXT)
    header.text((1280,61),"引力坍缩　/　火土热爆",font=font(18),fill=SUB)
    with Image.open(RAW/"dual_release.webp") as shot:
        shocks.paste(shot.resize((355,103),Image.Resampling.LANCZOS,(390,390,1500,712)),(1530,4))
    crop=(872,527,1090)
    rows=[
        ("cold_impact",("冷核 · 触地前","动能撞击 · 石尘锋面","地面碎裂 · 粉尘散去"),("0.077 s","0.405 s","1.745 s")),
        ("molten_burst",("熔核 · 升温","热功释放 · 火团翻卷","焦灼残留 · 火星散去"),("0.107 s","0.450 s","1.790 s")),
        ("horizon_collapse",("视界 · 向内抽空","曲率释放 · 双波峰与切向飞屑","余震结束 · 声场恢复"),("0.181 s","0.560 s","1.900 s"))
    ]
    for r,(mode,labels,times) in enumerate(rows):
        for c,tag in enumerate(("draw","peak","tail")):
            rect=(32+c*624,130+r*309,608,300)
            panel(shocks,labels[c],times[c],mode+"_"+tag,rect,crop)
    save(shocks,"atom_04_energy_release_matrix.jpg")


if __name__=="__main__":
    headless=OUT/".work"/"headless.json"
    if headless.exists():
        head_report=json.loads(headless.read_text())
        logic=head_report["checks"]
        data["headless"]={"total":len(logic),"failures":[k for k,v in logic.items() if not v]}
        if "cut_seed_sweep" in head_report:
            data["fracture"]["seed_sweep"]=head_report["cut_seed_sweep"]
    repo=Path(__file__).resolve().parents[3]
    atoms=repo/"game/art_kit/atoms_v0_4"
    matches=[]
    for file in atoms.rglob("*"):
        if file.suffix in {".gd",".gdshader",".gdshaderinc"}:
            for line_no,line in enumerate(file.read_text().splitlines(),1):
                if re.search(r"\bphase\s*(?:==|!=)",line):
                    matches.append(f"{file.relative_to(repo)}:{line_no}")
    imports=subprocess.run([sys.executable,str(repo/"tools/asset_pipeline/audit_slice_imports.py"),"--scope","game/art_kit/atoms_v0_4"],capture_output=True,text=True,check=True)
    data["import_audit"]=imports.stdout.strip().splitlines()
    data["phase_branch_matches"]=matches
    data["checks"]["no integer phase equality in atom scripts or shaders"]=not matches
    data["checks"]["scoped texture import audit"]=bool(re.search(r"violations=0$",data["import_audit"][-1]))
    pixel_report=lens_audit()
    boards(pixel_report)
    data["boards"]=["atom_01_optical_lens_matrix.jpg","atom_02a_nucleation_to_molten_strip.jpg","atom_02b_crush_to_horizon_strip.jpg","atom_03_irregular_tear_and_shards.jpg","atom_04_energy_release_matrix.jpg"]
    AUDIT.write_text(json.dumps(data,ensure_ascii=False,indent=2)+"\n")
    failed=[k for k,v in data["checks"].items() if not v]
    print("Checks",len(data["checks"]),"failed",failed)
    sys.exit(bool(failed))
