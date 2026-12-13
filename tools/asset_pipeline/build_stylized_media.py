"""Build the linear data maps and sRGB painted swatches used in MediumBench.

Run with system Python, NumPy and Pillow. Fields are periodic across UV borders.
"""
import argparse
import hashlib
import os
import json
import subprocess
import shutil
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageOps

# MediumBench also generates retired ice maps. Keep this whole study out of game/.
REPO = Path(__file__).resolve().parents[2]
ROOT = REPO / ".local/legacy_art/media"
N = 1024
Y, X = np.mgrid[0:N, 0:N].astype(np.float32) / N


def save(kind, name, channels):
    (ROOT / kind / "textures").mkdir(parents=True, exist_ok=True)
    data = np.rint(np.clip(channels, 0, 1) * 255).astype(np.uint8)
    Image.fromarray(data).save(ROOT / kind / "textures" / (name + ".png"), optimize=True)


def periodic_distance(v):
    return (v + .5) % 1 - .5


def stone():
    rng = np.random.default_rng(207)
    height = Image.new("L", (N, N), 118)
    brush = ImageDraw.Draw(height)
    for count, span, width in [(115,.15,.057),(460,.064,.023),(1150,.029,.0075)]:
        for _ in range(count):
            cx, cy = rng.uniform(0,N,2)
            theta = -.44 + .49*np.sin(cx/N*2*np.pi) + rng.normal(0,.28)
            along = N*span*rng.uniform(.55,1.6)*np.array([np.cos(theta),np.sin(theta)])
            across = N*width*rng.uniform(.65,1.25)*np.array([-np.sin(theta),np.cos(theta)])
            corners = [a*along+b*across for a,b in [(-.52,-.09),(-.28,-.49),(.10,-.41),
                       (.52,-.22),(.34,.05),(.48,.18),(.12,.44),(-.40,.31)]]
            value = int(rng.uniform(44,211))
            for dx in [-N,0,N]:
                for dy in [-N,0,N]:
                    brush.polygon([(cx+dx+p[0],cy+dy+p[1]) for p in corners],fill=value)
    impasto = np.asarray(height)/255
    mass = .12*np.sin(2*np.pi*(X+Y))+.09*np.cos(2*np.pi*(2*X-Y))
    pigment = (.50 + 1.52*(impasto-.50) + 1.14*mass).clip(0,1)
    dark, light = np.array([36,44,47]), np.array([50,58,54])
    save("rock","slate_brush_stylized",(dark+(light-dark)*pigment[:,:,None])/255)
    gx = np.roll(impasto,-2,1)-np.roll(impasto,2,1)
    gy = np.roll(impasto,-2,0)-np.roll(impasto,2,0)
    save("rock","slate_relief_stylized",np.stack((.5-.18*gx+.10*(impasto-.5),.5+.18*gy-.085*(impasto-.5),.76+.13*impasto),axis=-1))


def ice():
    rng = np.random.default_rng(614)
    # Unequal, oblique cleavage planes at two distinct depths. Only portions
    # of each boundary contain air and scatter; most of the crystal stays clear.
    warp = .018*np.sin(4*np.pi*(X+Y))+.009*np.cos(6*np.pi*Y)
    def seams(count, shift):
        first = np.full_like(X,5)
        second = first.copy()
        for cx,cy in rng.random((count,2)):
            dx = periodic_distance(X+warp+shift-cx)
            dy = periodic_distance(Y-cy)
            d = (dx+.46*dy)**2 + (1.21*dy)**2
            second = np.minimum(second,np.maximum(first,d))
            first = np.minimum(first,d)
        return (np.sqrt(second)-np.sqrt(first)),np.sqrt(first)
    near, body = seams(10,0)
    far, interior = seams(7,.31)
    islands = np.clip(.5+.4*np.sin(2*np.pi*(X+2*Y))+.24*np.cos(2*np.pi*(3*X-Y)),0,1)
    fissure = .76*np.exp(-(near/.009)**2)*(.12+.88*islands)+.34*np.exp(-(far/.018)**2)*(1-.65*islands)
    frost = .13+ .64*np.exp(-(near/.039)**2)*islands**1.6
    bubbles = np.zeros_like(X)
    for _ in range(13):
        cx,cy = rng.random(2)
        for _ in range(rng.integers(3,8)):
            x,y = [cx,cy]+rng.normal(0,.031,2)
            r = rng.uniform(.0018,.007)
            rr = (periodic_distance(X-x)/r)**2+(periodic_distance(Y-y)/(1.4*r))**2
            bubbles = np.maximum(bubbles,.62*np.exp(-rr*1.25))
    facets = np.clip(.26+body*1.6+interior*.73+.23*fissure,0,1)
    base, bright = np.array([31,73,83]),np.array([100,150,157])
    save("ice","ice_body_stylized",(base+(bright-base)*facets[:,:,None])/255)
    save("ice","ice_optics_stylized",np.stack((bubbles,frost,fissure),axis=-1))
    h = body + .42*interior + .004*fissure
    dx,dy = (np.roll(h,-2,1)-np.roll(h,2,1))*13,(np.roll(h,-2,0)-np.roll(h,2,0))*13
    norm = 1/np.sqrt(1+dx*dx+dy*dy)
    save("ice","ice_normal_stylized",np.stack((.5-.5*dx*norm,.5+.5*dy*norm,.5+.5*norm),axis=-1))


INK = "#e2e8e4"
MUTED = "#a2b6b7"
PAPER = "#182025"
BRASS = "#d4b180"


def lettering(size, mono=False):
    family = Path("/System/Library/Fonts/Menlo.ttc") if mono else Path("/System/Library/Fonts/Supplemental/Arial.ttf")
    return ImageFont.truetype(str(family) if family.exists() else "DejaVuSans.ttf", size)


def board(title, subtitle, height):
    canvas = Image.new("RGB", (1920,height), PAPER)
    d = ImageDraw.Draw(canvas)
    d.text((42,24),title,font=lettering(43),fill=INK)
    d.text((44,83),subtitle,font=lettering(20),fill=MUTED)
    d.line([(42,122),(1878,122)],fill="#566367",width=1)
    return canvas,d


def panel(canvas, frame, box, crop=None):
    x,y,w,h = box
    if crop:
        frame = frame.crop(crop)
    canvas.paste(ImageOps.fit(frame,(w,h),method=Image.Resampling.LANCZOS),(x,y))


def boards(raw, evidence):
    def image(label):
        with Image.open(raw / (label+".png")) as im:
            return im.convert("RGB")
    canvas,d = board("Combustion in two views", "Same fuel phase at both camera pitches   /   60 Hz volume reconstruction   /   16.7 ms between columns",1260)
    for j,(pitch,tag) in enumerate([(52,"52.5°   OVERHEAD"),(20,"20°   SIDE")]):
        y=149+j*385
        d.text((43,y),tag,font=lettering(24,True),fill=BRASS)
        for i in range(4):
            x=42+i*463
            panel(canvas,image(f"fire{pitch}_{i}"),(x,y+39,450,298),(175,0,1745,1040))
            d.text((x,y+344),f"F{24+i:02}  /  {i*1000/60:05.1f} ms",font=lettering(17,True),fill=MUTED)
    d.line([(42,916),(1878,916)],fill="#566367")
    d.text((43,940),"Mantaflow field tiles",font=lettering(29),fill=INK)
    for j,line in enumerate(["Raw linear RGB, base tongue","R   optical density","G   normalized gas temperature","B   outer-flame / soot transition"]):
        d.text((44,998+37*j),line,font=lettering(19,True),fill=MUTED)
    atlas=Image.open(REPO/"game/art_kit/B_media/thermal/textures/brazier_fire_8x8.png").convert("RGB")
    for i in range(4):
        idx=24+i
        x,y=idx%8*256,idx//8*256
        panel(canvas,atlas,(667+i*304,945,254,254),(x,y,x+256,y+256))
        d.text((667+i*304,1209),f"Atlas {idx:02d}",font=lettering(18,True),fill=MUTED)
    canvas.save(evidence/"fire_52deg_sequence.jpg",quality=94,subsampling=0)

    canvas,d=board("Water under a quarter turn","Same water, bank projection and wet-film resources   /   camera aligned to each reservoir   /   native Metal captures",1114)
    render=json.loads((raw/"render.json").read_text())
    for i in range(2):
        x=42+i*930
        label=f"water{i}"
        d.text((x,152),f"{i*90:02}°   RESERVOIR YAW",font=lettering(27,True),fill=BRASS)
        panel(canvas,image(label),(x,200,907,506))
        points=np.array(render["witness_polygons_px"][label]["bank"])
        cx,cy=points.mean(0)
        # Same physical far bank, both in-camera and with its projection disabled.
        crop=(cx-380,cy-158,cx+380,cy+162)
        for j,(key,tag) in enumerate([(label,"WET BANK"),(label+"_dry","DRY CONTROL")]):
            panel(canvas,image(key),(x+j*455,766,448,205),crop)
            d.text((x+j*455,987),tag,font=lettering(19,True),fill=MUTED)
    d.text((44,1050),"Bottom steps and metal inlays are submerged geometry. Warm specular light, probe radiance and the wet band have separate controls in the audit.",font=lettering(21),fill=INK)
    canvas.save(evidence/"water_rotation_90deg.jpg",quality=94,subsampling=0)

    canvas,d=board("Ice, stone and illuminated vapor","Beveled material specimens   /   the two stone samples share one mesh   /   vapor is emitted at the immersed copper tip",1240)
    d.text((43,151),"ICE   /   INTERNAL CLEAVAGE",font=lettering(23,True),fill=BRASS)
    d.text((944,151),"PAINTED SLATE   /   EXISTING BASALT",font=lettering(23,True),fill=BRASS)
    panel(canvas,image("ice"),(42,195,873,412))
    panel(canvas,image("rocks"),(944,195,933,412),(84,72,1836,846))
    d.line([(42,650),(1878,650)],fill="#566367")
    d.text((43,678),"Scattering at the boiling front",font=lettering(36),fill=INK)
    for i,(key,tag) in enumerate([("steam","MOON + FIRE"),("steam_no_warm","MOON ONLY"),("steam_no_moon","FIRE ONLY")]):
        x=42+i*619
        panel(canvas,image(key),(x,747,601,363),(360,80,1580,1030))
        d.text((x,1129),tag,font=lettering(20,True),fill=BRASS)
    d.text((44,1190),"Lighting controls hold the vapor field, camera and exposure fixed.",font=lettering(20),fill=MUTED)
    canvas.save(evidence/"ice_rock_steam_closeup.jpg",quality=94,subsampling=0)


def optical_tests(raw, render):
    def rgb(name):
        return np.array(Image.open(raw/(name+".png")).convert("RGB"),dtype=np.float32)
    summary = {}
    for key in ("water0","water1"):
        base = rgb(key)
        measures = {}
        for suffix,region in [("emitter_off","emitter"),("straight","interior"),("no_absorption","interior"),("no_incident_moon","interior"),("dry","bank"),("no_film","film"),("no_probe","interior"),("no_incident_fire","interior")]:
            mask = Image.new("1",(base.shape[1],base.shape[0]))
            ImageDraw.Draw(mask).polygon(list(map(tuple,render["witness_polygons_px"][key][region])),fill=1)
            coverage = np.asarray(mask)
            if region=="emitter":
                water = Image.new("1",mask.size)
                ImageDraw.Draw(water).polygon(list(map(tuple,render["witness_polygons_px"][key]["interior"])),fill=1)
                coverage = coverage & np.asarray(water)
            def distance(other):
                delta = np.abs(base-rgb(other))[coverage]
                return float(delta.mean()),float((delta.max(axis=1)>1).mean())
            baseline,_ = distance(key+"_repeat")
            value,area = distance(key+"_"+suffix)
            measures[suffix] = dict(region=region,mean_abs_rgb_8bit=value,repeat_noise=baseline,region_pixels=int(coverage.sum()),
                                    fraction_over_1_code_value=area,passes=value>baseline+.08 and area>.02)
        summary[key] = measures
    # Double differences remove illumination changes on the pipe and water.
    # Work only on projected plume pixels where vapor changes the base image.
    base = rgb("steam")-rgb("steam_without_vapor")
    repeat = rgb("steam_repeat")-rgb("steam")
    cx,cy = render["witness_polygons_px"]["steam_center"]
    yy,xx = np.ogrid[:base.shape[0],:base.shape[1]]
    mask = ((xx-cx)/185)**2+((yy-cy)/200)**2<1
    mask &= np.max(np.abs(base),axis=2)>5
    vapor={}
    for name in ["no_moon","no_warm"]:
        lit = rgb("steam_"+name)-rgb("steam_"+name+"_without_vapor")
        delta = (base-lit)[mask]
        noise = np.abs(repeat[mask]).mean()
        vapor[name] = dict(affected_plume_pixels=int(mask.sum()),mean_signed_rgb_8bit=delta.mean(axis=0).tolist(),
                           mean_absolute=float(np.abs(delta).mean()),repeat_noise=float(noise),
                           passes=bool(mask.sum()>50 and np.abs(delta).mean()>noise+.10))
    summary["vapor"] = vapor
    return summary


def audit(raw,evidence):
    repo = REPO
    render = json.loads((raw/"render.json").read_text())
    render["fluid_bake"] = json.loads((repo/".local/thermal_bake/fluid_bake.json").read_text())
    blender=repo/".local/blender/Blender.app/Contents/MacOS/Blender"
    test=subprocess.run([str(blender),"-b","-t","4","--python-exit-code","1","-P","tools/asset_pipeline/bake_thermal_mantaflow.py",
                         "--","--test"],cwd=repo,capture_output=True,text=True,env={**os.environ,"OMP_NUM_THREADS":"4"})
    render["blender_selftest"]={"exit_code":test.returncode,"output":[line for line in test.stdout.splitlines()
                                if "MANTAFLOW SELFTEST" in line or "Bake Data complete" in line or line.startswith("Blender 4")]}
    if test.returncode or "MANTAFLOW SELFTEST PASS" not in test.stdout:
        render["errors"].append("standalone Blender test bake")
    render["atlas_checks"]={}
    for name,digest in render["fluid_bake"]["sha256"].items():
        path=repo/"game/art_kit/B_media/thermal/textures"/name
        pixels=np.array(Image.open(path).convert("RGB"))
        assert pixels.shape==(2048,2048,3)
        tiles=pixels.reshape(8,256,8,256,3).transpose(0,2,1,3,4).reshape(64,256,256,3)
        density=tiles[...,0 if name.startswith("brazier") else 2]
        guard=int(max(density[:,0,:].max(),density[:,-1,:].max(),density[:,:,0].max(),density[:,:,-1].max()))
        distinct=len({hashlib.sha256(t.tobytes()).digest() for t in tiles})
        matched=hashlib.sha256(path.read_bytes()).hexdigest()==digest
        render["atlas_checks"][name]={"sha256_matches_bake":matched,"unique_tiles":distinct,"edge_density_max":guard}
        if not matched or distinct!=64 or guard!=0:
            render["errors"].append("atlas provenance or guard band: "+name)

    render["optical_controls"] = optical_tests(raw,render)
    pigment = np.asarray(Image.open(ROOT/"rock/textures/slate_brush_stylized.png").convert("RGB"), dtype=np.float32)/255
    value = pigment.max(axis=2)
    saturation = 1 - pigment.min(axis=2)/np.maximum(value,1e-7)
    render["painted_slate_srgb"] = {"max_value":float(value.max()),"median_saturation":float(np.median(saturation)),
                                   "max_saturation":float(saturation.max())}
    if value.max()>.60 or saturation.max()>.25001:
        render["errors"].append("painted pigment palette")

    scan = subprocess.run(["python3","tools/asset_pipeline/audit_slice_imports.py","--scope","game/art_kit/B_media"],
                          cwd=repo,capture_output=True,text=True)
    render["texture_import_audit"] = {"exit_code":scan.returncode,"stdout":scan.stdout.splitlines()}
    render["regressions"]={}
    for suite,wanted in [("thermal",39),("support",70)]:
        command=[str(repo/".local/godot/Godot.app/Contents/MacOS/Godot"),"--headless","--path","game","--fixed-fps","60",
                 "--script",f"res://world_law/tests/batch2_{suite}.gd"]
        run=subprocess.run(command,cwd=repo,capture_output=True,text=True)
        line=next(x for x in run.stdout.splitlines() if x.startswith(f"BATCH2 {suite.upper()} RESULT"))
        checks=json.loads(line[line.index("{"):])
        count=sum(v is True for v in checks.values())
        render["regressions"][suite]=dict(exit_code=run.returncode,passed=count,total=len(checks),
                                         success=count==wanted==len(checks) and run.returncode==0,
                                         warnings=[s for s in run.stderr.splitlines() if "WARNING:" in s])
    resource_run = subprocess.run([str(repo/".local/godot/Godot.app/Contents/MacOS/Godot"),"--headless","--path","game",
        "--script","res://art_lab/lookdev/check_resources.gd"],cwd=repo,capture_output=True,text=True)
    resource_line = next(line for line in resource_run.stdout.splitlines() if line.startswith("LD_RESOURCES "))
    resources = json.loads(resource_line.removeprefix("LD_RESOURCES "))
    uv = shutil.which("uv") or str(Path.home()/".local/bin/uv")
    legacy = {"native_resource_count":len(resources["loaded"]),"unloadable_resources":resources["failed"]}
    for name, command in [
        ("b1",[uv,"run","--offline","--no-project","--python","3.11","--with","numpy","--with","pillow","--with","jsonschema",
               "python","-B","tools/asset_pipeline/verify_b1_media.py"]),
        ("b2",[uv,"run","--offline","--no-project","--script","tools/asset_pipeline/verify_b2_media.py"])]:
        run = subprocess.run(command,cwd=repo,capture_output=True,text=True)
        legacy[name] = {"exit_code":run.returncode,"stdout":run.stdout.splitlines(),"stderr":run.stderr.splitlines()[-4:]}
    render["legacy_asset_tools"] = legacy
    render["user_visual_signoff"]="pending"
    render["automated_gate_pass"] = bool(not render["errors"] and "performance" in render
        and render["performance"]["median_ms"]<=14.5 and render["peak_vram_mib"]<=400
        and scan.returncode==0 and not resources["failed"] and legacy["b1"]["exit_code"]==0
        and legacy["b2"]["exit_code"]==0 and all(x["success"] for x in render["regressions"].values())
        and all(x["passes"] for group in render["optical_controls"].values() for x in group.values()))
    (evidence/"medium_perf_and_audit.json").write_text(json.dumps(render,indent=2,ensure_ascii=False)+"\n")


if __name__ == "__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--evidence",type=Path,metavar="RAW_METAL_CAPTURE_DIRECTORY")
    args=parser.parse_args()
    if args.evidence:
        evidence=ROOT/"evidence"
        evidence.mkdir(parents=True, exist_ok=True)
        boards(args.evidence,evidence)
        audit(args.evidence,evidence)
    else:
        stone()
        ice()
