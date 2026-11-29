"""Compose Godot captures and verify the recorded experiment. Pillow >=10."""
import argparse
import hashlib
import json
import shutil
import subprocess
from io import BytesIO
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "docs/art_assets/evidence/F08"
ATOMS = OUT.with_name("F08_atoms")
KIT = "res://art_kit/"
X13 = KIT + "effects/X13_load_cracks/X13_load_cracks.tscn"
X07 = KIT + "effects/X07_pressure_dust_ring/X07_pressure_dust_ring.tscn"
BACKGROUND = "#202227"
POINT = "#d9c6a2"
TEXT = "#e8e6e2"
MUTED = "#b8b8b8"
GAP = 12


def font(size):
    for path in ("/System/Library/Fonts/STHeiti Light.ttc",
                 "/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc"):
        if Path(path).exists():
            return ImageFont.truetype(path, size)
    raise RuntimeError("Install a CJK typeface for the review captions")


class Plate:
    def __init__(self, width, height, title, detail):
        self.im = Image.new("RGB", (width, height), BACKGROUND)
        self.draw = ImageDraw.Draw(self.im)
        self.label((24, 18), title, 34, TEXT)
        self.label((26, 65), detail, 20)
        self.draw.line((24, 103, width-24, 103), fill="#686151", width=2)

    def label(self, xy, label, size=20, color=MUTED):
        self.draw.text(xy, label, fill=color, font=font(size))

    def photo(self, source, x, y, w):
        if isinstance(source, Path):
            with Image.open(source) as picture:
                self.photo(picture, x, y, w)
            return
        self.im.paste(source.resize((w, round(w * 9 / 16)),Image.Resampling.LANCZOS),(x,y))


def gray(shots):
    width = 474
    p = Plate(48+4*width+3*GAP, 792, "F08   开放幕面  /  灰模验货",
              "同一正交尺度  ·  无贴图、无发光、无粒子  ·  米制双面实体与折边")
    angles = [(180,"正面  −Z"),(90,"侧面  +X"),(0,"背面  +Z"),(34,"斜视  34°")]
    for row,(form,title) in enumerate([("ArcVeil","开放弧幕"),("FlatVeil","平展幕")]):
        y = 118+row*334
        p.label((24,y),title,22,POINT)
        for col,(angle,view) in enumerate(angles):
            x = 24+col*(width+GAP)
            p.photo(shots/f"gray_{form}_{angle}.png",x,y+34,width)
            p.label((x,y+305),view,17)
    p.im.save(OUT/"f08_gray_review.png")


def materials(shots):
    width = 576
    p = Plate(48+3*width+2*GAP, 893, "F08   幕面透射与承载",
              "同一弧幕与中性标尺  ·  后方柱棱用于读取折光、遮蔽  ·  下排展示接触与光学细节")
    items = [("P19","P19  丝绸辉光薄幕"),("P04","P04  透明折光"),("P03","P03  暗幕遮蔽"),
             ("P19_load","P19  实际接触  /  7 kg · 容量 10 kg"),
             ("P04_detail","P04  柱棱折射局部"),("X13_detail","X13  接触局部  /  load_ratio = 0.70")]
    for i,(key,title) in enumerate(items):
        x,y = 24+(i%3)*(width+GAP),120+(i//3)*384
        p.photo(shots/(key+".png"),x,y,width)
        p.label((x,y+332),title,22,POINT)
    p.im.save(OUT/"f08_viewer_modes.png")


def interruptions(shots):
    thumb = 272
    group = thumb*3 + 8 + 18
    p = Plate(180+3*group,1112,"F08   从当前形态打断",
              "每组三格依次为切入前、转局部裂解后 420 ms、转收帷后 420 ms  ·  F08-04 取 Jolt 接触快照，切出后卸载  ·  两个出口分别从同一源相位进入")
    for col,cut in enumerate([25,55,85]):
        x = 164+col*group
        p.label((x,119),f"{cut}%  /  源动画进度",23,POINT)
        for i,label in enumerate(["当前形态","→  F08-05  裂解","→  F08-06  收帷"]):
            p.label((x+i*(thumb+4),154),label,17)
    for row,(code,title) in enumerate([("01","沿线展开"),("02","地面升幕"),("04","受压驾驭"),
                                       ("05","局部裂解"),("06","收帷交接")]):
        y = 186+row*181
        p.label((24,y+45),"F08-"+code,24,POINT)
        p.label((24,y+82),title,21,TEXT)
        for col,cut in enumerate([25,55,85]):
            for i,ending in enumerate(["entry","F08-05","F08-06"]):
                x = 164+col*group+i*(thumb+4)
                p.photo(shots/f"F08-{code}_{cut}_{ending}.png",x,y,thumb)
    p.im.save(OUT/"f08_interrupt_check.png")


def hall(ffmpeg):
    width = 460
    p = Plate(48+width*4+3*GAP, 1114, "F08   暗殿三配方  /  实机关键帧",
              "Godot 4.5.1  ·  Metal Forward+  ·  Jolt 3D  ·  B03 双臂开帷  ·  同一载体场景与机位轨迹")
    versions = [("v1_load","V1   承重光幕",[(.40,"沿缝蓄力"),(.77,"撕开展幅"),(2.02,"接触裂纹"),(3.40,"受压下滑")]),
                ("v2_occlude","V2   遮光幕",[(.40,"同相位蓄力"),(.77,"撕开展幅"),(2.02,"穿过暗幕"),(3.40,"石块在幕后")]),
                ("v3_ground","V3   地面升幕与收帷",[(.27,"地面先起尘"),(.91,"贴地升幕"),(1.27,"中途撤除"),(2.29,"沿根线收回")])]
    for row,(key,title,frames) in enumerate(versions):
        y = 116+row*330
        p.label((24,y),title,22,POINT)
        for col,(t,label) in enumerate(frames):
            data = subprocess.check_output([ffmpeg,"-loglevel","error","-ss",str(t),"-i",str(OUT/(key+".mp4")),
                                            "-frames:v","1","-vf",f"scale={width}:-2","-f","image2pipe","-vcodec","png","-"])
            x = 24+col*(width+GAP)
            p.photo(Image.open(BytesIO(data)),x,y+32,width)
            p.label((x,y+296),f"{t:.2f} s    {label}",18)
    p.im.save(OUT/"f08_hall_keyframes.jpg", quality=94,subsampling=0)


def verify_membrane(shots):
    bench = json.loads((shots/"bench.json").read_text())
    cuts = bench["cuts"]
    assert bench["passed"] and bench["P03_stale_receipt_cracks"] == bench["P03_stale_receipt_mounts"] == 0 and abs(bench["measured_load"]-.7)<1e-6
    assert len({(r["clip"],r["cut"],r["into"]) for r in cuts}) == 30
    assert all(r["max_entry_jump"] < .00001 and abs(r["art_clock_delta"]-.42)<1e-6 for r in cuts)
    required = {"unfold_from_line","rise_from_ground","load_bulge","fracture_open","retract_to_root"}
    assert {g["form"] for g in bench["geometry"]} == {"ArcVeil","FlatVeil"}
    for g in bench["geometry"]:
        assert g["vertices"] == g["uv0_count"] == g["uv1_count"] and set(g["keys"]) == required
    for clip, axis in [("F08-01", 0), ("F08-02", 1)]:
        phase = bench["formation_samples"][clip]
        values = [r["curve"] for r in phase]
        assert values == sorted(values) and values[0] == 0 and values[-1] == 1
        assert phase[0]["pose"][axis] == 1 and phase[-1]["pose"][axis] == 0
        assert max(abs(r["t"] - r["curve"]) for r in phase) > .1
    return bench


def verify_load_atom(shots):
    atoms = json.loads((shots/"atoms.json").read_text())
    phases = {row["phase"]: row["hosts"] for row in atoms["samples"]}
    assert set(phases) == {"before", "simultaneous_contact", "rebound", "separation"}
    for phase, hosts in phases.items():
        assert [h["host"] for h in hosts] == ["NeutralSurface", "F08", "H02"]
        assert all(h["scene"] == X13 and h["shape"] == "ConcavePolygonShape3D" for h in hosts)
        active = phase in ("simultaneous_contact", "rebound")
        for h in hosts:
            assert h["overlay_bound"] == active
            assert h["load_cracks"] == h["load_ratio"] == (.7 if active else 0.0)
            if active:
                assert h["contact_ticks"] > 0 and h["flex"] > 0
    assert len({h["surface_mesh"] for h in phases["simultaneous_contact"]}) == 3
    contact = phases["simultaneous_contact"]
    assert contact[1]["surface_mesh"] != contact[2]["surface_mesh"]
    assert "keystone.glb" in contact[2]["surface_mesh"]
    assert contact[1]["travel_m"] > 0 and contact[2]["travel_m"] == 0
    assert contact[0]["flex"] > phases["rebound"][0]["flex"]
    with Image.open(shots/"pair_before.png") as before, Image.open(shots/"pair_contact.png") as after:
        difference = ImageChops.difference(before.convert("RGB"), after.convert("RGB")).convert("L")
        width, height = before.size
        split = width // 2
        changed = {h: sum(difference.crop((x0, 0, x1, height)).histogram()[9:])
                   for h, x0, x1 in [("F08", 0, split), ("H02", split, width)]}
        assert min(changed.values()) > 250
    solo_changes = {}
    for start, end in [("before","contact"), ("contact","rebound"), ("before","release")]:
        with Image.open(shots/f"solo_{start}.png") as a, Image.open(shots/f"solo_{end}.png") as b:
            difference = ImageChops.difference(a.convert("RGB"), b.convert("RGB")).convert("L")
            solo_changes[f"{start}_to_{end}"] = sum(difference.histogram()[9:])
    assert min(solo_changes["before_to_contact"], solo_changes["contact_to_rebound"]) > 250
    assert solo_changes["before_to_release"] < 25
    return atoms, changed, solo_changes


def atom_plates(shots):
    ATOMS.mkdir(exist_ok=True)
    p = Plate(1608, 1050, "X13   同一裂纹原子  /  双宿主同帧",
              "左为 F08 弧幕，右为 H02 石板。两枚 7 kg 限位验货石独立碰撞，画面隐去探针以露出受击面。")
    for i, (key, label) in enumerate([("pair_before","接触前   /   两面负载为 0"),
                                       ("pair_contact","同时受压   /   两面负载均为 0.70"),
                                       ("detail_F08","F08   /   膜面局部位移与裂纹"),
                                       ("detail_H02","H02   /   保留石板原表面与轮廓")]):
        x, y = 24+(i%2)*784, 116+(i//2)*464
        p.label((x,y), label,22,POINT)
        p.photo(shots/(key+".png"),x,y+32,768)
    p.im.save(ATOMS/"f08_x13_reuse.jpg",quality=94,subsampling=0)

    p = Plate(1608, 1546, "F08   五个膜面阶段与 X13 单件",
              "五个阶段在中性看台单独取样。末行显示 X13 在网格试片上的接触、回弹与卸载。")
    labels = [("01","沿缝撕开"),("02","贴地涌起"),("04","持幕张力"),("05","局部裂解"),("06","沿根收帷")]
    rows = [(f"F08-{clip}   {label}", [(f"F08-{clip}_phase_{v:02}",f"{v}%") for v in (0,18,45,71,100)])
            for clip, label in labels]
    rows.append(("X13 单件",[("solo_before","未接触"),("solo_contact","受压"),("solo_rebound","持续受压 · 回弹"),("solo_release","脱离 · 归零")]))
    for row,(name,items) in enumerate(rows):
        y = 114+row*237
        p.label((24,y),name,20,POINT)
        for col,(key,label) in enumerate(items):
            x = 24+col*314
            p.photo(shots/(key+".png"),x,y+31,302)
            p.label((x,y+206),label,17)
    p.im.save(ATOMS/"f08_atom_keyframes.jpg",quality=94,subsampling=0)


def atom_source_hashes():
    kit = ROOT/"game/art_kit"
    files = sorted((kit/"effects/X13_load_cracks").glob("*")) + sorted((kit/"families/F08_open_veil").rglob("*"))
    files.extend([kit/"deformation/surface_offset.gdshaderinc", kit/"curves/C_edge_tear.tres",
                  kit/"curves/C_ground_surge.tres", ROOT/"game/art_lab/f08/reuse_pair.tscn",
                  ROOT/"game/art_lab/f08/keystone.glb"])
    return {f.relative_to(ROOT).as_posix(): hashlib.sha256(f.read_bytes()).hexdigest() for f in files if f.is_file()}


def gate1(shots):
    bench = verify_membrane(shots)
    atoms, changed, solo_changes = verify_load_atom(shots)
    cuts = bench["cuts"]
    atom_plates(shots)
    gray(shots)
    materials(shots)
    interruptions(shots)
    shutil.copyfile(shots/"bench.json",OUT/"bench.trace.json")
    report = {**atoms, "passed":True, "scene":X13, "reuse_scene":"res://art_lab/f08/reuse_pair.tscn",
              "hosts":["F08","H02"],"pair_pixels_changed_over_8":changed,
              "solo_pixels_changed_over_8":solo_changes,"source_sha256":atom_source_hashes(),
              "stage_samples":bench["formation_samples"],"interrupt_cases":len(cuts),
              "max_entry_jump":max(r["max_entry_jump"] for r in cuts),
              "bench_trace":"../F08/bench.trace.json"}
    (ATOMS/"gate1.json").write_text(json.dumps(report,indent=2)+"\n")


def gate2(ffprobe):
    gate_file = ATOMS/"gate1.json"
    gate = json.loads(gate_file.read_text())
    assert gate["passed"] and gate["scene"] == X13
    assert gate["source_sha256"] == atom_source_hashes()
    bench = json.loads((OUT/"bench.trace.json").read_text())
    reports, videos = {}, []
    for name, expected in [("v1_load", [X13]), ("v2_occlude", []), ("v3_ground", [X07])]:
        recipe_path = f"art_lab/f08/recipes/{name}.json"
        recipe = json.loads((ROOT/"game"/recipe_path).read_text())
        d = json.loads((OUT/(name+".trace.json")).read_text())
        comp = recipe["composition"]
        assert d["recipe"] == "res://" + recipe_path
        assert d["carrier"] == comp["carrier"] == KIT+"families/F08_open_veil/F08_open_veil.tscn"
        assert d["choreography"] == comp["choreography"]
        assert [e["scene"] for e in comp["effects"]] == expected
        assert {m["scene"] for m in d["mounts"]} == set(expected)
        assert all((m["scene"],m["mount"],m["trigger"]) in
                   [(e["scene"],e["mount"],e["trigger"]) for e in comp["effects"]] for m in d["mounts"])
        samples = d["samples"]
        assert d["physics"] == "Jolt Physics" and d["renderer"] == "forward_plus"
        assert all(e["jump"] < 1e-5 for e in d["handoffs"])
        assert [e["curve"] for e in d["handoffs"]] == [clip["curve"] for clip in recipe["clips"]]
        assert max(r["hand_span_m"] for r in samples) > 1.25
        birth = recipe["clips"][0]
        assert .8 <= birth["at"] + birth["duration"] <= 1.6
        assert [r["tick"] for r in samples] == list(range(round(recipe["seconds"]*60)+1))
        assert sum(r["load_ratio"] > 0 for r in samples) == d["contact_ticks"]
        assert all(r["load_cracks"] == r["load_ratio"] for r in samples)
        assert all((X13 in r["mounted_scenes"]) == (r["load_cracks"] > 0) for r in samples)
        assert all(set(r["mounted_scenes"]).issubset(expected) for r in samples)
        assert all(r["flex"] == 0 for r in samples if r["load_ratio"] == 0)
        meta = json.loads(subprocess.check_output([ffprobe,"-v","error","-select_streams","v:0","-show_entries",
                          "stream=width,height,codec_name,r_frame_rate,nb_frames,duration","-of","json",str(OUT/(name+".mp4"))]))["streams"][0]
        assert [meta["width"],meta["height"],meta["r_frame_rate"],meta["codec_name"]] == [1920,1080,"30/1","h264"]
        assert int(meta["nb_frames"]) == round(recipe["seconds"]*30)
        videos.append({"recipe":name,**meta})
        report = {"recipe":d["recipe"],"declared":comp,"carrier":d["carrier"],"choreography":d["choreography"],
                  "mounts":d["mounts"],"anchor_xyz":d["anchor_xyz"],"ground_xyz":d["ground_xyz"],
                  "birth_curve":d["handoffs"][0]["curve"],"scheduled_birth_end_s":birth["at"]+birth["duration"],
                  "physics_samples":len(samples),"active_crack_ticks":sum(r["load_cracks"] > 0 for r in samples),
                  "contact_ticks":d["contact_ticks"],"peak_load":d["peak_load"],
                  "load_cracks":max(r["load_cracks"] for r in samples),"peak_flex":max(r["flex"] for r in samples)}
        if name == "v1_load":
            assert report["birth_curve"].endswith("/C_edge_tear.tres")
            assert d["contact_ticks"] > 0 and report["load_cracks"] > 0 and abs(d["peak_load"]-.7)<1e-6
            for m in d["mounts"]:
                first = samples[m["tick"]]
                assert m["host"].endswith("/Carrier/ArcVeil") and first["contact_xyz"] == m["contact_xyz"]
                assert first["load_ratio"] == m["receipt_load_ratio"] > 0
            report["min_stone_z_m"] = min(r["stone_xyz"][2] for r in samples if "stone_xyz" in r)
            assert report["min_stone_z_m"] > 0
        elif name == "v2_occlude":
            load_recipe = json.loads((ROOT/"game/art_lab/f08/recipes/v1_load.json").read_text())
            assert recipe["stone"] == load_recipe["stone"] and recipe["clips"] == load_recipe["clips"]
            assert report["birth_curve"] == reports["v1_load"]["birth_curve"]
            assert all(r["collision_layer"] == 0 for r in samples)
            assert d["contact_ticks"] == report["load_cracks"] == report["peak_flex"] == 0
            report["final_stone_z_m"] = samples[-1]["stone_xyz"][2]
            assert report["final_stone_z_m"] < -5
            report["stale_positive_receipt"] = {"input_load":bench["measured_load"],
                "mounts":bench["P03_stale_receipt_mounts"],"load_cracks":bench["P03_stale_receipt_cracks"]}
            assert report["stale_positive_receipt"] == {"input_load":.7,"mounts":0,"load_cracks":0}
        else:
            assert report["birth_curve"].endswith("/C_ground_surge.tres")
            assert d["contact_ticks"] == report["load_cracks"] == 0
            assert len(d["mounts"]) == 1 and len(d["ground_xyz"]) == 3
            assert d["mounts"][0]["world_xyz"] == d["ground_xyz"]
            assert abs(d["anchor_xyz"][1] - d["ground_xyz"][1] - recipe["anchor_y_m"]) < 1e-5
            assert d["mounts"][0]["tick"]/60 < birth["at"] and any(r["dust"] for r in samples)
            assert 0 < d["handoffs"][1]["entry"][1] < 1 and samples[-1]["pose"][3] > .9999
        reports[name] = report
    audit = {"passed":True,"gate1_sha256":hashlib.sha256(gate_file.read_bytes()).hexdigest(),
             "gate1":"../F08_atoms/gate1.json","load_cracks_metric":"peak bound overlay shader load_ratio",
             "recipes":reports}
    (OUT/"f08_composition_audit.json").write_text(json.dumps(audit,indent=2)+"\n")
    summary = {"neutral_cut_cases":gate["interrupt_cases"],"max_entry_jump":gate["max_entry_jump"],
               "loaded_stone_min_z_m":reports["v1_load"]["min_stone_z_m"],
               "occluded_stone_final_z_m":reports["v2_occlude"]["final_stone_z_m"],"videos":videos}
    (OUT/"verification.json").write_text(json.dumps(summary,indent=2)+"\n")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("shots",type=Path)
    parser.add_argument("--gate",choices=["1","2","both"],default="both")
    parser.add_argument("--ffmpeg",default="ffmpeg")
    parser.add_argument("--ffprobe",default="ffprobe")
    args = parser.parse_args()
    if args.gate in ("1","both"):
        gate1(args.shots)
    if args.gate in ("2","both"):
        gate2(args.ffprobe)
        hall(args.ffmpeg)
