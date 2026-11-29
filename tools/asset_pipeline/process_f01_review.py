"""Capture the two F01 gates from the imported Godot project, in dependency order."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys

import numpy as np

sys.dont_write_bytecode = True
from audit_f01_composition import audit
from process_f01_plates import (gray_plate, modes_plate, interrupts, movie_frame, sheet,
                               frame, label, hall_frames, optics, validate_recordings, validate_carrier)

ROOT = Path(__file__).resolve().parents[2]
PROOF = ROOT / "docs/art_assets/evidence/F01"
ATOMS = PROOF.with_name("F01_atoms")
MODES = {"birth": "x01_x02_birth", "infall": "x_infall_stream", "impact": "x07_dust_ring",
         "stages": "f01_stages", "reuse": "reuse_check"}
BENCH = "res://art_lab/f01/atomic_bench.tscn"


def write_json(path, data):
    path.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n")


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def atom_sources():
    kit = ROOT/"game/art_kit"
    paths = [kit/"effects", kit/"curves", kit/"environment", kit/"families/F01_core",
             kit/"families/H07_anchor"]
    files = [p for folder in paths for p in folder.rglob("*") if p.is_file()]
    lab = ROOT/"game/art_lab/f01"
    files += [lab/name for name in ("atomic_bench.gd","atomic_bench.tscn","bench.gd","reuse_pair.tscn")]
    return {str(p.relative_to(ROOT)): digest(p) for p in sorted(files)}


def board(ffmpeg, movie, target, title, entries, cols):
    w, h = 560, 315
    rows = (len(entries) + cols - 1) // cols
    image = sheet(60+cols*(w+10), 141+rows*(h+58), title,
                  "Godot 4.5.1   /   Forward+   ·   时间从原子启动计，画面取自同批实机录像")
    for i, (time, caption) in enumerate(entries):
        x, y = 30+(i % cols)*(w+10), 133+(i//cols)*(h+58)
        frame(image, movie_frame(ffmpeg, movie, time+.35), x, y, w, h)
        label(image, (x, y+h+9), f"{time:.2f} s    {caption}", 22)
    image.save(target, quality=94, subsampling=0)


class Capture:
    def __init__(self, args):
        self.args = args
        self.tmp = args.scratch.resolve()
        self.tmp.mkdir(parents=True, exist_ok=True)

    def render(self, name, scene, options, fps=60, movie=True):
        path = self.tmp / (name+".avi")
        cmd = [self.args.godot, "--path", str(ROOT/"game"), "--rendering-driver", self.args.driver,
               "--resolution", "1152x648", "--fixed-fps", str(fps)]
        if movie:
            cmd += ["--write-movie", str(path)]
        log = self.tmp/(name+".log")
        with log.open("w") as output:
            subprocess.run(cmd+[scene, "--", *options], stdout=output, stderr=subprocess.STDOUT,
                           check=True, timeout=600)
        if "ERROR:" in log.read_text():
            raise RuntimeError(log.read_text()[-12000:])
        return path

    def encode(self, avi, target):
        subprocess.run([self.args.ffmpeg, "-v", "error", "-y", "-i", str(avi), "-c:v", "libx264",
                        "-crf", "18", "-preset", "fast", "-pix_fmt", "yuv420p", "-c:a", "aac",
                        "-b:a", "192k", "-movflags", "+faststart", str(target)], check=True)

    def atoms(self):
        ATOMS.mkdir(exist_ok=True)
        sources = atom_sources()
        for key, stem in MODES.items():
            trace = self.tmp/(key+".json")
            avi = self.render(key, BENCH, ["--atom="+key, "--trace="+str(trace)])
            self.encode(avi, ATOMS/f"atom_{stem}.mp4")
        ff = self.args.ffmpeg
        control = self.render("wave_control",BENCH,["--atom=birth","--bend=0"])
        wave_time = 1.25  # .35 s room tone, then .90 s on the birth clock
        on, off = [np.asarray(movie_frame(ff, path, wave_time), dtype=np.int16)
                   for path in (self.tmp/"birth.avi", control)]
        difference = np.max(np.abs(on-off), axis=2)
        changed = int((difference[175:, :] > 8).sum())
        assert changed > 3000, "The screen-space wave did not bend the column backdrop."
        audio = subprocess.check_output([ff,"-v","error","-i",str(self.tmp/"birth.avi"),"-vn",
                 "-f","f32le","-ac","1","-ar","44100","-"])
        pcm = np.frombuffer(audio,dtype="<f4")
        def rms(start, end):
            window = pcm[int(start*44100):int(end*44100)]
            return float(np.sqrt(np.mean(window**2)))
        audio_db = 20*np.log10(rms(.92,1.12)/rms(.10,.29))
        window = pcm[int(1.18*44100):int(1.38*44100)]
        hz = float(np.argmax(abs(np.fft.rfft(window*np.hanning(len(window)))))*44100/len(window))
        assert audio_db < -12 and 30 <= hz <= 85, (audio_db,hz)
        birth_times = [(0., "微尘起势"), (.55, "向针孔拧紧"), (.77, "屏息"), (.80, "波前起点"),
                       (.90, "石柱折射"), (1.05, "波前离场")]
        board(ff, ATOMS/"atom_x01_x02_birth.mp4", ATOMS/"atom_x01_x02_birth_frames.jpg",
              "X01 + X02   /   四拍内爆", birth_times, 3)
        board(ff, ATOMS/"atom_reuse_check.mp4", ATOMS/"atom_reuse_check.jpg",
              "同一诞生原子   /   左 F01 核，右 H07 空地锚", birth_times, 3)
        for stem, title, frames in [
            ("x_infall_stream","X   /   持续向心抽尘",[(.15,"初起"),(.95,"离地"),(1.85,"螺旋汇聚")]),
            ("x07_dust_ring","X07   /   地面冲击",[(0.,"触地"),(.16,"展开"),(.45,"尘屑分离")])]:
            board(ff,ATOMS/f"atom_{stem}.mp4",ATOMS/f"atom_{stem}.jpg",title,frames,3)
        stages = [(i*1.15+t, caption) for i,(t,caption) in enumerate([
            (.13,"01 骤开"), (.46,"02 悬心"), (.78,"03 锁压"), (.72,"04 拉长"), (.54,"05 内缩"),
            (.55,"06 开裂"), (.34,"25% 切入闭合"), (.64,"55% 切入爆散"), (.94,"85% 切入闭合")])]
        board(ff, ATOMS/"atom_f01_stages.mp4", ATOMS/"atom_f01_stages.jpg","F01   /   六阶段与三处打断",stages,3)
        bench = self.tmp/"bench"
        self.render("inspection", "res://art_lab/f01/bench.tscn", ["--capture="+str(bench)], 30)
        gray_plate(bench, ATOMS)
        modes_plate(bench, ATOMS)
        interrupts(bench, ATOMS)
        reuse = json.loads((self.tmp/"reuse.json").read_text())
        pair = next(r["mounts"] for r in reuse if r["time_s"] == .8)
        assert [a["host"] for a in pair] == ["F01","H07"]
        assert len({a["scene"] for a in pair}) == 1 and all(a["wave"] and a["sub_events"] == 1 for a in pair)
        assert all(a["bus_db"] <= -23 for a in pair)
        assert all(a["bus_db"] == 0 for a in reuse[-1]["mounts"])
        write_json(ATOMS/"reuse_trace.json", reuse)
        files = sorted(p for p in ATOMS.iterdir() if p.is_file() and p.name != "gate1.json")
        assert sources == atom_sources(), "Atom sources changed during capture."
        write_json(ATOMS/"gate1.json", {"passed": True, "scene": pair[0]["scene"], "hosts": ["F01","H07"],
                   "interrupts": 108, "meshes": validate_carrier(), "source_sha256":sources,
                   "wave_control":{"time_s":.9,"pixels_over_8_below_hud":changed},
                   "audio":{"hold_vs_room_rms_db":float(audio_db),"release_peak_hz":hz}, "sha256": {p.name: digest(p) for p in files}})

    def hall(self):
        gate = json.loads((ATOMS/"gate1.json").read_text())
        assert gate["source_sha256"] == atom_sources()
        assert gate["passed"] and all(digest(ATOMS/name)==value for name,value in gate["sha256"].items())
        scene = "res://art_lab/f01/hall.tscn"
        for key in ("v1","v2","v3"):
            trace = PROOF/f"f01_trace_{key}.json"
            avi = self.render(key, scene, ["--recipe="+key,"--trace="+str(trace)], 30)
            self.encode(avi, PROOF/f"f01_hall_{key}.mp4")
        for tag, light, bend, marks in [("both",1,1,1),("absorption",0,1,1),("refraction",1,0,1),("marks",1,1,0)]:
            name = "opt_"+tag
            self.render(name, scene, ["--recipe=v3","--at=3.8","--absorption="+str(light),
                        "--refraction="+str(bend),"--readout="+str(marks),"--still="+str(self.tmp/(name+".png"))], 30, False)
        optics(self.tmp, PROOF)
        hall_frames(PROOF, self.args.ffmpeg)
        validate_recordings(PROOF, self.args.ffprobe)
        audit(PROOF, self.args.ffmpeg)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--gate",choices=["atoms","hall","both"],default="both")
    parser.add_argument("--scratch", type=Path, default=ROOT/".scratch")
    for k, default in [("godot","godot"),("driver","metal"),("ffmpeg","ffmpeg"),("ffprobe","ffprobe")]:
        parser.add_argument("--"+k,default=os.getenv(k.upper(),default))
    args = parser.parse_args()
    capture = Capture(args)
    if args.gate != "hall": capture.atoms()
    if args.gate != "atoms": capture.hall()


if __name__ == "__main__":
    main()
