#!/usr/bin/env python3
"""Bake original Woodcut pixels into registered combat cels. Pillow, NumPy, SciPy.

Artist pin coordinates are tenths of the reference battle painting (upper
body, forward hand/prop, rear hand/prop, hem, leading and trailing foot).
Each pin carries its own local rotation and translation, with overlapping
weights at shoulders and knees. The shield and the blade change orientation
independently. No painting or published idle/field/portrait asset is replaced.
"""
from pathlib import Path
import math
import numpy as np
from PIL import Image, ImageChops, ImageDraw
from scipy.ndimage import map_coordinates

CELL = 232
FOOT = (116, 195)
HEIGHT = 164
MAX_WIDTH = 154
COLUMNS = 6
# torso / leading and rear hands or their carried items / hem / boots
RIGS = {
    "baker": ("basket", (6.6,3), (2.1,3.8), (4.6,4.4), (5.0,6.8), (2.0,9.3), (8.4,9.2)),
    "captain": ("captain", (5.7,3), (1.7,2.1), (7.7,4.9), (7.0,6.8), (2.7,9.3), (7.8,9.3)),
    "courier": ("palm", (4.4,3), (1.7,3.2), (5.8,4.1), (7.7,6.2), (1.4,9.4), (6.8,9.2)),
    "crowd_1": ("porter", (5.5,2.8), (3.4,3.2), (7.7,2.4), (5.9,6.4), (2.4,9.4), (7.7,9.3)),
    "crowd_2": ("basket", (5.1,3.5), (1.9,4.1), (4.3,4.6), (7.9,6.2), (1.8,9.4), (7.0,9.4)),
    "crowd_3": ("lantern", (4.7,3.7), (1.4,6.1), (8.6,3.3), (4.6,6.6), (1.7,9.4), (7.5,9.3)),
    "crowd_4": ("basket", (4.1,3.3), (3.6,4.9), (7.6,4.0), (6.8,6.7), (1.6,9.4), (7.6,9.3)),
    "guard": ("steel", (4.7,3.4), (1.8,4.6), (8.1,5.7), (5.1,6.3), (1.4,9.4), (6.8,9.3)),
    "haberdashery": ("palm", (5.5,3.1), (1.3,1.9), (6.8,4.2), (8.2,5.7), (2.3,9.4), (7.1,9.3)),
    "keykeeper": ("staff", (4.8,3.8), (1.8,2.9), (8.0,5.0), (4.8,6.8), (1.6,9.4), (6.8,9.3)),
    "knowledge": ("basket", (4.9,3.2), (2.0,2.1), (5.6,3.7), (7.8,6.1), (2.2,9.4), (7.5,9.3)),
    "magic": ("lantern", (4.9,3.6), (1.0,2.7), (8.5,4.0), (6.8,6.4), (2.2,9.4), (7.2,9.4)),
    "mason": ("basket", (6.0,3.1), (2.6,3.6), (5.8,4.1), (7.4,6.2), (1.8,9.4), (8.5,9.3)),
    "weapons": ("hammer", (5.5,3.0), (1.6,2.6), (7.7,3.9), (6.4,6.6), (2.0,9.4), (8.3,9.2)),
}
# Cels ordered by the runtime clip table in OutpostCombatArt. Each entry
# draws independent motions in body-height units, not screen coordinates.
# x/y/angle for torso, leading arm, rear arm, cloth, and both planted legs.
FRAMES = [
    [(0,0,0)]*6, # 0 idle
    [(0,-.013,-2),(.009,-.008,-3),(.003,-.012,3),(.012,0,3),(0,0,0),(0,0,0)],
    [(.007,.005,2),(.014,.008,3),(.008,.010,-3),(-.004,0,-2),(0,0,0),(0,0,0)],
    [(.017,.020,8),(.039,.025,23),(.047,-.044,-28),(.018,.006,8),(.004,0,0),(.024,-.023,-8)], # 3 wind
    [(.026,.015,11),(.071,.018,27),(.055,-.075,-40),(.024,.024,12),(.018,-.016,6),(.006,-.007,2)],
    [(-.042,.016,-11),(-.050,-.027,-18),(-.037,-.090,19),(.036,.004,12),(-.034,-.047,-8),(.013,-.012,6)], # 5 drive
    [(-.076,.042,-16),(-.084,-.014,-29),(-.105,-.050,-25),(.041,.032,17),(-.068,0,0),(.015,-.019,15)],
    [(-.049,.048,-8),(-.080,.037,-30),(-.093,.040,-38),(.053,.039,18),(-.057,0,0),(.020,-.022,10)],
    [(-.021,.025,-4),(-.027,.023,-9),(-.031,.020,-14),(.028,.018,7),(-.019,-.027,-5),(.002,0,0)],
    [(-.025,.028,-8),(-.050,-.072,-18),(-.009,.020,8),(.002,.030,5),(-.013,0,0),(.020,0,0)], # 9 guard
    [(-.043,.051,-13),(-.068,-.106,-23),(-.030,.028,13),(.017,.030,5),(-.028,0,0),(.025,0,0)],
    [(.041,.025,12),(.040,.030,21),(.059,.025,-17),(.033,.010,9),(.015,-.022,5),(.040,0,10)], # 11 dodge
    [(.060,.081,22),(.074,.042,27),(.070,.102,-33),(.051,.055,12),(.055,-.030,19),(.032,0,0)],
    [(.024,.026,10),(.021,.055,22),(.039,.055,-20),(-.008,.003,-8),(.018,0,0),(.013,0,0)], # 13 hurt
    [(.029,.032,15),(.030,.042,29),(.046,.063,-24),(.056,.026,16),(.025,-.015,7),(.014,0,0)],
    [(.072,.078,24),(.065,.098,35),(.088,.098,-34),(.059,.049,19),(.042,-.030,12),(.041,0,0)], # 15 heavy
    [(.070,.124,28),(.093,.147,36),(.056,.107,-32),(.069,.080,18),(.072,.016,17),(.051,0,0)],
    [(.044,.094,12),(.018,.149,20),(.032,.067,-15),(.047,.093,10),(.029,0,0),(.027,0,0)],
    [(.022,.035,3),(-.012,-.066,-18),(.045,-.065,23),(.019,.028,8),(-.008,0,0),(.015,0,0)], # 18 cast
    [(.002,-.018,-3),(-.064,-.096,-28),(.043,-.119,39),(.046,.017,16),(-.016,0,0),(.030,0,0)],
    [(-.045,.009,-14),(-.087,-.044,-32),(.011,-.102,28),(.062,.039,20),(-.032,0,0),(.022,0,0)],
    [(-.010,.061,8),(.013,.079,17),(.020,.059,-10),(.009,.058,8),(.005,0,0),(.010,0,0)], # 21 rest
    [(.009,.086,16),(.016,.099,28),(.042,.091,-20),(.014,.081,13),(.018,0,0),(.024,0,0)],
    [(-.022,.035,-6),(-.042,.018,-11),(.012,.036,10),(.029,.035,9),(-.036,-.042,-8),(.025,0,0)], # 23 step
    [(-.018,.015,-4),(-.029,.028,-8),(.015,.021,8),(.034,.020,10),(-.018,0,0),(.043,-.045,15)],
    [(.053,.117,23),(.021,.157,35),(.081,.134,-31),(.042,.094,19),(.053,-.007,15),(.048,.014,4)], # 25 fall
    [(.091,.161,29),(.014,.198,39),(.085,.171,-39),(.068,.117,19),(.083,.012,28),(.074,.017,10)],
    [(-.042,.016,-8),(-.083,-.085,-27),(-.022,-.032,8),(.038,.037,16),(-.030,0,0),(.026,0,0)], # 27 shield impact
    [(.004,.040,3),(.031,.040,14),(.011,.013,-7),(.012,.048,11),(.002,0,0),(.004,0,0)], # 28 settle
    [(-.066,.022,-16),(-.115,-.018,-32),(-.031,-.072,32),(.060,.045,20),(-.045,0,0),(.029,-.014,15)], # 29 broad swipe
]

def variations(style, index, motion):
    p = [list(v) for v in motion]
    if 3 <= index <= 8 or index == 29:
        if style == "steel":
            # Brace the leading shield while drawing and carving with the rear sword.
            p[1][0] *= .34
            p[1][1] *= .48
            p[1][2] *= .44
            p[2][2] = {3:-22, 4:-32, 5:18, 6:36, 7:55, 8:16, 29:44}[index]
            p[2][0] = {3:.025, 4:.032, 5:-.040, 6:-.130, 7:-.106, 8:-.032, 29:-.135}[index]
        elif style in {"basket", "porter"}:
            # Heavy everyday objects are shoved, not flourished like a sword.
            p[1][2] *= .6
            p[2][2] = p[1][2] * .7
            p[2][0] = p[1][0] * .74
            p[2][1] = p[1][1] * .81
        elif style in {"hammer", "lantern", "staff"}:
            grip = 2 if style == "staff" else 1
            p[grip][2] += {3:-13, 4:-19, 5:18, 6:26, 7:26, 8:12, 29:26}[index]
            p[grip][1] += {3:-.015, 4:-.03, 5:-.042, 6:.024, 7:.027, 8:.009, 29:.027}[index]
        elif style == "captain":
            p[0][2] *= 1.15
            p[1][0] *= 1.08
            p[2][2] *= .54
    return p

# Mask the sword arm at its sleeve seam; the cropped layer includes the
# sleeve, forearm, glove and blade. Composite on top except in the draw-back.
# Socket and contour are artist coordinates measured on the 428×487 original.
GUARD_ARM = [(238,101),(255,114),(277,133),(273,152),(289,168),(304,184),
    (319,217),(309,232),(347,256),(353,274),(428,370),(428,394),(387,377),
    (331,328),(307,307),(283,296),(267,271),(268,247),(252,229),(249,210),
    (234,188),(214,179),(221,154),(218,133)]
GUARD_SHOULDER = (234, 133)
GUARD_SWORD_ANGLES = {3:-39, 4:-72, 5:-23, 6:42, 7:70, 8:28, 29:48}


def guard_arm_layer(art, x0, y0, ratio):
    mask = Image.new("L", art.size)
    ImageDraw.Draw(mask).polygon([(round(x*ratio),round(y*ratio)) for x,y in GUARD_ARM], fill=255)
    arm = art.copy()
    arm.putalpha(ImageChops.multiply(art.getchannel("A"),mask))
    clean = art.copy()
    clean.putalpha(ImageChops.multiply(art.getchannel("A"),ImageChops.invert(mask)))
    full_arm = Image.new("RGBA", (CELL, CELL))
    full_arm.paste(arm, (x0,y0))
    socket = (x0+GUARD_SHOULDER[0]*ratio, y0+GUARD_SHOULDER[1]*ratio)
    return clean, full_arm, socket


def bake(path):
    art = Image.open(path).convert("RGBA")
    raw_w, raw_h = art.size
    ratio = min(HEIGHT / raw_h, MAX_WIDTH / raw_w)
    w, h = round(raw_w * ratio), round(raw_h * ratio)
    art = art.resize((w, h), Image.Resampling.LANCZOS)
    x0, y0 = FOOT[0] - w // 2, FOOT[1] - h
    original = Image.new("RGBA", (CELL, CELL))
    original.paste(art, (x0, y0))
    src = np.asarray(original).astype(np.float32) / 255.0
    src[:,:,:3] *= src[:,:,3:4]
    arm_data = None
    if path.parent.name == "guard":
        body, guard_arm, socket = guard_arm_layer(art, x0,y0,ratio)
        body_cell = Image.new("RGBA", (CELL,CELL))
        body_cell.paste(body, (x0,y0))
        guard_body = np.asarray(body_cell).astype(np.float32) / 255.0
        guard_body[:,:,:3] *= guard_body[:,:,3:4]
        arm_data = guard_body,guard_arm,socket
    yy, xx = np.mgrid[0:CELL, 0:CELL].astype(np.float32)
    style, *pins = RIGS[path.parent.name]
    pins = np.asarray([(x0 + x * .1 * w, y0 + y * .1 * h) for x,y in pins])
    sheet = Image.new("RGBA", (COLUMNS * CELL, math.ceil(len(FRAMES)/COLUMNS) * CELL))

    # CPU-only bake: inverse skinning with bind-pose shoulder/hip overlap.
    # Pins over props are broad enough to keep the engraved wood or steel rigid.
    sizes = [(.24,.32),(.17,.18),(.17,.19),(.22,.15),(.11,.11),(.11,.11)]
    if style == "steel":
        sizes[1] = (.19,.25)
        sizes[2] = (.18,.24)
    for index, recipe in enumerate(FRAMES):
        if index == 0:
            cel = original
        else:
            motions = variations(style, index, recipe)
            offsets_x = np.zeros_like(xx)
            offsets_y = np.zeros_like(yy)
            denominator = np.full_like(xx, .073)
            for (px,py), (sx,sy,rot_deg), (rx,ry) in zip(pins, motions, sizes):
                dx,dy = sx*h,sy*h
                local_x, local_y = xx-px-dx, yy-py-dy
                a = np.deg2rad(rot_deg)
                weight = np.exp(-.5*((local_x/(h*rx))**2+(local_y/(h*ry))**2))
                offsets_x += weight*(np.cos(a)*local_x + np.sin(a)*local_y + px - xx)
                offsets_y += weight*(-np.sin(a)*local_x + np.cos(a)*local_y + py - yy)
                denominator += weight
            # Fall follows the buckling joints to the floor, then settles.
            ax,ay = xx+offsets_x/denominator, yy+offsets_y/denominator
            rigid_sword = arm_data is not None and index in GUARD_SWORD_ANGLES
            skin = arm_data[0] if rigid_sword else src
            rgba = np.stack([map_coordinates(skin[:,:,c], [ay,ax], order=1, mode="constant") for c in range(4)], axis=2)
            rgba[:,:,:3] /= np.maximum(rgba[:,:,3:4], 1/255)
            cel = Image.fromarray((rgba.clip(0,1)*255+.5).astype(np.uint8))
            if rigid_sword:
                _, layer, pivot = arm_data
                turned = layer.rotate(-GUARD_SWORD_ANGLES[index], resample=Image.Resampling.BICUBIC,
                    center=pivot, translate=(round(motions[0][0]*h*.78), round(motions[0][1]*h*.65)))
                if index in (3,4):
                    turned.alpha_composite(cel)
                    cel = turned
                else:
                    cel.alpha_composite(turned)
        if index in (25,26):
            # Register the lowest silhouette against the floor after the
            # knees give and the body topples backward. Keep both cels
            # inside the atlas even for the widest swept coat.
            landing = cel.crop(cel.getbbox()).rotate(-20 if index == 25 else -62,
                resample=Image.Resampling.BICUBIC, expand=True)
            landing = landing.crop(landing.getbbox())
            landing.thumbnail((CELL - 20, CELL - 40), Image.Resampling.LANCZOS)
            cel = Image.new("RGBA", (CELL, CELL))
            cel.paste(landing, ((CELL - landing.width)//2 + (3 if index == 25 else 7),
                FOOT[1] + (2 if index == 25 else 4) - landing.height))
        # Invisible padding keeps scaled silhouettes from leaking adjacent cels.
        assert cel.getbbox() and all(1 < k < CELL-1 for k in cel.getbbox()), (path, index, cel.getbbox())
        sheet.paste(cel, ((index%COLUMNS)*CELL,(index//COLUMNS)*CELL))
    sheet.save(path.with_name("combat.webp"), method=6, quality=86, alpha_quality=100)

if __name__ == "__main__":
    root = Path(__file__).resolve().parents[2] / "assets/woodcut/neutrals"
    import sys
    for role in (sys.argv[1:] or sorted(RIGS)):
        bake(root / role / "battle.png")
