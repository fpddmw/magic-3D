"""Build P02/P18 swatches, material channels and threshold contact sheet."""
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[2]
FAMILY = 'F13_branch_net'
SOURCE = ROOT / 'game/assets/vfx_source' / FAMILY
OUT = ROOT / 'game/art_kit/families' / FAMILY
EVIDENCE = ROOT / 'docs/art_assets/evidence/F13_F16'

def encode(field):
    return np.uint8(np.clip(field, 0, 1) * 255 + .5)

def build():
    sheet = Image.new('RGB', (1008, 354), '#171c20')
    draw = ImageDraw.Draw(sheet)
    for row, name in enumerate(['P02', 'P18']):
        src = Image.open(SOURCE / f'{name}_master.png').convert('RGB')
        h = src.height
        # A complete length of one woven sheaf; the gilt slice contains clustered cuts.
        band = (.51, .67) if row == 0 else (.105, .201)
        strip = src.crop((0, round(h*band[0]), src.width, round(h*band[1]))).resize((1024, 128), Image.Resampling.LANCZOS)
        strip.save(OUT / f'{name}_color.png')
        lum = np.asarray(strip.convert('L'), dtype=float) / 255
        broad = np.asarray(strip.convert('L').filter(ImageFilter.GaussianBlur(3)), dtype=float) / 255
        relief = np.clip((lum-broad)*2+.5, 0, 1)
        fiber = np.clip((lum-(.29 if row == 0 else .18)) / (.48 if row == 0 else .55), 0, 1)
        pits = np.clip((.32-broad)*2.4+(.5-relief)*.3, 0, 1)
        data = Image.fromarray(encode(np.stack((fiber, pits, relief),-1)))
        data.save(OUT / f'{name}_channels.png')
        images = [strip, data.getchannel('R'), data.getchannel('G'), Image.fromarray(encode(fiber>.56))]
        for j, (im, label) in enumerate(zip(images, ['BASE COLOR','CUT / FIBER','EROSION','THRESHOLD  0.56'])):
            x,y = 12+j*250, 16+row*170
            draw.text((x,y), f'{name}   /   {label}',fill='#e8d4ac')
            sheet.paste(im.resize((236,115)),(x,y+25))
    sheet.save(EVIDENCE / 'material_thresholds.png')

if __name__ == '__main__':
    build()
