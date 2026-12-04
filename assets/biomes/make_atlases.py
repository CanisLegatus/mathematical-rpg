"""Generate the eight 32 px MRPG environment frames per biome. Python 3 + Pillow."""
from pathlib import Path
from random import Random

from PIL import Image, ImageDraw

SIDE = 32
HERE = Path(__file__).resolve().parent

# floor shadow, ground, raised lip, brick dark, brick mid, brick edge
PALETTES = {
    "starter": ("#302a25", "#665841", "#87744f", "#343128", "#655b43", "#928361"),
    "salt": ("#202b48", "#4b5c82", "#66799a", "#29344d", "#617397", "#a0b0c9"),
    "archive": ("#55412c", "#aa8654", "#c5a16b", "#2c281d", "#42412c", "#666441"),
    "copper": ("#18323d", "#275061", "#467589", "#223337", "#525050", "#a57958"),
}


def rgb(hex_color, shift=0):
    return tuple(max(0, min(255, int(hex_color[i : i + 2], 16) + shift)) for i in (1, 3, 5))


def grain(im, seed, amount, inset=1):
    """Sparse, coherent chips with deliberate small tonal clusters."""
    rng = Random(seed)
    pixels = im.load()
    draw = ImageDraw.Draw(im)
    for _ in range(amount):
        x, y = [rng.randrange(inset, SIDE - inset) for _ in range(2)]
        base = pixels[x, y]
        if base[3] != 255:
            continue
        shift = rng.choice((-12, -9, -6, -4, 4, 7, 10))
        col = tuple(max(0, min(255, b + shift)) for b in base[:3])
        draw.line((x, y, min(SIDE - inset - 1, x + rng.choices((0, 1, 2, 3), (6, 5, 2, 1))[0]), y), fill=col)


def floor(biome, var, colors):
    shadow, ground, lip, *_ = colors
    shift = (0, 3, -4)[var]
    im = Image.new("RGBA", (SIDE, SIDE), shadow)
    d = ImageDraw.Draw(im)
    d.rectangle((1, 1, 31, 31), fill=rgb(ground, -9 + shift))
    d.polygon([(2, 2), (29, 2), (30, 3), (30, 29), (29, 30), (2, 30)], fill=rgb(ground, shift))
    d.line([(2, 28), (2, 3), (3, 2), (28, 2)], fill=rgb(ground, 8 + shift))
    d.line([(30, 4), (30, 29), (29, 30), (4, 30)], fill=rgb(ground, -12 + shift))
    grain(im, 43 + var, 155)
    if biome == "starter":
        if var == 1:
            d.line([(4, 25), (9, 25), (12, 21), (16, 21), (18, 19)], fill=rgb(shadow, 18))
            d.line([(10, 26), (13, 22), (16, 22)], fill=rgb(lip, -3))
        if var == 2:
            for x, y, col in ((6, 7, "#77684a"), (23, 23, "#79694c"), (25, 19, "#74674c"), (8, 24, "#5c5838")):
                d.point((x, y), fill=col)
                d.line((x + 1, y + 1, x + 3, y + 1), fill=rgb(ground, -12))
    elif biome == "salt":
        if var == 1:  # small geometric carving
            d.line([(16, 8), (24, 16), (16, 24), (8, 16), (16, 8)], fill="#3b4a69")
            d.line([(16, 10), (22, 16), (16, 22), (10, 16), (16, 10)], fill="#627492")
            d.polygon([(16, 13), (19, 16), (16, 19), (13, 16)], fill="#526686")
        if var == 2:
            d.line([(4, 7), (10, 11), (12, 16), (17, 18), (20, 25)], fill="#6a7c9a")
            d.line([(6, 8), (11, 12), (13, 16), (17, 19)], fill="#394e71")
            d.point((21, 25), fill="#8397b3")
    elif biome == "archive":
        if var == 1:  # old tile with sealed book insignia
            d.rectangle((10, 11, 22, 20), outline="#856443")
            d.line([(11, 12), (15, 13), (16, 14), (19, 12), (21, 12)], fill="#c59f63")
            d.line((16, 14, 16, 19), fill="#856443")
            d.line((12, 18, 14, 18), fill="#9a7749")
            d.line((18, 18, 20, 18), fill="#9a7749")
        if var == 2:
            d.line([(3, 27), (7, 23), (10, 23), (13, 19)], fill="#6d6841")
            d.line([(7, 23), (8, 18), (12, 14)], fill="#80683d")
            for x, y in ((5, 26), (10, 22), (12, 19), (12, 15), (9, 18)):
                d.point((x, y), fill="#8e8650")
    else:
        for x, y in ((4, 4), (27, 4), (4, 27), (27, 27)):
            d.point((x, y), fill="#62838b")
            d.point((x + 1, y + 1), fill="#1b3641")
        if var == 1:
            d.rectangle((10, 10, 21, 21), outline="#527789")
            for y in range(12, 22, 2):
                d.line((12, y, 19, y), fill="#183342")
        if var == 2:
            d.line([(6, 18), (9, 15), (22, 15), (25, 18)], fill="#376575")
            d.line([(6, 19), (9, 16), (22, 16), (25, 19)], fill="#163643")
    return im


def brick(d, box, mid, light, shade, skew=0):
    x, y, a, b = box
    d.rectangle(box, fill=shade)
    d.polygon([(x, y + 2), (x + 2, y), (a - 2, y), (a, y + 2), (a, b - 2), (a - 2, b), (x + 2, b), (x, b - 2)], fill=mid)
    d.line([(x + 1, b - 2), (x + 1, y + 2), (x + 3, y + 1), (a - 2, y + 1)], fill=light)
    d.line([(x + 2, b), (a - 2, b), (a, b - 2)], fill=shade)
    if skew and a - x > 10:
        d.line([(x + 4, y + 4), (x + 8, y + 4), (x + 10, y + 6)], fill=shade)


def roots(d, variant):
    paths = [
        [(0, 25), (6, 24), (8, 19), (12, 15), (19, 14), (24, 12), (28, 6), (31, 5)],
        [(0, 10), (6, 9), (12, 12), (17, 10), (19, 5), (24, 1), (28, 0)],
        [(6, 31), (11, 27), (16, 26), (22, 22), (25, 18), (31, 18)],
        [(12, 15), (16, 19), (20, 18), (23, 19), (25, 23), (31, 27)],
    ]
    for i, path in enumerate(paths if not variant else paths[::-1]):
        d.line(path, fill="#212317", width=5 if i != 3 else 3)
        d.line(path, fill="#57563c" if i % 2 else "#6c6241", width=3)
        d.line([(x, y - 1) for x, y in path], fill="#80744a" if i % 2 else "#8a7f51", width=1)
    for x, y in [(5, 8), (12, 26), (22, 14), (28, 8), (29, 26), (8, 20), (17, 9)]:
        d.line([(x, y), (x + 1, y - 2), (x + 3, y - 2)], fill="#736d40")
        d.point((x + 2, y - 1), fill="#a09052")


def wall(biome, var, colors):
    _, _, _, dark, mid, edge = colors
    im = Image.new("RGBA", (SIDE, SIDE), dark)
    d = ImageDraw.Draw(im)
    if biome in {"starter", "salt"}:
        d.rectangle((0, 0, 31, 31), fill=rgb(dark, -5))
        splits = (16, 10 + 3 * var, 21 - 3 * var)
        for row, y in enumerate((0, 10, 20)):
            cut = splits[row]
            h = 9 if row < 2 else 11
            s = (7 + var, -2 - 3 * var, -11)[row]
            brick(d, (0, y, cut - 1, y + h), rgb(mid, s), rgb(edge, -5 * row), rgb(dark, 6 - 2 * row), var)
            brick(d, (cut + 1, y, 31, y + h), rgb(mid, s - 5), rgb(edge, -8 - 7 * row), rgb(dark, 4 - 3 * row), 1 - var)
        d.line((0, 1, 30, 1), fill=rgb(edge, -6))
        if biome == "starter" and var:
            for x, y, t in [(2, 24, "#5d5839"), (7, 28, "#514e2e"), (22, 24, "#797249"), (25, 28, "#615c36")]:
                d.line([(x, y), (x + 3, y), (x + 4, y - 2)], fill=t, width=2)
        if biome == "salt" and var:
            d.line([(17, 1), (20, 6), (18, 10), (24, 13)], fill="#b3c2d6")
            d.point((23, 13), fill="#72adc4")
    elif biome == "archive":
        d.rectangle((1, 1, 31, 31), fill=mid)
        if var:
            d.rectangle((3, 3, 28, 28), fill="#3a2f20", outline="#796444")
            for y in (4, 13, 22):
                d.line((3, y, 28, y), fill="#aa8652", width=1)
                d.line((4, y + 7, 27, y + 7), fill="#262117", width=2)
                for x in range(5, 27, 3):
                    d.rectangle((x, y + 2, x + 1, y + 6), fill=("#806340", "#89764e", "#6a4930")[(x + y) % 3])
        roots(d, var)
    elif biome == "copper":
        d.rectangle((1, 1, 30, 30), fill="#473e3b", outline="#a77049")
        d.rectangle((2, 2, 29, 28), fill="#343a3d", outline="#695646")
        d.line((3, 2, 28, 2), fill="#cc9661")
        d.line((3, 30, 28, 30), fill="#895735")
        if var:
            d.rectangle((6, 8, 25, 23), fill="#232f36", outline="#886448")
            for y in range(10, 23, 3):
                d.line((8, y, 23, y), fill="#5a6260")
                d.line((8, y + 1, 23, y + 1), fill="#2a3c42")
            d.line((7, 23, 24, 23), fill="#d89c65")
        else:
            d.rectangle((5, 6, 26, 22), fill="#3b4c53", outline="#536166")
            d.line((8, 8, 23, 8), fill="#57666b")
            d.line((7, 19, 24, 19), fill="#2c3b42")
        for x, y in ((4, 4), (27, 4), (4, 26), (27, 26)):
            d.rectangle((x, y, x + 1, y + 1), fill="#e1ae6d")
            d.point((x + 1, y + 1), fill="#563729")
    grain(im, 313 + var, 105, inset=2)
    return im


def stairs(biome, colors):
    shadow, floor_mid, lip, _, _, edge = colors
    im = Image.new("RGBA", (SIDE, SIDE))
    d = ImageDraw.Draw(im)
    d.rectangle((5, 4, 27, 28), fill=(7, 10, 14, 105))
    d.rectangle((6, 3, 25, 26), fill=shadow, outline=edge)
    d.rectangle((8, 5, 23, 24), fill=rgb(shadow, -13))
    stair_material = "#5e7b80" if biome == "copper" else floor_mid
    for i in range(5):
        y = 11 + i * 3
        d.line((9, y, 22, y), fill=rgb(stair_material, 6 * (i - 2)))
        d.line((9, y + 1, 22, y + 1), fill=rgb(stair_material, 6 * (i - 2) - 13))
    d.line((6, 26, 25, 26), fill=edge)
    d.line((7, 25, 24, 25), fill=lip)
    if biome == "copper":
        for x in (6, 25):
            d.line((x, 6, x, 24), fill="#e6ab5d", width=2)
        d.point((6, 4), fill="#b8f5fb")
        d.point((25, 4), fill="#b8f5fb")
    return im


def torch(d, cold=False):
    for r, f in ((10, 16), (8, 22), (6, 40), (4, 60)):
        d.ellipse((16 - r, 13 - r, 16 + r, 13 + r), fill=(75, 186, 255, f) if cold else (255, 164, 54, f))
    d.line((16, 13, 16, 25), fill="#211e18", width=4)
    d.line((15, 16, 15, 23), fill="#be9a50", width=2)
    d.line((15, 23, 16, 25), fill="#583c21")
    d.polygon([(12, 16), (11, 14), (12, 11), (14, 12), (16, 6), (18, 9), (18, 12), (20, 11), (21, 15), (19, 18), (14, 18)],
              fill="#2372c7" if cold else "#a5371a")
    d.polygon([(13, 15), (15, 11), (16, 8), (18, 12), (19, 15), (17, 17), (14, 17)],
              fill="#38b3ff" if cold else "#ff9d38")
    d.polygon([(15, 15), (16, 11), (18, 15), (17, 16)], fill="#e4fbff" if cold else "#fff2ad")
    d.point((17, 5), fill="#96deff" if cold else "#f9c775")


def accent(biome, var):
    im = Image.new("RGBA", (SIDE, SIDE))
    d = ImageDraw.Draw(im)
    if (biome in ("starter", "salt") and var == 0) or (biome == "copper" and var == 0):
        torch(d, cold=biome == "copper")
    elif biome == "starter":
        d.ellipse((4, 20, 27, 28), fill=(8, 4, 0, 110))
        for x, y in ((8, 11), (18, 15)):
            d.rounded_rectangle((x, y, x + 8, y + 12), radius=2, fill="#654324", outline="#301f16")
            d.line((x + 2, y + 3, x + 2, y + 9), fill="#a87942")
            d.line((x + 1, y + 4, x + 7, y + 4), fill="#443f36")
            d.line((x + 1, y + 8, x + 7, y + 8), fill="#443f36")
            d.ellipse((x + 1, y + 1, x + 7, y + 4), fill="#b28249", outline="#49301d")
    elif biome == "salt":
        d.ellipse((4, 12, 28, 29), fill=(42, 211, 246, 30))
        for x, y, w, h in ((10, 24, 5, 11), (17, 24, 6, 19), (21, 25, 5, 10)):
            d.polygon([(x, y), (x - w, y - h + 5), (x - 1, y - h), (x + w, y - h + 4), (x + w, y - 4)], fill="#3ec6db", outline="#246580")
            d.polygon([(x, y - 1), (x - w + 1, y - h + 5), (x - 1, y - h + 1)], fill="#bcffff")
            d.polygon([(x, y - 1), (x - 1, y - h + 1), (x + w - 1, y - h + 4), (x + w - 1, y - 4)], fill="#4dd8e9")
            d.line((x, y - 1, x + w - 1, y - 4), fill="#2a88a1")
    elif biome == "archive":
        if var == 0:
            d.ellipse((5, 6, 26, 26), fill=(255, 188, 69, 25))
            d.ellipse((10, 9, 22, 23), fill=(255, 181, 56, 55))
            d.line((16, 4, 16, 9), fill="#a58c52", width=2)
            d.polygon([(11, 12), (16, 8), (21, 12), (21, 22), (11, 22)], fill="#473522", outline="#271e14")
            d.rectangle((13, 13, 19, 20), fill="#f3b84e", outline="#aa7830")
            d.rectangle((15, 15, 17, 19), fill="#ffdc74")
            d.line((16, 12, 16, 22), fill="#624422")
        else:
            d.ellipse((5, 20, 27, 28), fill=(14, 11, 6, 105))
            for x, y, w in ((10, 18, 6), (17, 12, 7), (23, 21, 5)):
                d.rectangle((x - 1, y + 2, x + 1, y + 7), fill="#a58657", outline="#58452f")
                d.polygon([(x - w, y + 2), (x - w + 2, y - 2), (x, y - 4), (x + w - 1, y - 2), (x + w, y + 2)],
                          fill="#af763d", outline="#4d3423")
                d.line((x - w + 2, y + 1, x + w - 2, y + 1), fill="#dab079")
                d.point((x - 1, y - 2), fill="#e2bb79")
    else:  # copper valve
        d.ellipse((6, 8, 27, 28), fill=(3, 6, 10, 100))
        d.rectangle((3, 14, 28, 19), fill="#7e563d", outline="#3d322c")
        d.line((4, 15, 27, 15), fill="#e0aa68", width=2)
        d.ellipse((8, 8, 24, 24), fill="#714f39", outline="#31272b")
        d.ellipse((10, 9, 22, 22), outline="#f2bc71", width=2)
        d.line((16, 10, 16, 22), fill="#ba824c", width=2)
        d.line((10, 16, 22, 16), fill="#ba824c", width=2)
        d.rectangle((14, 14, 18, 18), fill="#f3bd71", outline="#865336")
    return im


def generate():
    for biome, colors in PALETTES.items():
        atlas = Image.new("RGBA", (8 * SIDE, SIDE))
        tiles = [wall(biome, 0, colors), wall(biome, 1, colors)]
        tiles += [floor(biome, i, colors) for i in range(3)]
        tiles += [stairs(biome, colors), accent(biome, 0), accent(biome, 1)]
        for col, tile in enumerate(tiles):
            atlas.paste(tile, (col * SIDE, 0))
        atlas.save(HERE / f"{biome}.png", optimize=True)


if __name__ == "__main__":
    generate()
