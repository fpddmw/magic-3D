"""Reproject the imported world packets, not the existing screen image."""

import cv2
import numpy as np
import objc
from cinema import EVIDENCE, Sheet, join, movie, save_print
from exchange import Relay
from layout import CHANNELS
from plates import clay, film, read_exr
from studio import DATA, Inspect


def transfer(a, channel):
    # Deliberately a scalar visual proxy. Neither stored fire nor emitted watts
    # are the fuel, temperature and soot channels of the Blender reference.
    np.multiply(a, -1.28, out=a)
    np.exp(a, out=a)
    np.subtract(1.0, a, out=a)
    channel[..., 0] = a
    channel[..., 1] = a * 1.7 + 0.43
    channel[..., 2] = a * 0.05
    return channel


def render(number, caption, chosen):
    source = Relay(number)
    folder = source.where / source.kind
    d = Inspect(source, (360, 640))
    out = folder / "projection.mp4"
    sheet = Sheet(
        "F-B  /  " + source.kind,
        caption,
        [
            "原始份额 · 剩余火量",
            "每格一个重心",
            "重心与格内分布 · 同一平均速度",
            "工坊读数 · 本步释放功率",
        ],
        ["正面   /   离线着色", "侧面   /   无色体积"],
        f"真实运动读数转入 OpenVDB      ·      格距 {source.cell * 100:.1f} cm      ·      前三列同标尺，功率独立标尺      ·      无场景伴光",
    )
    channel = np.zeros((*source.size, 4), "e")
    with movie(out, sheet.size) as encode:
        for k in range(1, source.frames + 1):
            with objc.autorelease_pool():
                tones = []
                forms = []
                for name, image in source.load(folder / f"{k:04d}.vdb"):
                    tones.append(film(d.plate(transfer(image, channel), clay=False), glare=False))
                    forms.append(clay(d.plate(side=True, clay=True)))
                a = sheet.compose([tones, forms], k, source.frames)
                encode(a)
                if k == chosen:
                    save_print(EVIDENCE / f"world-{number}.jpg", a)
                if k % 50 == 0:
                    print(number, k, flush=True)
    return out


def cycles_sheet(cases):
    sheet = Sheet(
        "F-B  /  3D",
        "同一份体积在 Blender Cycles 中的独立复核",
        [
            "原始份额 · 剩余火量",
            "每格一个重心",
            "重心与格内分布 · 同一平均速度",
            "工坊读数 · 本步释放功率",
        ],
        ["338    /    第 112 帧", "360    /    第 111 帧"],
        "上排和下排分别使用各自的固定标尺      ·      关闭烟、辉光和场景光照",
        badge="静帧     /     无色体积",
    )
    rows = []
    for n, k in cases:
        row = []
        for name in CHANNELS:
            raw, _ = read_exr(DATA / "godot" / str(n) / "cycles" / f"{k:04d}_{name}.exr")
            row.append(cv2.resize(clay(raw * 0.6), (640, 360), interpolation=cv2.INTER_AREA))
        rows.append(row)
    page = sheet.compose(rows, 1, 1)
    page[924:982, -272:-12] = page[924, -280]
    save_print(EVIDENCE / "cycles.jpg", page)


if __name__ == "__main__":
    EVIDENCE.mkdir(parents=True, exist_ok=True)
    cycles_sheet([(338, 112), (360, 111)])
    paths = [render(338, "近处的卷回", 112), render(360, "大范围的长弧", 111)]
    join(paths, EVIDENCE / "world.mp4")
