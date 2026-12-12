#!/usr/bin/env python3
"""Register independently drawn transparent poses into old 6×5 Outpost atlas slots.

Input source sheets are separated art-direction deliverables, not run-time data.
See docs/OUTPOST_COMBAT_MOTION.md. No skeletal rotation, warp or per-limb filter:
each selected complete drawing receives a uniform resample and translation.
Requires Pillow, NumPy, and SciPy. Git baseline supplies unchanged cells.
"""
from concurrent.futures import ThreadPoolExecutor
from io import BytesIO
from pathlib import Path
import argparse
import subprocess
import numpy as np
from PIL import Image
from scipy.ndimage import find_objects, label

BASELINE = "17fc8dbdff68aab71c1bc6285e0cd14348afaab6"
CELL = 232
FOOT = (116, 195)
COLS = 6
ROOT = Path(__file__).resolve().parents[2]
ART = ROOT / "assets/woodcut/neutrals"
INPUTS = {
    "guard_sword": ("ca49d495-a445-4d6e-8967-b2c06a47e266", 2),
    "watch_and_lamplighter_fall": ("877bb3f8-6489-4443-be1f-deea2dac6067", 3),
    "weapons_and_courier_fall": ("6f911eb5-043f-4427-b02d-adf3d7c1900a", 2),
    "baker_and_magic_fall": ("9561049f-360e-43b3-ae6e-833008c4d632", 2),
    "mason_and_neighbors_fall": ("806f7469-b4bf-4d52-a98a-437dcde71aae", 3),
    "housekeepers_fall": ("3ed1e2a0-bb68-4ae3-91d6-6bd9c209e1b6", 3),
    "wood_carrier_fall": ("cc9adbb6-9a53-48a9-bbac-44731b70a944", 1),
    "shield_and_captain": ("26a8eede-3f6d-4d21-b845-56a1754f048b", 2),
    "lamplighter_weapons_courier": ("ecfd93ac-e2dd-4977-8195-a35859190b72", 3),
    "porter_jug_wood": ("206bb6bf-8d55-4a64-b4b3-a29c5f6f46a2", 3),
    "book_tailor_mason": ("151a959d-5ccc-4f0a-b2b1-ee4085fb6c98", 3),
    "baker_broom_magic": ("08a1686f-91b2-4fd9-ac8e-0b6306e9b37f", 3),
}
FALLS = {
    "watch_and_lamplighter_fall": ["guard","captain","crowd_3"],
    "weapons_and_courier_fall": ["weapons","courier"],
    "baker_and_magic_fall": ["baker","magic"],
    "mason_and_neighbors_fall": ["mason","crowd_1","crowd_2"],
    "housekeepers_fall": ["knowledge","haberdashery","keykeeper"],
    "wood_carrier_fall": ["crowd_4"],
}
ATTACKS = {
    "shield_and_captain": ["guard","captain"],
    "lamplighter_weapons_courier": ["crowd_3","weapons","courier"],
    "porter_jug_wood": ["crowd_1","crowd_2","crowd_4"],
    "book_tailor_mason": ["knowledge","haberdashery","mason"],
    "baker_broom_magic": ["baker","keykeeper","magic"],
}


def extract(sheet, rows):
    """The sheets have transparent gutters; largest connected silhouettes are the cels."""
    im = Image.open(sheet).convert("RGBA")
    alpha = np.asarray(im.getchannel("A"))
    regions, count = label(alpha > 30)
    boxes = find_objects(regions)
    areas = np.bincount(regions.ravel(), minlength=count+1)
    largest = sorted(np.argsort(areas[1:])[-rows*3:] + 1,
        key=lambda r: (boxes[r-1][0].start + boxes[r-1][0].stop) * 0.5)
    columns = sorted(largest, key=lambda r: (boxes[r-1][1].start + boxes[r-1][1].stop) * 0.5)
    ordered = []
    # The fall cels are lower in their rows; sort columns horizontally first
    # then determine row order within each column instead of by torso height.
    column_rows = [sorted(columns[i*rows:(i+1)*rows],
                   key=lambda r: (boxes[r-1][0].start + boxes[r-1][0].stop) * 0.5)
                   for i in range(3)]
    for row in range(rows):
        for col in range(3):
            idx = column_rows[col][row]
            assert areas[idx] > 4_000, (sheet, areas[idx])
            ys, xs = boxes[idx-1]
            # Three-pixel padding preserves antialiasing and the fine engraving
            # around the selected object. Retain the source alpha, not the
            # hidden RGB in fully transparent background.
            frame = im.crop((xs.start-3,ys.start-3,xs.stop+3,ys.stop+3))
            matte = np.array(frame.getchannel("A"))
            matte[matte < 8] = 0
            frame.putalpha(Image.fromarray(matte))
            ordered.append(frame.crop(frame.getbbox()))
    return ordered


def tile(im, scale, dx=0, dy=0, reference_anchor=None):
    out = Image.new("RGBA", (CELL, CELL))
    w,h = im.size
    w,h = round(w*scale),round(h*scale)
    im = im.resize((w,h), Image.Resampling.LANCZOS)
    x = round(FOOT[0] + dx - (w*.5 if reference_anchor is None else w*reference_anchor))
    y = FOOT[1] - h + dy
    x = max(3,min(CELL-w-3,x))
    y = max(3,min(CELL-h-3,y))
    out.alpha_composite(im,(x,y))
    box = out.getbbox()
    assert box and min(box[0],box[1]) >= 2 and max(box[2],box[3]) <= CELL-2, box
    return out


def paper_height(actor):
    w,h = Image.open(ART / actor / "battle.png").size
    return round(h * min(164/h,154/w))


def put(sheet, cel, position):
    sheet.paste(cel, ((position % COLS)*CELL, (position//COLS)*CELL))


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--sources", type=Path, required=True,
                        help="Directory holding the original ImageGen exec-UUID.png transparent production sheets")
    parser.add_argument("--baseline",default=BASELINE)
    parser.add_argument("--only", nargs="*")
    args = parser.parse_args()
    base = {}
    for actor in sorted(actor for group in FALLS.values() for actor in group):
        path = ART / actor / "combat.webp"
        raw = subprocess.check_output(["git","show",args.baseline+":"+str(path.relative_to(ROOT))],cwd=ROOT)
        base[actor] = Image.open(BytesIO(raw)).convert("RGBA")
    selection = args.only or list(base.keys())

    def load(name):
        stem, rows = INPUTS[name]
        return extract(args.sources / f"exec-{stem}.png", rows)

    for name, actors in FALLS.items():
        frames = load(name)
        for i,actor in enumerate(actors):
            a,b,c = frames[i*3:i*3+3]
            scale = min((paper_height(actor)-1)/a.height, 221/max(a.width,b.width,c.width))
            # The sequence is performed by the runtime contact/travel clock.
            # 15 is contact, 16 loss of support, 25 touchdown, and 26 the
            # full settled silhouette. 17 is the rising intermediate of the
            # same actor in the nonfatal path; 14 settles the shorter flinch.
            changes = {
                13:tile(a,scale,3), 14:tile(a,scale,1),
                15:tile(a,scale,4), 16:tile(b,scale,4,-3),
                17:tile(a,scale,2), 25:tile(b,scale,3),
                26:tile(c,scale,4,0),
            }
            for position, cel in changes.items():
                put(base[actor],cel,position)

    sword = load("guard_sword")
    factor = min(paper_height("guard")/sword[0].height, 218/max(frame.width for frame in sword))
    phase_x = [.40,.40,.545,.465,.454,.390]
    poses = [tile(im,factor,[-1,0,-8,-7,0,0][i],0,phase_x[i]) for i,im in enumerate(sword)]
    for position,cel in zip([3,4,5,6,7,8,28],[poses[0],poses[1],poses[1],poses[2],poses[3],poses[4],poses[5]]):
        put(base["guard"],cel,position)

    for name,actors in ATTACKS.items():
        frames = load(name)
        for row,actor in enumerate(actors):
            a,b,c = frames[row*3:row*3+3]
            factor = min(paper_height(actor)/a.height,219/max(a.width,b.width,c.width))
            start, hit, end = [tile(im,factor,dx) for im,dx in zip((a,b,c),(1,-5,0))]
            if actor == "guard":
                slots = {9:start,10:start,27:hit}
            elif actor == "captain":
                slots = {3:start,4:start,5:start,6:hit,7:end,8:end,18:start,19:start,20:hit,29:hit}
            elif actor == "magic":
                slots = {3:start,4:start,5:start,6:hit,7:end,8:end,18:start,19:start,20:hit}
            else:
                slots = {3:start,4:start,5:start,6:hit,7:end,8:end}
            for dst,cel in slots.items():
                put(base[actor],cel,dst)
    def save(actor):
        target = ART / actor / "combat.webp"
        temp = target.with_suffix(".webp.baking")
        base[actor].save(temp, format="WEBP", method=4, quality=87, alpha_quality=100)
        temp.replace(target)

    with ThreadPoolExecutor(max_workers=4) as pool:
        list(pool.map(save, selection))


if __name__ == "__main__":
    main()
