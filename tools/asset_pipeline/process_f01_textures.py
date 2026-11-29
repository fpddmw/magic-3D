"""Remap the three original ImageGen scalar plates to periodic production channels."""
from pathlib import Path
import numpy as np
from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "game/assets/vfx_source/F01_core"
DST = ROOT / "game/art_kit/families/F01_core/textures"
PROOF = ROOT / "docs/art_assets/evidence/F01"
N = 1024


def scalar(name):
    p = Image.open(SRC / (name+"_source.png")).convert("L").resize((N,N), Image.Resampling.LANCZOS)
    a = np.asarray(p).astype(float)
    lo,hi = np.percentile(a,[1,99.5])
    a = np.clip((a-lo)/max(hi-lo,1),0,1)
    # Crossfade only near the seams into half-shifted source. Preserves the interior.
    for axis in (0,1):
        x = np.arange(N)
        weight = np.clip(1-np.minimum(x,N-1-x)/80,0,1)
        weight = (weight*weight*(3-2*weight)).reshape((-1,1) if axis==0 else (1,-1))
        a = a*(1-weight) + np.roll(a,N//2,axis=axis)*weight
    return a


def save(path,a):
    Image.fromarray(np.uint8(np.clip(a,0,1)*255+.5)).save(path,optimize=True)


def main():
    flow = scalar("corona")
    # RG encode the unit tangent to a smoothed luminance contour, B the source density.
    relief = np.array(Image.fromarray(np.uint8(flow*255)).filter(ImageFilter.GaussianBlur(3)),float)/255
    dy,dx = np.gradient(relief)
    vx,vy = 1.+dy*9., -dx*14.
    norm = np.hypot(vx,vy)
    save(DST/"core_corona_flow.png",np.dstack((.5+.5*vx/norm,.5+.5*vy/norm,flow)))
    erosion = scalar("erosion")
    save(DST/"core_erosion.png",erosion)
    for cut in (.25,.55,.80):
        save(PROOF/f"core_erosion_{cut:.2f}.png",erosion>=cut)
    save(DST/"fissure_fracture.png",scalar("fissure"))
    # Top-down H07 decal. A broken footprint on the funded field boundary, with short
    # inward spokes anchored at angular gaps. The centre stays unmarked.
    y,x = np.mgrid[-1:1:complex(N),-1:1:complex(N)]
    a,r = np.arctan2(y,x),np.hypot(x,y)
    cracks = np.zeros_like(r)
    for i in range(11):
        center = i*2.39996
        d = np.arctan2(np.sin(a-center),np.cos(a-center))
        edge = .94-.035*np.sin(3*a)-.016*np.sin(7*a)
        arc = np.exp(-((r-edge)/.006)**2-(d/(.058+.026*(i%3)))**4)
        barb = np.exp(-((d-.22*(edge-r))/.006)**2)*np.clip((r-edge+.14)*15,0,1)*np.clip((edge+.012-r)*90,0,1)
        cracks = np.maximum(cracks,np.maximum(arc,barb))
    save(DST.parents[1]/"H07_anchor/field_notches.png",np.dstack((np.full_like(r,.67),np.full_like(r,.74),np.full_like(r,.78),cracks*.93)))


if __name__ == "__main__":
    main()
