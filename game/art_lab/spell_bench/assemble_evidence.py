"""Assemble the unaltered Godot Metal takes and Mantaflow source atlases into review boards."""
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont, ImageOps

ROOT = Path(__file__).resolve().parents[3]
RAW = ROOT / ".local/spell_build/stills"
EVIDENCE = ROOT / "docs/art_assets/evidence"
OUT = EVIDENCE / "spell_bench"
REFERENCE = EVIDENCE / "courtyard_style_frames"
ATLAS = ROOT / "game/art_kit/spells/textures"
FONT = Path("/System/Library/Fonts/Supplemental")
BACKGROUND = "#101d24"
INK = "#e0eaf0"
MUTED = "#aabac6"
HAIRLINE = "#29404d"
WIDTH = 1984
MARGIN = 32
GAP = 12


def text(draw, x, y, msg, size=20, bold=False, color=INK):
    path = FONT / ("Arial Bold.ttf" if bold else "Arial.ttf")
    draw.text((x,y), msg, font=ImageFont.truetype(str(path),size), fill=color)


def canvas(height, title, note):
    page = Image.new("RGB", (WIDTH,height), BACKGROUND)
    draw = ImageDraw.Draw(page)
    text(draw, MARGIN, 24, title, 42, True)
    text(draw, MARGIN, 80, note, 22, color=MUTED)
    return page, draw


def still(name):
    return RAW/(name+".png")


def photo(page, path, x, y, width, height):
    with Image.open(path) as source:
        picture = ImageOps.contain(source.convert("RGB"), (width,height), Image.Resampling.LANCZOS)
    page.paste(picture,(x+(width-picture.width)//2,y+(height-picture.height)//2))


def strip(page, draw, prefix, y, labels, extra=None):
    names = [f"{prefix}_{i+1:02d}" for i in range(6)]
    if extra:
        names.insert(3, extra[0])
        labels.insert(3, extra[1])
    width = (WIDTH - MARGIN*2 - GAP*(len(labels)-1)) // len(labels)
    height = round(width*9/16)
    for i,(name, title) in enumerate(zip(names,labels)):
        x = MARGIN + i*(width+GAP)
        text(draw,x,y,title,18)
        photo(page,still(name),x,y+30,width,height)


def detail_strip(page,draw,y,names,labels,crop,height):
    cell=(WIDTH-MARGIN*2-GAP*(len(names)-1))//len(names)
    for index,(name,label) in enumerate(zip(names,labels)):
        x=MARGIN+index*(cell+GAP)
        text(draw,x,y,label,18)
        with Image.open(still(name)) as frame:
            picture=ImageOps.contain(frame.convert("RGB").crop(crop),(cell,height),Image.Resampling.LANCZOS)
        page.paste(picture,(x+(cell-picture.width)//2,y+28))


def alignment(filename, title, note, reference, live, times, prefix, extra=None):
    page, draw = canvas(965, title, note)
    width = (WIDTH - MARGIN*2 - GAP)//2
    second = MARGIN+width+GAP
    text(draw,MARGIN,123,"GATE #1  /  SIGNED STYLE TARGET",20,True)
    text(draw,second,123,"SPELLBENCH  /  APPLE M6 METAL",20,True)
    photo(page,REFERENCE/reference,MARGIN,152,width,540)
    photo(page,still(live),second,152,width,540)
    draw.line((MARGIN,718,WIDTH-MARGIN,718),fill=HAIRLINE,width=2)
    strip(page,draw,prefix,742,times,extra)
    page.save(OUT/filename,quality=95,subsampling=0)


def main():
    OUT.mkdir(parents=True,exist_ok=True)
    alignment("spell_f03_alignment.jpg","F03  /  Segmented pressure edge",
              "52.5°  /  30° FOV  /  18 m   •   One wing hits the pier while the other continues.",
              "style_02_f03_release_a.png","f03_02",
              ["49f · release","59f · edge","63f · first block","68f · local tear","76f · live wing","86f · knight contact"],"f03")
    alignment("spell_t3_alignment.jpg","T3  /  Dark-moon omen",
              "Shared live camera 35°   •   Exact Gate #1 camera transform included below.",
              "style_03_t3_omen_semantic_b.png","t3_03",
              ["65f · windup","85f · camera lift","111f · omen","123f · full field","146f · release","175f · restore"],"t3",
              ("t3_gate_camera","Gate #1 transform"))
    page,draw=canvas(1268,"B1 and J08  /  Material persistence",
                     "52.5° native camera. The detail strips use one fixed pixel crop for each take.")
    half=(WIDTH-MARGIN*2-GAP)//2
    for column,(filename,title) in enumerate((("b1_03","B1   /   Four funded bodies in flight"),("j08_05","J08   /   Weight on the frozen sheet"))):
        x=MARGIN+column*(half+GAP)
        text(draw,x,124,title,23,True)
        photo(page,still(filename),x,163,half,425)
    text(draw,MARGIN,602,"B1   /   Lift, contact and return to the floor",24,True)
    detail_strip(page,draw,647,["b1_%02d"%(i+1) for i in range(6)],
                 ["3f · rest","42f · lift","61f · throw","81f · contact","126f · fall","278f · remain"],
                 (375,284,1555,890),162)
    text(draw,MARGIN,860,"J08   /   A paid freezing front spreads across the free surface",24,True)
    labels=["6f · water","56f · early sheet","63f · spread","71f · advance","82f · freeze","94f · cap","114f · support","157f · crossing","258f · persists"]
    frames=["j08_01","j08_02","j08_growth_63","j08_growth_71","j08_03","j08_growth_94","j08_04","j08_05","j08_06"]
    for row,(start,end) in enumerate(((0,5),(5,9))):
        detail_strip(page,draw,909+row*173,frames[start:end],labels[start:end],(753,265,1275,524),137)
    page.save(OUT/"spell_b1_j08_strips.jpg",quality=95,subsampling=0)

    page,draw=canvas(1224,"Mantaflow  /  Neutral fluid primitives",
                    "Blender 4.5.3 gas → OpenVDB density and velocity → 64 linear grey cells per atlas.")
    size = (WIDTH-MARGIN*2-GAP*3)//4
    for i,name in enumerate(("ribbon","burst","chill","ring")):
        x=MARGIN+i*(size+GAP)
        text(draw,x,124,f"{name.upper()}  /  8×8",22,True)
        photo(page,ATLAS/f"fluid_{name}_8x8.png",x,155,size,size)
    text(draw,MARGIN,654,"REAL-TIME MATERIAL SWATCHES",25,True)
    text(draw,MARGIN,688,"Rows: ribbon / burst / chill / ring     Columns: gather, disperse, hold, reverse, direct",22,color=MUTED)
    photo(page,still("fluid_swatches"),MARGIN,720,WIDTH-MARGIN*2,475)
    page.save(OUT/"spell_fluid_primitives.jpg",quality=95,subsampling=0)


if __name__ == "__main__":
    main()
