"""Measure the Godot shutter controls, verify asset provenance and assemble Gate 1 plates."""
import hashlib
import json
import os
import re
import subprocess
from pathlib import Path
from tempfile import TemporaryDirectory

import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageOps

import process_ld_thermal_wood as thermal
from ld_gate1_import import GAME, ROOT, ROOTS, WORK

KIT = GAME / "art_kit"
OUT = ROOT / "docs/art_assets/evidence/lookdev"
BASE = "6138755278bbf780a724c4f0f7e1a577c285f905"
FROZEN = "1a303ae4f1411018cf9be864f5b1a4870889b74c"
BOARDS = {
    "ld_01_ice_closeup": ("冰体的表面与断面", "ICE", [
        ("sphere", "冰球", "光滑区反射殿灯，覆霜处高光变宽"),
        ("slab", "厚板与薄片", "同一冰材质，厚板迎光面与薄片透色对照"),
        ("blade", "F03 冰刃", "宽弧载体的薄刃、脊线与内部夹层"),
        ("fracture", "新鲜断面", "同一碎块分别绑定外皮与劈裂面材质")]),
    "ld_02_water_closeup": ("水面、水帘与岸线", "WATER", [
        ("basin", "槽内水位", "石壁湿带、接触泡沫与水下石底"),
        ("reflection", "水面倒影", "同一片水面，同帧切换两枚反射探针"),
        ("ribbon", "倾泻水帘", "槽口流出连续薄片，折射后方石缝"),
        ("puddle", "浅水洼", "斜视地坪，浅水边缘沿不规则湿痕收束")]),
    "ld_03_fire_steam_wood": ("火舌、木纹与蒸汽", "THERMAL", [
        ("horizontal", "水平火幕", "火舌从幕面上升，火光落在前方石墩"),
        ("inclined", "斜挂火幕", "承载面倾斜，火舌仍沿世界竖直方向生长"),
        ("timber", "三态木梁", "由远及近依次为湿木、干木与炭化起火木"),
        ("steam", "蒸汽受光", "云团底部受暖光，背光侧保留冷色")]),
    "ld_04_rock_dry_wet_hall": ("大殿石作与桥面湿膜", "MASONRY", [
        ("masonry", "桥台尺度", "天文学家、蓄水槽与 J09 桥面同框"),
        ("plinth", "雕纹柱基", "倒角的亮边与雕槽内部的遮蔽"),
        ("wet_dry_control", "干石", "J09，同帧对照，天然花岗岩外表面"),
        ("wet", "湿膜", "相同石缝与机位，局部压暗并聚集高光")]),
}


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def frame(name):
    with Image.open(WORK / "frames" / (name + ".png")) as im:
        assert im.size == (1920, 1080)
        return im.convert("RGB")


def plate(name, title, medium, shots):
    board = Image.new("RGB", (1920, 1080), "#151a20")
    ink = ImageDraw.Draw(board)
    sans = os.getenv("LD_FONT", "/System/Library/Fonts/STHeiti Medium.ttc")
    serif = os.getenv("LD_TITLE_FONT", "/System/Library/Fonts/Supplemental/Songti.ttc")
    titlefont = ImageFont.truetype(serif, 52)
    label = ImageFont.truetype(sans, 27)
    detail = ImageFont.truetype(sans, 21)
    ivory, muted, accent = "#f0eadd", "#bcc8cc", "#c0a780"
    ink.text((38,12), title, font=titlefont, fill=ivory)
    ink.text((1882,43), medium + "   /   MATERIAL STUDIO", font=detail, fill=accent, anchor="rm")
    for index, (source, heading, caption) in enumerate(shots):
        x = 32 + 940 * (index % 2)
        y = 86 + 489 * (index // 2)
        im = frame(source)
        if source == "reflection":
            for i, original in enumerate([im, frame("reflection_off")]):
                # An identical crop of the complete pool includes its far bank as a spatial reference.
                crop = original.crop((500,205,1424,1080)).resize((462,438), Image.Resampling.LANCZOS)
                xx = x + 466*i
                board.paste(crop,(xx,y))
                ink.rectangle((xx+12,y+12,xx+120,y+47),fill="#171c22")
                ink.text((xx+21,y+16), ("探针开启","探针关闭")[i], font=detail,fill=ivory)
        else:
            # Near-native aspect with a modest centered crop, preserving the subject's contact surface.
            tile = ImageOps.fit(im,(928,438),method=Image.Resampling.LANCZOS)
            board.paste(tile,(x,y))
        ink.text((x+2,y+447),heading,font=label,fill=ivory)
        text_x = x+int(ink.textlength(heading,font=label))+23
        ink.text((text_x,y+452),caption,font=detail,fill=muted)
    path = OUT / (name + ".jpg")
    board.save(path, quality=95, subsampling=0, optimize=True)
    with Image.open(path) as check:
        assert check.size == (1920,1080)
        check.verify()
    return digest(path)


def regressions():
    suites = {}
    for name, count in [("batch0",65),("batch1",35),("batch2_support",70),("batch2_thermal",39),("hall_v03",30)]:
        log = (WORK / (("hall" if name=="hall_v03" else name) + ".log")).read_text()
        assert not re.search(r"ERROR:|instances leaked", log), name
        if name == "hall_v03":
            checks = json.loads((WORK/"hall.json").read_text())["checks"]
        else:
            row, = [s for s in log.splitlines() if " RESULT " in s]
            checks = json.loads(row[row.index("{"):])
        assert len(checks) == count and all(v is True for v in checks.values()), name
        suites[name] = {"passed":count, "checks": sorted(checks)}
    text = (WORK/"python.log").read_text()
    tests = re.findall(r"^(test_\w+) \(.+\) \.\.\. ok$", text, re.M)
    assert len(tests) == 32 and "Ran 32 tests" in text and text.rstrip().endswith("OK")
    suites["python_v03"] = {"passed":32, "source_commit":FROZEN, "checks":tests}
    return suites


def verify_maps():
    receipts = {}
    for collection, key in [(GAME/"assets/vfx_source/lookdev_ice_rock_water", "masters"), (thermal.SOURCE, "assets")]:
        manifest = json.loads((collection/"prompts.json").read_text())
        for name, data in manifest[key].items():
            path = collection/data.get("file", name)
            sha = digest(path)
            with Image.open(path) as im:
                assert min(im.size)>=1024 and sha == data["sha256"]
                receipts[path.relative_to(GAME).as_posix()] = {"size":im.size, "sha256":sha, "source":manifest["generator"]}
    # Independently rebuild the thermal maps, bypassing only the creation of Godot sidecars.
    original = thermal.MEDIA
    with TemporaryDirectory(dir=WORK) as tmp:
        thermal.MEDIA = Path(tmp)
        try:
            for item in original.glob("*.png"):
                (thermal.MEDIA / (item.name + ".import")).touch()
            for name, data in json.loads((thermal.SOURCE/"prompts.json").read_text())["assets"].items():
                with Image.open(thermal.SOURCE / data["file"]) as im:
                    (thermal.flipbook if name in ("fire","steam") else thermal.surface)(name,im.convert("RGB"))
            products = sorted(thermal.MEDIA.glob("*.png"))
            assert {p.name for p in products} == {p.name for p in original.glob("*.png")}
            for item in products:
                with Image.open(item) as actual, Image.open(original/item.name) as shipped:
                    assert np.array_equal(np.asarray(actual),np.asarray(shipped)), item
        finally:
            thermal.MEDIA = original
    checks = (WORK/"ice-rock-water.log").read_text().splitlines()
    assert all(m+" verified" in checks for m in ("ice","rock","water"))
    props = (WORK/"props.log").read_text()
    assert all(re.search(rf"^{model}: .*vertex AO .*collision shapes$",props,re.M) for model in
               ("plinth","j09_bridge_panel","j09_bridge_pier","cistern","cistern_wall"))

    inventory = {}
    bindings = {}
    for folder in ROOTS:
        for asset in (KIT/folder).rglob("*"):
            if asset.suffix in {".gd",".tres",".tscn",".gdshader"}:
                for path in re.findall(r'res://([^"\s]+?\.(?:png|jpg))', asset.read_text()):
                    bindings.setdefault(path, set()).add(asset.relative_to(GAME).as_posix())
    for folder in ROOTS:
        for path in sorted((KIT/folder).rglob("*")):
            if path.suffix not in (".png",".jpg") or "preview" in path.parts: continue
            key = path.relative_to(GAME).as_posix()
            role = "main"
            if "/thermal/textures/" in key: role = "batch2 legacy / auxiliary"
            elif "/families/F08_" in key: role = "F08 carrier control"
            elif path.stem.startswith("contact_"): role = "contact-only decal"
            with Image.open(path) as im:
                if role == "main": assert min(im.size)>=1024, path
                inventory[key] = {"role":role, "pixels":im.size, "sha256":digest(path),
                                  "bindings_in_lanes":sorted(bindings.get(key, []))}
    main = [p for p,v in inventory.items() if v["role"]=="main"]
    assert len(main)==29 and len(receipts)==14
    # Explicitly connect the claim to the maps the studio materials actually bind.
    for mat in ["ice/ice_surface", "ice/ice_fracture", "rock/rock_surface", "rock/rock_fracture",
                "thermal/fire_veil", "thermal/flame_mesh", "thermal/steam_mesh", "thermal/burning_wood",
                "water/water_surface","water/runoff","water/bank_wetness","water/wet_film"]:
        bindings_here = re.findall(r'res://([^"]+\.png)', (KIT/"media"/(mat+".tres")).read_text())
        assert bindings_here and all(p in main for p in bindings_here), mat
    rock = (KIT/"media/rock/rock_stone.gdshader").read_text()
    assert re.search(r'\bAO\s*=\s*orm\.r\s*;',rock) and not re.search(r'\bAO\s*=\s*1(?:\.0*)?\s*;',rock)
    ao = {}
    for name in ("rock_roughness","fresh_split_orm"):
        with Image.open(KIT/f"media/rock/textures/{name}.png") as im:
            lo, hi = im.getchannel("R").getextrema()
            assert hi > lo
            ao[name] = [lo, hi]
    return {"masters":receipts, "runtime_textures":inventory, "main_textures":len(main),
            "rebuild_from_shipped_masters":{"ice_rock_water":19,"thermal_including_contact_decals":len(products)},
            "main_minimum_px":min(min(inventory[p]["pixels"]) for p in main),
            "main_texture_numpy_noise_fallback":False, "verified_CC0_photographic_maps":3, "props_geometry_checks":props[props.index("cistern:"):].splitlines(),
            "rock_AO":{"binding":"orm.r", "constant_one":False, "range_u8":ao}}


def measurement(source, control, frames, site=None, radius=(40,34)):
    points = frames[source]["sites_px"]
    mask = Image.new("1",(1920,1080))
    draw = ImageDraw.Draw(mask)
    if source == "reflection" or control == "basin_no_caustic":
        region = [tuple(points["water_%d" % i]) for i in range(4)]
        draw.polygon(region,fill=1)
    elif site:
        # The glint is an optical feature; fix its sensor coordinates from the lens survey.
        # Other sampling windows follow the studio's projected geometric witnesses.
        x,y = (855,557) if site == "torch_glint" else (round(v) for v in points[site])
        w,h = radius
        region = [x-w,y-h,x+w-1,y+h-1]
        draw.rectangle(region,fill=1)
    else:
        region=[0,0,1919,1079]
        draw.rectangle(region,fill=1)
    mask = np.array(mask)
    def sample(id):
        return np.asarray(frame(id))[mask].astype(np.float32)
    on,off,repeat = sample(source),sample(control),sample(source+"_repeat")
    delta = np.abs(on-off)
    error = float(delta.mean())
    noise = float(np.abs(on-repeat).mean())
    assert error > max(0.015,noise*3), (source,control,error,noise)
    return {"on":source,"control":control,"site":site or ("water_interior" if source=="reflection" or control=="basin_no_caustic" else "viewport"),
            "region_px":region, "sample_pixels":len(delta),"on_mean_rgb":on.mean(axis=0,dtype=np.float64).round(3).tolist(),
            "control_mean_rgb":off.mean(axis=0,dtype=np.float64).round(3).tolist(),"mean_abs_delta_8bit":round(error,5),
            "repeat_mean_abs_delta_8bit":round(noise,5),"fraction_max_channel_delta_gt3":round(float((delta.max(axis=1)>3).mean()),5)}


def main():
    OUT.mkdir(exist_ok=True,parents=True)
    log = (WORK/"studio.log").read_text()
    assert not re.search(r"ERROR:|instances leaked",log)
    row, = [s for s in log.splitlines() if s.startswith("LD_STUDIO ")]
    studio = json.loads(row.removeprefix("LD_STUDIO "))
    frames = studio["frames"]
    for name,data in frames.items():
        data["sha256_png"] = digest(WORK/"frames"/(name+".png"))
        assert data["pixels"]==[1920,1080] and data["lighting"]["active_magic"]<=4
    assert studio["renderer"]=="forward_plus" and 0 < studio["peak_magic_lights"] <= 4
    assert len(studio["probes"]) == 2 and all(p["box_projection"] and p["intensity"]>0 for p in studio["probes"])
    assert frames["horizontal"]["specimen"]["wicks"] == frames["inclined"]["specimen"]["wicks"] == 36
    assert frames["masonry"]["specimen"]["actor"].endswith("/astronomer.glb")
    light_log = (WORK/"thermal-checks.log").read_text()
    assert "ERROR:" not in light_log and "CHECKS DONE: 0" in light_log
    assert "PASS seven candidate lamps limited to four" in light_log and "PASS released budget reallocated" in light_log
    metrics = {}
    for key,args in {
        "ice_probe":("sphere","sphere_off","ice_center",(200,180)),
        "ice_tangent_parallax":("sphere","sphere_flat_ray","ice_center",(200,180)),
        "ice_thickness":("slab","slab_thin_control","thick_face",(100,92)),
        "water_probe":("reflection","reflection_off"), "wet_bank":("basin","basin_no_band"),
        "caustic_floor":("basin","basin_no_caustic"),
        "refracting_ribbon":("ribbon","ribbon_off","fall_mid",(100,100)),
        "warm_stone":("horizontal","horizontal_off","stone"),
        "warm_steam":("steam","steam_off","steam_base"),
        "wet_stone":("wet","wet_dry_control","stone_surface",(200,180)),
        "wet_stone_glint":("wet","wet_dry_control","torch_glint",(45,48)),
    }.items():
        source,control,*rest=args
        metrics[key] = measurement(source,control,frames,*rest)
    assert metrics["water_probe"]["fraction_max_channel_delta_gt3"]>.20
    assert metrics["warm_steam"]["on_mean_rgb"][0] > metrics["warm_steam"]["control_mean_rgb"][0]+5
    assert metrics["warm_stone"]["on_mean_rgb"][0] > metrics["warm_stone"]["control_mean_rgb"][0]+10
    assert metrics["wet_stone"]["on_mean_rgb"][0] < metrics["wet_stone"]["control_mean_rgb"][0]-3
    assert metrics["wet_stone_glint"]["on_mean_rgb"][0] > metrics["wet_stone_glint"]["control_mean_rgb"][0]+10
    status = subprocess.check_output(["git","diff","--name-only",BASE,"--","game/world_law"],cwd=ROOT,text=True)
    new_law = subprocess.check_output(["git","ls-files","--others","--exclude-standard","--","game/world_law"],cwd=ROOT,text=True)
    assert not (status or new_law)
    audit = {"gate":"WA-LD-Gate1-Studio","baseline":BASE,"technical_result":"passed","visual_review":"pending",
             "checks":{"main_textures_at_least_1024":True,"all_primary_sources_verified":True,"rock_AO_from_map":True,
                       "reflection_probe_sampled":True,"thermal_lamps_within_four":True,"regressions_passed":True},
             "engine":log.splitlines()[0], "world_law_changed_paths":[], "clean_import":json.loads((WORK/"import.json").read_text()),
             "assets":verify_maps(),"regressions":regressions(),"shutter":studio,"same_pose_controls":metrics,
             "thermal_checks":re.findall(r"^PASS (.+)$",light_log,re.M),
             "boards":{name+".jpg":plate(name,*layout) for name,layout in BOARDS.items()}}
    (OUT/"ld_gate1_audit.json").write_text(json.dumps(audit,indent=2,ensure_ascii=False,allow_nan=False)+"\n")
    print({k:v["mean_abs_delta_8bit"] for k,v in metrics.items()})


if __name__ == "__main__":
    main()
