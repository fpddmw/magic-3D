"""Assign stroke order from the connected marks in the original ImageGen engraving."""
import json
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

ROOT = Path(__file__).resolve().parents[2]
FAMILY = ROOT / 'game/art_kit/families/F16_sigil'
SOURCE = ROOT / 'game/assets/vfx_source/F16_sigil'
EVIDENCE = ROOT / 'docs/art_assets/evidence/F13_F16'

def build():
    im = Image.open(SOURCE / 'F16_master.png').convert('L').resize((1024,1024),Image.Resampling.LANCZOS)
    values = np.asarray(im, dtype=float)/255
    ids, n = ndimage.label(values>.41)
    # Seeds are on the seven hand-chosen strokes, in drawing order.
    seeds = [(.437,.123,'x'),(.399,.47,'y'),(.236,.34,'x'),(.254,.527,'y'),(.73,.373,'x'),(.711,.56,'y'),(.552,.532,'y')]
    sequence = np.zeros_like(values)
    coverage = np.zeros_like(values)
    bevel = np.zeros_like(values)
    geometry = []
    found = set()
    for i,(sx,sy,axis) in enumerate(seeds):
        tag = ids[round(sy*1023),round(sx*1023)]
        assert tag and tag not in found
        found.add(tag)
        part = ids==tag
        yy,xx = np.nonzero(part)
        primary, cross = (xx,yy) if axis=='x' else (yy,xx)
        lo, hi = int(primary.min()),int(primary.max())
        # Expand order one texel around the mask for linear sampling at its chipped edge.
        coords = np.indices(values.shape)[1 if axis=='x' else 0]
        expanded = ndimage.binary_dilation(part, iterations=2)
        sequence[expanded]=(i+np.clip((coords[expanded]-lo)/(hi-lo),0,1))/len(seeds)
        coverage[expanded] = np.clip((values[expanded]-.22)/.69,0,1)
        bevel[part] = np.clip(ndimage.distance_transform_edt(part)[part]/5.,0,1)
        lines = []
        for u in np.unique(np.linspace(lo,hi,76).round().astype(int)):
            v = cross[primary==u]
            if len(v):
                lines.append([int(u),int(v.min()),int(v.max())])
        geometry.append(dict(axis=axis, lines=lines))
    assert len(found)==7 and coverage.mean()>.09
    data = np.uint8(np.clip(np.stack((coverage,sequence,bevel),-1),0,1)*255+.5)
    Image.fromarray(data).save(FAMILY/'stroke_channels.png')
    (SOURCE/'stroke_sections.json').write_text(json.dumps(geometry,separators=(',',':'))+'\n')
    board = Image.new('RGB',(1080,324),'#171c20')
    draw = ImageDraw.Draw(board)
    for j,p in enumerate([.15,.35,.55,.75,1]):
        draw.text((14+j*214,22),f'ORDER   {p:4.0%}',fill='#e8d4ac')
        vis = (sequence<=p)*coverage
        rgb = np.stack((vis*.88,vis*.73,vis*.46),axis=-1)
        board.paste(Image.fromarray(np.uint8(rgb*255)).resize((204,240)),(12+j*214,56))
    board.save(EVIDENCE/'stroke_order_check.png')

if __name__=='__main__':
    build()
